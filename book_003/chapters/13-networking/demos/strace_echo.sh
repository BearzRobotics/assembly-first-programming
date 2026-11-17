#!/bin/bash
# The system calls of the blocking echo server, one client, "hello".
. ./demos/lib.sh
strace -o "$T/st" -e trace=socket,setsockopt,bind,listen,accept4,recvfrom,sendto,close $B/echo1 19501 --once >"$T/out" 2>&1 &
for _ in $(seq 500); do grep -q listening "$T/out" && break; sleep 0.02; done
$B/znet tcp 127.0.0.1 19501 hello >/dev/null
wait %1
grep -v exited "$T/st"
