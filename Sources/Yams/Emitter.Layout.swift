//
//  Emitter.Layout.swift
//  Yams
//
//  The layout of libyaml 0.2.7, written again in Swift.
//  Copyright (c) 2017-2020 Ingy döt Net
//  Copyright (c) 2006-2016 Kirill Simonov
//  MIT licence, see LICENSE-MIT-LIBYAML.
//

internal import Foundation

extension Emitter {
    struct Layout {
        var isCanonical = false
        var indent = 2
        var width = -1
        var allowsUnicode = false
        var lineBreak = LineBreak.ln

        private var output = String.UnicodeScalarView()
        private var column = 0
        private var indentation = -1
        private var flowLevel = 0
        private var isSpaced = true
        private var isIndented = true
        private var isFirst = true
        private var ending = Ending.closed
        private var isInMapping = false
        private(set) var isSimpleKey = false
    }
}

extension Emitter.Layout {
    private enum Ending {
        case closed
        case open
        case kept
    }

    mutating func open() {
        if width >= 0, width <= indent * 2 { width = 80 }
        if width < 0 { width = .max }
    }

    mutating func flush() -> Data {
        defer { output = String.UnicodeScalarView() }
        return Data(String(output).utf8)
    }

    mutating func startDocument(version: (major: Int, minor: Int)?, isExplicit: Bool) throws {
        if let version {
            guard version.major == 1, version.minor == 1 || version.minor == 2 else {
                throw YamlError.emitter(problem: "incompatible %YAML directive")
            }
            if ending != .closed {
                indicate("...")
                startLine()
            }
            indicate("%YAML")
            indicate(version.minor == 1 ? "1.1" : "1.2")
            startLine()
        }
        if isExplicit || !isFirst || isCanonical || version != nil {
            startLine()
            indicate("---")
            if isCanonical { startLine() }
        }
        isFirst = false
        ending = .closed
    }

    mutating func endDocument(isExplicit: Bool) {
        startLine()
        if isExplicit {
            indicate("...")
            ending = .closed
            startLine()
        } else if ending == .closed {
            ending = .open
        }
    }

    mutating func endStream() {
        guard ending == .kept else { return }
        indicate("...")
        ending = .closed
        startLine()
    }
}

extension Emitter.Layout {
    enum Position {
        case root
        case item
        case key
        case value
    }

    struct Properties {
        fileprivate var anchor = ""
        fileprivate var handle: String?
        fileprivate var suffix = ""
        fileprivate var length: Int { anchor.utf8.count + (handle?.utf8.count ?? 0) + suffix.utf8.count }
    }

    private static let keyLength = 128

    func properties(anchor: Anchor?, tag: Tag.Name, isImplicit: Bool) throws -> Properties {
        var properties = Properties()
        if let anchor {
            try Self.check(anchor, "anchor")
            properties.anchor = anchor.text
        }
        guard isCanonical || !isImplicit else { return properties }
        let text = tag.text
        guard !text.isEmpty else { throw YamlError.emitter(problem: "tag value must not be empty") }
        properties.suffix = text
        for (handle, prefix) in [("!", "!"), ("!!", "tag:yaml.org,2002:")]
        where text.utf8.count > prefix.utf8.count && text.utf8.starts(with: prefix.utf8) {
            properties.handle = handle
            properties.suffix = String(text.unicodeScalars.dropFirst(prefix.unicodeScalars.count))
            break
        }
        return properties
    }

    private static func check(_ anchor: Anchor, _ kind: String) throws {
        guard !anchor.text.isEmpty else {
            throw YamlError.emitter(problem: "\(kind) value must not be empty")
        }
        guard anchor.text.unicodeScalars.allSatisfy(isWord) else {
            throw YamlError.emitter(problem: "\(kind) value must contain alphanumerical characters only")
        }
    }

    private static func isWord(_ scalar: Unicode.Scalar) -> Bool {
        switch scalar {
        case "0"..."9", "A"..."Z", "a"..."z", "_", "-": return true
        default: return false
        }
    }

