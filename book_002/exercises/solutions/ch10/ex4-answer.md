# Chapter 10, exercise 4 - from the output back to the input

The line is `OK SPROCKET-WITH-A 10 83ee705b`.

- **Quantity.** The price is `qty*3 + 1` (the `lea ecx,[rbx+rbx*2+1]` before the `printf`), so `10 = qty*3 + 1` gives `qty = 3`.
- **Code.** The checksum is `((h*31 + c over the name, from 7) ^ qty) * 33 + code`. With the 15 characters `SPROCKET-WITH-A` the loop gives `h`; then `h ^ 3` is multiplied by 33 (mod 2^32); the code is what is left of `0x83ee705b` after subtracting that, **mod 2^32**: `0xbeef`.
- The model confirms it: `model_recfilter.py` on `sprocket-with-a 3 beef` prints the same line. (The record in `samples/records.txt` is `sprocket-with-a-very-long-name 3 beef`: the name was truncated to 15 characters before the checksum, which is why the checksum depends on the 15 characters and not on the longer name.)

The general lesson: a formula made only of invertible steps (here `+ code` and `* 33` mod 2^32, and the xor) can be run backwards when the other inputs are known. `check_ch10.py` does the subtraction.
