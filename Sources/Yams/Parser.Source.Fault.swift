//
//  Parser.Source+YamlError.swift
//  Yams
//
//  The words and places in which libyaml 0.2.7 reports the faults that rule.codes' yaml finds.
//  Copyright (c) 2017-2020 Ingy döt Net
//  Copyright (c) 2006-2016 Kirill Simonov
//  MIT licence, see LICENSE-MIT-LIBYAML.
//

internal import Lexer
internal import YAML

extension Parser.Source {
    func yamlError(from error: YAML.Parse.Error, after events: [Event], root: Event?) -> YamlError {
        Fault(source: self, error: error, events: events, root: root).yamlError
    }

    func isOutside(_ octet: Int, of root: Event?) -> Bool {
        root.map { mark(at: octet).column < mark(at: $0.octet).column } ?? false
    }

    func documentError(at octet: Int) -> YamlError {
        parser(nil, 0, "did not find expected <document start>", mark(at: octet))
    }

    func keyError(of root: Event, before next: Event, at octet: Int) -> YamlError? {
        let start = start(of: root, after: nil, inFlow: false).octet
        let mark = mark(at: octet)
        let lead = octets[..<start].reversed().prefix { !Self.isBreak($0) }
        guard next.isBlockCollection, next.isMapping, lead.allSatisfy(Self.isBlank), self.mark(at: start).line == mark.line else { return nil }
        return parser("while parsing a block mapping", start, "did not find expected key", mark)
    }

    func isFinished(_ events: [Event], before error: YamlError) -> Bool {
        guard events.count > 1, !events[1].isBlockCollection,
            case .parser(nil, "did not find expected <document start>", _, _) = error
        else { return false }
        var depth = 0
        for event in events.dropFirst() {
            switch event {
            case .sequenceStart, .mappingStart: depth += 1
            case .sequenceEnd, .mappingEnd: depth -= 1
            default: break
            }
        }
        return depth == 0
    }

    func depthError(at position: Lexer.Position, isFlow: Bool, depth: Int) -> YamlError? {
        guard depth >= (isFlow ? 1000 : 999) else { return nil }
        return scanner(
            isFlow ? "while increasing flow level" : "while increasing block level",
            position.octet,
            "exceeded maximum nesting depth",
            position.octet
        )
    }

    func directiveError(before event: Event) -> YamlError? {
        guard case .documentStart(_, let directives, let position) = event, !directives.isEmpty else { return nil }
        return directiveError(before: position.octet)
    }

    fileprivate func directiveError(before end: Int) -> YamlError? {
        var line = end
        var lines = [Int]()
        while line > 0 {
            var start = line - 1
            if start > 0, octets[start] == 0x0A, octets[start - 1] == 0x0D { start -= 1 }
            while start > 0, !Self.isBreak(octets[start - 1]) { start -= 1 }
            let first = octets[start..<line].first { !Self.isSeparator($0) }
            guard first == nil || first == UInt8(ascii: "%") || first == UInt8(ascii: "#") else { break }
            if first == UInt8(ascii: "%") { lines.append(start) }
            line = start
        }
        for start in lines.reversed() {
            var index = start + 1
            while index < octets.count, Self.isWord(octets[index]) { index += 1 }
            let name = String(decoding: octets[(start + 1)..<index], as: UTF8.self)
            let context = "while scanning a directive"
            if name.isEmpty { return scanner(context, start, "could not find expected directive name", index) }
            if index < octets.count, !Self.isSeparator(octets[index]) {
                return scanner(context, start, "found unexpected non-alphabetical character", index)
            }
            if name != "YAML", name != "TAG" {
                return scanner(context, start, "found unknown directive name", index)
            }
            if name == "YAML", let version = version(from: index), version != "1.1", version != "1.2" {
                return parser(nil, start, "found incompatible YAML document", mark(at: start))
            }
        }
        return nil
    }

    private func version(from octet: Int) -> String? {
        let text = octets[octet...].drop(while: Self.isBlank).prefix { $0 == UInt8(ascii: ".") || Self.isDigit($0) }
        return text.contains(UInt8(ascii: ".")) ? String(decoding: text, as: UTF8.self) : nil
    }
}

