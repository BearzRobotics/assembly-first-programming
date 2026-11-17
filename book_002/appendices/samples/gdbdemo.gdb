set pagination off
set confirm off
set debuginfod enabled off
set disassembly-flavor intel
break sum
run
bt
x/3i $pc
info registers rip
display/i $pc
stepi
undisplay 1
info breakpoints
finish
print $rax
