# Chapter 20 — Understanding Windows APIs and Runtime Behavior

<!-- diagrams: 4 -->

**Prerequisites:** [Chapter 18](../18-building-a-windows-analysis-environment/README.md) (PE files, imports, the bench), [Chapter 19](../19-native-windows-debugging/README.md) (debugging, the Microsoft x64 frame), [Chapter 13](../13-system-and-library-interfaces/README.md) (the Linux version of "what a program asks the system for").

**By the end of this chapter you can:**
- Read a Windows program's imports as its interface with the system, and say which layer each function belongs to: `KERNEL32`, `KERNELBASE`, `NTDLL`, `USER32`/`GDI32`/`win32u`, `ADVAPI32`.
- Follow one API call down to the system-call boundary, and say what the NT layer adds (names, status codes).
- Explain handles, the registry, file and process operations, and DLL loading as the system presents them, and observe each in a running program.
- Read the Microsoft x64 calling convention from compiled code and say how it differs from System V on the same source.
- Observe a program's API interactions from outside, with Wine's tracers here and with WinDbg on a real Windows guest.

## 20.1 What this chapter ran, and what it did not

Two environments, as in Chapters 18 and 19, and now I can compare them.

- **Wine 10.0** (`wine-10.0`, a compatibility layer, headless in a private prefix) runs everything and provides *tracers* that Windows does not have: `WINEDEBUG=+relay` logs every call and return of every DLL function, `+loaddll` logs every DLL load. I wrote two small tools on top of them: [`apitrace.py`](apitrace.py) and [`loadtrace.py`](loadtrace.py). What they show is **Wine's implementation**: the shape of the layering is the one Windows has, and the names and the details are Wine's.
- **A Windows 11 guest, 23H2, build 10.0.22631**, reached over `ssh`, ran the *same PE files* natively, and WinDbg's console engine `cdb.exe` ran on them there. Everything marked **run on Windows 11 23H2 (10.0.22631)** was run on it; the transcripts are in [`transcripts/`](transcripts/) and pinned by the prose test (a guest is only needed to *re-capture* them: `make windows`; the tests pass without one).

