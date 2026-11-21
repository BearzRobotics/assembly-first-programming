# Chapter 17, exercise 3: what does `greeter` read from the environment?

`LD_PRELOAD=./out/libshim_getenv.so ./out/greeter` prints, on standard error, `getenv("GREET_MODE")` then `getenv("GREET_NAME")`, so the program
asks for two variables, in that order. `strings out/greeter` gives the names again, plus `loud` and `quiet`, the values it compares with.

Behavior (each run is `GREET_NAME` unset unless said):

| environment                      | output            |
|----------------------------------|-------------------|
| nothing                          | `hello world`     |
| `GREET_MODE=loud`                | `HELLO, world!`   |
| `GREET_MODE=quiet`               | `hello, world`    |
| `GREET_MODE=other`               | `hello world`     |
| `GREET_MODE=loud GREET_NAME=Ada` | `HELLO, Ada!`     |

The shim works because `greeter` is dynamically linked: the loader puts the shim ahead of libc, so the program's PLT slot for `getenv` binds to the shim,
which calls the real one through `dlsym(RTLD_NEXT, ...)`. A static program would not be affected (exercise 4).