extension Parser.Source {
    fileprivate func scanner(_ context: String?, _ start: Int, _ problem: String, _ octet: Int) -> YamlError {
        scanner(context, start, problem, mark(at: octet))
    }

    fileprivate func scanner(_ context: String?, _ start: Int, _ problem: String, _ mark: Mark) -> YamlError {
        .scanner(
            context: context.map { YamlError.Context(text: $0, mark: self.mark(at: start)) },
            problem: problem,
            mark,
            yaml: yaml
        )
    }

    fileprivate func parser(_ context: String?, _ start: Int, _ problem: String, _ mark: Mark) -> YamlError {
        .parser(
            context: context.map { YamlError.Context(text: $0, mark: self.mark(at: start)) },
            problem: problem,
            mark,
            yaml: yaml
        )
    }

    fileprivate static func isDigit(_ octet: UInt8) -> Bool { (0x30...0x39).contains(octet) }

    static func isWord(_ octet: UInt8) -> Bool {
        isDigit(octet) || (0x41...0x5A).contains(octet) || (0x61...0x7A).contains(octet)
            || octet == UInt8(ascii: "_") || octet == UInt8(ascii: "-")
    }
}

extension Parser.Source {
    fileprivate struct Fault {
        let source: Parser.Source
        let error: YAML.Parse.Error
        let events: [Event]
        let root: Event?
        let octet: Int
        let token: Int
        let open: [Open]
        let recent: [Open]

        struct Open {
            let octet: Int
            let column: Int
            let start: Int
            let isMapping: Bool
            let isFlow: Bool
            var children = 0
        }

        init(source: Parser.Source, error: YAML.Parse.Error, events: [Event], root: Event?) {
            self.source = source
            self.error = error
            self.events = events
            self.root = root
            octet = min(error.octet ?? source.octets.count, source.octets.count)
            open = Self.open(events, in: source)
            let content = events.lastIndex { !$0.isEnd(at: min(error.octet ?? 0, source.octets.count)) }
            recent = Self.open(Array(events.prefix((content ?? -1) + 1)), in: source)
            token = Self.token(before: octet, after: events, in: source)
        }

        private static func open(_ events: [Event], in source: Parser.Source) -> [Open] {
            var open = [Open]()
            var previous: Event?
            for event in events {
                switch event {
                case .sequenceStart(_, _, let style, let position), .mappingStart(_, _, let style, let position):
                    if !open.isEmpty { open[open.count - 1].children += 1 }
                    var isMapping = false
                    if case .mappingStart = event { isMapping = true }
                    open.append(
                        Open(
                            octet: position.octet,
                            column: Mark(position).column,
                            start: source.startOctet(of: event, after: previous),
                            isMapping: isMapping,
                            isFlow: style == .flow
                        )
                    )

                case .sequenceEnd, .mappingEnd:
                    open.removeLast()

                case .scalar, .alias:
                    if !open.isEmpty { open[open.count - 1].children += 1 }

                default:
                    continue
                }
                previous = event
            }
            return open
        }

        private static func token(before octet: Int, after events: [Event], in source: Parser.Source) -> Int {
            let octets = source.octets
            var index = 0
            if let last = events.last {
                index = min(source.end(of: last), octet)
            }
            while index < octet {
                switch octets[index] {
                case UInt8(ascii: "#"):
                    while index < octet, !isBreak(octets[index]) { index += 1 }

                case UInt8(ascii: ","), UInt8(ascii: "["), UInt8(ascii: "]"), UInt8(ascii: "{"), UInt8(ascii: "}"):
                    index += 1

                case UInt8(ascii: ":"), UInt8(ascii: "-"), UInt8(ascii: "?"):
                    if index + 1 < octets.count, !isSeparator(octets[index + 1]) { return index }
                    index += 1

                case UInt8(ascii: "&"), UInt8(ascii: "!"):
                    let start = index
                    while index < octets.count, !isSeparator(octets[index]) { index += 1 }
                    if index >= octet { return start }

                case let other where isSeparator(other):
                    index += 1

                default:
                    return index
                }
            }
            return octet
        }
    }
}

