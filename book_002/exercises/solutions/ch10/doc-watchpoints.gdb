set debuginfod enabled off
set pagination off
set startup-with-shell on
break *0x401405
run < samples/records.txt > /dev/null
set $a = $rsp
eval "awatch *(char*)%#lx", $a
eval "awatch *(char*)%#lx", $a+8
eval "awatch *(char*)%#lx", $a+16
eval "awatch *(char*)%#lx", $a+24
eval "awatch *(char*)%#lx", $a+32
continue
