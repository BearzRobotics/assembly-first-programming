#!/usr/bin/env python3
"""check_ch34.py - verify the reference investigation of Chapter 34 (run `make` in the chapter directory first).

Every fact of reference-report.md carries a tag [Cnn]; each is re-derived here from the sample files with small, independent struct reads
(not with the reference parser). The parser is checked against the generator's records, the grader is checked on the reference parser and on
three deliberately broken ones (they must fail on exactly the files that exercise their bug).
  check_ch34.py                 run everything
  check_ch34.py --list-claims   print the number of claims
"""
import hashlib
import os
import re
import struct
import subprocess
import sys
import tempfile
import zlib

HERE = os.path.dirname(os.path.abspath(__file__))
CH = os.path.normpath(os.path.join(HERE, "..", "..", "..", "chapters", "34-project-recover-unknown-file-format"))
OUT = os.path.join(CH, "out")
sys.path.insert(0, os.path.join(CH, "samples"))
CLAIMS = {}


def claim(n, text):
    def deco(fn):
        CLAIMS[f"C{n:02d}"] = (text, fn)
        return fn
    return deco


def rd(name):
    return open(os.path.join(OUT, name), "rb").read()


def chunks(data):
    pos, out = 6, []
    while pos < len(data):
        tag = data[pos:pos + 4].decode()
        (n,) = struct.unpack_from("<I", data, pos + 4)
        out.append((tag, pos, data[pos + 8:pos + 8 + n]))
        pos += 8 + n
    return out


def uleb(buf, p):
    n = s = 0
    while True:
        b = buf[p]
        p += 1
        n |= (b & 127) << s
        s += 7
        if not b & 128:
            return n, p


def grade(parser_cmd, challenge=False):
    p = subprocess.run(["python3", os.path.join(CH, "grade.py"), parser_cmd] + (["--challenge"] if challenge else []), capture_output=True, text=True)
    return p.returncode, [l.split()[1] for l in p.stdout.splitlines() if l.startswith("FAIL")], p.stdout


SAMPLES = {"kettle_v1": 1, "pump_v1": 1, "greenhouse_v2": 2, "greenhouse_v2f": 2, "lab_v3": 3, "lab_v3z": 3, "corrupt_v2": 2, "truncated_v1": 1}


@claim(1, "every sample starts with 53 47 4c 1a; byte 4 is the version (1, 1, 2, 2, 3, 3, and the two damaged files 2 and 1)")
def c01():
    return all(rd(f"samples/{n}.sgl")[:4] == b"SGL\x1a" and rd(f"samples/{n}.sgl")[4] == v for n, v in SAMPLES.items())


@claim(2, "version 1: a 12-byte header (u16 count at 6, u32 base at 8) and 8-byte records: the file is exactly 12 + 8 x count bytes (kettle 31 records, 260 bytes; pump 41 records, 340 bytes)")
def c02():
    ok = True
    for n, cnt in (("kettle_v1", 31), ("pump_v1", 41)):
        d = rd(f"samples/{n}.sgl")
        ok &= struct.unpack_from("<H", d, 6)[0] == cnt and len(d) == 12 + 8 * cnt
    return ok and len(rd("samples/kettle_v1.sgl")) == 260 and len(rd("samples/pump_v1.sgl")) == 340


@claim(3, "version 1 record: u16 dt, u8 channel, u8 kind, i32 value; the kettle's first and last readings are 2150 and 9835 for the operator's 21.50 and 98.35, so a reading is in hundredths")
def c03():
    d = rd("samples/kettle_v1.sgl")
    recs = [struct.unpack_from("<HBBi", d, 12 + 8 * i) for i in range(31)]
    samples = [r for r in recs if r[2] == 0]
    return recs[0] == (0, 0, 0, 2150) and samples[-1][3] == 9835 and len(samples) == 30


@claim(4, "kinds: 0 sample (hundredths), 1 marker (the kettle's marker 7 is stored as 7, unscaled), 2 gap (the pump's 5-second stall is stored as 5000 with dt 0, and later records are 5 s later)")
def c04():
    k = rd("samples/kettle_v1.sgl")
    krec = [struct.unpack_from("<HBBi", k, 12 + 8 * i) for i in range(31)]
    markers = [r for r in krec if r[2] == 1]
    p = rd("samples/pump_v1.sgl")
    prec = [struct.unpack_from("<HBBi", p, 12 + 8 * i) for i in range(41)]
    gaps = [(i, r) for i, r in enumerate(prec) if r[2] == 2]
    (gi, g), = gaps
    t_before = sum(r[0] for r in prec[:gi + 1])
    t_after = sum(r[0] for r in prec[:gi + 3]) + g[3]
    return markers == [(500, 0, 1, 7)] and g[0] == 0 and g[3] == 5000 and t_after - t_before == 5000 + prec[gi + 1][0] + prec[gi + 2][0]


