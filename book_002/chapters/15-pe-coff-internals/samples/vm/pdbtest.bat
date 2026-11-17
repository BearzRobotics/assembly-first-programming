@echo off
cd /d C:\book2\ch15
set CDB="%LOCALAPPDATA%\Microsoft\WindowsApps\cdbX64.exe"
%CDB% -y C:\book2\ch15 -cf cdb-pdb.cmd hello_vm.exe > pdb-match.txt 2>&1
ren hello_vm.pdb hello_vm.pdb.good
copy other.pdb hello_vm.pdb >nul
%CDB% -y C:\book2\ch15 -cf cdb-pdb.cmd hello_vm.exe > pdb-mismatch.txt 2>&1
del hello_vm.pdb
ren hello_vm.pdb.good hello_vm.pdb
