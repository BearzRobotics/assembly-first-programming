# Exercise 5: a symlink inside

With `pub/alias.txt -> index.txt` and `pub/etc.txt -> /etc/hostname`:

| request | naive | safe |
|---|---|---|
| `alias.txt` | served | served (the link stays beneath `pub`) |
| `etc.txt` | served (the host name) | refused, `XDEV` (the target is outside `pub`) |

`RESOLVE_BENEATH` does not forbid symlinks; it forbids any resolution step that leaves the directory, so a link to something inside is fine and a link to something outside is not. (`RESOLVE_NO_SYMLINKS` forbids all links; use it when links should never appear.)
