# jpsim-Yams

Building this package gives a work under the AGPL 3.0 (`LICENSE`) or under rule.codes' commercial licence, sold at https://rule.codes.

A fork of `jpsim/Yams`. Not affiliated with `jpsim`.

The API of [Yams](https://github.com/jpsim/Yams) 6.4.1, over rule.codes and without C code.

Code that is written against Yams builds against this package when its manifest changes the lines below. The module is still `Yams`, and Yams' own tests pass against it.

| Yams' name | What gives it here |
|---|---|
| Reading text: `Parser`, `load`, `compose`, `YAMLDecoder` | [yaml](https://github.com/rule-codes/yaml), rule.codes' reader of YAML 1.2.2, in place of the C library libyaml. This package turns its events into Yams' nodes, and its faults into libyaml's messages |
| Writing text: `Emitter`, `serialize`, `dump`, `YAMLEncoder` | libyaml's layout, written again in Swift: where a line breaks and which quotes a text takes are libyaml's own choices, and files written before stay the same |
| `Node`, `Tag`, `Resolver`, `Constructor`, anchors and `Codable` | Yams' code: its loose tree and the rules of YAML 1.1, such as `yes` for true |

```swift
// Yams' package
.package(url: "https://github.com/jpsim/Yams.git", from: "6.4.1")
.product(name: "Yams", package: "Yams")

// This fork
.package(url: "https://github.com/rule-forks/jpsim-Yams", branch: "main")
.product(name: "Yams", package: "jpsim-Yams")
```

On Apple platforms the manifest also declares at least version 27 for each platform it builds for, because this package does:

```swift
platforms: [.macOS("27.0"), .iOS("27.0")]
```

SwiftPM names a package by the last part of its URL, so the `package:` name changes in every product the manifest takes from it. A target that takes Yams by the name `"Yams"` alone also changes to `.product(…)` as above.

Where another dependency still takes the original, the root package also sets a mirror, with the original's URL exactly as that dependency writes it, `.git` included:

```sh
swift package config set-mirror --original https://github.com/jpsim/Yams.git --mirror https://github.com/rule-forks/jpsim-Yams
```

On Apple platforms a mirror helps only where the package that takes the original declares version 27 too: SwiftPM refuses a package that depends on one with a higher minimum version than its own. Most libraries declare a lower one, and such a library needs a fork of its own before it can stand beside this one there. Linux has no such limit.

Name the branch `main`: there are no version tags until rule.codes' packages have theirs. It builds with Swift 6.4 for Linux and for macOS, iOS, tvOS, watchOS and visionOS 27. No rule.codes package depends on this one.

## What differs from Yams 6.4.1

- missing `CYaml.*`: the C library libyaml, which Yams builds as a module of its own and never offered as a product, is not here. Code that writes `import CYaml` does not build.
libyaml reads YAML 1.1, with rules of its own, and rule.codes' yaml reads YAML 1.2.2. Where the two standards or libyaml's own rules differ, this fork follows YAML 1.2.2. `rule codes fork input` gives both packages the same documents, made from a seed by `Tests/Same Input`, and finds these differences and no other:

- input `a tab in place of a space`: read here, also in an empty line and as the first character of a block text. libyaml refuses a tab after an indicator.
- input `an entry without a key`: read here, in block and in flow style. libyaml refuses it.
- input `a colon beside a bracket`: between brackets a text may start with a colon, and a key may end directly before the bracket. libyaml refuses both.
- input `a key on two lines between brackets`: read here. libyaml refuses it.
- input `a document end without a document`: `...` with nothing before it is read here as no document. libyaml refuses it.
- input `a document without a start after a document end`: read here. libyaml asks for `---`.
- input `a tag directly before a bracket`: the tag of an empty value, as in `[!!str]`, is read here. libyaml refuses it.
- input `a number sign inside a tag`: part of the tag here. libyaml refuses it.
- input `an exclamation mark inside a tag`: refused here. libyaml takes it into the tag.
- input `a line or paragraph separator`: the characters U+0085, U+2028 and U+2029, written as themselves, are text here. libyaml ends a line at them. A text that holds one is written here in double quotes with an escape, which both read back as the same text.
- input `a byte-order mark`: at the start of a document it has no width here, so a block mapping after it is read; inside a document it is refused outside quotes. libyaml counts it as a column, and takes it into the text.
- input `a comment directly after a directive`: refused here without a space before it. libyaml reads it.
- input `a block text no deeper than its collection`: refused here, as in a `-` with `|` straight below it. libyaml reads it.
- input `a question mark between brackets`: `?a` is a text here and a key in libyaml.
- input `a lone hyphen between brackets`: refused here. libyaml reads it as a text.
- input `a directive after a document that has no end`: refused here without `...` before it. libyaml reads it.
- input `a blank line in a block text without text`: refused here where the line is deeper than the comment after it. libyaml reads an empty text.
- input `another message`: in a file with more than one fault, or an unusual one, the message can name another fault or another place than libyaml's.
- input `another result before a refusal`: such a file can give a document more, or one fewer, before the error than libyaml does.

## License

This package's own code is under AGPL 3.0 only, in `LICENSE`. rule.codes sells a commercial licence for it at https://rule.codes. The names, tests and code of Yams are JP Simard's, under the MIT licence in `LICENSE-MIT`. The layout and the messages of libyaml are Ingy döt Net's and Kirill Simonov's, under the MIT licence in `LICENSE-MIT-LIBYAML`. Each file that comes from either keeps its notice.