extension Parser.Source {
    fileprivate func startOctet(of event: Event, after previous: Event?) -> Int {
        start(of: event, after: previous, inFlow: true).octet
    }

    func end(of event: Event) -> Int {
        switch event {
        case .scalar(let content, _, _, let style, let position):
            var index = position.octet
            if style == .singleQuoted || style == .doubleQuoted {
                let quote = octets[index]
                index += 1
                while index < octets.count {
                    let isPair = index + 1 < octets.count && octets[index] == quote && octets[index + 1] == quote
                    if octets[index] == quote, style == .doubleQuoted || !isPair { break }
                    index += isPair || octets[index] == UInt8(ascii: "\\") && style == .doubleQuoted ? 2 : 1
                }
                return min(index + 1, octets.count)
            }
            if style != .plain {
                while index < octets.count, !Self.isBreak(octets[index]) { index += 1 }
            }
            var count = content.utf8.lazy.filter { !Self.isSeparator($0) }.count
            while index < octets.count, count > 0 {
                if !Self.isSeparator(octets[index]) { count -= 1 }
                index += 1
            }
            return index

        case .alias(let anchor, let position):
            return position.octet + 1 + anchor.name.utf8.count

        case .sequenceStart(_, _, let style, let position), .mappingStart(_, _, let style, let position):
            let isOpen = style == .flow && [UInt8(ascii: "["), UInt8(ascii: "{")].contains(octets[position.octet])
            return position.octet + (isOpen ? 1 : 0)

        case .sequenceEnd(let position), .mappingEnd(let position):
            let isClosing =
                position.octet < octets.count
                && [UInt8(ascii: "]"), UInt8(ascii: "}")].contains(octets[position.octet])
            return position.octet + (isClosing ? 1 : 0)

        case .documentStart(let explicit, _, let position):
            return position.octet + (explicit ? 3 : 0)

        case .documentEnd(_, let position), .streamStart(let position), .streamEnd(let position):
            return position.octet

        @unknown default:
            return 0
        }
    }
}

extension Parser.Source.Fault {
    private typealias Source = Parser.Source

    private var octets: [UInt8] { source.octets }

    private var character: UInt8? { octet < octets.count ? octets[octet] : nil }

    private var isBeforeSeparator: Bool { octet + 1 >= octets.count || Source.isSeparator(octets[octet + 1]) }

    private var before: UInt8? { octets[..<octet].last { !Source.isSeparator($0) } }

    private var line: Int { octets[..<octet].lastIndex(where: Source.isBreak).map { $0 + 1 } ?? 0 }

    private var isFirstOnLine: Bool { octets[line..<octet].allSatisfy(Source.isBlank) }

    var yamlError: YamlError {
        if events.isEmpty, root == nil || character == UInt8(ascii: "%"), let error = directive { return error }
        if case .undefinedHandle = error {
            return source.parser(
                "while parsing a node",
                token,
                "found undefined tag handle",
                source.mark(at: octet)
            )
        }
        if token < octet || token < octets.count && [UInt8(ascii: "|"), UInt8(ascii: ">")].contains(octets[token]),
            let error = tokenError
        {
            return error
        }
        return structureError
    }
}

extension Parser.Source.Fault {
    private var directive: YamlError? {
        var end = octet
        while end < octets.count, !Source.isBreak(octets[end]) { end += 1 }
        let start = line
        if case .duplicateDirective = error {
            let isTag = octets[octet...].starts(with: "%TAG".utf8)
            return source.parser(
                nil,
                0,
                isTag ? "found duplicate %TAG directive" : "found duplicate %YAML directive",
                source.mark(at: octet)
            )
        }
        if let error = source.directiveError(before: min(end + 1, octets.count)) { return error }
        guard start < octets.count, octets[start] == UInt8(ascii: "%"), octet > start else { return nil }
        if octets[start...].starts(with: "%TAG".utf8) {
            return source.scanner(
                "while scanning a %TAG directive",
                start,
                octets[start..<octet].contains(UInt8(ascii: "!"))
                    ? "did not find expected whitespace or line break" : "did not find expected whitespace",
                octet
            )
        }
        let version = octets[(start + 5)..<max(start + 5, octet)].drop(while: Source.isBlank)
        if version.isEmpty || version.last == UInt8(ascii: ".") {
            return source.scanner(
                "while scanning a %YAML directive",
                start,
                "did not find expected version number",
                octet
            )
        }
        if !version.contains(UInt8(ascii: ".")) {
            return source.scanner(
                "while scanning a %YAML directive",
                start,
                "did not find expected digit or '.' character",
                octet
            )
        }
        return source.scanner(
            "while scanning a directive",
            start,
            "did not find expected comment or line break",
            octet
        )
    }
}

