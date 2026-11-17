#!/usr/bin/env python3
"""check_case_study.py - check that the three curl builds exist and behave, and that the facts the case-study README states are true.
Run after `make` (it does not build).   python3 -I check_case_study.py [--ghidra]
--ghidra also imports the symbol and the stripped build into a Ghidra project (about two minutes) and checks the function mapping."""
import hashlib, os, re, shutil, socket, subprocess, sys, tempfile, threading, time
import http.server, functools

HERE = os.path.dirname(os.path.abspath(__file__))
os.chdir(HERE)
V = "8.23.0"
TAR = f"src/curl-{V}.tar.gz"
SHA = "e3de77cfa6367083c776a26647fc9f633b538c06c3baa73d931a252ac8f72b49"
BIN = {k: f"out/{k}/src/curl" for k in ("sym", "stripped", "o0")}
bad = 0


def check(ok, what):
    global bad
    print(("pass  " if ok else "FAIL  ") + what)
    bad += not ok


def run(*a, **k):
    return subprocess.run(a, capture_output=True, text=True, timeout=60, **k)


# --- the pinned source
check(os.path.exists(TAR) and hashlib.sha256(open(TAR, "rb").read()).hexdigest() == SHA, f"the tarball curl-{V}.tar.gz has the pinned sha256")
for k, b in BIN.items():
    check(os.path.exists(b), f"{k}: {b} was built")
if bad:
    sys.exit("run `make` first")

# --- every variant is the same curl
VERSION_TEXT = f"curl {V} (x86_64-pc-linux-gnu) libcurl/{V}\nRelease-Date: 2026-10-14\nProtocols: file http ipfs ipns\nFeatures: Largefile threadsafe\n"
for k, b in BIN.items():
    check(run(b, "--version").stdout == VERSION_TEXT, f"{k}: --version prints the pinned four lines")

# --- symbols: what the three builds do and do not carry
nm = {k: run("nm", b) for k, b in BIN.items()}
check("no symbols" in nm["stripped"].stderr + nm["stripped"].stdout, "stripped: nm says there are no symbols")
names = {k: set(l.split()[-1] for l in nm[k].stdout.splitlines() if len(l.split()) == 3) for k in ("sym", "o0")}
FEATURE_FUNCTIONS = ["main", "operate", "parse_args", "getparameter", "tool_write_cb", "tool_read_cb", "tool_progress_cb",
                     "progressbarinit", "tool_version_info", "Curl_http", "multi_runsingle", "curl_multi_perform", "curl_url_set",
                     "curl_easy_perform", "curl_easy_strerror", "curl_version_info", "Curl_xfer_write_resp", "Curl_pretransfer"]
missing = [f for f in FEATURE_FUNCTIONS if f not in names["sym"]]
check(not missing, f"sym: every function the plan names is in the symbol table (missing: {missing})")
check(not ({"serial_transfers", "single_transfer", "easy_perform"} & names["sym"]), "sym (-O2): serial_transfers, single_transfer and easy_perform were inlined away: no symbol")
check({"serial_transfers", "single_transfer", "easy_perform", "create_transfer"} <= names["o0"], "o0 (-O0): the same four functions all exist")
text = {k: int(re.search(r"^\s*(\d+)", run("size", b).stdout.split("\n")[1]).group(1)) for k, b in BIN.items()}
check(text["sym"] == text["stripped"], f"sym and stripped have the same code size ({text['sym']} bytes of text): stripping removes names, not code")
check(text["o0"] > 1.5 * text["sym"], f"o0 has much more code than -O2 ({text['o0']} against {text['sym']} bytes)")
sz = {k: os.path.getsize(b) for k, b in BIN.items()}
check(sz["stripped"] < sz["sym"] / 4, f"stripped is under a quarter of the size of sym ({sz['stripped']} against {sz['sym']} bytes: the difference is the debug information)")

# --- behaviour against a local server, with files created here
tmp = tempfile.mkdtemp()
open(os.path.join(tmp, "hello.txt"), "w").write("hello from the case study\n")
open(os.path.join(tmp, "big.bin"), "wb").write(os.urandom(300000))
handler = functools.partial(http.server.SimpleHTTPRequestHandler, directory=tmp)
handler.log_message = lambda *a, **k: None
class Quiet(http.server.SimpleHTTPRequestHandler):
    def log_message(self, *a): pass
