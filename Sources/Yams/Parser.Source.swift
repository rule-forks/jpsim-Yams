internal import Lexer
internal import Ordinal
internal import Text
internal import YAML

extension Parser {
    struct Source {
        let yaml: String
        let octets: [UInt8]

        init(yaml: String, octets: [UInt8]) {
            self.yaml = yaml
            self.octets = octets
        }

        init(_ yaml: String) {
            self.init(yaml: yaml, octets: Array(yaml.utf8))
        }
    }
}

extension Parser.Source {
    typealias Event = YAML.Serialization.Event

    struct Start {
        var octet = 0
        var mark: Mark?
        var isNonSpecific = false
    }

    func rest(from octet: Int) -> (text: String, source: Self) {
        func isKept(_ octet: UInt8) -> Bool { Self.isSeparator(octet) }
        let end = octets[octet...]
        let text = String(decoding: octets[..<octet].map { isKept($0) ? $0 : 0x20 } + end, as: UTF8.self)
        let marked = octets[..<octet].map { isKept($0) || $0 & 0xC0 == 0x80 ? $0 : 0x20 } + end
        return (text, Self(yaml: yaml, octets: marked))
    }

    var readerError: YamlError? {
        var offset = 0
        for scalar in yaml.scalars {
            switch scalar.value {
            case 0x09, 0x0A, 0x0D, 0x20...0x7E, 0x85, 0xA0...0xD7FF, 0xE000...0xFFFD, 0x10000...0x10FFFF:
                offset += UTF8.width(scalar)

            default:
                let index = yaml.utf8.index(yaml.utf8.startIndex, offsetBy: offset).samePosition(in: yaml)
                return .reader(
                    problem: "control characters are not allowed",
                    offset: index.map { yaml.distance(from: yaml.startIndex, to: $0) },
                    value: Int32(bitPattern: scalar.value),
                    yaml: yaml
                )
            }
        }
        return nil
    }

    func start(of event: Event, after previous: Event?, inFlow isInFlow: Bool) -> Start {
        guard let node = event.node else { return Start() }
        var start = Start()
        var octet = node.position.octet
        if node.isPropertyPossible {
            let floor = previous.map { min(end(of: $0), octet) } ?? 0
            while let token = property(before: octet, after: floor) {
                octet = token.lowerBound
                if token.count == 1 { start.isNonSpecific = true }
            }
        }
        start.octet = octet
        if octet < node.position.octet {
            start.mark = mark(at: octet)
        } else if event.plainText?.isEmpty == true {
            let isSecond = previous?.plainText?.isEmpty == true && previous?.node?.position.octet == octet
            start.mark = isInFlow ? nil : isSecond ? mark(ofTokenFrom: octet) : mark(ofEmptyAt: octet, after: previous.map(end) ?? 0)
        }
        return start
    }

    private func mark(ofEmptyAt octet: Int, after floor: Int) -> Mark {
        var end = octet
        while end > 0, Self.isBlank(octets[end - 1]) { end -= 1 }
        let isMarker =
            end >= 3 && octets[(end - 3)..<end].allSatisfy { $0 == UInt8(ascii: "-") }
            && (end == 3 || Self.isBreak(octets[end - 4]))
        if end > floor, !isMarker, [UInt8(ascii: "-"), UInt8(ascii: ":"), UInt8(ascii: "?")].contains(octets[end - 1]) {
            return mark(at: end)
        }
        return mark(ofTokenFrom: octet)
    }

    func mark(ofTokenFrom octet: Int) -> Mark {
        var index = octet
        while index < octets.count {
            if octets[index] == UInt8(ascii: "#") {
                while index < octets.count, !Self.isBreak(octets[index]) { index += 1 }
            } else if Self.isSeparator(octets[index]) {
                index += 1
            } else {
                return mark(at: index)
            }
        }
        let end = mark(at: octets.count)
        return end.column == 1 ? end : Mark(line: end.line + 1, column: 1)
    }

    func isAfterProperty(_ octet: Int, before error: YamlError) -> Bool {
        guard octet > 0, let token = property(before: octet, after: 0) else { return false }
        if Self.isSeparator(octets[octet - 1]) {
            if case .parser(nil, "did not find expected <document start>", _, _) = error { return true }
            return false
        }
        return octets[token.lowerBound] == UInt8(ascii: "&") && token.count > 1 && octet < octets.count
            && [UInt8(ascii: ","), UInt8(ascii: "]"), UInt8(ascii: "}")].contains(octets[octet])
    }

    private func property(before end: Int, after floor: Int) -> Range<Int>? {
        var end = end
        while true {
            var isLineEnd = false
            while end > floor, Self.isSeparator(octets[end - 1]) {
                end -= 1
                if Self.isBreak(octets[end]) { isLineEnd = true }
            }
            guard end > floor else { return nil }
            guard isLineEnd else { break }
            var line = end
            while line > floor, !Self.isBreak(octets[line - 1]) { line -= 1 }
            let comment = (line..<end).first { index in
                octets[index] == UInt8(ascii: "#") && (index == line || Self.isSeparator(octets[index - 1]))
            }
            guard let comment else { break }
            end = comment
        }
        var start = end
        while start > floor, !Self.isSeparator(octets[start - 1]) { start -= 1 }
        while start < end, Self.isIndicator(octets[start]) { start += 1 }
        guard start < end, octets[start] == UInt8(ascii: "&") || octets[start] == UInt8(ascii: "!") else { return nil }
        return start..<end
    }

