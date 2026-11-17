# Chapter 33 — Project 2: Recover an Unknown File Format

<!-- diagrams: 3 -->

**Prerequisites:** [Chapter 23](../23-reverse-engineering-binary-file-formats/README.md) (binary file formats: the five moves, endianness, checksums, writing a specification), [Chapter 3](../03-identifying-an-executable/README.md) (magic numbers) and [Chapter 32](../32-project-stripped-linux-utility/README.md) (how a project is run: the evidence log, the report, the rubric). Python 3 with `struct` and `zlib`, `xxd`, `cmp`.

**By the end of this project you will have:**
- Recovered the layout of a format of which you have only sample files: headers, records, units, checksums, versions.
- Written a **specification** that someone else could implement from, and a **parser** that proves it, graded on files it has never seen.
- Handled damaged files: a failed checksum and a truncated file, without crashing.
- Extended your work to a file from a newer version, the way real format work goes.

There is no program here: no writer, no reader, nothing to run or trace. This is the situation of a researcher with a pile of files from a device whose vendor has disappeared. The method is Chapter 23's; the difference is that you finish: a specification, a parser, a report. The reference answer is in [`reference-report.md`](../../exercises/solutions/ch33/reference-report.md), [`spec.md`](../../exercises/solutions/ch33/spec.md) and [`sglparse.py`](../../exercises/solutions/ch33/sglparse.py); read none of them before you have your own.

## 33.1 The brief

A lab has years of recordings from a data logger, saved as `.sgl` files. The vendor is gone; the logger software no longer runs. Someone must be able to read the files again. You are asked for: (1) a **format specification** describing every version of the format found in the samples; (2) a **parser** that prints each file's records as CSV; (3) an **investigation report** saying how you know. The operator has written a note about what each file recorded (below). You are *not* given the program that wrote the files; `samples/gen.py` is that program, kept only so that the tests can check the reference answer, and you must not read it.

```text
   files + operator's note ---> observe, compare, hypothesize ---> SPECIFICATION
          |                                                              |
          |                                                              v
          +--- hold-out files (never seen) <--- GRADER <---------- PARSER you write
```

## 33.2 Set up

`make` writes the files into `out/`: eight samples in `out/samples`, three **hold-out** files in `out/holdout` (your parser will be graded on them; they follow the same rules), and the **challenge** file in `out/challenge`. A first look, the way Chapter 23 starts:

<!-- run: wc -c out/samples/kettle_v1.sgl out/samples/pump_v1.sgl out/samples/truncated_v1.sgl out/samples/greenhouse_v2.sgl out/samples/greenhouse_v2f.sgl -->
```text
 260 out/samples/kettle_v1.sgl
 340 out/samples/pump_v1.sgl
 212 out/samples/truncated_v1.sgl
 403 out/samples/greenhouse_v2.sgl
 403 out/samples/greenhouse_v2f.sgl
1618 total
```

<!-- run: xxd -l 48 out/samples/kettle_v1.sgl -->
```text
00000000: 5347 4c1a 0100 1f00 00f1 5365 0000 0000  SGL.......Se....
00000010: 6608 0000 e803 0000 6f09 0000 e803 0000  f.......o.......
00000020: 780a 0000 e803 0000 810b 0000 e803 0000  x...............
```

The operator's note, the only documentation there is:

<!-- run: cat out/samples/NOTES.txt -->
```text
What the files recorded (from the logger's operator)
kettle_v1.sgl     a kettle heating on a bench: one channel, temperature in degrees Celsius. The first reading was 21.50 and the last 98.35.
                  The operator pressed the "lid opened" button once, after the tenth reading: that button is marker number 7.
pump_v1.sgl       a pump test: channel 0 is outlet pressure in kPa, channel 1 motor current in mA. The logger stalled once, for 5 seconds.
greenhouse_v2.sgl air temperature (degrees C), relative humidity (percent) and light (lux), once a minute. First temperature 20.00.
greenhouse_v2f.sgl the same recording written by a newer logger setting.
lab_v3.sgl        a lab bench: temperature (degrees C; it starts below zero) and pressure (kPa). The first temperature is -3.25 and the
                  first pressure 101.32. Marker 1 is "heater on" and marker 2 "heater off". The logger stalled once for 15 seconds.
lab_v3z.sgl       the same test, a different day, written by a firmware setting that saves space.
corrupt_v2.sgl    a greenhouse file damaged in transfer (one bit).
truncated_v1.sgl  a kettle file cut short by a full disk.
Every value in every file has at most two decimals. Times in the output are microseconds since 1970-01-01 UTC.
```