The Sysinternals Suite was installed on the guest later than the other tools (`winget`'s download failed its hash check and I did not override that; I fetched the official `SysinternalsSuite.zip` from `download.sysinternals.com`, checked its Authenticode signatures, and unpacked it into `C:\Tools\Sysinternals`, [Chapter 18](../18-building-a-windows-analysis-environment/README.md)): **Process Monitor** and **`handle.exe`** and **ListDLLs** were then run on this chapter's programs, and those passages say *run on Windows 11 (10.0.22631)*. What I could **not** run: Process Explorer (a graphical tool that I did not drive), API Monitor, a kernel debugger. Those are **written from documentation, not run**. [`../21-investigating-windows-applications/vm_sysinternals.py`](../21-investigating-windows-applications/vm_sysinternals.py) re-records the Sysinternals transcripts in `transcripts/sysint-*.txt`.

<!-- expect: x86_64-w64-mingw32-gcc --version | head -1 => 13-win32 -->
<!-- expect: ./winerun.sh --version => wine-10.0 -->

## 20.2 Windows API fundamentals

A Windows program does not make system calls. It calls **functions in DLLs**, and those functions, in the end, make system calls. The set of documented functions, with their types and rules, is the **Windows API** (the "Win32 API", also for 64-bit programs).

- **Types.** `HANDLE` (an opaque value that names a kernel object), `DWORD` (32 bits), `BOOL` (a 32-bit integer, `0` is false), `LPCSTR`/`LPCWSTR` (pointers to 8-bit and 16-bit text). `long` is **32 bits** on 64-bit Windows (section 20.8).
- **Two names for text functions.** `CreateFileA` takes ANSI text, `CreateFileW` takes UTF-16 ("wide") text. The `A` function converts its text and calls the `W` one, or the NT function below it. A program that writes `CreateFile` gets `CreateFileA` or `CreateFileW` according to a macro; a *disassembly* shows the real name, and the `W` is what native Windows uses.
- **Two error conventions.** The Win32 layer returns a value (a `BOOL`, a `HANDLE`, a count) and, on failure, sets a per-thread **last error** that `GetLastError()` reads. The NT layer, `NTDLL`, returns an **`NTSTATUS`**, a 32-bit value (`0` is success, `0xC...` is an error).
- **The calling convention** is one (the Microsoft x64 convention of Chapter 19), for every function, so a disassembly of a call is read the same way everywhere.

You see what a program uses *before* you run it: its import table (Chapter 18).

<!-- run: python3 -I ../18-building-a-windows-analysis-environment/pe_info.py --imports out/apisurvey.exe | awk '{print $1}' | sort | uniq -c -->
```text
      5 advapi32.dll
     31 kernel32.dll
     35 msvcrt.dll
```

<!-- run: python3 -I ../18-building-a-windows-analysis-environment/pe_info.py --imports out/apisurvey.exe | grep -E ' (CreateFileW|RegCreateKeyExA|CreateProcessA|LoadLibraryA|DuplicateHandle|GetProcAddress)$' -->
```text
advapi32.dll  RegCreateKeyExA
kernel32.dll  CreateFileW
kernel32.dll  CreateProcessA
kernel32.dll  DuplicateHandle
kernel32.dll  GetProcAddress
kernel32.dll  LoadLibraryA
```

The program of this chapter, [`samples/apisurvey.c`](samples/apisurvey.c), is one file that uses each API family the chapter studies, with one line of output per step: files, handles, the registry, a child process, and DLL loading. Its imports already say it: files and processes from `KERNEL32`, the registry from `ADVAPI32`, and the C library (`printf`) from `msvcrt`. Run it (Wine, then the Windows guest):

<!-- run: ./winerun.sh out/apisurvey.exe -->
```text
file: wrote 14 bytes, read back 14: "hello, handles", size 14
file: handle value is a multiple of 4: yes
handle: duplicate differs from original: yes; both reach the file: size 14
handle: after closing the duplicate, the original still works: size 14
file: attributes after close: file exists
file: after delete, attributes: missing
registry: Answer = 42 (type 4 = REG_DWORD)
registry: Name = "reverse" (type 1 = REG_SZ)
child: running
process: child apisurvey.exe exited with status 7
dll: kernel32.dll is already loaded: yes
dll: LoadLibrary("plug2.dll") found it
dll: plug2_twice(21) = 42
dll: loaded from a file called plug2.dll
```

The line `child: running` comes **first**, before the parent's lines, though the parent printed first. The parent's standard output goes to a pipe here, so the C runtime keeps its lines in a buffer until the program ends, while the child, a separate process, finishes and flushes sooner. When a program's output seems out of order, ask whether it is buffered. The same program on the Windows guest, with its own `ntdirect` companion of section 20.5:

<!-- listing: transcripts/windows-run.txt -->
```text
$ apisurvey.exe
child: running
file: wrote 14 bytes, read back 14: "hello, handles", size 14
file: handle value is a multiple of 4: yes
handle: duplicate differs from original: yes; both reach the file: size 14
handle: after closing the duplicate, the original still works: size 14
file: attributes after close: file exists
file: after delete, attributes: missing
registry: Answer = 42 (type 4 = REG_DWORD)
registry: Name = "reverse" (type 1 = REG_SZ)
process: child apisurvey.exe exited with status 7
dll: kernel32.dll is already loaded: yes
dll: LoadLibrary("plug2.dll") found it
dll: plug2_twice(21) = 42
dll: loaded from a file called plug2.dll
status 0
$ ntdirect.exe
NtClose(event) -> NTSTATUS 0x00000000
NtClose(same handle again) -> NTSTATUS 0xC0000008, which RtlNtStatusToDosError maps to Win32 error 6
CloseHandle(same handle again) -> FALSE, GetLastError() = 6
status 0
```

*Run on Windows 11 23H2 (10.0.22631).* Same lines, same statuses; Wine and Windows agree on this program.

## 20.3 The layers

```text
   your program (apisurvey.exe)
       │  call through the import address table
       ▼
   ┌───────────────────────────────────────────────────────────────────────────────┐
   │ KERNEL32.dll    file, process, memory, DLL-loading API  (the classic names)  │
   │ ADVAPI32.dll    registry, security, services                                  │
   │ USER32.dll  GDI32.dll   windows, messages, drawing   ──► win32u.dll (syscalls) │
   ├───────────────────────────────────────────────────────────────────────────────┤
   │ KERNELBASE.dll    the implementation of most KERNEL32 / ADVAPI32 functions    │
   ├───────────────────────────────────────────────────────────────────────────────┤
   │ NTDLL.dll    NtXxx / ZwXxx: the system-call stubs, the loader, the heap, Rtl* │
   ╞═══════════════════════════ syscall instruction ══════════════════════════════╡
   │ the kernel (ntoskrnl.exe, win32k)                      user mode ▲ │ kernel   │
   └───────────────────────────────────────────────────────────────────────────────┘
```

`KERNEL32` and `ADVAPI32` are the names programs import. On the Windows versions of this book's era most of the work is in **`KERNELBASE.dll`**, and the older DLLs are thin: this is documented in the Windows Internals literature and, as you will see, it is what the real stacks show. **`NTDLL`** is the lowest user-mode layer: each `NtXxx` function is a tiny stub that puts a *system service number* in `eax` and executes `syscall`. The **window system** is the odd one: `USER32` and `GDI32` call into `win32u.dll`, which holds the stubs for the window-system calls.

Look at a real stub on Windows (*run on Windows 11 23H2, 10.0.22631*, with `cdb`'s `u` command):

<!-- listing: transcripts/windows-syscall.txt -->
```text
ntdll!NtClose:
    mov     r10,rcx
    mov     eax,0Fh
    test    byte ptr [SharedUserData+0x308 (00000000`7ffe0308)],1
    jne     ntdll!NtClose+0x15
    syscall
    ret
