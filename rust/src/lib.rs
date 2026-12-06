//! C ABI over the `regex` crate for the Veloce Swift package.
//!
//! The functions here are declared in `include/veloce_core.h`; keep the two in
//! sync. Conventions shared by every function:
//!
//! - Strings cross the boundary as a pointer and a byte length. They must be
//!   valid UTF-8, which Swift's `String.utf8` guarantees. A null pointer is
//!   accepted when the length is zero.
//! - Offsets are UTF-8 byte offsets into the input. `VELOCE_NO_MATCH` marks a
//!   capture group that did not participate in a match.
//! - Memory allocated here is returned as a `VeloceString` or `VeloceBuffer`
//!   and must be released with the matching `*_free` function.
//! - Compiled objects are immutable after construction and safe to use from
//!   any number of threads at once.

use regex::{Regex, RegexBuilder, RegexSet, RegexSetBuilder};
use std::{ptr, slice, str};

pub const VELOCE_NO_MATCH: usize = usize::MAX;

pub const VELOCE_CASE_INSENSITIVE: u32 = 1 << 0;
pub const VELOCE_MULTI_LINE: u32 = 1 << 1;
pub const VELOCE_DOT_MATCHES_NEW_LINE: u32 = 1 << 2;
pub const VELOCE_IGNORE_WHITESPACE: u32 = 1 << 3;
pub const VELOCE_SWAP_GREED: u32 = 1 << 4;
pub const VELOCE_CRLF: u32 = 1 << 5;

pub struct VeloceRegex(Regex);
pub struct VeloceRegexSet(RegexSet);

#[repr(C)]
pub struct VeloceString {
    pub data: *mut u8,
    pub len: usize,
    pub capacity: usize,
}

#[repr(C)]
pub struct VeloceBuffer {
    pub data: *mut usize,
    pub len: usize,
    pub capacity: usize,
}

impl VeloceString {
    const EMPTY: Self = Self {
        data: ptr::null_mut(),
        len: 0,
        capacity: 0,
    };

    fn new(s: String) -> Self {
        let mut bytes = std::mem::ManuallyDrop::new(s.into_bytes());
        Self {
            data: bytes.as_mut_ptr(),
            len: bytes.len(),
            capacity: bytes.capacity(),
        }
    }
}

impl VeloceBuffer {
    fn new(v: Vec<usize>) -> Self {
        let mut v = std::mem::ManuallyDrop::new(v);
        Self {
            data: v.as_mut_ptr(),
            len: v.len(),
            capacity: v.capacity(),
        }
    }
}

/// # Safety
/// `data` must point to `len` bytes of valid UTF-8, or be null with `len == 0`.
unsafe fn borrow_str<'a>(data: *const u8, len: usize) -> &'a str {
    if len == 0 {
        ""
    } else {
        str::from_utf8_unchecked(slice::from_raw_parts(data, len))
    }
}

unsafe fn write_error(out: *mut VeloceString, message: String) {
    if !out.is_null() {
        out.write(VeloceString::new(message));
    }
}

// MARK: - Memory

/// # Safety
/// `s` must have been returned by this library and not freed before.
#[no_mangle]
pub unsafe extern "C" fn veloce_string_free(s: VeloceString) {
    if !s.data.is_null() {
        drop(Vec::from_raw_parts(s.data, s.len, s.capacity));
    }
}

/// # Safety
/// `b` must have been returned by this library and not freed before.
#[no_mangle]
pub unsafe extern "C" fn veloce_buffer_free(b: VeloceBuffer) {
    if !b.data.is_null() {
        drop(Vec::from_raw_parts(b.data, b.len, b.capacity));
    }
}

// MARK: - Regex

/// Compiles `pattern`. On failure returns null and, if `error` is non-null,
/// stores a description that the caller must free.
///
/// # Safety
/// See the module conventions.
#[no_mangle]
pub unsafe extern "C" fn veloce_regex_new(
    pattern: *const u8,
    pattern_len: usize,
    flags: u32,
    error: *mut VeloceString,
) -> *mut VeloceRegex {
    let pattern = borrow_str(pattern, pattern_len);
    let result = RegexBuilder::new(pattern)
        .case_insensitive(flags & VELOCE_CASE_INSENSITIVE != 0)
        .multi_line(flags & VELOCE_MULTI_LINE != 0)
        .dot_matches_new_line(flags & VELOCE_DOT_MATCHES_NEW_LINE != 0)
        .ignore_whitespace(flags & VELOCE_IGNORE_WHITESPACE != 0)
        .swap_greed(flags & VELOCE_SWAP_GREED != 0)
        .crlf(flags & VELOCE_CRLF != 0)
        .build();
    match result {
        Ok(re) => Box::into_raw(Box::new(VeloceRegex(re))),
        Err(e) => {
            write_error(error, e.to_string());
            ptr::null_mut()
        }
    }
}

/// # Safety
/// `re` must be null or a live pointer from `veloce_regex_new`.
#[no_mangle]
pub unsafe extern "C" fn veloce_regex_free(re: *mut VeloceRegex) {
    if !re.is_null() {
        drop(Box::from_raw(re));
    }
}

