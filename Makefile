CORE  := llvm-mc make ld lldb gdb gcc strace git objdump readelf nm llvm-objdump
LATER := clang ltrace llvm-dlltool lld-link wine qemu-system-x86_64
CAPSTONE := qemu-system-avr qemu-system-riscv64 ld.lld simavr llvm-objcopy avr-gcc avrdude
PDF   := pdftotext pdfinfo
LANGS := python3 rustc cargo zig

# Which tools are installed? "core" is needed from Chapter 2; "later" is optional or needed in later chapters;
# "pdf" is only for `make pdf`. See appendices/A-linux-wsl-setup.md (section A.4) for the install commands.
.PHONY: check-tools
check-tools:
	@for group in CORE LATER CAPSTONE LANGS PDF; do \
	  case $$group in CORE) list="$(CORE)"; title="core (Chapters 1-24)";; LATER) list="$(LATER)"; title="optional / later";; CAPSTONE) list="$(CAPSTONE)"; title="capstone chapters 28-30 (emulators; avr-gcc and avrdude are optional)";; LANGS) list="$(LANGS)"; title="other languages (Transfer sections)";; PDF) list="$(PDF)"; title="only for make pdf";; esac; \
	  echo "$$title"; \
	  for t in $$list; do \
	    if command -v $$t >/dev/null; then echo "  ok       $$t"; else echo "  MISSING  $$t"; fi; \
	  done; \
	done

# Check that every URL in the chapters and reference/ responds (some sites block scripts: see reference/resources.md)
.PHONY: check-links
check-links:
	@python3 -I tools/check_links.py

# Build the books: each produces a PDF, a plain-text file, one Markdown file and one HTML page in build/
# (needs pdftotext and the Python packages reportlab, markdown-it-py, pygments).
#   make book1   Assembly-First Programming        build/assembly-first-programming.*
#   make book2   Reverse Engineering               build/reverse-engineering.*
#   make book3   Systems Programming               build/systems-programming.*   (skipped until it has chapters)
#   make books   all three (a book with no chapters yet is skipped)         make pdf is the same as make books
.PHONY: book1 book2 book3 books pdf
book1:
	@python3 -I tools/build_pdf.py --book 1
book2:
	@python3 -I tools/build_pdf.py --book 2
book3:
	@python3 -I tools/build_pdf.py --book 3
books pdf:
	@python3 -I tools/build_pdf.py --book all