@claim(5, "the base time is the u32 at offset 8 (kettle 1700000000 s); the time of a record is the base plus the running sum of dt in ms")
def c05():
    d = rd("samples/kettle_v1.sgl")
    return struct.unpack_from("<I", d, 8)[0] == 1700000000 and sum(struct.unpack_from("<H", d, 12 + 8 * i)[0] for i in range(31)) == 28 * 1000 + 500 + 500


@claim(6, "truncated_v1 declares 31 records but holds 25 (212 = 12 + 8 x 25 bytes)")
def c06():
    d = rd("samples/truncated_v1.sgl")
    return struct.unpack_from("<H", d, 6)[0] == 31 and len(d) == 212 == 12 + 8 * 25


@claim(7, "version 2 header: flags at 5, nchan at 6, a reserved zero byte, u32 base at 8 and a u32 count at 12 (greenhouse: 3 channels, 45 records); the channel table follows at 16")
def c07():
    d = rd("samples/greenhouse_v2.sgl")
    return d[6] == 3 and d[7] == 0 and struct.unpack_from("<II", d, 8) == (1700200000, 45)


@claim(8, "version 2 channel table: u8 length, name, u8 unit; greenhouse: temp unit 1, humidity unit 2, light unit 5; records start at offset 39")
def c08():
    d = rd("samples/greenhouse_v2.sgl")
    pos, tab = 16, []
    for _ in range(3):
        n = d[pos]
        tab.append((d[pos + 1:pos + 1 + n].decode(), d[pos + 1 + n]))
        pos += n + 2
    return tab == [("temp", 1), ("humidity", 2), ("light", 5)] and pos == 39 and len(d) == 39 + 8 * 45 + 4


@claim(9, "version 2 flag bit 0 means f32 values: greenhouse_v2f holds the same readings as greenhouse_v2 as floats (value / 100), in the same 8-byte records")
def c09():
    a, b = rd("samples/greenhouse_v2.sgl"), rd("samples/greenhouse_v2f.sgl")
    if not (a[5] == 0 and b[5] == 1):
        return False
    for i in range(45):
        x = struct.unpack_from("<HBBi", a, 39 + 8 * i)
        y = struct.unpack_from("<HBBf", b, 39 + 8 * i)
        if x[:3] != y[:3] or x[3] / 100 != y[3]:
            return False
    return True


@claim(10, "version 2 trailer: the CRC-32 of every byte before it, little endian")
def c10():
    d = rd("samples/greenhouse_v2.sgl")
    return struct.unpack("<I", d[-4:])[0] == zlib.crc32(d[:-4]) & 0xFFFFFFFF


@claim(11, "corrupt_v2 differs from greenhouse_v2 in exactly one bit, at offset 100, and its CRC no longer matches")
def c11():
    a, b = rd("samples/greenhouse_v2.sgl"), rd("samples/corrupt_v2.sgl")
    diff = [(i, a[i] ^ b[i]) for i in range(len(a)) if a[i] != b[i]]
    return diff == [(100, 1)] and struct.unpack("<I", b[-4:])[0] != zlib.crc32(b[:-4]) & 0xFFFFFFFF


@claim(12, "version 3 chunks: lab_v3 is META CHAN NOTE DATA CRCS (the note says 'bench run 4: heater off at marker 2'); lab_v3z is META CHAN XTRA DATA CRCS; a reader skips chunks it does not know")
def c12():
    a, b = chunks(rd("samples/lab_v3.sgl")), chunks(rd("samples/lab_v3z.sgl"))
    return ([t for t, _, _ in a] == ["META", "CHAN", "NOTE", "DATA", "CRCS"] and [t for t, _, _ in b] == ["META", "CHAN", "XTRA", "DATA", "CRCS"]
            and a[2][2] == b"bench run 4: heater off at marker 2")


@claim(13, "META is u64 base in ms, u32 count, u32 zero (lab_v3: 1700300000123, 51 records); CHAN lists name, unit and scale (temp 1 and 2, press 3 and 3: the pressure is stored in thousandths)")
def c13():
    ch = chunks(rd("samples/lab_v3.sgl"))
    meta, chan = ch[0][2], ch[1][2]
    pos, ents = 1, []
    for _ in range(chan[0]):
        n = chan[pos]
        ents.append((chan[pos + 1:pos + 1 + n].decode(), chan[pos + 1 + n], chan[pos + 2 + n]))
        pos += n + 3
    return struct.unpack("<QII", meta) == (1700300000123, 51, 0) and ents == [("temp", 1, 2), ("press", 3, 3)]


