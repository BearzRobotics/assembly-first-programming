# Chapter 21, exercise 1: which NT call?

`python3 -I apitrace.py --only ReadFile,GetFileAttributesW out/apisurvey.exe` (Wine): `ReadFile -> NtReadFile` and `GetFileAttributesW -> NtQueryAttributesFile`. The names say what the operation is: reading is a data transfer on an open handle; asking for a file's attributes is a *query* by name, without a handle (the query takes a path and returns information, and does not open the file).
