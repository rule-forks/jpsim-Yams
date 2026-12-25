//
//  Parser.swift
//  Yams
//
//  Created by Norio Nomura on 12/15/16.
//  Copyright (c) 2016 Yams. All rights reserved.
//

public import Foundation
internal import YAML

public func load_all(
    yaml: String,
    _ resolver: Resolver = .default,
    _ constructor: Constructor = .default,
    _ encoding: Parser.Encoding = .default
) throws -> YamlSequence<Any> {
    let parser = try Parser(yaml: yaml, resolver: resolver, constructor: constructor, encoding: encoding)
    return YamlSequence { try parser.nextRoot()?.any }
}

public func load(
    yaml: String,
    _ resolver: Resolver = .default,
    _ constructor: Constructor = .default,
    _ encoding: Parser.Encoding = .default
) throws -> Any? {
    return try Parser(yaml: yaml, resolver: resolver, constructor: constructor, encoding: encoding).singleRoot()?.any
}

public func compose_all(
    yaml: String,
    _ resolver: Resolver = .default,
    _ constructor: Constructor = .default,
    _ encoding: Parser.Encoding = .default
) throws -> YamlSequence<Node> {
    let parser = try Parser(yaml: yaml, resolver: resolver, constructor: constructor, encoding: encoding)
    return YamlSequence(parser.nextRoot)
}

public func compose(
    yaml: String,
    _ resolver: Resolver = .default,
    _ constructor: Constructor = .default,
    _ encoding: Parser.Encoding = .default
) throws -> Node? {
    return try Parser(yaml: yaml, resolver: resolver, constructor: constructor, encoding: encoding).singleRoot()
}

public struct YamlSequence<T>: Swift.Sequence, IteratorProtocol {
    public private(set) var error: (any Swift.Error)?

    public mutating func next() -> T? {
        do {
            return try closure()
        } catch {
            self.error = error
            return nil
        }
    }

    fileprivate init(_ closure: @escaping () throws -> T?) {
        self.closure = closure
    }

    private let closure: () throws -> T?
}

public final class Parser {
    public let yaml: String
    public let resolver: Resolver
    public let constructor: Constructor

    public enum Encoding: String {
        case utf8
        case utf16
        public static var `default`: Encoding {
            let key = "YAMS_DEFAULT_ENCODING"
            if let yamsEncoding = ProcessInfo.processInfo.environment[key],
                let encoding = Encoding(rawValue: yamsEncoding.lowercased())
            {
                print(
                    """
                    `Parser.Encoding.default` was set to `\(encoding)` by the `\(key)` environment variable.
                    """
                )
                return encoding
            }
            return key.utf8.withContiguousStorageIfAvailable({ _ in true }) != nil ? .utf8 : .utf16
        }

        public var swiftStringEncoding: String.Encoding {
            switch self {
            case .utf8:
                return .utf8

            case .utf16:
                return .utf16
            }
        }
    }
    public let encoding: Encoding

    public init(
        yaml string: String,
        resolver: Resolver = .default,
        constructor: Constructor = .default,
        encoding: Encoding = .default
    ) throws {
        yaml = string
        self.resolver = resolver
        self.constructor = constructor
        self.encoding = encoding

        source = Source(yaml)
        if let error = source.readerError { throw error }
        do throws(YAML.Parse.Error) {
            documents = try YAML.Parse.Documents(yaml, limits: Self.limits, options: Self.options)
        } catch {
            throw source.yamlError(from: error, after: [], root: nil)
        }
    }

    public convenience init(
        yaml data: Data,
        resolver: Resolver = .default,
        constructor: Constructor = .default,
        encoding: Encoding = .default
    ) throws {
        guard let yamlString = String(data: data, encoding: encoding.swiftStringEncoding) else {
            throw YamlError.dataCouldNotBeDecoded(encoding: encoding.swiftStringEncoding)
        }

        try self.init(
            yaml: yamlString,
            resolver: resolver,
            constructor: constructor,
            encoding: encoding
        )
    }

    public func nextRoot() throws -> Node? {
        try nextDocument().map { try loadNode(from: $0) }
    }

    public func singleRoot() throws -> Node? {
        guard let node = try nextRoot() else { return nil }
        if let mark = try nextDocumentMark() {
            throw YamlError.composer(
                context: YamlError.Context(
                    text: "expected a single document in the stream",
                    mark: Mark(line: 1, column: 1)
                ),
                problem: "but found another document",
                mark,
                yaml: yaml
            )
        }
        return node
    }