    private mutating func enter(_ position: Position, isShort: Bool) {
        isInMapping = position == .key || position == .value
        isSimpleKey = position == .key && isShort && !(flowLevel > 0 && isCanonical)
        if position == .key, !isSimpleKey { indicate("?", isIndentation: flowLevel == 0) }
    }

    private mutating func write(_ properties: Properties) {
        if !properties.anchor.isEmpty {
            indicate("&")
            write(properties.anchor)
        }
        if let handle = properties.handle {
            separate()
            write(handle)
            writeTag(properties.suffix)
        } else if !properties.suffix.isEmpty {
            indicate("!<")
            writeTag(properties.suffix)
            indicate(">", isSeparate: false)
        }
    }

    mutating func write(alias anchor: Anchor, at position: Position) throws {
        try Self.check(anchor, "alias")
        enter(position, isShort: anchor.text.utf8.count <= Self.keyLength)
        indicate("*")
        write(anchor.text)
        if isSimpleKey { put(" ") }
    }

    mutating func write(
        scalar text: String,
        style: Node.Scalar.Style,
        properties: Properties,
        at position: Position
    ) {
        let scalar = Scalar(text, allowsUnicode: allowsUnicode)
        enter(position, isShort: !scalar.isMultiline && properties.length + text.utf8.count <= Self.keyLength)
        let style = self.style(style, of: scalar)
        write(properties)
        let outer = indentation
        indentation = max(outer, 0) + indent
        switch style {
        case .any, .plain: writePlain(scalar.scalars)
        case .singleQuoted: writeSingleQuoted(scalar.scalars)
        case .doubleQuoted: writeDoubleQuoted(scalar.scalars)
        case .literal: writeLiteral(scalar.scalars)
        case .folded: writeFolded(scalar.scalars)
        }
        indentation = outer
    }

    private func style(_ style: Node.Scalar.Style, of scalar: Scalar) -> Node.Scalar.Style {
        if isCanonical { return .doubleQuoted }
        switch style {
        case .any, .plain:
            let isAllowed = flowLevel > 0 ? scalar.isPlainInFlow : scalar.isPlainInBlock
            if isAllowed, !scalar.scalars.isEmpty || flowLevel == 0 && !isSimpleKey { return .plain }
            return scalar.isSingleQuotable ? .singleQuoted : .doubleQuoted

        case .singleQuoted:
            return scalar.isSingleQuotable ? .singleQuoted : .doubleQuoted

        case .doubleQuoted:
            return .doubleQuoted

        case .literal, .folded:
            return scalar.isBlock && flowLevel == 0 && !isSimpleKey ? style : .doubleQuoted
        }
    }
}

extension Emitter.Layout {
    struct Collection {
        fileprivate let isFlow: Bool
        fileprivate let isMapping: Bool
        fileprivate let outer: Int
        fileprivate var isStarted = false
    }

    mutating func open(
        isMapping: Bool,
        isFlow: Bool,
        isEmpty: Bool,
        properties: Properties,
        at position: Position
    ) -> Collection {
        enter(position, isShort: isEmpty && properties.length <= Self.keyLength)
        write(properties)
        let isFlow = flowLevel > 0 || isCanonical || isFlow || isEmpty
        let collection = Collection(isFlow: isFlow, isMapping: isMapping, outer: indentation)
        if isFlow {
            indicate(isMapping ? "{" : "[", isOpening: true)
            flowLevel += 1
            indentation = max(indentation, 0) + indent
        } else if indentation < 0 {
            indentation = 0
        } else if isMapping || !isInMapping || isIndented {
            indentation += indent
        }
        return collection
    }

    mutating func startItem(of collection: inout Collection) {
        if collection.isFlow {
            if collection.isStarted { indicate(",", isSeparate: false) }
            if isCanonical || column > width { startLine() }
        } else {
            startLine()
            if !collection.isMapping { indicate("-", isIndentation: true) }
        }
        collection.isStarted = true
    }

