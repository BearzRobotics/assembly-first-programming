# Chapter 18 — Managed and Virtual-Machine Programs

<!-- diagrams: 5 -->

**Prerequisites:** [Chapter 3](../03-identifying-an-executable/README.md) (identifying a file), [Chapter 4](../04-reading-disassembly/README.md) (reading instructions), [Chapter 6](../06-working-in-ghidra/README.md) (Ghidra headless), [Chapter 13](../13-control-flow-and-program-state/README.md) (dispatch tables and state machines: a virtual machine is one), [Chapter 14](../14-system-and-library-interfaces/README.md) (the boundary a program meets) and [Chapter 17](../17-linking-and-runtime-resolution/README.md) (what the loader does for a native program). From Book 1: [Chapter 9](../../../book_001/chapters/09-functions/README.md) (the stack and calls).

**By the end of this chapter you can:**
- Tell, from the file alone, whether a program is native code or code for a virtual machine, and name the machine.
- Read a **Java class file**: the header and constant pool by hand, the bytecode with `javap`, and the whole method in Ghidra's decompiler.
- Read a **Python `.pyc`**: the header, the `marshal`ed code object, the constants and names, and the bytecode with `dis`.
- Read a **WebAssembly** module: the section layout by hand, the instructions with `wasm-objdump`, and run an export from a host.
- Explain what a **JIT compiler** does to the picture you get from a tracer or a debugger, and what **ahead-of-time** compilation changes.
- Say what kind of evidence a native disassembler can and cannot give you about a managed program, and which tool to reach for instead.

## 18.1 The program is data

Everything in Parts I to III assumed that the file you were looking at contains **machine instructions** that the processor executes. A large share of real programs do not. A Java program is a `.class` file full of bytecode; a Python program may be a `.pyc`; a WebAssembly module is a binary of a stack machine; a .NET program is a PE file whose code is **intermediate language**, not x86. The processor runs a different program, the **runtime** (the JVM, the Python interpreter, a WebAssembly engine, the CLR), and the runtime reads *your* program as data and does what it says.

```text
   native program                                   managed (virtual-machine) program
   --------------                                   ---------------------------------
   +----------------+                               +----------------------+
   | your code      |  x86-64 instructions          | your code            |  bytecode: data
   +-------+--------+                               +----------+-----------+
           | run by the CPU                                    | read and executed by
           v                                                   v
   +----------------+                               +----------------------+
   | kernel         |                               | the runtime (VM)     |  native code: java, python3, node, ...
   +----------------+                               |   interpreter, JIT,  |  garbage collector, class loader
                                                    |   libraries          |
                                                    +----------+-----------+
                                                               | run by the CPU
                                                               v
                                                    +----------------------+
                                                    | kernel               |
                                                    +----------------------+
```

This changes what each tool tells you. `strace` and `ltrace` (Chapter 14) show the *runtime's* behavior: the startup, the garbage collector's threads, the files it reads; your program's logic is inside data the runtime reads. `objdump -d` on the file gives nothing, because there are no machine instructions in it:

<!-- run: file out/Tally.class out/ledger.pyc out/calc.wasm -->
```text
$ file out/Tally.class out/ledger.pyc out/calc.wasm
out/Tally.class: compiled Java class data, version 69.0 (Java SE 25)
out/ledger.pyc:  data
out/calc.wasm:   WebAssembly (wasm) binary module version 0x1 (MVP)
```
<!-- run: objdump -d out/Tally.class 2>&1 -->
```text
$ objdump -d out/Tally.class 2>&1
objdump: out/Tally.class: file format not recognized
```

