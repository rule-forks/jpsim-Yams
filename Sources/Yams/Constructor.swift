//
//  Constructor.swift
//  Yams
//
//  Created by Norio Nomura on 12/21/16.
//  Copyright (c) 2016 Yams. All rights reserved.
//

public import Foundation

public final class Constructor {

    public init(
        _ scalarMap: ScalarMap = defaultScalarMap,
        _ mappingMap: MappingMap = defaultMappingMap,
        _ sequenceMap: SequenceMap = defaultSequenceMap
    ) {
        self.scalarMap = scalarMap
        self.mappingMap = mappingMap
        self.sequenceMap = sequenceMap
    }

    private let scalarMap: ScalarMap
    private let mappingMap: MappingMap
    private let sequenceMap: SequenceMap
}

extension Constructor {
    public static var `default`: Constructor { .init() }

    public static var defaultScalarMap: ScalarMap {
        [
            .str: String.construct,
            .bool: Bool.construct,
            .float: Double.construct,
            .null: NSNull.construct,
            .int: MemoryLayout<Int>.size == 8 ? Int.construct : { Int.construct(from: $0) ?? Int64.construct(from: $0) },
            .binary: Data.construct,
            .timestamp: Date.construct,
        ]
    }

    public static var defaultMappingMap: MappingMap {
        [
            .map: [AnyHashable: Any].construct_mapping,
            .set: Set<AnyHashable>.construct_set,
        ]
    }

    public static var defaultSequenceMap: SequenceMap {
        [
            .seq: [Any].construct_seq,
            .omap: [Any].construct_omap,
            .pairs: [Any].construct_pairs,
        ]
    }

    public static var nsMutableMappingMap: MappingMap {
        [
            .map: NSMutableDictionary.construct_mapping,
            .set: NSMutableSet.construct_set,
        ]
    }

    public static var nsMutableSequenceMap: SequenceMap {
        [
            .seq: NSMutableArray.construct_seq,
            .omap: NSMutableArray.construct_omap,
            .pairs: NSMutableArray.construct_pairs,
        ]
    }
}

public protocol ScalarConstructible {
    static func construct(from scalar: Node.Scalar) -> Self?
}

extension UUID: ScalarConstructible {
    public static func construct(from scalar: Node.Scalar) -> UUID? {
        return UUID(uuidString: scalar.string)
    }
}

extension Bool: ScalarConstructible {
    public static func construct(from scalar: Node.Scalar) -> Bool? {
        if scalar.tag.name == .str {
            return nil
        }
        switch scalar.string.lowercased() {
        case "true", "yes", "on":
            return true

        case "false", "no", "off":
            return false

        default:
            return nil
        }
    }
}

extension Data: ScalarConstructible {
    public static func construct(from scalar: Node.Scalar) -> Data? {
        return Data(base64Encoded: scalar.string, options: .ignoreUnknownCharacters)
    }
}

extension Date: ScalarConstructible {
    public static func construct(from scalar: Node.Scalar) -> Date? {
        let range = NSRange(location: 0, length: scalar.string.utf16.count)
        guard let result = timestampPattern.firstMatch(in: scalar.string, options: [], range: range),
            result.range.location != NSNotFound
        else {
            return nil
        }
        let components = (1..<result.numberOfRanges).map {
            scalar.string.substring(with: result.range(at: $0))
        }

        var datecomponents = DateComponents()
        datecomponents.calendar = gregorianCalendar
        datecomponents.year = components[0].flatMap { Int($0) }
        datecomponents.month = components[1].flatMap { Int($0) }
        datecomponents.day = components[2].flatMap { Int($0) }
        datecomponents.hour = components[3].flatMap { Int($0) }
        datecomponents.minute = components[4].flatMap { Int($0) }
        datecomponents.second = components[5].flatMap { Int($0) }
        let nanoseconds: TimeInterval? = components[6].flatMap { fraction in
            let length = fraction.count
            let nanoseconds: Int?
            if length < 9 {
                nanoseconds = Int(fraction).map { number in
                    repeatElement(10, count: 9 - length).reduce(number, *)
                }
            } else {
                nanoseconds = Int(fraction.prefix(9))
            }
            return nanoseconds.map { Double($0) / 1_000_000_000.0 }
        }
        datecomponents.timeZone = {
            var seconds = 0
            if let hourInSecond = components[9].flatMap({ Int($0) }).map({ $0 * 60 * 60 }) {
                seconds += hourInSecond
            }
            if let minuteInSecond = components[10].flatMap({ Int($0) }).map({ $0 * 60 }) {
                seconds += minuteInSecond
            }
            if components[8] == "-" {
                seconds *= -1
            }
            return TimeZone(secondsFromGMT: seconds)
        }()
        return datecomponents.date.map { nanoseconds.map($0.addingTimeInterval) ?? $0 }
    }

