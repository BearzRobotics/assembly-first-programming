# Chapter 24, exercise 4: the RLE rule

```console
$ python3 -c 'print("a"*256, end="")' > x; ./out/zpkw x.zpk x ; xxd x.zpk
```

- 256 identical bytes: method 1, stored 4 bytes: `ff 61 01 61`: the run is cut at **255** and a second pair holds the 1 left over.
- 255 identical bytes: method 1, stored 2 bytes: `ff 61`.
- The rule: *use the pairs coding only when it is strictly smaller than the raw data; a count is one byte, 1 to 255.*

(Evidence: `check_ch24.py`, exercise 4, and the fuzz test of §24.8.)
