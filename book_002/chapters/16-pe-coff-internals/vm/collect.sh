#!/bin/bash
# Re-collects the transcripts of Chapter 16 from a real Windows machine (the author's: Windows 11 23H2, build 10.0.22631, OpenSSH server,
# LLVM 23.1.5 and WinDbg from winget). Needs two commands in the environment, which wrap ssh and scp for that machine:
#     VMSSH 'cmd.exe command line'        VMSCP source... USER@HOST:C:/book2/ch15/        (the work directory is C:\book2\ch15)
# Nothing in `make test` needs this script: the transcripts it writes are stored in the repository and checked against the files.
set -e
: "${VMSSH:?set VMSSH}"; : "${VMSCP:?set VMSCP}"; : "${VMHOST:?set VMHOST (user@address)}"
cd "$(dirname "$0")/.."
make -s
D=C:/book2/ch15
S=samples/vm
$VMSSH 'mkdir C:\book2\ch15 2>nul & exit /b 0' >/dev/null
$VMSCP out/pedemo.exe out/widget.dll out/mystery.dll out/pedemo_cv.exe out/pedemo_cv.pdb out/probe.exe $S/hello_msvc.c $S/kernel32.def \
       $S/cdb-iat.cmd $S/cdb-pdb.cmd $S/cdb-symsrv.cmd $S/pdbtest.bat $S/ms.ps1 out/msvc/hello_msvc.pdb "$VMHOST:$D/" >/dev/null
$VMSSH 'cd /d C:\book2\ch15 && ren hello_msvc.pdb other.pdb' >/dev/null 2>&1 || true
W=vm
$VMSSH 'cd /d C:\book2\ch15 && ver' | tr -d '\r' | grep -v '^$' > $W/windows-version.txt
$VMSSH 'cd /d C:\book2\ch15 && pedemo.exe' | tr -d '\r' > $W/pedemo-windows.txt
$VMSSH 'cd /d C:\book2\ch15 && probe.exe > probe.txt 2> probe-bases.txt' >/dev/null
$VMSCP "$VMHOST:$D/probe.txt" "$VMHOST:$D/probe-bases.txt" $W/ >/dev/null
tr -d '\r' < $W/probe.txt > $W/probe.tmp && mv $W/probe.tmp $W/probe.txt; tr -d '\r' < $W/probe-bases.txt > $W/probe.tmp && mv $W/probe.tmp $W/probe-bases.txt
$VMSSH 'cd /d C:\book2\ch15 && "%LOCALAPPDATA%\Microsoft\WindowsApps\cdbX64.exe" -y C:\book2\ch15 -cf cdb-iat.cmd pedemo.exe' 2>&1 | python3 -I $W/filter_cdb.py > $W/cdb-iat.txt
$VMSSH 'C:\book2\ch15\pdbtest.bat' >/dev/null
$VMSCP "$VMHOST:$D/pdb-match.txt" "$VMHOST:$D/pdb-mismatch.txt" $W/ >/dev/null
for f in pdb-match pdb-mismatch; do python3 -I $W/filter_cdb.py < $W/$f.txt > $W/$f.tmp && mv $W/$f.tmp $W/$f.txt; done
$VMSSH 'cd /d C:\book2\ch15 && mkdir sym 2>nul & "%LOCALAPPDATA%\Microsoft\WindowsApps\cdbX64.exe" -y srv*C:\book2\ch15\sym*https://msdl.microsoft.com/download/symbols -cf cdb-symsrv.cmd pedemo.exe' 2>&1 | python3 -I $W/filter_cdb.py > $W/cdb-symsrv.txt
$VMSSH 'powershell -NoProfile -ExecutionPolicy Bypass -File C:\book2\ch15\ms.ps1' | tr -d '\r' > $W/kernel32-powershell.txt
$VMSCP "$VMHOST:C:/Windows/System32/kernel32.dll" "$W/kernel32.dll.tmp" >/dev/null
python3 -I richhdr.py $W/kernel32.dll.tmp > $W/kernel32-rich.txt
python3 -I pedump.py $W/kernel32.dll.tmp debug > $W/kernel32-debug.txt
python3 -I pedump.py $W/kernel32.dll.tmp exports | awk 'NR==1{print} /forwarder ->/{f++; split($0,a,"-> "); split(a[2],b,"."); d[toupper(b[1])]++} END{print f " forwarders"; for (k in d) if (k ~ /^API-MS-WIN/) api+=d[k]; else print d[k] " to " k; print api " to API sets (api-ms-win-*)"}' | sort -k1,1n > $W/kernel32-exports.txt
python3 -I pedump.py $W/kernel32.dll.tmp dirs | grep -E '^(EXCEPTION|SECURITY|LOAD_CONFIG|DEBUG|DELAY_IMPORT)' > $W/kernel32-dirs.txt
$VMSCP "$VMHOST:C:/Windows/System32/shell32.dll" "$W/shell32.dll.tmp" >/dev/null
python3 -I pedump.py $W/shell32.dll.tmp exports | head -1 > $W/shell32-exports.txt
rm -f $W/kernel32.dll.tmp $W/shell32.dll.tmp
# (the /brepro time stamp is a hash and differs from build to build even on one machine, so it is left out of the comparison)
# the build on the Windows machine with its own clang (no SDK, no CRT) and a comparison with the Linux build of the same source
$VMSSH 'cd /d C:\book2\ch15 && set PATH=C:\Program Files\LLVM\bin;%PATH% && clang --version | findstr clang && llvm-dlltool -m i386:x86-64 -d kernel32.def -l kernel32.lib && clang --target=x86_64-pc-windows-msvc -O1 -g -gcodeview -nostdlib -fuse-ld=lld -Wl,/entry:mainCRTStartup,/subsystem:console,/debug,/pdb:hello_vm.pdb,/brepro -o hello_vm.exe hello_msvc.c kernel32.lib && hello_vm.exe' | tr -d '\r' > $W/hello-vm.txt
$VMSCP "$VMHOST:$D/hello_vm.exe" $W/hello_vm.exe.tmp >/dev/null
sh $W/build_msvc.sh out/msvc >/dev/null
{ echo "Linux: $(clang --version | head -1)"; echo "Windows: $(grep clang $W/hello-vm.txt | head -1)"
  diff <(llvm-readobj --file-headers --sections out/msvc/hello_msvc.exe | sed 1,3d | grep -v TimeDateStamp) <(llvm-readobj --file-headers --sections $W/hello_vm.exe.tmp | sed 1,3d | grep -v TimeDateStamp) || true
  for f in out/msvc/hello_msvc.exe $W/hello_vm.exe.tmp; do llvm-readobj --coff-debug-directory $f | grep PDBFileName; done; } > $W/hello-compare.txt 2>&1
rm -f $W/hello_vm.exe.tmp
echo collected