extension Parser.Source.Fault {
    private var tokenError: YamlError? {
        switch octets[token] {
        case UInt8(ascii: "\""), UInt8(ascii: "'"):
            return quotedError

        case UInt8(ascii: "&"), UInt8(ascii: "*"):
            let isAnchor = octets[token] == UInt8(ascii: "&")
            var end = token + 1
            while end < octets.count, Source.isWord(octets[end]) { end += 1 }
            guard end == octet || end == token + 1 else { return nil }
            return source.scanner(
                isAnchor ? "while scanning an anchor" : "while scanning an alias",
                token,
                "did not find expected alphabetic or numeric character",
                end
            )

        case UInt8(ascii: "!"):
            if case .invalidTag = error {
                return source.scanner("while parsing a tag", token, "did not find expected tag URI", octet)
            }
            let isVerbatim = token + 1 < octets.count && octets[token + 1] == UInt8(ascii: "<")
            guard !octets[token..<octet].contains(where: Source.isSeparator) else { return nil }
            return source.scanner(
                "while scanning a tag",
                token,
                isVerbatim && before != UInt8(ascii: ">")
                    ? "did not find the expected '>'" : "did not find expected whitespace or line break",
                octet
            )

        case UInt8(ascii: "|"), UInt8(ascii: ">"):
            guard open.last?.isFlow != true else { return nil }
            return blockScalarError

        default:
            return nil
        }
    }

    private var quotedError: YamlError? {
        let quote = octets[token]
        var index = token + 1
        while index < octet {
            let isDouble = quote == UInt8(ascii: "\"")
            let isPair = !isDouble && index + 1 < octet && octets[index] == quote && octets[index + 1] == quote
            if octets[index] == quote, !isPair { break }
            index += isPair || isDouble && octets[index] == UInt8(ascii: "\\") ? 2 : 1
        }
        guard index >= octet else { return nil }
        guard octet < octets.count else {
            return source.scanner(
                "while scanning a quoted scalar",
                token,
                "found unexpected end of stream",
                octet
            )
        }
        if octet == line, octets[octet...].starts(with: "---".utf8) || octets[octet...].starts(with: "...".utf8) {
            return source.scanner(
                "while scanning a quoted scalar",
                token,
                "found unexpected document indicator",
                octet
            )
        }
        guard quote == UInt8(ascii: "\""), let escape = octets[token..<octet].lastIndex(of: UInt8(ascii: "\\")) else {
            return nil
        }
        let context = "while parsing a quoted scalar"
        guard escape + 1 < octet else {
            return source.scanner(context, token, "found unknown escape character", escape)
        }
        let digits = octets[(escape + 2)...].prefix { UnicodeScalar($0).properties.isASCIIHexDigit }.count
        let length = octets[escape + 1] == UInt8(ascii: "x") ? 2 : octets[escape + 1] == UInt8(ascii: "u") ? 4 : 8
        return source.scanner(
            context,
            token,
            digits < length
                ? "did not find expected hexdecimal number" : "found invalid Unicode character escape code",
            escape + 2
        )
    }

