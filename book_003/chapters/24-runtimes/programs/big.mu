# big.mu: 300 rounds of building (and dropping) a list of 500 pairs: 150000 pairs allocated in all.  Prints 300.
  push 0
  store 3
round:
  push 0
  store 0
  push 500
  store 1
fill:
  load 1
  jmpz filled
  load 1
  load 0
  cons
  store 0
  load 1
  push 1
  sub
  store 1
  jmp fill
filled:
  load 3
  push 1
  add
  store 3
  load 3
  push 300
  sub
  jmpz end
  jmp round
end:
  load 3
  print
