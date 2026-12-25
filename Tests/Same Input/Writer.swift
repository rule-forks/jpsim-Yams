struct Writer {
    var random: Random
    var anchors: [String] = []

    mutating func stream() -> String {
        var text = ""
        let count = random.pick([0, 1, 1, 1, 1, 1, 1, 2, 3])
        for number in 0..<count {
            anchors = []
            if random.chance(8), number == 0 || random.chance(20) || text.hasSuffix("...\n") {
                text += random.pick(["%YAML 1.1\n", "%YAML 1.2\n", "%TAG !e! tag:example.com,2026:\n", "%TAG ! !own-\n", "%YAML 1.1 # version\n", "%YAML 1.1# version\n"]) + "---"
            } else if number > 0 || random.chance(25) {
                text += "---"
            }
            let started = text.hasSuffix("---")
            if random.chance(8), !started { text += "# a comment\n" }
            text += value(indent: started ? 0 : -1, depth: 0, atStart: !started)
            if random.chance(12) { text += "...\n" }
        }
        if random.chance(5) { text = random.pick(["\n", "\u{FEFF}", " \n", "# only\n"]) + text }
        return text
    }

    private mutating func properties() -> String {
        var text = ""
        if random.chance(6) {
            text += random.pick(["!!str", "!!int", "!!map", "!!seq", "!!set", "!!null", "!!float", "!!binary", "!own", "!", "!<tag:example.com,2026:x>", "!!omap", "!!pairs", "!!timestamp", "!!bool", "!!merge"]) + " "
        }
        if random.chance(7) {
            let name = random.pick(["a", "b", "long-name", "x_1"])
            text += "&\(name) "
            anchors.append(name)
        }
        return text
    }

    mutating func value(indent: Int, depth: Int, atStart: Bool = false) -> String {
        let lead = atStart ? "" : " "
        if !anchors.isEmpty, random.chance(10) { return lead + "*\(random.pick(anchors))" + ending() }
        let properties = properties()
        switch random.number(0...(depth > 3 ? 9 : 17)) {
        case 0...6: return lead + properties + inline(flow: false, indent: indent) + ending()
        case 7, 8: return lead + properties + lines(indent: indent)
        case 9, 10: return lead + properties + flow(depth: depth, indent: indent) + ending()
        case 11...13:
            let head = atStart && properties.isEmpty ? "" : (atStart ? "" : " ") + properties.trimmed + ending()
            return head + sequence(indent: atStart ? 0 : indent + (random.chance(30) && indent >= 0 && depth > 0 ? 0 : random.number(1...3)), depth: depth)
        default:
            let head = atStart && properties.isEmpty ? "" : (atStart ? "" : " ") + properties.trimmed + ending()
            return head + mapping(indent: atStart ? 0 : max(indent, 0) + random.number(1...3), depth: depth)
        }
    }

    private mutating func ending() -> String {
        random.pick(["\n", "\n", "\n", "\n", "\n", "\n", "\n", " \n", " # note\n", "\n\n", "\n  # note\n"])
    }

    private mutating func sequence(indent: Int, depth: Int) -> String {
        let space = String(repeating: " ", count: indent)
        return (0..<random.number(1...4)).map { _ in
            if random.chance(15) {
                let inner = mapping(indent: indent + 2, depth: depth + 1)
                return space + "- " + inner.dropFirst(indent + 2)
            }
            if random.chance(1) { return space + "-\n" + space + lines(indent: indent) }
            return space + "-" + value(indent: indent, depth: depth + 1)
        }.joined()
    }

    private mutating func mapping(indent: Int, depth: Int) -> String {
        let space = String(repeating: " ", count: indent)
        return (0..<random.number(1...4)).map { _ in
            if random.chance(6) {
                return space + "?" + value(indent: indent, depth: depth + 1) + (random.chance(80) ? space + ":" + value(indent: indent, depth: depth + 1) : "")
            }
            let key = random.chance(5) ? "<<" : random.chance(4) && !anchors.isEmpty ? "*\(random.pick(anchors)) " : properties() + inline(flow: false, indent: indent, isKey: true)
            return space + key + ":" + value(indent: indent, depth: depth + 1)
        }.joined()
    }

    private mutating func flow(depth: Int, indent: Int) -> String {
        let isMapping = random.chance(50)
        let space = random.pick(["", "", " ", "\n" + String(repeating: " ", count: max(indent, 0) + 1)])
        var items = (0..<random.number(0...4)).map { _ in
            let nested = depth < 5 && random.chance(20)
            let item = nested ? flow(depth: depth + 1, indent: indent) : properties() + inline(flow: true, indent: indent)
            if isMapping || random.chance(10) {
                return inline(flow: true, indent: indent, isKey: true) + random.pick([": ", ": ", ": ", " : "]) + item
            }
            return item
        }.joined(separator: random.pick([",", ", ", " , "]))
        if !items.isEmpty, random.chance(10) { items += "," }
        return isMapping ? "{\(space)\(items)\(space)}" : "[\(space)\(items)\(space)]"
    }

    private mutating func lines(indent: Int) -> String {
        let space = String(repeating: " ", count: max(indent, 0) + random.number(1...3))
        let head = random.pick(["|", ">"]) + random.pick(["", "", "", "-", "+"]) + random.pick(["", "", " ", " # note"])
        if random.chance(5) { return head + "\n" + space + "  \n" + space.dropLast() + "# note\n" }
        let lines = (0..<random.number(0...5)).map { _ in
            random.pick(["text", "more text", "", "", " led", "\ttab", "# no comment", "- item", "a: b", "ended "])
        }
        return head + "\n" + lines.map { $0.isEmpty ? $0 : space + $0 }.map { $0 + "\n" }.joined()
    }

    private mutating func inline(flow: Bool, indent: Int, isKey: Bool = false) -> String {
        switch random.number(0...9) {
        case 0...5:
            let plain = random.pick([
                "a", "name", "key", "two words", "x-y", "été", "a#b", "a:b", "http://a.b/c?d=e#f", "it's", "C:\\dir", "~", "null", "yes", "No", "true", "0", "007",
                "0x1F", "0o17", "0b11", "1_000", "-1.5", ".5", "1e3", "+12", ".inf", "-.INF", ".nan", "2001-12-14", "2001-12-14t21:59:43.10-05:00", "2001-12-14 21:59:43.10 -5",
                "1:30:00", "190:20:30.15", "=", "-a", "?a", ":a", flow ? "-" : "--", "SGVsbG8=", "9223372036854775808", "",
            ])
            if !flow, !isKey, random.chance(8), !plain.isEmpty { return plain + "\n" + String(repeating: " ", count: max(indent, 0) + 2) + "goes on" }
            return plain
        case 6, 7:
            return "'" + random.pick(["", "a", "it''s", "a: b", " led", "ended ", "# no", "yes", "é"]) + (isKey || random.chance(85) ? "" : "\n" + String(repeating: " ", count: max(indent, 0) + 1) + "next") + "'"
        default:
            return "\"" + random.pick(["", "a", "\\n", "\\t\\\"", "\\x41\\u00e9\\U0001F600", "\\0\\a\\e", "a\\ b", "\\N\\_\\L\\P", "\\/", "a: b", "# no"])
                + (isKey || random.chance(85) ? "" : random.pick(["\n", "\\\n", "\n\n"]) + String(repeating: " ", count: max(indent, 0) + 1) + "next") + "\""
        }
    }
}

extension String {
    fileprivate var trimmed: String { String(drop(while: { $0 == " " }).reversed().drop(while: { $0 == " " }).reversed()) }
}