    mutating func startValue(of collection: Collection, isKeySimple: Bool) {
        if isKeySimple {
            indicate(":", isSeparate: false)
        } else {
            if !collection.isFlow || isCanonical || column > width { startLine() }
            indicate(":", isIndentation: !collection.isFlow)
        }
    }

    mutating func close(_ collection: Collection) {
        indentation = collection.outer
        guard collection.isFlow else { return }
        flowLevel -= 1
        if isCanonical, collection.isStarted {
            indicate(",", isSeparate: false)
            startLine()
        }
        indicate(collection.isMapping ? "}" : "]", isSeparate: false)
    }
}

extension Emitter.Layout {
    private mutating func put(_ scalar: Unicode.Scalar) {
        output.append(scalar)
        column += 1
    }

    private mutating func putBreak(_ scalar: Unicode.Scalar = "\n") {
        switch lineBreak {
        case _ where scalar != "\n": output.append(scalar)
        case .cr: output.append("\r")
        case .ln: output.append("\n")
        case .crln: output.append(contentsOf: ["\r", "\n"])
        }
        column = 0
    }

    private mutating func separate() {
        if !isSpaced { put(" ") }
    }

    private mutating func startLine() {
        let target = max(indentation, 0)
        if !isIndented || column > target || column == target && !isSpaced { putBreak() }
        while column < target { put(" ") }
        isSpaced = true
        isIndented = true
    }

    private mutating func indicate(
        _ indicator: String,
        isSeparate: Bool = true,
        isOpening: Bool = false,
        isIndentation: Bool = false
    ) {
        if isSeparate { separate() }
        for scalar in indicator.unicodeScalars { put(scalar) }
        isSpaced = isOpening
        isIndented = isIndented && isIndentation
    }

    private mutating func write(_ text: String) {
        for scalar in text.unicodeScalars { put(scalar) }
        isSpaced = false
        isIndented = false
    }

    private mutating func writeTag(_ text: String) {
        for scalar in text.unicodeScalars {
            switch scalar {
            case ";", "/", "?", ":", "@", "&", "=", "+", "$", ",", ".", "~", "*", "'", "(", ")", "[", "]":
                put(scalar)

            case _ where Self.isWord(scalar):
                put(scalar)

            default:
                for octet in String(scalar).utf8 {
                    put("%")
                    putHexadecimal(UInt32(octet), digits: 2)
                }
            }
        }
        isSpaced = false
        isIndented = false
    }

    private mutating func putHexadecimal(_ value: UInt32, digits: Int) {
        let text = String(value, radix: 16, uppercase: true)
        for _ in text.utf8.count..<digits { put("0") }
        for scalar in text.unicodeScalars { put(scalar) }
    }
}

extension Emitter.Layout {
    private mutating func writePlain(_ scalars: [Unicode.Scalar]) {
        if !scalars.isEmpty { separate() }
        var isAfterSpace = false
        for (index, scalar) in scalars.enumerated() {
            if scalar == " ", !isSimpleKey, !isAfterSpace, column > width,
                !Scalar.isSpace(scalars, at: index + 1)
            {
                startLine()
            } else {
                put(scalar)
            }
            isAfterSpace = scalar == " "
            if !isAfterSpace { isIndented = false }
        }
        isSpaced = false
        isIndented = false
    }

    private mutating func writeSingleQuoted(_ scalars: [Unicode.Scalar]) {
        indicate("'")
        var isAfterSpace = false
        var isAfterBreak = false
        for (index, scalar) in scalars.enumerated() {
            if scalar == " " {
                if !isSimpleKey, !isAfterSpace, column > width, index != 0, index != scalars.count - 1,
                    !Scalar.isSpace(scalars, at: index + 1)
                {
                    startLine()
                } else {
                    put(scalar)
                }
                isAfterSpace = true
            } else if Scalar.isBreak(scalar) {
                if !isAfterBreak, scalar == "\n" { putBreak() }
                putBreak(scalar)
                isIndented = true
                isAfterBreak = true
            } else {
                if isAfterBreak { startLine() }
                if scalar == "'" { put("'") }
                put(scalar)
                isIndented = false
                isAfterSpace = false
                isAfterBreak = false
            }
        }
        if isAfterBreak { startLine() }
        indicate("'", isSeparate: false)
    }

