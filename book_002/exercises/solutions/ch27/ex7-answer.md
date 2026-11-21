# Chapter 27, exercise 7: the bytecode of `vm1`

`python3 vmtools.py dis out/vm1 0=loadin,1=xori,2=addi,3=eq,4=end` lists 8 groups `loadin i; xori a; addi b; eq t`: position 0 is `((key[0] ^ 220) + 9) mod 256 == 186`, so `key[0] = ((186 - 9) mod 256) ^ 220 = 177 ^ 220 = 109 = 'm'`. All eight positions (`ex7_solve.py`) give **`mosaic-5`**, and `vm1 mosaic-5` prints `vm: key accepted`. The result worth keeping is the table of eight equations: the program's specification.
