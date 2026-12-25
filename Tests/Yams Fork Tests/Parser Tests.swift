import Testing
import Yams

@Suite struct `Parser Tests` {
    private func fault(_ yaml: String) -> String? {
        do {
            _ = try compose_all(yaml: yaml).reduce(into: 0) { count, _ in count += 1 }
            let parser = try Parser(yaml: yaml)
            while try parser.nextRoot() != nil {}
            return nil
        } catch {
            return "\(error)".split(separator: ":\n").first.map(String.init)
        }
    }

    @Test(
        arguments: [
            "a: [b,\nc\n]\n",
            "a: [\n  b, c\n]# note\n",
            "a: \n  - b\n  - \"c\"# note\n",
        ]
    ) func `flow lines stand at any indentation and a comment needs no space`(_ yaml: String) throws {
        #expect(try compose(yaml: yaml)?["a"]?.array(of: String.self) == ["b", "c"])
    }

    @Test func `anchor ends before a colon`() throws {
        let item = try compose(yaml: "- &name:\n    a: b\n")?.sequence?.first?.mapping?.first
        #expect(item?.key.anchor?.rawValue == nil)
        #expect(item?.key.null != nil)
        #expect(item?.value["a"]?.string == "b")
    }

    @Test func `anchor lives as long as its parser`() throws {
        let parser = try Parser(yaml: "- &name a\n")
        let root = try parser.nextRoot()
        #expect(root?.sequence?.first?.anchor?.rawValue == "name")
    }

    @Test func `mark of a node is that of its anchor and tag`() throws {
        let root = try compose(yaml: "a: &x # note\n  !!str b\nc:\nd: ''\n")
        #expect(root?["a"]?.mark?.description == "1:4")
        #expect(root?["c"]?.mark?.description == "3:3")
        #expect(root?["d"]?.mark?.description == "4:4")
    }

    @Test func `document before a fault is given first`() throws {
        let parser = try Parser(yaml: "[a] b\n")
        #expect(try parser.nextRoot() == ["a"])
        #expect(throws: YamlError.self) { try parser.nextRoot() }
    }

    @Test(
        arguments: [
            ("[{},&a]", "1:5"),
            ("['''',&a]", "1:7"),
            ("[[a],!!null ]", "1:6"),
        ]
    ) func `mark of an empty value between brackets is that of its anchor or tag`(_ yaml: String, _ mark: String) throws {
        #expect(try compose(yaml: yaml)?.sequence?.last?.mark?.description == mark)
    }

    @Test func `mark of a value left out after a key that ends in a hyphen is that of the next key`() throws {
        #expect(try compose(yaml: "? a-\nb: 1\n")?.mapping?.first?.value.mark?.description == "2:1")
    }

    @Test func `a plain text with a lone exclamation mark is decoded by its content`() throws {
        #expect(try YAMLDecoder().decode([Bool].self, from: "- ! yes\n") == [true])
        #expect(try compose(yaml: "! yes")?.any as? String == "yes")
    }

    @Test(arguments: ["|\n# note\n", "--- |\n\n# note\n--- b\n"]) func `a comment may follow a block text without text`(_ yaml: String) throws {
        let parser = try Parser(yaml: yaml)
        #expect(try parser.nextRoot()?.string == "")
        #expect(try parser.nextRoot()?.string == (yaml.contains("b") ? "b" : nil))
    }

    @Test(
        arguments: [
            (" a: 1\nb: 2\n", 1), ("!a !b c\n", 1), ("&a,b\n", 1), ("[a] b\n", 1), ("|\n...]\n", 1), ("'a' !!\n", 0), ("[a] b: c\n", 0),
            (">\n'b\n", 0), ("--- [a] b: c\n", 1),
        ]
    ) func `a document before a fault is given as the original gives it`(_ yaml: String, _ count: Int) throws {
        let parser = try Parser(yaml: yaml)
        for _ in 0..<count { #expect(try parser.nextRoot() != nil) }
        #expect(throws: YamlError.self) { try parser.nextRoot() }
    }

    static let faults: [(yaml: String, text: String)] = [
        (
            "%A b\r\n\r\n---\r\n",
            "1:3: error: scanner: while scanning a directive in line 1, column 1\nfound unknown directive name"
        ),
        (
            "'''a\n",
            "2:1: error: scanner: while scanning a quoted scalar in line 1, column 1\nfound unexpected end of stream"
        ),
        (
            "a: 1\n b: 2\n",
            "2:3: error: scanner: mapping values are not allowed in this context"
        ),
        (
            "a:\n  b: 1\n c: 2\n",
            "3:2: error: parser: while parsing a block mapping in line 1, column 1\ndid not find expected key"
        ),
        (
            "- a\nb: 1\n",
            "2:1: error: parser: while parsing a block collection in line 1, column 1\ndid not find expected '-' indicator"
        ),
        (
            "a: 1\nb\n",
            "3:1: error: scanner: while scanning a simple key in line 2, column 1\ncould not find expected ':'"
        ),
        (
            "a: [b\n",
            "2:1: error: parser: while parsing a flow sequence in line 1, column 4\ndid not find expected ',' or ']'"
        ),
        (
            "a: \"\\q\"\n",
            "1:5: error: scanner: while parsing a quoted scalar in line 1, column 4\nfound unknown escape character"
        ),
        (
            "a: @b\n",
            "1:4: error: scanner: while scanning for the next token in line 1, column 4\nfound character that cannot start any token"
        ),
        (
            "%A b\n---\n",
            "1:3: error: scanner: while scanning a directive in line 1, column 1\nfound unknown directive name"
        ),
    ]

    @Test(arguments: faults) func `fault has the words and the place of the original`(_ yaml: String, _ text: String) {
        #expect(fault(yaml) == text)
    }

    @Test(arguments: [1000, 1001]) func `collections nest a thousand deep`(_ depth: Int) {
        let yaml = String(repeating: "[", count: depth) + String(repeating: "]", count: depth)
        let expected =
            "1:1001: error: scanner: while increasing flow level in line 1, column 1001\n"
            + "exceeded maximum nesting depth"
        #expect(fault(yaml) == (depth > 1000 ? expected : nil))
    }
}
