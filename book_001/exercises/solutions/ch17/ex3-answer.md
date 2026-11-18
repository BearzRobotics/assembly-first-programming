# Chapter 17, exercise 3: how many slots? (SPOILER)

`ex3-words-probes.asm` saves the `edx` that `hmap_find` returns (the number of slots read) in `lookup`, and `get_word` prints it. For the eight words of §17.4:

```text
pear = 1 (slots read: 1)       apple = 2 (slots read: 1)      plum = 3 (slots read: 1)      fig = 4 (slots read: 1)
kiwi = 5 (slots read: 1)       date = 6 (slots read: 2)       berry = 7 (slots read: 2)     grape = 8 (slots read: 2)
lemon: missing
```

Three words need two slots: exactly the three that sit away from their home slot (`date` at 10 instead of 9, `berry` at 0 instead of 15, `grape` at 1 instead of 0): the entry at displacement *d* costs *d* + 1 slots. A missing word costs more than a hit in general (the walk goes to an empty slot), which is why §17.5's formula has two columns. `check_ch17.py` compares the numbers for 90 random commands with the model.
