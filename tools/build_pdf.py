#!/usr/bin/env python3
"""Build the book as a PDF, one plain-text file, one Markdown file, and one HTML file.

Markdown (book_00N/chapters/*/README.md, the appendices, the resources page)
  -> PDF   (ReportLab, pure Python; no browser. Syntax colors from pygments. The table of contents
            page numbers come from ReportLab's own multi-pass build; the PDF gets bookmarks.)
  -> TXT   (rendered from the one-file Markdown, wrapped at 80 columns; code lines longer than that continue behind a ">")
  -> MD    (every source file concatenated in book order, headings pushed down under Part headings)
  -> HTML  (markdown-it-py + pygments; one self-contained page for reading and copying on screen)

Usage (from the repository root):
    make book1   |  make book2  |  make book3  |  make books        (the same, through the Makefile)
    python3 -I tools/build_pdf.py [--book 1|2|3|all]               (default: all)
Output: build/<book-slug>.{pdf,txt,md,html}   (build/ is not tracked by git); a book with no chapters yet is skipped.

Needs: python3 with reportlab, markdown-it-py and pygments; pdftotext and pdfinfo (poppler-utils).
"""
import textwrap
import datetime
import glob
import html
import os
import re
import subprocess
import sys

from markdown_it import MarkdownIt
from pygments import highlight
from pygments.formatters import HtmlFormatter
from pygments.lexers import TextLexer, get_lexer_by_name
from pygments.util import ClassNotFound

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT_DIR = os.path.join(ROOT, "build")

# The books of the series. Book 1 lives at the top level of the repository; Books 2 and 3 live in their own directories.
# "shared" lists documents from other books' trees that are appended to the appendices (the Linux/WSL setup applies to all three).
SHARED_SETUP = "book_001/appendices/A-linux-wsl-setup.md"
BOOKS = {
    1: dict(slug="assembly-first-programming", title="Assembly-First Programming",
            subtitle="A beginner's introduction to programming through x86-64 Linux assembly",
            root=os.path.join(ROOT, "book_001"), outline="outlines/book_001.md", total=31, shared=[],
            extra=["../reference/resources.md"],
            cover="All examples tested with LLVM {llvm} and GDB {gdb} on Ubuntu 26.04 (x86-64)",
            parts={1: "Part I — First Contact with the Machine", 5: "Part II — Learning to Program",
                   12: "Part III — Building Abstractions", 22: "Part IV — Seeing and Fixing What Happens",
                   27: "Part V — Beyond Linux"}),
    2: dict(slug="reverse-engineering", title="Reverse Engineering",
            subtitle="Understanding Programs from the Inside Out (Book 2 of the Assembly-First series)",
            root=os.path.join(ROOT, "book_002"), outline="outlines/book_002.md", total=36, shared=[SHARED_SETUP],
            extra=[],
            cover="Linux examples tested with GDB {gdb} on Ubuntu 26.04 (x86-64); Ghidra {ghidra}",
            parts={1: "Part I — First Contact", 7: "Part II — Understanding Program Behavior",
                   14: "Part III — Executable Formats and Runtime Behavior", 18: "Part IV — Native Windows Investigation",
                   23: "Part V — Files, Protocols, and Firmware", 27: "Part VI — Clean-Room Reverse Engineering",
                   32: "Part VII — Practical Capstone Projects"}),
    3: dict(slug="systems-programming", title="Systems Programming",
            subtitle="Building the Software Beneath the Software (Book 3 of the Assembly-First series)",
            root=os.path.join(ROOT, "book_003"), outline="outlines/book_003.md", total=36, shared=[SHARED_SETUP],
            extra=[],
            cover="Examples tested with Zig {zig} and GDB {gdb} on Ubuntu 26.04 (x86-64)",
            parts={1: "Part I — The Systems Programming Environment", 5: "Part II — Processes, Memory, and Execution",
                   10: "Part III — Operating-System Components", 16: "Part IV — Boot, Hardware, and Bare Metal",
                   21: "Part V — Building System Software", 26: "Part VI — Security, Reliability, and Performance",
                   31: "Part VII — Practical Capstone Projects"}),
}
CUR = None  # the book being built (set by select_book)


def select_book(n):
    """Point the module-level names the builders use at book number n."""
    global CUR, TITLE, SUBTITLE, PARTS, BOOK_ROOT, OUT_PDF, OUT_HTML, OUT_TXT, OUT_MD
    CUR = BOOKS[n]
    TITLE, SUBTITLE, PARTS, BOOK_ROOT = CUR["title"], CUR["subtitle"], CUR["parts"], CUR["root"]
    base = os.path.join(OUT_DIR, CUR["slug"])
    OUT_PDF, OUT_HTML, OUT_TXT, OUT_MD = base + ".pdf", base + ".html", base + ".txt", base + ".md"


select_book(1)