    private var blockScalarError: YamlError? {
        let context = "while scanning a block scalar"
        if case .tabIndentation = error {
            return source.scanner(
                context,
                token,
                "found a tab character where an indentation space is expected",
                octet
            )
        }
        var index = token + 1
        var isSized = false
        var isChomped = false
        while index < octets.count {
            if !isChomped, octets[index] == UInt8(ascii: "+") || octets[index] == UInt8(ascii: "-") {
                isChomped = true
            } else if !isSized, Source.isDigit(octets[index]) {
                if octets[index] == UInt8(ascii: "0") {
                    return source.scanner(context, token, "found an indentation indicator equal to 0", index)
                }
                isSized = true
            } else {
                break
            }
            index += 1
        }
        while index < octets.count, Source.isBlank(octets[index]) { index += 1 }
        guard index < octets.count, !Source.isBreak(octets[index]), octets[index] != UInt8(ascii: "#") else {
            return nil
        }
        return source.scanner(context, token, "did not find expected comment or line break", index)
    }
}

extension Parser.Source.Fault {
    private var structureError: YamlError {
        if case .tabIndentation = error, let tab = octets[line..<octet].firstIndex(of: 0x09) {
            return source.scanner(
                "while scanning for the next token",
                tab,
                "found character that cannot start any token",
                tab
            )
        }
        if let key = unfinishedKey {
            return source.scanner(
                "while scanning a simple key",
                key,
                "could not find expected ':'",
                source.mark(ofTokenFrom: lineEnd(key))
            )
        }
        if let character, isUnknown(character) {
            return source.scanner(
                "while scanning for the next token",
                octet,
                "found character that cannot start any token",
                octet
            )
        }
        return open.last?.isFlow == true ? flowError : blockError
    }

    private func isUnknown(_ character: UInt8) -> Bool {
        switch character {
        case UInt8(ascii: "@"), UInt8(ascii: "`"): return true
        case UInt8(ascii: "%"): return octet != line
        case UInt8(ascii: "|"), UInt8(ascii: ">"): return open.last?.isFlow == true
        default: return false
        }
    }

    private func lineEnd(_ start: Int) -> Int {
        max(octet, octets[start...].firstIndex(where: Source.isBreak) ?? octets.count)
    }

    private var unfinishedKey: Int? {
        if case .trailingContent = error {
            guard let root, root.isBlockCollection, isKeyMissing(from: octet) else { return nil }
            return octet
        }
        if let last = recent.last, recent.count > open.count, !last.isFlow,
            source.mark(at: octet).column == last.column, isKeyMissing(from: octet)
        {
            return octet
        }
        guard let index = open.lastIndex(where: { !$0.isFlow }), open[index].isMapping else { return nil }
        let mapping = open[index]
        let start: Int
        if index + 1 < open.count {
            start = open[index + 1].start
        } else if let last = events.last, last.isScalar, mapping.children % 2 == 1, token == octet || token > octet {
            start = source.startOctet(of: last, after: events.dropLast().last)
        } else {
            start = token
        }
        guard start > mapping.octet, source.mark(at: start).column == mapping.column, isKeyMissing(from: start) else {
            return nil
        }
        return start
    }

    private func isKeyMissing(from start: Int) -> Bool {
        let end = octets[start...].firstIndex(where: Source.isBreak) ?? octets.count
        guard start < end, open.last?.isFlow != true || octet >= end else { return false }
        if [UInt8(ascii: "-"), UInt8(ascii: "?"), UInt8(ascii: ":")].contains(octets[start]),
            start + 1 >= octets.count || Source.isSeparator(octets[start + 1])
        {
            return false
        }
        if [
            UInt8(ascii: "]"), UInt8(ascii: "}"), UInt8(ascii: ","), UInt8(ascii: "%"), UInt8(ascii: "@"),
            UInt8(ascii: "`"), UInt8(ascii: "|"), UInt8(ascii: ">"),
        ].contains(octets[start]) {
            return false
        }
        return !(start..<end).contains { index in
            octets[index] == UInt8(ascii: ":") && (index + 1 >= octets.count || Source.isSeparator(octets[index + 1]))
                || octets[index] == UInt8(ascii: "#") && index > start && Source.isBlank(octets[index - 1])
                    && octets[index..<end].contains(UInt8(ascii: ":"))
        }
    }

    private var mark: Mark { character == nil ? source.mark(ofTokenFrom: octet) : source.mark(at: octet) }

