# Solution — 02-wrong-length  (SPOILER)

**Symptom:** after `Hello, world!` and a newline, `od -c` shows 6 extra bytes (`, \0 \0 \0 002 \0`).

**Root cause:** `length: equ 20` is wrong. The message is 14 bytes (13 characters plus the newline). The `write` system call prints exactly `rdx` bytes starting at `rsi`, so it kept going 6 bytes past the end of `message` and printed whatever happened to be in memory there. The kernel cannot know where your string "ends"; the byte count is the only thing it trusts.

**Fix:** let the assembler count: `length: equ $ - message`. A hand-typed number goes stale the moment the text changes.

**Note:** the exact junk bytes depend on what follows the data in the executable, so they may differ with other tools or versions. Reading memory past the end of your data is the same class of bug as C's buffer over-read.