def read_md(path):
    """Read a Markdown file, dropping the test markers (<!-- ... --> comments) used by tools/check_prose.py.
    Code blocks are left alone, so an HTML comment shown as an example survives."""
    t = open(path, encoding="utf-8").read()
    parts = re.split(r"(?ms)(^```.*?^```[ \t]*$)", t)
    for k in range(0, len(parts), 2):
        parts[k] = re.sub(r"(?m)^[ \t]*<!--.*?-->[ \t]*\n", "", parts[k])
        parts[k] = re.sub(r"<!--.*?-->", "", parts[k])
    return "".join(parts)


# (The part headings of each book are in BOOKS above, keyed by the number of the first chapter of the part.)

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
    """Return a list of (kind, number, id, title, html, path) for the selected book."""
    docs = []
    for path in sorted(glob.glob(os.path.join(BOOK_ROOT, "chapters", "*", "README.md"))):
        n = int(os.path.basename(os.path.dirname(path)).split("-")[0])
        text = read_md(path)
        h = classify_blockquotes(md.render(text))
        m = re.search(r"<h1>(.*?)</h1>", h)
        title = html.unescape(re.sub(r"<[^>]+>", "", m.group(1))) if m else f"Chapter {n}"
        docs.append(("chapter", n, f"ch{n:02d}", title, h, path))
    if not docs:
        return docs
    # appendices: the shared ones (from Book 1's tree), then this book's own, then the extras (the resources page)
    files = [os.path.join(ROOT, rel) for rel in CUR["shared"]]
    own = sorted(glob.glob(os.path.join(BOOK_ROOT, "appendices", "*.md")))
    files += [f for f in own if f not in files]
    files += [os.path.join(BOOK_ROOT, rel) for rel in CUR["extra"]]
    for path in files:
        if not os.path.exists(path):
            continue
        base = os.path.basename(path)
        did = "resources" if base == "resources.md" else "app" + base[0]
        text = read_md(path)
        h = classify_blockquotes(md.render(text))
        m = re.search(r"<h1>(.*?)</h1>", h)
        title = html.unescape(re.sub(r"<[^>]+>", "", m.group(1))) if m else base
        docs.append(("appendix", 0, did, title, h, path))
    return docs


def ghidra_version():
    """The version of the Ghidra installation, if one can be found (GHIDRA_INSTALL_DIR, or a directory named ghidra* next to the repository's tools)."""
    cands = [os.environ.get("GHIDRA_INSTALL_DIR", "")] + sorted(glob.glob("/stuff/tools/ghidra*")) + sorted(glob.glob(os.path.expanduser("~/ghidra*")))
    for c in cands:
        props = os.path.join(c, "Ghidra", "application.properties")
        if c and os.path.exists(props):
            m = re.search(r"application.version=(\S+)", open(props).read())
            if m:
                return m.group(1)
    return "(not installed when this was built)"


