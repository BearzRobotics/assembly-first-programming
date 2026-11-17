#!/usr/bin/env python3
"""gen.py DIR - write the SGL sample files of Chapter 33 (the ANSWER KEY: the writer of the format; do not read it before your own spec is done).

  gen.py DIR                 the sample, holdout and challenge files under DIR/samples, DIR/holdout, DIR/challenge, and samples/NOTES.txt
  gen.py DIR --expected EXP  also write, for the grader, the expected CSV of every file under EXP (computed from the records in memory, not by parsing)

Everything is deterministic: no random numbers, no clock (zlib level 6 compression gives the same bytes only for the same zlib, which the
chapter does not rely on).
"""
import os
import struct
import sys
import zlib

MAGIC = b"SGL\x1a"
KIND = {0: "sample", 1: "marker", 2: "gap"}


def uleb(n):
    out = bytearray()
    while True:
        b = n & 0x7F
        n >>= 7
        if n:
            out.append(b | 0x80)
        else:
            out.append(b)
            return bytes(out)


def zigzag(n):
    return (n << 1) ^ (n >> 63)


def crc(data):
    return struct.pack("<I", zlib.crc32(data) & 0xFFFFFFFF)


# A record is (dt, channel, kind, value): dt in the file's time unit; value is, for kind 0, the reading in 1/100 of the channel's unit
# (centi), for kind 1 the marker number, for kind 2 the length of the gap in time units.
def w_v1(path, base_s, records, count=None):
    body = b"".join(struct.pack("<HBBi", dt, ch, k, v) for dt, ch, k, v in records)
    hdr = MAGIC + bytes([1, 0]) + struct.pack("<HI", len(records) if count is None else count, base_s)
    open(path, "wb").write(hdr + body)


def w_v2(path, base_s, channels, records, floats=False):
    hdr = MAGIC + bytes([2, 1 if floats else 0, len(channels), 0]) + struct.pack("<II", base_s, len(records))
    table = b"".join(bytes([len(n)]) + n.encode() + bytes([u]) for n, u in channels)
    if floats:
        body = b"".join(struct.pack("<HBBf", dt, ch, k, v / 100 if k == 0 else float(v)) for dt, ch, k, v in records)
    else:
        body = b"".join(struct.pack("<HBBi", dt, ch, k, v) for dt, ch, k, v in records)
    data = hdr + table + body
    open(path, "wb").write(data + crc(data))
    return data


def chunk(tag, payload):
    return tag.encode() + struct.pack("<I", len(payload)) + payload


def scaled(v, scale):
    """a reading in 1/100 units -> the integer stored for a channel whose scale is 10**scale"""
    n = v * 10 ** scale
    assert n % 100 == 0, (v, scale)
    return n // 100


def data_chunk(channels, records, delta=False):
    out = bytearray()
    prev = {}
    for dt, ch, k, v in records:
        if k == 0:
            v = scaled(v, channels[ch][2])
        if delta and k == 0:
            v, prev[ch] = v - prev.get(ch, 0), v
        out += uleb(dt) + uleb(ch) + uleb(k) + uleb(zigzag(v))
    return bytes(out)


def w_v3(path, base_ms, channels, records, compress=False, notes=(), extra=(), version=3, tick_us=None):
    """channels: (name, unit, scale). v4 differs from v3 by a TICK chunk and by delta coding of the readings."""
    data = MAGIC + bytes([version, 1 if compress else 0])
    data += chunk("META", struct.pack("<QII", base_ms, len(records), 0))
    data += chunk("CHAN", bytes([len(channels)]) + b"".join(bytes([len(n)]) + n.encode() + bytes([u, s]) for n, u, s in channels))
    if tick_us is not None:
        data += chunk("TICK", struct.pack("<I", tick_us))
    for t in notes:
        data += chunk("NOTE", t.encode())
    for tag, payload in extra:
        data += chunk(tag, payload)
    payload = data_chunk(channels, records, delta=(version == 4))
    data += chunk("DATA", zlib.compress(payload, 6) if compress else payload)
    data += chunk("CRCS", crc(data))      # the CRC covers every byte before this chunk
    open(path, "wb").write(data)


