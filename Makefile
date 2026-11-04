TOOLS := nasm make ld gdb gcc clang objdump readelf nm qemu-system-x86_64 pandoc

.PHONY: check-tools
check-tools:
	@for t in $(TOOLS); do \
	  if command -v $$t >/dev/null; then echo "ok       $$t"; else echo "MISSING  $$t"; fi; \
	done
