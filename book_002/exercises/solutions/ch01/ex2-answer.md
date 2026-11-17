# Chapter 1, exercise 2: signs, not values

`ltrace -e strcmp ./hello-secret GUESS` on this machine printed:

| GUESS | `strcmp` returned |
|---|---|
| `open-sesame` | 0 |
| `zzz` | 11 (`z` is 11 more than `o`) |
| `aaa` | -14 (`a` is 14 less than `o`) |

glibc returns the difference of the first bytes that differ. The C standard promises only the **sign**: zero if equal, negative if the first string is less, positive if greater (ISO C, "The strcmp function"). The magnitudes 11 and -14 are this library's choice, and another library (or the same one with an optimized routine) may return other numbers of the same sign. A reverse engineer who writes "the function returns 11" has recorded an observation; one who writes "the function returns a positive number" has recorded a finding.
