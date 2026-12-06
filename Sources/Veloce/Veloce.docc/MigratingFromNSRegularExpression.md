# Migrating from NSRegularExpression

Map common `NSRegularExpression` code to Veloce.

## Overview

Veloce works with `String` and `String.Index` directly, so there is no need for
`NSRange` conversions. Most code becomes shorter.

### Testing for a match

```swift
// NSRegularExpression
let ns = try NSRegularExpression(pattern: #"\d+"#)
let found = ns.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) != nil

// Veloce
let regex = try Regex(#"\d+"#)
let found = regex.isMatch(text)
```

### Reading capture groups

```swift
// NSRegularExpression
if let result = ns.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
   let range = Range(result.range(withName: "year"), in: text) {
    let year = text[range]
}

// Veloce
if let year = regex.firstMatch(in: text)?["year"] {
    // year is a Substring
}
```

### Replacing

Templates use `$1` and `${name}` in both APIs. Veloce also accepts `$name`
without braces, and writes a literal dollar sign as `$$` rather than `\$`.

```swift
// NSRegularExpression
let output = ns.stringByReplacingMatches(
    in: text, range: NSRange(text.startIndex..., in: text), withTemplate: "<$1>")

// Veloce
let output = regex.replacingMatches(in: text, with: "<$1>")
```

### Options

| NSRegularExpression.Options | Regex.Options |
|---|---|
| `.caseInsensitive` | ``Regex/Options-swift.struct/caseInsensitive`` |
| `.anchorsMatchLines` | ``Regex/Options-swift.struct/anchorsMatchLines`` |
| `.dotMatchesLineSeparators` | ``Regex/Options-swift.struct/dotMatchesLineSeparators`` |
| `.allowCommentsAndWhitespace` | ``Regex/Options-swift.struct/allowCommentsAndWhitespace`` |
| `.ignoreMetacharacters` | Use ``Regex/escape(_:)`` on the pattern |
| `.useUnicodeWordBoundaries` | Always on |
| `.useUnixLineSeparators` | The default; see ``Regex/Options-swift.struct/crlfLineTerminators`` |

### Behaviour differences

- Backreferences and lookaround are not supported. See <doc:Syntax>.
- Ranges are `String.Index` values into the searched string, not UTF-16
  offsets. Convert with `NSRange(match.range, in: text)` when you need one.
- Alternation is leftmost-first, as in `NSRegularExpression`, so `sam|samwise`
  matches `sam` in `samwise`.
