"""More differential cases (see difftest.py): cut tr uniq sort grep seq basename true false, and random ones."""
import random


def cases():
    out = []
    A = lambda tool, args, stdin=b"", err=True: out.append((tool, args, stdin, err))
    # cut
    for lst in ["1", "2", "1,3", "2-3", "2-", "-2", "1-1", "3,1", "1,1", "2-4,1", "5-9", "1-2,4-5", "1,2,3,4"]:
        for f in [["a.txt"], ["tabs.txt"], ["csv.txt"], ["nonl.txt", "empty.txt"]]:
            A("cut", ["-c", lst] + f); A("cut", ["-b", lst] + f)
            A("cut", ["-f", lst] + f); A("cut", ["-f", lst, "-s"] + f); A("cut", ["-d", ",", "-f", lst] + f); A("cut", ["-d,", "-s", "-f" + lst] + f)
        A("cut", ["-f", lst, "--complement", "csv.txt"]); A("cut", ["-c", lst, "--complement", "a.txt"])
    A("cut", ["-d", ",", "-f", "1,3", "--output-delimiter=|", "csv.txt"]); A("cut", ["-d", ",", "-f", "2-", "--output-delimiter=::", "csv.txt"])
    A("cut", ["-f", "2"], b"x\ty\nz\n"); A("cut", ["-c", "1-3", "-"], b"abcdef\n12\n")
    for bad in [["-f", "0", "a.txt"], ["-f", "a", "a.txt"], ["-f", "3-1", "a.txt"], ["a.txt"], ["-f", "1", "-c", "1", "a.txt"], ["-d", "ab", "-f", "1", "a.txt"], ["-c", "1", "-d", ",", "a.txt"], ["-f", "", "a.txt"], ["-f", "1", "nosuch"], ["-f", "1", "dir"]]:
        A("cut", bad)
    A("cut", ["-c", "1-5", "utf8.txt"]); A("cut", ["-f", "1", "-d", " ", "utf8.txt"]); A("cut", ["-b", "1-100000", "long.txt"])
    # tr
    for s1, s2 in [("a-z", "A-Z"), ("abc", "xyz"), ("abc", "x"), ("a-c", "A"), ("[:lower:]", "[:upper:]"), ("[:upper:]", "[:lower:]"), ("[:digit:]", "#"), (" ", "\\n"), ("\\n", " "), ("a-y", "b-z"), ("\\101", "x"), ("\\t", "T"), ("o", "0")]:
        A("tr", [s1, s2], b"hello World\nthe quick brown fox 12345\n\tTab\n")
    for s1 in ["a-z", "[:digit:]", "\\n", "aeiou", " ", "[:space:]", "[:punct:]"]:
        A("tr", ["-d", s1], b"hello, World 42!\nthe quick\tbrown fox\n")
        A("tr", ["-s", s1], b"aaabbb  cc   dd\n\n\nee ff\n")
        A("tr", ["-c", s1, "_"], b"hello, World 42!\nxx\n"); A("tr", ["-cd", s1], b"hello, World 42!\nxx\n"); A("tr", ["-cs", s1, "_"], b"hello, World 42!!  xx\n")
    A("tr", ["-s", "a-z", "*"], b"aabbcc ddd\n"); A("tr", ["-ds", "a", "b"], b"aabbbaacc\n"); A("tr", ["-t", "abc", "x"], b"abcabc\n"); A("tr", ["-t", "a-z", "AB"], b"abcxyz\n"); A("tr", ["abc", "x"], b"abcabc\n")
    A("tr", ["a-z", "A-Z"], b"no newline"); A("tr", ["a", "b"], b""); A("tr", ["\\\\", "/"], b"a\\b\n")
    for bad in [[], ["a"], ["a", "b", "c"], ["z-a", "x"], ["-d", "a", "b"], ["-ds", "a", "b", "c"], ["a", ""], ["[:foo:]", "x"], ["-x", "a", "b"]]:
        A("tr", bad, b"abc\n")
    A("tr", ["-d", "\\000"], bytes(range(256))); A("tr", ["\\000-\\037", "."], bytes(range(256))); A("tr", ["-c", "a-z", "?"], bytes(range(256)))
    # uniq
    for o in [[], ["-c"], ["-d"], ["-u"], ["-i"], ["-ci"], ["-di"], ["-ui"], ["-cd"], ["-cu"]]:
        for f in [["dup.txt"], ["nonl.txt"], ["empty.txt"], ["blank.txt"], ["a.txt"], ["words.txt"]]:
            A("uniq", o + f)
    A("uniq", [], b"x\nx\ny\n"); A("uniq", ["-c", "-"], b"x\nx\nx"); A("uniq", ["nosuch"]); A("uniq", ["a.txt", "b.txt"]); A("uniq", ["-c", "big.txt"]); A("uniq", ["-q"])
    # sort
    opts = [[], ["-r"], ["-n"], ["-nr"], ["-f"], ["-u"], ["-fu"], ["-nu"], ["-s"], ["-ns"], ["-b"], ["-rn"], ["-fr"]]
    for o in opts:
        for f in [["a.txt"], ["nonl.txt"], ["nums.txt"], ["words.txt"], ["dup.txt"], ["empty.txt"], ["a.txt", "nonl.txt"], ["big.txt"], ["blank.txt"], ["csv.txt"]]:
            A("sort", o + f)
    for k in ["1", "2", "2n", "2nr", "3", "1,1", "2,2n", "1,2", "1f", "1b", "2.2", "2.2,2.3", "1.2,1.3n", "2,3", "3,1"]:
        A("sort", ["-k", k, "fields.txt"]); A("sort", ["-k", k, "-s", "fields.txt"]); A("sort", ["-k" + k, "-t", " ", "fields.txt"]); A("sort", ["-k", k, "-u", "fields.txt"])
        A("sort", ["-t", ":", "-k", k, "kv.txt"]); A("sort", ["-t:", "-k", k, "-r", "kv.txt"])
    A("sort", ["-k", "2n", "-k", "1", "fields.txt"]); A("sort", ["-k", "1,1", "-k", "2,2nr", "fields.txt"]); A("sort", ["-t", ",", "-k", "3n", "csv.txt"]); A("sort", ["-t", ",", "-k2,2", "csv.txt"])
    A("sort", [], b"b\na\nc\n"); A("sort", ["-"], b"z\ny"); A("sort", ["-n", "-r", "-u"], b"3\n3.0\n03\n1\n"); A("sort", ["-c", "sorted.txt"]); A("sort", ["-c", "unsorted.txt"]); A("sort", ["-c"], b"a\nb\nb\n"); A("sort", ["-cu"], b"a\nb\nb\n"); A("sort", ["-c", "-n", "nums.txt"])
    A("sort", ["-o", "out.txt", "a.txt"]); A("sort", ["-n", "nosuch"]); A("sort", ["-c", "nosuch"]); A("sort", ["-k", "0", "a.txt"]); A("sort", ["-k", "1,1x", "a.txt"]); A("sort", ["-t", "ab", "a.txt"]); A("sort", ["-Q"]); A("sort", ["dir"])
    A("sort", ["long.txt"]); A("sort", ["bin.dat"])
    # grep
    pats = ["a", "^a", "a$", "^a.*a$", "e.a", "[aeiou]", "[^aeiou]", "[[:upper:]]", "t*h", "^$", "", "z", "ta*", "x y", "the", "^.$", "[0-9]", "\\.", "[a-c]*b", "\\*", "a.*e"]
    for pt in pats:
        for o in [[], ["-i"], ["-v"], ["-n"], ["-c"], ["-x"], ["-F"], ["-iv"], ["-l"], ["-L"], ["-q"], ["-nF"]]:
            A("grep", o + [pt, "a.txt"]); A("grep", o + [pt, "words.txt"])
        A("grep", [pt, "a.txt", "nonl.txt", "words.txt"]); A("grep", ["-c", pt, "a.txt", "blank.txt"]); A("grep", ["-H", pt, "nonl.txt"]); A("grep", ["-h", pt, "a.txt", "words.txt"])
    A("grep", ["-e", "alpha", "-e", "mu", "a.txt"]); A("grep", ["-e", "a", "-v", "-e", "e", "a.txt"]); A("grep", ["-e", "x", "nosuch"]); A("grep", ["a", "nosuch", "a.txt"]); A("grep", ["-s", "a", "nosuch", "a.txt"]); A("grep", ["-q", "alpha", "nosuch", "a.txt"]); A("grep", ["-q", "alpha", "a.txt", "nosuch"])
    A("grep", ["a"], b"abc\nxyz\nbar"); A("grep", ["-n", "b", "-"], b"abc\nxyz\nbar"); A("grep", ["-c", "b", "-", "a.txt"], b"abc\nxyz\nbar"); A("grep", ["-l", "alpha", "-", "a.txt"], b"alpha\n"); A("grep", ["-H", "b"], b"abc\n")
    A("grep", ["alpha\nmu", "a.txt"]); A("grep", ["-F", "a\nu", "a.txt"]); A("grep", ["-F", "-x", "mu", "a.txt"]); A("grep", ["-F", "-i", "ALPHA", "a.txt"]); A("grep", ["-i", "[A-C]", "a.txt"]); A("grep", ["x", "dir"]); A("grep", ["-c", "x", "dir"])
    A("grep", [], err=True); A("grep", ["[a"], b"x\n"); A("grep", ["\\"], b"x\n"); A("grep", ["[[:foo:]]"], b"x\n"); A("grep", ["-n", "e", "big.txt"]); A("grep", ["-c", "red", "big.txt"]); A("grep", ["-v", "red", "big.txt"]); A("grep", ["x", "long.txt"]); A("grep", ["-c", "y", "long.txt"])
    # seq
    for a in [["3"], ["0"], ["1"], ["-1"], ["2", "5"], ["5", "2"], ["-2", "2"], ["1", "2", "9"], ["10", "-3", "-5"], ["1", "0", "5"], ["5", "-1", "1"], ["-w", "8", "11"], ["-w", "-3", "3"], ["-s", ",", "4"], ["-s", ", ", "1", "3", "10"], ["--separator=-", "3"], ["-w", "1", "5", "20"], ["-w", "99", "101"], ["+3"], ["3", "3"], ["3", "1", "3"], ["-s", "", "3"],
              ["x"], ["1", "x"], ["1", "2", "3", "4"], [], ["1", "0", "x"], ["-q", "3"], ["--", "-3", "-1"], ["9223372036854775806", "9223372036854775807"]]:
        A("seq", a)
    # basename
    for a in [["/a/b/c"], ["/a/b/c.txt", ".txt"], ["c.txt", "c.txt"], ["c.txt", "txt"], ["/a/b/"], ["a/b//"], ["/"], ["///"], [""], ["x"], ["a b"], ["-a", "/x/y", "p/q.c"], ["-s", ".c", "p/q.c", "r.c"], ["-a", "-s", ".c", "a.c", "b.c"], ["--suffix=.c", "a.c"],
              [], ["a", "b", "c"], ["-a"], ["/a/b/c", "c"], ["./x", "x"]]:
        A("basename", a)
    A("true", []); A("false", []); A("true", ["x", "y"]); A("false", ["--bogus"], err=False)
    return out


