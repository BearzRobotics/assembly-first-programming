# check_docs.py - the documentation must agree with the program. Fails if the man page or README drift from the code.
#   * the man page is valid roff (groff -ww reports nothing) and has the sections man-pages(7) asks for
#   * every key in the program's menu is documented as a menu key in the man page
#   * every key of the save format (read from the program's own key_table) appears in the man page
#   * the exit statuses the program really uses are documented
# Usage: python3 -I docs/check_docs.py          (run from the project directory; needs ch17-invariants/character built)
import re, subprocess, sys
fail = 0
def check(ok, what, extra=""):
    global fail
    print(("pass  " if ok else "FAIL  ") + what + ("" if ok else "\n" + extra)); fail += 0 if ok else 1

PAGE = "docs/ose-character.1"
r = subprocess.run(["groff", "-man", "-ww", "-z", PAGE], capture_output=True, text=True)
check(r.returncode == 0 and r.stderr.strip() == "", "the man page is valid roff (groff -ww is silent)", r.stderr)
text = subprocess.run(["man", "-l", PAGE], capture_output=True, text=True, env={"MANWIDTH": "100", "PATH": "/usr/bin:/bin", "LC_ALL": "C", "MANPAGER": "cat"}).stdout
text = re.sub(r".\x08", "", text)
sections = re.findall(r"^([A-Z][A-Z ]+)$", text, re.M)
check(all(s in sections for s in ["NAME", "SYNOPSIS", "DESCRIPTION", "FILES", "EXIT STATUS", "EXAMPLES", "BUGS", "SEE ALSO"]),
      "the page has NAME, SYNOPSIS, DESCRIPTION, FILES, EXIT STATUS, EXAMPLES, BUGS, SEE ALSO", str(sections))

menu = subprocess.run(["./ch17-invariants/character"], input="q\n", capture_output=True, text=True).stdout
keys = re.findall(r"^([0-9a-z])\) ", menu, re.M)
missing = [k for k in keys if not re.search(r"^\s+" + re.escape(k) + r"(\s{2,}\S|\s*$)", text, re.M)]   # a short tag shares its line with the text
check(len(keys) == 14 and not missing, f"all {len(keys)} menu keys of the program ({' '.join(keys)}) are documented under MENU", f"undocumented: {missing}")

persist = open("ch16-persistence/persist.inc").read()
save_keys = re.findall(r'^k_\w+: \.asciz "(\w+)"', persist, re.M)
missing = [k for k in save_keys if not re.search(r"\b" + k + r"\b", text)]
check(len(save_keys) == 12 and not missing, "all 12 save-file keys (read from persist.inc) appear in the man page", f"missing: {missing}")

src = open("ch17-invariants/character.asm").read() + open("ch17-invariants/debugcheck.inc").read()
statuses = set(re.findall(r"mov\s+edi,\s*(\d+)\s*(?:#.*)?\n\s*syscall", src)) | set(re.findall(r"mov\s+edi,\s*(\d+)\s*(?:#[^\n]*)?\n\s*(?:syscall|jmp)", src))
exit_text = text.split("EXIT STATUS")[1].split("DIAGNOSTICS")[0]
documented = set(re.findall(r"^\s+(\d+)(?:\s{2,}\S|\s*$)", exit_text, re.M))
check({"1", "70"} <= set(statuses) and documented == {"0", "1", "70"}, f"the exit statuses 0, 1, and 70 are documented (the program uses: {sorted(statuses)})", f"{statuses} vs {documented}")
readme = open("README.md").read()
check(all(d in readme for d in ["ch16-persistence", "ch17-invariants", "man -l docs/ose-character.1"]), "the README names the latest stages and how to read the manual page")
sys.exit(1 if fail else 0)
