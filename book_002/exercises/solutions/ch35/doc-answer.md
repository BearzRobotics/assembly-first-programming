# Chapter 35, documentation exercise — where does `GetPrivateProfileStringA` look for its file?

Source: the Microsoft documentation of `GetPrivateProfileStringA` (`MicrosoftDocs/sdk-api`, `winbase/nf-winbase-getprivateprofilestringa.md`, parameter `lpFileName`), read in this session: "The name of the initialization file. If this parameter does not
contain a full path to the file, the system searches for the file in the Windows directory." The program's string is `.\stockroom.ini`; the decompilation shows the leading `.\`.
Experiment (`iniprobe.c`, claim C16): the same call with `stockroom.ini` finds nothing in the current directory (the program prints the default), with `.\stockroom.ini` it finds the file. This is **Wine's** behaviour, which agrees with the documentation; on Windows it was not run.
Consequence for a reader of the program: the working directory is part of its input.
