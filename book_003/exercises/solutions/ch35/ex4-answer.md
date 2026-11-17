# Exercise 4: a second exception, and what makes it different

`ex4.patch` executes `ud2` (the instruction that the architecture guarantees to be undefined: bytes `0F 0B`) and adds a case for
vector 6 in the dispatcher.  Like the divide error it is a fault, so the saved `eip` is the `ud2` itself and the handler must add
two.  The acceptance test still passes: it ignores extra `bm: ` lines.  The new lines are

    bm: exception 6 (invalid opcode) eip=0x........
    bm: survived ud2

(the address depends on the code around it).  Neither vector has an error code: `has_error_code` is false for 0 and 6; the stubs
push a zero instead, so that the stack looks the same for every vector.

```values
exception_line = bm: exception 6 (invalid opcode)
survived_line = bm: survived ud2
accepted = yes
```
