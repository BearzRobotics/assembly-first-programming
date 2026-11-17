# Book 3 decisions

Decisions that belong to Book 3 (*Systems Programming*). The decisions of Book 1 and of the series are in `../decisions.md`.

| Where | Topic | Decision |
|---|---|---|
| Layout | Where Book 3 lives | `book_003/` holds `chapters/`, `appendices/` (Appendix A, the Linux/WSL setup, is shared from Book 1), `exercises/solutions/`, `templates/chapter/` (a minimal Zig 0.17.1 chapter that builds and tests); the shared tools are in `../tools/`. |
| Language | Zig 0.17.1 | Every Zig listing is for Zig 0.17.1 (`zig version` prints `0.17.1`), built with `zig build` (Zig's own build system) and tested with `zig build test`. A program's `main` takes `std.process.Init`; output goes through `std.Io.File.stdout().writer(io, &buf)` (see `templates/chapter/src/main.zig`). C only for a C-only library, the C ABI, a shim or a comparison; assembly only where Zig cannot express the instruction; each exception is isolated and explained. |
| Platform | Linux first | The primary environment is Linux (Ubuntu or WSL, Appendix A); QEMU for the boot chapters; a Windows 11 VM existed during writing and may be used for a Windows comparison where a chapter says so. |
