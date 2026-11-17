#!/bin/sh
# Verify the manuals stored in reference/manuals/ against MANIFEST.tsv and download any that are missing
# (or whose sha256 differs, with --force). Usage:
#   reference/manuals/fetch.sh            verify; download what is missing; report mismatches
#   reference/manuals/fetch.sh --force    also re-download files whose checksum differs
#   reference/manuals/fetch.sh --check    verify only, never download (exit 1 on a problem)
# Needs curl and sha256sum. A mismatch usually means the vendor published a newer version under the same
# URL: the stored copy is what the books were written against, so the default is to keep it and warn.
set -u
here=$(cd "$(dirname "$0")" && pwd)
mode=${1:-}
ok=0; got=0; bad=0; failed=0
while IFS=$(printf '\t') read -r id kind dest sha size url status; do
  case $id in '#'*|'') continue ;; esac
  [ -n "$sha" ] || continue                       # entries that never downloaded have no checksum
  path=$here/$dest
  if [ -f "$path" ] && [ "$(sha256sum "$path" | cut -d' ' -f1)" = "$sha" ]; then ok=$((ok+1)); continue; fi
  if [ -f "$path" ] && [ "$mode" != "--force" ]; then
    echo "MISMATCH $dest (upstream may have changed; kept the stored copy; --force to replace)"; bad=$((bad+1)); continue
  fi
  [ "$mode" = "--check" ] && { echo "MISSING  $dest"; failed=$((failed+1)); continue; }
  mkdir -p "$(dirname "$path")"
  if curl -sS --fail --location --max-time 300 -o "$path.part" "$url"; then
    mv "$path.part" "$path"
    if [ "$(sha256sum "$path" | cut -d' ' -f1)" = "$sha" ]; then echo "fetched  $dest"; got=$((got+1))
    else echo "MISMATCH $dest (downloaded, but the checksum differs from the manifest)"; bad=$((bad+1)); fi
  else
    rm -f "$path.part"; echo "FAILED   $dest <- $url"; failed=$((failed+1))
  fi
done < "$here/MANIFEST.tsv"
echo "verified $ok, downloaded $got, mismatched $bad, failed $failed"
[ "$bad" -eq 0 ] && [ "$failed" -eq 0 ]