# ---------------------------------------------------------------------------------------------------------------- the data
def kettle():
    recs = []
    for i in range(30):
        recs.append((0 if i == 0 else (500 if i == 10 else 1000), 0, 0, 2150 + 265 * i))
        if i == 9:
            recs.append((500, 0, 1, 7))                 # marker 7 half a second after the tenth reading; the next reading 500 ms later
    return recs


def pump():
    recs = []
    for i in range(20):
        recs.append((500 if i else 0, 0, 0, 10100 + 50 * (i % 9)))
        recs.append((0, 1, 0, 1200 + 10 * i))
        if i == 9:
            recs.append((0, 0, 2, 5000))                # the logger stalled for 5 seconds
    return recs


def greenhouse():
    recs = []
    for i in range(15):
        recs += [(0 if i == 0 else 60000, 0, 0, 2000 + 25 * ((i * 3) % 13)),
                 (0, 1, 0, 5500 + 25 * ((i * 7) % 29)),
                 (0, 2, 0, 12000 + 25 * ((i * 11) % 37))]
    return recs


def lab(first_marker):
    recs = []
    for i in range(24):
        t = -325 + 40 * i                                     # a temperature that starts below zero
        recs.append((0 if i == 0 else (300 if i % 4 else 200), 0, 0, t))
        recs.append((0, 1, 0, 10132 + 2 * (i % 6)))           # pressure, 101.32 kPa and a little more
        if i == 7:
            recs.append((150, 0, 1, first_marker))
        if i == 16:
            recs.append((0, 0, 2, 15000))
        if i == 20:
            recs.append((40000, 0, 1, first_marker + 1))   # a long delay: a varint of three bytes
    return recs


def wind():
    recs = []
    for i in range(50):
        recs.append((0 if i == 0 else 250, 0, 0, 300 + 5 * ((i * 13) % 41)))
        if i == 25:
            recs.append((250, 0, 1, 99))
    return recs


def tank():
    recs = []
    for i in range(20):
        recs += [(0 if i == 0 else 1000, 0, 0, 4000 + 25 * (i % 7) - 25 * (i % 3)), (0, 1, 0, 800 + 25 * ((i * 5) % 11))]
        if i in (4, 9, 14):
            recs.append((0, 1, 1, i))
    return recs


def rig():
    recs = []
    for i in range(30):
        recs += [(0 if i == 0 else 100, 0, 0, -1000 + 70 * i), (0, 1, 0, 9000 + 3 * i), (0, 2, 0, 500 - 100 * (i % 4))]
        if i == 12:
            recs.append((0, 0, 2, 2500))
    return recs


def vibration():
    recs = []
    for i in range(40):
        recs.append((0 if i == 0 else 4000, 0, 0, 120 + 3 * ((i * 17) % 23) - 40))
        recs.append((0, 1, 0, 2500 + 5 * i - 7 * (i % 4)))
        if i == 19:
            recs.append((0, 0, 2, 40000))
        if i == 30:
            recs.append((2000, 0, 1, 5))
    return recs


CHAN_V3 = [("temp", 1, 2), ("press", 3, 3)]
FILES = {}


