#!/bin/bash
# demos.sh NAME - the commands behind the chapter's pinned output, one function per demonstration.
# The heart of each is an strace, ltrace, gdb or Ghidra command; the rest trims the output to the lines the
# text talks about (grep, sed) or makes it repeatable (norm.py).
cd "$(dirname "$0")" || exit 2
CASE=../../case-study/out
CURL=$CASE/stripped/src/curl      # curl 8.23.0 without names (what you meet in the field)
SYM=$CASE/sym/src/curl            # the same code with names (the answer key)
export PORT=${PORT:-18313}
mkdir -p out/demo

# a configuration file for unknown2; $1 is the peer port
conf() { printf 'log=out/demo/tool.log\npeer=%s\n' "${1:-1}" > out/demo/tool.conf; rm -f out/demo/tool.log; }
# the loader's own noise in a trace
quiet() { grep -v -F -e ld.so.cache -e libc.so -e 'read(3, "\177ELF' -e 'execve('; }
# a shorter line: drop strace's decoded error text, keep the error name
short() { sed -E 's/ \((Connection refused|Operation now in progress|No such file or directory)\)$//'; }
# run a command with the local web server up (127.0.0.1:$PORT); the command sees $PORT
served() { ./with-server.sh bash -c "$1"; }

# ---- 13.2 system calls: the boundary of one small tool
unknown_strace() {
  conf 18399
  TOOL_CONF=out/demo/tool.conf \
    strace -e trace=openat,read,write,connect,nanosleep ./out/unknown2 2>&1 >/dev/null | quiet | short
}
unknown_strace_noconf() {
  TOOL_CONF=/nonexistent strace -e trace=openat,write ./out/unknown2 2>&1 | quiet
}
# ---- 13.3 library calls
unknown_ltrace() {
  conf 18399
  TOOL_CONF=out/demo/tool.conf \
    ltrace -e getenv+fopen+fgets+uname+fprintf+connect+nanosleep ./out/unknown2 2>&1 | ./norm.py
}
imports() { nm -D --undefined-only out/unknown2 | sed 's/^ *//'; }
needed() { readelf -d out/unknown2 | grep NEEDED | sed 's/.*Shared library: //'; }
# ---- 13.4 static programs and the syscall instruction
rawsys_strace() { strace ./out/rawsys 2>&1 >/dev/null | ./norm.py | grep -v '^execve'; }
rawsys_dis() {
  objdump -d -M intel --no-show-raw-insn out/rawsys | sed -n '/<_start>:/,$p' \
    | grep -E 'mov +(eax|edi|esi|edx),|syscall' | sed -E 's/^ +[0-9a-f]+:\t//' | head -16
}
rawsys_ghidra() { ./syscalls.sh out/rawsys; }
# the two Ghidra analyses of the static program take about a minute each: run once, reuse
static_sites() {
  [ out/demo/static.sites -nt out/rawsys_static_libc ] \
    || ./syscalls.sh out/rawsys_static_libc > out/demo/static.sites
}
static_callers_() {
  [ out/demo/static.callers -nt out/rawsys_static_libc ] \
    || ./callers.sh out/rawsys_static_libc __syscall_cancel > out/demo/static.callers
}
static_ghidra() {
  static_sites
  tail -1 out/demo/static.sites
  echo "most common calls:"
  awk '$3 != "?" && NF == 4 {print $4}' out/demo/static.sites | sort | uniq -c | sort -k1,1nr -k2 | head -6
}
static_callers() { static_callers_; cat out/demo/static.callers; }
# ---- 13.5 errno
errno_gdb() {
  gdb -batch -ex 'catch syscall open' -ex run -ex c -ex 'p $rax' -ex 'p/x $rax' ./out/rawsys 2>&1 \
    | grep -E '^(\$|Catchpoint 1 \(returned)' | sed -E 's/0x[0-9a-f]+ in //'
}
# ---- 13.6 descriptors as state
fdwalk_real() { ./out/fdwalk; }
fdwalk_trace() { strace -f -o out/demo/fdwalk.trace ./out/fdwalk >/dev/null; }
fdwalk_rebuilt() { fdwalk_trace && python3 fdtable.py out/demo/fdwalk.trace; }
fdwalk_steps() { fdwalk_trace && python3 fdtable.py out/demo/fdwalk.trace --steps | sed -n '/^dup(3)/,/^$/p'; }
# ---- 13.7 sockets
fetch_strace() {
  served 'strace -e trace=network -s 40 ./out/fetchsample $PORT /hello.txt 2>&1 >/dev/null' | grep -v '^execve'
}
curl_strace() {
  served "strace -e trace=socket,connect,sendto,recvfrom -s 24 $CURL -s http://127.0.0.1:\$PORT/hello.txt \
    2>&1 >/dev/null" | grep -v -e '^execve' -e EAGAIN | ./norm.py | short \
    | sed -E 's/htons\(4[0-9]{4}\)/htons(EPHEMERAL)/'
}
curl_nscd() {
  served "strace -k -e trace=connect -o out/demo/nscd.log $SYM -s http://127.0.0.1:\$PORT/hello.txt >/dev/null"
  sed -n '1,13p' out/demo/nscd.log | short \
    | sed -E 's#^ > .*/([^/(]+)\(([^)]*)\) \[0x[0-9a-f]+\]#   \1  \2#'
}
proxy_log() {
  served "python3 recproxy.py 18314 \$PORT out/demo/proxy.log >/dev/null & sleep 0.5; \
    $CURL -s http://127.0.0.1:18314/hello.txt >/dev/null; wait"
  cut -c1-110 out/demo/proxy.log
}
pcap_http() {
  proxy_log >/dev/null
  python3 mkpcap.py out/demo/proxy.log out/demo/curl.pcap "$PORT"
  tshark -r - -Y http -T fields -e frame.number -e http.request.method -e http.request.uri \
    -e http.response.code < out/demo/curl.pcap | tr '\t' ' '
}
# ---- 13.8 processes and signals
spawn() {
  strace -f -e trace=clone,clone3,execve,wait4,kill -o out/demo/spawn.trace ./out/spawner >/dev/null
  ./norm.py --tidy < out/demo/spawn.trace | grep -v 'execve("./out/spawner' | sed -E 's/\) {2,}= /) = /'
}
# ---- 13.9 memory
memory_strace() {
  # from the heap set-up (the last brk(NULL) before the big mapping) to the end
  strace -e trace=brk,mmap,munmap ./out/memuser 2>&1 >/dev/null \
    | awk '/^brk\(NULL\)/{buf=$0 "\n"; next} /^brk/{buf=buf $0 "\n"; next}
         /1052672/{if (!on) printf "%s", buf; on=1} on' | ./norm.py
}
memory_ltrace() { ltrace -e malloc+free+mmap+munmap ./out/memuser 2>&1 >/dev/null | ./norm.py; }
# ---- 13.10 /proc
procinfo() { ./procinfo.sh; }
# ---- 13.11 an interface census
census_unknown() {
  conf 18399
  TOOL_CONF=out/demo/tool.conf strace -f -o out/demo/u.trace ./out/unknown2
  python3 census.py out/demo/u.trace
}
census_curl() {
  served "env -i HOME=/nonexistent-home strace -f -o out/demo/curl.trace $CURL -s \
    http://127.0.0.1:\$PORT/hello.txt >/dev/null && python3 census.py out/demo/curl.trace" \
    | sed -E 's#/home/[^/ ]+#/home/USER#'
}
# ---- 13.12 from a trace back to the program
curl_exit() { served "$CURL -s http://127.0.0.1:1/; echo \"exit status \$?\""; }
curl_exit_strace() {
  served "strace -e trace=connect,getsockopt,exit_group $CURL -s http://127.0.0.1:1/ 2>&1 \
    | grep -E 'AF_INET|SO_ERROR|exit'" | short
}
# the return addresses of the request's sendto, in the stripped build
offsets() {
  served "strace -k -e trace=sendto -o out/demo/k.log $CURL -s http://127.0.0.1:\$PORT/hello.txt >/dev/null"
  grep 'curl() \[' out/demo/k.log | sed -E 's/.*curl\(\) \[(0x[0-9a-f]+)\]/\1/'
}
curl_k_stripped() { offsets | head -6 | sed 's/^/curl() [/; s/$/]/'; }
curl_names() { python3 mapoffset.py $SYM $(offsets | head -6); }
curl_gdb() {
  served "gdb -batch -ex 'break tool_write_cb' -ex 'run -s http://127.0.0.1:\$PORT/hello.txt' -ex bt $SYM 2>&1 \
    | grep -E '^#' | sed -E 's/^#([0-9]+) +(0x[0-9a-f]+ in )?([A-Za-z_0-9]+) .*/#\1 \3/' | head -8"
}

"$@"
