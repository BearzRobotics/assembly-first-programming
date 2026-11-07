#!/usr/bin/env python3
"""Build the book as a PDF.

Markdown (chapters/*/README.md, the appendix, the resources page)
  -> HTML (markdown-it-py, pygments for syntax highlighting)
  -> PDF (headless Google Chrome, "print to PDF").

Two passes: the first renders with placeholder page numbers in the table of contents; the page
each chapter starts on is then read back from the PDF (pdftotext) and the second pass fills them in.

Usage (from the repository root):   make pdf        or        python3 -I tools/build_pdf.py
Output: build/assembly-first-programming.pdf   (the build/ directory is not tracked by git)

Needs: python3 with markdown-it-py and pygments, google-chrome, pdftotext (poppler-utils).
"""
import datetime
import glob
import html
import os
import re
import shutil
import subprocess
import sys
import tempfile

from markdown_it import MarkdownIt
from pygments import highlight
from pygments.formatters import HtmlFormatter
from pygments.lexers import TextLexer, get_lexer_by_name
from pygments.util import ClassNotFound

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT_DIR = os.path.join(ROOT, "build")
OUT_PDF = os.path.join(OUT_DIR, "assembly-first-programming.pdf")
OUT_HTML = os.path.join(OUT_DIR, "assembly-first-programming.html")

TITLE = "Assembly-First Programming"
SUBTITLE = "A beginner's introduction to programming through x86-64 Linux assembly"

# Part headings, keyed by the number of the first chapter in the part (from outline.md).
PARTS = {
    1: "Part I — First Contact with the Machine",
    5: "Part II — Learning to Program",
    12: "Part III — Building Abstractions",
    17: "Part IV — Seeing and Fixing What Happens",
    22: "Part V — Beyond Linux",
}

