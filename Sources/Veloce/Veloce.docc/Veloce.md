# ``Veloce``

Regular expressions for Swift with guaranteed linear-time matching.

## Overview

Veloce wraps Rust's [`regex`](https://docs.rs/regex) crate, the engine behind
ripgrep, behind a small Swift API. Every search finishes in time proportional
to the size of the pattern and the input, so a malicious or careless pattern
cannot hang your app with catastrophic backtracking.

```swift
import Veloce

let entry = try Regex(#"(?<level>[A-Z]+) (?<message>.*)"#)

if let match = entry.firstMatch(in: "WARN disk almost full") {
    match["level"]    // "WARN"
    match["message"]  // "disk almost full"
}
```

Compile a ``Regex`` once and reuse it. Compiled regexes are immutable and
`Sendable`, so a single instance can serve any number of concurrent tasks.

### When to use Veloce

Veloce is a good fit when patterns or inputs come from users or the network,
when you process large amounts of text, or when you need to test many
patterns at once with ``RegexSet``.

It does not support backreferences or lookaround, which cannot be matched in
linear time. If you need them, use Swift `Regex` or `NSRegularExpression`.

## Topics

### Essentials

- ``Regex``
- ``Match``
- ``RegexError``

### Matching many patterns

- ``RegexSet``

### Articles

- <doc:Syntax>
- <doc:MigratingFromNSRegularExpression>
