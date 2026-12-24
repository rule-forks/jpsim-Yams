//
//  Encoder.swift
//  Yams
//
//  Created by Norio Nomura on 5/2/17.
//  Copyright (c) 2017 Yams. All rights reserved.
//

public class YAMLEncoder {

    public var options = Options()

    public init() {}
}

private class _Encoder: Swift.Encoder {
    var node: Node = .unused

    init(
        userInfo: [CodingUserInfoKey: Any] = [:],
        codingPath: [any CodingKey] = [],
        sequenceStyle: Node.Sequence.Style,
        mappingStyle: Node.Mapping.Style,
        newlineScalarStyle: Node.Scalar.Style
    ) {
        self.userInfo = userInfo
        self.codingPath = codingPath
        self.sequenceStyle = sequenceStyle
        self.mappingStyle = mappingStyle
        self.newlineScalarStyle = newlineScalarStyle
    }

    let codingPath: [any CodingKey]
    let userInfo: [CodingUserInfoKey: Any]
    let sequenceStyle: Node.Sequence.Style
    let mappingStyle: Node.Mapping.Style
    let newlineScalarStyle: Node.Scalar.Style

    func container<Key>(keyedBy type: Key.Type) -> KeyedEncodingContainer<Key> {
        if canEncodeNewValue {
            node = Node([(Node, Node)](), .implicit, mappingStyle)
        } else {
            precondition(
                node.isMapping,
                "Attempt to push new keyed encoding container when already previously encoded at this path."
            )
        }
        return .init(_KeyedEncodingContainer<Key>(referencing: self))
    }

    func unkeyedContainer() -> any UnkeyedEncodingContainer {
        if canEncodeNewValue {
            node = Node([], .implicit, sequenceStyle)
        } else {
            precondition(
                node.isSequence,
                "Attempt to push new keyed encoding container when already previously encoded at this path."
            )
        }
        return _UnkeyedEncodingContainer(referencing: self)
    }

    func singleValueContainer() -> any SingleValueEncodingContainer { return self }

    var mapping: Node.Mapping {
        get { return node.mapping ?? [:] }
        set { node.mapping = newValue }
    }

    var sequence: Node.Sequence {
        get { return node.sequence ?? [] }
        set { node.sequence = newValue }
    }

    func encoder(for key: any CodingKey) -> _ReferencingEncoder {
        return .init(referencing: self, key: key)
    }

    func encoder(at index: Int) -> _ReferencingEncoder {
        return .init(referencing: self, at: index)
    }

    private var canEncodeNewValue: Bool { return node == .unused }
}

private class _ReferencingEncoder: _Encoder {

    private let encoder: _Encoder
    private let reference: Reference

    init(referencing encoder: _Encoder, key: any CodingKey) {
        self.encoder = encoder
        reference = .mapping(key.stringValue)
        super.init(
            userInfo: encoder.userInfo,
            codingPath: encoder.codingPath + [key],
            sequenceStyle: encoder.sequenceStyle,
            mappingStyle: encoder.mappingStyle,
            newlineScalarStyle: encoder.newlineScalarStyle
        )
    }

    init(referencing encoder: _Encoder, at index: Int) {
        self.encoder = encoder
        reference = .sequence(index)
        super.init(
            userInfo: encoder.userInfo,
            codingPath: encoder.codingPath + [_YAMLCodingKey(index: index)],
            sequenceStyle: encoder.sequenceStyle,
            mappingStyle: encoder.mappingStyle,
            newlineScalarStyle: encoder.newlineScalarStyle
        )
    }

    deinit {
        switch reference {
        case .mapping(let key):
            encoder.node[key] = node

        case .sequence(let index):
            encoder.node[index] = node
        }
    }
}

private struct _KeyedEncodingContainer<Key: CodingKey>: KeyedEncodingContainerProtocol {

    private let encoder: _Encoder

    init(referencing encoder: _Encoder) {
        self.encoder = encoder
    }
}

private struct _UnkeyedEncodingContainer: UnkeyedEncodingContainer {
    private let encoder: _Encoder

    init(referencing encoder: _Encoder) {
        self.encoder = encoder
    }
}

extension _Encoder: SingleValueEncodingContainer {

    func encodeNil() throws {
        assertCanEncodeNewValue()
        node = .null
    }

    func encode<T>(_ value: T) throws where T: YAMLEncodable {
        assertCanEncodeNewValue()
        try encode(yamlEncodable: value)
    }

    func encode<T>(_ value: T) throws where T: Encodable {
        assertCanEncodeNewValue()
        if let encodable = value as? any YAMLEncodable {
            try encode(yamlEncodable: encodable)
        } else {
            try resolveAlias(for: value) {
                try value.encode(to: self)
            }
        }
    }

    private func encode(yamlEncodable encodable: any YAMLEncodable) throws {
        func encodeNode() {
            node = encodable.box()
            if let stringValue = encodable as? (any StringProtocol), stringValue.contains("\n") {
                node.scalar?.style = newlineScalarStyle
            }
        }
        try resolveAlias(for: encodable, encode: encodeNode)
    }

    private func resolveAlias(for encodable: any Encodable, encode: () throws -> Void) throws {
        if let redundancyAliasingStrategy = userInfo[.redundancyAliasingStrategyKey] as? any RedundancyAliasingStrategy {
            switch try redundancyAliasingStrategy.alias(for: encodable) {
            case .anchor(let anchor):
                self.node = self.node.setting(anchor: anchor)
                try encode()

                guard self.node.anchor != anchor else {
                    return
                }

                if let orphanedAnchor = self.node.anchor, self.node.isScalar {
                    try redundancyAliasingStrategy.remit(anchor: orphanedAnchor)
                }

                self.node = self.node.setting(anchor: anchor)

            case .alias(let anchor):
                if self.node.anchor == nil {
                    self.node = .alias(.init(anchor))
                } else {
                    fallthrough
                }

            case .none:
                try encode()
            }
        } else {
            try encode()
        }
    }