WORDS = ["a", "b", "B", "aa", "ab", "10", "9", "-3", "2.5", "007", "x", "X y", "", " ", " lead", "tab\there", "z"]


def random_cases(r, n):
    out = []
    for i in range(n):
        lines = [r.choice(WORDS) + r.choice(["", " " + r.choice(WORDS), ":" + r.choice(WORDS)]) for _ in range(r.randint(0, 25))]
        data = ("\n".join(lines) + r.choice(["\n", "\n", ""])).encode()
        if not lines: data = b""
        tool = r.choice(["sort", "sort", "uniq", "cut", "tr", "head", "tail", "wc", "grep", "cat"])
        if tool == "sort":
            args = r.sample(["-n", "-r", "-u", "-f", "-b", "-s"], r.randint(0, 3))
            for _ in range(r.randint(0, 2)):
                args += ["-k", f"{r.randint(1, 3)}" + r.choice(["", ",1", ",2", "n", "r", "f", ",2n", ".2"])]
            if r.random() < 0.3: args += ["-t", r.choice([":", " ", "e"])]
        elif tool == "uniq": args = r.sample(["-c", "-d", "-u", "-i"], r.randint(0, 2))
        elif tool == "cut": args = r.choice([["-f", "1,3"], ["-f", "2-"], ["-d", ":", "-f", "1"], ["-c", "2-4"], ["-b", "1,3"], ["-d", " ", "-f", "2", "-s"], ["-f", "1", "--complement"]])
        elif tool == "tr": args = r.choice([["a-z", "A-Z"], ["-d", "a-c"], ["-s", " "], ["-c", "a-z", "_"], ["ab", "xy"], ["-cd", "[:alnum:]"]])
        elif tool == "head": args = ["-n", str(r.randint(-3, 8))] if r.random() < .6 else ["-c", str(r.randint(0, 30))]
        elif tool == "tail": args = ["-n", r.choice(["", "+"]) + str(r.randint(0, 8))] if r.random() < .6 else ["-c", r.choice(["", "+"]) + str(r.randint(0, 30))]
        elif tool == "wc": args = r.sample(["-l", "-w", "-c", "-L", "-m"], r.randint(0, 3))
        elif tool == "grep": args = r.sample(["-i", "-v", "-n", "-c", "-x", "-F"], r.randint(0, 3)) + [r.choice(["a", "^a", "a$", "b.", "[0-9]", "x*", "e", "tab"])]
        else: args = r.sample(["-n", "-b", "-s", "-E", "-T"], r.randint(0, 3))
        out.append((tool, args, data, True))
    return out
