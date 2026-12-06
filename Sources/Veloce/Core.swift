internal import VeloceCore

/// Owns a compiled `regex::Regex` on the Rust side.
///
/// The Rust value is immutable after construction and `Sync`, so sharing the
/// pointer across threads is sound.
final class RegexHandle: @unchecked Sendable {
    let raw: OpaquePointer
    /// Name of each group by index; `nil` for unnamed groups and group 0.
    let groupNames: [String?]
    let groupIndices: [String: Int]

    init(pattern: String, options: Regex.Options) throws(RegexError) {
        var error = VeloceString()
        let raw = withUTF8(pattern) { veloce_regex_new($0.baseAddress, $0.count, options.rawValue, &error) }
        guard let raw else {
            throw RegexError(pattern: pattern, message: takeString(error))
        }
        self.raw = raw

        let count = veloce_regex_group_count(raw)
        var names = [String?](repeating: nil, count: count)
        var indices: [String: Int] = [:]
        for index in 0..<count {
            var bytes: UnsafePointer<UInt8>?
            var length = 0
            if veloce_regex_group_name(raw, index, &bytes, &length), let bytes {
                let name = String(decoding: UnsafeBufferPointer(start: bytes, count: length), as: UTF8.self)
                names[index] = name
                indices[name] = index
            }
        }
        self.groupNames = names
        self.groupIndices = indices
    }

    deinit {
        veloce_regex_free(raw)
    }
}

/// Owns a compiled `regex::RegexSet` on the Rust side. See `RegexHandle`.
final class RegexSetHandle: @unchecked Sendable {
    let raw: OpaquePointer
    let count: Int

    init(patterns: [String], options: Regex.Options) throws(RegexError) {
        var error = VeloceString()
        let raw = withUTF8(patterns) { pointers, lengths in
            veloce_set_new(pointers, lengths, patterns.count, options.rawValue, &error)
        }
        guard let raw else {
            let message = takeString(error)
            // The set error does not say which pattern failed; find it.
            for pattern in patterns {
                do { _ = try RegexHandle(pattern: pattern, options: options) } catch { throw error }
            }
            throw RegexError(pattern: patterns.joined(separator: "\n"), message: message)
        }
        self.raw = raw
        self.count = patterns.count
    }

    deinit {
        veloce_set_free(raw)
    }
}

// MARK: - Helpers

/// `VELOCE_NO_MATCH` (`SIZE_MAX`) as it appears in `size_t` slots, which
/// import as `Int`. Spelled out because toolchains disagree on whether the C
/// constant itself imports as `Int` or `UInt`.
let noMatch = Int(bitPattern: UInt.max)

/// Calls `body` with the string's UTF-8 bytes, copying only if the string is
/// not already stored contiguously (for example, a bridged `NSString`).
@inline(__always)
func withUTF8<R>(_ string: String, _ body: (UnsafeBufferPointer<UInt8>) throws -> R) rethrows -> R {
    if let result = try string.utf8.withContiguousStorageIfAvailable(body) {
        return result
    }
    var copy = string
    copy.makeContiguousUTF8()
    return try copy.utf8.withContiguousStorageIfAvailable(body)!
}

/// Returns `string` stored as contiguous UTF-8, so that UTF-8 offsets from the
/// Rust side map to `String.Index` values in constant time.
@inline(__always)
func contiguous(_ string: String) -> String {
    var copy = string
    copy.makeContiguousUTF8()
    return copy
}

private func withUTF8<R>(
    _ strings: [String],
    _ body: (UnsafePointer<UnsafePointer<UInt8>?>, UnsafePointer<Int>) -> R
) -> R {
    let stored = strings.map(contiguous)
    var pointers: [UnsafePointer<UInt8>?] = []
    var lengths: [Int] = []
    pointers.reserveCapacity(stored.count)
    lengths.reserveCapacity(stored.count)

    func recurse(_ index: Int) -> R {
        guard index < stored.count else {
            return pointers.withUnsafeBufferPointer { p in
                lengths.withUnsafeBufferPointer { l in body(p.baseAddress!, l.baseAddress!) }
            }
        }
        return stored[index].utf8.withContiguousStorageIfAvailable { bytes in
            pointers.append(bytes.baseAddress)
            lengths.append(bytes.count)
            return recurse(index + 1)
        }!
    }
    if stored.isEmpty {
        // Non-null placeholders; the Rust side reads zero elements.
        var pointer: UnsafePointer<UInt8>? = nil
        var length = 0
        return withUnsafePointer(to: &pointer) { p in withUnsafePointer(to: &length) { l in body(p, l) } }
    }
    return recurse(0)
}

/// Converts a Rust-owned string into a Swift string and frees it.
func takeString(_ string: VeloceString) -> String {
    defer { veloce_string_free(string) }
    guard let data = string.data else { return "" }
    return String(decoding: UnsafeBufferPointer(start: data, count: string.len), as: UTF8.self)
}

extension String {
    /// The index `offset` UTF-8 code units from the start. Constant time for
    /// native strings.
    @inline(__always)
    func utf8Index(_ offset: Int) -> String.Index {
        utf8.index(utf8.startIndex, offsetBy: offset)
    }
}
