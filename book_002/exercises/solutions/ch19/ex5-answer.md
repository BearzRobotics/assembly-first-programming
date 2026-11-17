# Chapter 19, exercise 5: the DLL's counter

`gdb/s5-dll.gdb` on `host.exe`: `calls` is 0 at the first stop in `plug_scale (x=4)` and 1 at the second (`x=5`); `finish` shows `Value returned is $2 = 41` (4*10 + 1), and `./winerun.sh out/host.exe` prints `host: scale(4)=41 scale(5)=52`. The function appears in `plug.dll`'s own `.pdata` (`python3 -I unwind.py out/plug.dll plug_scale`): every DLL carries its own unwind tables. On Windows (`transcripts/windows-dll.txt`): `sxe ld:plug` stops at the load, `bu plug!plug_scale` resolves after it.