def build(root):
    for d in ("samples", "holdout", "challenge"):
        os.makedirs(os.path.join(root, d), exist_ok=True)
    P = lambda d, n: os.path.join(root, d, n)
    # name -> (base_us, unit_us, [channel names], records)  : what the grader's expected CSV is computed from
    FILES.clear()
    k1 = kettle()
    w_v1(P("samples", "kettle_v1.sgl"), 1700000000, k1)
    FILES["samples/kettle_v1.sgl"] = (1700000000 * 10**6, 1000, ["ch0"], k1)
    p1 = pump()
    w_v1(P("samples", "pump_v1.sgl"), 1700100000, p1)
    FILES["samples/pump_v1.sgl"] = (1700100000 * 10**6, 1000, ["ch0", "ch1"], p1)
    g = greenhouse()
    gch = [("temp", 1), ("humidity", 2), ("light", 5)]
    w_v2(P("samples", "greenhouse_v2.sgl"), 1700200000, gch, g)
    FILES["samples/greenhouse_v2.sgl"] = (1700200000 * 10**6, 1000, [n for n, _ in gch], g)
    w_v2(P("samples", "greenhouse_v2f.sgl"), 1700200000, gch, g, floats=True)
    FILES["samples/greenhouse_v2f.sgl"] = (1700200000 * 10**6, 1000, [n for n, _ in gch], g)
    lr = lab(1)
    w_v3(P("samples", "lab_v3.sgl"), 1700300000123, CHAN_V3, lr, notes=["bench run 4: heater off at marker 2"])
    FILES["samples/lab_v3.sgl"] = (1700300000123 * 1000, 1000, ["temp", "press"], lr)
    lz = lab(1)
    w_v3(P("samples", "lab_v3z.sgl"), 1700400000999, CHAN_V3, lz, compress=True, extra=[("XTRA", bytes(range(16)))])
    FILES["samples/lab_v3z.sgl"] = (1700400000999 * 1000, 1000, ["temp", "press"], lz)
    # two damaged files
    data = bytearray(open(P("samples", "greenhouse_v2.sgl"), "rb").read())
    data[100] ^= 0x01
    open(P("samples", "corrupt_v2.sgl"), "wb").write(bytes(data))
    w_v1(P("samples", "truncated_v1.sgl"), 1700500000, k1[:25], count=len(k1))
    # the held-out files (only their expected output is known to the grader)
    wd = wind()
    w_v1(P("holdout", "wind_v1.sgl"), 1700600000, wd)
    FILES["holdout/wind_v1.sgl"] = (1700600000 * 10**6, 1000, ["ch0"], wd)
    tk = tank()
    w_v2(P("holdout", "tank_v2.sgl"), 1700700000, [("level", 3), ("flow", 4)], tk, floats=True)
    FILES["holdout/tank_v2.sgl"] = (1700700000 * 10**6, 1000, ["level", "flow"], tk)
    rg = rig()
    w_v3(P("holdout", "rig_v3z.sgl"), 1700800000500, [("temp", 1, 2), ("press", 3, 2), ("load", 0, 0)], rg, compress=True,
         notes=["rig 9", "second note"])
    FILES["holdout/rig_v3z.sgl"] = (1700800000500 * 1000, 1000, ["temp", "press", "load"], rg)
    vb = vibration()
    w_v3(P("challenge", "future_v4.sgl"), 1700900000000, [("accel", 0, 2), ("temp", 1, 2)], vb, version=4, tick_us=250,
         notes=["logger firmware 4.0"])
    FILES["challenge/future_v4.sgl"] = (1700900000000 * 1000, 250, ["accel", "temp"], vb)


def expected_csv(name):
    base_us, unit_us, chans, recs = FILES[name]
    t, lines = 0, []
    scale = {"samples/lab_v3.sgl": None}
    for dt, ch, k, v in recs:
        t += dt
        val = v / 100 if k == 0 else float(v)
        lines.append(f"{base_us + t * unit_us},{chans[ch]},{KIND[k]},{val:.2f}")
        if k == 2:
            t += v
    return "\n".join(lines) + "\n"


NOTES = """What the files recorded (from the logger's operator)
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
"""

if __name__ == "__main__":
    root = sys.argv[1]
    build(root)
    open(os.path.join(root, "samples", "NOTES.txt"), "w").write(NOTES)
    if "--expected" in sys.argv:
        exp = sys.argv[sys.argv.index("--expected") + 1]
        os.makedirs(exp, exist_ok=True)
        for name in FILES:
            open(os.path.join(exp, os.path.basename(name) + ".csv"), "w").write(expected_csv(name))
