//
//  YamlError.swift
//  Yams
//
//  Created by JP Simard on 2016-11-19.
//  Copyright (c) 2016 Yams. All rights reserved.
//

public import Foundation

public enum YamlError: Swift.Error {
    case no

    case memory

    case reader(problem: String, offset: Int?, value: Int32, yaml: String)

    case scanner(context: Context?, problem: String, Mark, yaml: String)

    case parser(context: Context?, problem: String, Mark, yaml: String)

    case composer(context: Context?, problem: String, Mark, yaml: String)

    case writer(problem: String)

    case emitter(problem: String)

    case representer(problem: String)

    case dataCouldNotBeDecoded(encoding: String.Encoding)

    case duplicatedKeysInMapping(duplicates: [String], context: Context)

    public struct Context: CustomStringConvertible, Sendable {
        public let text: String
        public let mark: Mark
        public var description: String {
            return text + " in line \(mark.line), column \(mark.column)\n"
        }
    }
}

extension YamlError: CustomStringConvertible {
    public var description: String {
        switch self {
        case .no:
            return "No error is produced"

        case .memory:
            return "Memory error"

        case .reader(let problem, let offset, let value, let yaml):
            guard let (line, column, contents) = offset.flatMap(yaml.lineNumberColumnAndContents(at:)) else {
                return "\(problem) at offset: \(String(describing: offset)), value: \(value)"
            }
            let mark = Mark(line: line + 1, column: column + 1)
            return "\(mark): error: reader: \(problem):\n" + contents.endingWithNewLine
                + String(repeating: " ", count: column) + "^"

        case .scanner(let context, let problem, let mark, let yaml):
            return "\(mark): error: scanner: \(context?.description ?? "")\(problem):\n" + mark.snippet(from: yaml)

        case .parser(let context, let problem, let mark, let yaml):
            return "\(mark): error: parser: \(context?.description ?? "")\(problem):\n" + mark.snippet(from: yaml)

        case .composer(let context, let problem, let mark, let yaml):
            return "\(mark): error: composer: \(context?.description ?? "")\(problem):\n" + mark.snippet(from: yaml)

        case .writer(let problem), .emitter(let problem), .representer(let problem):
            return problem

        case .dataCouldNotBeDecoded(let encoding):
            return "String could not be decoded from data using '\(encoding)' encoding"

        case .duplicatedKeysInMapping(let duplicates, let context):
            let duplicateKeys = duplicates.sorted().map { "'\($0)'" }.joined(separator: ", ")
            return """
                Parser: expected all keys to be unique but found the following duplicated key(s): \(duplicateKeys).
                Context:
                \(context.description)
                """

        }
    }
}
