import Foundation
import Testing
import Yams

@Suite struct `Emitter Tests` {
    @Test func `line breaks at the first space past the width`() throws {
        let node = Node("aaaa bbbb cccc dddd")
        #expect(try serialize(node: node, width: 10) == "aaaa bbbb cccc\n  dddd\n")
        #expect(try serialize(node: Node("aaaa bbbb cccc  'd", .implicit, .doubleQuoted), width: 10)
            == "\"aaaa bbbb cccc\n  \\ 'd\"\n")
    }

    @Test func `long key takes a question mark`() throws {
        let key = String(repeating: "a", count: 129)
        #expect(try serialize(node: [Node(key): "b"]) == "? \(key)\n: b\n")
    }

    @Test func `a fraction of a second keeps its leading zeros and drops its trailing ones`() throws {
        let node = try Node(Date(timeIntervalSinceReferenceDate: 0.0625))
        #expect(node.string == "2001-01-01T00:00:00.063Z")
        #expect(try YAMLEncoder().encode(Date(timeIntervalSinceReferenceDate: 0.0625)) == "2001-01-01T00:00:00.0625Z\n")
        #expect(try YAMLEncoder().encode(Date(timeIntervalSinceReferenceDate: 0.5)) == "2001-01-01T00:00:00.5Z\n")
    }

    @Test func `canonical form names each tag`() throws {
        let expected = """
            ---
            !!map {
              ? !!str "a"
              : !!seq [
                !!int "1",
              ],
            }

            """
        #expect(try serialize(node: ["a": [1]], canonical: true) == expected)
    }

    @Test func `text that ends in blank lines ends its document`() throws {
        let nodes = [Node("a\n\n", .implicit, .literal), Node("b")]
        #expect(try serialize(nodes: nodes) == "|+\n  a\n\n--- b\n")
        #expect(try serialize(node: nodes[0]) == "|+\n  a\n\n...\n")
    }

    @Test func `anchor with another character is refused`() {
        #expect(throws: YamlError.self) {
            let anchor: Anchor = "a.b"
            _ = try serialize(node: Node("c", .implicit, .any, anchor))
        }
    }
}
