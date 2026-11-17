# Chapter 2, exercise 6: record two samples

`record-sample.sh hello-secret` and `record-sample.sh hello-vault` give different `sha256` and `size` lines (the files are different programs); the `type` line is the same for both (`ELF 64-bit LSB executable, x86-64, version 1 (SYSV)`).

After `cp hello-secret copy; printf x >> copy`, the **size** is one byte larger and the **sha256** is completely different (every bit of a hash depends on every byte of the file), while `type` still says the same thing. So the hash and the size are the fields that tell you it is not the original; the `type` line could not. `check_ch02.py` verifies this.
