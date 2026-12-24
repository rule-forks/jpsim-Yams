//
//  RedundancyAliasingStrategy.swift
//  Yams
//
//  Created by Adora Lynch on 8/15/24.
//  Copyright (c) 2024 Yams. All rights reserved.
//

public enum RedundancyAliasingOutcome {
    case anchor(Anchor)
    case alias(Anchor)
    case none
}

public protocol RedundancyAliasingStrategy: AnyObject {

    func alias(for encodable: any Encodable) throws -> RedundancyAliasingOutcome

    func releaseAnchorReferences() throws

    func remit(anchor: Anchor) throws
}

public class HashableAliasingStrategy: RedundancyAliasingStrategy {
    private var hashesToAliases: [AnyHashable: Anchor] = [:]

    let uniqueAliasProvider = UniqueAliasProvider()

    public init() {}
}

public class StrictEncodableAliasingStrategy: RedundancyAliasingStrategy {
    private var codedToAliases: [String: Anchor] = [:]

    let uniqueAliasProvider = UniqueAliasProvider()

    public init() {}

    private let encoder = YAMLEncoder()
}

public final class UniqueAliasProvider {
    private var counter = 0
    private var issuedAnchorNames: Set<String> = []
    private var issuedAnchors: [ObjectIdentifier: Anchor] = [:]

    public init() {}
}

extension CodingUserInfoKey {
    internal static let redundancyAliasingStrategyKey = Self(rawValue: "redundancyAliasingStrategy").certain
}

extension Dictionary where Value: AnyObject {

    fileprivate func removing(keysForValue: Value) -> Self {
        var mutable = Self(minimumCapacity: self.count)
        for (key, value) in self where value !== keysForValue {
            mutable[key] = value
        }
        return mutable
    }

    fileprivate mutating func remove(keysForValue value: Value) {
        self = self.removing(keysForValue: value)
    }
}

extension HashableAliasingStrategy {

    public func alias(for encodable: any Encodable) throws -> RedundancyAliasingOutcome {
        guard let hashable = encodable as? any Hashable & Encodable else {
            return .none
        }
        return try alias(for: hashable)
    }

    private func alias(for hashable: any Hashable & Encodable) throws -> RedundancyAliasingOutcome {
        let anyHashable = AnyHashable(hashable)
        if let existing = hashesToAliases[anyHashable] { return .alias(existing) }
        let newAlias = uniqueAliasProvider.uniqueAlias(for: hashable)
        hashesToAliases[anyHashable] = newAlias
        return .anchor(newAlias)
    }

    public func releaseAnchorReferences() throws {
        hashesToAliases.removeAll()
        uniqueAliasProvider.releaseAnchorReferences()
    }

    public func remit(anchor: Anchor) throws {
        hashesToAliases.remove(keysForValue: anchor)
        uniqueAliasProvider.remit(anchor: anchor)
    }
}

extension StrictEncodableAliasingStrategy {

    public func alias(for encodable: any Encodable) throws -> RedundancyAliasingOutcome {
        let coded = try encoder.encode(encodable)
        if let existing = codedToAliases[coded] { return .alias(existing) }
        let newAlias = uniqueAliasProvider.uniqueAlias(for: encodable)
        codedToAliases[coded] = newAlias
        return .anchor(newAlias)
    }

    public func releaseAnchorReferences() throws {
        codedToAliases.removeAll()
        uniqueAliasProvider.releaseAnchorReferences()
    }

    public func remit(anchor: Anchor) throws {
        codedToAliases.remove(keysForValue: anchor)
        uniqueAliasProvider.remit(anchor: anchor)
    }
}

extension UniqueAliasProvider {

    public func uniqueAlias(for encodable: any Encodable) -> Anchor {
        if let anchorProviding = encodable as? any YamlAnchorProviding,
            let anchor = anchorProviding.yamlAnchor
        {
            if !issuedAnchorNames.contains(anchor.text) {
                return issue(anchor: anchor)
            }
        }

        return uniqueAlias(preferredAnchor: nil)
    }

    public func uniqueAlias(preferredAnchor: Anchor?) -> Anchor {
        guard let preferredAnchor else {
            return uniqueNumericAlias()
        }

        guard issuedAnchorNames.contains(preferredAnchor.text) else {
            return issue(anchor: preferredAnchor)
        }

        var suffix = 2
        while issuedAnchorNames.contains("\(preferredAnchor.text)_\(suffix)") {
            suffix += 1
        }
        return issue(anchor: Anchor(rawValue: "\(preferredAnchor.text)_\(suffix)"))
    }

    public func releaseAnchorReferences() {
        issuedAnchorNames.removeAll()
        issuedAnchors.removeAll()
    }

    public func remit(anchor: Anchor) {
        guard let issuedAnchor = issuedAnchors[ObjectIdentifier(anchor)], issuedAnchor === anchor else {
            return
        }
        issuedAnchors.removeValue(forKey: ObjectIdentifier(anchor))
        issuedAnchorNames.remove(anchor.text)
    }

    private func uniqueNumericAlias() -> Anchor {
        repeat {
            counter += 1
        } while issuedAnchorNames.contains(String(counter))
        return issue(anchor: Anchor(rawValue: String(counter)))
    }

    private func issue(anchor: Anchor) -> Anchor {
        issuedAnchorNames.insert(anchor.text)
        issuedAnchors[ObjectIdentifier(anchor)] = anchor
        return anchor
    }
}