CSS = r"""
@page { size: Letter; margin: 0.8in 0.75in 0.85in 0.75in;
        @bottom-center { content: counter(page); font: 9pt 'Nimbus Sans', 'DejaVu Sans', sans-serif; color: #555; }
        @bottom-left   { content: "Assembly-First Programming"; font: 8pt 'Nimbus Sans', 'DejaVu Sans', sans-serif; color: #888; } }
@page :first { @bottom-center { content: none; } @bottom-left { content: none; } }
* { box-sizing: border-box; }
html { font: 10.4pt/1.42 'Nimbus Roman', 'Liberation Serif', 'DejaVu Serif', serif; color: #1a1a1a; }
h1, h2, h3, h4 { font-family: 'Nimbus Sans', 'Liberation Sans', 'DejaVu Sans', sans-serif; line-height: 1.2; color: #111; }
h1 { font-size: 21pt; margin: 0 0 0.5em; padding-bottom: 0.25em; border-bottom: 2px solid #2b4c7e; }
h2 { font-size: 13.5pt; margin: 1.5em 0 0.4em; color: #2b4c7e; break-after: avoid; }
h3 { font-size: 11.5pt; margin: 1.2em 0 0.3em; break-after: avoid; }
h4 { font-size: 10.5pt; margin: 1em 0 0.2em; break-after: avoid; }
p { margin: 0.5em 0; orphans: 3; widows: 3; }
p:has(+ table), p:has(+ pre), p:has(+ blockquote) { break-after: avoid; }   /* keep a lead-in line with what it introduces */
ul, ol { margin: 0.4em 0 0.5em 0; padding-left: 1.5em; }
li { margin: 0.15em 0; }
a { color: #1d4f9c; text-decoration: none; }
code { font: 0.86em 'DejaVu Sans Mono', 'Liberation Mono', monospace; background: #f1f3f6; padding: 0.04em 0.28em; border-radius: 2px; }
pre { font: 7.7pt/1.32 'DejaVu Sans Mono', 'Liberation Mono', monospace; background: #f6f7f9; border: 1px solid #d9dde3;
      border-left: 3px solid #2b4c7e; border-radius: 2px; padding: 0.55em 0.7em; margin: 0.7em 0;
      white-space: pre; overflow: hidden; break-inside: avoid; }
pre code { font: inherit; background: none; padding: 0; border-radius: 0; }
pre.long { break-inside: auto; }
blockquote { margin: 0.7em 0; padding: 0.4em 0.9em; background: #fbf8ee; border-left: 3px solid #c9a227; font-size: 0.95em; break-inside: avoid; }
blockquote.lookup { background: #eef4fb; border-left-color: #2b4c7e; }
blockquote.lookup > p:first-child strong:first-child { color: #2b4c7e; }
blockquote.cheat { background: #eef7ee; border-left-color: #3b8a4a; }
blockquote.cheat > p:first-child strong:first-child { color: #2f6f3b; }
blockquote p { margin: 0.3em 0; }
blockquote ul { margin: 0.2em 0; }
table { border-collapse: collapse; margin: 0.8em 0; font-size: 0.93em; break-inside: avoid; }
th, td { border: 1px solid #c8ced6; padding: 0.28em 0.6em; vertical-align: top; text-align: left; }
th { background: #e8edf3; font-family: 'Nimbus Sans', 'DejaVu Sans', sans-serif; font-size: 0.92em; }
hr { border: 0; border-top: 1px solid #ccc; margin: 1.2em 0; }
.chapter { break-before: page; }
.part { break-before: page; display: flex; flex-direction: column; justify-content: center; min-height: 8.5in; }
.part h1 { font-size: 30pt; border: 0; color: #2b4c7e; }
.cover { text-align: center; min-height: 8.8in; display: flex; flex-direction: column; justify-content: center; }
.cover h1 { font-size: 36pt; border: 0; margin-bottom: 0.2em; }
.cover .sub { font: 14pt 'Nimbus Sans', 'DejaVu Sans', sans-serif; color: #444; margin: 0.2em 2em 2.2em; }
.cover .meta { font: 10pt 'Nimbus Sans', 'DejaVu Sans', sans-serif; color: #666; line-height: 1.6; }
.cover .draft { display: inline-block; margin: 1.5em auto; border: 1.5px solid #a33; color: #a33; padding: 0.2em 1.2em;
                font: bold 11pt 'Nimbus Sans', 'DejaVu Sans', sans-serif; letter-spacing: 0.12em; }
.toc { break-before: page; }
.toc h1 { border: 0; }
.toc ul { list-style: none; padding: 0; margin: 0; }
.toc li { display: flex; align-items: baseline; margin: 0.28em 0; }
.toc li.part-entry { margin-top: 0.9em; font: bold 10.5pt 'Nimbus Sans', 'DejaVu Sans', sans-serif; color: #2b4c7e; }
.toc li a { color: #1a1a1a; }
.toc .dots { flex: 1; border-bottom: 1px dotted #999; margin: 0 0.4em; transform: translateY(-0.25em); }
.toc .pg { font-variant-numeric: tabular-nums; min-width: 2em; text-align: right; }
.ref { color: #1a1a1a; }
/* Pygments token colors: calm, readable in print */
.hl .c, .hl .c1, .hl .cm { color: #5f7a5f; font-style: italic; }
.hl .k, .hl .kd, .hl .kt { color: #1d4f9c; font-weight: bold; }
.hl .nf, .hl .nl, .hl .nv { color: #7a2a8a; }
.hl .nb, .hl .n { color: #1a1a1a; }
.hl .m, .hl .mi, .hl .mh, .hl .mb, .hl .mo { color: #b0451a; }
.hl .s, .hl .s1, .hl .s2, .hl .sc { color: #2a7a4b; }
.hl .o { color: #444; }
.hl .nc, .hl .nd, .hl .nt { color: #1d4f9c; }
.hl .gp { color: #888; }
.hl .go { color: #333; }
"""


# Extra rules for reading (and COPYING) on screen. A browser copies the text of a <pre> block exactly, spaces and all,
# which a PDF viewer cannot promise (many collapse repeated spaces). Page numbers make no sense on screen.
SCREEN_CSS = r"""
@media screen {
  body { max-width: 58rem; margin: 0 auto; padding: 1.2rem 1.4rem 4rem; }
  html { font-size: 17px; }
  pre { font-size: 13.5px; overflow-x: auto; }
  .cover, .part { min-height: 0; padding: 2.5rem 0; }
  .toc .pg, .toc .dots { display: none; }
  .toc li { display: block; }
}
"""


def slug(s):
    return re.sub(r"[^a-z0-9]+", "-", s.lower()).strip("-")


