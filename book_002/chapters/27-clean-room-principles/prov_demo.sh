#!/bin/bash
# prov_demo.sh - build a small provenance log in out/prov/ (the date is fixed so that the output is repeatable)
set -e
cd "$(dirname "$0")"
rm -rf out/prov && mkdir -p out/prov
export PROV_DATE=2026-01-15
cp spec-excerpt.md out/prov/spec.md
cp out/ref/zpkw.decomp.c out/prov/zpkw.decomp.c
cp candidates/clean/zpkw_clean.c out/prov/impl.c
./out/zpkw 2> out/prov/transcript.txt || true
P="python3 -I provlog.py out/prov/log.jsonl"
$P add analyst observed transcript transcript.txt usage line of the real writer, run with no arguments
$P add analyst read decompilation zpkw.decomp.c to find the default time stamp
$P add analyst promoted spec spec.md the behaviour only: no names, no addresses
$P add reviewer reviewed spec spec.md read against the transcript
$P add implementer read spec spec.md
$P add implementer wrote code impl.c

# the same project, edited after the review (the spec changed after it was promoted and reviewed)
rm -rf out/prov-tamper && cp -r out/prov out/prov-tamper
echo "- name length: one byte, so at most 255" >> out/prov-tamper/spec.md

# a project that broke the rules
rm -rf out/prov-bad && mkdir -p out/prov-bad
cp out/prov/transcript.txt out/prov/zpkw.decomp.c out/prov/impl.c out/prov-bad/
cp out/prov/spec.md out/prov-bad/spec.md
Q="python3 -I provlog.py out/prov-bad/log.jsonl"
$Q add analyst observed transcript transcript.txt
$Q add analyst promoted spec spec.md
$Q add implementer read spec spec.md the spec was never reviewed
$Q add implementer read decompilation zpkw.decomp.c just to check the CRC
$Q add implementer wrote code impl.c
