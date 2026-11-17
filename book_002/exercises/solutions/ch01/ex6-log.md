# Investigation log: hello-secret

Sample:        hello-secret   sha256: (record with `sha256sum hello-secret`)   size: record with `stat -c %s`
Question:      what does hello-secret do, and what input makes it behave differently?
Environment:   Ubuntu 26.04, gcc 15.2.0 build, gdb/ltrace/strace as installed; the sample was run on the host (own build, harmless).

## Entries (one per experiment; newest last)

### 1. `./hello-secret` and `./hello-secret guess`
Observation:   usage line (status 2); "The door stays shut." (status 1)
Hypothesis:    there is an input that makes it print something else and exit 0
Prediction:    some string in the file is the special input
Test:          `strings -n 6 hello-secret`
Result:        CONFIRMED that a candidate exists: `open-sesame` is in the file

### 2. `strings -n 6 hello-secret | grep -E 'usage|open|door'`
Observation:   usage line, `open-sesame`, two door messages
Hypothesis:    `open-sesame` is passed to a comparison function
Prediction:    `ltrace` shows a call with both the argument and `open-sesame`
Test:          `ltrace ./hello-secret guess`
Result:        CONFIRMED: `strcmp("guess", "open-sesame") = -8`

### 3. `ltrace -e strcmp ./hello-secret open-sesame`
Observation:   `strcmp("open-sesame", "open-sesame") = 0`, then "The door opens.", status 0
Hypothesis:    exactly that input opens the door
Prediction:    status 0 and the message "The door opens."
Test:          `./hello-secret open-sesame; echo $?`
Result:        CONFIRMED

### 4. `strace -e trace=write ./hello-secret guess`
Observation:   one write of 21 bytes to fd 1
Hypothesis:    the program uses no files or sockets of its own
Prediction:    `strace -e trace=openat` shows only loader files; no socket/connect
Test:          `strace ./hello-secret guess 2>&1 | grep -c -E 'socket|connect'`
Result:        CONFIRMED (0), for this input

## Findings (only what the entries support)
- the passphrase is `open-sesame` (entries 2, 3)
- outcomes: 2 usage, 1 shut, 0 opens (entries 1, 3)
- it makes one write and no network calls on the shut path (entry 4)

## Open questions and what I did not test
- whether any other input opens the door (the code I read says only an exact match does; I did not try others)
- behaviour with very long arguments; with standard output closed
