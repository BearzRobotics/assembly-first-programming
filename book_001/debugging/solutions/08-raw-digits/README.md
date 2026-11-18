# Solution — 08-raw-digits  (SPOILER)

**Symptom:** the program should print `42` and `7`, but the terminal shows nothing readable. `./broken | od -c` shows the bytes `004 002 \n \a \n`, and `./broken | cat -A` shows `^D^B$` and `^G$`: *control characters*, not digits.

**Root cause:** `div ecx` leaves the digit as a **number** (4, 2, 7). A terminal shows **characters**, which are numbers by the ASCII table: the character `'4'` is the number 52 (`0x34`). The conversion from digit value to character is "add 48" (`'0'`), and the broken code adds `0`. The bytes 4, 2, and 7 are ASCII control codes (End of Transmission, Start of Text, Bell), so nothing visible is printed (and the 7 may even make the terminal beep).

**Fix:** `add dl, '0'`.

**How to find it without guessing:** when output looks wrong, look at the **bytes** (`od -c`, `od -An -tx1`, or `cat -A`), not the screen. Compare against `man 7 ascii`.

**Lesson:** a value and the text that represents it are different things. This is the same idea as a number's bits versus a signed or unsigned reading (Chapter 3): the bytes do not say what they mean.