    private static let gregorianCalendar = Calendar(identifier: .gregorian)

    private static let timestampPattern: NSRegularExpression = pattern(
        [
            "^([0-9][0-9][0-9][0-9])",
            "-([0-9][0-9]?)",
            "-([0-9][0-9]?)",
            "(?:(?:[Tt]|[ \\t]+)",
            "([0-9][0-9]?)",
            ":([0-9][0-9])",
            ":([0-9][0-9])",
            "(?:\\.([0-9]*))?",
            "(?:[ \\t]*(Z|([-+])([0-9][0-9]?)",
            "(?::([0-9][0-9]))?))?)?$",
        ].joined()
    )
}

extension Double: ScalarConstructible {}
extension Float: ScalarConstructible {}

extension ScalarConstructible where Self: FloatingPoint & SexagesimalConvertible {
    public static func construct(from scalar: Node.Scalar) -> Self? {
        guard scalar.style == .any || scalar.style == .plain else {
            return nil
        }

        switch scalar.string.lowercased() {
        case ".inf", "+.inf":
            return .infinity

        case "-.inf":
            return -.infinity

        case ".nan":
            return .nan

        default:
            let string = scalar.string.replacingOccurrences(of: "_", with: "")
            if string.contains(":") {
                return Self(sexagesimal: string)
            }
            return .create(from: string)
        }
    }
}

extension FixedWidthInteger where Self: SexagesimalConvertible {
    fileprivate static func private_construct(from scalar: Node.Scalar) -> Self? {
        guard scalar.style == .any || scalar.style == .plain else {
            return nil
        }

        let scalarWithSign = scalar.string.replacingOccurrences(of: "_", with: "")

        if scalarWithSign == "0" {
            return 0
        }

        let negative = scalarWithSign.hasPrefix("-")

        guard isSigned || !negative else { return nil }

        let signPrefix = negative ? "-" : ""
        let hasSign = negative || scalarWithSign.hasPrefix("+")

        let prefixToRadix: [(String, Int)] = [
            ("0x", 16),
            ("0b", 2),
            ("0o", 8),
            ("0", 8),
        ]

        let scalar = scalarWithSign.dropFirst(hasSign ? 1 : 0)
        if scalar == "0" {
            return 0
        }
        for (prefix, radix) in prefixToRadix where scalar.hasPrefix(prefix) {
            return Self(signPrefix + scalar.dropFirst(prefix.count), radix: radix)
        }
        if scalar.contains(":") {
            return Self(sexagesimal: scalarWithSign)
        }
        return Self(scalarWithSign)
    }
}

extension Int: ScalarConstructible {
    public static func construct(from scalar: Node.Scalar) -> Int? {
        return private_construct(from: scalar)
    }
}

extension UInt: ScalarConstructible {
    public static func construct(from scalar: Node.Scalar) -> UInt? {
        return private_construct(from: scalar)
    }
}

