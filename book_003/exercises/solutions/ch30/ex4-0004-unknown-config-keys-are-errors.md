# ADR 0004: Unknown configuration keys are errors

Status: Accepted
Date: 2026-11-18

## Context

`parseConfig` could ignore keys it does not know, which would let a new version's config file work with an old `tally`, or report them.
A misspelled key (`max_lin_warn = 80`) silently ignored means the warning the user asked for never appears and nothing says why.

## Decision

An unknown key, a line without `=` and a value that does not fit are errors (`error.UnknownKey`, `error.MissingEquals`,
`error.BadValue`). The tool reports them with the file name and line number and exits with status 2.

## Consequences

* A misspelling is found at once, where it was made.
* A config file that uses a key added in a later version fails on an older `tally`; the compatibility policy therefore treats a new key as a
  minor change that old versions will refuse, and the changelog must name the version that added each key.
* Tools that share one config file between versions need a different approach (for example a section per version); that is out of scope.