**What your parser must print.** For each file, one line per record, in file order, with four comma-separated fields and no header: `t_us,channel,kind,value`. `t_us` is the time of the record in microseconds since 1970-01-01 UTC (an integer); `channel` is the channel's name (`ch0`, `ch1`, ... when the file has no names); `kind` is `sample`, `marker` or `gap`; `value` has exactly two decimals (`21.50`, `7.00`). A gap is stamped with the time at which it began. A damaged file must produce a message on standard error, **nothing** on standard output, and a non-zero exit status. The grader compares the SHA-256 of your output, so every character counts: that is the point.

```text
make grade PARSER="python3 myparser.py"           # the 8 samples, the 3 hold-out files, the 2 damaged files
make grade PARSER="python3 myparser.py" CHALLENGE=1
```

What failure looks like (a "parser" that prints nothing and succeeds):

<!-- run: python3 grade.py true -->
```text
FAIL  holdout/rig_v3z.sgl   (exit 0, 0 lines; first line: (none))
FAIL  holdout/tank_v2.sgl   (exit 0, 0 lines; first line: (none))
FAIL  holdout/wind_v1.sgl   (exit 0, 0 lines; first line: (none))
FAIL  samples/greenhouse_v2.sgl   (exit 0, 0 lines; first line: (none))
FAIL  samples/greenhouse_v2f.sgl   (exit 0, 0 lines; first line: (none))
FAIL  samples/kettle_v1.sgl   (exit 0, 0 lines; first line: (none))
FAIL  samples/lab_v3.sgl   (exit 0, 0 lines; first line: (none))
FAIL  samples/lab_v3z.sgl   (exit 0, 0 lines; first line: (none))
FAIL  samples/pump_v1.sgl   (exit 0, 0 lines; first line: (none))
FAIL  samples/corrupt_v2.sgl   (exit 0, 0 bytes on stdout, stderr '')
FAIL  samples/truncated_v1.sgl   (exit 0, 0 bytes on stdout, stderr '')
0 of 11 files
```

## 33.3 The milestones

**M1. Look.** Sizes, first bytes, the strings in each file (`strings`), what is the same in every file and what differs. Which files look alike? Record the magic bytes and what you think byte 4 and byte 5 are.

**M2. Headers.** For each family of files, find the fixed header: what is a count (does `size = header + n × record` hold for some n?), what is a time, what is a version. Use your anchors: the operator's note gives you first and last readings, a marker's number, a stall's length.

**M3. Records.** The first record of a file, read with every plausible integer width and endianness next to the operator's numbers. What does each field mean? What do the three kinds of record do to time and to values?

**M4. Compare versions.** Put two files that differ in one known way side by side (`cmp -l a b | head`; a 16-column hex diff). What changed between the versions: field widths, new tables, new flags, new trailers? Make a table of differences.

```text
   pairs that differ in one known way                     what the difference isolates
   +-------------------+     +--------------------+
   | greenhouse_v2     | <-> | greenhouse_v2f     |       the flag byte and the value encoding
   | lab_v3            | <-> | lab_v3z            |       the flag byte and the DATA encoding
   | greenhouse_v2     | <-> | corrupt_v2         |       one bit, and what the CRC does about it
   | kettle_v1         | <-> | truncated_v1       |       a count that disagrees with the size
   +-------------------+     +--------------------+
```

