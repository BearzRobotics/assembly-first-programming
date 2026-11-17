# Maintenance

The checks that keep the documentation true, and when to run them. `ci/ci.sh` runs all of them; `make test` runs them too.

| Check | Tool | Fails when |
|---|---|---|
| doc comment coverage | `tools/doccov.py` | a public declaration or public struct field has no `///` comment |
| examples compile | `tools/examples.py` | a Zig example in the documentation does not compile or its tests fail |
| links | `tools/linkcheck.py` | a relative link or `#heading` in the documentation points nowhere |
| man pages and config docs agree with the code | `tools/synccheck.py` | an option, a config key, an exit status or the version differs between code, man page, docs and changelog |
| decision records | `tools/adrcheck.py` | a record lacks a status, a date or a section, or the numbering has gaps |
| compatibility | `tools/apidiff.py` | the version bump is smaller than the change requires |

## Releasing

1. Move the `[Unreleased]` entries of the changelog under a new `[X.Y.Z]` heading with the date.
2. Run `tools/apidiff.py` against the previous release; choose X.Y.Z from its answer.
3. Change `version` in `src/tally.zig` and the footer of both man pages; run `ci/ci.sh`.
4. Tag the commit `vX.Y.Z`.

## Limits of these tools

`doccov.py` and `apidiff.py` read lines, not syntax. They do not understand comments inside signatures, multi-line signatures or
nested namespaces deeper than a struct inside a file. They find what a reasonable person writes in this code base; if the code style
changes, they must be taught (and their own tests extended). `linkcheck.py` does not follow external links.