def make_markdown():
    md = MarkdownIt("commonmark", {"html": False, "typographer": False}).enable("table")
    formatter = HtmlFormatter(nowrap=True, classprefix="")

    def fence(self, tokens, idx, options, env):
        tok = tokens[idx]
        lang = (tok.info or "").strip().split()[0] if tok.info else ""
        try:
            lexer = get_lexer_by_name(lang) if lang else TextLexer()
        except ClassNotFound:
            lexer = TextLexer()
        code = tok.content.rstrip("\n")
        body = highlight(code, lexer, formatter).rstrip("\n")
        cls = "hl long" if code.count("\n") > 38 else "hl"
        return f'<pre class="{cls}"><code>{body}\n</code></pre>\n'

    md.add_render_rule("fence", fence)

    # Links: external ones stay clickable; relative file links (which mean nothing on paper) become plain text.
    def link_open(self, tokens, idx, options, env):
        href = tokens[idx].attrGet("href") or ""
        if href.startswith("http://") or href.startswith("https://"):
            return f'<a href="{html.escape(href)}">'
        return '<span class="ref">'

    def link_close(self, tokens, idx, options, env):
        # find the matching open token to decide what to close
        depth = 0
        for j in range(idx - 1, -1, -1):
            if tokens[j].type == "link_close":
                depth += 1
            elif tokens[j].type == "link_open":
                if depth == 0:
                    href = tokens[j].attrGet("href") or ""
                    return "</a>" if href.startswith("http") else "</span>"
                depth -= 1
        return "</a>"

    md.add_render_rule("link_open", link_open)
    md.add_render_rule("link_close", link_close)
    return md


def classify_blockquotes(h):
    # "Look it up" callouts get their own look.
    h = re.sub(r"<blockquote>\n<p><strong>Look it up", '<blockquote class="lookup">\n<p><strong>Look it up', h)
    h = re.sub(r"<blockquote>\n<p><strong>(Simplified rule|Rules note)", r'<blockquote class="note">\n<p><strong>\1', h)
    h = re.sub(r"<blockquote>\n<p><strong>Cheat sheet", '<blockquote class="cheat">\n<p><strong>Cheat sheet', h)
    return h


def collect_documents(md):
    """Return a list of (kind, number, id, title, html)."""
    docs = []
    for path in sorted(glob.glob(os.path.join(ROOT, "chapters", "*", "README.md"))):
        n = int(os.path.basename(os.path.dirname(path)).split("-")[0])
        text = open(path, encoding="utf-8").read()
        h = classify_blockquotes(md.render(text))
        m = re.search(r"<h1>(.*?)</h1>", h)
        title = html.unescape(re.sub(r"<[^>]+>", "", m.group(1))) if m else f"Chapter {n}"
        docs.append(("chapter", n, f"ch{n:02d}", title, h))
    appendix_files = [(os.path.join("appendices", os.path.basename(f)), "app" + os.path.basename(f)[0])
                      for f in sorted(glob.glob(os.path.join(ROOT, "appendices", "*.md")))]
    for rel, did in appendix_files + [("reference/resources.md", "resources")]:
        path = os.path.join(ROOT, rel)
        if os.path.exists(path):
            text = open(path, encoding="utf-8").read()
            h = classify_blockquotes(md.render(text))
            m = re.search(r"<h1>(.*?)</h1>", h)
            title = html.unescape(re.sub(r"<[^>]+>", "", m.group(1))) if m else rel
            docs.append(("appendix", 0, did, title, h))
    return docs


def versions():
    def first_line(cmd):
        try:
            return subprocess.run(cmd, capture_output=True, text=True, timeout=10).stdout.splitlines()[0]
        except Exception:
            return "?"
    return {
        "llvm": first_line(["llvm-mc", "--version"]).replace("Ubuntu LLVM version ", "").replace("LLVM version ", ""),
        "gdb": first_line(["gdb", "--version"]).split()[-1],
    }


