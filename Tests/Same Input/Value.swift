import Foundation

indirect enum Value {
    case null
    case bool(Bool)
    case int(Int)
    case double(Double)
    case date(Date)
    case string(String)
    case array([Value])
    case object([String: Value])
}

extension Value: Codable {
    struct Key: CodingKey {
        let stringValue: String
        var intValue: Int? { nil }
        init(_ name: String) { stringValue = name }
        init(stringValue: String) { self.init(stringValue) }
        init?(intValue: Int) { nil }
    }

    init(from decoder: any Decoder) throws {
        if let container = try? decoder.container(keyedBy: Key.self) {
            var object: [String: Value] = [:]
            for key in container.allKeys { object[key.stringValue] = try container.decode(Value.self, forKey: key) }
            self = .object(object)
        } else if var container = try? decoder.unkeyedContainer() {
            var array: [Value] = []
            while !container.isAtEnd { array.append(try container.decode(Value.self)) }
            self = .array(array)
        } else {
            let container = try decoder.singleValueContainer()
            if container.decodeNil() { self = .null }
            else if let bool = try? container.decode(Bool.self) { self = .bool(bool) }
            else if let int = try? container.decode(Int.self) { self = .int(int) }
            else if let double = try? container.decode(Double.self) { self = .double(double) }
            else if let date = try? container.decode(Date.self) { self = .date(date) }
            else { self = .string(try container.decode(String.self)) }
        }
    }

    func encode(to encoder: any Encoder) throws {
        switch self {
        case .array(let array):
            var container = encoder.unkeyedContainer()
            for value in array { try container.encode(value) }
        case .object(let object):
            var container = encoder.container(keyedBy: Key.self)
            for (name, value) in object.sorted(by: { $0.key < $1.key }) { try container.encode(value, forKey: Key(name)) }
        case .null:
            var container = encoder.singleValueContainer()
            try container.encodeNil()
        case .bool(let value):
            var container = encoder.singleValueContainer()
            try container.encode(value)
        case .int(let value):
            var container = encoder.singleValueContainer()
            try container.encode(value)
        case .double(let value):
            var container = encoder.singleValueContainer()
            try container.encode(value)
        case .date(let value):
            var container = encoder.singleValueContainer()
            try container.encode(value)
        case .string(let value):
            var container = encoder.singleValueContainer()
            try container.encode(value)
        }
    }

    init(_ random: inout Random, _ spelled: (String) -> String, depth: Int = 0) {
        switch random.number(0...(depth > 3 ? 11 : 17)) {
        case 0: self = .null
        case 1: self = .bool(random.chance(50))
        case 2, 3: self = .int(random.pick([0, 7, -1, 42, 123_456_789, Int.max, Int.min]))
        case 4: self = .double(random.pick([0, -0.0, 0.1, 1e300, 5e-324, .infinity, -.infinity, .nan, 1.5e7, 100]))
        case 5: self = .date(Date(timeIntervalSinceReferenceDate: Double(random.number(-4_000_000_000...4_000_000_000)) / Double(random.pick([1, 8, 1000]))))
        case 6...11: self = .string(spelled(Document.string(&random)))
        case 12...14: self = .array((0..<random.number(0...4)).map { _ in Value(&random, spelled, depth: depth + 1) })
        default:
            var object: [String: Value] = [:]
            for _ in 0..<random.number(0...4) { object[spelled(Document.string(&random))] = Value(&random, spelled, depth: depth + 1) }
            self = .object(object)
        }
    }
}