    private func assertCanEncodeNewValue() {
        precondition(
            canEncodeNewValue,
            "Attempt to encode value through single value container when previously value already encoded."
        )
    }
}

struct _YAMLCodingKey: CodingKey {  // swiftlint:disable:this type_name
    var stringValue: String
    var intValue: Int?

    init?(stringValue: String) {
        self.stringValue = stringValue
        self.intValue = nil
    }

    init?(intValue: Int) {
        self.stringValue = "\(intValue)"
        self.intValue = intValue
    }

    init(index: Int) {
        self.stringValue = "Index \(index)"
        self.intValue = index
    }
}

extension Node {
    fileprivate static var null: Node { Node("null", Tag(.null)) }
    fileprivate static var unused: Node { Node("", .unused) }
}

extension Tag {
    fileprivate static var unused: Tag { Tag(.unused) }
}

extension Tag.Name {
    fileprivate static let unused: Tag.Name = "tag:yams.encoder:unused"
}

private func serialize(node: Node, options: Emitter.Options) throws -> String {
    return try serialize(
        nodes: [node],
        canonical: options.canonical,
        indent: options.indent,
        width: options.width,
        allowUnicode: options.allowUnicode,
        lineBreak: options.lineBreak,
        explicitStart: options.explicitStart,
        explicitEnd: options.explicitEnd,
        version: options.version,
        sortKeys: options.sortKeys
    )
}

extension YAMLEncoder {
    public typealias Options = Emitter.Options

    public func encode<T: Swift.Encodable>(_ value: T, userInfo: [CodingUserInfoKey: Any] = [:]) throws -> String {
        do {
            var finalUserInfo = userInfo
            if let aliasingStrategy = options.redundancyAliasingStrategy {
                finalUserInfo[.redundancyAliasingStrategyKey] = aliasingStrategy
            }
            let encoder = _Encoder(
                userInfo: finalUserInfo,
                sequenceStyle: options.sequenceStyle,
                mappingStyle: options.mappingStyle,
                newlineScalarStyle: options.newLineScalarStyle
            )
            var container = encoder.singleValueContainer()
            try container.encode(value)
            try options.redundancyAliasingStrategy?.releaseAnchorReferences()
            return try serialize(node: encoder.node, options: options)
        } catch let error as EncodingError {
            try? options.redundancyAliasingStrategy?.releaseAnchorReferences()
            throw error
        } catch {
            try? options.redundancyAliasingStrategy?.releaseAnchorReferences()
            let description = "Unable to encode the given top-level value to YAML."
            let context = EncodingError.Context(
                codingPath: [],
                debugDescription: description,
                underlyingError: error
            )
            throw EncodingError.invalidValue(value, context)
        }
    }
}

extension _ReferencingEncoder {
    private enum Reference {
        case mapping(String)
        case sequence(Int)
    }
}

extension _KeyedEncodingContainer {

    var codingPath: [any CodingKey] { return encoder.codingPath }
    func encodeNil(forKey key: Key) throws { encoder.mapping[key.stringValue] = .null }
    func encode<T>(_ value: T, forKey key: Key) throws where T: YAMLEncodable { try encoder(for: key).encode(value) }
    func encode<T>(_ value: T, forKey key: Key) throws where T: Encodable {
        if let anchor = value as? Anchor, key.stringValue == Node.anchorKeyNode.string {
            encoder.node = encoder.node.setting(anchor: anchor)
        } else if let tag = value as? Tag, key.stringValue == Node.tagKeyNode.string {
            encoder.node = encoder.node.setting(tag: tag)
        } else {
            try encoder(for: key).encode(value)
        }
    }

    func nestedContainer<NestedKey>(
        keyedBy type: NestedKey.Type,
        forKey key: Key
    ) -> KeyedEncodingContainer<NestedKey> {
        return encoder(for: key).container(keyedBy: type)
    }

    func nestedUnkeyedContainer(forKey key: Key) -> any UnkeyedEncodingContainer {
        return encoder(for: key).unkeyedContainer()
    }

    func superEncoder() -> any Encoder { return encoder(for: _YAMLCodingKey.super) }
    func superEncoder(forKey key: Key) -> any Encoder { return encoder(for: key) }

    private func encoder(for key: any CodingKey) -> _ReferencingEncoder { return encoder.encoder(for: key) }
}

extension _UnkeyedEncodingContainer {

    var codingPath: [any CodingKey] { return encoder.codingPath }
    var count: Int { return encoder.sequence.count }
    func encodeNil() throws { encoder.sequence.append(.null) }
    func encode<T>(_ value: T) throws where T: YAMLEncodable { try currentEncoder.encode(value) }
    func encode<T>(_ value: T) throws where T: Encodable { try currentEncoder.encode(value) }

    func nestedContainer<NestedKey>(keyedBy type: NestedKey.Type) -> KeyedEncodingContainer<NestedKey> {
        return currentEncoder.container(keyedBy: type)
    }

    func nestedUnkeyedContainer() -> any UnkeyedEncodingContainer { return currentEncoder.unkeyedContainer() }
    func superEncoder() -> any Encoder { return currentEncoder }

    private var currentEncoder: _ReferencingEncoder {
        defer { encoder.sequence.append("") }
        return encoder.encoder(at: count)
    }
}

extension _YAMLCodingKey {

    static let `super` = _YAMLCodingKey(stringValue: "super").certain
}
