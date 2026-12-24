//
//  Decoder.swift
//  Yams
//
//  Created by Norio Nomura on 5/6/17.
//  Copyright (c) 2017 Yams. All rights reserved.
//

public import Foundation

public class YAMLDecoder {
    public struct Options {
        public init(
            encoding: Parser.Encoding = .default,
            aliasDereferencingStrategy: (any AliasDereferencingStrategy)? = nil
        ) {
            self.encoding = encoding
            self.aliasDereferencingStrategy = aliasDereferencingStrategy
        }

        public var encoding: Parser.Encoding = .default

        public var aliasDereferencingStrategy: (any AliasDereferencingStrategy)?
    }

    public var options = Options()

    public convenience init(encoding: Parser.Encoding) {
        self.init()
        self.options.encoding = encoding
    }

    public init() {}

    public func decode<T>(
        _ type: T.Type = T.self,
        from node: Node,
        userInfo: [CodingUserInfoKey: Any] = [:]
    ) throws -> T where T: Swift.Decodable {
        let decoder = _decoder(from: node, userInfo: userInfo)
        let container = try decoder.singleValueContainer()
        return try container.decode(type)
    }

    public func decode<T>(
        _ type: T.Type = T.self,
        from yaml: String,
        userInfo: [CodingUserInfoKey: Any] = [:]
    ) throws -> T where T: Swift.Decodable {
        return try processYamlNode(type, from: yaml) { [type, userInfo] node in
            try self.decode(type, from: node, userInfo: userInfo)
        } as T
    }

    public func decode<T>(
        _ type: T.Type = T.self,
        from yamlData: Data,
        userInfo: [CodingUserInfoKey: Any] = [:]
    ) throws -> T where T: Swift.Decodable {
        guard let yamlString = String(data: yamlData, encoding: options.encoding.swiftStringEncoding) else {
            throw YamlError.dataCouldNotBeDecoded(encoding: options.encoding.swiftStringEncoding)
        }

        return try decode(type, from: yamlString, userInfo: userInfo)
    }

    public func decodeAll<T: Swift.Decodable>(
        _ type: T.Type = T.self,
        from yaml: String,
        userInfo: [CodingUserInfoKey: Any] = [:]
    ) throws -> [T] {
        try withParser(for: yaml) { parser in
            let decoder = YAMLDecoder()
            decoder.options = options
            var documents: [T] = []
            while let node = try parser.nextRoot() {
                decoder.options.aliasDereferencingStrategy = options.aliasDereferencingStrategy
                    .map { DocumentAliasDereferencingStrategy($0) }
                documents.append(try decoder.decode(type, from: node, userInfo: userInfo))
            }
            return documents
        }
    }

    public func decodeAll<T: Swift.Decodable>(
        _ type: T.Type = T.self,
        from yamlData: Data,
        userInfo: [CodingUserInfoKey: Any] = [:]
    ) throws -> [T] {
        guard let yaml = String(data: yamlData, encoding: options.encoding.swiftStringEncoding) else {
            throw YamlError.dataCouldNotBeDecoded(encoding: options.encoding.swiftStringEncoding)
        }
        return try decodeAll(type, from: yaml, userInfo: userInfo)
    }

    @available(*, deprecated, renamed: "options.encoding")
    public var encoding: Parser.Encoding {
        options.encoding
    }
}

extension YAMLDecoder {
    private func _decoder(from node: Node, userInfo: [CodingUserInfoKey: Any]) -> _Decoder {
        var finalUserInfo = userInfo
        if let dealiasingStrategy = options.aliasDereferencingStrategy {
            finalUserInfo[.aliasDereferencingStrategy] = dealiasingStrategy
        }

        return _Decoder(referencing: node, userInfo: finalUserInfo)
    }

    private func processYamlNode<T>(
        _ type: T.Type,
        from yaml: String,
        with block: (_ node: Node) throws -> T
    ) throws -> T {
        try withParser(for: yaml) { parser in
            try block(parser.singleRoot() ?? "")
        }
    }

    private func withParser<Result>(for yaml: String, _ body: (Parser) throws -> Result) throws -> Result {
        do {
            let parser = try Parser(yaml: yaml, resolver: Resolver([.merge]), encoding: options.encoding)
            return try withExtendedLifetime(parser) { try body(parser) }
        } catch let error as DecodingError {
            throw error
        } catch {
            throw DecodingError.dataCorrupted(
                .init(
                    codingPath: [],
                    debugDescription: "The given data was not valid YAML.",
                    underlyingError: error
                )
            )
        }
    }
}

private struct _Decoder: Decoder {

    fileprivate let node: Node

