# ex6-reverse.mu: build the list (1 2 3 4 5), reverse it into a new list with cons, print the elements of the new list: 5 4 3 2 1
  push 0
  store 0          # input list
  push 5
  store 1
build:
  load 1
  jmpz built
  load 1
  load 0
  cons
  store 0
  load 1
  push 1
  sub
  store 1
  jmp build
built:
  push 0
  store 2          # reversed list
rev:
  load 0
  isobj
  jmpz reversed
  load 0
  car
  load 2
  cons             # (element . reversed)
  store 2
  load 0
  cdr
  store 0
  jmp rev
reversed:
walk:
  load 2
  isobj
  jmpz done
  load 2
  car
  print
  load 2
  cdr
  store 2
  jmp walk
done:
