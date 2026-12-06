import Foundation
import Testing
import Veloce

@Suite struct Compilation {
    @Test(arguments: [#"\d+"#, "hello", #"^\w+@\w+\.\w+$"#, "", #"(?<name>\p{L}+)"#])
    func validPatternsCompile(pattern: String) throws {
        let regex = try Regex(pattern)
        #expect(regex.pattern == pattern)
    }

    @Test(arguments: ["[", "(unclosed", "*invalid", #"foo(?=bar)"#, #"foo(?<!bar)"#, #"(a)\1"#])
    func invalidPatternsThrow(pattern: String) {
        let error = #expect(throws: RegexError.self) { try Regex(pattern) }
        #expect(error?.pattern == pattern)
        #expect(error?.message.isEmpty == false)
    }

    @Test func errorDescribesProblem() {
        let error = #expect(throws: RegexError.self) { try Regex("(abc") }
        #expect(error?.message.contains("unclosed group") == true)
        #expect(error?.localizedDescription == error?.message)
    }

    @Test func oversizedPatternIsRejected() {
        // Bounded repetition expands at compile time; this exceeds the size limit.
        #expect(throws: RegexError.self) { try Regex(#"\w{1000}{1000}"#) }
    }

    @Test func groupMetadata() throws {
        #expect(try Regex("hello").groupCount == 0)
        #expect(try Regex(#"(\w+)@(\w+)"#).groupCount == 2)
        #expect(try Regex(#"(?:\w+)@(\w+)"#).groupCount == 1)
        let named = try Regex(#"(?<user>\w+)@(\w+)\.(?<tld>\w+)"#)
        #expect(named.groupCount == 3)
        #expect(named.groupNames == ["user", "tld"])
    }

    @Test func equalityFollowsPatternAndOptions() throws {
        #expect(try Regex("a") == Regex("a"))
        #expect(try Regex("a") != Regex("a", options: .caseInsensitive))
        #expect(try Set([Regex("a"), Regex("a"), Regex("b")]).count == 2)
    }
}

@Suite struct Options {
    @Test func caseInsensitive() throws {
        let regex = try Regex("straße", options: .caseInsensitive)
        #expect(regex.isMatch("STRAßE"))
        #expect(try !Regex("straße").isMatch("STRAßE"))
    }

    @Test func anchorsMatchLines() throws {
        let input = "first\nsecond"
        #expect(try !Regex("^second$").isMatch(input))
        #expect(try Regex("^second$", options: .anchorsMatchLines).isMatch(input))
    }

    @Test func dotMatchesLineSeparators() throws {
        #expect(try !Regex("a.b").isMatch("a\nb"))
        #expect(try Regex("a.b", options: .dotMatchesLineSeparators).isMatch("a\nb"))
    }

    @Test func allowCommentsAndWhitespace() throws {
        let regex = try Regex(#"\d{4} - \d{2}  # year and month"#, options: .allowCommentsAndWhitespace)
        #expect(regex.firstMatch(in: "on 2024-05")?.value == "2024-05")
    }

    @Test func reluctantQuantifiers() throws {
        #expect(try Regex("a+").firstMatch(in: "aaa")?.value == "aaa")
        #expect(try Regex("a+", options: .reluctantQuantifiers).firstMatch(in: "aaa")?.value == "a")
    }

    @Test func crlfLineTerminators() throws {
        let input = "one\r\ntwo"
        #expect(try Regex("^one$", options: .anchorsMatchLines).isMatch(input) == false)
        #expect(try Regex("^one$", options: [.anchorsMatchLines, .crlfLineTerminators]).isMatch(input))
    }

    @Test func inlineFlagsMatchOptions() throws {
        #expect(try Regex("(?i)hello").isMatch("HeLLo"))
        #expect(try Regex("(?m)^b").isMatch("a\nb"))
        #expect(try Regex("(?s)a.b").isMatch("a\nb"))
    }
}

@Suite struct Matching {
    @Test func isMatch() throws {
        let regex = try Regex(#"\d+"#)
        #expect(regex.isMatch("abc123def"))
        #expect(!regex.isMatch("no digits"))
        #expect(!regex.isMatch(""))
    }

    @Test func firstMatch() throws {
        let input = "abc123def456"
        let match = try #require(try Regex(#"\d+"#).firstMatch(in: input))
        #expect(match.value == "123")
        #expect(match.range == input.index(input.startIndex, offsetBy: 3)..<input.index(input.startIndex, offsetBy: 6))
        #expect(match.input == input)
        #expect(match.count == 1)
    }

    @Test func firstMatchMissing() throws {
        #expect(try Regex(#"\d+"#).firstMatch(in: "none") == nil)
    }

    @Test func allMatches() throws {
        let matches = try Regex(#"\d+"#).matches(in: "a1b22c333")
        #expect(matches.map(\.value) == ["1", "22", "333"])
        #expect(try Regex(#"\d+"#).matches(in: "none").isEmpty)
    }

    @Test func emptyMatches() throws {
        let regex = try Regex("")
        #expect(regex.matchCount(in: "abc") == 4)
        #expect(regex.matches(in: "").count == 1)
        // Empty matches never fall inside a multi-byte scalar.
        let ranges = regex.matches(in: "é😀").map(\.range)
        #expect(ranges.count == 3)
    }

    @Test func matchCount() throws {
        let regex = try Regex(#"\d+"#)
        #expect(regex.matchCount(in: "a1b22c333") == 3)
        #expect(regex.matchCount(in: "") == 0)
    }

    @Test func leftmostFirstSemantics() throws {
        // Alternation prefers the earlier branch, as in Perl, not the longest.
        #expect(try Regex("sam|samwise").firstMatch(in: "samwise")?.value == "sam")
    }

    @Test func matchDescription() throws {
        let match = try #require(try Regex("b+").firstMatch(in: "abbc"))
        #expect(match.description == "bb")
        #expect(match.debugDescription == #"Match("bb", utf8: 1..<3)"#)
    }
}

@Suite struct Groups {
    let email = try! Regex(#"(?<user>[\w.]+)@(?<domain>\w+)\.(\w+)"#)

    @Test func indexedGroups() throws {
        let match = try #require(email.firstMatch(in: "mail j.doe@example.com now"))
        #expect(match.count == 4)
        #expect(match[0] == "j.doe@example.com")
        #expect(match[1] == "j.doe")
        #expect(match[2] == "example")
        #expect(match[3] == "com")
    }

    @Test func namedGroups() throws {
        let match = try #require(email.firstMatch(in: "j.doe@example.com"))
        #expect(match["user"] == "j.doe")
        #expect(match["domain"] == "example")
        #expect(match["missing"] == nil)
        #expect(match.range(named: "missing") == nil)
    }

    @Test func nonParticipatingGroupsAreNil() throws {
        let match = try #require(try Regex("(a)|(b)").firstMatch(in: "b"))
        #expect(match[1] == nil)
        #expect(match[2] == "b")
        #expect(match.range(at: 1) == nil)
    }

    @Test func emptyGroupIsNotNil() throws {
        let match = try #require(try Regex("a(x*)b").firstMatch(in: "ab"))
        #expect(match[1] == "")
    }

    @Test func groupsOnEveryMatch() throws {
        let pairs = try Regex(#"(\w+)=(\w+)"#).matches(in: "a=1 b=2 c=3")
        #expect(pairs.map { "\($0[1]!):\($0[2]!)" } == ["a:1", "b:2", "c:3"])
    }

    @Test func groupRangesIndexInput() throws {
        let input = "key=value"
        let match = try #require(try Regex(#"(\w+)=(\w+)"#).firstMatch(in: input))
        let range = try #require(match.range(at: 2))
        #expect(input[range] == "value")
    }
}

@Suite struct Replacing {
    let digits = try! Regex(#"\d+"#)

    @Test func replaceAll() {
        #expect(digits.replacingMatches(in: "a1b22c333", with: "#") == "a#b#c#")
    }

    @Test func replaceLimited() {
        #expect(digits.replacingMatches(in: "a1b2c3", with: "#", maxReplacements: 2) == "a#b#c3")
        #expect(digits.replacingMatches(in: "a1b2c3", with: "#", maxReplacements: 0) == "a1b2c3")
    }

    @Test func replaceWithoutMatchReturnsInput() {
        #expect(digits.replacingMatches(in: "none", with: "#") == "none")
    }

    @Test func templateReferences() throws {
        let date = try Regex(#"(?<y>\d{4})-(?<m>\d{2})-(\d{2})"#)
        #expect(date.replacingMatches(in: "2024-05-17", with: "$3/${m}/$y") == "17/05/2024")
        #expect(digits.replacingMatches(in: "costs 5", with: "$$$0") == "costs $5")
    }

    @Test func closureReplacement() {
        let doubled = digits.replacingMatches(in: "3 apples, 12 pears") { String(Int($0.value)! * 2) }
        #expect(doubled == "6 apples, 24 pears")
        let first = digits.replacingMatches(in: "1 2 3", maxReplacements: 1) { _ in "x" }
        #expect(first == "x 2 3")
    }

    @Test func closureReplacementIsLiteral() {
        #expect(digits.replacingMatches(in: "a1") { _ in "$0" } == "a$0")
    }

    @Test func closureCanThrowTypedError() {
        struct Stop: Error {}
        #expect(throws: Stop.self) {
            try digits.replacingMatches(in: "1") { (_) throws(Stop) -> String in throw Stop() }
        }
    }

    @Test func escape() throws {
        let literal = "1+1=2? (yes) [a-z] $5"
        let escaped = Regex.escape(literal)
        #expect(try Regex(escaped).firstMatch(in: "> \(literal) <")?.value[...] == literal[...])
        #expect(Regex.escape("") == "")
    }
}

@Suite struct Splitting {
    @Test func split() throws {
        #expect(try Regex(#",\s*"#).split("a, b,  c,d") == ["a", "b", "c", "d"])
    }

    @Test func keepsEmptyPiecesByDefault() throws {
        let comma = try Regex(",")
        #expect(comma.split("a,,b,") == ["a", "", "b", ""])
        #expect(comma.split("a,,b,", omittingEmptySubsequences: true) == ["a", "b"])
        #expect(comma.split("") == [""])
        #expect(comma.split("", omittingEmptySubsequences: true) == [])
    }

    @Test func maxSplits() throws {
        let comma = try Regex(",")
        #expect(comma.split("a,b,c,d", maxSplits: 2) == ["a", "b", "c,d"])
        #expect(comma.split("a,b", maxSplits: 0) == ["a,b"])
    }

    @Test func noMatchReturnsWholeInput() throws {
        #expect(try Regex(",").split("abc") == ["abc"])
    }
}

@Suite struct Unicode {
    @Test func multiByteMatches() throws {
        #expect(try Regex("😀+").matches(in: "Hi 😀😀 there 😀").map(\.value) == ["😀😀", "😀"])
        #expect(try Regex("café").firstMatch(in: "The café is open")?.value == "café")
        #expect(try Regex("日本語").isMatch("これは日本語です"))
        #expect(try Regex("مرحبا").isMatch("مرحبا بك"))
    }

    @Test func unicodeClasses() throws {
        #expect(try Regex(#"\p{Greek}+"#).firstMatch(in: "abc αβγ def")?.value == "αβγ")
        #expect(try Regex(#"\w+"#).matches(in: "naïve café").map(\.value) == ["naïve", "café"])
    }

    @Test func rangesAreValidStringIndices() throws {
        let input = "👩‍👩‍👧 family, café"
        let match = try #require(try Regex("café").firstMatch(in: input))
        #expect(input[match.range] == "café")
        #expect(input.distance(from: input.startIndex, to: match.range.lowerBound) == 10)
    }

    @Test func bridgedStrings() throws {
        // NSString-backed strings are not stored as UTF-8 and must still work.
        let bridged = NSString(string: "naïve 123 café 45") as String
        let regex = try Regex(#"\d+"#)
        #expect(regex.matches(in: bridged).map(\.value) == ["123", "45"])
        #expect(regex.split(bridged) == ["naïve ", " café ", ""])
        #expect(regex.replacingMatches(in: bridged, with: "#") == "naïve # café #")
    }
}

@Suite struct Sets {
    let levels = try! RegexSet([#"\bERROR\b"#, #"\bWARN\b"#, #"\bINFO\b"#])

    @Test func isMatch() {
        #expect(levels.isMatch("ERROR disk full"))
        #expect(!levels.isMatch("all good"))
    }

    @Test func matchingIndices() {
        #expect(levels.matchingIndices(in: "WARN retrying; ERROR gave up") == [0, 1])
        #expect(levels.matchingIndices(in: "INFO") == [2])
        #expect(levels.matchingIndices(in: "nothing").isEmpty)
    }

    @Test func metadata() {
        #expect(levels.count == 3)
        #expect(levels.patterns.count == 3)
    }

    @Test func options() throws {
        let set = try RegexSet(["error"], options: .caseInsensitive)
        #expect(set.isMatch("ERROR"))
    }

    @Test func emptySet() throws {
        let set = try RegexSet([])
        #expect(set.count == 0)
        #expect(!set.isMatch("anything"))
        #expect(set.matchingIndices(in: "anything").isEmpty)
    }

    @Test func reportsFailingPattern() {
        let error = #expect(throws: RegexError.self) { try RegexSet(["valid", "[invalid", "(also"]) }
        #expect(error?.pattern == "[invalid")
    }
}

@Suite struct Robustness {
    @Test func pathologicalPatternRunsInLinearTime() throws {
        // Catastrophic for backtracking engines; linear here.
        let regex = try Regex("(a+)+b")
        let input = String(repeating: "a", count: 100_000)
        let start = Date()
        #expect(!regex.isMatch(input))
        #expect(Date().timeIntervalSince(start) < 1)
    }

    @Test func largeInput() throws {
        let input = String(repeating: "word 42 ", count: 50_000)
        #expect(try Regex(#"\d+"#).matchCount(in: input) == 50_000)
    }

    @Test func concurrentUse() async throws {
        let regex = try Regex(#"(\w+)@(\w+)\.com"#)
        let total = await withTaskGroup(of: Int.self) { group in
            for i in 0..<64 {
                group.addTask { regex.matches(in: "u\(i)@a.com, v\(i)@b.com").count }
            }
            return await group.reduce(0, +)
        }
        #expect(total == 128)
    }

    @Test func matchOutlivesRegex() throws {
        var match: Match?
        do {
            let regex = try Regex(#"(?<n>\d+)"#)
            match = regex.firstMatch(in: "x 7 y")
        }
        #expect(match?["n"] == "7")
    }
}
