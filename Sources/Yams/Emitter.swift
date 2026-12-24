//
//  Emitter.swift
//  Yams
//
//  Created by Norio Nomura on 12/28/16.
//  Copyright (c) 2016 Yams. All rights reserved.
//

public import Foundation

public func dump<Objects>(
    objects: Objects,
    canonical: Bool = false,
    indent: Int = 0,
    width: Int = 0,
    allowUnicode: Bool = false,
    lineBreak: Emitter.LineBreak = .ln,
    explicitStart: Bool = false,
    explicitEnd: Bool = false,
    version: (major: Int, minor: Int)? = nil,
    sortKeys: Bool = false,
    sequenceStyle: Node.Sequence.Style = .any,
    mappingStyle: Node.Mapping.Style = .any,
    newLineScalarStyle: Node.Scalar.Style = .any
) throws -> String
where Objects: Swift.Sequence {
    func representable(from object: Any) throws -> any NodeRepresentable {
        if let representable = object as? any NodeRepresentable {
            return representable
        }
        throw YamlError.emitter(problem: "\(object) does not conform to NodeRepresentable!")
    }
    let nodes = try objects.map(representable(from:)).map { try $0.represented() }
    return try serialize(
        nodes: nodes,
        canonical: canonical,
        indent: indent,
        width: width,
        allowUnicode: allowUnicode,
        lineBreak: lineBreak,
        explicitStart: explicitStart,
        explicitEnd: explicitEnd,
        version: version,
        sortKeys: sortKeys,
        sequenceStyle: sequenceStyle,
        mappingStyle: mappingStyle,
        newLineScalarStyle: newLineScalarStyle
    )
}

public func dump(
    object: Any?,
    canonical: Bool = false,
    indent: Int = 0,
    width: Int = 0,
    allowUnicode: Bool = false,
    lineBreak: Emitter.LineBreak = .ln,
    explicitStart: Bool = false,
    explicitEnd: Bool = false,
    version: (major: Int, minor: Int)? = nil,
    sortKeys: Bool = false,
    sequenceStyle: Node.Sequence.Style = .any,
    mappingStyle: Node.Mapping.Style = .any,
    newLineScalarStyle: Node.Scalar.Style = .any,
    redundancyAliasingStrategy: (any RedundancyAliasingStrategy)? = nil
) throws -> String {
    return try serialize(
        node: object.represented(),
        canonical: canonical,
        indent: indent,
        width: width,
        allowUnicode: allowUnicode,
        lineBreak: lineBreak,
        explicitStart: explicitStart,
        explicitEnd: explicitEnd,
        version: version,
        sortKeys: sortKeys,
        sequenceStyle: sequenceStyle,
        mappingStyle: mappingStyle,
        newLineScalarStyle: newLineScalarStyle,
        redundancyAliasingStrategy: redundancyAliasingStrategy
    )
}

public func serialize<Nodes>(
    nodes: Nodes,
    canonical: Bool = false,
    indent: Int = 0,
    width: Int = 0,
    allowUnicode: Bool = false,
    lineBreak: Emitter.LineBreak = .ln,
    explicitStart: Bool = false,
    explicitEnd: Bool = false,
    version: (major: Int, minor: Int)? = nil,
    sortKeys: Bool = false,
    sequenceStyle: Node.Sequence.Style = .any,
    mappingStyle: Node.Mapping.Style = .any,
    newLineScalarStyle: Node.Scalar.Style = .any,
    redundancyAliasingStrategy: (any RedundancyAliasingStrategy)? = nil
) throws -> String
where Nodes: Swift.Sequence, Nodes.Iterator.Element == Node {
    let emitter = Emitter(
        canonical: canonical,
        indent: indent,
        width: width,
        allowUnicode: allowUnicode,
        lineBreak: lineBreak,
        explicitStart: explicitStart,
        explicitEnd: explicitEnd,
        version: version,
        sortKeys: sortKeys,
        sequenceStyle: sequenceStyle,
        mappingStyle: mappingStyle,
        newLineScalarStyle: newLineScalarStyle,
        redundancyAliasingStrategy: redundancyAliasingStrategy
    )
    try emitter.open()
    try nodes.forEach(emitter.serialize)
    try emitter.close()
    return String(data: emitter.data, encoding: .utf8).certain
}

