//
//  YamlTagProviding.swift
//  Yams
//
//  Created by Adora Lynch on 9/5/24.
//  Copyright (c) 2024 Yams. All rights reserved.
//

public protocol YamlTagProviding {
    var yamlTag: Tag? { get }
}

extension Node {
    static var tagKeyNode: Self { .scalar(.init("yamlTag")) }
}
