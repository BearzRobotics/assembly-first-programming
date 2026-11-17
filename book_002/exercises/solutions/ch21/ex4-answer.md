# Chapter 21, exercise 4 — the dependency chain

Static (import tables, `pe.py imports`): `host.exe` -> `KERNEL32.dll`, `msvcrt.dll`. `plugin.dll` -> `helper.dll`, `KERNEL32.dll`, `msvcrt.dll`. `helper.dll` -> `KERNEL32.dll`, `msvcrt.dll`.
Dynamic: `host.exe` calls `LoadLibraryA(argv[1] or "plugin.dll")` and `GetProcAddress(mod, "plugin_name")` and `"plugin_run"` (strings found with `strings -a out/host.exe | grep plugin`).

    host.exe --static--> KERNEL32, msvcrt
       `-- LoadLibraryA("plugin.dll") (dynamic) --> plugin.dll --static--> helper.dll (helper_scale)

With `helper.dll` removed from the directory (a copy of `out/` without it), under Wine: `host.exe` prints `cannot load plugin.dll` and exits with status 2: `LoadLibraryA` fails because a static dependency of the plugin cannot be found, though the plugin file itself is there. `check_ch21.py` repeats the experiment.

On Windows 11 23H2 (build 10.0.22631.6199): the same two outcomes (`windows/host.txt`): with `helper.dll` `plugin adder: run(2, 3) = 53`, exit 0; without it `cannot load plugin.dll`, exit 2. WinDbg's console debugger (`cdb -G -g host.exe`) lists the module loads in this order (`windows/modload.txt`): `host.exe`, `ntdll.dll`, `KERNEL32.DLL`, `KERNELBASE.dll`, `msvcrt.dll`, `plugin.dll`, `helper.dll`: the plugin is mapped first and its dependency after it.
