//
//  Node.Alias.swift
//  Yams
//
//  Created by Adora Lynch on 8/19/24.
//  Copyright (c) 2024 Yams. All rights reserved.
//

// MARK: Node+Alias

extension Node {
    public struct Alias {
        public var anchor: Anchor
        public var tag: Tag
        public var mark: Mark?

        public init(_ anchor: Anchor, _ tag: Tag = .implicit, _ mark: Mark? = nil) {
            self.anchor = anchor
            self.tag = tag
            self.mark = mark
        }
    }
}

extension Node.Alias: Comparable {
    public static func < (lhs: Node.Alias, rhs: Node.Alias) -> Bool {
        lhs.anchor.text < rhs.anchor.text
    }
}

extension Node.Alias: Equatable {
    public static func == (lhs: Node.Alias, rhs: Node.Alias) -> Bool {
        lhs.anchor == rhs.anchor
    }
}

extension Node.Alias: Hashable {
    public func hash(into hasher: inout Hasher) {
        hasher.combine(anchor)
    }
}

extension Node.Alias: TagResolvable {
    static let defaultTagName = Tag.Name.implicit
}
