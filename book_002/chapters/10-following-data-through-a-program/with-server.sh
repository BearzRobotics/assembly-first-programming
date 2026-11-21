#!/bin/bash
# with-server.sh COMMAND...  - start the lab's HTTP server (127.0.0.1:18097, serving /tmp/book2-ch9), run COMMAND, stop the server.
# The server's own report (the request line and headers it received) is printed after COMMAND's output, prefixed with "server: ".
set -e
HERE=$(cd "$(dirname "$0")" && pwd)
mkdir -p /tmp/book2-ch9
echo "hello from the case study" > /tmp/book2-ch9/hello.txt
log=$(mktemp)
python3 -I "$HERE/httpd.py" 18097 /tmp/book2-ch9 > "$log" 2>&1 &
srv=$!
trap 'kill $srv 2>/dev/null; wait $srv 2>/dev/null || true; rm -f "$log"' EXIT
for i in $(seq 50); do (exec 3<>/dev/tcp/127.0.0.1/18097) 2>/dev/null && break; sleep 0.1; done
"$@"
sleep 0.3
sed 's/^/server: /' "$log"
