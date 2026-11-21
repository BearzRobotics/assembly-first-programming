@echo off
rem run21.cmd - run on the Windows VM by vm_record.py (Chapter 22). Prints sections introduced by "### name".
cd /d C:\book2\ch21
set CDB=C:\Program Files\WindowsApps\Microsoft.WinDbg_1.2611.4001.0_x64__8wekyb3d8bbwe\amd64\cdb.exe
echo ### ver
ver
echo ### greeter
set GREETER_NAME=
del greeter.log 2>nul
greeter.exe
echo exit=%errorlevel%
greeter.exe Ada
echo exit=%errorlevel%
greeter.exe --version
echo exit=%errorlevel%
set GREETER_NAME=Zed
greeter.exe
echo exit=%errorlevel%
set GREETER_NAME=
echo ### greeter.log bytes
powershell -NoProfile -Command "([IO.File]::ReadAllBytes('greeter.log') | ForEach-Object { $_.ToString('x2') }) -join ' '"
echo ### clicker
del clicker.out 2>nul
powershell -NoProfile -Command "$p = Start-Process -Wait -PassThru -RedirectStandardOutput clicker.out -FilePath clicker.exe -ArgumentList '--selftest --trace'; 'exit=' + $p.ExitCode"
type clicker.out
powershell -NoProfile -Command "$p = Start-Process -Wait -PassThru -FilePath clicker.exe -ArgumentList '--selftest'; 'exit=' + $p.ExitCode"
echo ### badge
badge.exe
echo exit=%errorlevel%
badge.exe Ada
echo exit=%errorlevel%
badge.exe --list
echo exit=%errorlevel%
badge.exe --night
echo exit=%errorlevel%
badge.exe --x
echo exit=%errorlevel%
echo ### host
host.exe
echo exit=%errorlevel%
ren helper.dll helper.dll.off
host.exe
echo exit=%errorlevel%
ren helper.dll.off helper.dll
echo ### modload
"%CDB%" -G -g host.exe 2>&1 | findstr /i modload
