import Yams

Same(
    make: Document.init,
    show: \.text,
    causes: Document.causes,
    operations: [
        ("read into nodes", { try Reading.nodes(Parser(yaml: $0.text, encoding: .utf8)) }),
        ("read UTF-16 into nodes", { try Reading.nodes(Parser(yaml: $0.text, encoding: .utf16)) }),
        ("read bytes into nodes", { try Reading.nodes(Parser(yaml: $0.bytes)) }),
        ("read into objects", { try Reading.objects($0.text) }),
        ("read into Codable values", { try Reading.values($0.text) }),
        ("write what was read, and read it again", { try Writing.again($0) }),
        ("write nodes", { try Writing.nodes($0) }),
        ("write Codable values, and read them again", { try Writing.values($0) }),
    ]
).run()
