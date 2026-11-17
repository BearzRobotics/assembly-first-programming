# the call to WriteFile in main: 0x1400015d0 is the "call *%rax" after the arguments were loaded
break *0x1400015d0
continue
p/d $r8
x/s $rdx
x/gx $rsp+0x20
stepi
x/gx $rsp
x/gx $rsp+0x28
bt 2
