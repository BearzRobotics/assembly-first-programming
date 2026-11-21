set print frame-arguments none
# stop on the very first instruction of triple(1)
break *triple
continue
x/3i $pc
p/d $rcx
x/gx $rsp
x/i *(long *)$rsp
# run the prologue: push rbp ; mov rbp,rsp
stepi
stepi
x/2gx $rbp
bt
finish
