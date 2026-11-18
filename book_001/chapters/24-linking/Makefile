# The two-file program of Chapter 24: main.asm USES names that greet.asm DEFINES.
all: greeter

greeter: main.o greet.o
	ld -o greeter main.o greet.o

%.o: %.asm
	llvm-mc -filetype=obj -triple=x86_64-linux-gnu -g -o $@ $<

# Optional examples
entry: entry.o
	ld -e begin -o entry entry.o

# Assemble the same instruction as [rip + x] and as [x], and show what the assembler produced.
rel: rel_yes.o rel_no.o
	@echo "--- rel_yes.o ([rip + x])"; objdump -dr -M intel rel_yes.o | grep -E 'mov|R_X86'
	@echo "--- rel_no.o (absolute address)"; objdump -dr -M intel rel_no.o | grep -E 'mov|R_X86'

# Every inspection command used in the chapter, in one place.
show: greeter
	@echo "=== nm main.o (U = undefined: borrowed from another file)"; nm main.o
	@echo; echo "=== nm greet.o (T/D = global, lowercase = local, a = absolute)"; nm greet.o
	@echo; echo "=== objdump -dr main.o (code and relocations)"; objdump -dr -M intel main.o | sed -n '/<_start>:/,$$p'
	@echo; echo "=== readelf -r main.o (the .rela.text relocations)"; readelf -r -W main.o | sed -n '/\.rela\.text/,$$p'
	@echo; echo "=== nm -n greeter (after linking: addresses assigned)"; nm -n greeter
	@echo; echo "=== objdump -d greeter (the same calls, now filled in)"; objdump -d -M intel greeter | sed -n '/<_start>:/,/syscall/p'
	@echo; echo "=== readelf -h greeter (the ELF header)"; readelf -h greeter | sed -n '2,19p' | sed 's/^ *//'
	@echo; echo "=== readelf -S -W greeter (sections)"; readelf -S -W greeter | sed -n '4,14p'
	@echo; echo "=== readelf -l -W greeter (segments: what the kernel loads)"; readelf -l -W greeter | sed -n '/Program Headers/,/Section to Segment/p'

clean:
	rm -f greeter entry *.o /tmp/x24

.PHONY: all rel show entry clean

# The prose tests: outputs and numbers quoted in README.md are checked against the tools (tools/check_prose.py).
prose:
	@$(MAKE) -s -C ../../projects/ose-character-manager/ch24-linked
	@python3 -I ../../../tools/check_prose.py chapters/24-linking

.PHONY: prose
