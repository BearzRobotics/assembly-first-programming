# Exercise 1: the one undocumented declaration of version 1.0.0

`python3 -I tools/doccov.py versions/v1.0.0/tally.zig` reports `total_of` (line 46) as missing: 8 of 9 items documented (89%).

The comment that fixes it (written from what the function does, not from its name):

```zig
/// Add up a list of counts: the result of `add` applied to each part in turn, starting from `Counts{}`.
```

placed on the line directly above `pub fn total_of`. `check_ch30.py` inserts it and runs `doccov.py` again: 9 of 9, 100%.