extension Int64: ScalarConstructible {
    public static func construct(from scalar: Node.Scalar) -> Int64? {
        return private_construct(from: scalar)
    }
}

extension UInt64: ScalarConstructible {
    public static func construct(from scalar: Node.Scalar) -> UInt64? {
        return private_construct(from: scalar)
    }
}

extension String: ScalarConstructible {
    public static func construct(from scalar: Node.Scalar) -> String? {
        return scalar.string
    }

    public static func construct(from node: Node) -> String? {
        if case .mapping(let mapping) = node {
            for (key, value) in mapping where key.tag.name == .value {
                return construct(from: value)
            }
        }

        return node.scalar?.string
    }
}

extension NSNull {
    public static func construct(from scalar: Node.Scalar) -> NSNull? {
        guard case .plain = scalar.style else { return nil }

        switch scalar.string {
        case "", "~", "null", "Null", "NULL":
            return NSNull()

        default:
            return nil
        }
    }
}

extension Dictionary {
    public static func construct_mapping(from mapping: Node.Mapping) -> [AnyHashable: Any]? {
        return private_construct_mapping(from: mapping)
    }
}

extension Dictionary {
    fileprivate static func private_construct_mapping(from mapping: Node.Mapping) -> [AnyHashable: Any] {
        let mapping = mapping.flatten()
        var result = [AnyHashable: Any](minimumCapacity: mapping.count)
        for (key, value) in mapping {
            result[String.construct(from: key).certain] = mapping.tag.constructor.any(from: value)
        }
        return result
    }
}

extension NSMutableDictionary {
    public static func construct_mapping(from mapping: Node.Mapping) -> NSMutableDictionary? {
        let result = NSMutableDictionary()
        let mapping = mapping.flatten()

        mapping.forEach { key, value in
            if let keyString = String.construct(from: key) {
                result[keyString] = mapping.tag.constructor.any(from: value)
            }
        }
        return result
    }
}

extension Set {
    public static func construct_set(from mapping: Node.Mapping) -> Set<AnyHashable>? {
        return Set<AnyHashable>(mapping.map({ String.construct(from: $0.key)! as AnyHashable }))
    }
}

extension NSMutableSet {
    public static func construct_set(from mapping: Node.Mapping) -> NSMutableSet? {
        let result = NSMutableSet()
        mapping.forEach { key, _ in
            if let keyString = String.construct(from: key) {
                result.add(keyString as AnyHashable)
            }
        }
        return result
    }
}

extension Array {
    public static func construct_seq(from sequence: Node.Sequence) -> [Any] {
        return sequence.map(sequence.tag.constructor.any)
    }

    public static func construct_omap(from sequence: Node.Sequence) -> [(Any, Any)] {
        return sequence.compactMap { subnode -> (Any, Any)? in
            guard let (key, value) = subnode.mapping?.first else { return nil }
            return (sequence.tag.constructor.any(from: key), sequence.tag.constructor.any(from: value))
        }
    }

    public static func construct_pairs(from sequence: Node.Sequence) -> [(Any, Any)] {
        return sequence.compactMap { subnode -> (Any, Any)? in
            guard let (key, value) = subnode.mapping?.first else { return nil }
            return (sequence.tag.constructor.any(from: key), sequence.tag.constructor.any(from: value))
        }
    }
}

extension NSMutableArray {
    public static func construct_seq(from sequence: Node.Sequence) -> NSMutableArray {
        let result = NSMutableArray()
        sequence.forEach { subnode in
            result.add(sequence.tag.constructor.any(from: subnode))
        }
        return result
    }

    public static func construct_omap(from sequence: Node.Sequence) -> NSMutableArray {
        let result = NSMutableArray()
        sequence.forEach { subnode in
            if let (key, value) = subnode.mapping?.first {
                result.add((sequence.tag.constructor.any(from: key), sequence.tag.constructor.any(from: value)))
            }
        }
        return result
    }

