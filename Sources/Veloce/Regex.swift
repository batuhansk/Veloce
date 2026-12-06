internal import VeloceCore

/// A compiled regular expression.
///
/// Matching runs in time linear in the size of the input, for every pattern.
/// The trade-off is that backreferences and lookaround are not supported; see
/// <doc:Syntax> for the full syntax.
///
/// Compiling is far more expensive than matching. Create a `Regex` once and
/// reuse it; it is `Sendable` and can be used from many tasks at the same time.
///
/// ```swift
/// let word = try Regex(#"\b\w+\b"#)
/// word.matches(in: "one two three").map(\.value)  // ["one", "two", "three"]
/// ```
public struct Regex: Sendable {
    /// The pattern this regex was compiled from.
    public let pattern: String

    /// The options this regex was compiled with.
    public let options: Options

    let handle: RegexHandle

    /// Compiles `pattern`.
    ///
    /// - Throws: ``RegexError`` if the pattern is malformed, uses unsupported
    ///   syntax such as lookaround, or compiles to a program larger than the
    ///   engine's size limit.
    public init(_ pattern: String, options: Options = []) throws(RegexError) {
        self.pattern = pattern
        self.options = options
        self.handle = try RegexHandle(pattern: pattern, options: options)
    }

    /// The number of capture groups in the pattern, not counting group 0.
    public var groupCount: Int { handle.groupNames.count - 1 }

    /// The names of the named capture groups, in the order they appear.
    public var groupNames: [String] { handle.groupNames.compactMap { $0 } }

    /// Returns `text` with every regex metacharacter escaped, so that it
    /// matches literally when used as or inside a pattern.
    public static func escape(_ text: String) -> String {
        takeString(withUTF8(text) { veloce_escape($0.baseAddress, $0.count) })
    }

    // MARK: Matching

    /// Returns whether the pattern matches anywhere in `input`.
    ///
    /// This is the fastest query: it stops at the first match and does not
    /// resolve capture groups.
    public func isMatch(_ input: String) -> Bool {
        withUTF8(input) { veloce_regex_is_match(handle.raw, $0.baseAddress, $0.count) }
    }

    /// Returns the leftmost match in `input`, or `nil` if there is none.
    public func firstMatch(in input: String) -> Match? {
        let input = contiguous(input)
        let slotCount = handle.groupNames.count * 2
        return withUnsafeTemporaryAllocation(of: Int.self, capacity: slotCount) { slots in
            let found = withUTF8(input) {
                veloce_regex_first(handle.raw, $0.baseAddress, $0.count, slots.baseAddress, slotCount)
            }
            guard found else { return nil }
            let storage = MatchStorage(slots: Array(slots), stride: slotCount, groupIndices: handle.groupIndices)
            return Match(input: input, storage: storage, base: 0)
        }
    }

    /// Returns every non-overlapping match in `input`, from left to right.
    public func matches(in input: String) -> [Match] {
        let input = contiguous(input)
        let stride = handle.groupNames.count * 2
        let storage = withSlots(in: input, includeGroups: true) {
            MatchStorage(slots: Array($0), stride: stride, groupIndices: handle.groupIndices)
        }
        return Swift.stride(from: 0, to: storage.slots.count, by: stride).map {
            Match(input: input, storage: storage, base: $0)
        }
    }

    /// Returns the number of non-overlapping matches in `input`.
    ///
    /// Cheaper than `matches(in:).count`, which has to build every match.
    public func matchCount(in input: String) -> Int {
        withUTF8(input) { veloce_regex_count(handle.raw, $0.baseAddress, $0.count) }
    }

    // MARK: Replacing

    /// Returns `input` with matches replaced by `template`.
    ///
    /// The template can refer to capture groups: `$1` or `${1}` by number,
    /// `$name` or `${name}` by name. Write `$$` for a literal dollar sign.
    /// A reference to a group that did not participate expands to nothing.
    /// To insert text without interpreting `$`, use
    /// ``replacingMatches(in:maxReplacements:with:)`` or escape the dollars.
    ///
    /// - Parameters:
    ///   - input: The string to search.
    ///   - template: The replacement text.
    ///   - maxReplacements: The most matches to replace, from the left.
    public func replacingMatches(in input: String, with template: String, maxReplacements: Int = .max) -> String {
        guard maxReplacements > 0 else { return input }
        let limit = maxReplacements == .max ? 0 : maxReplacements
        var output = VeloceString()
        let replaced = withUTF8(input) { text in
            withUTF8(template) { template in
                veloce_regex_replace(
                    handle.raw, text.baseAddress, text.count,
                    template.baseAddress, template.count, limit, &output
                )
            }
        }
        return replaced ? takeString(output) : input
    }

