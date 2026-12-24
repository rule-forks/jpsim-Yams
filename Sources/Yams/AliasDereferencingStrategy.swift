//
//  AliasDereferencingStrategy.swift
//  Yams
//
//  Created by Adora Lynch on 8/9/24.
//  Copyright (c) 2024 Yams. All rights reserved.
//

public protocol AliasDereferencingStrategy: AnyObject {
    typealias Value = (any Decodable)
    subscript(_ key: Anchor) -> Value? { get set }
}

extension CodingUserInfoKey {
    internal static let aliasDereferencingStrategy = Self(rawValue: "aliasDereferencingStrategy").certain
}
