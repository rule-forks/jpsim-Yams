import Foundation

struct Document {
    var text: String
    let encoding: String.Encoding
    let choices: UInt64
    var spelled: (String) -> String = { $0 }
    var reread: (String) -> String = { $0 }

    var bytes: Data {
        let mark: [UInt8] = encoding == .utf16LittleEndian ? [0xFF, 0xFE] : encoding == .utf16BigEndian ? [0xFE, 0xFF] : []
        return Data(mark) + (text.data(using: encoding) ?? Data())
    }

    init(_ random: inout Random) {
        choices = random.next()
        encoding = random.pick([.utf8, .utf8, .utf16LittleEndian, .utf16BigEndian])
        var writer = Writer(random: random)
        text = writer.stream()
        random = writer.random
        let breaks = random.number(0...19)
        if breaks < 2 {
            let lineBreak: [Unicode.Scalar] = breaks == 0 ? ["\r", "\n"] : ["\r"]
            var changed = String.UnicodeScalarView()
            for scalar in text.unicodeScalars { changed.append(contentsOf: scalar == "\n" ? lineBreak : [scalar]) }
            text = String(changed)
        }
        if random.chance(40) {
            for _ in 0..<random.pick([1, 1, 1, 2, 3]) { text = Self.broken(text, &random) }
        }
    }

    static let pieces = [
        "a", "b c", "1", "-", "- ", "?", "? ", ":", ": ", ",", "[", "]", "{", "}", "#", " #", "&", "&a ", "*", "*a", "!", "!!", "!!str ", "|", ">", "|2",
        "'", "\"", "%", "@", "`", "\\", "~", "---", "...", "\n", "\n\n", " ", "  ", "\t", "é", "\u{1F600}", "\u{85}", "\u{2028}", "\u{FEFF}", "\u{7}", "\\x41",
    ]

    static func broken(_ text: String, _ random: inout Random) -> String {
        var scalars = Array(text.unicodeScalars)
        let place = random.number(0...scalars.count)
        switch random.number(0...4) {
        case 0, 1: scalars.insert(contentsOf: Array(random.pick(pieces).unicodeScalars), at: place)
        case 2: scalars.removeSubrange(place..<min(scalars.count, place + random.number(1...4)))
        case 3: scalars.removeSubrange(place...)
        default:
            let end = min(scalars.count, place + random.number(1...12))
            let moved = Array(scalars[place..<end])
            scalars.insert(contentsOf: moved, at: random.number(0...scalars.count))
        }
        var broken = String.UnicodeScalarView()
        broken.append(contentsOf: scalars)
        return String(broken)
    }

    static func string(_ random: inout Random) -> String {
        switch random.number(0...9) {
        case 0...3: return random.pick(["a", "name", "key", "two words", "x-y", "été", "日本", "a: b", "a #b", "- a", "#a", "a:b", "http://a.b/c?d=e#f", "it's", "say \"hi\"", "C:\\dir"])
        case 4, 5: return random.pick(["", "~", "null", "yes", "No", "true", "0", "007", "0x1F", "0b11", "1_000", "1.5", ".5", "1e3", ".inf", "-.INF", ".nan", "2001-12-14", "2001-12-14t21:59:43.10-05:00", "1:30:00", "=", "<<", "&a", "*a", "!a", "%a", "@a", "`a", "?", "-", "---", "...", ",", "[a]", "{a}", "|", ">"])
        case 6: return (0..<random.number(1...4)).map { _ in random.pick(["one", "two words", " led", "ended ", "", "\ttab", "# no", "- x"]) }.joined(separator: "\n") + random.pick(["", "\n", "\n\n"])
        case 7: return (0..<random.number(8...40)).map { _ in random.pick(["word", "a", "longer-word", "'q'", "é", ""]) }.joined(separator: " ")
        case 8: return String((0..<random.number(1...6)).map { _ in Character(random.pick([" ", "a", "\u{0}", "\u{7}", "\u{1B}", "\u{7F}", "\u{85}", "\u{A0}", "\u{2028}", "\u{FEFF}", "\u{FFFD}", "\u{1F600}", "\t", "\\", "\"", "'"] as [Unicode.Scalar])) })
        default: return String((0..<random.number(1...8)).map { _ in Character(Unicode.Scalar(UInt8(random.number(32...126)))) })
        }
    }
}
