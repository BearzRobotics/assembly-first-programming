#!/usr/bin/env python3
"""compare_header.py - score recovered.h against curl's own headers.

The comparison is by KIND, because that is all a binary can tell you: the number of arguments, and for each argument and for
the result whether it is a pointer, a 32-bit integer (int, unsigned, any enum), a 64-bit integer (long, size_t, curl_off_t),
a byte (char, bool) or floating point. Names, `const` and the exact enum or struct are exactly the things that are lost."""
import os, re, sys

HERE = os.path.dirname(os.path.abspath(__file__))
SRC = os.path.join(HERE, "..", "..", "case-study", "src", "curl-8.23.0")
ENUMS = {"CURLcode", "CURLUcode", "CURLUPart", "followtype", "CURLINFO", "curl_infotype"}


def kind(t):
    t = re.sub(r"\b(const|struct|enum|volatile|CURL_EXTERN|extern|static)\b", " ", t)
    t = " ".join(t.split())
    if "*" in t or "(" in t:
        return "pointer"
    if t in ("size_t", "ssize_t", "curl_off_t", "long", "unsigned long", "long long", "uint64_t", "int64_t"):
        return "64-bit"
    if t in ("bool", "_Bool", "char", "unsigned char", "uint8_t"):
        return "byte"
    if t in ("double", "float"):
        return "float"
    if t in ("void",):
        return "void"
    if t in ("int", "unsigned", "unsigned int", "uint", "uint32_t", "int32_t") or t in ENUMS:
        return "32-bit"
    return "?" + t


def split_params(s):
    out, depth, cur = [], 0, ""
    for ch in s:
        depth += ch == "(" 
        depth -= ch == ")"
        if ch == "," and depth == 0:
            out.append(cur.strip()); cur = ""
        else:
            cur += ch
    if cur.strip():
        out.append(cur.strip())
    return out


def strip_name(p):
    """'const char *part' -> 'const char *'; 'CURLcode error' -> 'CURLcode'; 'int (*f)(int)' stays a pointer."""
    if "(" in p:
        return p
    m = re.match(r"(.*?[\*\s])(\w+)$", p.strip())
    if m and (m.group(1).strip().endswith("*") or len(m.group(1).split()) >= 1 and m.group(1).strip() not in ("unsigned", "const", "struct")):
        return m.group(1).strip()
    return p.strip()


def parse_prototype(text, name):
    text = re.sub(r"/\*.*?\*/", "", text, flags=re.S)          # comments out
    text = re.sub(r"^\s*#.*$", "", text, flags=re.M)             # preprocessor lines out
    for m in re.finditer(r"\b%s\s*\(" % re.escape(name), text):
        head = re.split(r"[;}{]", text[:m.start()])[-1]               # the declaration's own words before the name
        depth, i = 1, m.end()
        while i < len(text) and depth:
            depth += text[i] == "("
            depth -= text[i] == ")"
            i += 1
        if text[i:i + 12].lstrip().startswith(";") and head.strip():
            args = " ".join(text[m.end():i - 1].split())
            params = [strip_name(p) for p in split_params(args) if p.strip() != "void"]
            return kind(head), [kind(p) for p in params]
    return None


real_files = {
    "curl_url_set": "include/curl/urlapi.h", "curl_easy_strerror": "include/curl/curl.h",
    "tool_write_cb": "src/tool_cb_wrt.h", "tool_read_cb": "src/tool_cb_rea.h", "tool_progress_cb": "src/tool_cb_prg.h",
    "Curl_http": "lib/http.h",
}
rec = open(os.path.join(HERE, "recovered.h"), encoding="utf-8").read()
rec = re.sub(r"/\*.*?\*/", "", rec, flags=re.S)
good = 0
print(f"{'function':<20} {'arguments (recovered | real)':<46} {'result':<18} verdict")
for name, f in real_files.items():
    real = parse_prototype(open(os.path.join(SRC, f), encoding="utf-8").read(), name)
    mine = parse_prototype(rec, name)
    ok = real == mine
    good += ok
    print(f"{name:<20} {','.join(mine[1]) if mine else '?':<23}| {','.join(real[1]) if real else '?':<22} {mine[0] if mine else '?':>7}|{real[0] if real else '?':<9}  {'same' if ok else 'DIFFERENT'}")
print(f"{good} of {len(real_files)} recovered prototypes have the same kinds as curl's own")
# the protocol table: 17 slots, compared slot by slot (the ORDER is the evidence a binary gives; the names are not)
def members(struct_text):
    """The struct's members in order: ('fp', result kind, [argument kinds]) or ('data',)."""
    out = []
    for decl in struct_text.split(";"):
        decl = " ".join(decl.split())
        if not decl:
            continue
        m = re.match(r"(.*?)\(\*(\w+)\)\s*\((.*)\)$", decl)
        if m:
            params = [strip_name(p) for p in split_params(m.group(3)) if p.strip() != "void"]
            out.append(("fp", m.group(2), kind(m.group(1)), [kind(p) for p in params]))
        else:
            out.extend(("data", n) for n in re.findall(r"\*?(slot\d+)", decl))
    return out


real_s = open(os.path.join(SRC, "lib", "protocol.h"), encoding="utf-8").read()
body = real_s[real_s.index("struct Curl_protocol {") + len("struct Curl_protocol {"):]
body = re.sub(r"/\*.*?\*/", "", body[:body.index("\n};")], flags=re.S)
real_m = members(body)
rec_s = rec[rec.index("struct protocol_ops {") + len("struct protocol_ops {"):]
rec_m = members(rec_s[:rec_s.index("};")])
print(f"slots: the real struct has {len(real_m)}, recovered.h has {len(rec_m)}")
agree = total = 0
for i, (r, m) in enumerate(zip(real_m, rec_m)):
    if m[0] == "fp":
        total += 1
        same = r[0] == "fp" and r[2:] == m[2:]
        agree += same
        print(f"  slot {i:2}  recovered {m[1]:<22} real {r[1]:<22} {'same kinds' if same else 'DIFFERENT'}")
print(f"{agree} of {total} recovered slots have the same argument and result kinds as the real field in the same position")
