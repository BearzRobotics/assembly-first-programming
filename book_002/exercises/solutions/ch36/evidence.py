#!/usr/bin/env python3
"""evidence.py - the analyst's experiments of the Chapter 36 reference solution.
Every experiment is run against the stripped target out/fmtnum; the observations are what provenance.tsv records and what spec.md's rules cite.
   evidence.py            print the table of experiments and what the target did
   evidence.py --write F  write F (the analyst's provenance log, TSV)
An experiment is (id, rule, arguments, standard input, note)."""
import json, os, subprocess, sys

HERE = os.path.dirname(os.path.abspath(__file__))
TARGET = os.path.join(HERE, "..", "..", "..", "chapters", "36-project-clean-room-reimplementation", "out", "fmtnum")

EXPERIMENTS = [
    ("E01", "F1", [], "1\n2\n", "one output line per input line"),
    ("E02", "F2", [], "  12  \n\t3\t\n   \n\n7\n", "blanks around a number are ignored; a blank line gives an empty line"),
    ("E03", "F3", [], "+5\n-5\n5.\n.5\n-.5\n+.5\n", "signs, a bare trailing dot, a bare leading dot"),
    ("E04", "F3", [], "1_000\n1_2_3\n_1\n1__0\n1_\n1_.5\n1._5\n1.5_0\n", "underscores between integer digits only"),
    ("E05", "F3", [], "abc\n1e5\n1,000\n--1\n+-1\n1.2.3\n.\n+\n-\n0x10\n1 2\n", "what is not a number"),
    ("E06", "F4", [], "9" * 30 + "\n" + "9" * 31 + "\n0." + "1" * 30 + "\n0." + "1" * 31 + "\n", "30 integer digits and 30 fraction digits are the edge"),
    ("E07", "F4", [], "0" * 150 + "7\n" + "0" * 198 + "7\n" + "0" * 199 + "7\n", "leading zeros do not count as digits, but a line is limited too"),
    ("E08", "F5", [], "0\n00\n007\n1234\n12345\n123456\n1234567\n1234.5600\n0.000\n100000.1\n", "grouping by three, fraction kept as written"),
    ("E09", "F6", ["-p", "2"], "2.675\n2.665\n0.125\n0.135\n0.145\n1.005\n1.015\n2.5\n3.5\n0.5\n1.5\n", "ties go to the even digit"),
    ("E10", "F6", ["-p", "0"], "0.5\n1.5\n2.5\n3.5\n-0.5\n-1.5\n2.4999\n2.5000\n2.50001\n999.5\n9.5\n0.4\n", "no decimal point with 0 places; tie only when the rest is exactly 5000..."),
    ("E11", "F6", ["-p", "2"], "999.995\n999.994\n9.999\n99.995\n0.005\n0.015\n0.0051\n1\n1.2\n1.239\n-1.235\n-1.245\n", "carry into the integer part; padding with zeros"),
    ("E12", "F6", ["-p", "3"], "1.0005\n1.0015\n1.0025\n0.0005\n0.0015\n", "ties with an even or odd last digit"),
    ("E13", "F7", ["-p", "1"], "-0\n-0.04\n+0.04\n-0.05\n-0.06\n0\n-0.0\n", "a result that is zero has no sign"),
    ("E14", "F8", ["-n"], "-1234.5\n1234.5\n-0\n-0.5\n", "parentheses for negatives"),
    ("E15", "F8", ["-z"], "0\n-0\n0.00\n0.001\n1\n-1\n", "zero shown as a dash"),
    ("E16", "F8", ["-z", "-p", "2", "-n"], "0.004\n-0.004\n-0.006\n5\n-5\n", "dash after rounding; -n and -z together"),
    ("E17", "F9", ["-w", "10"], "1\n1234567.891\nabc\n\n-1\n", "right-aligned; also the question mark; not the blank line"),
    ("E18", "F9", ["-w", "3"], "12345\n1\n", "never truncated"),
    ("E19", "F9", ["-w", "40", "-n"], "-1234.5\n", "width counts the parentheses"),
    ("E20", "F10", ["-s", ".", "-d", ","], "1234567.891\n", "separator and decimal point replaced"),
    ("E21", "F10", ["-s", " "], "1234567\n", "a space as separator"),
    ("E22", "F11", ["-s", "ab"], "1\n", "usage error: nothing on standard output"),
    ("E23", "F11", ["-s", ",", "-d", ","], "1\n", "separator equal to the decimal point"),
    ("E24", "F11", ["-p", "10"], "1\n", "places 0 to 9"),
    ("E25", "F11", ["-p", "-1"], "1\n", "places must not be negative"),
    ("E26", "F11", ["-p", "x"], "1\n", "places must be a number"),
    ("E27", "F11", ["-w", "41"], "1\n", "width 0 to 40"),
    ("E28", "F11", ["-w"], "1\n", "an option without its value"),
    ("E29", "F11", ["-q"], "1\n", "an unknown option"),
    ("E30", "F11", ["-h"], "1\n", "help: exit status and which stream"),
    ("E31", "F11", ["--", "-n"], "-1\n", "-- ends the options; what follows is ignored"),
    ("E32", "F12", [], "1\nabc\n2\n", "exit 1 when a line was invalid; the other lines are still processed"),
    ("E33", "F12", ["-p", "2"], "", "no input: no output, exit 0"),
    ("E34", "F13", [], "9" * 255 + "12\n", "a line longer than 255 characters is read in pieces"),
    ("E35", "F13", [], "5" + " " * 254 + "\n", "a line of exactly 255 characters before the newline"),
    ("E36", "F13", [], "7" + " " * 253 + "\n", "a line of 254 characters before the newline"),
    ("E37", "F9", ["-w", "0"], "12\n", "width 0 pads nothing"),
    ("E38", "F5", [], ".000\n5.\n0.50\n", "fraction digits as written, including zeros; an empty fraction is dropped"),
    ("E39", "F6", ["-p", "2"], "0\n7\n.5\n", "padding with zeros from nothing"),
    ("E41", "F14", [], "0" * 189 + "7\n", "the 190th character of the integer part is still read"),
    ("E42", "F14", [], "0" * 190 + "7\n0" + "_0" * 95 + "7\n", "from the 191st digit on, digits are silently dropped (underscores do not count as digits)"),
    ("E43", "F11", ["-p", "0", "-p", "3"], "1234567.5\n", "a repeated option: the last one wins"),
    ("E44", "F2", [], "5\r\n-7\r\n", "a carriage return before the line feed is removed"),
    ("E45", "F9", ["-z", "-w", "5"], "0\n", "the dash is padded like any other output"),
    ("E40", "F6", ["-p", "9"], "1.1234567895\n1.1234567885\n", "nine places"),
]


