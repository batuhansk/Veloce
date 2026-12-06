# Changelog

All notable changes to this project are documented here. The format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and the project
adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [1.0.0] - 2026-12-06

First stable release. The API has been redesigned since 0.1.0 and is not
source compatible with it.

### Added

- `Match` exposes `String.Index` ranges, group access by index and by name,
  and is `Hashable`.
- `Regex.Options` for case-insensitive, multi-line, dot-all, verbose,
  lazy-by-default and CRLF matching.
- `Regex.replacingMatches(in:maxReplacements:with:)` with a closure, using
  typed throws.
- `Regex.split(_:maxSplits:omittingEmptySubsequences:)`.
- `Regex.escape(_:)`, `Regex.groupNames`, `RegexSet.patterns`.
- Mac Catalyst support.
- DocC documentation, including a syntax reference and a migration guide.

### Changed

- Requires Swift 6.0, iOS 15, macOS 12 or Mac Catalyst 15. The package builds
  in the Swift 6 language mode with complete concurrency checking.
- Initializers use typed throws: `throws(RegexError)`.
- `RegexError` is a struct carrying the failing pattern and the engine's
  message. For sets, it names the pattern that failed.
- `matches(in:)` returns `[Match]` instead of `[String]`.
- `replacing(_:with:)` and `replacingAll(_:with:)` are now
  `replacingMatches(in:with:maxReplacements:)`.
- `captureCount` is now `groupCount` and no longer counts group 0.
- `RegexSet.matchingPatterns(_:)` is now `matchingIndices(in:)`, and
  `patternCount` is now `count`.
- The Rust core is exposed through a small hand-written C interface instead of
  generated swift-bridge bindings. Inputs are no longer copied on each call.

### Removed

- `captures(in:)` and `captureGroup(in:group:)`. Use `firstMatch(in:)` and
  subscript the match.
- tvOS and watchOS, which were declared before but never shipped a binary.

### Fixed

- Tagged releases resolve. The 0.1.0 tag pointed at a `Package.swift` whose
  version and checksum were still placeholders.

## 0.1.0 - 2026-01-05

Initial experimental release.

[1.0.0]: https://github.com/batuhansk/Veloce/releases/tag/1.0.0