    func mark(at offset: Int) -> Mark {
        var line = 1
        var start = 0
        var index = 0
        while index < offset {
            let octet = octets[index]
            index += 1
            guard Self.isBreak(octet) else { continue }
            if octet == 0x0D, index < offset, octets[index] == 0x0A { index += 1 }
            line += 1
            start = index
        }
        let column = octets[start..<offset].reduce(into: 1) { $0 += $1 & 0xC0 == 0x80 ? 0 : 1 }
        return Mark(line: line, column: column)
    }

    static func isBreak(_ octet: UInt8) -> Bool { octet == 0x0A || octet == 0x0D }

    static func isBlank(_ octet: UInt8) -> Bool { octet == 0x20 || octet == 0x09 }

    static func isSeparator(_ octet: UInt8) -> Bool { isBreak(octet) || isBlank(octet) }

    private static func isIndicator(_ octet: UInt8) -> Bool {
        [UInt8(ascii: "["), UInt8(ascii: "{"), UInt8(ascii: ","), UInt8(ascii: "]"), UInt8(ascii: "}"), UInt8(ascii: ":")].contains(octet)
    }
}

extension Parser.Source {
    func divided(_ events: [Event]) -> ([Event], Int?)? {
        guard events.count == 3, case .scalar(let content, let anchor, let tag, let style, let position) = events[1],
            style == .literal || style == .folded, !content.isEmpty
        else { return nil }
        var index = position.octet
        while index < octets.count, !Self.isBreak(octets[index]) { index += 1 }
        let header = octets[position.octet..<index].prefix { !Self.isBlank($0) }
        guard !header.contains(where: { (0x31...0x39).contains($0) }) else { return nil }
        var breaks = 0
        while index < octets.count, Self.isSeparator(octets[index]) {
            if octets[index] == 0x0D, index + 1 < octets.count, octets[index + 1] == 0x0A { index += 1 }
            if Self.isBreak(octets[index]) { breaks += 1 }
            index += 1
        }
        guard index < octets.count, Self.isBreak(octets[index - 1]) else { return nil }
        let kept = header.contains(UInt8(ascii: "+")) ? String(repeating: "\n", count: breaks - 1) : ""
        var events = events
        events[1] = .scalar(content: kept, anchor: anchor, tag: tag, style: style, mark: position)
        while index < octets.count, octets[index] == UInt8(ascii: "#") {
            while index < octets.count, !Self.isBreak(octets[index]) { index += 1 }
            while index < octets.count, Self.isSeparator(octets[index]) { index += 1 }
        }
        let isMarked = ["---", "..."].contains { octets[index...].starts(with: $0.utf8) }
        let end = index == octets.count || isMarked && (index + 3 == octets.count || Self.isSeparator(octets[index + 3]))
        return (events, end ? nil : index)
    }
}

extension YAML.Serialization.Event {
    fileprivate var node: (position: Lexer.Position, isPropertyPossible: Bool)? {
        switch self {
        case .scalar(_, let anchor, let tag, .plain, let position),
            .sequenceStart(let anchor, let tag, _, let position),
            .mappingStart(let anchor, let tag, _, let position):
            return (position, anchor != nil || tag != .nonSpecific)

        case .scalar(_, _, _, _, let position):
            return (position, true)

        case .alias(_, let position):
            return (position, false)

        default:
            return nil
        }
    }

    fileprivate var plainText: String? {
        if case .scalar(let content, _, _, .plain, _) = self { return content }
        return nil
    }
}

extension Lexer.Position {
    var octet: Int { Int(bitPattern: offset) }
}

extension Mark {
    init(_ position: Lexer.Position) {
        self.init(
            line: Int(position.location.line.underlying),
            column: Int(bitPattern: position.location.column)
        )
    }
}

extension YAML.Tag {
    var name: String? {
        switch self {
        case .nonSpecific: return nil
        case .string: return Tag.Name.str.rawValue
        case .sequence: return Tag.Name.seq.rawValue
        case .mapping: return Tag.Name.map.rawValue
        case .null: return Tag.Name.null.rawValue
        case .boolean: return Tag.Name.bool.rawValue
        case .integer: return Tag.Name.int.rawValue
        case .floating: return Tag.Name.float.rawValue
        case .local(let text), .global(let text): return text
        @unknown default: return nil
        }
    }
}

extension Node.Scalar.Style {
    init(_ style: YAML.Presentation.Style) {
        switch style {
        case .singleQuoted: self = .singleQuoted
        case .doubleQuoted: self = .doubleQuoted
        case .literal: self = .literal
        case .folded: self = .folded
        case .plain, .block, .flow: self = .plain
        }
    }
}