public func serialize(
    node: Node,
    canonical: Bool = false,
    indent: Int = 0,
    width: Int = 0,
    allowUnicode: Bool = false,
    lineBreak: Emitter.LineBreak = .ln,
    explicitStart: Bool = false,
    explicitEnd: Bool = false,
    version: (major: Int, minor: Int)? = nil,
    sortKeys: Bool = false,
    sequenceStyle: Node.Sequence.Style = .any,
    mappingStyle: Node.Mapping.Style = .any,
    newLineScalarStyle: Node.Scalar.Style = .any,
    redundancyAliasingStrategy: (any RedundancyAliasingStrategy)? = nil
) throws -> String {
    return try serialize(
        nodes: [node],
        canonical: canonical,
        indent: indent,
        width: width,
        allowUnicode: allowUnicode,
        lineBreak: lineBreak,
        explicitStart: explicitStart,
        explicitEnd: explicitEnd,
        version: version,
        sortKeys: sortKeys,
        sequenceStyle: sequenceStyle,
        mappingStyle: mappingStyle,
        newLineScalarStyle: newLineScalarStyle,
        redundancyAliasingStrategy: redundancyAliasingStrategy
    )
}

public final class Emitter {
    public enum LineBreak {
        case cr
        case ln
        case crln
    }

    public internal(set) var data = Data()

    public struct Options {
        public var canonical: Bool = false
        public var indent: Int = 0
        public var width: Int = 0
        public var allowUnicode: Bool = false
        public var lineBreak: LineBreak = .ln
        public var explicitStart: Bool = false
        public var explicitEnd: Bool = false

        public var version: (major: Int, minor: Int)?

        public var sortKeys: Bool = false

        public var sequenceStyle: Node.Sequence.Style = .any

        public var mappingStyle: Node.Mapping.Style = .any

        public var newLineScalarStyle: Node.Scalar.Style = .any

        public var redundancyAliasingStrategy: (any RedundancyAliasingStrategy)?

        public init(
            canonical: Bool = false,
            indent: Int = 0,
            width: Int = 0,
            allowUnicode: Bool = false,
            lineBreak: Emitter.LineBreak = .ln,
            explicitStart: Bool = false,
            explicitEnd: Bool = false,
            version: (major: Int, minor: Int)? = nil,
            sortKeys: Bool = false,
            sequenceStyle: Node.Sequence.Style = .any,
            mappingStyle: Node.Mapping.Style = .any,
            newLineScalarStyle: Node.Scalar.Style = .any,
            redundancyAliasingStrategy: (any RedundancyAliasingStrategy)? = nil
        ) {
            self.canonical = canonical
            self.indent = indent
            self.width = width
            self.allowUnicode = allowUnicode
            self.lineBreak = lineBreak
            self.explicitStart = explicitStart
            self.explicitEnd = explicitEnd
            self.version = version
            self.sortKeys = sortKeys
            self.sequenceStyle = sequenceStyle
            self.mappingStyle = mappingStyle
            self.newLineScalarStyle = newLineScalarStyle
            self.redundancyAliasingStrategy = redundancyAliasingStrategy
        }
    }

    public var options: Options {
        didSet {
            applyOptionsToEmitter()
        }
    }

    public init(
        canonical: Bool = false,
        indent: Int = 0,
        width: Int = 0,
        allowUnicode: Bool = false,
        lineBreak: LineBreak = .ln,
        explicitStart: Bool = false,
        explicitEnd: Bool = false,
        version: (major: Int, minor: Int)? = nil,
        sortKeys: Bool = false,
        sequenceStyle: Node.Sequence.Style = .any,
        mappingStyle: Node.Mapping.Style = .any,
        newLineScalarStyle: Node.Scalar.Style = .any,
        redundancyAliasingStrategy: (any RedundancyAliasingStrategy)? = nil
    ) {
        options = Options(
            canonical: canonical,
            indent: indent,
            width: width,
            allowUnicode: allowUnicode,
            lineBreak: lineBreak,
            explicitStart: explicitStart,
            explicitEnd: explicitEnd,
            version: version,
            sortKeys: sortKeys,
            sequenceStyle: sequenceStyle,
            mappingStyle: mappingStyle,
            newLineScalarStyle: newLineScalarStyle,
            redundancyAliasingStrategy: redundancyAliasingStrategy
        )
        applyOptionsToEmitter()
    }

