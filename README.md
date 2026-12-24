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

Name the branch `main`: there are no version tags until rule.codes' packages have theirs. It builds with Swift 6.4 for Linux and for macOS, iOS, tvOS, watchOS and visionOS 27. No rule.codes package depends on this one.

## What differs from Yams 6.4.1

- missing `CYaml.*`: the C library libyaml, which Yams builds as a module of its own and never offered as a product, is not here. Code that writes `import CYaml` does not build.
- Text that YAML 1.2.2 allows and libyaml refuses is read here: a tab after an indicator, a mapping entry without a key, a colon at the start of a word between brackets, a key and its colon on two lines between brackets. libyaml reads YAML 1.1, and rule.codes' yaml reads YAML 1.2.2.
- The characters U+0085, U+2028 and U+2029, written as themselves, are text here. libyaml ends a line at them.
- Between brackets, `?a` is a text here and a key in libyaml, and a lone `-` is refused here. A directive that follows a document without `...` is refused here, and so is a block scalar without text whose blank lines are deeper than the comment after it.
- In a file with more than one fault, or an unusual one, the message can name another fault or another place than libyaml's. No test of Yams reaches this difference or the ones above.

## License

This package's own code is under AGPL 3.0 only, in `LICENSE`. rule.codes sells a commercial licence for it at https://rule.codes. The names, tests and code of Yams are JP Simard's, under the MIT licence in `LICENSE-MIT`. The layout and the messages of libyaml are Ingy döt Net's and Kirill Simonov's, under the MIT licence in `LICENSE-MIT-LIBYAML`. Each file that comes from either keeps its notice.
