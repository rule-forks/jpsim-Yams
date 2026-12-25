//
//  Emitter.Layout.Scalar.swift
//  Yams
//
//  The scalar analysis of libyaml 0.2.7, written again in Swift.
//  Copyright (c) 2017-2020 Ingy döt Net
//  Copyright (c) 2006-2016 Kirill Simonov
//  MIT licence, see LICENSE-MIT-LIBYAML.
//

extension Emitter.Layout {
    struct Scalar {
        let scalars: [Unicode.Scalar]
        private(set) var isMultiline = false
        private(set) var isPlainInFlow = true
        private(set) var isPlainInBlock = true
        private(set) var isSingleQuotable = true
        private(set) var isBlock = true

        init(_ text: String, allowsUnicode: Bool) {
            scalars = text.scalars
            guard let first = scalars.first, let last = scalars.last else {
                isPlainInFlow = false
                isBlock = false
                return
            }
            analyzeIndicators()
            let isSpecial = !scalars.allSatisfy { Self.isPrintable($0) && (allowsUnicode || $0.isASCII) }
            let pairs = zip(scalars, scalars.dropFirst())
            let isSpaceBeforeBreak = pairs.contains { $0 == " " && Self.isBreak($1) }
            let isSpaceAfterBreak = pairs.contains { Self.isBreak($0) && $1 == " " }
            isMultiline = scalars.contains(where: Self.isBreak)
            if isMultiline || isSpecial || first == " " || last == " " {
                isPlainInFlow = false
                isPlainInBlock = false
            }
            isSingleQuotable = !isSpaceAfterBreak && !isSpaceBeforeBreak && !isSpecial
            isBlock = last != " " && !isSpaceBeforeBreak && !isSpecial
        }

        private mutating func analyzeIndicators() {
            if scalars.starts(with: ["-", "-", "-"]) || scalars.starts(with: [".", ".", "."]) {
                isPlainInFlow = false
                isPlainInBlock = false
            }
            for (index, scalar) in scalars.enumerated() {
                let isEnd = index + 1 == scalars.count || Self.isSeparator(scalars[index + 1])
                let refusal: (flow: Bool, block: Bool)
                switch scalar {
                case ",", "[", "]", "{", "}": refusal = (true, index == 0)
                case "&", "*", "!", "|", ">", "'", "\"", "%", "@", "`": refusal = (index == 0, index == 0)
                case "?": refusal = (true, index == 0 && isEnd)
                case ":": refusal = (true, isEnd)
                case "-": refusal = (index == 0 && isEnd, index == 0 && isEnd)

                case "#":
                    let isComment = index == 0 || Self.isSeparator(scalars[index - 1])
                    refusal = (isComment, isComment)

                default: continue
                }
                if refusal.flow { isPlainInFlow = false }
                if refusal.block { isPlainInBlock = false }
            }
        }
    }
}

extension Emitter.Layout.Scalar {
    static func isBreak(_ scalar: Unicode.Scalar) -> Bool {
        switch scalar {
        case "\n", "\r", "\u{85}", "\u{2028}", "\u{2029}": return true
        default: return false
        }
    }

    static func isSeparator(_ scalar: Unicode.Scalar) -> Bool {
        isBreak(scalar) || scalar == " " || scalar == "\t" || scalar == "\0"
    }

    static func isPrintable(_ scalar: Unicode.Scalar) -> Bool {
        switch scalar.value {
        case 0x0A, 0x20...0x7E, 0xA0...0x2027, 0x202A...0xD7FF, 0xE000...0xFEFE, 0xFF00...0xFFFD: return true
        default: return false
        }
    }

    static func isSpace(_ scalars: [Unicode.Scalar], at index: Int) -> Bool {
        index < scalars.count && scalars[index] == " "
    }
}
