# Changelog

Format: [Keep a Changelog](https://keepachangelog.com/); versions follow [semantic versioning](docs/compat.md). The dates and
entries of this book's example project are part of the lesson, not a real release history.

## [Unreleased]

## [1.1.0] - 2026-11-17

### Added
- `Counts.max_line`, the length of the longest line.
- `Counter`, for input that arrives in pieces.
- `Config` and `parseConfig`, and the command line option `--config FILE` with the keys `mode` and `max_line_warn`.
- C interface: `TallyCountsEx` and `tally_count_ex`. `TallyCounts` and `tally_count` are unchanged.
- `total_of`.

## [1.0.0] - 2026-11-10

### Added
- `count`, `add`, `isSpace`, the command line tool with `-l`, `-w`, `-c`, and the C interface `tally_count`, `tally_version`.
