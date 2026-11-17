#!/bin/bash
# labserver.sh COMMAND... - serve ./lab on 127.0.0.1:18087 with Python's http.server, run COMMAND..., then stop the server.
# The port is fixed so that the transcripts in the chapter are the same every time (port 18087 = 0x46a7). If something else
# holds the port, the script says so and does not run the command.
cd "$(dirname "$0")" || exit 2
if (exec 3<>/dev/tcp/127.0.0.1/18087) 2>/dev/null; then echo "labserver.sh: 127.0.0.1:18087 is already in use" >&2; exit 3; fi
python3 -m http.server 18087 --bind 127.0.0.1 --directory lab >/dev/null 2>&1 &
srv=$!
trap 'kill $srv 2>/dev/null; wait $srv 2>/dev/null' EXIT
for i in $(seq 1 50); do (exec 3<>/dev/tcp/127.0.0.1/18087) 2>/dev/null && break; sleep 0.1; done
"$@"
