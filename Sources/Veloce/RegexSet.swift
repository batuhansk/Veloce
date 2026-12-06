internal import VeloceCore

/// A group of patterns matched against an input in a single pass.
///
/// Use a set when you need to know which of many patterns match, such as
/// routing log lines or classifying input. Matching a set is much faster than
/// running each pattern in turn, but a set reports only *which* patterns
/// matched, not where. Compile the patterns you are interested in as separate
/// ``Regex`` values to find the matches themselves.
///
/// ```swift
/// let levels = try RegexSet([#"\bERROR\b"#, #"\bWARN\b"#, #"\bINFO\b"#])
/// levels.matchingIndices(in: "WARN retrying; ERROR gave up")  // [0, 1]
/// ```
public struct RegexSet: Sendable {
    /// The patterns in the set, in the order given at creation.
    public let patterns: [String]

    /// The options every pattern in the set was compiled with.
    public let options: Regex.Options

    let handle: RegexSetHandle

    /// Compiles `patterns` into a set.
    ///
    /// - Throws: ``RegexError`` for the first pattern that fails to compile.
    public init(_ patterns: [String], options: Regex.Options = []) throws(RegexError) {
        self.patterns = patterns
        self.options = options
        self.handle = try RegexSetHandle(patterns: patterns, options: options)
    }

    /// The number of patterns in the set.
    public var count: Int { handle.count }

    /// Returns whether any pattern matches anywhere in `input`.
    public func isMatch(_ input: String) -> Bool {
        withUTF8(input) { veloce_set_is_match(handle.raw, $0.baseAddress, $0.count) }
    }

    /// Returns the indices into ``patterns`` of every pattern that matches
    /// anywhere in `input`, in ascending order.
    public func matchingIndices(in input: String) -> [Int] {
        let count = handle.count
        guard count > 0 else { return [] }
        return withUnsafeTemporaryAllocation(of: Bool.self, capacity: count) { flags in
            let matched = withUTF8(input) {
                veloce_set_matches(handle.raw, $0.baseAddress, $0.count, flags.baseAddress)
            }
            var indices: [Int] = []
            indices.reserveCapacity(matched)
            for index in 0..<count where flags[index] {
                indices.append(index)
            }
            return indices
        }
    }
}

extension RegexSet: Hashable {
    public static func == (lhs: RegexSet, rhs: RegexSet) -> Bool {
        lhs.patterns == rhs.patterns && lhs.options == rhs.options
    }

    public func hash(into hasher: inout Hasher) {
        hasher.combine(patterns)
        hasher.combine(options)
    }
}