    /// Returns `input` with each match replaced by the string `transform`
    /// returns for it.
    ///
    /// ```swift
    /// let number = try Regex(#"\d+"#)
    /// number.replacingMatches(in: "3 apples, 12 pears") { String(Int($0.value)! * 2) }
    /// // "6 apples, 24 pears"
    /// ```
    public func replacingMatches<E: Error>(
        in input: String,
        maxReplacements: Int = .max,
        with transform: (Match) throws(E) -> String
    ) throws(E) -> String {
        guard maxReplacements > 0 else { return input }
        var output = ""
        var tail = input.startIndex
        for match in matches(in: input).prefix(maxReplacements) {
            output += input[tail..<match.range.lowerBound]
            output += try transform(match)
            tail = match.range.upperBound
        }
        output += input[tail...]
        return output
    }

    // MARK: Splitting

    /// Returns the pieces of `input` between matches.
    ///
    /// Unlike `Collection.split`, empty pieces are kept by default, so
    /// splitting `"a,,b"` on `,` yields `["a", "", "b"]`.
    ///
    /// - Parameters:
    ///   - input: The string to split.
    ///   - maxSplits: The most times to split. The last piece holds the rest
    ///     of the input.
    ///   - omittingEmptySubsequences: Whether to drop empty pieces.
    public func split(
        _ input: String,
        maxSplits: Int = .max,
        omittingEmptySubsequences: Bool = false
    ) -> [Substring] {
        precondition(maxSplits >= 0, "maxSplits must be non-negative")
        let input = contiguous(input)
        return withSlots(in: input, includeGroups: false) { slots in
            var pieces: [Substring] = []
            var start = input.startIndex
            var splits = 0
            var offset = 0
            while offset < slots.count, splits < maxSplits {
                let lower = input.utf8Index(slots[offset])
                let upper = input.utf8Index(slots[offset + 1])
                offset += 2
                let piece = input[start..<lower]
                start = upper
                splits += 1
                if !(omittingEmptySubsequences && piece.isEmpty) {
                    pieces.append(piece)
                }
            }
            let rest = input[start...]
            if !(omittingEmptySubsequences && rest.isEmpty) {
                pieces.append(rest)
            }
            return pieces
        }
    }

    // MARK: Internals

    private func withSlots<R>(
        in input: String,
        includeGroups: Bool,
        _ body: (UnsafeBufferPointer<Int>) -> R
    ) -> R {
        let buffer = withUTF8(input) { veloce_regex_all(handle.raw, $0.baseAddress, $0.count, includeGroups) }
        defer { veloce_buffer_free(buffer) }
        return body(UnsafeBufferPointer(start: buffer.data, count: buffer.len))
    }
}

extension Regex: Hashable {
    /// Two regexes are equal when they were compiled from the same pattern
    /// with the same options.
    public static func == (lhs: Regex, rhs: Regex) -> Bool {
        lhs.pattern == rhs.pattern && lhs.options == rhs.options
    }

    public func hash(into hasher: inout Hasher) {
        hasher.combine(pattern)
        hasher.combine(options)
    }
}

extension Regex: CustomStringConvertible, CustomDebugStringConvertible {
    public var description: String { pattern }
    public var debugDescription: String { "Regex(\(String(reflecting: pattern)))" }
}

extension Regex {
    /// Flags that change how a pattern is interpreted.
    ///
    /// Each option has an inline equivalent that can be used inside the
    /// pattern, such as `(?i)` for ``caseInsensitive``.
    public struct Options: OptionSet, Hashable, Sendable {
        public let rawValue: UInt32

        public init(rawValue: UInt32) {
            self.rawValue = rawValue
        }

        /// Match letters regardless of case, using Unicode simple case folding. `(?i)`
        public static let caseInsensitive = Options(rawValue: 1 << 0)

        /// Make `^` and `$` match at the start and end of each line, not only
        /// of the input. `(?m)`
        public static let anchorsMatchLines = Options(rawValue: 1 << 1)

        /// Let `.` match `\n`. `(?s)`
        public static let dotMatchesLineSeparators = Options(rawValue: 1 << 2)

        /// Ignore whitespace in the pattern and allow `#` comments. `(?x)`
        public static let allowCommentsAndWhitespace = Options(rawValue: 1 << 3)

        /// Make quantifiers lazy by default and `?`-suffixed ones greedy. `(?U)`
        public static let reluctantQuantifiers = Options(rawValue: 1 << 4)

        /// Treat `\r\n` as a line terminator for `^`, `$` and `.`. `(?R)`
        public static let crlfLineTerminators = Options(rawValue: 1 << 5)
    }
}