@claim(14, "DATA records are varints: dt, channel, kind, zigzag(value); the first temperature -3.25 is -325, zigzag 649, bytes 89 05; the 40000 ms delay is c0 b8 02")
def c14():
    data = [c for c in chunks(rd("samples/lab_v3.sgl")) if c[0] == "DATA"][0][2]
    dt, p = uleb(data, 0)
    ch, p = uleb(data, p)
    kind, p = uleb(data, p)
    z, p = uleb(data, p)
    return (dt, ch, kind, z) == (0, 0, 0, 649) and data[p - 2:p] == b"\x89\x05" and b"\xc0\xb8\x02" in data and (z >> 1) ^ -(z & 1) == -325


@claim(15, "flag bit 0 of version 3: DATA is a zlib stream (RFC 1950: 78 9c, header check divisible by 31, Adler-32 matches) whose content equals the DATA of the uncompressed file with the same records")
def c15():
    z = [c for c in chunks(rd("samples/lab_v3z.sgl")) if c[0] == "DATA"][0][2]
    plain = [c for c in chunks(rd("samples/lab_v3.sgl")) if c[0] == "DATA"][0][2]
    raw = zlib.decompress(z)
    return (z[0] == 0x78 and (z[0] * 256 + z[1]) % 31 == 0 and struct.unpack(">I", z[-4:])[0] == zlib.adler32(raw) and raw == plain
            and rd("samples/lab_v3z.sgl")[5] == 1 and rd("samples/lab_v3.sgl")[5] == 0)


@claim(16, "CRCS is the last chunk and holds the CRC-32 of every byte before its own tag; a flipped bit anywhere earlier is detected")
def c16():
    d = rd("samples/lab_v3.sgl")
    ch = chunks(d)
    tag, pos, body = ch[-1]
    ok = tag == "CRCS" and struct.unpack("<I", body)[0] == zlib.crc32(d[:pos]) & 0xFFFFFFFF
    for off in (0, 4, 10, 40, 100, pos - 1):
        b = bytearray(d)
        b[off] ^= 1
        ok &= struct.unpack("<I", bytes(b[pos + 8:pos + 12]))[0] != zlib.crc32(bytes(b[:pos])) & 0xFFFFFFFF
    return ok


@claim(17, "the reference parser's output equals, byte for byte, what the generator's own records give for every valid file; the two damaged files give status 3 and a message")
def c17():
    import gen
    tmp = tempfile.mkdtemp(prefix="g33-")
    gen.build(tmp)
    ok = True
    for name in gen.FILES:
        p = subprocess.run(["python3", os.path.join(HERE, "sglparse.py"), os.path.join(OUT, name)], capture_output=True, text=True)
        ok &= p.returncode == 0 and p.stdout == gen.expected_csv(name)
    for name, word in (("samples/corrupt_v2.sgl", "crc"), ("samples/truncated_v1.sgl", "truncated")):
        p = subprocess.run(["python3", os.path.join(HERE, "sglparse.py"), os.path.join(OUT, name)], capture_output=True, text=True)
        ok &= p.returncode == 3 and p.stdout == "" and word in p.stderr
    # the files in out/ are the generator's (determinism, except compressed bytes which are not compared)
    for name in gen.FILES:
        if "v3z" not in name:
            ok &= open(os.path.join(tmp, name), "rb").read() == rd(name)
    return ok


@claim(18, "the grader passes the reference parser on all 11 files (8 samples, 3 hold-out) and on the challenge file")
def c18():
    rc, fails, out = grade(f"python3 {HERE}/sglparse.py")
    rc2, fails2, out2 = grade(f"python3 {HERE}/sglparse.py", challenge=True)
    return rc == 0 and rc2 == 0 and "11 of 11 files" in out and "1 of 1 files" in out2


def mutated(old, new):
    src = open(os.path.join(HERE, "sglparse.py")).read()
    assert old in src, old
    d = tempfile.mkdtemp(prefix="g33m-")
    path = os.path.join(d, "mut.py")
    open(path, "w").write(src.replace(old, new))
    return f"python3 {path}"


@claim(19, "the grader can fail: a parser that ignores the channel scale fails exactly lab_v3, lab_v3z and rig_v3z; one that ignores gaps fails exactly pump_v1 (version 1 gap) or exactly lab_v3, lab_v3z and rig_v3z (version 3 gap)")
def c19():
    _, f1, _ = grade(mutated("val = fmt_scaled(v, chans[ch][2])", "val = fmt_scaled(v, 2)"))
    _, f2, _ = grade(mutated("            if kind == 2:\n                t += v", "            if kind == 2:\n                pass"))
    _, f3, _ = grade(mutated("        if kind == 2:\n            t += int(raw)", "        if kind == 2:\n            pass"))
    return (sorted(f1) == ["holdout/rig_v3z.sgl", "samples/lab_v3.sgl", "samples/lab_v3z.sgl"]
            and sorted(f2) == ["holdout/rig_v3z.sgl", "samples/lab_v3.sgl", "samples/lab_v3z.sgl"]
            and sorted(f3) == ["samples/pump_v1.sgl"]), (f1, f2, f3)


