# Compatibility policy

`tally` uses [semantic versioning](https://semver.org/): `MAJOR.MINOR.PATCH`. The version is the constant `tally.version`, printed
by `tally --version`, in the man pages' footer and in the [changelog](../CHANGELOG.md); `tools/synccheck.py` fails when they differ.

## What counts as the interface

1. The **Zig API**: every `pub` declaration of `src/tally.zig`, the fields of its public structs and their default values.
2. The **C interface**: the symbols `libtally.so` exports (`tally_*`) and the layout of the structures in `src/capi.zig`.
3. The **command line**: the options, the output format and the exit statuses documented in `man tally`.
4. The **configuration file**: the keys and values of [config.md](config.md).

Anything else (the names of private declarations, the layout of `Counter`'s internals, the wording of error messages) may change in a
patch release.

## What each kind of change needs

| Change | Release |
|---|---|
| a bug fix that makes the code do what its documentation says | patch |
| a new `pub` declaration, a new struct field with a default, a new C symbol, a new option, a new config key | minor |
| removing or renaming any of them, changing a signature, a default or a documented output, reusing an exit status | **major** |

`tools/apidiff.py OLD NEW` compares two versions' Zig API, C structures and exported symbols and prints the bump that the difference
needs; a release whose number is lower than that fails the check.

## The C interface

A C program compiled against version 1.0.0 allocated a 24-byte `TallyCounts` and passed it to `tally_count`. If 1.1.0 had
added `max_line` to that structure, the old program would have had a 24-byte buffer and the library would have written 32 bytes
into it: memory corruption and no compile error anywhere. So structures that C code can allocate are **frozen**; version 1.1.0 added
`TallyCountsEx` and `tally_count_ex` instead, and the old function still fills the old structure.

## Deprecation

A declaration is removed only in a major release and only after it has been deprecated for at least one minor release: its doc comment
starts with `Deprecated since X.Y.0: use NAME.`, the changelog says so under "Deprecated", and the old and new ways both work until
the major release.

## Supported toolchain

The sources build with Zig 0.17.1 (`.minimum_zig_version` in `build.zig.zon` of a packaged project). Moving to another Zig release is
a deliberate, announced change, because the standard library changes between releases.
