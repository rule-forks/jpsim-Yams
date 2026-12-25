import Foundation
import Yams

enum Writing {
    static func again(_ document: Document) throws -> String {
        var random = Random(seed: document.choices)
        var sequence = try compose_all(yaml: document.text)
        var roots: [Node] = []
        while let root = sequence.next() { roots.append(root) }
        if let error = sequence.error { throw error }
        let text = try serialize(roots, options(&random))
        do { return try text + "\n---\n" + Reading.nodes(Parser(yaml: document.reread(text))) } catch { throw Refusal(given: [text], error: error) }
    }

    static func nodes(_ document: Document) throws -> String {
        var random = Random(seed: document.choices)
        let options = options(&random)
        let count = random.number(1...3)
        return try serialize((0..<count).map { _ in node(&random, document.spelled) }, options)
    }

    static func values(_ document: Document) throws -> String {
        var random = Random(seed: document.choices)
        let value = Value(&random, document.spelled)
        let encoder = YAMLEncoder()
        encoder.options = options(&random)
        let text = try encoder.encode(value)
        do {
            return try text + "\n---\n" + Reading.described(YAMLDecoder().decode(Value.self, from: text))
        } catch {
            throw Refusal(given: [text], error: error)
        }
    }

    private static func serialize(_ nodes: [Node], _ options: Emitter.Options) throws -> String {
        try Yams.serialize(
            nodes: nodes, canonical: options.canonical, indent: options.indent, width: options.width, allowUnicode: options.allowUnicode,
            lineBreak: options.lineBreak, explicitStart: options.explicitStart, explicitEnd: options.explicitEnd, version: options.version,
            sortKeys: options.sortKeys, sequenceStyle: options.sequenceStyle, mappingStyle: options.mappingStyle,
            newLineScalarStyle: options.newLineScalarStyle
        )
    }

    private static func options(_ random: inout Random) -> Emitter.Options {
        Emitter.Options(
            canonical: random.chance(8), indent: random.pick([0, 0, 0, 1, 2, 3, 4, 9, 12]), width: random.pick([0, 0, -1, 10, 20, 40, 80, 200]),
            allowUnicode: random.chance(50), lineBreak: random.pick([.ln, .ln, .ln, .cr, .crln]), explicitStart: random.chance(20),
            explicitEnd: random.chance(20), version: random.chance(10) ? (1, random.number(1...2)) : nil, sortKeys: random.chance(20),
            sequenceStyle: random.pick([.any, .any, .block, .flow]), mappingStyle: random.pick([.any, .any, .block, .flow]),
            newLineScalarStyle: random.pick([.any, .any, .literal, .folded, .doubleQuoted, .singleQuoted, .plain])
        )
    }

    private static func node(_ random: inout Random, _ spelled: (String) -> String, depth: Int = 0) -> Node {
        let anchor = random.chance(6) ? Anchor(rawValue: random.pick(["a", "b-1", "x_y"])) : nil
        let tag = Tag(random.chance(85) ? .implicit : random.pick([.str, .int, .seq, .map, .set, .null, .init(rawValue: "!own"), .init(rawValue: "tag:example.com,2026:a b"), .init(rawValue: "!")]))
        switch random.number(0...(depth > 3 ? 9 : 15)) {
        case 0...9:
            return Node(spelled(Document.string(&random)), tag, random.pick([.any, .any, .plain, .singleQuoted, .doubleQuoted, .literal, .folded]), anchor)
        case 10...12:
            return Node((0..<random.number(0...4)).map { _ in node(&random, spelled, depth: depth + 1) }, tag, random.pick([.any, .block, .flow]), anchor)
        default:
            let pairs = (0..<random.number(0...4)).map { _ in (node(&random, spelled, depth: random.chance(90) ? 9 : depth + 1), node(&random, spelled, depth: depth + 1)) }
            return Node(pairs, tag, random.pick([.any, .block, .flow]), anchor)
        }
    }
}
