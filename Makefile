CORE  := llvm-mc make ld lldb gdb gcc strace git objdump readelf nm llvm-objdump
LATER := clang ltrace llvm-dlltool lld-link wine qemu-system-x86_64
PDF   := pdftotext pdfinfo
LANGS := python3 rustc cargo zig

# Which tools are installed? "core" is needed from Chapter 2; "later" is optional or needed in later chapters;
# "pdf" is only for `make pdf`. See appendices/A-linux-wsl-setup.md (section A.4) for the install commands.
.PHONY: check-tools
check-tools:
	@for group in CORE LATER LANGS PDF; do \
	  case $$group in CORE) list="$(CORE)"; title="core (Chapters 1-19)";; LATER) list="$(LATER)"; title="optional / later";; LANGS) list="$(LANGS)"; title="other languages (Transfer sections)";; PDF) list="$(PDF)"; title="only for make pdf";; esac; \
	  echo "$$title"; \
	  for t in $$list; do \
	    if command -v $$t >/dev/null; then echo "  ok       $$t"; else echo "  MISSING  $$t"; fi; \
	  done; \
	done

# Check that every URL in the chapters and reference/ responds (some sites block scripts: see reference/resources.md)
.PHONY: check-links
check-links:
	@python3 -I tools/check_links.py

# Build the book: PDF, plain text, one Markdown file, HTML (needs pdftotext and the Python packages reportlab, markdown-it-py, pygments).
.PHONY: pdf
pdf:
	@python3 -I tools/build_pdf.py