    private func nodeError(_ context: String) -> YamlError {
        let mark = self.mark
        return .parser(
            context: YamlError.Context(text: context, mark: mark),
            problem: "did not find expected node content",
            mark,
            yaml: source.yaml
        )
    }

    private var flowError: YamlError {
        guard let collection = open.last else { return blockError }
        if let before,
            [UInt8(ascii: ","), UInt8(ascii: "["), UInt8(ascii: "{"), UInt8(ascii: ":"), UInt8(ascii: "?")]
                .contains(before)
        {
            return nodeError("while parsing a flow node")
        }
        return source.parser(
            collection.isMapping ? "while parsing a flow mapping" : "while parsing a flow sequence",
            collection.octet,
            collection.isMapping ? "did not find expected ',' or '}'" : "did not find expected ',' or ']'",
            mark
        )
    }

    private var blockError: YamlError {
        if isBeforeSeparator, !isFirstOnLine {
            let subject: String?
            switch character {
            case UInt8(ascii: ":"): subject = "mapping values"
            case UInt8(ascii: "-"): subject = "block sequence entries"
            case UInt8(ascii: "?"): subject = "mapping keys"
            default: subject = nil
            }
            if let subject {
                return source.scanner(nil, 0, "\(subject) are not allowed in this context", octet)
            }
        }
        if case .trailingContent = error, let root, root.isBlockCollection {
            return collectionError(isMapping: root.isMapping, from: root.octet)
        }
        let column = mark.column
        if let character, [UInt8(ascii: "]"), UInt8(ascii: "}"), UInt8(ascii: ",")].contains(character),
            open.isEmpty && events.count < 2 || before.map({ $0 == UInt8(ascii: ":") || $0 == UInt8(ascii: "-") }) == true
        {
            return nodeError("while parsing a block node")
        }
        if let collection = recent.last(where: { !$0.isFlow && $0.column <= column }) {
            return collectionError(isMapping: collection.isMapping, from: collection.octet)
        }
        return source.parser(nil, 0, "did not find expected <document start>", mark)
    }

    private func collectionError(isMapping: Bool, from start: Int) -> YamlError {
        source.parser(
            isMapping ? "while parsing a block mapping" : "while parsing a block collection",
            start,
            isMapping ? "did not find expected key" : "did not find expected '-' indicator",
            mark
        )
    }
}

extension YAML.Serialization.Event {
    fileprivate var isScalar: Bool {
        switch self {
        case .scalar, .alias: return true
        default: return false
        }
    }

    fileprivate var isMapping: Bool {
        if case .mappingStart = self { return true }
        return false
    }

    fileprivate func isEnd(at octet: Int) -> Bool {
        switch self {
        case .sequenceEnd(let position), .mappingEnd(let position): return position.octet == octet
        default: return false
        }
    }

    fileprivate var octet: Int {
        switch self {
        case .sequenceStart(_, _, _, let position), .mappingStart(_, _, _, let position): return position.octet
        default: return 0
        }
    }

    var start: Int {
        switch self {
        case .scalar(_, _, _, _, let position), .alias(_, let position): return position.octet
        default: return octet
        }
    }

    var isNode: Bool {
        switch self {
        case .scalar, .alias, .sequenceStart, .mappingStart: return true
        default: return false
        }
    }

    var isBlockCollection: Bool {
        switch self {
        case .sequenceStart(_, _, let style, _), .mappingStart(_, _, let style, _): return style == .block
        default: return false
        }
    }
}

extension YAML.Parse.Error {
    var octet: Int? {
        switch self {
        case .inputLimit, .eventLimit, .depthLimit, .scalarLimit:
            return nil

        case .keyLimit(let position), .invalidEncoding(let position), .unexpectedCharacter(_, let position),
            .unexpectedEnd(let position), .trailingContent(let position), .invalidIndentation(let position),
            .tabIndentation(let position), .duplicateDirective(let position), .unsupportedVersion(_, let position),
            .undefinedHandle(_, let position), .invalidTag(let position):
            return position.octet

        @unknown default:
            return nil
        }
    }
}