/// Number of capture groups, including the implicit group 0.
///
/// # Safety
/// `re` must be a live pointer from `veloce_regex_new`.
#[no_mangle]
pub unsafe extern "C" fn veloce_regex_group_count(re: *const VeloceRegex) -> usize {
    (*re).0.captures_len()
}

/// Looks up the name of group `index`. Returns false for unnamed groups. The
/// returned bytes are owned by `re` and live as long as it does.
///
/// # Safety
/// `re` must be a live pointer from `veloce_regex_new`; out pointers must be valid.
#[no_mangle]
pub unsafe extern "C" fn veloce_regex_group_name(
    re: *const VeloceRegex,
    index: usize,
    name: *mut *const u8,
    name_len: *mut usize,
) -> bool {
    match (*re).0.capture_names().nth(index).flatten() {
        Some(n) => {
            name.write(n.as_ptr());
            name_len.write(n.len());
            true
        }
        None => false,
    }
}

/// # Safety
/// See the module conventions.
#[no_mangle]
pub unsafe extern "C" fn veloce_regex_is_match(
    re: *const VeloceRegex,
    text: *const u8,
    text_len: usize,
) -> bool {
    (*re).0.is_match(borrow_str(text, text_len))
}

/// # Safety
/// See the module conventions.
#[no_mangle]
pub unsafe extern "C" fn veloce_regex_count(
    re: *const VeloceRegex,
    text: *const u8,
    text_len: usize,
) -> usize {
    (*re).0.find_iter(borrow_str(text, text_len)).count()
}

/// Finds the leftmost-first match and writes `slot_count / 2` group ranges
/// into `slots` as `[start0, end0, start1, end1, ...]`. Pass `slot_count == 2`
/// when only the overall match is needed; this skips capture resolution.
///
/// # Safety
/// `slots` must point to `slot_count` writable elements, `slot_count` must be
/// even and at most `2 * veloce_regex_group_count(re)`.
#[no_mangle]
pub unsafe extern "C" fn veloce_regex_first(
    re: *const VeloceRegex,
    text: *const u8,
    text_len: usize,
    slots: *mut usize,
    slot_count: usize,
) -> bool {
    let re = &(*re).0;
    let text = borrow_str(text, text_len);
    let slots = slice::from_raw_parts_mut(slots, slot_count);

    if slot_count <= 2 {
        return match re.find(text) {
            Some(m) => {
                if slot_count == 2 {
                    slots[0] = m.start();
                    slots[1] = m.end();
                }
                true
            }
            None => false,
        };
    }

    let mut locations = re.capture_locations();
    if re.captures_read(&mut locations, text).is_none() {
        return false;
    }
    for (group, pair) in slots.chunks_exact_mut(2).enumerate() {
        let (start, end) = locations
            .get(group)
            .unwrap_or((VELOCE_NO_MATCH, VELOCE_NO_MATCH));
        pair[0] = start;
        pair[1] = end;
    }
    true
}

/// Finds every non-overlapping match. With `include_groups` false the buffer
/// holds `[start, end]` per match; otherwise it holds
/// `2 * veloce_regex_group_count(re)` slots per match.
///
/// # Safety
/// See the module conventions.
#[no_mangle]
pub unsafe extern "C" fn veloce_regex_all(
    re: *const VeloceRegex,
    text: *const u8,
    text_len: usize,
    include_groups: bool,
) -> VeloceBuffer {
    let re = &(*re).0;
    let text = borrow_str(text, text_len);
    let mut out = Vec::new();

    if include_groups && re.captures_len() > 1 {
        for caps in re.captures_iter(text) {
            for group in caps.iter() {
                match group {
                    Some(m) => out.extend([m.start(), m.end()]),
                    None => out.extend([VELOCE_NO_MATCH, VELOCE_NO_MATCH]),
                }
            }
        }
    } else {
        for m in re.find_iter(text) {
            out.extend([m.start(), m.end()]);
        }
    }
    VeloceBuffer::new(out)
}

/// Replaces up to `limit` matches (0 means all) using `template`, which may
/// reference groups as `$1`, `${name}`; `$$` is a literal dollar sign.
/// Returns false and leaves `out` untouched when nothing matched.
///
/// # Safety
/// See the module conventions; `out` must be valid for writes.
#[no_mangle]
pub unsafe extern "C" fn veloce_regex_replace(
    re: *const VeloceRegex,
    text: *const u8,
    text_len: usize,
    template: *const u8,
    template_len: usize,
    limit: usize,
    out: *mut VeloceString,
) -> bool {
    let text = borrow_str(text, text_len);
    let template = borrow_str(template, template_len);
    match (*re).0.replacen(text, limit, template) {
        std::borrow::Cow::Borrowed(_) => false,
        std::borrow::Cow::Owned(s) => {
            out.write(VeloceString::new(s));
            true
        }
    }
}

/// Escapes every metacharacter in `text`.
///
/// # Safety
/// See the module conventions.
#[no_mangle]
pub unsafe extern "C" fn veloce_escape(text: *const u8, text_len: usize) -> VeloceString {
    let text = borrow_str(text, text_len);
    if text.is_empty() {
        return VeloceString::EMPTY;
    }
    VeloceString::new(regex::escape(text))
}

