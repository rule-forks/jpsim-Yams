//
//  Node.Scalar.swift
//  Yams
//
//  Created by Norio Nomura on 2/24/17.
//  Copyright (c) 2016 Yams. All rights reserved.
//

// MARK: Node+Scalar

extension Node {
    public struct Scalar {
        public var string: String {
            didSet {
                tag = .implicit
            }
        }
        public var tag: Tag
        public var style: Style
        public var mark: Mark?
        public weak var anchor: Anchor?

        public enum Style: UInt32 {
            case any = 0
            case plain

            case singleQuoted
            case doubleQuoted

            case literal
            case folded
        }

        public init(
            _ string: String,
            _ tag: Tag = .implicit,
            _ style: Style = .any,
            _ mark: Mark? = nil,
            _ anchor: Anchor? = nil
        ) {
            self.string = string
            self.tag = tag
            self.style = style
            self.mark = mark
            self.anchor = anchor
        }
    }

    public var scalar: Scalar? {
        get {
            if case .scalar(let scalar) = self {
                return scalar
            }
            return nil
        }
        set {
            if let newValue {
                self = .scalar(newValue)
            }
        }
    }

    public var alias: Alias? {
        get {
            if case .alias(let alias) = self {
                return alias
            }
            return nil
        }
        set {
            if let newValue {
                self = .alias(newValue)
            }
        }
    }
}

extension Node.Scalar: Comparable {
    public static func < (lhs: Node.Scalar, rhs: Node.Scalar) -> Bool {
        return lhs.string < rhs.string
    }
}

extension Node.Scalar: Equatable {
    public static func == (lhs: Node.Scalar, rhs: Node.Scalar) -> Bool {
        return lhs.string == rhs.string && lhs.resolvedTag == rhs.resolvedTag
    }
}

extension Node.Scalar: Hashable {
    public func hash(into hasher: inout Hasher) {
        hasher.combine(string)
        hasher.combine(resolvedTag)
    }
}

extension Node.Scalar: TagResolvable {
    static let defaultTagName = Tag.Name.str
    func resolveTag(using resolver: Resolver) -> Tag.Name {
        return tag.name == .implicit ? resolver.resolveTag(from: string) : tag.name
    }
}
