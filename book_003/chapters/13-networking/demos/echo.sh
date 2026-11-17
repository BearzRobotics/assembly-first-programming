#!/bin/bash
# The epoll echo server with three clients: a short text, 4 MiB through a non-blocking client, a port probe.
. ./demos/lib.sh
start "$T/s" $B/znet serve 19502 --max 3
$B/znet tcp 127.0.0.1 19502 hello
$B/znet tcp 127.0.0.1 19502 --bytes 4194304
$B/znet probe 127.0.0.1 19502
wait %1
cat "$T/s"
