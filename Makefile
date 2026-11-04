TOOLS := nasm make ld gdb gcc clang objdump readelf nm qemu-system-x86_64 google-chrome pdftotext

.PHONY: check-tools
check-tools:
	@for t in $(TOOLS); do \
	  if command -v $$t >/dev/null; then echo "ok       $$t"; else echo "MISSING  $$t"; fi; \
	done

# Check that every URL in the chapters and reference/ responds (some sites block scripts: see reference/resources.md)
.PHONY: check-links
check-links:
	@python3 -I tools/check_links.py

# Build the book as a PDF (needs google-chrome, pdftotext, and the Python packages markdown-it-py and pygments).
.PHONY: pdf
pdf:
	@python3 -I tools/build_pdf.py