    private static let limits = YAML.Limits(
        inputBytes: .max,
        events: .max,
        depth: 1000,
        scalarLength: .max,
        nodes: .max,
        aliases: .max
    )

    private static let options = YAML.Parse.Options(continuation: .anywhere, comment: .adjacent, verbatim: .text, anchor: .word)

    private let source: Source
    private var documents: YAML.Parse.Documents
    private var ahead: Result<[Event]?, YAML.Parse.Error>?
    private var trailing: YamlError?
    private var root: Event?
    private var _anchorMap = [Anchor: Node]()
    private var _anchorList = [Anchor]()
    private var anchors: [Anchor: Node] { _anchorMap }

    private func register(anchor: Anchor?, to node: Node) {
        if let anchor {
            _anchorList.append(anchor)
            _anchorMap[anchor] = node
        }
    }
}

extension Parser {
    fileprivate typealias Event = YAML.Serialization.Event

    fileprivate struct OpenCollection {
        let isMapping: Bool
        let isFlow: Bool
        let anchor: Anchor?
        let tag: Tag
        let mark: Mark
        var children = [Node]()
    }

    fileprivate func next() -> Result<[Event]?, YAML.Parse.Error> {
        defer { ahead = nil }
        return ahead ?? Result { () throws(YAML.Parse.Error) in try documents.next() }
    }

    fileprivate func nextDocument() throws -> [Event]? {
        if let trailing { throw trailing }
        switch next() {
        case .success(nil):
            return nil

        case .success(let events?):
            root = events.dropFirst().first
            if let (first, rest) = source.divided(events) {
                if let rest {
                    if let next = nextError(at: rest, after: root) { throw next }
                    trailing = source.documentError(at: rest)
                }
                return first
            }
            ahead = next()
            guard case .failure(.trailingContent(let position)) = ahead else { return events }
            if root?.isBlockCollection == true {
                guard source.isOutside(position.octet, of: root) else {
                    try loadNode(from: events)
                    throw source.yamlError(from: .trailingContent(position), after: [], root: root)
                }
                (ahead, trailing) = (nil, source.documentError(at: position.octet))
            }
            if let next = nextError(at: position.octet, after: root) { throw next }
            return events

        case .failure(let error):
            let events = documents.unfinished
            let yamlError = source.yamlError(from: error, after: events, root: root)
            if let octet = error.octet, source.isAfterProperty(octet, before: yamlError),
                let events = eventsWithProperty(before: octet, in: events)
            {
                if let next = nextError(at: octet, after: events.first(where: \.isNode)) { throw next }
                trailing = source.documentError(at: octet)
                return events
            }
            if source.isFinished(events, before: yamlError) {
                if let octet = error.octet, let next = nextError(at: octet, after: events.first(where: \.isNode)) { throw next }
                trailing = yamlError
                return events
            }
            try loadNode(from: events)
            throw yamlError
        }
    }

    private func eventsWithProperty(before octet: Int, in events: [Event]) -> [Event]? {
        guard !events.contains(where: { $0.isNode && $0.start < octet }) else { return nil }
        let text = String(decoding: source.octets[..<octet], as: UTF8.self)
        var last: [Event]?
        do throws(YAML.Parse.Error) {
            var documents = try YAML.Parse.Documents(text, limits: Self.limits, options: Self.options)
            while let next = try documents.next() { last = next }
        } catch {
            return nil
        }
        guard let last, case .scalar(content: "", _, _, _, _) = last.first(where: \.isNode) else { return nil }
        return last
    }

    private func nextError(at octet: Int, after root: Event?) -> YamlError? {
        let rest = source.rest(from: octet)
        let events: [Event]
        do throws(YAML.Parse.Error) {
            var documents = try YAML.Parse.Documents(rest.text, limits: Self.limits, options: Self.options)
            switch Result(catching: { () throws(YAML.Parse.Error) in try documents.next() }) {
            case .success(let found): events = found ?? []

            case .failure(let error):
                events = documents.unfinished
                if !events.contains(where: \.isNode), case .scanner = rest.source.yamlError(from: error, after: events, root: nil) {
                    return rest.source.yamlError(from: error, after: events, root: nil)
                }
            }
        } catch {
            return rest.source.yamlError(from: error, after: [], root: nil)
        }
        guard let root, let first = events.first(where: \.isNode) else { return nil }
        return source.keyError(of: root, before: first, at: octet)
    }

