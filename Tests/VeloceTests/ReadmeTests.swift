import Testing
import Veloce

/// Keeps the examples in README.md honest. Update both together.
@Suite struct Readme {
    @Test func introduction() throws {
        let entry = try Regex(#"(?<level>[A-Z]+) (?<message>.*)"#)
        let match = try #require(entry.firstMatch(in: "WARN disk almost full"))
        #expect(match["level"] == "WARN")
        #expect(match["message"] == "disk almost full")
    }

    @Test func usage() throws {
        let number = try Regex(#"\d+"#)
        #expect(number.isMatch("order 66"))
        #expect(number.firstMatch(in: "order 66")?.value == "66")
        #expect(number.matches(in: "1, 22, 333").map(\.value) == ["1", "22", "333"])
        #expect(number.matchCount(in: "1, 22, 333") == 3)
    }

    @Test func captureGroups() throws {
        let date = try Regex(#"(?<year>\d{4})-(?<month>\d{2})(?:-(?<day>\d{2}))?"#)
        let match = try #require(date.firstMatch(in: "Released 2024-05"))
        #expect(match[1] == "2024")
        #expect(match["month"] == "05")
        #expect(match["day"] == nil)
    }

    @Test func replacingAndSplitting() throws {
        let date = try Regex(#"(?<y>\d{4})-(?<m>\d{2})-(?<d>\d{2})"#)
        #expect(date.replacingMatches(in: "2024-05-17", with: "$d/$m/$y") == "17/05/2024")
        let number = try Regex(#"\d+"#)
        #expect(number.replacingMatches(in: "3 apples, 12 pears") { String(Int($0.value)! * 2) } == "6 apples, 24 pears")
        #expect(try Regex(#",\s*"#).split("a, b,,c") == ["a", "b", "", "c"])
    }

    @Test func options() throws {
        let regex = try Regex("^error", options: [.caseInsensitive, .anchorsMatchLines])
        #expect(regex.isMatch("ok\nERROR: failed"))
    }

    @Test func regexSet() throws {
        let levels = try RegexSet([#"\bERROR\b"#, #"\bWARN\b"#, #"\bINFO\b"#])
        #expect(levels.matchingIndices(in: "WARN retrying; ERROR gave up") == [0, 1])
    }

    @Test func errors() {
        let error = #expect(throws: RegexError.self) { try Regex("(unclosed") }
        #expect(error?.message == """
            regex parse error:
                (unclosed
                ^
            error: unclosed group
            """)
    }
}