def build_html(docs, page_numbers, screen=False):
    today = datetime.date.today().isoformat()
    chapters = [d for d in docs if d[0] == "chapter"]
    first, last = chapters[0][1], chapters[-1][1]
    v = versions()
    parts = []
    parts.append(f"""<section class="cover">
<h1>{html.escape(TITLE)}</h1>
<div class="sub">{html.escape(SUBTITLE)}</div>
<div><span class="draft">DRAFT</span></div>
<div class="meta">Chapters {first}–{last} of 26 · built {today}<br>
All examples tested with LLVM {html.escape(v['llvm'])} and GDB {html.escape(v['gdb'])} on Ubuntu 26.04 (x86-64)<br>
Source, examples, and solutions: the project repository</div>
</section>""")

    # table of contents
    toc = ['<section class="toc"><h1>Contents</h1><ul>']
    in_appendices = False
    for kind, n, did, title, _ in docs:
        if kind == "chapter" and n in PARTS:
            toc.append(f'<li class="part-entry">{html.escape(PARTS[n])}</li>')
        if kind == "appendix" and not in_appendices:
            in_appendices = True
            toc.append('<li class="part-entry">Appendices and references</li>')
        pg = page_numbers.get(did, "00")
        toc.append(f'<li><a href="#{did}">{html.escape(title)}</a><span class="dots"></span><span class="pg">{pg}</span></li>')
    toc.append("</ul></section>")
    parts.append("\n".join(toc))

    for kind, n, did, title, h in docs:
        if kind == "chapter" and n in PARTS:
            parts.append(f'<section class="part"><h1>{html.escape(PARTS[n])}</h1></section>')
        h = h.replace("<h1>", f'<h1 id="{did}">', 1)
        parts.append(f'<section class="chapter">\n{h}\n</section>')

    return f"""<!doctype html>
<html lang="en"><head><meta charset="utf-8"><title>{html.escape(TITLE)}</title>
<style>{CSS}{SCREEN_CSS if screen else ""}</style></head>
<body>
{chr(10).join(parts)}
</body></html>"""


def chrome_to_pdf(html_path, pdf_path):
    chrome = shutil.which("google-chrome") or shutil.which("chromium") or shutil.which("chromium-browser")
    if not chrome:
        sys.exit("error: google-chrome (or chromium) not found")
    profile = tempfile.mkdtemp(prefix="chrome-profile-")
    try:
        cmd = [chrome, "--headless=new", "--disable-gpu", "--no-sandbox", "--no-pdf-header-footer",
               "--generate-pdf-document-outline", f"--user-data-dir={profile}",
               f"--print-to-pdf={pdf_path}", "file://" + html_path]
        r = subprocess.run(cmd, capture_output=True, text=True, timeout=240)
        if not os.path.exists(pdf_path) or os.path.getsize(pdf_path) < 1000:
            sys.exit("Chrome did not produce a PDF:\n" + r.stderr[-2000:])
    finally:
        shutil.rmtree(profile, ignore_errors=True)


def find_start_pages(pdf_path, docs):
    """Return {doc id: first page} by reading the PDF's text."""
    out = subprocess.run(["pdftotext", "-layout", pdf_path, "-"], capture_output=True, text=True).stdout
    pages = out.split("\f")
    found = {}
    for kind, n, did, title, _ in docs:
        key = re.sub(r"\s+", " ", title).strip()
        for i, ptxt in enumerate(pages, start=1):
            # skip the table of contents pages: the heading must be near the top of a page, not in a list
            head = re.sub(r"\s+", " ", ptxt[:300])
            if key[:40] in head and "Contents" not in head[:60]:
                found[did] = i
                break
    return found


def main():
    os.makedirs(OUT_DIR, exist_ok=True)
    md = make_markdown()
    docs = collect_documents(md)
    html_path = os.path.join(OUT_DIR, "book.html")
    # pass 1: placeholder page numbers
    with open(html_path, "w", encoding="utf-8") as f:
        f.write(build_html(docs, {}))
    chrome_to_pdf(html_path, OUT_PDF)
    pages = find_start_pages(OUT_PDF, docs)
    # pass 2: real page numbers
    with open(html_path, "w", encoding="utf-8") as f:
        f.write(build_html(docs, pages))
    chrome_to_pdf(html_path, OUT_PDF)
    with open(OUT_HTML, "w", encoding="utf-8") as f:
        f.write(build_html(docs, pages, screen=True))
    missing = [d[2] for d in docs if d[2] not in pages]
    n_pages = subprocess.run(["pdfinfo", OUT_PDF], capture_output=True, text=True).stdout
    m = re.search(r"Pages:\s+(\d+)", n_pages)
    print(f"wrote {os.path.relpath(OUT_PDF, ROOT)}  ({m.group(1) if m else '?'} pages, {os.path.getsize(OUT_PDF)//1024} KiB)")
    print(f"wrote {os.path.relpath(OUT_HTML, ROOT)}  ({os.path.getsize(OUT_HTML)//1024} KiB): same book for reading and copying on screen")
    if missing:
        print("warning: could not find the start page of:", ", ".join(missing))


if __name__ == "__main__":
    main()
