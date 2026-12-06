# Pattern Syntax

The syntax Veloce accepts, and how it differs from other engines.

## Overview

Veloce uses the syntax of Rust's `regex` crate. It is close to Perl and PCRE,
and most everyday patterns work unchanged. The full reference is in the
[crate documentation](https://docs.rs/regex/latest/regex/#syntax).

Write patterns as raw string literals, `#"..."#`, so backslashes reach the
engine as written.

### Characters and classes

| Syntax | Matches |
|---|---|
| `.` | Any character except `\n` (see ``Regex/Options-swift.struct/dotMatchesLineSeparators``) |
| `[abc]`, `[^abc]`, `[a-z]` | A character in, or not in, the set |
| `\d`, `\w`, `\s` | A Unicode digit, word character or whitespace |
| `\D`, `\W`, `\S` | The negations of the above |
| `\p{Greek}`, `\pL`, `\P{L}` | A character with, or without, a Unicode property |
| `[[:alpha:]]` | An ASCII class |
| `[a-z&&[^aeiou]]`, `[\w--\d]` | Set intersection and difference |

`\d`, `\w`, `\s` and `\b` are Unicode-aware. Use `(?-u:\w)` for the ASCII-only
forms.

### Repetition

| Syntax | Matches |
|---|---|
| `x*`, `x+`, `x?` | Zero or more, one or more, zero or one |
| `x{n}`, `x{n,}`, `x{n,m}` | Exactly *n*, at least *n*, between *n* and *m* |
| `x*?`, `x+?`, `x??`, `x{n,m}?` | Lazy versions of the above |

### Groups and anchors

| Syntax | Meaning |
|---|---|
| `(x)` | Numbered capture group |
| `(?<name>x)`, `(?P<name>x)` | Named capture group |
| `(?:x)` | Non-capturing group |
| `x\|y` | Alternation; the leftmost alternative that matches wins |
| `^`, `$` | Start and end of input, or of a line with ``Regex/Options-swift.struct/anchorsMatchLines`` |
| `\A`, `\z` | Start and end of input, always |
| `\b`, `\B` | Word boundary, not a word boundary |

### Inline flags

Flags can be set for the whole pattern with ``Regex/Options-swift.struct`` or
inside it, either from that point on, `(?i)`, or for a group, `(?i:x)`.
Prefix a flag with `-` to clear it, as in `(?-i)`.

| Flag | Option |
|---|---|
| `i` | ``Regex/Options-swift.struct/caseInsensitive`` |
| `m` | ``Regex/Options-swift.struct/anchorsMatchLines`` |
| `s` | ``Regex/Options-swift.struct/dotMatchesLineSeparators`` |
| `x` | ``Regex/Options-swift.struct/allowCommentsAndWhitespace`` |
| `U` | ``Regex/Options-swift.struct/reluctantQuantifiers`` |
| `R` | ``Regex/Options-swift.struct/crlfLineTerminators`` |

### Not supported

Backreferences such as `\1` and lookaround such as `(?=x)`, `(?!x)`,
`(?<=x)` and `(?<!x)` are rejected with a ``RegexError``. Matching them can
take exponential time, which is exactly what Veloce rules out. Possessive
quantifiers and atomic groups are not needed for performance and are also
unsupported.

### Limits

Patterns compile into an automaton whose size is capped at 10 MiB. Patterns
that would exceed it, typically through large bounded repetitions such as
`\w{1000}{1000}`, fail to compile instead of consuming unbounded memory. This
makes it safe to compile patterns from untrusted sources.
