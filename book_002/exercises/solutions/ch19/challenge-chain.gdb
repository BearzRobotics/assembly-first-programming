# crashme.exe is stripped. The entries of stage_c, stage_b and stage_a come from .pdata (python3 -I unwind.py out/crashme.exe):
# 0x14f5, 0x1566 and 0x1584. With argument 0 the program runs normally and calls them in the order stage_a, stage_b, stage_c.
tbreak *0x140001584
tbreak *0x140001566
tbreak *0x1400014f5
continue
x/gx $rsp
continue
x/gx $rsp
continue
x/gx $rsp