    fileprivate func nextDocumentMark() throws -> Mark? {
        if let trailing { throw trailing }
        let events: [Event]
        switch next() {
        case .success(nil):
            return nil

        case .success(let next?):
            events = next

        case .failure(let error):
            events = documents.unfinished
            if events.isEmpty { throw source.yamlError(from: error, after: events, root: root) }
        }
        guard case .documentStart(_, _, let position)? = events.first else { return nil }
        return Mark(position)
    }

    @discardableResult
    fileprivate func loadNode(from events: [Event]) throws -> Node {
        _anchorMap.removeAll(keepingCapacity: true)
        var openCollections = [OpenCollection]()
        var root: Node?
        var previous: Event?
        for event in events {
            let node: Node
            switch event {
            case .documentStart:
                if let error = source.directiveError(before: event) { throw error }
                continue

            case .streamStart, .streamEnd, .documentEnd:
                continue

            case .alias(let name, let position):
                node = try loadAlias(Anchor(rawValue: name.name), Mark(position))

            case .scalar(let content, let anchor, let tag, let style, let position):
                let anchor = anchor.map { Anchor(rawValue: $0.name) }
                let start = source.start(of: event, after: previous, inFlow: openCollections.last?.isFlow ?? false)
                previous = event
                node = .scalar(
                    .init(
                        content,
                        self.tag(start.isNonSpecific ? Tag.Name.nonSpecific.rawValue : tag.name),
                        Node.Scalar.Style(style),
                        start.mark ?? Mark(position),
                        anchor
                    )
                )
                register(anchor: anchor, to: node)

            case .sequenceStart(let anchor, let tag, let style, let position), .mappingStart(let anchor, let tag, let style, let position):
                let start = source.start(of: event, after: previous, inFlow: style == .flow)
                previous = event
                var isMapping = false
                if case .mappingStart = event { isMapping = true }
                if let error = source.depthError(at: position, isFlow: style == .flow, depth: openCollections.count) {
                    throw error
                }
                openCollections.append(
                    OpenCollection(
                        isMapping: isMapping,
                        isFlow: style == .flow,
                        anchor: anchor.map { Anchor(rawValue: $0.name) },
                        tag: self.tag(start.isNonSpecific ? Tag.Name.nonSpecific.rawValue : tag.name),
                        mark: start.mark ?? Mark(position)
                    )
                )
                continue

            case .sequenceEnd, .mappingEnd:
                node = try makeNode(openCollections.removeLast())
            }
            if openCollections.isEmpty {
                root = node
            } else {
                openCollections[openCollections.count - 1].children.append(node)
            }
        }
        return root ?? Node("")
    }

    fileprivate func loadAlias(_ alias: Anchor, _ mark: Mark) throws -> Node {
        guard let node = anchors[alias] else {
            throw YamlError.composer(
                context: nil,
                problem: "found undefined alias",
                mark,
                yaml: yaml
            )
        }
        return node
    }

    fileprivate func makeNode(_ collection: OpenCollection) throws -> Node {
        let children = collection.children
        let node: Node
        if collection.isMapping {
            let pairs = stride(from: 0, to: children.count, by: 2).map { (children[$0], children[$0 + 1]) }
            try checkDuplicates(mappingKeys: pairs.map { $0.0 })
            node = .mapping(.init(pairs, collection.tag, .any, collection.mark, collection.anchor))
        } else {
            node = .sequence(.init(children, collection.tag, .any, collection.mark, collection.anchor))
        }
        register(anchor: collection.anchor, to: node)
        return node
    }

    private func checkDuplicates(mappingKeys: [Node]) throws {
        let duplicates: [Node: [Node]] = Dictionary(grouping: mappingKeys) { $0 }.filter { $1.count > 1 }
        guard duplicates.isEmpty else {
            let sortedKeys = duplicates.keys.sorted()
            let firstKey = sortedKeys.first.certain
            let firstMark = firstKey.mark ?? .init(line: 0, column: 0)
            let duplicates = sortedKeys.map { $0.string ?? "<uncovertable>" }
            throw YamlError.duplicatedKeysInMapping(
                duplicates: duplicates,
                context: .init(
                    text: yaml,
                    mark: firstMark
                )
            )
        }
    }

    fileprivate func tag(_ string: String?) -> Tag {
        let tagName = string.map(Tag.Name.init(rawValue:)) ?? .implicit
        return Tag(tagName, resolver, constructor)
    }
}
