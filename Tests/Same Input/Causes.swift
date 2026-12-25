import Foundation

extension Document {
    static let causes: [(name: String, without: (Document) -> Document)] = [
        ("a line or paragraph separator", { $0.replacing("[\\u0085\\u2028\\u2029]", "x", inStrings: true) }),
        ("a byte-order mark", { $0.replacing("\\uFEFF", "") }),
        ("a tab in place of a space", { $0.replacing("(?<=^|[ \\-?:,\\[\\]{}\\t\\n\\r\"'])\\t", " ") }),
        ("a question mark between brackets", { $0.replacing("\\?(?=\\S)", "q") }),
        ("an entry without a key", { $0.replacing("(^|[\\[{,]|[\\-?](?= )|---(?= ))((?:\\s*[&!]\\S*(?= ))*\\s*):(?=[\\s,\\[\\]{}]|\\z)", "$1$2k:") }),
        ("a colon beside a bracket", { $0.replacing(":(?=[\\],}])", ": ").replacing("(?<=[\\[{, ]):(?=[^\\s])", "c").replacing("(?<=&[\\w\\-]{1,40}):(?=[^\\s])", " c") }),
        ("a lone hyphen between brackets", { $0.replacing("((?:[\\[{,:]|[&!]\\S*\\s)\\s*)-(?=\\s*[,\\]}])", "$1d") }),
        ("a document end without a document", { $0.replacing("\\A((?:\\s|#[^\\r\\n]*[\\r\\n])*)\\.\\.\\.", "$1x\n...") }),
        ("a document without a start after a document end", { $0.replacing("(^\\.\\.\\.(?:\\s|#[^\\r\\n]*(?=[\\r\\n]))*[\\r\\n])(?![ \\t]*(?:---(?:\\s|\\z)|%|\\.\\.\\.(?:\\s|\\z)|[\\r\\n#]|\\z))", "$1--- ") }),
        ("a key on two lines between brackets", { $0.changed(joined) }),
        ("a directive after a document that has no end", { $0.replacing("^((?![ \\t]*(?:[#%\\r\\n]|\\.\\.\\.))[^\\r\\n]*(?:\\s|#[^\\r\\n]*(?=[\\r\\n]))*[\\r\\n])%(?=[A-Z])", "$1...\n%") }),
        ("an exclamation mark inside a tag", { $0.replacing("(?<=![^\\s!]{1,60}!{0,4})!", "x").replacing("!!!+", "!!") }),
        ("a number sign inside a tag", { $0.replacing("(![^\\s#]*)#", "$1x") }),
        ("a tag directly before a bracket", { $0.replacing("(![^\\s,\\[\\]{}]*)(?=[,\\]}])", "$1 ") }),
        ("a comment directly after a directive", { $0.replacing("^(%[^#\\r\\n]*[^\\s#])#", "$1 #") }),
        ("a block text no deeper than its collection", { $0.replacing("([\\-?:][ \\t]*(?:#[^\\r\\n]*)?[\\r\\n]\\s*)(?=[|>])", "$1 ") }),
        ("a blank line in a block text without text", { $0.replacing("(?m)^[ \\t]+$", "") }),
    ]

    private func replacing(_ pattern: String, _ other: String, inStrings: Bool = false) -> Document {
        changed(inStrings: inStrings) {
            $0.replacingOccurrences(of: "(?m)" + pattern, with: other, options: .regularExpression)
        }
    }

    private func changed(inStrings: Bool = false, _ change: @escaping (String) -> String) -> Document {
        var document = self
        document.text = change(text)
        if inStrings { document.spelled = change }
        let reread = document.reread
        document.reread = { change(reread($0)) }
        return document
    }

    private static func joined(_ text: String) -> String {
        var (depth, quote, before) = (0, nil as Unicode.Scalar?, " " as Unicode.Scalar)
        var joined = String.UnicodeScalarView()
        for scalar in text.unicodeScalars {
            if let open = quote {
                if scalar == open, before != "\\" { quote = nil }
            } else if scalar == "'" || scalar == "\"", " \n\r[{,:-".unicodeScalars.contains(before) {
                quote = scalar
            } else if scalar == "[" || scalar == "{" {
                depth += 1
            } else if scalar == "]" || scalar == "}" {
                depth -= 1
            }
            joined.append(depth > 0 && (scalar == "\n" || scalar == "\r") ? " " : scalar)
            before = scalar
        }
        return String(joined)
    }
}
