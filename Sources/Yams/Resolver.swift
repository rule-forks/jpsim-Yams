//
//  Resolver.swift
//  Yams
//
//  Created by Norio Nomura on 12/15/16.
//  Copyright (c) 2016 Yams. All rights reserved.
//

public import Foundation

public final class Resolver: Sendable {
    public struct Rule: Sendable {
        public let tag: Tag.Name
        fileprivate let regexp: NSRegularExpression
        public var pattern: String { return regexp.pattern }

        public init(_ tag: Tag.Name, _ pattern: String) throws {
            self.tag = tag
            self.regexp = try .init(pattern: pattern, options: [])
        }

        fileprivate init(certain tag: Tag.Name, _ string: String) {
            self.tag = tag
            self.regexp = Yams.pattern(string)
        }
    }

    public let rules: [Rule]

    internal init(_ rules: [Rule] = []) { self.rules = rules }

    public func resolveTag(of node: Node) -> Tag.Name {
        switch node {
        case .scalar(let scalar):
            return resolveTag(of: scalar)

        case .mapping(let mapping):
            return resolveTag(of: mapping)

        case .sequence(let sequence):
            return resolveTag(of: sequence)

        case .alias(let alias):
            return resolveTag(of: alias)
        }
    }

    public func appending(_ rule: Rule) -> Resolver {
        return .init(rules + [rule])
    }

    public func appending(_ tag: Tag.Name, _ pattern: String) throws -> Resolver {
        return appending(try Rule(tag, pattern))
    }

    public func replacing(_ rule: Rule) -> Resolver {
        return .init(rules.map { $0.tag == rule.tag ? rule : $0 })
    }

    public func replacing(_ tag: Tag.Name, with pattern: String) throws -> Resolver {
        return .init(try rules.map { $0.tag == tag ? try Rule($0.tag, pattern) : $0 })
    }

    public func removing(_ tag: Tag.Name) -> Resolver {
        return .init(rules.filter({ $0.tag != tag }))
    }

    func resolveTag<T>(of value: T) -> Tag.Name where T: TagResolvable {
        return value.resolveTag(using: self)
    }

    func resolveTag(from string: String) -> Tag.Name {
        for rule in rules where rule.regexp.matches(in: string) {
            return rule.tag
        }
        return .str
    }
}

extension Resolver {
    public static let basic = Resolver()
    public static let `default` = Resolver([.bool, .int, .float, .merge, .null, .timestamp, .value])
}

extension Resolver.Rule {
    public static let bool = Resolver.Rule(
        certain: .bool,
        """
        ^(?:yes|Yes|YES|no|No|NO\
        |true|True|TRUE|false|False|FALSE\
        |on|On|ON|off|Off|OFF)$
        """
    )

    public static let int = Resolver.Rule(
        certain: .int,
        """
        ^(?:[-+]?0b[0-1_]+\
        |[-+]?0o?[0-7_]+\
        |[-+]?(?:0|[1-9][0-9_]*)\
        |[-+]?0x[0-9a-fA-F_]+\
        |[-+]?[1-9][0-9_]*(?::[0-5]?[0-9])+)$
        """
    )

    public static let float = Resolver.Rule(
        certain: .float,
        """
        ^(?:[-+]?(?:[0-9][0-9_]*)(?:\\.[0-9_]*)?(?:[eE][-+]?[0-9]+)?\
        |\\.[0-9_]+(?:[eE][-+][0-9]+)?\
        |[-+]?[0-9][0-9_]*(?::[0-5]?[0-9])+\\.[0-9_]*\
        |[-+]?\\.(?:inf|Inf|INF)\
        |\\.(?:nan|NaN|NAN))$
        """
    )

    public static let merge = Resolver.Rule(certain: .merge, "^(?:<<)$")

    public static let null = Resolver.Rule(
        certain: .null,
        """
        ^(?:~\
        |null|Null|NULL\
        |)$
        """
    )

    public static let timestamp = Resolver.Rule(
        certain: .timestamp,
        """
        ^(?:[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]\
        |[0-9][0-9][0-9][0-9]-[0-9][0-9]?-[0-9][0-9]?\
        (?:[Tt]|[ \\t]+)[0-9][0-9]?\
        :[0-9][0-9]:[0-9][0-9](?:\\.[0-9]*)?\
        (?:[ \\t]*(?:Z|[-+][0-9][0-9]?(?::[0-9][0-9])?))?)$
        """
    )

    public static let value = Resolver.Rule(certain: .value, "^(?:=)$")
}

func pattern(_ string: String) -> NSRegularExpression {
    do {
        return try .init(pattern: string, options: [])
    } catch {
        fatalError("unreachable")
    }
}

extension NSRegularExpression {
    fileprivate func matches(in string: String) -> Bool {
        let range = NSRange(location: 0, length: string.utf16.count)
        if let match = firstMatch(in: string, options: [], range: range) {
            return match.range.location != NSNotFound
        }
        return false
    }
}
