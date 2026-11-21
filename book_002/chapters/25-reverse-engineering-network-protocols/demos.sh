#!/bin/bash
# demos.sh NAME - the commands behind the chapter's pinned output, one function per demonstration.
cd "$(dirname "$0")" || exit 2
R=../14-system-and-library-interfaces
CURL=../../case-study/out/stripped/src/curl      # curl 8.23.0 without names
mkdir -p out/demo

# a session through the proxy, with the client's own output first
capture() { ./kvsession.sh ./out/kvd ./out/kvc out/demo/cap1.log "set color blue" "get color" "list"; }
capture_raw() { capture >/dev/null; cut -c1-100 out/demo/cap1.log; }
capture_hex() { capture >/dev/null; python3 hexlog.py out/demo/cap1.log; }
capture_decoded() { capture >/dev/null; python3 kvp.py decode out/demo/cap1.log; }
capture_trailer() { capture >/dev/null; python3 trailer.py out/demo/cap1.log; }
# a "capture" for tshark: reconstructed from the log (see Chapter 14), port 18402 is the proxy
capture_tshark() {
  capture >/dev/null
  python3 $R/mkpcap.py out/demo/cap1.log out/demo/cap1.pcap 18402
  tshark -r - -Y 'tcp.len > 0' -T fields -e frame.number -e tcp.srcport -e tcp.dstport -e tcp.len < out/demo/cap1.pcap | tr '\t' ' '
}
capture_tshark_payload() {
  capture >/dev/null
  python3 $R/mkpcap.py out/demo/cap1.log out/demo/cap1.pcap 18402
  tshark -r - -Y 'frame.number == 4' -T fields -e tcp.payload < out/demo/cap1.pcap
}
# wait until a server started in the background says it is ready (a fixed sleep is a race on a loaded machine)
ready() { for i in $(seq 1 200); do grep -q ready "$1" 2>/dev/null && return; sleep 0.05; done; }
# the system calls of the TCP client and of the UDP client, with a server up
tcp_strace() {
  ./out/kvd 18401 > out/demo/s.out & sp=$!
  ready out/demo/s.out
  strace -e trace=socket,connect,write,read ./out/kvc 18401 "get color" 2>&1 >/dev/null | grep -v -e '^read(3, "\\177ELF' -e 'libc.so' -e ld.so -e '^write(1'
  wait $sp
}
udp_strace() {
  ./out/kvd 18401 > out/demo/s.out & sp=$!
  ready out/demo/s.out
  strace -e trace=socket,sendto,recvfrom ./out/kvc udp 18401 2>&1 | grep -v -e '^read' -e 'libc.so' -e ld.so
  kill $sp; wait $sp 2>/dev/null
}
# curl's HTTP through the same proxy
http_log() {
  mkdir -p out/srvroot; echo "hello from the server" > out/srvroot/hello.txt
  python3 $R/miniserver.py 18403 out/srvroot >/dev/null 2>&1 & sp=$!
  for i in $(seq 1 100); do (exec 3<>/dev/tcp/127.0.0.1/18403) 2>/dev/null && break; sleep 0.05; done
  python3 $R/recproxy.py 18402 18403 out/demo/http.log > out/demo/p.out & pp=$!
  ready out/demo/p.out
  $CURL -s http://127.0.0.1:18402/hello.txt > /dev/null
  wait $pp; kill $sp; wait $sp 2>/dev/null
  cat out/demo/http.log
}
"$@"
