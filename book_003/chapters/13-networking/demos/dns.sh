#!/bin/bash
# Our resolver against our server, against dig, against a silent server, and against no server at all.
. ./demos/lib.sh
start "$T/d1" $B/dnsd 19530
start "$T/d2" $B/dnsd 19531 --silent
for name in example.test mail.example.test nope.test; do
  $B/znet dns 127.0.0.1:19530 $name 2>&1
done
dig +short @127.0.0.1 -p 19530 example.test
$B/znet dns 127.0.0.1:19531 example.test 2>&1
$B/znet dns 127.0.0.1:19599 example.test 2>&1