def esc(b):
    return b.replace("\\", "\\\\").replace("\n", "\\n").replace("\t", "\\t").replace("\r", "\\r")


def run(args, stdin):
    p = subprocess.run([TARGET] + args, input=stdin.encode("latin1"), capture_output=True, timeout=20)
    return p.stdout.decode("latin1"), p.returncode, p.stderr.decode("latin1")


def table():
    rows = []
    for eid, rule, args, stdin, note in EXPERIMENTS:
        out, rc, err = run(args, stdin)
        rows.append((eid, rule, args, stdin, out, rc, err.splitlines()[0] if err else "", note))
    return rows


if __name__ == "__main__":
    rows = table()
    if len(sys.argv) == 3 and sys.argv[1] == "--vectors":
        with open(sys.argv[2], "w") as f:
            f.write("id\targuments\tstdin\tstdout\texit\n")
            for eid, rule, args, stdin, out, rc, err, note in rows:
                f.write("\t".join([eid, esc(json.dumps(args)), esc(stdin), esc(out), str(rc)]) + "\n")
    elif len(sys.argv) == 3 and sys.argv[1] == "--write":
        with open(sys.argv[2], "w") as f:
            f.write("id\trole\tkind\trule\targuments\tstdin\tstdout\texit\tstderr (first line)\tnote\n")
            for eid, rule, args, stdin, out, rc, err, note in rows:
                f.write("\t".join([eid, "analyst", "experiment", rule, esc(json.dumps(args)), esc(stdin if len(stdin) < 60 else stdin[:20] + "...(" + str(len(stdin)) + " bytes)"),
                                   esc(out if len(out) < 80 else out[:20] + "...(" + str(len(out)) + " bytes)"), str(rc), err, note]) + "\n")
    else:
        for eid, rule, args, stdin, out, rc, err, note in rows:
            print(f"{eid} {rule} {args} stdin={esc(stdin)[:70]!r}\n    -> {esc(out)[:140]!r} exit={rc} {err!r}")
