/// A match of a ``Regex`` in a string, with the ranges of its capture groups.
///
/// Group 0 is the whole match. Groups that did not take part in the match,
/// such as the unused side of an alternation, are `nil`.
///
/// ```swift
/// let date = try Regex(#"(?<year>\d{4})-(?<month>\d{2})(-(?<day>\d{2}))?"#)
/// let match = date.firstMatch(in: "Released 2024-05")!
/// match.value          // "2024-05"
/// match[1]             // "2024"
/// match["month"]       // "05"
/// match["day"]         // nil
/// ```
public struct Match: Sendable {
    /// The string that was searched.
    public let input: String

    /// UTF-8 offsets shared by every match from one search.
    let storage: MatchStorage
    /// Index of this match's first slot in `storage.slots`.
    let base: Int

    init(input: String, storage: MatchStorage, base: Int) {
        self.input = input
        self.storage = storage
        self.base = base
    }

    /// The range of the whole match in ``input``.
    public var range: Range<String.Index> { range(at: 0)! }

    /// The matched text.
    public var value: Substring { input[range] }

    /// The number of groups, including group 0.
    public var count: Int { storage.stride / 2 }

    /// The text captured by the group at `index`, or `nil` if the group did
    /// not participate in the match.
    ///
    /// - Precondition: `index` is in `0..<count`.
    public subscript(index: Int) -> Substring? {
        range(at: index).map { input[$0] }
    }

    /// The text captured by the group called `name`, or `nil` if there is no
    /// such group or it did not participate in the match.
    public subscript(name: String) -> Substring? {
        range(named: name).map { input[$0] }
    }

    /// The range of the group at `index`, or `nil` if it did not participate.
    ///
    /// - Precondition: `index` is in `0..<count`.
    public func range(at index: Int) -> Range<String.Index>? {
        precondition(index >= 0 && index < count, "Group index \(index) out of range 0..<\(count)")
        let start = storage.slots[base + 2 * index]
        guard start != noMatch else { return nil }
        return input.utf8Index(start)..<input.utf8Index(storage.slots[base + 2 * index + 1])
    }

    /// The range of the group called `name`, or `nil` if there is no such
    /// group or it did not participate.
    public func range(named name: String) -> Range<String.Index>? {
        storage.groupIndices[name].flatMap { range(at: $0) }
    }

    var slots: ArraySlice<Int> { storage.slots[base..<base + storage.stride] }
}

/// Group offsets for one or more matches, `stride` slots per match.
final class MatchStorage: Sendable {
    let slots: [Int]
    let stride: Int
    let groupIndices: [String: Int]

    init(slots: [Int], stride: Int, groupIndices: [String: Int]) {
        self.slots = slots
        self.stride = stride
        self.groupIndices = groupIndices
    }
}

extension Match: Hashable {
    public static func == (lhs: Match, rhs: Match) -> Bool {
        lhs.input == rhs.input && lhs.slots.elementsEqual(rhs.slots)
    }

    public func hash(into hasher: inout Hasher) {
        // Equal matches have equal offsets; hashing the input would be O(n).
        for slot in slots { hasher.combine(slot) }
    }
}

extension Match: CustomStringConvertible, CustomDebugStringConvertible {
    public var description: String { String(value) }

    public var debugDescription: String {
        let start = input.utf8.distance(from: input.startIndex, to: range.lowerBound)
        let end = input.utf8.distance(from: input.startIndex, to: range.upperBound)
        return "Match(\(String(reflecting: String(value))), utf8: \(start)..<\(end))"
    }
}
