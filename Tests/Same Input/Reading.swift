import Foundation
import Yams

enum Reading {
    static func nodes(_ parser: Parser) throws -> String {
        var roots: [String] = []
        do {
            while let root = try parser.nextRoot() { roots.append(described(root)) }
        } catch {
            throw Refusal(given: roots, error: error)
        }
        return roots.joined(separator: "\n---\n")
    }

    static func objects(_ yaml: String) throws -> String {
        var sequence = try load_all(yaml: yaml)
        var objects: [String] = []
        while let object = sequence.next() { objects.append(described(object)) }
        if let error = sequence.error { throw Refusal(given: objects, error: error) }
        return objects.joined(separator: "\n---\n")
    }

    static func values(_ yaml: String) throws -> String {
        try described(YAMLDecoder().decode(Value.self, from: yaml))
    }

    static func described(_ node: Node) -> String {
        let mark = node.mark.map { "\($0.line):\($0.column)" } ?? "-"
        let anchor = node.anchor.map { "&\($0.rawValue) " } ?? ""
        let head = "\(mark) \(anchor)\(node.tag.description) "
        switch node {
        case .scalar(let scalar):
            return head + "\(scalar.style) \(scalar.string.debugDescription)"
        case .sequence(let sequence):
            return head + "\(sequence.style) [" + sequence.map(described).joined(separator: ", ") + "]"
        case .mapping(let mapping):
            return head + "\(mapping.style) {" + mapping.map { described($0.key) + ": " + described($0.value) }.joined(separator: ", ") + "}"
        case .alias(let alias):
            return head + "*\(alias.anchor.rawValue)"
        }
    }

    static func described(_ object: Any) -> String {
        switch object {
        case let object as [Any]:
            return "[" + object.map(described).joined(separator: ", ") + "]"
        case let object as [AnyHashable: Any]:
            return "{" + object.map { described($0.key.base) + ": " + described($0.value) }.sorted().joined(separator: ", ") + "}"
        case let object as Set<AnyHashable>:
            return "set {" + object.map { described($0.base) }.sorted().joined(separator: ", ") + "}"
        case let object as Date:
            return "Date \(object.timeIntervalSinceReferenceDate)"
        case let object as Data:
            return "Data \(object.base64EncodedString())"
        case let object as String:
            return object.debugDescription
        case is NSNull:
            return "null"
        case let object as (Any, Any):
            return "(\(described(object.0)), \(described(object.1)))"
        default:
            return "\(type(of: object)) \(object)"
        }
    }

    static func described(_ value: Value) -> String {
        switch value {
        case .null: return "null"
        case .bool(let bool): return "\(bool)"
        case .int(let int): return "int \(int)"
        case .double(let double): return "double \(double)"
        case .date(let date): return "date \(date.timeIntervalSinceReferenceDate)"
        case .string(let string): return string.debugDescription
        case .array(let array): return "[" + array.map(described).joined(separator: ", ") + "]"
        case .object(let object): return "{" + object.map { $0.debugDescription + ": " + described($1) }.sorted().joined(separator: ", ") + "}"
        }
    }
}
