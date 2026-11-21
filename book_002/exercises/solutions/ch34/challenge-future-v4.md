# Independent challenge: future_v4.sgl (spoilers)

The file is version 3's structure with the version byte 4 [C20]. The chunks: META, CHAN, **TICK**, NOTE, DATA, CRCS. Two changes, found in this order:

1. A parser for version 3 that reads the file as it is gets plausible values but the wrong times: the new TICK chunk holds a 32-bit number, **250**, the length of one time unit in microseconds (versions 1 to 3 use 1000). All times (the deltas, the gap) are in these units [C20].
2. The values of the readings drift: they are not readings but **differences** from the previous reading of the same channel (the first one from 0), in the scaled integers. A parser that ignores this prints wrong values from the second record on [C20].

[`sglparse.py`](sglparse.py) handles it in a few lines; `make grade PARSER=... CHALLENGE=1` accepts it, and rejects a parser without either change [C20].