srv = http.server.ThreadingHTTPServer(("127.0.0.1", 0), functools.partial(Quiet, directory=tmp))
port = srv.server_address[1]
threading.Thread(target=srv.serve_forever, daemon=True).start()
for k, b in BIN.items():
    r = run(b, "-s", f"http://127.0.0.1:{port}/hello.txt")
    check(r.stdout == "hello from the case study\n" and r.returncode == 0, f"{k}: fetches a file over HTTP from 127.0.0.1")
    r = run(b, "-s", f"file://{tmp}/hello.txt")
    check(r.stdout == "hello from the case study\n" and r.returncode == 0, f"{k}: fetches a file:// URL")
    s = socket.socket(); s.bind(("127.0.0.1", 0)); dead = s.getsockname()[1]; s.close()
    check(run(b, "-s", f"http://127.0.0.1:{dead}/").returncode == 7, f"{k}: a closed port exits with status 7 (CURLE_COULDNT_CONNECT)")
    check(run(b, "-s", "-f", f"http://127.0.0.1:{port}/nope").returncode == 22, f"{k}: -f and a 404 exit with status 22 (CURLE_HTTP_RETURNED_ERROR)")
    check(run(b, "-s", f"http://127.0.0.1:{port}/nope").returncode == 0, f"{k}: a 404 without -f is exit status 0 (the transfer worked)")
    r = run(b, "--nope")
    check(r.returncode == 2 and "option --nope: is unknown" in r.stderr, f"{k}: an unknown option exits with status 2 and says so")

# --- the request on the wire, and the callbacks (strace, on the symbol build)
r = run("strace", "-s", "200", "-f", "-e", "trace=sendto,recvfrom,write", BIN["sym"], "-s", f"http://127.0.0.1:{port}/hello.txt")
m = re.search(r'sendto\(\d+, "(GET /hello.txt HTTP/1.1\\r\\nHost: 127.0.0.1:\d+\\r\\n)', r.stderr)
check(m is not None, "strace: the request is one sendto whose text begins GET /hello.txt HTTP/1.1 and a Host header")
check(re.search(r"recvfrom\(\d+, \"HTTP/1.0 200 OK", r.stderr) is not None, "strace: the response is read with recvfrom")
check(re.search(r'write\(1, "hello from the case study\\n", 26\)', r.stderr) is not None, "strace: the body reaches standard output through write(1, ..., 26), the write callback's job")

# --- the progress meter
r = run(BIN["sym"], "-o", os.path.join(tmp, "out.bin"), f"http://127.0.0.1:{port}/big.bin")
check("% Total    % Received % Xferd  Average Speed" in r.stderr, "the progress meter header is printed on standard error when the body goes to a file")
check(open(os.path.join(tmp, "out.bin"), "rb").read() == open(os.path.join(tmp, "big.bin"), "rb").read(), "the 300,000-byte file arrived intact")
r = run(BIN["sym"], "-s", "-o", os.path.join(tmp, "out2.bin"), f"http://127.0.0.1:{port}/big.bin")
check(r.stderr == "", "-s turns the progress meter off")
srv.shutdown()
shutil.rmtree(tmp)

# --- optional: Ghidra
if "--ghidra" in sys.argv:
    for name, b in (("curl-sym", BIN["sym"]), ("curl-stripped", BIN["stripped"])):
        run("./gh.sh", "import", b, name)
    lists = {n: {l.split()[0]: l.split()[2] for l in run("./gh.sh", "run", n, "ReListFunctions").stdout.splitlines() if l.strip()}
             for n in ("curl-sym", "curl-stripped")}
    s, t = lists["curl-sym"], lists["curl-stripped"]
    check(set(t) <= set(s), "ghidra: every function Ghidra finds in the stripped build is at an address where the symbol build has one (same code, same addresses)")
    check(len(t) < len(s), f"ghidra: the stripped build's auto-analysis finds fewer functions ({len(t)} against {len(s)})")
    found = {n: [a for a, v in s.items() if v == n] for n in FEATURE_FUNCTIONS}
    for n in ("operate", "parse_args", "getparameter", "tool_version_info", "multi_runsingle", "curl_url_set", "curl_easy_strerror"):
        a = found[n][0]
        check(t.get(a) == "FUN_" + a, f"ghidra: {n} (sym address {a}) is found in the stripped build as FUN_{a}")
    for n in ("main", "Curl_http", "tool_write_cb", "tool_read_cb", "tool_progress_cb"):
        a = found[n][0]
        check(a not in t, f"ghidra: {n} (sym address {a}) is NOT found by the stripped build's auto-analysis (reached only through a pointer)")

print("pass" if not bad else f"{bad} FAILED")
sys.exit(1 if bad else 0)
