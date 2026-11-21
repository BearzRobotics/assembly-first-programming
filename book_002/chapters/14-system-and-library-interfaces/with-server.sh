#!/bin/bash
# with-server.sh COMMAND... - run COMMAND with a local web server up on 127.0.0.1:$PORT (default 18313) serving out/srvroot/.
# The server is miniserver.py (see its header for why it is not `python3 -m http.server`); it is stopped when COMMAND ends.
# Exit status: COMMAND's.
cd "$(dirname "$0")"
PORT=${PORT:-18313}
mkdir -p out/srvroot
[ -f out/srvroot/hello.txt ] || echo "hello from the server" > out/srvroot/hello.txt
python3 miniserver.py "$PORT" out/srvroot >/dev/null 2>&1 &
srv=$!
trap 'kill $srv 2>/dev/null; wait $srv 2>/dev/null' EXIT
for i in $(seq 1 50); do (exec 3<>/dev/tcp/127.0.0.1/$PORT) 2>/dev/null && break; sleep 0.1; done
export PORT
"$@"