// MARK: - RegexSet

/// Compiles `count` patterns into a set. `patterns[i]` points to
/// `lengths[i]` bytes. Error handling matches `veloce_regex_new`.
///
/// # Safety
/// `patterns` and `lengths` must each point to `count` elements.
#[no_mangle]
pub unsafe extern "C" fn veloce_set_new(
    patterns: *const *const u8,
    lengths: *const usize,
    count: usize,
    flags: u32,
    error: *mut VeloceString,
) -> *mut VeloceRegexSet {
    let patterns: Vec<&str> = if count == 0 {
        Vec::new()
    } else {
        let ptrs = slice::from_raw_parts(patterns, count);
        let lens = slice::from_raw_parts(lengths, count);
        ptrs.iter()
            .zip(lens)
            .map(|(&p, &l)| borrow_str(p, l))
            .collect()
    };
    let result = RegexSetBuilder::new(patterns)
        .case_insensitive(flags & VELOCE_CASE_INSENSITIVE != 0)
        .multi_line(flags & VELOCE_MULTI_LINE != 0)
        .dot_matches_new_line(flags & VELOCE_DOT_MATCHES_NEW_LINE != 0)
        .ignore_whitespace(flags & VELOCE_IGNORE_WHITESPACE != 0)
        .swap_greed(flags & VELOCE_SWAP_GREED != 0)
        .crlf(flags & VELOCE_CRLF != 0)
        .build();
    match result {
        Ok(set) => Box::into_raw(Box::new(VeloceRegexSet(set))),
        Err(e) => {
            write_error(error, e.to_string());
            ptr::null_mut()
        }
    }
}

/// # Safety
/// `set` must be null or a live pointer from `veloce_set_new`.
#[no_mangle]
pub unsafe extern "C" fn veloce_set_free(set: *mut VeloceRegexSet) {
    if !set.is_null() {
        drop(Box::from_raw(set));
    }
}

/// # Safety
/// See the module conventions.
#[no_mangle]
pub unsafe extern "C" fn veloce_set_is_match(
    set: *const VeloceRegexSet,
    text: *const u8,
    text_len: usize,
) -> bool {
    (*set).0.is_match(borrow_str(text, text_len))
}

/// Writes one flag per pattern into `matched` and returns how many matched.
///
/// # Safety
/// `matched` must point to as many writable elements as the set has patterns.
#[no_mangle]
pub unsafe extern "C" fn veloce_set_matches(
    set: *const VeloceRegexSet,
    text: *const u8,
    text_len: usize,
    matched: *mut bool,
) -> usize {
    let set = &(*set).0;
    let out = slice::from_raw_parts_mut(matched, set.len());
    let matches = set.matches(borrow_str(text, text_len));
    for (i, flag) in out.iter_mut().enumerate() {
        *flag = matches.matched(i);
    }
    matches.len()
}

#[cfg(test)]
mod tests {
    use super::*;

    fn compile(pattern: &str, flags: u32) -> *mut VeloceRegex {
        unsafe { veloce_regex_new(pattern.as_ptr(), pattern.len(), flags, ptr::null_mut()) }
    }

    #[test]
    fn reports_compile_errors() {
        let mut error = VeloceString::EMPTY;
        let re = unsafe { veloce_regex_new("(".as_ptr(), 1, 0, &mut error) };
        assert!(re.is_null());
        let message = unsafe { slice::from_raw_parts(error.data, error.len) };
        assert!(str::from_utf8(message).unwrap().contains("unclosed group"));
        unsafe { veloce_string_free(error) };
    }

    #[test]
    fn writes_unmatched_groups_as_sentinel() {
        let re = compile(r"(a)|(b)", 0);
        let mut slots = [0usize; 6];
        let found = unsafe { veloce_regex_first(re, "b".as_ptr(), 1, slots.as_mut_ptr(), 6) };
        assert!(found);
        assert_eq!(slots, [0, 1, VELOCE_NO_MATCH, VELOCE_NO_MATCH, 0, 1]);
        unsafe { veloce_regex_free(re) };
    }

    #[test]
    fn honours_flags() {
        let re = compile("hello", VELOCE_CASE_INSENSITIVE);
        assert!(unsafe { veloce_regex_is_match(re, "HELLO".as_ptr(), 5) });
        unsafe { veloce_regex_free(re) };
    }

    #[test]
    fn replace_reports_no_change() {
        let re = compile(r"\d", 0);
        let mut out = VeloceString::EMPTY;
        let changed =
            unsafe { veloce_regex_replace(re, "abc".as_ptr(), 3, "x".as_ptr(), 1, 0, &mut out) };
        assert!(!changed);
        assert!(out.data.is_null());
        unsafe { veloce_regex_free(re) };
    }

    #[test]
    fn accepts_null_empty_input() {
        let re = compile("^$", 0);
        assert!(unsafe { veloce_regex_is_match(re, ptr::null(), 0) });
        unsafe { veloce_regex_free(re) };
    }
}
