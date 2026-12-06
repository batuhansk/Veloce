import Foundation

/// An error thrown when a pattern fails to compile.
public struct RegexError: Error, Hashable, Sendable {
    /// The pattern that failed to compile.
    public let pattern: String

    /// A description of the problem from the regex engine, including the
    /// position of the error within the pattern.
    public let message: String

    public init(pattern: String, message: String) {
        self.pattern = pattern
        self.message = message
    }
}

extension RegexError: CustomStringConvertible, LocalizedError {
    public var description: String { message }
    public var errorDescription: String? { message }
}
