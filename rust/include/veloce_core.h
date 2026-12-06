// C interface to the Rust core. Mirrors rust/src/lib.rs; see the conventions
// documented at the top of that file.

#ifndef VELOCE_CORE_H
#define VELOCE_CORE_H

#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>

static const size_t VELOCE_NO_MATCH = SIZE_MAX;

#define VELOCE_CASE_INSENSITIVE     (1u << 0)
#define VELOCE_MULTI_LINE           (1u << 1)
#define VELOCE_DOT_MATCHES_NEW_LINE (1u << 2)
#define VELOCE_IGNORE_WHITESPACE    (1u << 3)
#define VELOCE_SWAP_GREED           (1u << 4)
#define VELOCE_CRLF                 (1u << 5)

typedef struct VeloceRegex VeloceRegex;
typedef struct VeloceRegexSet VeloceRegexSet;

typedef struct {
    uint8_t *data;
    size_t len;
    size_t capacity;
} VeloceString;

typedef struct {
    size_t *data;
    size_t len;
    size_t capacity;
} VeloceBuffer;

void veloce_string_free(VeloceString s);
void veloce_buffer_free(VeloceBuffer b);

VeloceRegex *veloce_regex_new(const uint8_t *pattern, size_t pattern_len, uint32_t flags, VeloceString *error);
void veloce_regex_free(VeloceRegex *re);
size_t veloce_regex_group_count(const VeloceRegex *re);
bool veloce_regex_group_name(const VeloceRegex *re, size_t index, const uint8_t **name, size_t *name_len);
bool veloce_regex_is_match(const VeloceRegex *re, const uint8_t *text, size_t text_len);
size_t veloce_regex_count(const VeloceRegex *re, const uint8_t *text, size_t text_len);
bool veloce_regex_first(const VeloceRegex *re, const uint8_t *text, size_t text_len, size_t *slots, size_t slot_count);
VeloceBuffer veloce_regex_all(const VeloceRegex *re, const uint8_t *text, size_t text_len, bool include_groups);
bool veloce_regex_replace(const VeloceRegex *re, const uint8_t *text, size_t text_len,
                          const uint8_t *template_, size_t template_len, size_t limit, VeloceString *out);
VeloceString veloce_escape(const uint8_t *text, size_t text_len);

VeloceRegexSet *veloce_set_new(const uint8_t *const *patterns, const size_t *lengths, size_t count,
                               uint32_t flags, VeloceString *error);
void veloce_set_free(VeloceRegexSet *set);
bool veloce_set_is_match(const VeloceRegexSet *set, const uint8_t *text, size_t text_len);
size_t veloce_set_matches(const VeloceRegexSet *set, const uint8_t *text, size_t text_len, bool *matched);

#endif
