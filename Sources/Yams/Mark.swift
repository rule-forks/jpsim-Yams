//
//  Mark.swift
//  Yams
//
//  Created by Norio Nomura on 4/11/17.
//  Copyright (c) 2017 Yams. All rights reserved.
//

public struct Mark: Sendable {
    public let line: Int
    public let column: Int
}

extension Mark: CustomStringConvertible {
    public var description: String { return "\(line):\(column)" }
}

extension Mark {
    public func snippet(from yaml: String) -> String {
        let contents = yaml.substring(at: line - 1)
        let columnInUTF16 = contents.scalars.prefix(max(column - 1, 0)).reduce(into: 0) { $0 += UTF16.width($1) }
        return contents.endingWithNewLine + String(repeating: " ", count: columnInUTF16) + "^"
    }
}
