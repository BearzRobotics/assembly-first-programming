#!/bin/bash
# new-case.sh NAME SAMPLE - Chapter 2's independent challenge (a solution).
# Creates ./case-NAME/ with sample/ (a read-only copy), notes/log.md (Chapter 1's template with the header filled in),
# out/functions.txt and out/strings.txt (from ghidra.sh) and an empty work/. Refuses to overwrite an existing case.
# Environment: CH2 = the directory of Chapter 2 (for record-sample.sh); default: found from this script's location.
set -e
name=${1:?usage: new-case.sh NAME SAMPLE}
sample=${2:?usage: new-case.sh NAME SAMPLE}
here=$(cd "$(dirname "$0")" && pwd)
ch2=${CH2:-$here/../../../chapters/02-building-the-analysis-workbench}
ch1=$ch2/../01-what-is-reverse-engineering
ghidra=$ch2/../../tools/ghidra.sh
[ -f "$sample" ] || { echo "new-case.sh: no such sample: $sample" >&2; exit 1; }
dir=case-$name
[ ! -e "$dir" ] || { echo "new-case.sh: $dir already exists; refusing to overwrite it" >&2; exit 1; }
mkdir -p "$dir"/{sample,notes,out,work}
cp "$sample" "$dir/sample/"
chmod a-w "$dir/sample/$(basename "$sample")" "$dir/sample"
{
  echo "# Investigation log: $(basename "$sample")"
  echo
  echo '```text'
  "$ch2/record-sample.sh" "$dir/sample/$(basename "$sample")"
  echo '```'
  echo
  sed -n '/^Question:/,$p' "$ch1/investigation-log-template.md"
} > "$dir/notes/log.md"
"$ghidra" "$dir/sample/$(basename "$sample")" functions > "$dir/out/functions.txt"
"$ghidra" "$dir/sample/$(basename "$sample")" strings > "$dir/out/strings.txt"
echo "$dir"
