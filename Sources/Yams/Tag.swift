//
//  Tag.swift
//  Yams
//
//  Created by Norio Nomura on 12/15/16.
//  Copyright (c) 2016 Yams. All rights reserved.
//

public final class Tag {
    public struct Name: RawRepresentable, Hashable, Sendable {
        public let rawValue: String
        public init(rawValue: String) {
            self.rawValue = rawValue
        }
    }

    public static var implicit: Tag {
        return Tag(.implicit)
    }

    public init(
        _ name: Name,
        _ resolver: Resolver = .default,
        _ constructor: Constructor = .default
    ) {
        self.resolver = resolver
        self.constructor = constructor
        self.name = name
    }

    public func copy(with name: Name? = nil, resolver: Resolver? = nil, constructor: Constructor? = nil) -> Tag {
        return .init(name ?? self.name, resolver ?? self.resolver, constructor ?? self.constructor)
    }

    let constructor: Constructor
    var name: Name

    fileprivate func resolved<T>(with value: T) -> Tag where T: TagResolvable {
        if name == .implicit {
            name = resolver.resolveTag(of: value)
        } else if name == .nonSpecific {
            name = T.defaultTagName
        }
        return self
    }

    private let resolver: Resolver
}

extension Tag.Name {
    internal var text: String { rawValue }
}

extension Tag: CustomStringConvertible {
    public var description: String {
        return name.text
    }
}

extension Tag: Hashable {
    public func hash(into hasher: inout Hasher) {
        hasher.combine(name)
    }

    public static func == (lhs: Tag, rhs: Tag) -> Bool {
        return lhs.name == rhs.name
    }
}

extension Tag: RawRepresentable {
    public convenience init?(rawValue: String) {
        self.init(stringLiteral: rawValue)
    }
    public var rawValue: String {
        name.text
    }
}

extension Tag: Codable {}

extension Tag: ExpressibleByStringLiteral {
    public convenience init(stringLiteral value: String) {
        self.init(.init(rawValue: value))
    }
}

extension Tag.Name: ExpressibleByStringLiteral {
    public init(stringLiteral value: String) {
        self.rawValue = value
    }
}

extension Tag.Name: Codable {}

extension Tag.Name {
    public static let implicit: Tag.Name = ""
    public static let nonSpecific: Tag.Name = "!"

    public static let str: Tag.Name = "tag:yaml.org,2002:str"
    public static let seq: Tag.Name = "tag:yaml.org,2002:seq"
    public static let map: Tag.Name = "tag:yaml.org,2002:map"
    public static let bool: Tag.Name = "tag:yaml.org,2002:bool"
    public static let float: Tag.Name = "tag:yaml.org,2002:float"
    public static let null: Tag.Name = "tag:yaml.org,2002:null"
    public static let int: Tag.Name = "tag:yaml.org,2002:int"
    public static let binary: Tag.Name = "tag:yaml.org,2002:binary"
    public static let merge: Tag.Name = "tag:yaml.org,2002:merge"
    public static let omap: Tag.Name = "tag:yaml.org,2002:omap"
    public static let pairs: Tag.Name = "tag:yaml.org,2002:pairs"
    public static let set: Tag.Name = "tag:yaml.org,2002:set"
    public static let timestamp: Tag.Name = "tag:yaml.org,2002:timestamp"
    public static let value: Tag.Name = "tag:yaml.org,2002:value"
    public static let yaml: Tag.Name = "tag:yaml.org,2002:yaml"
}

protocol TagResolvable {
    var tag: Tag { get }
    static var defaultTagName: Tag.Name { get }
    func resolveTag(using resolver: Resolver) -> Tag.Name
}

extension TagResolvable {
    var resolvedTag: Tag {
        return tag.resolved(with: self)
    }

    func resolveTag(using resolver: Resolver) -> Tag.Name {
        return tag.name == .implicit ? Self.defaultTagName : tag.name
    }
}
