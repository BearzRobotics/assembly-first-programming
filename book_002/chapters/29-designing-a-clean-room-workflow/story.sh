#!/bin/bash
# story.sh - the whole workflow of Chapter 29 on one small project: curl's -r option (HTTP half only).
# It rebuilds out/project from nothing, prints each step with its output, and ends with the review. The date in the log is fixed.
cd "$(dirname "$0")"
CURL=../../case-study/out/stripped/src/curl
export PROV_DATE=2026-02-02
say() { echo "\$ $*"; "$@"; local rc=$?; [ $rc -ne 0 ] && echo "[exit status $rc]"; return 0; }
quiet() { "$@" >/dev/null; }

rm -rf out/project out/package out/package-early out/variants
mkdir -p out

say python3 -I cr_init.py out/project
# --- the analysis room is filled (this part is silent: it is the work of Chapters 8 to 14) ---
cp ../28-clean-room-principles/boundary-example.md out/project/BOUNDARY.md
cp $CURL out/project/analysis/subject/curl
python3 -I observe.py out/project/analysis/subject/curl > out/project/analysis/transcripts/T1-range-observed.txt
objdump -d -M intel --no-show-raw-insn --start-address=0x8ac50 --stop-address=0x8ad89 out/project/analysis/subject/curl | tail -n +4 > out/project/analysis/disasm/range.s
cp demo/notes.md out/project/analysis/notes/range-notes.md
cp demo/drafts/* out/project/analysis/drafts/
out/project/analysis/subject/curl --help all 2>&1 | grep -A1 -- '--range <range>' | head -2 > out/project/public/curl-help-range.txt
echo "curl-help-range.txt: the tool's own --help text for -r (public documentation shipped with the program), taken $PROV_DATE" >> out/project/public/SOURCES.txt
L="python3 -I ../28-clean-room-principles/provlog.py out/project/provenance.jsonl add"
$L analyst observed binary analysis/subject/curl the subject, curl 8.23.0 stripped build
$L analyst observed transcript analysis/transcripts/T1-range-observed.txt nine runs against a recording server
$L analyst read disassembly analysis/disasm/range.s the range parser, by address
$L analyst wrote notes analysis/notes/range-notes.md working notes: names and addresses, never promoted
$L analyst read public-doc public/curl-help-range.txt
echo
say python3 -I airlock.py lint out/project/analysis/drafts/range-spec-leaky.md
echo
say python3 -I airlock.py promote out/project out/project/analysis/drafts/range-spec-leaky.md
echo
say python3 -I airlock.py promote out/project out/project/analysis/drafts/range-spec-v0.md
echo
say python3 -I airlock.py export out/project out/package-early
echo
say python3 -I airlock.py sign out/project range-spec-v0.md checked against T1
echo
say python3 -I airlock.py export out/project out/package
echo
echo '$ find out/package -type f | sort'
find out/package -type f | sort
# --- the implementer works in the package, here simulated by copying a prepared implementation into the project's impl/ ---
cp demo/impl-clean/range_impl.py out/project/impl/
L2="python3 -I ../28-clean-room-principles/provlog.py out/project/provenance.jsonl add"
$L2 implementer read spec spec/range-spec-v0.md
$L2 implementer read public-doc public/curl-help-range.txt
$L2 implementer wrote code impl/range_impl.py
echo
say python3 -I review.py out/project out/project/impl

# --- variants of the implementation, used by the chapter's checks (silent) ---
mkdir -p out/variants/impl-copied out/variants/impl-comment
cp demo/impl-clean/range_impl.py out/variants/impl-copied/
cp out/project/analysis/disasm/range.s out/variants/impl-copied/range.s
{ printf '# reference while writing (from the disassembly):\n'; sed -n 5,7p out/project/analysis/disasm/range.s | sed 's/^/#/'; cat demo/impl-clean/range_impl.py; } > out/variants/impl-comment-tmp.py
mv out/variants/impl-comment-tmp.py out/variants/impl-comment/range_impl.py
