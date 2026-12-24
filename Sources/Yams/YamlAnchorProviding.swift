//
//  YamlAnchorProviding.swift
//  Yams
//
//  Created by Adora Lynch on 8/15/24.
//  Copyright (c) 2024 Yams. All rights reserved.
//

public protocol YamlAnchorProviding {
    var yamlAnchor: Anchor? { get }
}

extension Node {
    static var anchorKeyNode: Self { .scalar(.init("yamlAnchor")) }
}