    init(referencing node: Node, userInfo: [CodingUserInfoKey: Any], codingPath: [any CodingKey] = []) {
        self.node = node
        self.userInfo = userInfo
        self.codingPath = codingPath
    }

    let codingPath: [any CodingKey]
    let userInfo: [CodingUserInfoKey: Any]

    func container<Key>(keyedBy type: Key.Type) throws -> KeyedDecodingContainer<Key> {
        guard let mapping = node.mapping?.flatten() else {
            throw _typeMismatch(at: codingPath, expectation: Node.Mapping.self, reality: node)
        }
        return .init(_KeyedDecodingContainer<Key>(decoder: self, wrapping: mapping))
    }

    func unkeyedContainer() throws -> any UnkeyedDecodingContainer {
        guard let sequence = node.sequence else {
            throw _typeMismatch(at: codingPath, expectation: Node.Sequence.self, reality: node)
        }
        return _UnkeyedDecodingContainer(decoder: self, wrapping: sequence)
    }

    func singleValueContainer() throws -> any SingleValueDecodingContainer { return self }

    func decoder(referencing node: Node, `as` key: any CodingKey) -> _Decoder {
        return .init(referencing: node, userInfo: userInfo, codingPath: codingPath + [key])
    }

    private func scalar() throws -> Node.Scalar {
        switch node {
        case .scalar(let scalar):
            return scalar

        case .mapping(let mapping):
            throw _typeMismatch(at: codingPath, expectation: Node.Scalar.self, reality: mapping)

        case .sequence(let sequence):
            throw _typeMismatch(at: codingPath, expectation: Node.Scalar.self, reality: sequence)

        case .alias(let alias):
            throw _typeMismatch(at: codingPath, expectation: Node.Scalar.self, reality: alias)
        }
    }
}

private struct _KeyedDecodingContainer<Key: CodingKey>: KeyedDecodingContainerProtocol {

    private let decoder: _Decoder
    private let mapping: Node.Mapping

    init(decoder: _Decoder, wrapping mapping: Node.Mapping) {
        self.decoder = decoder

        let keys = mapping.keys

        let decodeAnchor: Anchor?
        let decodeTag: Tag?

        if let anchor = mapping.anchor, keys.contains(.anchorKeyNode) == false {
            decodeAnchor = anchor
        } else {
            decodeAnchor = nil
        }

        if mapping.tag.name != .implicit && keys.contains(.tagKeyNode) == false {
            decodeTag = mapping.tag
        } else {
            decodeTag = nil
        }

        switch (decodeAnchor, decodeTag) {
        case (nil, nil):
            self.mapping = mapping

        case (let anchor?, nil):
            var mutableMapping = mapping
            mutableMapping[.anchorKeyNode] = .scalar(.init(anchor.rawValue))
            self.mapping = mutableMapping

        case (nil, let tag?):
            var mutableMapping = mapping
            mutableMapping[.tagKeyNode] = .scalar(.init(tag.name.rawValue))
            self.mapping = mutableMapping

        case (let anchor?, let tag?):
            var mutableMapping = mapping
            mutableMapping[.anchorKeyNode] = .scalar(.init(anchor.rawValue))
            mutableMapping[.tagKeyNode] = .scalar(.init(tag.name.rawValue))
            self.mapping = mutableMapping
        }
    }

    var codingPath: [any CodingKey] { return decoder.codingPath }
    var allKeys: [Key] {
        return mapping.keys
            .filter { $0 != .anchorKeyNode && $0 != .tagKeyNode }
            .compactMap { $0.string.flatMap(Key.init(stringValue:)) }
    }
    func contains(_ key: Key) -> Bool { return mapping[key.stringValue] != nil }

    func decodeNil(forKey key: Key) throws -> Bool {
        return try decoder(for: key).decodeNil()
    }

    func decode<T>(_ type: T.Type, forKey key: Key) throws -> T where T: Decodable & ScalarConstructible {
        return try decoder(for: key).decode(type)
    }

    func decode<T>(_ type: T.Type, forKey key: Key) throws -> T where T: Decodable {
        return try decoder(for: key).decode(type)
    }

    func nestedContainer<NestedKey>(
        keyedBy type: NestedKey.Type,
        forKey key: Key
    ) throws -> KeyedDecodingContainer<NestedKey> {
        return try decoder(for: key).container(keyedBy: type)
    }

    func nestedUnkeyedContainer(forKey key: Key) throws -> any UnkeyedDecodingContainer {
        return try decoder(for: key).unkeyedContainer()
    }

    func superDecoder() throws -> any Decoder { return try decoder(for: _YAMLCodingKey.super) }
    func superDecoder(forKey key: Key) throws -> any Decoder { return try decoder(for: key) }

