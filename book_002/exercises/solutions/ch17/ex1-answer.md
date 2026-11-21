# Chapter 17, exercise 1: `libuser` and `libuser_old`

Both programs need `libmylib.so` (`readelf -d`: `NEEDED libmylib.so`) and find it through `$ORIGIN/lib`, the directory `lib` next to the
program. They differ in the *kind* of search path:

| program        | dynamic section entry               | `LD_LIBRARY_PATH=out/alt` changes the answer? |
|----------------|-------------------------------------|-----------------------------------------------|
| `libuser`      | `RUNPATH [$ORIGIN/lib]`             | yes: prints 63 (the impostor in `out/alt`)    |
| `libuser_old`  | `RPATH [$ORIGIN/lib]`               | no: still prints 42                           |

Why: `man ld.so` (DESCRIPTION) lists the search order as (1) `DT_RPATH`, but only if there is no `DT_RUNPATH`; (2) `LD_LIBRARY_PATH`;
(3) `DT_RUNPATH`. So an `RPATH` beats the environment and a `RUNPATH` loses to it.

Evidence: `readelf -d out/libuser out/libuser_old | grep -i path`, then `LD_LIBRARY_PATH=out/alt ./out/libuser` (63) and the same for `libuser_old` (42).
Consequence for a reverse engineer: a program that behaves differently on your machine and the author's may simply be loading a different library.