ntdll!NtWriteFile:
    mov     r10,rcx
    mov     eax,8
    test    byte ptr [SharedUserData+0x308 (00000000`7ffe0308)],1
    jne     ntdll!NtWriteFile+0x15
    syscall
    ret
```

`mov r10,rcx` (the `syscall` instruction overwrites `rcx`, so the first argument is copied to `r10`: a rule of the kernel's calling convention, not of the Microsoft x64 convention), `mov eax,0Fh` (the **system service number** of `NtClose` on this build is 15, of `NtWriteFile` 8), `syscall`, `ret`. The `test byte ptr [SharedUserData+0x308]` and the `jne` around the `syscall` select an alternative path of the system (an interrupt-style path) when a flag in the shared user-data page is set; I did not look further. **The service numbers change between Windows versions**; this is why programs call `NTDLL`'s names and never embed numbers, and why a *sample that embeds numbers* (Chapter 26) is a finding in itself. On Linux, Chapter 13's `syscall` numbers are a stable interface; on Windows the stable interface is the DLL.

### Following one call down: Wine

[`apitrace.py`](apitrace.py) runs a program under Wine's call tracer, keeps the thread of the program, and prints for every call *the program itself makes* the NT functions that run below it:

<!-- run: python3 -I apitrace.py --only CreateFileW,WriteFile,ReadFile,DuplicateHandle,DeleteFileW,RegCreateKeyExA,RegSetValueExA,RegQueryValueExA,RegDeleteKeyA out/apisurvey.exe -->
```text
KERNEL32.CreateFileW -> ntdll.NtCreateFile
KERNEL32.WriteFile -> ntdll.NtWriteFile
KERNEL32.ReadFile -> ntdll.NtReadFile
KERNEL32.DuplicateHandle -> ntdll.NtDuplicateObject
KERNEL32.DeleteFileW -> ntdll.NtCreateFile, ntdll.NtClose
advapi32.RegCreateKeyExA -> ntdll.NtCreateKey, ntdll.NtOpenKeyEx, ntdll.NtClose
advapi32.RegSetValueExA -> ntdll.NtSetValueKey
advapi32.RegSetValueExA -> ntdll.NtSetValueKey
advapi32.RegQueryValueExA -> ntdll.NtQueryValueKey
advapi32.RegQueryValueExA -> ntdll.NtQueryValueKey
advapi32.RegDeleteKeyA -> ntdll.NtOpenKeyEx, ntdll.NtDeleteKey, ntdll.NtClose
advapi32.RegDeleteKeyA -> ntdll.NtOpenKeyEx, ntdll.NtDeleteKey, ntdll.NtClose
```

Read the left of each arrow as what the program called and the right as the system-call layer reached below it. `CreateFileW` becomes `NtCreateFile`, `WriteFile` becomes `NtWriteFile`, `DuplicateHandle` becomes `NtDuplicateObject`, and the registry calls become `NtCreateKey`, `NtSetValueKey`, `NtQueryValueKey`, `NtDeleteKey`. Most calls are one-to-one, and that is the usual shape: **a Win32 function is a wrapper that validates, converts and calls one or a few NT functions**. `CreateFileW` for a `CREATE_ALWAYS` open is one `NtCreateFile`; `DeleteFileW` is an open (`NtCreateFile` with a delete flag) and a close. Wine's `advapi32` calls `NTDLL` directly for the registry; the traces here are *Wine's* layering, and Windows' is below.

### Following one call down: Windows

*Run on Windows 11 23H2 (10.0.22631)*: breakpoints on the NT functions, and `k` to print the call stack at each. The guest read the symbols of Microsoft's own DLLs from Microsoft's public symbol server (the symbol path of Chapter 18), so the stacks have Microsoft's names:

<!-- listing: transcripts/windows-layers.txt -->
```text
cdb -c 'bp ntdll!NtCreateFile; g; k 4; bc *; bp ntdll!NtWriteFile; g; k 4; bc *; bp ntdll!NtCreateKey; g; k 5; bc *; bp ntdll!NtCreateUserProcess; g; k 5; q'
Breakpoint 0 hit
Child-SP          RetAddr               Call Site
<addr> <addr>     ntdll!NtCreateFile
<addr> <addr>     KERNELBASE!CreateFileInternal+0x590
<addr> <addr>     KERNELBASE!CreateFileW+0x7c
<addr> <addr>     apisurvey+0x157e
Breakpoint 0 hit
Child-SP          RetAddr               Call Site
<addr> <addr>     ntdll!NtWriteFile
<addr> <addr>     KERNELBASE!WriteFile+0x7b
<addr> <addr>     apisurvey+0x15b8
<addr> <addr>     apisurvey!__tmainCRTStartup+0xc6
Breakpoint 0 hit
Child-SP          RetAddr               Call Site
<addr> <addr>     ntdll!NtCreateKey
<addr> <addr>     KERNELBASE!Wow64NtCreateKey+0xae
<addr> <addr>     KERNELBASE!LocalBaseRegCreateKey+0x1d6
<addr> <addr>     KERNELBASE!RegCreateKeyExInternalA+0x143
<addr> <addr>     KERNELBASE!RegCreateKeyExA+0x4b
Breakpoint 0 hit
Child-SP          RetAddr               Call Site
<addr> <addr>     ntdll!NtCreateUserProcess
<addr> <addr>     KERNELBASE!CreateProcessInternalW+0x2464
<addr> <addr>     KERNELBASE!CreateProcessInternalA+0x441
<addr> <addr>     KERNELBASE!CreateProcessA+0x66
<addr> <addr>     KERNEL32!CreateProcessAStub+0x54
```

The first stack is `CreateFileW`: the program (`apisurvey`) called `KERNELBASE!CreateFileW`, which called `KERNELBASE!CreateFileInternal`, which called `ntdll!NtCreateFile`. There is no `KERNEL32` frame: the program's import of `KERNEL32!CreateFileW` is forwarded to `KERNELBASE`. The second, `WriteFile`, is the same shape. The registry stack is longer: `RegCreateKeyExA` → `RegCreateKeyExInternalA` → `LocalBaseRegCreateKey` → `Wow64NtCreateKey` (the name is historic) → `NtCreateKey`: an `A` function converting and calling its way down. And `CreateProcessA` shows a `KERNEL32` frame (`CreateProcessAStub`) over `KERNELBASE!CreateProcessA` → `CreateProcessInternalA` → `CreateProcessInternalW` → `NtCreateUserProcess`: a case where `KERNEL32` is a real layer. **The offsets (`+0x590`, ...) and some internal names belong to this build, 10.0.22631.x**; the *pattern* (program → `KERNELBASE` → `NTDLL`) does not. `apisurvey+0x157e` has no name because the program's own COFF symbols were not on this run's symbol path.

### The window system (`USER32`, `GDI32`, `win32u`)

[`samples/loaduser.c`](samples/loaduser.c) does nothing but load `user32.dll`. Under Wine's loader trace, what comes with it:

<!-- run: python3 -I loadtrace.py out/loaduser.exe | grep -E '^(user32|gdi32|win32u|imm32)' -->
```text
win32u.dll  builtin  system32
gdi32.dll  builtin  system32
user32.dll  builtin  system32
imm32.dll  builtin  system32
```

Loading `USER32` loads `win32u` and `GDI32` (and `imm32`, the input-method DLL). On the Windows guest, the modules in the process when it exits (*run on Windows 11 23H2, 10.0.22631*, `lm1m` in `cdb`, sorted):

<!-- listing: transcripts/windows-modules.txt -->
```text
$ cdb loaduser.exe   (modules loaded when the process starts to exit)
GDI32
KERNEL32
KERNELBASE
gdi32full
loaduser
msvcp_win
msvcrt
ntdll
ucrtbase
user32
win32u
$ cdb apisurvey.exe   (modules loaded when the process starts to exit)
ADVAPI32
KERNEL32
KERNELBASE
RPCRT4
apisurvey
bcrypt
msvcrt
ntdll
plug2.dll
sechost
```

`user32`, `GDI32`, `win32u`, and `gdi32full` and `msvcp_win` that the real Windows adds. A live view of the same fact, from Sysinternals ListDLLs on Chapter 21's `clicker.exe` (a GUI program, `user32` and `gdi32` imported) while it waits for messages (*run on Windows 11 (10.0.22631)*; the base addresses and sizes differ at every run and are left out, and `apphelp.dll`, a compatibility shim that Windows added in some runs, is left out as in Chapter 21):

<!-- run: cat transcripts/sysint-listdlls-clicker.txt -->
```text
# listdlls64 clicker.exe   (the module names, in load order; bases and sizes differ at every run)
clicker.exe
ntdll.dll
KERNEL32.DLL
KERNELBASE.dll
msvcrt.dll
USER32.dll
win32u.dll
GDI32.dll
gdi32full.dll
msvcp_win.dll
ucrtbase.dll
```

The order is the loader's: the program, then `ntdll`, `KERNEL32`, `KERNELBASE` that every process has, `msvcrt` (a static import), and `USER32` with the DLLs it brings. ListDLLs shows a running process; `lm` in `cdb` shows the same list in a debugger, and `listdlls64 -v` (version information) and `-u` (unsigned modules only) are options that I read in its documentation and did not run. A console program that imports `user32` pays for it with a graphics library at startup. For analysis the fact is a clue: a program that imports `USER32`/`GDI32` creates windows, reads input or draws; Chapter 21 follows one.

## 20.4 Handles and object management

A **handle** is a number that a process uses to name a kernel object (file, process, thread, event, registry key, section...). The number is an index into the process's *handle table*: the kernel keeps the object, the access rights and the reference count, and the program only has the number. This is why `CloseHandle(h)` twice is an error, and why a handle's value means nothing in another process. In `apisurvey`'s output, from the Wine run above:

- `handle value is a multiple of 4: yes`. Handle values on Windows are multiples of four (the two low bits are reserved); in both environments the value printed was.
- `duplicate differs from original: yes; both reach the file`: `DuplicateHandle` made a *second handle* to the *same object*, with its own table slot; closing the duplicate left the original working. The object (the open file) lives until its last handle closes.

```text
   process A's handle table                               the kernel's objects
   ┌────────┬────────────────┬────────┐
   │ handle │ object pointer │ access │                  ┌──────────────────────────────┐
   │  0x44  │ ───────────────┼────────┼───────────────►  │ file object  C:\ch20-note.txt │  references: 2
   │  0x48  │ ───────────────┼────────┼───────────────►  │   position, size, flags      │
   └────────┴────────────────┴────────┘                  └──────────────────────────────┘
   DuplicateHandle(0x44) gives 0x48: a second table slot, the same object.
   CloseHandle(0x48) drops one reference; 0x44 still works; the object is freed when the last reference goes.
```

The NT layer has its own error vocabulary, and [`samples/ntdirect.c`](samples/ntdirect.c) shows both at once. It closes an event handle through `NtClose` (looked up with `GetProcAddress` in `NTDLL`), then closes the *same, now invalid, handle* again through both layers:

<!-- run: ./winerun.sh out/ntdirect.exe -->
```text
NtClose(event) -> NTSTATUS 0x00000000
NtClose(same handle again) -> NTSTATUS 0xC0000008, which RtlNtStatusToDosError maps to Win32 error 6
CloseHandle(same handle again) -> FALSE, GetLastError() = 6
```

`NtClose` gives the **NTSTATUS** `0xC0000008` (`STATUS_INVALID_HANDLE`); `RtlNtStatusToDosError`, `NTDLL`'s translator, maps it to the **Win32 error** 6 (`ERROR_INVALID_HANDLE`); and `CloseHandle`, which calls `NtClose` and translates, returns `FALSE` with `GetLastError()` = 6. Windows printed the same three lines (transcript above). The mapping is how every Win32 failure you see is built from an NT one, and why an error you cannot explain in Win32 can be explained by the `NTSTATUS` below it.

*Run on Windows 11 (10.0.22631):* `handle64.exe -a -p clicker.exe` (Sysinternals) lists the handles of a running process with their types and names. The transcript is of Chapter 21's `clicker.exe` while it waits for messages; the handle values and the unnamed handles are left out, because they differ from run to run. A GUI program that does nothing yet holds a directory handle (its current directory, `File (RW-)`: the permissions it was opened with), the `\KnownDlls` directory (the list of system DLLs that the loader maps without searching), registry keys, and a window station and desktop:

<!-- run: cat transcripts/sysint-handle-clicker.txt -->
```text
# handle64 -a -p clicker.exe   (handle values and the unnamed handles are left out)
handle types: ALPC Desktop Directory EtwRegistration Event File IRTimer IoCompletion Key Mutant Semaphore TpWorkerFactory WaitCompletionPacket WindowStation
Desktop    \Default
Directory  \BaseNamedObjects
Directory  \KnownDlls
File       (RW-) C:\book2\sysint
Key        HKCU\Control Panel\International
Key        HKLM\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Image File Execution Options
```

*Written from documentation, not run:* Process Explorer's lower pane (View ▸ Show Lower Pane ▸ Handles) shows the same list in a window; WinDbg's `!handle` does the same in a debugger.

## 20.5 Registry access

The registry is a hierarchical database of **keys** (like directories) and **values** (name, type, data) that the system and programs use for configuration. The root keys: `HKEY_LOCAL_MACHINE` (the machine), `HKEY_CURRENT_USER` (the user's hive), `HKEY_CLASSES_ROOT` (a merged view), `HKEY_USERS`, `HKEY_CURRENT_CONFIG`. A program uses `RegCreateKeyEx`/`RegOpenKeyEx`, `RegSetValueEx`, `RegQueryValueEx`, `RegDeleteKey`, `RegCloseKey`; the registry's keys are *objects* too, so `RegCloseKey` ends in `NtClose` and a key handle is a handle (section 20.4). The apisurvey lines `Answer = 42 (type 4 = REG_DWORD)` and `Name = "reverse" (type 1 = REG_SZ)` are the two types it used; the type numbers are from `winnt.h`.

The command-line tool `reg.exe` is the quickest way to see the registry from outside. On the Windows guest (*run on Windows 11 23H2, 10.0.22631*, key `HKCU\Software\BookTwo`, which the commands create and delete):

<!-- listing: transcripts/windows-reg.txt -->
```text
$ reg add HKCU\Software\BookTwo\Demo /v Answer /t REG_DWORD /d 42 /f
The operation completed successfully.
status 0
$ reg query HKCU\Software\BookTwo\Demo
HKEY_CURRENT_USER\Software\BookTwo\Demo
    Answer    REG_DWORD    0x2a
status 0
$ reg delete HKCU\Software\BookTwo /f
The operation completed successfully.
status 0
$ reg query HKCU\Software\BookTwo
status 1
ERROR: The system was unable to find the specified registry key or value.
```

and under Wine, whose own `reg.exe` works on Wine's own registry (a text file in the prefix, `user.reg`; Windows keeps binary hive files):

<!-- run: ./regdemo.sh -->
```text
reg.exe under Wine (private prefix):
$ reg add HKCU\Software\BookTwo\Demo /v Answer /t REG_DWORD /d 42 /f
The operation completed successfully
status 0
$ reg query HKCU\Software\BookTwo\Demo
HKEY_CURRENT_USER\Software\BookTwo\Demo
    Answer    REG_DWORD    0x2a
status 0
$ reg delete HKCU\Software\BookTwo /f
The operation completed successfully
status 0
$ reg query HKCU\Software\BookTwo
Unable to find the specified registry key
status 1
```

The two agree in substance and differ in the wording of the messages (a full stop; `ERROR:` and the longer sentence) and in the blank lines I removed: **do not compare tool output text across Windows and Wine; compare behaviour**. The exit status 1 for a missing key is the same.

*Run on Windows 11 (10.0.22631):* Process Monitor's registry events (`RegCreateKey`, `RegSetValue`, `RegQueryValue`, with the key path, the value and a **result** column) are the standard way to watch a program's registry use without a debugger. This is `apisurvey.exe` under `procmon /Quiet /Minimized /BackingFile` (filtered to that process, repeated lines shown once, time stamps and ids left out). Read the registry lines against the source: the key `Ch20` is first *not found* (`NAME NOT FOUND`) and so created, `Answer` is set as `REG_DWORD` 42, `Name` as `REG_SZ`, and the keys are deleted at the end. `Length: 16` for `reverse` is 8 UTF-16 characters including the terminator: the `A` function converted the string to the wide form that the registry stores. The file events are the same program's section 1, and the last lines are section 4 and the DLL of section 5 (the child's exit status 7 is the one in the source). Chapter 26's samples are the kind of program where this view matters.

<!-- run: cat transcripts/sysint-procmon-apisurvey.txt -->
```text
# apisurvey.exe   (Process Monitor, filtered to this process; the child it starts exits with Exit Status: 7)
Process Start       apisurvey.exe
CreateFile          C:\ch20-note.txt  SUCCESS  Disposition: OverwriteIf
WriteFile           C:\ch20-note.txt  SUCCESS  Length: 14
ReadFile            C:\ch20-note.txt  SUCCESS  Length: 14
SetDispositionInformationEx  C:\ch20-note.txt  SUCCESS
CreateFile          C:\ch20-note.txt  NAME NOT FOUND  Disposition: Open
RegCreateKey        HKCU\Software\BookTwo\Ch20  NAME NOT FOUND
RegCreateKey        HKCU\Software\BookTwo  SUCCESS  Disposition: REG_CREATED_NEW_KEY
RegCreateKey        HKCU\Software\BookTwo\Ch20  SUCCESS  Disposition: REG_CREATED_NEW_KEY
RegSetValue         HKCU\Software\BookTwo\Ch20\Answer  SUCCESS  Type: REG_DWORD, Length: 4, Data: 42
RegSetValue         HKCU\Software\BookTwo\Ch20\Name  SUCCESS  Type: REG_SZ, Length: 16, Data: reverse
RegQueryValue       HKCU\Software\BookTwo\Ch20\Answer  SUCCESS  Type: REG_DWORD, Length: 4, Data: 42
RegQueryValue       HKCU\Software\BookTwo\Ch20\Name  SUCCESS  Type: REG_SZ, Length: 16, Data: reverse
RegDeleteKey        HKCU\Software\BookTwo\Ch20  SUCCESS
RegDeleteKey        HKCU\Software\BookTwo  SUCCESS
Process Create      "C:\book2\sysint\apisurvey.exe" child  SUCCESS
CreateFile          .\plug2.dll  SUCCESS
Process Exit        Exit Status: 0
images loaded: apisurvey.exe ntdll.dll kernel32.dll KernelBase.dll advapi32.dll msvcrt.dll sechost.dll bcrypt.dll rpcrt4.dll plug2.dll
```

## 20.6 File and process operations

The file functions are the ones in the traces above: `CreateFileW(name, access, share mode, security, disposition, flags, template)` opens or creates, and returns a `HANDLE` (or `INVALID_HANDLE_VALUE`); `ReadFile`/`WriteFile` move bytes with a handle and a count; `SetFilePointer` moves the position; `GetFileSize`, `GetFileAttributesW`, `DeleteFileW`. In the Wine trace `SetFilePointer` ended in `NtSetInformationFile` and `GetFileSize` in `NtQueryInformationFile`: a file's *position and size are information on the object*, not separate calls.

A process is created with `CreateProcessA/W`: the command line, flags, and a structure that receives **two handles** (process and its first thread) and two ids. `apisurvey` starts a copy of itself with the argument `child`, waits with `WaitForSingleObject` on the process handle (a process is a waitable object), and reads `GetExitCodeProcess`: `status 7`. On Windows we saw the stack of the call: `CreateProcessA` → `CreateProcessInternalA/W` → `NtCreateUserProcess`. A single NT call creates the process. In Wine's trace the same function also opens the executable (`NtOpenFile`, `NtQueryDirectoryFile`) before `NtCreateUserProcess` and `NtResumeThread`: the loader's work, visible.

*Run on Windows 11 (10.0.22631):* in Process Monitor the `Process Create` line of the transcript in section 20.5 shows which program a program starts (the same executable, with the argument `child`), and the child's `Process Exit` carries its status. *Written from documentation, not run:* in Process Explorer the process tree shows parent and child.

## 20.7 DLL loading

A DLL is found and loaded by a **search**. For a name without a path, `LoadLibraryA("plug2.dll")` looks (in the documented default order, "safe DLL search mode" on) in: the directory of the program, the system directory, the Windows directory, the *current directory*, and the directories on `PATH`. Known system DLLs are taken from the system first. The Wine loader trace shows what `apisurvey` loaded and from where (native = a real file; builtin = Wine's):

<!-- run: python3 -I loadtrace.py out/apisurvey.exe | grep native -->
```text
plug2.dll  native  .
```

`plug2.dll` is native and in `.`, the program's own directory.

```text
   LoadLibraryA("plug2.dll")    a bare name: the system searches, in this documented order
   ┌─────────────────────────────────────────────────────────────────────────────────────┐
     1. the directory of the program ──► out/solo/    no plug2.dll here                 ✗
     2. the system directories (and the Windows directory) ──► not there                ✗
     3. the CURRENT directory ────────► out/decoy/   plug2.dll (the decoy)             ✓ loaded
     4. the directories listed in PATH ──► (never reached)
   └─────────────────────────────────────────────────────────────────────────────────────┘
```

Now the instructive experiment. The Makefile builds a copy of the program in `out/solo/` with *no DLL beside it*, and a **decoy**: a different `plug2.dll`, with the same name and export, in `out/decoy/`, that triples instead of doubles. Run the solo copy from the decoy directory, and from its own:

<!-- run: cd out/decoy && ../../winerun.sh ../solo/apisurvey.exe | grep plug2 -->
```text
dll: LoadLibrary("plug2.dll") found it
dll: plug2_twice(21) = 63
dll: loaded from a file called plug2.dll
```

<!-- run: cd out/solo && ../../winerun.sh apisurvey.exe | grep plug2 -->
```text
dll: LoadLibrary("plug2.dll") failed
```

and, on the Windows guest, the same experiment (*run on Windows 11 23H2, 10.0.22631*):

<!-- listing: transcripts/windows-search.txt -->
```text
$ cd decoy   (a plug2.dll that triples is here; solo\apisurvey.exe has no DLL beside it)
$ ..\solo\apisurvey.exe
dll: LoadLibrary("plug2.dll") found it
dll: plug2_twice(21) = 63
dll: loaded from a file called plug2.dll
$ cd solo   (no plug2.dll anywhere on the search path)
$ apisurvey.exe
dll: LoadLibrary("plug2.dll") failed
```

With the decoy in the **current directory**, `LoadLibrary("plug2.dll")` loaded *the current directory's file* (`plug2_twice(21) = 63`, not 42). With no copy anywhere, it failed. This is the mechanism behind **DLL search-order hijacking**: a program that loads a DLL by bare name can be fed a different DLL by whoever controls an earlier place in the search order. The defences are documented: load by a full path, or pass `LoadLibraryEx` flags that restrict the search (`LOAD_LIBRARY_SEARCH_*`), or remove the current directory from the search. For a reverse engineer the other side matters: **a bare DLL name in the strings or imports is a place where the program trusts its environment**.

Two other kinds of loading are *written from documentation, not run*: **delay-loaded imports** (the DLL is loaded at the first call, not at startup; `pe_info.py --imports` prints them with a `delay` prefix) and `LoadLibraryEx` with flags such as `LOAD_LIBRARY_AS_DATAFILE` (map a DLL without running its code, the usual way to read its resources). Process Explorer's DLL view and `ListDLLs` show a live process's modules.

## 20.8 Windows calling conventions, read from compiled code

Chapter 19 saw the convention in a debugger. Here it is in the code a compiler writes. [`samples/conv.c`](samples/conv.c) has seven small functions, compiled **but not linked** for Windows (MinGW-w64 gcc) and, from the same source, for Linux (gcc), both `-O1`. [`show.py`](show.py) prints one function. Six integer arguments:

<!-- run: python3 -I show.py out/conv-win.o six -->
```text
imul	rdx, r8
add	rdx, rcx
imul	r9, qword ptr [rsp + 0x28]
lea	rax, [rdx + r9]
add	rax, qword ptr [rsp + 0x30]
ret
```

<!-- run: python3 -I show.py out/conv-linux.o six -->
```text
imul	rsi, rdx
add	rsi, rdi
imul	rcx, r8
add	rsi, rcx
lea	rax, [rsi + r9]
ret
```

`six(a, b, c, d, e, f)` computes `a + b*c + d*e + f`. On Windows the arguments are `rcx`, `rdx`, `r8`, `r9`, then **the stack**: `e` and `f` are read from `[rsp+0x28]` and `[rsp+0x30]` (above the return address at `rsp` and the 32 bytes of shadow space). On Linux they are `rdi`, `rsi`, `rdx`, `rcx`, `r8`, `r9`: all six in registers.

A caller with five arguments: Windows reserves the shadow space and puts the fifth on the stack at `rsp+0x20`; Linux uses five registers and no stack.

<!-- run: python3 -I show.py out/conv-win.o caller -->
```text
sub	rsp, 0x38
lea	rdx, [rcx + 0x1]
lea	rax, [rcx + 0x4]
mov	qword ptr [rsp + 0x20], rax
lea	r9, [rcx + 0x3]
lea	r8, [rcx + 0x2]
call	ext
add	rsp, 0x38
ret
```

<!-- run: python3 -I show.py out/conv-linux.o caller -->
```text
sub	rsp, 0x8
lea	rcx, [rdi + 0x3]
lea	rdx, [rdi + 0x2]
lea	rsi, [rdi + 0x1]
lea	r8, [rdi + 0x4]
call	ext
add	rsp, 0x8
ret
```

```text
        Microsoft x64                       │       System V AMD64 (Linux)
   ─────────────────────────────────────────┼──────────────────────────────────────────────
   args 1-4 ──► rcx  rdx  r8   r9                 args 1-6 ──► rdi  rsi  rdx  rcx  r8  r9
   args 5...  on the stack, above the 32-byte     args 7...  on the stack
              shadow space: [rsp+0x20] at a call
   caller reserves 32 bytes (shadow space)        no shadow space (a leaf may use the 128-byte red zone)
   callee-saved: rbx rbp rdi rsi r12-r15,         callee-saved: rbx rbp r12-r15
                 xmm6-xmm15
   long = 4 bytes (LLP64)                         long = 8 bytes (LP64)
```

`sub rsp, 0x38` is 32 bytes of shadow space, 8 for the fifth argument and 16 for alignment (`rsp` must be 16-byte aligned at a `call`). Three more differences:

<!-- run: python3 -I show.py out/conv-win.o long_size -->
```text
mov	eax, 0x4
ret
```

<!-- run: python3 -I show.py out/conv-linux.o long_size -->
```text
mov	eax, 0x8
ret
```

**`long` is 4 bytes on 64-bit Windows and 8 on 64-bit Linux** (the Windows data model is called LLP64: only `long long` and pointers are 64 bits). A struct of two 8-byte integers is passed *by reference* on Windows (a pointer in `rcx`) and in two registers on Linux; a struct of two ints (8 bytes) goes in one register on both:

<!-- run: python3 -I show.py out/conv-win.o pair_sum -->
```text
push	rbp
mov	rbp, rsp
and	rsp, -0x10
mov	rax, qword ptr [rcx]
add	rax, qword ptr [rcx + 0x8]
leave
ret
```

<!-- run: python3 -I show.py out/conv-linux.o pair_sum -->
```text
lea	rax, [rdi + rsi]
ret
```

(The extra `push rbp` and `and rsp, -0x10` in the Windows listing come from the compiler's handling of the copy of the struct at `-O1`; they are not part of the convention.) And the **callee-saved registers** differ. `clobber` is an empty function that tells the compiler it destroys `rsi`, `rdi` and `xmm6`:

<!-- run: python3 -I show.py out/conv-win.o clobber -->
```text
push	rdi
push	rsi
sub	rsp, 0x18
movups	xmmword ptr [rsp], xmm6
movups	xmm6, xmmword ptr [rsp]
add	rsp, 0x18
pop	rsi
pop	rdi
ret
```

<!-- run: python3 -I show.py out/conv-linux.o clobber -->
```text
ret
```

On Windows `rsi`, `rdi` and `xmm6` (and `xmm7` to `xmm15`) are *callee-saved*: the function must save and restore them. On Linux they are not, so the same function is just `ret`. This is the practical test for which convention a function uses: **which registers it saves in its prologue**. All of it is the rule of Chapter 6 (a function's convention is read from its first and last instructions), now with the two ABIs side by side; Chapter 22 builds on it.

## 20.9 Observing API interactions

From outside the program, in order of how much they need:
1. **Imports** (static): what it can ask for (Chapter 18, section 20.2).
2. **A tracer**: every call and its arguments. Wine's relay (`apitrace.py`) here. The same tool prints the **text arguments** of the program's calls, which is how you learn the *names* it uses:

<!-- run: python3 -I apitrace.py --strings --only CreateFileW,RegCreateKeyExA,CreateProcessA,LoadLibraryA out/apisurvey.exe -->
```text
KERNEL32.CreateFileW  'C:\ch20-note.txt'
advapi32.RegCreateKeyExA  'Software\BookTwo\Ch20'
KERNEL32.CreateProcessA  ' child'
KERNEL32.LoadLibraryA  'plug2.dll'
```

3. **A loader trace**: which DLLs, from where (`loadtrace.py`, section 20.7).
4. **A debugger with breakpoints on the API**: `cdb`'s stacks of section 20.3.

*Run on Windows 11 (10.0.22631):* **Process Monitor** shows file, registry, process and thread events with a *Result* column (`SUCCESS`, `NAME NOT FOUND`, `ACCESS DENIED`) for any program, with filters; a program that "looks in several places before it finds a file" shows as several `NAME NOT FOUND` lines and one `SUCCESS`: [Chapter 21](../21-investigating-windows-applications/README.md) shows `host.exe` searching for a missing `helper.dll` that way. *Written from documentation, not run:* **API Monitor**-class tools log calls with decoded arguments. The `apitrace.py --strings` output above is the same information, at a smaller scale and for a program you can run under Wine.

## 20.10 Guided exercises

Write your finding for each in a few lines, with the command that shows it, before you check [the answers](../../exercises/solutions/README.md). `make` builds `out/`.

1. **Which NT call?** With `apitrace.py`, find which NT functions `ReadFile` and `GetFileAttributesW` end in. What do the two NT names tell you about *what the operation is*?
2. **Same object, two handles.** Which two lines of `apisurvey`'s output prove that a duplicated handle is a second handle to the same open file, and what does `ntdirect` show about using a closed handle?
3. **The registry from outside.** Run the four `reg` commands of `regdemo.sh` (Wine) and say what the status and the message are for the missing key. Then name the NT functions that `RegSetValueExA` and `RegDeleteKeyA` reach (Wine's trace).
4. **Search order.** Run the solo copy of `apisurvey` from `out/decoy` and from `out/solo`. Which DLL is loaded each time, what does `plug2_twice(21)` return, and which directory made the difference?
5. **Two conventions.** In `conv-win.o`, where are the fifth and sixth arguments of `six` at function entry, and what is `sizeof(long)`? Give the same facts for `conv-linux.o`.
6. **Callee-saved.** From `clobber` in the two objects, which registers does Windows require a function to save that Linux does not?

## 20.11 Independent challenge: `unknown20.exe`

`out/unknown20.exe` is yours (stripped); `samples/unknown20.c` is the answer key and the checker's reference. Make the **interface table** of Chapter 13 for it, for Windows: every **environment variable** it reads, **registry key and value** it reads, **file** it creates and what it writes, **named object** it creates and what that does to a second copy, **DLL** it loads and under what condition, and every **exit status**. Use `apitrace.py` (`--strings` shows the names), `loadtrace.py`, and runs with different environment values and with the registry value present and absent (`reg add HKCU\Software\BookTwo\Unknown /v Mode /t REG_SZ /d verbose /f` under `./winerun.sh reg ...`). Say for each row what evidence you have, and mark what you could not exercise. Then read the source and mark what you missed.

## 20.12 Documentation exercise

1. In Microsoft's documentation for `LoadLibrary` / "Dynamic-link library search order", find the order for a name with no path and the flag that removes the current directory from it. Check the claim "the current directory is searched" against section 20.7's experiment.
2. In the documentation of `CreateFile`, find what `CREATE_ALWAYS` does when the file exists, and what `GetLastError()` returns then. Verify on a small program of your own (or by adding a line to `apisurvey`).
3. In `winnt.h` or the registry documentation find the numeric values of `REG_SZ` and `REG_DWORD`, and check them against `apisurvey`'s output (1 and 4).

## 20.13 Summary

- A Windows program calls DLL functions: `KERNEL32` and `ADVAPI32` (names), `KERNELBASE` (most of the work), `NTDLL` (the system-call stubs and the NT vocabulary), `win32u` (the window system's stubs). The service numbers change between versions, so the DLL is the stable interface.
- A Win32 call is mostly a wrapper over one or a few NT calls; Win32 errors are translated NT statuses.
- Handles are table indexes into the kernel's objects; a duplicate is another handle to the same object. Registry keys, files, processes and events are all handles.
- A bare DLL name is a trust decision: the search order includes the current directory, and a decoy there wins.
- The Microsoft x64 convention (four register arguments, shadow space, callee-saved `rsi`, `rdi`, `xmm6`-`xmm15`, 32-bit `long`) is read from the prologue and the call sites.
- Observation: imports, a tracer, a loader trace, a debugger; Wine's tracers and WinDbg's breakpoints show the same layering.

**What to carry forward.** Chapter 21 uses this vocabulary on applications with windows and message loops. Chapter 22 compares the two ABIs and the two loaders directly, using the listings of section 20.8. The interface table of the challenge is the template for Chapter 24's protocols and Chapter 26's difficult samples.

## 20.14 The programs and commands behind the pinned output

`make` builds `out/` (MinGW-w64 gcc 13-win32, `-O0`, `conv` at `-O1`; Linux gcc for `conv-linux.o`). `make test` runs [`check_ch20.py`](../../exercises/solutions/ch20/check_ch20.py) and the prose check; `make readme` regenerates this file from `README.tmpl.md`; `make windows` re-captures `transcripts/` on a Windows guest you provide (set `WINSSH`, `WINSCP` and `WINDEST` as described in `../18-building-a-windows-analysis-environment/winvm.py`; nothing about the guest is stored in the repository, and everything the capture creates lives in `C:\book2\ch20` on it; the system-DLL stacks need the guest to reach Microsoft's symbol server). Wine runs headless (`xvfb-run`, or without a display) in a private prefix. Edit the template, not the README: the README is generated.
