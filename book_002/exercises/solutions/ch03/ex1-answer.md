# Chapter 3, exercise 1: a lying name

```console
$ python3 identify.py out/notes.txt
out/notes.txt
  format:    ELF, 64-bit, little-endian
  machine:   x86-64
  kind:      PIE executable
  linking:   dynamic (interpreter /lib64/ld-linux-x86-64.so.2; needs libc.so.6)
  symbols:   not stripped (.symtab present)
  compiler:  GCC: (Ubuntu 15.2.0-16ubuntu1) 15.2.0
  build-id:  present (20 bytes)
  entropy:   1.5 bits per byte
  packed:    no
```

It is a program (a copy of `hello_pie`). A file manager decides what to do from the *name* (the `.txt` suffix, or the MIME type
guessed from it), so double-clicking would open it in a text editor and show the bytes `\x7fELF...` as garbage. If the file were
marked executable and run from a shell (`./notes.txt`), the kernel looks only at the magic number and would run it, name or not.

The three facts to write down first: **ELF 64-bit x86-64 PIE, dynamically linked**; **not stripped, built by GCC 15.2.0**; and
**not packed (entropy 1.5)**, plus the SHA-256 of the file, which is what ties the notes to this exact file.