def versions():
    def first_line(cmd):
        try:
            return subprocess.run(cmd, capture_output=True, text=True, timeout=10).stdout.splitlines()[0]
        except Exception:
            return "?"
    return {
        "llvm": first_line(["llvm-mc", "--version"]).replace("Ubuntu LLVM version ", "").replace("LLVM version ", ""),
        "gdb": first_line(["gdb", "--version"]).split()[-1],
        "zig": first_line(["zig", "version"]),
        "ghidra": ghidra_version(),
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
<div class="meta">Chapters {first}–{last} of {CUR["total"]} · built {today}<br>
{html.escape(CUR['cover'].format(**v))}<br>
Source, examples, and solutions: the project repository</div>
</section>""")

    # table of contents
    toc = ['<section class="toc"><h1>Contents</h1><ul>']
    in_appendices = False
    for kind, n, did, title, _, _p in docs:
        if kind == "chapter" and n in PARTS:
            toc.append(f'<li class="part-entry">{html.escape(PARTS[n])}</li>')
        if kind == "appendix" and not in_appendices:
            in_appendices = True
            toc.append('<li class="part-entry">Appendices and references</li>')
        pg = page_numbers.get(did, "00")
        toc.append(f'<li><a href="#{did}">{html.escape(title)}</a><span class="dots"></span><span class="pg">{pg}</span></li>')
    toc.append("</ul></section>")
    parts.append("\n".join(toc))

    for kind, n, did, title, h, _p in docs:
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


# ---------------------------------------------------------------------------------------------------------------
# PDF (ReportLab)
# ---------------------------------------------------------------------------------------------------------------
from markdown_it.tree import SyntaxTreeNode
from pygments.token import Comment, Keyword, Name, Number, Operator, String, Generic
from reportlab.lib import colors
from reportlab.lib.enums import TA_CENTER
from reportlab.lib.pagesizes import letter
from reportlab.lib.styles import ParagraphStyle
from reportlab.lib.units import inch
from reportlab.pdfbase import pdfmetrics
from reportlab.pdfbase.ttfonts import TTFont
from reportlab.platypus import (BaseDocTemplate, CondPageBreak, Frame, KeepTogether, ListFlowable, ListItem, PageBreak,
                                PageTemplate, Paragraph, Spacer, Table, TableStyle, XPreformatted)
from reportlab.platypus.flowables import HRFlowable
from reportlab.platypus.tableofcontents import TableOfContents

BLUE = "#2b4c7e"
LINK = "#1d4f9c"
FONT_DIRS = ["/usr/share/fonts/truetype/liberation", "/usr/share/fonts/truetype/dejavu"]


def _find_font(name):
    for d in FONT_DIRS:
        p = os.path.join(d, name)
        if os.path.exists(p):
            return p
    sys.exit(f"error: font {name} not found (install fonts-liberation and fonts-dejavu-core)")


def _family(name, regular, bold, italic, bolditalic):
    files = dict(zip(("r", "b", "i", "bi"), (regular, bold, italic, bolditalic)))
    for key, f in files.items():
        pdfmetrics.registerFont(TTFont(f"{name}-{key}", _find_font(f)))
    pdfmetrics.registerFontFamily(name, normal=f"{name}-r", bold=f"{name}-b", italic=f"{name}-i", boldItalic=f"{name}-bi")
    return pdfmetrics.getFont(f"{name}-r").face.charToGlyph


def register_fonts():
    cm = {}
    cm["Serif"] = _family("Serif", "LiberationSerif-Regular.ttf", "LiberationSerif-Bold.ttf", "LiberationSerif-Italic.ttf", "LiberationSerif-BoldItalic.ttf")
    cm["Sans"] = _family("Sans", "LiberationSans-Regular.ttf", "LiberationSans-Bold.ttf", "LiberationSans-Italic.ttf", "LiberationSans-BoldItalic.ttf")
    cm["Mono"] = _family("Mono", "DejaVuSansMono.ttf", "DejaVuSansMono-Bold.ttf", "DejaVuSansMono-Oblique.ttf", "DejaVuSansMono-BoldOblique.ttf")
    # fallback for characters the main fonts lack (arrows, box drawing, math symbols, ...)
    cm["FB"] = _family("FB", "DejaVuSans.ttf", "DejaVuSans-Bold.ttf", "DejaVuSans-Oblique.ttf", "DejaVuSans-BoldOblique.ttf")
    return cm


CMAPS = register_fonts()


def esc(text, font="Serif"):
    """XML-escape text for ReportLab markup, switching to a fallback font for glyphs `font` lacks."""
    cmap = CMAPS[font]
    out, in_fb = [], False
    for ch in text:
        missing = ord(ch) > 0x7F and ord(ch) not in cmap and ch not in " "
        if missing != in_fb:
            out.append('<font name="FB-r">' if missing else "</font>")
            in_fb = missing
        out.append({"&": "&amp;", "<": "&lt;", ">": "&gt;"}.get(ch, ch))
    if in_fb:
        out.append("</font>")
    return "".join(out)


def ps(name, **kw):
    base = dict(fontName="Serif-r", fontSize=10.4, leading=14.6, textColor=colors.HexColor("#1a1a1a"))
    base.update(kw)
    return ParagraphStyle(name, **base)


ST = {
    "p": ps("p", spaceBefore=3, spaceAfter=4),
    "li": ps("li", spaceBefore=1.5, spaceAfter=1.5),
    "bq": ps("bq", fontSize=9.9, leading=13.6, spaceBefore=1, spaceAfter=3),
    "cell": ps("cell", fontSize=9.6, leading=12.4),
    "th": ps("th", fontName="Sans-b", fontSize=9.1, leading=12),
    "h1": ps("h1", fontName="Sans-b", fontSize=21, leading=25, textColor=colors.HexColor("#111111"), spaceAfter=10),
    "h2": ps("h2", fontName="Sans-b", fontSize=13.5, leading=16.5, textColor=colors.HexColor(BLUE), spaceBefore=17, spaceAfter=5),
    "h3": ps("h3", fontName="Sans-b", fontSize=11.5, leading=14.5, textColor=colors.HexColor("#111111"), spaceBefore=13, spaceAfter=4),
    "h4": ps("h4", fontName="Sans-b", fontSize=10.5, leading=13, textColor=colors.HexColor("#111111"), spaceBefore=10, spaceAfter=3),
    "part": ps("part", fontName="Sans-b", fontSize=30, leading=36, textColor=colors.HexColor(BLUE)),
    "title": ps("title", fontName="Sans-b", fontSize=36, leading=42, alignment=TA_CENTER, textColor=colors.HexColor("#111111")),
    "sub": ps("sub", fontName="Sans-r", fontSize=14, leading=19, alignment=TA_CENTER, textColor=colors.HexColor("#444444")),
    "meta": ps("meta", fontName="Sans-r", fontSize=10, leading=16, alignment=TA_CENTER, textColor=colors.HexColor("#666666")),
    "draft": ps("draft", fontName="Sans-b", fontSize=11, leading=14, alignment=TA_CENTER, textColor=colors.HexColor("#aa3333")),
    "tocpart": ps("tocpart", fontName="Sans-b", fontSize=10.5, leading=14, textColor=colors.HexColor(BLUE), spaceBefore=9, spaceAfter=1),
    "tocch": ps("tocch", fontSize=10.4, leading=14, leftIndent=12, spaceBefore=1.5),
}


def inline(node, fs=10.4, font="Serif"):
    """Inline markdown nodes -> ReportLab mini-HTML."""
    out = []
    for c in node.children:
        t = c.type
        if t == "text":
            out.append(esc(c.content, font))
        elif t == "code_inline":
            txt = re.sub(r" {2,}", lambda m: " " * len(m.group()), c.content)
            out.append(f'<font name="Mono-r" size="{fs * 0.87:.2f}" backColor="#f1f3f6">{esc(txt, "Mono")}</font>')
        elif t == "strong":
            out.append("<b>" + inline(c, fs, font) + "</b>")
        elif t == "em":
            out.append("<i>" + inline(c, fs, font) + "</i>")
        elif t == "link":
            href = c.attrs.get("href", "")
            inner = inline(c, fs, font)
            if href.startswith(("http://", "https://")):
                out.append(f'<a href="{html.escape(href)}" color="{LINK}">{inner}</a>')
            else:
                out.append(inner)
        elif t in ("softbreak",):
            out.append(" ")
        elif t == "hardbreak":
            out.append("<br/>")
        elif t == "image":
            out.append(esc(c.content, font))
        elif c.children:
            out.append(inline(c, fs, font))
        else:
            out.append(esc(c.content, font))
    return "".join(out)


def plain(node):
    if node.type in ("text", "code_inline"):
        return node.content
    if node.type in ("softbreak", "hardbreak"):
        return " "
    return "".join(plain(c) for c in node.children)


# Pygments token colors (same calm palette as the HTML build)
def token_style(ttype):
    if ttype in Comment:
        return "#5f7a5f", False, True
    if ttype in Keyword:
        return LINK, True, False
    if ttype in (Name.Function, Name.Label, Name.Variable) or ttype in Name.Variable:
        return "#7a2a8a", False, False
    if ttype in (Name.Class, Name.Decorator, Name.Tag):
        return LINK, False, False
    if ttype in Number:
        return "#b0451a", False, False
    if ttype in String:
        return "#2a7a4b", False, False
    if ttype in Operator:
        return "#444444", False, False
    if ttype in Generic.Prompt:
        return "#888888", False, False
    return None, False, False


def code_markup(code, lang):
    try:
        lexer = get_lexer_by_name(lang) if lang else TextLexer()
    except ClassNotFound:
        lexer = TextLexer()
    out = []
    for ttype, val in lexer.get_tokens(code):
        if not val:
            continue
        piece = esc(val, "Mono")
        if val.strip() == "":
            out.append(piece)
            continue
        col, bold, ital = token_style(ttype)
        if bold:
            piece = f"<b>{piece}</b>"
        if ital:
            piece = f"<i>{piece}</i>"
        if col:
            piece = f'<font color="{col}">{piece}</font>'
        out.append(piece)
    return "".join(out).rstrip("\n")


class Heading(Paragraph):
    """A heading that tells the document template where it is (for bookmarks and the contents page)."""
    def __init__(self, text, style, level, key, title, toc=False, parent_title=None):
        super().__init__(text, style)
        self.level, self.key, self.title, self.toc, self.parent_title = level, key, title, toc, parent_title


_counter = [0]


def _key():
    _counter[0] += 1
    return f"h{_counter[0]}"


CODE_W = letter[0] - 1.5 * inch


def code_block(node):
    code = node.content.rstrip("\n").expandtabs(8)
    lines = code.split("\n")
    longest = max((len(l) for l in lines), default=1)
    size = 7.7
    avail = CODE_W - 2 * 6 - 4
    if longest * 0.602 * size > avail:
        size = max(5.6, avail / (longest * 0.602))
    style = ps("code", fontName="Mono-r", fontSize=size, leading=size * 1.34, backColor=colors.HexColor("#f6f7f9"),
               borderColor=colors.HexColor("#d9dde3"), borderWidth=0.6, borderPadding=(5, 6, 5, 6),
               leftIndent=6, rightIndent=6, spaceBefore=9, spaceAfter=9)
    info = (node.info or "").strip().split()
    flow = XPreformatted(code_markup(code, info[0] if info else ""), style)
    return flow if len(lines) > 38 else KeepTogether([flow])


def table_flow(node):
    rows = []   # list of (is_header, [cell nodes])
    for part in node.children:
        for tr in part.children:
            rows.append((part.type == "thead", [c for c in tr.children]))
    ncol = max(len(r) for _, r in rows)
    data, maxlen, longest = [], [4] * ncol, [4] * ncol
    for head, cells in rows:
        row = []
        for j in range(ncol):
            if j < len(cells):
                inl = cells[j].children[0] if cells[j].children else None
                txt = plain(inl) if inl is not None else ""
                markup = inline(inl, 9.6) if inl is not None else ""
                maxlen[j] = max(maxlen[j], len(txt))
                longest[j] = max([longest[j]] + [len(w) for w in txt.split()])
                row.append(Paragraph(markup, ST["th"] if head else ST["cell"]))
            else:
                row.append("")
        data.append(row)
    cw = 5.0
    pad = 11.0
    want = [min(m, 70) * cw + pad for m in maxlen]
    low = [min(l, 28) * 5.9 + pad + 2 for l in longest]
    want = [max(a, b) for a, b in zip(low, want)]    # a column is never narrower than its longest word
    W = CODE_W
    if sum(want) <= W:
        widths = want
    elif sum(low) >= W:
        widths = [x * W / sum(low) for x in low]
    else:
        k = (W - sum(low)) / (sum(want) - sum(low))
        widths = [l + (w - l) * k for l, w in zip(low, want)]
    t = Table(data, colWidths=widths, repeatRows=1 if rows[0][0] else 0, hAlign="LEFT")
    sty = [("GRID", (0, 0), (-1, -1), 0.5, colors.HexColor("#c8ced6")), ("VALIGN", (0, 0), (-1, -1), "TOP"),
           ("LEFTPADDING", (0, 0), (-1, -1), 5), ("RIGHTPADDING", (0, 0), (-1, -1), 5),
           ("TOPPADDING", (0, 0), (-1, -1), 3), ("BOTTOMPADDING", (0, 0), (-1, -1), 3)]
    if rows[0][0]:
        sty.append(("BACKGROUND", (0, 0), (-1, 0), colors.HexColor("#e8edf3")))
    t.setStyle(TableStyle(sty))
    return [Spacer(1, 4), t, Spacer(1, 6)]


def callout_colors(node):
    first = node.children[0] if node.children else None
    lead = plain(first)[:20] if first is not None else ""
    if lead.startswith("Look it up"):
        return "#eef4fb", BLUE
    if lead.startswith("Cheat sheet"):
        return "#eef7ee", "#3b8a4a"
    return "#fbf8ee", "#c9a227"


def blocks(node, ctx="p"):
    """Block-level children of `node` -> list of flowables."""
    flows = []
    kids = node.children
    for i, c in enumerate(kids):
        nxt = kids[i + 1].type if i + 1 < len(kids) else ""
        t = c.type
        if t == "paragraph":
            st = ST[ctx]
            if nxt in ("fence", "code_block", "table", "blockquote"):
                st = ParagraphStyle("kn", parent=st)
            flows.append(Paragraph(inline(c.children[0], st.fontSize), st))
        elif t == "heading":
            level = int(c.tag[1])
            text = plain(c.children[0])
            flows.append(CondPageBreak(1.4 * inch))   # never leave a heading alone at the bottom of a page
            flows.append(Heading(inline(c.children[0], ST[f"h{min(level, 4)}"].fontSize), ST[f"h{min(level, 4)}"],
                                 level, _key(), text))
        elif t in ("bullet_list", "ordered_list"):
            items = [ListItem(blocks(li, "li") or [Spacer(1, 1)], leftIndent=16) for li in c.children]
            if t == "bullet_list":
                flows.append(ListFlowable(items, bulletType="bullet", start="•", bulletFontName="Serif-r",
                                          bulletFontSize=9, leftIndent=16, bulletOffsetY=-0.5))
            else:
                start = int(c.attrs.get("start", 1)) if c.attrs else 1
                flows.append(ListFlowable(items, bulletType="1", start=start, bulletFormat="%s.", bulletFontName="Serif-r",
                                          bulletFontSize=9.6, leftIndent=18))
        elif t == "blockquote":
            inner = blocks(c, "bq")
            bg, bar = callout_colors(c)
            tbl = Table([[f] for f in inner] or [[""]], colWidths=[CODE_W - 4])
            tbl.setStyle(TableStyle([("BACKGROUND", (0, 0), (-1, -1), colors.HexColor(bg)),
                                     ("LINEBEFORE", (0, 0), (0, -1), 2.6, colors.HexColor(bar)),
                                     ("LEFTPADDING", (0, 0), (-1, -1), 9), ("RIGHTPADDING", (0, 0), (-1, -1), 8),
                                     ("TOPPADDING", (0, 0), (-1, -1), 0), ("BOTTOMPADDING", (0, 0), (-1, -1), 0),
                                     ("TOPPADDING", (0, 0), (-1, 0), 5), ("BOTTOMPADDING", (0, -1), (-1, -1), 5)]))
            flows += [Spacer(1, 4), tbl, Spacer(1, 5)]
        elif t in ("fence", "code_block"):
            flows.append(code_block(c))
        elif t == "table":
            flows += table_flow(c)
        elif t == "hr":
            flows.append(HRFlowable(width="100%", thickness=0.6, color=colors.HexColor("#cccccc"), spaceBefore=8, spaceAfter=8))
        else:
            txt = c.content or plain(c)
            if txt.strip():
                flows.append(Paragraph(esc(txt), ST[ctx]))
    return flows


class BookDoc(BaseDocTemplate):
    def __init__(self, path):
        super().__init__(path, pagesize=letter, leftMargin=0.75 * inch, rightMargin=0.75 * inch,
                         topMargin=0.8 * inch, bottomMargin=0.85 * inch, title=TITLE, author="", subject=SUBTITLE)
        frame = Frame(self.leftMargin, self.bottomMargin, self.width, self.height, id="f", leftPadding=0, rightPadding=0,
                      topPadding=0, bottomPadding=0)
        self.addPageTemplates([PageTemplate(id="p", frames=[frame], onPage=self.footer)])

    @staticmethod
    def footer(canv, doc):
        if doc.page == 1:
            return
        canv.saveState()
        canv.setFillColor(colors.HexColor("#555555"))
        canv.setFont("Sans-r", 9)
        canv.drawCentredString(letter[0] / 2, 0.5 * inch, str(doc.page))
        canv.setFillColor(colors.HexColor("#888888"))
        canv.setFont("Sans-r", 8)
        canv.drawString(0.75 * inch, 0.5 * inch, TITLE)
        canv.restoreState()

    def afterFlowable(self, fl):
        if not isinstance(fl, Heading):
            return
        self.canv.bookmarkPage(fl.key)
        if fl.parent_title:
            pk = fl.key + "p"
            self.canv.bookmarkPage(pk)
            self.canv.addOutlineEntry(fl.parent_title, pk, 0, closed=False)
            self.notify("TOCEntry", (0, fl.parent_title, self.page, pk))
        self.canv.addOutlineEntry(fl.title, fl.key, fl.level, closed=fl.level >= 2)
        if fl.toc:
            self.notify("TOCEntry", (fl.level, fl.title, self.page, fl.key))


def story_for(docs):
    today = datetime.date.today().isoformat()
    chapters = [d for d in docs if d[0] == "chapter"]
    v = versions()
    s = [Spacer(1, 2.3 * inch), Paragraph(esc(TITLE, "Sans"), ST["title"]), Spacer(1, 8),
         Paragraph(esc(SUBTITLE, "Sans"), ST["sub"]), Spacer(1, 22), Paragraph("DRAFT", ST["draft"]), Spacer(1, 22),
         Paragraph(f"Chapters {chapters[0][1]}–{chapters[-1][1]} of {CUR['total']} · built {today}<br/>"
                   f"{esc(CUR['cover'].format(**v))}<br/>"
                   "Source, examples, and solutions: the project repository", ST["meta"]), PageBreak()]
    toc = TableOfContents(dotsMinLevel=0)
    toc.levelStyles = [ST["tocpart"], ST["tocch"]]
    s += [Paragraph("Contents", ST["h1"]), toc]
    in_app = False
    for kind, n, did, title, _, path in docs:
        parent = None
        if kind == "chapter" and n in PARTS:
            s += [PageBreak(), Spacer(1, 3.2 * inch), Heading(esc(PARTS[n], "Sans"), ST["part"], 0, _key(), PARTS[n], toc=True)]
        if kind == "appendix" and not in_app:
            in_app, parent = True, "Appendices and references"
        node = SyntaxTreeNode(MarkdownIt("commonmark", {"html": False}).enable("table").parse(read_md(path)))
        fl = blocks(node)
        first = True
        for f in fl:
            if first and isinstance(f, Heading) and f.level == 1:
                f.level, f.toc, f.parent_title = 1, True, parent
                f.key = did
                first = False
            elif isinstance(f, Heading):
                f.level = min(f.level, 5)
        s += [PageBreak()] + fl
    return s


def build_pdf(docs):
    story = story_for(docs)
    doc = BookDoc(OUT_PDF)
    doc.multiBuild(story)


# ---------------------------------------------------------------------------------------------------------------
# Plain text and Markdown
# ---------------------------------------------------------------------------------------------------------------
TXT_WIDTH = 80


def _inline_text(tok):
    """Flatten an inline token to plain text: links keep their address when it is a web address."""
    out, stack = [], []
    for c in tok.children or []:
        if c.type == "link_open":
            stack.append(c.attrGet("href") or "")
        elif c.type == "link_close":
            href = stack.pop()
            if href.startswith("http"):
                out.append(f" <{href}>")
        elif c.type == "softbreak":
            out.append(" ")
        elif c.type == "hardbreak":
            out.append("\n")
        elif c.type in ("image", "code_inline", "text"):
            out.append(c.content)
    return "".join(out)


def _wrap(text, width, first, rest):
    """Wrap one paragraph; explicit line breaks inside it are kept."""
    res = []
    for part in text.split("\n"):
        res += textwrap.wrap(part, width, initial_indent=first if not res else rest, subsequent_indent=rest,
                             break_long_words=False, break_on_hyphens=False) or [first.rstrip() if not res else ""]
    return res


def _break_points(line):
    """Positions of spaces outside string literals, with the bracket depth there."""
    pts, depth, q, i = [], 0, None, 0
    while i < len(line):
        c = line[i]
        if q:
            if c == "\\":
                i += 1
            elif c == q:
                q = None
        elif c in "\"'" and not (c == "'" and i > 0 and line[i - 1].isalnum()):
            q = c
        elif c in "([{":
            depth += 1
        elif c in ")]}":
            depth -= 1
        elif c == " " and i > 0 and line[i - 1] != " ":
            pts.append((i, depth))
        i += 1
    return pts


def _fit_code_line(line, width):
    """Break one over-long code line at sensible places (spaces outside strings, outermost bracket level first,
    comments at word boundaries). A line that cannot be broken well (aligned columns, a diagram) is kept whole."""
    ind = len(line) - len(line.lstrip(" "))
    body = line[ind:]
    m = re.match(r"(//+!?|#|;|--)\s", body)
    if not m and (re.search(r"\S {2,}\S", body) or re.search(r"[│─┌┐└┘├┤┬┴┼|+^<>]{2,}|-{3,}|={3,}", body)):
        return [line]
    if m:                                             # a comment line: keep the marker on each line
        return _wrap(body[m.end():], width - ind - len(m.group(1)) - 1, line[:ind] + m.group(1) + " ",
                     line[:ind] + m.group(1) + " ")
    out, cont = [], " " * (ind + 4)
    while len(line) > width:
        pts = [(i, d) for i, d in _break_points(line) if i <= width and i > len(line) - len(line.lstrip(" "))]
        if not pts:
            break
        best = min(d for _, d in pts)
        i = max(i for i, d in pts if d == best) if best == min(d for _, d in pts) else pts[-1][0]
        if i < ind + 12:                              # too early to be a useful break: use the rightmost one
            i = pts[-1][0]
        out.append(line[:i])
        line = cont + line[i + 1:]
    return out + [line]


def _code(content, indent, width):
    res = []
    for line in content.rstrip("\n").split("\n"):
        for l in _fit_code_line(line.rstrip(), width - len(indent)):
            res.append((indent + l).rstrip())
    return res


def _span(tokens, i, open_t, close_t):
    depth, j = 1, i + 1
    while depth:
        depth += (tokens[j].type == open_t) - (tokens[j].type == close_t)
        j += 1
    return j


def _render(tokens, width, indent=""):
    """Render block tokens as plain text lines, at most `width` columns wide."""
    lines, i = [], 0
    while i < len(tokens):
        t = tokens[i]
        if t.type == "heading_open":
            txt = _inline_text(tokens[i + 1]); lvl = int(t.tag[1])
            if lvl == 1:
                lines += ["", ""] + _wrap(txt.upper(), width, "", "") + ["=" * min(len(txt), width), ""]
            elif lvl == 2:
                lines += [""] + _wrap(txt, width, "", "") + ["-" * min(len(txt), width), ""]
            else:
                lines += [""] + _wrap(txt, width, "#" * (lvl - 1) + " ", "") + [""]
            i += 3
        elif t.type == "paragraph_open":
            lines += _wrap(_inline_text(tokens[i + 1]), width, indent, indent) + [""]
            i += 3
        elif t.type in ("fence", "code_block"):
            lines += _code(t.content, indent + "  ", width) + [""]
            i += 1
        elif t.type in ("bullet_list_open", "ordered_list_open"):
            j = _span(tokens, i, t.type, t.type.replace("_open", "_close"))
            inner, items, k = tokens[i + 1:j - 1], [], 0
            while k < len(inner):             # split into items at the top nesting level
                m = _span(inner, k, "list_item_open", "list_item_close")
                items.append(inner[k + 1:m - 1]); k = m
            n = int(t.attrGet("start") or 1)
            for item in items:
                mark = f"{n}. " if t.type == "ordered_list_open" else "- "
                n += 1
                sub = _render(item, width - len(indent) - len(mark))
                while sub and sub[-1] == "":
                    sub.pop()
                for x, l in enumerate(sub):
                    lines.append((indent + (mark if x == 0 else " " * len(mark)) + l) if l else "")
            lines.append("")
            i = j
        elif t.type == "blockquote_open":
            j = _span(tokens, i, "blockquote_open", "blockquote_close")
            sub = _render(tokens[i + 1:j - 1], width - len(indent) - 2)
            lines += [(indent + "| " + l).rstrip() for l in sub]
            i = j
        elif t.type == "table_open":
            j = _span(tokens, i, "table_open", "table_close")
            row = []
            for x in tokens[i:j]:
                if x.type == "tr_open":
                    row = []
                elif x.type == "inline":
                    row.append(_inline_text(x))
                elif x.type == "tr_close":
                    lines += _wrap(" | ".join(row), width, indent, indent + "    ")
            lines.append("")
            i = j
        elif t.type == "hr":
            lines += ["", "-" * (width - len(indent)), ""]
            i += 1
        else:                                 # html comments (the test markers) and anything else are skipped
            i += 1
    return lines


def build_txt():
    """Plain text from the one-file Markdown, wrapped at 80 columns (code and output lines longer than that are
    continued on the next line behind a '>')."""
    md = MarkdownIt("commonmark", {"html": False}).enable("table")
    with open(OUT_MD, encoding="utf-8") as f:
        lines = _render(md.parse(f.read()), TXT_WIDTH)
    text = re.sub(r"\n{4,}", "\n\n\n", "\n".join(l.rstrip() for l in lines)).strip() + "\n"
    with open(OUT_TXT, "w", encoding="utf-8") as f:
        f.write(text)


def demote(text, by):
    """Push ATX headings down `by` levels (only real headings, not '#' lines inside code fences)."""
    md = MarkdownIt("commonmark", {"html": False}).enable("table")
    lines = text.split("\n")
    for tok in md.parse(text):
        if tok.type == "heading_open" and tok.map and lines[tok.map[0]].lstrip().startswith("#"):
            lines[tok.map[0]] = "#" * by + lines[tok.map[0]].lstrip()
    return "\n".join(lines)


def build_md(docs):
    today = datetime.date.today().isoformat()
    out = [f"# {TITLE}\n\n*{SUBTITLE}*\n\nDRAFT · built {today}\n", "## Contents\n"]
    in_app = False
    for kind, n, did, title, _, _p in docs:
        if kind == "chapter" and n in PARTS:
            out.append(f"\n**{PARTS[n]}**\n")
        if kind == "appendix" and not in_app:
            in_app = True
            out.append("\n**Appendices and references**\n")
        out.append(f"- {title}")
    out.append("")
    in_app = False
    for kind, n, did, title, _, path in docs:
        if kind == "chapter" and n in PARTS:
            out.append(f"\n---\n\n# {PARTS[n]}\n")
        if kind == "appendix" and not in_app:
            in_app = True
            out.append("\n---\n\n# Appendices and references\n")
        out.append("\n" + demote(read_md(path).strip(), 1) + "\n")
    with open(OUT_MD, "w", encoding="utf-8") as f:
        f.write("\n".join(out).rstrip() + "\n")


def build_book(n):
    """Build book n; return False (after saying so) if it has no chapters yet."""
    select_book(n)
    os.makedirs(OUT_DIR, exist_ok=True)
    md = make_markdown()
    docs = collect_documents(md)
    if not docs:
        print(f"Book {n} ({CUR['title']}): no chapters yet ({os.path.relpath(BOOK_ROOT, ROOT)}/chapters/*/README.md); skipped. Outline: {CUR['outline']}")
        return False
    print(f"Book {n}: {CUR['title']}")
    build_pdf(docs)
    with open(OUT_HTML, "w", encoding="utf-8") as f:
        f.write(build_html(docs, {}, screen=True))
    build_md(docs)
    build_txt()
    info = subprocess.run(["pdfinfo", OUT_PDF], capture_output=True, text=True).stdout
    m = re.search(r"Pages:\s+(\d+)", info)
    for path, what in ((OUT_PDF, f"{m.group(1) if m else '?'} pages"), (OUT_HTML, "for reading and copying on screen"),
                       (OUT_TXT, "plain text"), (OUT_MD, "whole book as one Markdown file")):
        print(f"  wrote {os.path.relpath(path, ROOT)}  ({os.path.getsize(path) // 1024} KiB): {what}")
    return True


def main():
    args = sys.argv[1:]
    which = "all"
    if "--book" in args:
        i = args.index("--book")
        which = args[i + 1] if i + 1 < len(args) else "all"
    if which == "all":
        todo = sorted(BOOKS)
    elif which.isdigit() and int(which) in BOOKS:
        todo = [int(which)]
    else:
        sys.exit("usage: build_pdf.py [--book 1|2|3|all]")
    built = [build_book(n) for n in todo]
    if not any(built):
        sys.exit(1)


if __name__ == "__main__":
    main()
