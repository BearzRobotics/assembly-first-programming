#!/bin/bash
# check_workbench.sh - report which tools of the Book 2 workbench are installed, with their versions.
# Exit status 0 if every REQUIRED tool is present, 1 otherwise. Optional tools never change the status.
# Ghidra is found through GHIDRA_INSTALL_DIR, or ~/ghidra*, or /stuff/tools/ghidra* (the author's machine).
missing=0

ver() {                       # ver COMMAND... : first line of its version output
  "$@" 2>&1 | grep -m1 .
}

tool() {                      # tool required|optional NAME [VERSION COMMAND...]
  local kind=$1 name=$2; shift 2
  if command -v "$name" >/dev/null 2>&1; then
    local v=""
    [ $# -gt 0 ] && v=$(ver "$@")
    printf '  ok       %-10s %s\n' "$name" "$v"
  elif [ "$kind" = required ]; then
    printf '  MISSING  %-10s (required)\n' "$name"; missing=1
  else
    printf '  missing  %-10s (optional)\n' "$name"
  fi
}

echo "Command-line tools (required)"
tool required gdb      gdb --version
tool required objdump  objdump --version
tool required readelf  readelf --version
tool required nm       nm --version
tool required strings  strings --version
tool required file     file --version
tool required strace   strace --version
tool required ltrace   ltrace --version
tool required xxd      xxd --version
tool required gcc      gcc --version
tool required make     make --version
tool required python3  python3 --version

echo "Ghidra (required)"
g=""
for c in "$GHIDRA_INSTALL_DIR" "$HOME"/ghidra* /stuff/tools/ghidra*; do
  [ -f "$c/Ghidra/application.properties" ] && { g=$c; break; }
done
if [ -n "$g" ]; then
  gv=$(sed -n 's/^application.version=//p' "$g/Ghidra/application.properties")
  jmin=$(sed -n 's/^application.java.min=//p' "$g/Ghidra/application.properties")
  printf '  ok       %-10s %s (%s), needs JDK %s or later\n' ghidra "$gv" "$g" "$jmin"
  jv=$(javac -version 2>&1 | sed -n 's/^javac \([0-9]*\).*/\1/p')
  if [ -n "$jv" ] && [ "$jv" -ge "$jmin" ]; then
    printf '  ok       %-10s javac %s\n' jdk "$jv"
  else
    printf '  MISSING  %-10s a JDK %s or later (javac reports: %s)\n' jdk "$jmin" "${jv:-none}"; missing=1
  fi
else
  printf '  MISSING  %-10s (set GHIDRA_INSTALL_DIR, or unpack it under ~/ghidra*)\n' ghidra; missing=1
fi

echo "Optional tools (later chapters)"
tool optional tshark   tshark --version
tool optional tcpdump  tcpdump --version
tool optional binwalk  binwalk --help
tool optional upx      upx --version
tool optional patchelf patchelf --version
tool optional qemu-img qemu-img --version
tool optional sqlite3  sqlite3 --version
tool optional wine     wine --version
tool optional clang    clang --version

exit $missing
