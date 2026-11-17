# Investigation log: hello-vault

Sample:        hello-vault (built from samples/hello_vault.c with the chapter's Makefile)
Question:      what does hello-vault do with its argument, and what is the passphrase?
Environment:   Ubuntu 26.04, own harmless build run on the host.

## Entries

### 1. `./hello-vault guess`, `ltrace ./hello-vault guess`
Observation:   "The vault stays shut." (status 1); ltrace shows `strlen("guess") = 5` and `puts(...)`, and no `strcmp`
Hypothesis:    the first thing the program checks is the *length* of the argument
Prediction:    arguments of other lengths show the same path; one particular length behaves differently
Test:          `ltrace ./hello-vault aaaaaaaaaa` (10 bytes): the trace should continue past `strlen`
Result:        CONFIRMED in the sense that the 10-byte input still prints "stays shut" but `objdump` shows `cmp QWORD PTR [rbp-0x10],0xa`: the length must be 10

### 2. `objdump -d -M intel --disassemble=main hello-vault`
Observation:   after the length check there is a loop over the bytes: it loads `argv[1][i]`, does `xor eax,0x2a`, compares with a byte at `0x402008 + i`, and exits "stays shut" on the first mismatch
Hypothesis:    the program stores the passphrase XOR 0x2a at 0x402008, 10 bytes
Prediction:    `nm hello-vault` shows a symbol at 0x402008, and `objdump -s -j .rodata` shows 10 bytes there
Test:          `nm hello-vault | grep 402008` and `objdump -s -j .rodata hello-vault`
Result:        CONFIRMED: symbol `locked`, bytes `46 4b 44 5e 4f 58 44 07 1e 18`

### 3. decode the bytes
Observation:   each stored byte equals the input byte XOR 0x2a, so input byte = stored byte XOR 0x2a
Test:          `python3 -c "print(bytes(b^0x2a for b in bytes.fromhex('464b445e4f5844071e18')))"`
Result:        `lantern-42`

### 4. confirm
Test:          `./hello-vault lantern-42; echo $?`
Result:        CONFIRMED: "The vault opens." and status 0

## Findings
- the argument must be exactly 10 bytes, each byte XOR 0x2a equal to the stored table (entries 1, 2)
- the passphrase is `lantern-42` (entries 3, 4); `strings` could not show it because it is stored transformed

## Open questions and what I did not test
- whether there is a second table or a path I did not read (I read the whole `main`; there is one loop)
- how it behaves with non-ASCII bytes in the argument