    public func open() throws {
        switch state {
        case .initialized:
            layout.open()
            state = .opened

        case .opened:
            throw YamlError.emitter(problem: "serializer is already opened")

        case .closed:
            throw YamlError.emitter(problem: "serializer is closed")
        }
    }

    public func close() throws {
        switch state {
        case .initialized:
            throw YamlError.emitter(problem: "serializer is not opened")

        case .opened:
            layout.endStream()
            data.append(layout.flush())
            state = .closed

        case .closed:
            break
        }
    }

    public func serialize(node: Node) throws {
        switch state {
        case .initialized:
            throw YamlError.emitter(problem: "serializer is not opened")

        case .opened:
            break

        case .closed:
            throw YamlError.emitter(problem: "serializer is closed")
        }
        try layout.startDocument(version: options.version, isExplicit: options.explicitStart)
        try serializeNode(node, at: .root)
        layout.endDocument(isExplicit: options.explicitEnd)
        data.append(layout.flush())
    }

    private var layout = Layout()

    private enum State { case initialized, opened, closed }
    private var state: State = .initialized

    private func applyOptionsToEmitter() {
        layout.isCanonical = options.canonical
        layout.indent = 2...9 ~= options.indent ? options.indent : 2
        layout.width = max(options.width, -1)
        layout.allowsUnicode = options.allowUnicode
        layout.lineBreak = options.lineBreak
    }
}

extension Emitter {
    @discardableResult
    private func serializeNode(_ node: Node, at position: Layout.Position) throws -> Bool {
        switch node {
        case .scalar(let scalar): return try serializeScalar(scalar, at: position)
        case .sequence(let sequence): return try serializeSequence(sequence, at: position)
        case .mapping(let mapping): return try serializeMapping(mapping, at: position)

        case .alias(let alias):
            try layout.write(alias: alias.anchor, at: position)
            return layout.isSimpleKey
        }
    }

    private func serializeScalar(_ scalar: Node.Scalar, at position: Layout.Position) throws -> Bool {
        layout.write(
            scalar: scalar.string,
            style: scalar.style,
            properties: try layout.properties(
                anchor: scalar.anchor,
                tag: scalar.resolvedTag.name,
                isImplicit: true
            ),
            at: position
        )
        return layout.isSimpleKey
    }

    private func serializeSequence(_ sequence: Node.Sequence, at position: Layout.Position) throws -> Bool {
        let tag = sequence.resolvedTag.name
        var collection = layout.open(
            isMapping: false,
            isFlow: sequence.style == .flow,
            isEmpty: sequence.isEmpty,
            properties: try layout.properties(anchor: sequence.anchor, tag: tag, isImplicit: tag == .seq),
            at: position
        )
        let isSimpleKey = layout.isSimpleKey
        for node in sequence {
            layout.startItem(of: &collection)
            try serializeNode(node, at: .item)
        }
        layout.close(collection)
        return isSimpleKey
    }

    private func serializeMapping(_ mapping: Node.Mapping, at position: Layout.Position) throws -> Bool {
        let tag = mapping.resolvedTag.name
        var collection = layout.open(
            isMapping: true,
            isFlow: mapping.style == .flow,
            isEmpty: mapping.isEmpty,
            properties: try layout.properties(anchor: mapping.anchor, tag: tag, isImplicit: tag == .map),
            at: position
        )
        let isSimpleKey = layout.isSimpleKey
        let pairs =
            options.sortKeys
            ? mapping.keys.sorted().map { (key: $0, value: mapping[$0].certain) }
            : Array(mapping)
        for (key, value) in pairs {
            layout.startItem(of: &collection)
            let isKeySimple = try serializeNode(key, at: .key)
            layout.startValue(of: collection, isKeySimple: isKeySimple)
            try serializeNode(value, at: .value)
        }
        layout.close(collection)
        return isSimpleKey
    }
}

// swiftlint:disable:this file_length
