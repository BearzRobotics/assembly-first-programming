#!/bin/bash
# ex1-fixed-log.sh DIR - build the corrected provenance log for the project of out/prov-bad, in DIR (run from the chapter directory).
# The project is redone by a NEW implementer: what was read in the first attempt cannot be un-read, so the corrected log describes the
# second attempt: the spec is reviewed first, the implementer reads only the spec, writes code. Nothing else is recorded for them.
set -e
D=${1:?usage: ex1-fixed-log.sh DIR}
rm -rf "$D" && mkdir -p "$D"
cp out/prov/transcript.txt out/prov/spec.md out/prov/impl.c "$D/"
export PROV_DATE=2026-01-16
P="python3 -I provlog.py $D/log.jsonl"
$P add analyst observed transcript transcript.txt
$P add analyst promoted spec spec.md
$P add reviewer reviewed spec spec.md reviewed against the transcript BEFORE the implementer started
$P add implementer read spec spec.md second implementer, started after the review
$P add implementer wrote code impl.c
