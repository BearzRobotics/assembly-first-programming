break *0x40112a
commands
silent
end
break *0x401139
commands
silent
end
run
printf "before the first call: the GOT slot holds %#lx\n", *(long*)0x403318
continue
printf "after  the first call: the GOT slot holds a libc address: %s\n", (*(long*)0x403318 >> 40) == 0x7f ? "yes" : "no"
info symbol *(long*)0x403318
kill