    private mutating func writeDoubleQuoted(_ scalars: [Unicode.Scalar]) {
        indicate("\"")
        var isAfterSpace = false
        for (index, scalar) in scalars.enumerated() {
            if scalar == " " {
                if !isSimpleKey, !isAfterSpace, column > width, index != 0, index != scalars.count - 1 {
                    startLine()
                    if Scalar.isSpace(scalars, at: index + 1) { put("\\") }
                } else {
                    put(scalar)
                }
                isAfterSpace = true
                continue
            }
            isAfterSpace = false
            if scalar == "\"" || scalar == "\\" || Scalar.isBreak(scalar) || !Scalar.isPrintable(scalar)
                || !allowsUnicode && !scalar.isASCII
            {
                putEscaped(scalar)
            } else {
                put(scalar)
            }
        }
        indicate("\"", isSeparate: false)
    }

    private mutating func putEscaped(_ scalar: Unicode.Scalar) {
        put("\\")
        switch scalar.value {
        case 0x00: put("0")
        case 0x07: put("a")
        case 0x08: put("b")
        case 0x09: put("t")
        case 0x0A: put("n")
        case 0x0B: put("v")
        case 0x0C: put("f")
        case 0x0D: put("r")
        case 0x1B: put("e")
        case 0x22: put("\"")
        case 0x5C: put("\\")
        case 0x85: put("N")
        case 0xA0: put("_")
        case 0x2028: put("L")
        case 0x2029: put("P")

        case ...0xFF:
            put("x")
            putHexadecimal(scalar.value, digits: 2)

        case ...0xFFFF:
            put("u")
            putHexadecimal(scalar.value, digits: 4)

        default:
            put("U")
            putHexadecimal(scalar.value, digits: 8)
        }
    }

    private mutating func startBlock(_ indicator: String, _ scalars: [Unicode.Scalar]) {
        indicate(indicator)
        if let first = scalars.first, first == " " || Scalar.isBreak(first) {
            indicate(String(indent), isSeparate: false)
        }
        let trailing = scalars.suffix(2).reversed().prefix(while: Scalar.isBreak).count
        ending = .closed
        if trailing == 0 {
            indicate("-", isSeparate: false)
        } else if trailing == 2 || trailing == scalars.count {
            indicate("+", isSeparate: false)
            ending = .kept
        }
        putBreak()
        isIndented = true
        isSpaced = true
    }

    private mutating func writeLiteral(_ scalars: [Unicode.Scalar]) {
        startBlock("|", scalars)
        var isAfterBreak = true
        for scalar in scalars {
            if Scalar.isBreak(scalar) {
                putBreak(scalar)
                isIndented = true
                isAfterBreak = true
            } else {
                if isAfterBreak { startLine() }
                put(scalar)
                isIndented = false
                isAfterBreak = false
            }
        }
    }

    private mutating func writeFolded(_ scalars: [Unicode.Scalar]) {
        startBlock(">", scalars)
        var isAfterBreak = true
        var isLeadingSpace = true
        for (index, scalar) in scalars.enumerated() {
            if Scalar.isBreak(scalar) {
                if !isAfterBreak, !isLeadingSpace, scalar == "\n",
                    let next = scalars[index...].first(where: { !Scalar.isBreak($0) }), !Scalar.isSeparator(next)
                {
                    putBreak()
                }
                putBreak(scalar)
                isIndented = true
                isAfterBreak = true
            } else {
                if isAfterBreak {
                    startLine()
                    isLeadingSpace = scalar == " " || scalar == "\t"
                }
                if !isAfterBreak, scalar == " ", !Scalar.isSpace(scalars, at: index + 1), column > width {
                    startLine()
                } else {
                    put(scalar)
                }
                isIndented = false
                isAfterBreak = false
            }
        }
    }
}
