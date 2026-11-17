#!/bin/bash
# plugtrace.sh NAME NUMBER: the dlopen and dlsym calls of plughost, with the addresses (which change from run to run) replaced
ltrace -e dlopen+dlsym ./out/plughost "$@" 2>&1 | sed -E 's/= 0x[0-9a-f]+/= <address>/; s/dlsym\(0x[0-9a-f]+/dlsym(<handle>/'