@claim(20, "the challenge file is version 4: a TICK chunk (250 microseconds per time unit) and kind-0 readings stored as deltas per channel; a parser without either fails it")
def c20():
    d = rd("challenge/future_v4.sgl")
    ch = chunks(d)
    tick = [c for c in ch if c[0] == "TICK"]
    ok = d[4] == 4 and len(tick) == 1 and struct.unpack("<I", tick[0][2])[0] == 250
    ok &= grade(f"python3 {HERE}/sglparse.py", True)[0] == 0
    ok &= grade(mutated("v += prev.get(ch, 0)\n                    prev[ch] = v", "pass"), True)[0] != 0
    ok &= grade(mutated("(tick_us,) = struct.unpack(\"<I\", body)", "pass"), True)[0] != 0
    return ok


@claim(21, "expected.sha256 is the hash of the generator's expected output (the grader's reference is not stale)")
def c21():
    import gen
    tmp = tempfile.mkdtemp(prefix="g33-")
    gen.build(tmp)
    want = {n: hashlib.sha256(gen.expected_csv(n).encode()).hexdigest() for n in gen.FILES}
    have = dict((l.split()[1], l.split()[0]) for l in open(os.path.join(CH, "expected.sha256")))
    return want == have


def check_report():
    text = open(os.path.join(HERE, "reference-report.md")).read()
    tags = set(re.findall(r"\[(C\d\d)\]", text))
    ok = tags == set(CLAIMS)
    print(("pass  " if ok else "FAIL  ") + f"report tags and registered claims agree ({len(tags)} tags, {len(CLAIMS)} claims)")
    if not ok:
        print("      only in report:", sorted(tags - set(CLAIMS)), " only in checker:", sorted(set(CLAIMS) - tags))
    cited = set()
    for f in os.listdir(HERE):
        if f.endswith(".md") and f not in ("reference-report.md", "spec.md"):
            cited |= set(re.findall(r"\[(C\d\d)\]", open(os.path.join(HERE, f)).read()))
    ok2 = cited <= set(CLAIMS)
    print(("pass  " if ok2 else "FAIL  ") + f"the exercise answers cite only existing claims ({len(cited)} cited)")
    # exercise 1's table is re-derived from the files
    rows = {}
    for n, v in SAMPLES.items():
        d = rd(f"samples/{n}.sgl")
        if v == 1:
            rows[n] = (1, d[5], "(none stored)", struct.unpack_from("<H", d, 6)[0], (len(d) - 12) // 8)
        elif v == 2:
            rows[n] = (2, d[5], str(d[6]), struct.unpack_from("<I", d, 12)[0], struct.unpack_from("<I", d, 12)[0])
        else:
            ch = chunks(d)
            rows[n] = (3, d[5], str(ch[1][2][0]), struct.unpack("<QII", ch[0][2])[1], struct.unpack("<QII", ch[0][2])[1])
    ex1 = open(os.path.join(HERE, "ex1-answer.md")).read()
    ok4 = True
    for n, (v, f, c, dec, pres) in rows.items():
        ok4 &= f"| `{n}.sgl` | {v} | {f} | {c} | {dec} | {pres} |" in ex1
    print(("pass  " if ok4 else "FAIL  ") + "exercise 1's table equals the headers of the eight files")
    # every field offset of the spec's version-1 and version-2 tables is a number the checks above confirm: spot-check the tables exist
    spec = open(os.path.join(HERE, "spec.md")).read()
    ok3 = all(s in spec for s in ("| 12 | 8 × count |", "| 16 | | table |", "CRCS", "TICK", "zigzag"))
    print(("pass  " if ok3 else "FAIL  ") + "the specification has the sections the checks rely on")
    return ok and ok2 and ok3 and ok4


def main():
    if "--list-claims" in sys.argv:
        print(f"{len(CLAIMS)} claims")
        return 0
    if not os.path.exists(os.path.join(OUT, ".built")):
        sys.exit("run `make` in the chapter directory first")
    failed = 0
    for cid, (text, fn) in sorted(CLAIMS.items()):
        try:
            r = fn()
        except Exception as e:
            r = (False, repr(e))
        ok, detail = (r if isinstance(r, tuple) else (r, ""))
        print(("pass  " if ok else "FAIL  ") + f"[{cid}] {text}")
        if not ok:
            failed += 1
            print("      " + str(detail)[:400])
    if not check_report():
        failed += 1
    print("pass" if not failed else f"FAIL: {failed}")
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
