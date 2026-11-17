@echo off
rem run22.cmd - run on the Windows VM by vm_record.py (Chapter 22). Prints sections introduced by "### name".
cd /d C:\book2\ch22
set "CL=C:\Program Files\LLVM\bin"
if not exist samples mkdir samples
copy /y sample.txt samples\sample.txt >nul
echo ### ver
ver
echo ### wcount
wcount-clang.exe sample.txt
echo exit=%errorlevel%
wcount-gcc.exe sample.txt
echo exit=%errorlevel%
echo ### lineend
wcount-clang.exe sample.txt > o-text.bin
wcount-clang.exe -b sample.txt > o-bin.bin
powershell -NoProfile -Command "foreach ($f in 'o-text.bin','o-bin.bin') { $b = [IO.File]::ReadAllBytes($f); $f + ': ' + $b.Length + ' bytes, last four: ' + (($b[-4..-1] | ForEach-Object { $_.ToString('x2') }) -join ' ') }"
echo ### errors
wcount-clang.exe nosuch 2>&1
echo exit=%errorlevel%
wcount-clang.exe samples 2>&1
echo exit=%errorlevel%
echo ### createfile
powershell -NoProfile -ExecutionPolicy Bypass -File probe.ps1
echo ### tally
tally.exe < in1.bin
tally.exe < in2.bin
tally.exe < in3.bin
echo ### abi
"%CL%\clang.exe" --version | findstr /i version
"%CL%\clang.exe" -O1 -fno-asynchronous-unwind-tables -fcf-protection=none -c abi.c -o abi-win.o
for %%f in (sum6 make_pair take_triple leaf keep long_bits stats_size) do (echo @@ %%f & "%CL%\llvm-objdump.exe" -d -M intel --no-show-raw-insn --disassemble-symbols=%%f abi-win.o)
