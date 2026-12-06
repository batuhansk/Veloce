// Compares Veloce with NSRegularExpression and Swift Regex on common tasks.
//
//   cd Benchmarks && VELOCE_LOCAL_CORE=1 swift run -c release
//
// Each case runs until it has taken at least 0.5 s, after a warm-up, and
// reports the median time per iteration across 10 rounds.

import Foundation
import Veloce

typealias SwiftRegex = _StringProcessing.Regex<AnyRegexOutput>

let words = ["alpha", "bravo", "charlie", "delta", "echo", "foxtrot", "golf", "hotel"]
let prose = (0..<20_000).map { words[$0 % words.count] }.joined(separator: " ")
let logs = (0..<5_000).map {
    "2024-05-\(10 + $0 % 20) 12:\($0 % 60):00 [\(["INFO", "WARN", "ERROR"][$0 % 3])] request id=\($0) took \($0 % 900)ms"
}.joined(separator: "\n")
let emails = (0..<5_000).map { "user\($0)@example\($0 % 50).com" }
let csv = (0..<20_000).map { "v\($0)" }.joined(separator: ", ")

struct Case {
    let name: String
    let veloce: () -> Int
    let foundation: () -> Int
    let swift: () -> Int
}

func ns(_ pattern: String) -> NSRegularExpression { try! NSRegularExpression(pattern: pattern) }
func full(_ s: String) -> NSRange { NSRange(s.startIndex..., in: s) }

let cases: [Case] = {
    let wordV = try! Veloce.Regex(#"\b\w+\b"#), wordN = ns(#"\b\w+\b"#), wordS = try! SwiftRegex(#"\b\w+\b"#)
    let logPattern = #"(\d{4}-\d{2}-\d{2}) [\d:]+ \[(\w+)\] .* took (\d+)ms"#
    let logV = try! Veloce.Regex(logPattern), logN = ns(logPattern), logS = try! SwiftRegex(logPattern)
    let mailPattern = #"^[\w.+-]+@[\w-]+\.[a-z]{2,}$"#
    let mailV = try! Veloce.Regex(mailPattern), mailN = ns(mailPattern), mailS = try! SwiftRegex(mailPattern)
    let sepV = try! Veloce.Regex(#",\s*"#), sepN = ns(#",\s*"#), sepS = try! SwiftRegex(#",\s*"#)
    let digitV = try! Veloce.Regex(#"\d+"#), digitN = ns(#"\d+"#), digitS = try! SwiftRegex(#"\d+"#)
    let redos = String(repeating: "a", count: 18)
    let evilV = try! Veloce.Regex("(a+)+b"), evilN = ns("(a+)+b"), evilS = try! SwiftRegex("(a+)+b")

    return [
        Case(name: "Find all words (130 KB)",
             veloce: { wordV.matches(in: prose).count },
             foundation: { wordN.numberOfMatches(in: prose, range: full(prose)) },
             swift: { prose.matches(of: wordS).count }),
        Case(name: "Parse log lines with groups (5k lines)",
             veloce: { logV.matches(in: logs).reduce(0) { $0 + $1[3]!.count } },
             foundation: {
                 let ns = logs as NSString
                 return logN.matches(in: logs, range: full(logs)).reduce(0) { $0 + ns.substring(with: $1.range(at: 3)).count }
             },
             swift: { logs.matches(of: logS).reduce(0) { $0 + ($1.output[3].substring?.count ?? 0) } }),
        Case(name: "Validate emails (5k)",
             veloce: { emails.filter(mailV.isMatch).count },
             foundation: { emails.filter { mailN.firstMatch(in: $0, range: full($0)) != nil }.count },
             swift: { emails.filter { (try? mailS.wholeMatch(in: $0)) != nil }.count }),
        Case(name: "Split CSV (20k fields)",
             veloce: { sepV.split(csv).count },
             foundation: {
                 var parts = 0, last = 0
                 sepN.enumerateMatches(in: csv, range: full(csv)) { m, _, _ in parts += 1; last = m!.range.upperBound }
                 return parts + (last <= (csv as NSString).length ? 1 : 0)
             },
             swift: { csv.split(separator: sepS, omittingEmptySubsequences: false).count }),
        Case(name: "Replace all numbers (5k lines)",
             veloce: { digitV.replacingMatches(in: logs, with: "#").utf8.count },
             foundation: { digitN.stringByReplacingMatches(in: logs, range: full(logs), withTemplate: "#").utf8.count },
             swift: { logs.replacing(digitS, with: "#").utf8.count }),
        Case(name: "Pathological (a+)+b on 18 chars",
             veloce: { evilV.isMatch(redos) ? 1 : 0 },
             foundation: { evilN.firstMatch(in: redos, range: full(redos)) == nil ? 0 : 1 },
             swift: { redos.contains(evilS) ? 1 : 0 }),
    ]
}()

func measure(_ body: () -> Int) -> Duration {
    let clock = ContinuousClock()
    var sink = body()
    var iterations = 1
    while clock.measure({ for _ in 0..<iterations { sink &+= body() } }) < .milliseconds(50) {
        iterations *= 2
    }
    var rounds: [Duration] = []
    for _ in 0..<(iterations == 1 ? 3 : 10) {
        let elapsed = clock.measure { for _ in 0..<iterations { sink &+= body() } }
        rounds.append(elapsed / iterations)
    }
    if sink == .min { print(sink) }
    return rounds.sorted()[rounds.count / 2]
}

func format(_ d: Duration) -> String {
    let ms = Double(d.components.seconds) * 1e3 + Double(d.components.attoseconds) / 1e15
    return ms >= 100 ? String(format: "%.0f ms", ms) : ms >= 1 ? String(format: "%.2f ms", ms) : ms >= 0.001 ? String(format: "%.1f µs", ms * 1e3) : String(format: "%.0f ns", ms * 1e6)
}

setvbuf(stdout, nil, _IOLBF, 0)
let only = CommandLine.arguments.dropFirst().first
print("| Task | Veloce | NSRegularExpression | Swift Regex |")
print("|---|---:|---:|---:|")
for c in cases where only == nil || c.name.localizedCaseInsensitiveContains(only!) {
    let (v, f, s) = (c.veloce(), c.foundation(), c.swift())
    precondition(v == f && f == s, "\(c.name): results differ (\(v), \(f), \(s))")
    print("| \(c.name) | \(format(measure(c.veloce))) | \(format(measure(c.foundation))) | \(format(measure(c.swift))) |")
}
