# garbage.mu: 200 times, build a list of 50 pairs in local 0 and then drop it by building the next one.
# Prints 200 at the end.  Without a collector this would keep 10000 pairs; with one, only a few hundred are alive at a time.
  push 0
  store 3          # rounds = 0
round:
  push 0
  store 0          # list = empty
  push 50
  store 1          # n = 50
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
  store 3          # rounds = rounds + 1
  load 3
  push 200
  sub
  jmpz end
  jmp round
end:
  load 3
  print
