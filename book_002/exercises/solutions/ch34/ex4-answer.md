# Chapter 34, exercise 4 — observe the API calls (milestone M4)

`cd out/lab && python3 ../../apitrace.py --only GetPrivateProfileStringA,GetPrivateProfileIntA,RegGetValueA,CreateFileA,ReadFile,LoadLibraryA,GetProcAddress stockroom.exe report`
(Wine's `+relay` call tracer: Chapter 20). Result (claim C15): the program itself calls `GetPrivateProfileStringA` 3 times, `GetPrivateProfileIntA` twice, `RegGetValueA` once, `CreateFileA` once (the data file) with
`ReadFile` once, `LoadLibraryA` once and `GetProcAddress` once. Below `CreateFileA` Wine's layers end in `ntdll.NtCreateFile`; below `RegGetValueA` in `ntdll.NtOpenKeyEx`: the shape Windows has too, with Wine's names.
Not run: Process Monitor on Windows (it would show the same file and registry accesses, plus the failed ones of the loader): written from documentation only.
