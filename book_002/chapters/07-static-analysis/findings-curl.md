# Static findings: the case study's stripped curl (Ghidra addresses; subtract 0x100000 for file addresses)

H1  0x10dda0 is main (244 bytes).
    Evidence: the instruction before the call to __libc_start_main in _start loads this address (findmain.py).
    Confidence: high.   Test in Chapter 8: a breakpoint here is hit once, with argc in edi.

H2  0x11e5b0 prints the --version text (656 bytes).
    Evidence: the only function that refers to the strings "Release-Date:", "Protocols:" and "Features:"; it is called from 0x122550.
    Confidence: high.   Test in Chapter 8: it runs for --version and for nothing else.

H3  0x11de40 is the command-line parser (585 bytes); it calls the 18,785-byte function at 0x119410 for each option.
    Evidence: it calls the function that builds the "is unknown" / "is badly used here" messages (0x11e910) and the one that
    prints "try 'curl --help'" (0x11f6c0); 0x119410 is the largest function in the program.
    Confidence: medium for the parser, low for what 0x119410 does inside.   Test in Chapter 8: arguments seen at 0x119410.

H4  0x122550 is the function that does the work for a whole run (2,357 bytes, 42 distinct direct callees).
    Evidence: the largest direct callee of main; it calls the parser (H3) and the version printer (H2).
    Confidence: medium.   Test: it runs once per curl process.

H5  The program is dynamically linked against the C library only; libcurl is inside it.
    Evidence: 106 imported functions, all from the C library (imports.py), among them socket, connect, getaddrinfo and poll.
    Confidence: high.
