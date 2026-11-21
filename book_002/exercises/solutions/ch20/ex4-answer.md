# Chapter 20, exercise 4: which instruction divides?

`./winerun.sh out/faults.exe div0` prints `exception C0000094 flags 0 rip=image+0x1616` and exits with status 2 (Wine; the same on the Windows guest, `transcripts/windows-run.txt`). `llvm-objdump -d --start-address=0x140001616 ... out/faults.exe` shows `idivl %ecx` there. `python3 -I unwind.py out/faults.exe` lists `crash_divide` as the function whose `.pdata` range contains offset 0x1616 (the file has a COFF symbol table, so names are available).