**M5. Checksums and structure.** Find what the four extra bytes at the end of the newer files are and which bytes they cover (Chapter 23's method: `zlib.crc32` over prefixes). Find how the last version divides itself into pieces and what an unknown piece must do to a reader.

**M6. Write the specification** from [`templates/format-spec.md`](templates/format-spec.md):

<!-- listing: templates/format-spec.md:1-29 -->
```text
# <Format name> file format, as observed

Status of this document: observed from N sample files on <date>; not an official specification.

## 1. Conventions
Byte order, integer sizes, text encoding, variable-length integers, how a checksum is computed.

## 2. Identification
Magic bytes (offset, value), how the version is stored, the versions seen.

## 3. Layout of version X   (one section per version)
| Offset | Size | Type | Name | Meaning | Evidence |
|--------|------|------|------|---------|----------|
| 0      | 4    | bytes | magic | ...    | E01      |

## 4. Records / chunks
One record or chunk; the meaning of each kind; how time, units and scale are derived.

## 5. Checksums and validity rules
What is covered, where it is stored, what a reader does on failure; other reasons to reject.

## 6. Differences between versions
A table: field, version 1, version 2, ...

## 7. Unknowns
Bytes whose meaning you did not determine, values you never saw, behaviour you did not test.

## 8. Test vectors
Three small byte strings with their decoded meaning, so that others can check a parser.
```

**M7. Write the parser** and grade it. Keep the damaged files in the loop: a parser that only works on good files is half a parser. When a hold-out file fails, the fault is in your specification, not in the grader: go back to M4.

## 33.4 The report and the rubric

The report template ([`templates/report.md`](templates/report.md)) has six parts: summary, samples and method, how each fact was found, the specification, the parser and its tests, the limits. Keep an evidence log as in [Chapter 32](../32-project-stripped-linux-utility/README.md); every fact in the report cites an ID. Mark yourself:

| Area | Points | Full marks when |
|---|---:|---|
| Layout of each version (M2, M3) | 25 | every field with offset, size, type and meaning, and the evidence for it |
| Version differences (M4) | 10 | a table, and what each difference implies for a reader |
| Checksums and structure (M5) | 15 | what is covered, where it is stored, what to do on failure; how unknown chunks are skipped |
| Parser (M7) | 25 | all 8 samples and the 3 hold-out files graded as passing, both damaged files rejected cleanly |
| Specification quality (M6) | 15 | someone who has not seen the files could write a parser from it; unknowns stated |
| Honesty and limits | 10 | no unverified claim as fact; what the hold-out files taught you |

## 33.5 Guided exercises

1. **The table of headers.** For each of the eight sample files give: version, flags, number of channels (if the file says), and the number of records the header declares. Which file declares more records than it contains?
2. **The scale of a reading.** Using only `kettle_v1.sgl` and the operator's note, show what the stored integer of a reading means, then show that the marker's number and the stall's length are *not* stored the same way. Give the raw bytes of the record that holds the marker.
3. **What the CRC covers.** In `greenhouse_v2.sgl` find which bytes the four trailing bytes protect, by experiment, not by assumption. Then show that `corrupt_v2.sgl` differs from `greenhouse_v2.sgl` in exactly one bit, and where.

## 33.6 Independent challenge: the newer logger

`out/challenge/future_v4.sgl` comes from a logger with newer firmware. Its version byte is 4. Without any further documentation, extend your parser so that `make grade PARSER="..." CHALLENGE=1` passes. Report what changed between versions 3 and 4 and how you found each change.

## 33.7 Documentation exercise

Chapter 23 used RFC 1952 and 1951; now the standard is RFC 1950, in the repository at [`reference/manuals/rfc/rfc1950.txt`](../../../reference/manuals/rfc/rfc1950.txt). Find in it what the first two bytes of a zlib stream (CMF and FLG) must satisfy, and what the last four bytes are. Verify both on the DATA chunk of `lab_v3z.sgl`: say which bytes you checked and what you computed.

## 33.8 Check your work, then compare

The reference investigation makes 21 claims, each re-derived from the files by the checker (`make test`); the count:

<!-- expect: python3 -I ../../exercises/solutions/ch33/check_ch33.py --list-claims => 21 claims -->

Do not read on if you want to find these yourself. Things most first attempts get wrong: reading the same field as hundredths for *every* kind of record; forgetting that a gap moves all later records; stopping at the sample files (the hold-out files contain a channel whose scale is 0 and a chunk the samples never show); and treating the checksum failure as a reason to print what was read so far.

## 33.9 Summary and what to carry forward

- A format is recovered by **controlled comparison**: files that differ in one known way, anchored by facts from outside the bytes.
- The specification is the product. The parser is the proof; the grader on files you have not seen is the honest test.
- A reader's rules for damaged and unknown input (reject, skip, do not guess) belong in the specification.
- This is the first half of a clean-room project: Chapters 27 to 31 and Project 5 turn the specification into an independent implementation.
