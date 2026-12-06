# Veloce

[![CI](https://github.com/batuhansk/Veloce/actions/workflows/ci.yml/badge.svg)](https://github.com/batuhansk/Veloce/actions/workflows/ci.yml)
[![Documentation](https://img.shields.io/badge/docs-DocC-blue)](https://batuhansk.github.io/Veloce/documentation/veloce/)

Regular expressions for Swift with guaranteed linear-time matching, built on
Rust's [`regex`](https://github.com/rust-lang/regex) crate.

```swift
import Veloce

let entry = try Regex(#"(?<level>[A-Z]+) (?<message>.*)"#)

if let match = entry.firstMatch(in: "WARN disk almost full") {
    match["level"]    // "WARN"
    match["message"]  // "disk almost full"
}
```

Backtracking engines such as `NSRegularExpression` and Swift `Regex` can take
exponential time on some patterns. Veloce cannot: every search runs in time
proportional to the pattern and the input. That makes it safe for patterns and
text you do not control, and it is usually faster as well (see
[Performance](#performance)).

The trade-off is that backreferences and lookaround are not supported.

## Installation

Add the package to `Package.swift`:

```swift
.package(url: "https://github.com/batuhansk/Veloce.git", from: "1.0.0")
```

and depend on the `Veloce` product:

```swift
.target(name: "App", dependencies: ["Veloce"])
```

In Xcode, choose File > Add Package Dependencies and enter the repository URL.

Requirements: Swift 6.0 or later; iOS 15, macOS 12 or Mac Catalyst 15.

The Rust engine ships as a prebuilt, statically linked XCFramework attached to
each GitHub release. SwiftPM downloads it and verifies its checksum, so you do
not need a Rust toolchain.

## Usage

Compile a `Regex` once and reuse it. Compiling is far more expensive than
matching, and a compiled regex is `Sendable`, so one instance can serve many
tasks at the same time.

```swift
let number = try Regex(#"\d+"#)

number.isMatch("order 66")                       // true
number.firstMatch(in: "order 66")?.value         // "66"
number.matches(in: "1, 22, 333").map(\.value)    // ["1", "22", "333"]
number.matchCount(in: "1, 22, 333")              // 3
```

### Capture groups

Groups are available by index and by name. Group 0 is the whole match, and a
group that did not take part in the match is `nil`.

```swift
let date = try Regex(#"(?<year>\d{4})-(?<month>\d{2})(?:-(?<day>\d{2}))?"#)
let match = date.firstMatch(in: "Released 2024-05")!

match[1]          // "2024"
match["month"]    // "05"
match["day"]      // nil
match.range       // Range<String.Index> into the searched string
```

### Replacing and splitting

```swift
let date = try Regex(#"(?<y>\d{4})-(?<m>\d{2})-(?<d>\d{2})"#)
date.replacingMatches(in: "2024-05-17", with: "$d/$m/$y")    // "17/05/2024"

number.replacingMatches(in: "3 apples, 12 pears") { match in
    String(Int(match.value)! * 2)
}                                                            // "6 apples, 24 pears"

try Regex(#",\s*"#).split("a, b,,c")                         // ["a", "b", "", "c"]
```

### Options

```swift
let regex = try Regex("^error", options: [.caseInsensitive, .anchorsMatchLines])
```

Every option also has an inline form, such as `(?i)` and `(?m)`.

### Many patterns at once

`RegexSet` tests any number of patterns in a single pass over the input and
reports which ones matched.

```swift
let levels = try RegexSet([#"\bERROR\b"#, #"\bWARN\b"#, #"\bINFO\b"#])
levels.matchingIndices(in: "WARN retrying; ERROR gave up")   // [0, 1]
```

### Errors

Invalid patterns throw a `RegexError` that names the pattern and explains the
problem:

```swift
do {
    _ = try Regex("(unclosed")
} catch {
    print(error.message)
    // regex parse error:
    //     (unclosed
    //     ^
    // error: unclosed group
}
```

## Documentation

The [API documentation](https://batuhansk.github.io/Veloce/documentation/veloce/)
covers every type, the [pattern syntax](https://batuhansk.github.io/Veloce/documentation/veloce/syntax)
and a [migration guide from NSRegularExpression](https://batuhansk.github.io/Veloce/documentation/veloce/migratingfromnsregularexpression).

## Performance

Median time per operation on an Apple M5 Max running macOS 27.0.1, built with
Xcode 27.1 in release mode. Lower is better.

| Task | Veloce | NSRegularExpression | Swift Regex |
|---|---:|---:|---:|
| Find all words (130 KB) | 0.69 ms | 1.58 ms | 12.67 ms |
| Parse log lines with three groups (5k lines) | 3.92 ms | 2.85 ms | 12.36 ms |
| Validate emails (5k) | 0.17 ms | 2.08 ms | 10.90 ms |
| Split CSV (20k fields) | 0.91 ms | 2.08 ms | 7.93 ms |
| Replace all numbers (5k lines) | 1.06 ms | 8.39 ms | 58.37 ms |
| `(a+)+b` on 18 characters | 14 ns | 8.20 ms | 8,138 ms |

Veloce is faster at finding, validating, splitting and replacing. Extracting
capture groups from long matches is the exception: the engine first finds each
match with a DFA and then resolves groups in a second pass, and ICU's
backtracking is quicker at that on this input. The last row shows the cost of
backtracking. Each extra character doubles the time for the other two
engines, while Veloce sees that the input contains no `b` and returns at once.

Run the benchmarks yourself with:

```bash
scripts/build-xcframework.sh
cd Benchmarks && VELOCE_LOCAL_CORE=1 swift run -c release
```

## Development

You need Xcode 16 or later and [rustup](https://rustup.rs). The Rust toolchain
version is pinned in `rust-toolchain.toml` and is installed on first use.

```bash
scripts/build-xcframework.sh     # build the Rust core into VeloceCore.xcframework
VELOCE_LOCAL_CORE=1 swift test   # test against it
```

`VELOCE_LOCAL_CORE=1` tells `Package.swift` to use the local XCFramework
instead of the released one. Xcode reads the variable only at launch, so start
it with `VELOCE_LOCAL_CORE=1 xed .`.

The Swift API lives in `Sources/Veloce`. The Rust core, in `rust/`, exposes a
small C interface declared in `rust/include/veloce_core.h`. Keep the header in
sync with `rust/src/lib.rs` when changing it.

### Releasing

1. Add a section for the new version to `CHANGELOG.md` and merge it to `main`.
2. Run the [Release workflow](https://github.com/batuhansk/Veloce/actions/workflows/release.yml)
   with the version number.

The workflow runs the full test suite, builds the XCFramework, points
`Package.swift` at the new archive, commits and tags the result, and
publishes a GitHub release with notes from the changelog. It then resolves the
new tag from a clean package to confirm the release works, and finally
publishes the documentation for that release to GitHub Pages. The archive has a
[build provenance attestation](https://docs.github.com/en/actions/security-for-github-actions/using-artifact-attestations),
which you can check with `gh attestation verify VeloceCore.xcframework.zip -R batuhansk/Veloce`.

## License

MIT. See [LICENSE](LICENSE).
