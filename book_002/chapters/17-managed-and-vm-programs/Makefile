# Chapter 17: Managed and Virtual-Machine Programs. Pinned: OpenJDK javac/java 25.0.5, Python 3.14.4, wabt 1.0.36 (wat2wasm, wasm-objdump), Node 22.22.1, Ghidra 12.2.
all: out/Tally.class out/Vault.class out/Hot.class out/ledger.pyc out/gate.pyc out/calc.wasm out/lock.wasm

out:
	mkdir -p out

out/%.class: samples/%.java | out
	javac -d out $<

# hash-based .pyc files: the header holds a hash of the source instead of its modification time, so the file is the same every time it is built
out/%.pyc: samples/%.py | out
	python3 -c "import py_compile; py_compile.compile('$<', cfile='$@', doraise=True, invalidation_mode=py_compile.PycInvalidationMode.UNCHECKED_HASH)"

out/%.wasm: samples/%.wat | out
	wat2wasm $< -o $@

clean:
	rm -rf out

test: all
	python3 -I ../../exercises/solutions/ch17/check_ch17.py
	$(MAKE) --no-print-directory prose

prose: all
	python3 -I ../../../tools/check_prose.py --book 2 book_002/chapters/17-managed-and-vm-programs

readme:
	python3 fill_blocks.py
