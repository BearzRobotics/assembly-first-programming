# User guide

## The command line tool

```text
$ tally notes.txt            # lines, words, bytes of one file
$ tally -l a.txt b.txt       # only the lines, one row per file and a total
$ some-command | tally -w    # standard input
```

The tool prints right-aligned columns in the order lines, words, bytes. A last line without a newline is not counted as a line,
as in `wc -l`. See `man tally` for every option and the [exit statuses](../man/tally.1).

## The library

`tally.zig` has no allocator and no input or output: it works on slices you already hold.

<!-- example: count_basic -->
```zig
test "count a small text" {
    const c = tally.count("one two\nthree\n");
    try std.testing.expectEqual(@as(u64, 2), c.lines);
    try std.testing.expectEqual(@as(u64, 3), c.words);
    try std.testing.expectEqual(@as(u64, 14), c.bytes);
}
```

For input that arrives in pieces (a socket, a file read in blocks) use `Counter`: a cut in the middle of a word does not count the
word twice.

<!-- example: counter_pieces -->
```zig
test "a word split across two reads is one word" {
    var ctr: tally.Counter = .{};
    ctr.feed("hel");
    ctr.feed("lo world");
    const c = ctr.finish();
    try std.testing.expectEqual(@as(u64, 2), c.words);
    try std.testing.expectEqual(@as(u64, 11), c.max_line);
}
```

To combine the counts of several inputs, `add` them, or give the list to `total_of`:

<!-- example: totals -->
```zig
test "totals of two files" {
    const parts = [_]tally.Counts{ tally.count("a b\n"), tally.count("c\n") };
    const t = tally.total_of(&parts);
    try std.testing.expectEqual(@as(u64, 3), t.words);
    try std.testing.expectEqual(@as(u64, 2), t.lines);
}
```

## From C

`libtally.so` exports `tally_version`, `tally_count` and `tally_count_ex`; the structures are `TallyCounts` (24 bytes, the
version 1.0.0 layout, never changed) and `TallyCountsEx` (32 bytes, adds `max_line`). Call `tally_count_ex` in new code. Why there are
two is explained in the [compatibility policy](compat.md#the-c-interface).
