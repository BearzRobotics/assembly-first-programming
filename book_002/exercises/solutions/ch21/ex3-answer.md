# Chapter 21, exercise 3: the registry from outside

`./regdemo.sh` (Wine's `reg.exe`): add, query and delete succeed (status 0); querying the deleted key prints `Unable to find the specified registry key` and returns status 1 (on Windows: `ERROR: The system was unable to find the specified registry key or value.`, also status 1: `transcripts/windows-reg.txt`). In Wine's trace `RegSetValueExA` reaches `NtSetValueKey`, and `RegDeleteKeyA` reaches `NtOpenKeyEx`, `NtDeleteKey`, `NtClose` (open the key, delete it, close the handle).
