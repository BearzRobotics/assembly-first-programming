# sum.mu: build the list (5 4 3 2 1) in local 0, then add its elements up in local 2.  Expected output: 15
  push 0
  store 0          # list = 0 (the empty list is the integer 0)
  push 5
  store 1          # n = 5
build:
  load 1
  jmpz built
  load 1
  load 0
  cons             # (n . list)
  store 0
  load 1
  push 1
  sub
  store 1
  jmp build
built:
  push 0
  store 2          # sum = 0
sum:
  load 0
  isobj
  jmpz done        # the list ends at the first non-pair
  load 0
  car
  load 2
  add
  store 2
  load 0
  cdr
  store 0
  jmp sum
done:
  load 2
  print