    private func node(for key: any CodingKey) throws -> Node {
        guard let node = mapping[key.stringValue] else {
            throw _keyNotFound(at: codingPath, key, "No value associated with key \(key) (\"\(key.stringValue)\").")
        }
        return node
    }

    private func decoder(for key: any CodingKey) throws -> _Decoder {
        return decoder.decoder(referencing: try node(for: key), as: key)
    }
}

private struct _UnkeyedDecodingContainer: UnkeyedDecodingContainer {

    private let decoder: _Decoder
    private let sequence: Node.Sequence

    init(decoder: _Decoder, wrapping sequence: Node.Sequence) {
        self.decoder = decoder
        self.sequence = sequence
        self.currentIndex = 0
    }

    var codingPath: [any CodingKey] { return decoder.codingPath }
    var count: Int? { return sequence.count }
    var isAtEnd: Bool { return currentIndex >= sequence.count }
    var currentIndex: Int

    mutating func decodeNil() throws -> Bool {
        try throwErrorIfAtEnd(Any?.self)
        return try currentDecoder { $0.decodeNil() }
    }

    mutating func decode<T>(_ type: T.Type) throws -> T where T: Decodable & ScalarConstructible {
        return try currentDecoder { try $0.decode(type) }
    }

    mutating func decode<T>(_ type: T.Type) throws -> T where T: Decodable {
        return try currentDecoder { try $0.decode(type) }
    }

    mutating func nestedContainer<NestedKey>(keyedBy type: NestedKey.Type) throws -> KeyedDecodingContainer<NestedKey> {
        return try currentDecoder { try $0.container(keyedBy: type) }
    }

    mutating func nestedUnkeyedContainer() throws -> any UnkeyedDecodingContainer {
        return try currentDecoder { try $0.unkeyedContainer() }
    }

    mutating func superDecoder() throws -> any Decoder { return try currentDecoder { $0 } }

    private var currentKey: any CodingKey { return _YAMLCodingKey(index: currentIndex) }
    private var currentNode: Node { return sequence[currentIndex] }

    private func throwErrorIfAtEnd<T>(_ type: T.Type) throws {
        if isAtEnd { throw _valueNotFound(at: codingPath + [currentKey], type, "Unkeyed container is at end.") }
    }

    private mutating func currentDecoder<T>(closure: (_Decoder) throws -> T) throws -> T {
        try throwErrorIfAtEnd(T.self)
        let decoded: T = try closure(decoder.decoder(referencing: currentNode, as: currentKey))
        currentIndex += 1
        return decoded
    }
}

extension _Decoder: SingleValueDecodingContainer {

    func decodeNil() -> Bool { return node.null == NSNull() }
    func decode<T>(_ type: T.Type) throws -> T where T: Decodable & ScalarConstructible { return try _decode(type) }
    func decode<T>(_ type: T.Type) throws -> T where T: Decodable { return try _decode(type) }

    private func _decode<T: Decodable>(_ type: T.Type) throws -> T {
        if let dereferenced = dereferenceAnchor(type) {
            return dereferenced
        }

        var constructed = try _construct(type)

        if var anchorCoding = constructed as? any YamlAnchorCoding,
            anchorCoding.yamlAnchor == nil,
            let anchor = self.node.anchor
        {
            anchorCoding.yamlAnchor = anchor
            constructed = (anchorCoding as? T).certain
        }

        recordAnchor(constructed)

        return constructed
    }

    private func _construct<T: Decodable>(_ type: T.Type) throws -> T {
        if let constructibleType = type as? any ScalarConstructible.Type {
            let scalarConstructed = try constructScalar(constructibleType)
            guard let scalarT = scalarConstructed as? T else {
                throw _typeMismatch(at: codingPath, expectation: type, reality: scalarConstructed)
            }
            return scalarT
        }
        return try type.init(from: self)
    }

    private func constructScalar<T: ScalarConstructible>(_ type: T.Type) throws -> T {
        let scalar = try self.scalar()
        guard let constructed = type.construct(from: scalar) else {
            throw _typeMismatch(at: codingPath, expectation: type, reality: scalar)
        }
        return constructed
    }

    private func dereferenceAnchor<T>(_ type: T.Type) -> T? {
        guard let anchor = self.node.anchor else {
            return nil
        }

        guard let strategy = userInfo[.aliasDereferencingStrategy] as? any AliasDereferencingStrategy else {
            return nil
        }

        guard let existing = strategy[anchor] as? T else {
            return nil
        }

        return existing
    }

    private func recordAnchor<T: Decodable>(_ constructed: T) {
        guard let anchor = self.node.anchor else {
            return
        }

        guard let strategy = userInfo[.aliasDereferencingStrategy] as? any AliasDereferencingStrategy else {
            return
        }

        strategy[anchor] = constructed
        return
    }
}

