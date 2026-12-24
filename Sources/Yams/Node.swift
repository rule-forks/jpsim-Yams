//
//  Node.swift
//  Yams
//
//  Created by Norio Nomura on 12/15/16.
//  Copyright (c) 2016 Yams. All rights reserved.
//

public import Foundation

public enum Node: Hashable {
    case scalar(Scalar)
    case mapping(Mapping)
    case sequence(Sequence)
    case alias(Alias)
}

extension Node {
    public init(
        _ string: String,
        _ tag: Tag = .implicit,
        _ style: Scalar.Style = .any,
        _ anchor: Anchor? = nil
    ) {
        self = .scalar(.init(string, tag, style, nil, anchor))
    }

    public init(
        _ pairs: [(Node, Node)],
        _ tag: Tag = .implicit,
        _ style: Mapping.Style = .any,
        _ anchor: Anchor? = nil
    ) {
        self = .mapping(.init(pairs, tag, style, nil, anchor))
    }

    public init(
        _ nodes: [Node],
        _ tag: Tag = .implicit,
        _ style: Sequence.Style = .any,
        _ anchor: Anchor? = nil
    ) {
        self = .sequence(.init(nodes, tag, style, nil, anchor))
    }
}

extension Node {
    public var tag: Tag {
        switch self {
        case .scalar(let scalar): return scalar.resolvedTag
        case .mapping(let mapping): return mapping.resolvedTag
        case .sequence(let sequence): return sequence.resolvedTag
        case .alias(let alias): return alias.resolvedTag
        }
    }

    public var mark: Mark? {
        switch self {
        case .scalar(let scalar): return scalar.mark
        case .mapping(let mapping): return mapping.mark
        case .sequence(let sequence): return sequence.mark
        case .alias(let alias): return alias.mark
        }
    }

    public var anchor: Anchor? {
        switch self {
        case .scalar(let scalar): return scalar.anchor
        case .mapping(let mapping): return mapping.anchor
        case .sequence(let sequence): return sequence.anchor
        case .alias(let alias): return alias.anchor
        }
    }

    public var any: Any {
        return tag.constructor.any(from: self)
    }

    public var string: String? {
        return String.construct(from: self)
    }

    public var bool: Bool? {
        return scalar.flatMap(Bool.construct)
    }

    public var float: Double? {
        return scalar.flatMap(Double.construct)
    }

    public var null: NSNull? {
        return scalar.flatMap(NSNull.construct)
    }

    public var int: Int? {
        return scalar.flatMap(Int.construct)
    }

    public var binary: Data? {
        return scalar.flatMap(Data.construct)
    }

    public var timestamp: Date? {
        return scalar.flatMap(Date.construct)
    }

    public var uuid: UUID? {
        return scalar.flatMap(UUID.construct)
    }

    public func array() -> [Node] {
        return sequence.map(Array.init) ?? []
    }

    public func array<Type: ScalarConstructible>(of type: Type.Type = Type.self) -> [Type] {
        return sequence?.compactMap { $0.scalar.flatMap(type.construct) } ?? []
    }

    public subscript(node: Node) -> Node? {
        get {
            switch self {
            case .scalar, .alias: return nil

            case .mapping(let mapping):
                return mapping[node]

            case .sequence(let sequence):
                guard let index = node.int, sequence.indices ~= index else { return nil }
                return sequence[index]
            }
        }
        set {
            guard let newValue else { return }
            switch self {
            case .scalar, .alias: return

            case .mapping(var mapping):
                mapping[node] = newValue
                self = .mapping(mapping)

            case .sequence(var sequence):
                guard let index = node.int, sequence.indices ~= index else { return }
                sequence[index] = newValue
                self = .sequence(sequence)
            }
        }
    }

    public subscript(representable: any NodeRepresentable) -> Node? {
        get {
            guard let node = try? representable.represented() else { return nil }
            return self[node]
        }
        set {
            guard let node = try? representable.represented() else { return }
            self[node] = newValue
        }
    }

    public subscript(string: String) -> Node? {
        get {
            return self[Node(string, tag.copy(with: .implicit))]
        }
        set {
            self[Node(string, tag.copy(with: .implicit))] = newValue
        }
    }
}

extension Node: Comparable {
    public static func < (lhs: Node, rhs: Node) -> Bool {
        switch (lhs, rhs) {
        case (.scalar(let lhs), .scalar(let rhs)):
            return lhs < rhs

        case (.mapping(let lhs), .mapping(let rhs)):
            return lhs < rhs

        case (.sequence(let lhs), .sequence(let rhs)):
            return lhs < rhs

        default:
            return false
        }
    }
}

extension Array where Element: Comparable {
    static func < (lhs: Array, rhs: Array) -> Bool {
        for (lhs, rhs) in zip(lhs, rhs) {
            if lhs < rhs {
                return true
            } else if lhs > rhs {
                return false
            }
        }
        return lhs.count < rhs.count
    }
}

extension Node: ExpressibleByArrayLiteral {
    public init(arrayLiteral elements: Node...) {
        self = .sequence(.init(elements))
    }

    public init(arrayLiteral elements: Node..., style: Sequence.Style) {
        self = .sequence(.init(elements, .implicit, style))
    }
}

extension Node: ExpressibleByDictionaryLiteral {
    public init(dictionaryLiteral elements: (Node, Node)...) {
        self = Node(elements)
    }

    public init(dictionaryLiteral elements: (Node, Node)..., style: Mapping.Style) {
        self = Node(elements, .implicit, style)
    }
}

extension Node: ExpressibleByFloatLiteral {
    public init(floatLiteral value: Double) {
        self.init(String(value), Tag(.float))
    }
}

extension Node: ExpressibleByIntegerLiteral {
    public init(integerLiteral value: Int) {
        self.init(String(value), Tag(.int))
    }
}

extension Node: ExpressibleByStringLiteral {
    public init(stringLiteral value: String) {
        self.init(value)
    }
}

extension Node {

    var isScalar: Bool {
        if case .scalar = self {
            return true
        }
        return false
    }

    var isMapping: Bool {
        if case .mapping = self {
            return true
        }
        return false
    }

    var isSequence: Bool {
        if case .sequence = self {
            return true
        }
        return false
    }

    func setting(anchor: Anchor) -> Self {
        switch self {
        case .mapping(var mapping):
            mapping.anchor = anchor
            return .mapping(mapping)

        case .sequence(var sequence):
            sequence.anchor = anchor
            return .sequence(sequence)

        case .scalar(var scalar):
            scalar.anchor = anchor
            return .scalar(scalar)

        case .alias(var alias):
            alias.anchor = anchor
            return .alias(alias)
        }
    }

    func setting(tag: Tag) -> Self {
        switch self {
        case .mapping(var mapping):
            mapping.tag = tag
            return .mapping(mapping)

        case .sequence(var sequence):
            sequence.tag = tag
            return .sequence(sequence)

        case .scalar(var scalar):
            scalar.tag = tag
            return .scalar(scalar)

        case .alias(var alias):
            alias.tag = tag
            return .alias(alias)
        }
    }
}