Note that `file` knows the Java class and the WebAssembly module and does not know the `.pyc` (it says only `data`: its magic number is Python 3.14's, which this `file` does not recognize). Every sample in this chapter is a small program written for it (`samples/`; `make` builds `out/`); the sources are the answer key and the programs of the exercises are given as compiled files only. The toolchain is pinned: OpenJDK 25.0.5 (`javac`, `javap`, `java`), Python 3.14.4, wabt 1.0.36 (`wat2wasm`, `wasm-objdump`), Node 22.22.1 as a WebAssembly host, Ghidra 12.2. Bytecode formats change between versions (§18.4 shows how), so the pinned output is tied to these.

The good news is the other side of the same fact: bytecode is **designed to be read by a program**, so it keeps much more than native code does: names of methods, classes, fields and (often) local variables, exact types, string constants in a table. A managed program is usually easier to understand than an optimised native one.

> **Look it up.** The Java Virtual Machine Specification, chapter 4 (*The `class` File Format*) and chapter 7 (the instruction set); the Python documentation of the `dis` module and of `marshal`; the WebAssembly core specification, *Binary Format* and *Instruction Set*; ECMA-335 (the Common Language Infrastructure) for .NET. Every statement below about a format can be checked in these.

## 18.2 Java: class files and JVM bytecode

A class file is a sequence of big-endian fields: the magic number `0xCAFEBABE`, the version, a **constant pool**, the class's flags and name, its fields, its methods, its attributes. All names and constants are in the pool; everything else refers to them by index. `classdump.py` is a hand-written reader (forty lines of Python, following the specification); it is here to show you the format is that simple:

<!-- run: python3 classdump.py out/Tally.class -->
```text
$ python3 classdump.py out/Tally.class
magic cafebabe   version 69.0   constant pool: 75 entries
pool kinds: Class 9, Fieldref 2, Integer 1, InvokeDynamic 1, MethodHandle 1, Methodref 6, NameAndType 9, String 4, Utf8 42
fields:  CAP I, total I
method   <init>     ()V                    5 bytes of bytecode
method   weight     (I)I                   13 bytes of bytecode
method   label      (I)Ljava/lang/String;  41 bytes of bytecode
method   main       ([Ljava/lang/String;)V 77 bytes of bytecode
```

<!-- expect: python3 classdump.py out/Tally.class | head -1 => version 69.0 -->
<!-- expect: python3 classdump.py out/Tally.class => Class 9 -->
<!-- expect: python3 classdump.py out/Tally.class => Methodref 6 -->
<!-- expect: python3 classdump.py out/Tally.class => String 4 -->
<!-- expect: python3 classdump.py out/Tally.class => Utf8 42 -->
<!-- expect: python3 classdump.py out/Tally.class => 75 entries -->

Version 69.0 is Java SE 25 (45 was JDK 1.1; every release adds one). The pool has 75 entries (the stored count is 76: it is one more than the number of entries); the kinds say what the program uses: nine classes, six method references, four string constants, forty-two UTF-8 strings (names, descriptors, the text). There are four methods; `<init>` is the constructor the compiler added. The sizes are the bytes of bytecode. A method **descriptor** such as `(I)I` or `([Ljava/lang/String;)V` is its type: arguments in parentheses, result after; `I` is `int`, `V` is void, `[` an array, `Lname;` a class.

`javap` is the standard disassembler of the JDK. `-c` disassembles, `-p` includes private members. Here are two of the methods of `Tally`, without any source:

<!-- run: javap -c -p -cp out Tally | sed -n '/static int weight/,/^$/p' -->
```text
$ javap -c -p -cp out Tally | sed -n '/static int weight/,/^$/p'
  static int weight(int);
    Code:
         0: iload_0
         1: ifge          11
         4: iconst_2
         5: iload_0
         6: ineg
         7: imul
         8: goto          12
        11: iload_0
        12: ireturn
```

The JVM is a **stack machine**: instructions take their operands from an operand stack and put results on it, and there are numbered local-variable slots (`iload_0` pushes local 0, here the argument). Read `weight` by following the stack:

```text
   offset  instruction     stack after (top on the right)
   0       iload_0         n
   1       ifge 11         (pops n: if n >= 0 jump to 11)
   4       iconst_2        2
   5       iload_0         2 n
   6       ineg            2 -n
   7       imul            -2n .. i.e. 2 * (-n)
   8       goto 12
   11      iload_0         n          <-- the other branch
   12      ireturn         (returns the top of the stack)
```

It is `n < 0 ? 2 * -n : n`. Compared with native code, three things help you: the types are explicit (`iload` is an int, `aload` a reference: no guessing about "is this a pointer?"), the jump targets are plain offsets, and the **constant pool entries** are named in the comments (`// Method java/lang/Integer.parseInt:(Ljava/lang/String;)I`). Now the `main` method; read the calls first, as in Chapter 8:

<!-- run: ./calls.sh Tally main -->
```text
$ ./calls.sh Tally main
        17: getstatic     #13                 // Field total:I
        22: invokestatic  #19                 // Method java/lang/Integer.parseInt:(Ljava/lang/String;)I
        25: invokestatic  #25                 // Method weight:(I)I
        29: putstatic     #13                 // Field total:I
        32: getstatic     #13                 // Field total:I
        35: sipush        1000
        41: sipush        1000
        44: putstatic     #13                 // Field total:I
        56: getstatic     #29                 // Field java/lang/System.out:Ljava/io/PrintStream;
        59: getstatic     #13                 // Field total:I
        62: getstatic     #13                 // Field total:I
        65: invokestatic  #35                 // Method label:(I)Ljava/lang/String;
        68: invokedynamic #39,  0             // InvokeDynamic #0:makeConcatWithConstants
        73: invokevirtual #43                 // Method java/io/PrintStream.println:(Ljava/lang/String;)V
```

`Integer.parseInt` and `weight` are called for each argument; `total` and `System.out` are static fields; the constant 1000 is pushed twice (a comparison and an assignment: a cap). The last call is `invokedynamic`: it is how a modern `javac` compiles string concatenation (`total + " " + label(total)`): there is no `StringBuilder` in the class file, the runtime links the concatenation at the first execution through a **bootstrap method**. That is the first example of this chapter's warning: **the class file does not contain everything that runs**; some of it is generated by the runtime when the program starts.

Ghidra (12.2) loads class files with a JVM processor and decompiles them, which is faster than reading bytecode when the code is long. Function names get the descriptor appended:

<!-- run: ../../tools/ghidra.sh out/Tally.class functions -->
```text
$ ../../tools/ghidra.sh out/Tally.class functions
ram:00010000     5 <init>_void
ram:00010008    13 weight_int_int
ram:00010018    41 label_int_java.lang.String
ram:00010044    77 main_java.lang.String[]_void
```
<!-- run: ../../tools/ghidra.sh out/Tally.class decompile weight_int_int -->
```text
$ ../../tools/ghidra.sh out/Tally.class decompile weight_int_int
/* Flags:
     ACC_STATIC

   static int weight(int)  */

int weight_int_int(int param1)

{
  if (param1 < 0) {
    param1 = param1 * -2;
  }
  return param1;
}
```

The four sizes (5, 13, 41, 77) are exactly the four bytecode sizes that `classdump.py` printed, and the decompilation is the rule found above. It is not always so clean: bytecode from other compilers, or obfuscated, produces worse output, and you then go back to `javap`. (A *Java* decompiler that works on whole programs and nested classes, such as the ones in the further reading, gives a better result than a generic one; this chapter uses what Ghidra gives, because it is already installed.)

```text
   class file                              what you read it with
   +-------------------------+
   | magic, version          |    xxd, classdump.py, `file`
   | constant pool           |    javap -v   (all names, strings, numbers)
   | flags, this, super      |    javap
   | fields                  |    javap -p
   | methods + Code          |    javap -c   (bytecode)   Ghidra (decompiled)
   | attributes              |    javap -v   (line numbers, source file, bootstrap methods)
   +-------------------------+
```

## 18.3 Python: bytecode and `marshal`

Python's compiler turns a module into a **code object** (bytecode, constants, names, line table) and may save it in a `.pyc` file so it need not recompile. The file is not a program the processor runs; the interpreter loads it and runs it. Its structure: a 16-byte header, then a `marshal` dump of the module's code object. `pycdump.py` reads both without running anything:

<!-- run: xxd -l 16 out/ledger.pyc -->
```text
$ xxd -l 16 out/ledger.pyc
00000000: 2b0e 0d0a 0100 0000 b3f8 39ab 0cf2 279f  +.........9...'.
```
<!-- run: python3 pycdump.py out/ledger.pyc -->
```text
$ python3 pycdump.py out/ledger.pyc
magic  2b0e0d0a (this interpreter here)
flags  1 (hash of the source, not checked)
module code object: 218 bytes of bytecode, names ['__doc__', 'LIMIT', 'parse', 'total', '__name__', 'sys', 'stdin', 'read', 'splitlines', 't', 'f', 'print', 'join']
functions: parse, total
```

The header: `2b0e 0d0a` is the **magic number**, which names the Python version's bytecode (it changes with every feature release, and an interpreter refuses a file with another one); then flags `01 00 00 00` (the file is hash-based, and its validity is not checked, because we built it that way so that it is the same every time; the default stores the source's modification time and size instead); then eight bytes of a hash of the source. `pycdump` then shows the module's names (everything the module defines or uses: `LIMIT`, `parse`, `total`, `sys`, `stdin`, `read`, `splitlines`, `print`, `join`) and the names of its functions. Nothing is stripped: **a `.pyc` keeps every function name, argument name and local name, and the line numbers**. The constants:

<!-- run: python3 pycdump.py out/ledger.pyc --consts -->
```text
$ python3 pycdump.py out/ledger.pyc --consts
<module>: consts ['ledger.py: totals a list of "name amount" lines; amounts over a limit are flagged.', 500, '__main__', None, ',', '-']
parse: consts [None]
total: consts [0]
```

The docstring, the number 500, the string `__main__` (the guard at the bottom of the module), `None`, the separator `,`, and the string `-`. These are the strings, numbers and flag values you would work hard to find in a native binary; here they are a list. The bytecode of one small function, with the standard `dis` module:

<!-- run: python3 pycdump.py out/ledger.pyc --dis parse -->
```text
$ python3 pycdump.py out/ledger.pyc --dis parse
  5           RESUME                   0

  6           LOAD_FAST_BORROW         0 (line)
              LOAD_ATTR                1 (split + NULL|self)
              CALL                     0
              UNPACK_SEQUENCE          2
              STORE_FAST_STORE_FAST   18 (name, amount)

  7           LOAD_FAST_BORROW         1 (name)
              LOAD_GLOBAL              3 (int + NULL)
              LOAD_FAST_BORROW         2 (amount)
              CALL                     1
              BUILD_TUPLE              2
              RETURN_VALUE
```

Each line is: the source line number (blank when it repeats), the instruction, its argument, and in parentheses what the argument means (`1 (name)`: local variable 1 is called `name`). `LOAD_ATTR 1 (split + NULL|self)` loads the method `split` of the first local, `CALL 0` calls it with no arguments, `UNPACK_SEQUENCE 2` unpacks the two-element result into `name, amount`, and the last lines build the tuple `(name, int(amount))` and return it: `parse` is `name, amount = line.split(); return name, int(amount)`. Python bytecode is also a stack machine, and **it changes between versions**: Python 3.14 has instructions (`LOAD_FAST_BORROW`, `STORE_FAST_STORE_FAST`, `LOAD_SMALL_INT`) that Python 3.10 does not, and 3.10's `LOAD_METHOD` is gone. Always disassemble with the interpreter version that matches the magic number, or the output is wrong (or an error). Here that is a one-line check: the magic number of the interpreter, and of the file:

<!-- run: python3 -c 'import importlib.util as u; print(u.MAGIC_NUMBER.hex())' -->
```text
$ python3 -c 'import importlib.util as u; print(u.MAGIC_NUMBER.hex())'
2b0e0d0a
```

<!-- expect: python3 -c 'import importlib.util as u; print(u.MAGIC_NUMBER.hex())' => 2b0e0d0a -->

Two cautions. **Never `import` or run a `.pyc` you do not trust to look at it**: `pycdump.py` only calls `marshal.loads`, which builds the code object without running it (the standard library's documentation warns that `marshal` is not secure against malicious data, so do this in a disposable environment). And a `.pyc` is the *compiled* form: comments, the original layout and the names of intermediate expressions are gone, but nothing is hidden. Tools that turn a `.pyc` back into Python source exist and work only for some versions; with the bytecode and the structure of §18.2 you can read it yourself.

## 18.4 WebAssembly

WebAssembly is a bytecode designed to be small, fast to validate and run in a sandbox, in browsers and elsewhere. A module is the 8 bytes `00 61 73 6d 01 00 00 00` followed by **sections**, each a byte id, a size in LEB128 (a variable-length integer) and content. `wasmdump.py` reads the outline by hand:

<!-- run: python3 wasmdump.py out/calc.wasm -->
```text
$ python3 wasmdump.py out/calc.wasm
magic 0061736d  version 1
section  1 type       at 0x0008,  20 bytes, 4 entries
section  2 import     at 0x001e,  14 bytes, 1 entries
section  3 function   at 0x002e,   4 bytes, 3 entries
section  5 memory     at 0x0034,   3 bytes, 1 entries
section  6 global     at 0x0039,   6 bytes, 1 entries
section  7 export     at 0x0041,  32 bytes, 4 entries
section 10 code       at 0x0063, 103 bytes, 3 entries
section 11 data       at 0x00cc,  14 bytes, 1 entries
```

The sections tell you what the module is before you read a single instruction: the *type* section (four function signatures), the *import* section (one entry: the host must provide it), the *function* section (three functions), a *memory* of one page, one *global*, four *exports* (what the host can call), the *code* (103 bytes, three bodies), and a *data* section (initial bytes for the memory). The imports and exports are the module's whole interface to the outside, a better starting table than most native programs give you:

<!-- run: wasm-objdump -x out/calc.wasm | sed -n '/^Import/,/^Code/p' -->
```text
$ wasm-objdump -x out/calc.wasm | sed -n '/^Import/,/^Code/p'
Import[1]:
 - func[0] sig=0 <env.report> <- env.report
Function[3]:
 - func[1] sig=1 <gcd>
 - func[2] sig=2 <steps>
 - func[3] sig=3 <calls>
Memory[1]:
 - memory[0] pages: initial=1
Global[1]:
 - global[0] i32 mutable=1 - init i32=0
Export[4]:
 - memory[0] -> "memory"
 - func[1] <gcd> -> "gcd"
 - func[2] <steps> -> "steps"
 - func[3] <calls> -> "calls"
Code[3]:
```

Names such as `<gcd>` here come from the export names: a module built without a name section has no others, so a real-world module is mostly `func[17]`. The instructions, for `gcd`:

<!-- run: wasm-objdump -d out/calc.wasm | sed -n '/func\[1\]/,/func\[2\]/p' | sed '$d' -->
```text
$ wasm-objdump -d out/calc.wasm | sed -n '/func\[1\]/,/func\[2\]/p' | sed '$d'
000067 func[1] <gcd>:
 000068: 23 00                      | global.get 0
 00006a: 41 01                      | i32.const 1
 00006c: 6a                         | i32.add
 00006d: 24 00                      | global.set 0
 00006f: 02 40                      | block
 000071: 03 40                      |   loop
 000073: 20 01                      |     local.get 1
 000075: 45                         |     i32.eqz
 000076: 0d 01                      |     br_if 1
 000078: 20 00                      |     local.get 0
 00007a: 20 01                      |     local.get 1
 00007c: 70                         |     i32.rem_u
 00007d: 21 00                      |     local.set 0
 00007f: 20 00                      |     local.get 0
 000081: 20 01                      |     local.get 1
 000083: 21 00                      |     local.set 0
 000085: 21 01                      |     local.set 1
 000087: 0c 00                      |     br 0
 000089: 0b                         |   end
 00008a: 0b                         | end
 00008b: 20 00                      | local.get 0
 00008d: 0b                         | end
```

WebAssembly is a stack machine like the JVM, with **structured control flow**: no jumps to arbitrary addresses, only `block`, `loop`, `if` and branches (`br`, `br_if`) to an enclosing block. Here `br_if 1` leaves the `block` when `b` is zero, `br 0` repeats the `loop`; the body computes `a % b` and swaps `a` and `b`. This is Euclid's algorithm, and the code before it counts the calls in a global. There is no native code to be found: the engine compiles it when the module is loaded. To run an export you need a host; `run_wasm.js` instantiates the module in Node and prints what the imports are called with:

<!-- run: node run_wasm.js out/calc.wasm gcd 48 18 -->
```text
$ node run_wasm.js out/calc.wasm gcd 48 18
6
```
<!-- run: node run_wasm.js out/calc.wasm steps 6 -->
```text
$ node run_wasm.js out/calc.wasm steps 6
import report(6)
import report(3)
import report(10)
import report(5)
import report(16)
import report(8)
import report(4)
import report(2)
8
```

<!-- expect: node run_wasm.js out/calc.wasm gcd 48 18 => 6 -->

`gcd(48, 18)` is 6. `steps(6)` reports 6, 3, 10, 5, 16, 8, 4, 2 through the import (each value of the Collatz sequence before it reaches 1) and returns 8. The data section holds a string, `calc v1`, at address 16 of the memory:

<!-- run: wasm-objdump -s out/calc.wasm | tail -2 -->
```text
$ wasm-objdump -s out/calc.wasm | tail -2
Contents of section Data:
00000ce: 0100 4110 0b08 6361 6c63 2076 3100       ..A...calc v1.
```

Because a WebAssembly module's only effects are through its imports and exports, an **interface census** (Chapter 14) is a table you can read straight from the module: the import is the host's side effect, and the exports are its entry points. What it cannot show is what the host does with the values. A module that imports `fd_write` and `random_get` (WASI) can be listed in one command, and that is often the whole triage.

## 18.5 What runs is not always what is in the file: JIT and AOT

A runtime that only interprets bytecode would be slow. The JVM, V8, the CLR and most modern runtimes therefore include a **just-in-time (JIT) compiler**: they watch which methods run often (the *hot* ones), compile them to machine code in memory, and switch to it. The JVM has two compilers, C1 (fast, little optimisation) and C2 (slow, heavy), and runs a method through the **tiers** 0 (interpreter) to 4 (C2). `Hot.java` calls one small method ten million times. `-XX:+PrintCompilation` prints one line per compilation; `jit.sh` reduces the log to the tiers of `Hot.step` (the times and ids differ from run to run), under three settings:

<!-- run: ./jit.sh -->
```text
$ ./jit.sh
default:             tiers [3 4 ]
-Xint (no JIT):      tiers []
stop at level 1:     tiers [1 ]
```

By default the method is compiled at tier 3 and then tier 4; with `-Xint` (interpreter only) it is never compiled; with `-XX:TieredStopAtLevel=1` only the first compiler runs. The output of the program is the same under all three (exercise 4). What this does to your tools:

* The machine code that runs `step` **did not exist** in any file; it was generated a few milliseconds after the program started, and is thrown away at the end. A debugger on the JVM process, a profiler, or a memory dump contains it; the class file does not.
* A breakpoint in the interpreter's dispatch loop sees every bytecode; a breakpoint at a method's address stops seeing it once the method is compiled and its entry is replaced. Runtimes provide their own debugging interfaces for this reason (the JVM's JDWP and JVMTI; Python's `sys.settrace`).
* Timing is not stable: the first calls are slow, later ones fast, for reasons that have nothing to do with the program's own logic.

**Ahead-of-time (AOT) compilation** does the work before the program runs: a .NET assembly can be compiled to native code at install time (ReadyToRun) or whole (Native AOT); GraalVM's `native-image` compiles a Java program to a native executable; Rust, Go and C do this by default. The result is a *native* file, so Parts I to III apply again, with a difference: it contains the runtime's own code (garbage collector, class metadata, reflection tables) compiled alongside the program's. No AOT tool beyond the JVM's own was installed here (`native-image` and `dotnet` are not available on this machine), so the AOT paragraph above is from documentation, not run.

## 18.6 .NET assemblies and IL (from documentation, not run)

**This section was not tested.** There is no .NET runtime or ILSpy on the machine this book was written on (`dotnet`, `monodis` and `ilspycmd` are all absent), so nothing below was run and no pinned output exists. It is written from the specification and the vendor documentation, and the claims are the ones to check first on your own machine.

A .NET program (a *managed assembly*) is a **PE file** (the format of Chapter 16) whose CLI header, the 15th data directory, points to **metadata** (tables of types, methods, fields, strings) and to method bodies in **CIL** (common intermediate language, also called MSIL or IL), a stack machine like the JVM. A `.exe` or `.dll` that imports only `mscoree.dll` (`_CorExeMain` or `_CorDllMain`) is almost certainly managed; a PE file with a CLI header and `ReadyToRun` data is managed code with a native cache beside it. The metadata is richer than a Java class's: names of types, methods, parameters, and attributes, which is why decompilers (ILSpy, dnSpy, the command-line `ilspycmd`) get back readable C# in most cases. Obfuscators exist to defeat exactly that: renaming, control-flow flattening and string encryption; the cure is the same as for any code, to work from behavior and from the runtime (a debugger that understands managed code, or a dump of the loaded method bodies).

If you have the .NET SDK: `dotnet new console`, `dotnet build`, then open the assembly in a decompiler, and apply to it §18.2's questions: the header (`file` or the PE tools of Chapter 16), the metadata tables, the IL of one method followed on the stack. Check each one against what this section says; it is the check this book could not run.

## 18.7 When a native disassembler is not enough

You can usually tell in a minute. A short table of symptoms:

| what you see | it is probably | read it with |
|---|---|---|
| `file` says `compiled Java class data`, or the first bytes are `CA FE BA BE` | a Java class (or a Mach-O universal binary: check the next bytes) | `javap`, Ghidra's JVM loader |
| a ZIP with `META-INF/MANIFEST.MF` | a jar: classes in a zip | `unzip`, then the above |
| `data`, 16-byte header starting with a 2-byte number then `0d 0a` | a Python `.pyc` | `marshal` and `dis` with the matching version |
| `00 61 73 6d 01 00 00 00` | WebAssembly | `wasm-objdump`, `wasm2wat` |
| a PE file importing `mscoree.dll`; a CLI header | .NET | ILSpy, `ildasm`/`monodis` |
| an ELF or PE with a huge `.rodata`/resource blob and a small loader | an **embedded** script or bytecode (a packed interpreter) | find the interpreter, then the blob's format |
| a native program with `libjvm.so`, `libpython`, `libmono`, `V8` in its imports | native launcher for a managed payload | find the payload in its resources or the files it opens (Chapter 14) |

The layers matter for the report you write: when you document a managed program, say which layer you analysed (the bytecode, the runtime's behavior, or the whole process) and which version of the runtime, because the evidence of one is not evidence of another.

## 18.8 Guided exercises

Build with `make`; the programs are in `out/`. Write your finding for each with the command that shows it before you read [the answers](../../exercises/solutions/README.md).

1. **A rule from bytecode.** `out/Tally.class` is given without source. From `javap -c -p`, write the rule it implements, predict the output for `5 -7 20`, `150`, `600 450` and `-300`, then run them.
2. **A `.pyc`.** `out/ledger.pyc`: list its functions and constants with `pycdump.py`, disassemble `total`, and say what the program reads, what it prints, and whether a line whose amount is *exactly* the limit is flagged.
3. **A WebAssembly module.** From `wasm-objdump -x` and `-d`, describe `out/calc.wasm`: its imports and exports, what `steps` reports through the import, what `calls` counts and what the data segment holds. Check with `run_wasm.js`.
4. **Who compiled `Hot.step`?** Run `jit.sh`. Which tiers appear under each setting? Does the program's output change? What would you see if you attached a debugger to the JVM after a second?

## 18.9 Independent challenge: three locks

Three programs, three formats: `out/Vault.class` (run with `java -cp out Vault CODE`), `out/gate.pyc` (`python3 out/gate.pyc CODE`) and `out/lock.wasm` (`node run_wasm.js out/lock.wasm check NUMBER`). Each prints a result for exactly the right code: `open`, `granted`, and `1`. Find a code for each from the file alone, without reading the sources in `samples/` and without trying codes at random. Write the report in the form of Chapter 14's table: *file, format, evidence, the rule you recovered, the code, confidence*. A hint on method, not on the answers: the three are the same idea (a check that can be run backwards) in a Java, a Python and a WebAssembly dress; for each, find the constants first.

## 18.10 Documentation exercise

1. In the JVM Specification, chapter 4, find the `ClassFile` structure and the value of its magic number; verify it on `Tally.class` with `classdump.py` and `xxd`.
2. Find which Java release major version 69 is, and verify with `file` and with `javap -v`.
3. In chapter 7 of the specification, find the opcode number of `ireturn`, and show it in the bytes of `weight` (`classdump.py --code weight`) and in `javap -c`.
4. In the Python documentation for `dis`, find what changed in the bytecode in the version you have, and in the `marshal` documentation what it warns about.

## 18.11 Summary

- A managed or VM program is **data for a runtime**. Native tools see the runtime; to see the program, use the format's own tools.
- A **Java class** is big-endian: magic, version, constant pool, members; `javap -c` reads the bytecode and Ghidra's JVM loader decompiles it. The JVM is a typed stack machine, and some code (`invokedynamic`) is generated at run time.
- A **`.pyc`** is a 16-byte header and a `marshal`ed code object: nothing is stripped, and the bytecode is tied to the interpreter version (check the magic number).
- **WebAssembly** is sections of an explicit binary format with structured control flow; its imports and exports are its whole interface.
- A **JIT compiler** creates machine code in memory that is in no file; **AOT** compilers give you a native file with the runtime's code compiled in.
- .NET is a PE file with a CLI header and IL (§18.6, written from documentation and **not run**).
- Reports state the layer analysed and the runtime version.

**Carry forward.** Chapter 19 starts the Windows part: the environment in which PE and .NET programs are examined. Chapter 24 reads file formats the way §18.2 and §18.4 read class files and modules, and Chapter 27's difficult samples include a program that carries its own interpreter, where the recognition table of §18.7 is your starting point.

**Not covered or not run.** .NET (no runtime here); Java's `jar` files, `invokedynamic` bootstrap methods in detail, the JVM's verifier; Python's `-OO` and extension modules written in C (those are native, Chapter 4 onward); V8's Ignition bytecode and JavaScript engines; JIT-compiled code inspection (`PrintAssembly` needs the `hsdis` plug-in, which this machine does not have); AOT (`native-image`, ReadyToRun) beyond the paragraph in §18.5.

## 18.12 The commands behind the pinned output

The helpers are `classdump.py` (§18.2), `pycdump.py` (§18.3), `wasmdump.py` and `run_wasm.js` (§18.4), `jit.sh` (§18.5), and the standard tools. `make test` builds everything, runs the solution checker, and re-runs every block of this file against the real files. `README.md` is generated from `README.tmpl.md` (edit the template) by `make readme`.
