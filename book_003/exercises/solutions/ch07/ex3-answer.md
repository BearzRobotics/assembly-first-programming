# Chapter 7, exercise 3: first fit against best fit

From `alloctool frag first` and `alloctool frag best` (a fixed workload, seed 42, 64 KiB buffer; the numbers are the same on every run of this Zig release):

| | live blocks | free blocks | largest free block | 512-byte blocks that still fit |
|---|---|---|---|---|
| first fit | 132 | 59 | 6944 | 30 |
| best fit | 132 | 42 | 24208 | 47 |

Why: first fit takes the first block that is big enough, wherever it is, so each allocation nibbles at a different hole and the live blocks spread over the whole buffer (the map shows `#` and `.` interleaved to the end). Best fit takes the block that wastes least, so a request goes into a hole that fits it tightly and the big holes (the unused tail of the buffer) are left alone; the map shows the live blocks packed into the first 40 KiB and the last 24 KiB free.

The price: best fit must look at every free block before it can choose (first fit stops at the first fit), so `do_alloc` runs the whole list: the `if (self.policy == .first_fit) { best = f; break; }` branch is what lets first fit leave the loop early; best fit leaves it only when `waste == 0` or the list ends.

This is one workload. It does not show that best fit is better in general.
