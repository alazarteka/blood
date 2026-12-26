// What an input method typed last, in UTF-16. macOS writes Korean by replacing the syllable before the caret with the next
// state of it: "ㅎ", then "하" over it, then "한" over that. The app's text is behind a queue, so the shell answers for its
// end from here and turns a replacement into Backspace presses and new text. Guarded by the shell's mutex.
#ifndef UI_IME_TAIL_H
#define UI_IME_TAIL_H

#include <stdbool.h>
#include <stdint.h>
#include <string.h>

#define UI_IME_TAIL_CAP 32u
#define UI_IME_TAIL_WAIT_NS 500000000uLL

typedef struct {
    uint16_t text[UI_IME_TAIL_CAP];
    uint32_t len;
    // Where the caret is once the app has read its queue.
    uint32_t end;
    uint64_t at_ns;
    bool     live;
    // The app has put its caret there.
    bool     synced;
} UiImeTail;

static inline void ui_ime_tail_reset(UiImeTail *t) { memset(t, 0, sizeof *t); }

// Whether one Backspace removes this unit and nothing else.
static inline bool ui_ime_tail_simple(uint16_t c) {
    return (c >= 0x20u && c < 0x7Fu) || (c >= 0xC0u && c < 0x250u) || (c >= 0x3041u && c <= 0x3096u) || (c >= 0x30A1u && c <= 0x30FAu)
        || (c >= 0x3131u && c <= 0x318Eu) || (c >= 0x4E00u && c <= 0x9FFFu) || (c >= 0xAC00u && c <= 0xD7A3u);
}

// Whether the input method can still change the last character, so that it also has to see Backspace, Space and Enter.
static inline bool ui_ime_tail_open(const UiImeTail *t) { return t->live && t->len > 0u && t->text[t->len - 1u] >= 0x80u; }

static inline uint32_t ui_ime_tail_caret(const UiImeTail *t, uint32_t caret) { return t->live ? t->end : caret; }

static inline void ui_ime_tail_insert(UiImeTail *t, uint32_t caret, const uint16_t *text, uint32_t len, uint64_t now) {
    uint32_t start = ui_ime_tail_caret(t, caret);
    if (!t->live) t->len = 0u;
    for (uint32_t i = 0u; i < len; i++) {
        if (t->len == UI_IME_TAIL_CAP) memmove(t->text, t->text + 1, --t->len * sizeof t->text[0]);
        t->text[t->len++] = text[i];
    }
    t->end = start + len;
    t->at_ns = now;
    t->live = true;
    t->synced = false;
}

// Takes a range off the end and returns how many Backspace presses do the same, or 0 if that is not what they do.
static inline uint32_t ui_ime_tail_replace(UiImeTail *t, uint64_t at, uint64_t len, uint64_t now) {
    if (!t->live || len == 0u || len > t->len || at > t->end || at + len != t->end) return 0u;
    for (uint32_t i = t->len - (uint32_t)len; i < t->len; i++) if (!ui_ime_tail_simple(t->text[i])) return 0u;
    t->len -= (uint32_t)len;
    t->end -= (uint32_t)len;
    t->at_ns = now;
    t->synced = false;
    return (uint32_t)len;
}

// A key that the app gets.
static inline void ui_ime_tail_key(UiImeTail *t, bool backspace, uint64_t now) {
    if (!backspace || ui_ime_tail_replace(t, t->end - 1u, 1u, now) == 0u) ui_ime_tail_reset(t);
}

// The app says where its caret is. It may not have read the last text yet. Once it had, another place means that it moved.
static inline void ui_ime_tail_moved(UiImeTail *t, uint32_t caret) {
    if (caret == t->end) t->synced = true;
    else if (t->synced) ui_ime_tail_reset(t);
}

// Before a key: an app that is still somewhere else after half a second did not take the text as it was.
static inline void ui_ime_tail_settle(UiImeTail *t, uint32_t caret, uint64_t now) {
    if (!t->live) return;
    ui_ime_tail_moved(t, caret);
    if (t->live && !t->synced && now - t->at_ns > UI_IME_TAIL_WAIT_NS) ui_ime_tail_reset(t);
}

#endif
