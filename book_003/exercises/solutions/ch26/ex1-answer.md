# Exercise 1: the valid index

`bugs-fast oob 7` and `bugs-safe oob 7` both print `admin = 0`. Index 7 is the last element of `name`: the write goes to a byte that belongs to the array, so a bounds check has nothing to object to, and `admin` (which starts at offset 8) is untouched. Index 8 is one past the end: the checked builds stop with `index out of bounds: index 8, len 8`, the unchecked build writes into `admin` and prints `admin = 1`. The check compares the index with the array's length, a property of the *index*; it does not know what lies beyond the array.
