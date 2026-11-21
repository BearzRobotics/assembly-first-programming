set breakpoint pending on
break plug_scale
continue
bt 2
info sharedlibrary plug
p calls
finish
continue
p calls
