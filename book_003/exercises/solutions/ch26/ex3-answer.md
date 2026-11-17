# Exercise 3: what moves

Ten runs of `aslr-pie`: the stack, the fresh mapping, the code address and the global's address each take ten different values; under `setarch -R` each takes one. For `aslr` (not a PIE) the stack and the mapping take ten values and the code and the global one value, with or without `setarch -R`. One sentence: a PIE is loaded at a random address, so its code and data move with the rest; a non-PIE executable is linked for a fixed address.