private func _keyNotFound(at codingPath: [any CodingKey], _ key: any CodingKey, _ description: String) -> DecodingError {
    let context = DecodingError.Context(codingPath: codingPath, debugDescription: description)
    return .keyNotFound(key, context)
}

private func _valueNotFound(at codingPath: [any CodingKey], _ type: Any.Type, _ description: String) -> DecodingError {
    let context = DecodingError.Context(codingPath: codingPath, debugDescription: description)
    return .valueNotFound(type, context)
}

private func _typeMismatch(at codingPath: [any CodingKey], expectation: Any.Type, reality: Any) -> DecodingError {
    let description = "Expected to decode \(expectation) but found \(type(of: reality)) instead."
    let context = DecodingError.Context(codingPath: codingPath, debugDescription: description)
    return .typeMismatch(expectation, context)
}

extension FixedWidthInteger where Self: SignedInteger {
    public static func construct(from scalar: Node.Scalar) -> Self? {
        return Int64.construct(from: scalar).flatMap(Self.init(exactly:))
    }
}

extension FixedWidthInteger where Self: UnsignedInteger {
    public static func construct(from scalar: Node.Scalar) -> Self? {
        return UInt64.construct(from: scalar).flatMap(Self.init(exactly:))
    }
}

extension Int8: ScalarConstructible {}
extension Int16: ScalarConstructible {}
extension Int32: ScalarConstructible {}
extension UInt8: ScalarConstructible {}
extension UInt16: ScalarConstructible {}
extension UInt32: ScalarConstructible {}

extension Decimal: ScalarConstructible {
    public static func construct(from scalar: Node.Scalar) -> Decimal? {
        return Decimal(string: scalar.string)
    }
}

extension URL: ScalarConstructible {
    public static func construct(from scalar: Node.Scalar) -> URL? {
        return URL(string: scalar.string)
    }
}

extension Decoder {
    public var mark: Mark? {
        return (self as? _Decoder)?.node.mark
    }
}

#if canImport(Combine)
    public import protocol Combine.TopLevelDecoder

    extension YAMLDecoder: TopLevelDecoder {
        public typealias Input = Data

        public func decode<T>(_ type: T.Type, from: Data) throws -> T where T: Decodable {
            try decode(type, from: from, userInfo: [:])
        }
    }
#endif

@available(macOS 14, iOS 17, tvOS 17, watchOS 10, *)
extension YAMLDecoder {

    public func decode<T>(
        _ type: T.Type = T.self,
        from data: Data,
        configuration: T.DecodingConfiguration
    ) throws -> T where T: DecodableWithConfiguration {
        try self.decode(type, from: data, configuration: configuration, userInfo: [:])
    }

    public func decode<T: DecodableWithConfiguration, C: DecodingConfigurationProviding>(
        _ type: T.Type = T.self,
        from data: Data,
        configuration: C.Type
    ) throws -> T where T.DecodingConfiguration == C.DecodingConfiguration {
        try self.decode(type, from: data, configuration: configuration, userInfo: [:])
    }

    public func decode<T>(
        _ type: T.Type = T.self,
        from data: Data,
        configuration: T.DecodingConfiguration,
        userInfo: [CodingUserInfoKey: Any]
    ) throws -> T where T: DecodableWithConfiguration {
        guard let yaml = String(data: data, encoding: options.encoding.swiftStringEncoding) else {
            throw YamlError.dataCouldNotBeDecoded(encoding: options.encoding.swiftStringEncoding)
        }

        return try self.processYamlNode(type, from: yaml) { [type, configuration, userInfo] node in
            try self.decode(type, from: node, configuration: configuration, userInfo: userInfo)
        } as T
    }

    public func decode<T: DecodableWithConfiguration, C: DecodingConfigurationProviding>(
        _ type: T.Type = T.self,
        from data: Data,
        configuration: C.Type,
        userInfo: [CodingUserInfoKey: Any]
    ) throws -> T where T.DecodingConfiguration == C.DecodingConfiguration {
        try self.decode(type, from: data, configuration: configuration.decodingConfiguration, userInfo: userInfo)
    }

    public func decode<T>(
        _ type: T.Type = T.self,
        from node: Node,
        configuration: T.DecodingConfiguration,
        userInfo: [CodingUserInfoKey: Any] = [:]
    ) throws -> T where T: DecodableWithConfiguration {
        let decoder = _decoder(from: node, userInfo: userInfo)
        return try type.init(from: decoder, configuration: configuration) as T
    }
}

// swiftlint:disable:this file_length