    public static func construct_pairs(from sequence: Node.Sequence) -> NSMutableArray {
        let result = NSMutableArray()
        sequence.forEach { subnode in
            if let (key, value) = subnode.mapping?.first {
                result.add((sequence.tag.constructor.any(from: key), sequence.tag.constructor.any(from: value)))
            }
        }
        return result
    }
}

extension String {
    fileprivate func substring(with range: NSRange) -> Substring? {
        guard range.location != NSNotFound else { return nil }
        let utf16lowerBound = utf16.index(utf16.startIndex, offsetBy: range.location)
        let utf16upperBound = utf16.index(utf16lowerBound, offsetBy: range.length)
        guard let lowerBound = utf16lowerBound.samePosition(in: self),
            let upperBound = utf16upperBound.samePosition(in: self)
        else {
            fatalError("unreachable")
        }
        return self[lowerBound..<upperBound]
    }
}

public protocol SexagesimalConvertible: ExpressibleByIntegerLiteral {
    static func create(from string: String) -> Self?

    static func * (lhs: Self, rhs: Self) -> Self

    static func + (lhs: Self, rhs: Self) -> Self
}

extension SexagesimalConvertible {
    fileprivate init?(sexagesimal value: String) {
        guard let value = value.sexagesimal() as Self? else {
            return nil
        }
        self = value
    }
}

extension SexagesimalConvertible where Self: LosslessStringConvertible {
    public static func create(from string: String) -> Self? {
        return Self(string)
    }
}

extension SexagesimalConvertible where Self: FixedWidthInteger {
    public static func create(from string: String) -> Self? {
        return Self(string, radix: 10)
    }
}

extension Double: SexagesimalConvertible {}
extension Float: SexagesimalConvertible {}
extension Int: SexagesimalConvertible {}
extension UInt: SexagesimalConvertible {}
extension Int64: SexagesimalConvertible {}
extension UInt64: SexagesimalConvertible {}

extension String {
    fileprivate func sexagesimal<T>() -> T? where T: SexagesimalConvertible {
        assert(contains(":"))
        var scalar = self

        let sign: T
        if scalar.hasPrefix("-") {
            sign = -1
            scalar = String(scalar.dropFirst())
        } else if scalar.hasPrefix("+") {
            scalar = String(scalar.dropFirst())
            sign = 1
        } else {
            sign = 1
        }
        let components = scalar.components(separatedBy: ":")
        let mappedComponents = components.compactMap(T.create)
        guard mappedComponents.count == components.count else {
            return nil
        }
        let digits = mappedComponents.reversed()
        let (_, value) = digits.reduce((1, 0) as (T, T)) { baseAndValue, digit in
            let value = baseAndValue.1 + (digit * baseAndValue.0)
            let base = baseAndValue.0 * 60
            return (base, value)
        }
        return sign * value
    }
}

extension Constructor {
    public typealias ScalarMap = [Tag.Name: (Node.Scalar) -> Any?]
    public typealias MappingMap = [Tag.Name: (Node.Mapping) -> Any?]
    public typealias SequenceMap = [Tag.Name: (Node.Sequence) -> Any?]

    public func any(from node: Node) -> Any {
        switch node {
        case .scalar(let scalar):
            if let method = scalarMap[node.tag.name], let result = method(scalar) {
                return result
            }
            return String.construct(from: scalar).certain

        case .mapping(let mapping):
            if let method = mappingMap[node.tag.name], let result = method(mapping) {
                return result
            }
            return [AnyHashable: Any].private_construct_mapping(from: mapping)

        case .sequence(let sequence):
            if let method = sequenceMap[node.tag.name], let result = method(sequence) {
                return result
            }
            return [Any].construct_seq(from: sequence)

        case .alias:
            preconditionFailure("Aliases should be resolved before construction")
        }
    }
}

// swiftlint:disable:this file_length
