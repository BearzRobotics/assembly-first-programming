# base.gdb - set $base to the address where the program's own file starts in memory (the load address of a position-independent program).
# Source it after the process exists (after starti or a breakpoint). A file address plus $base is the address in the running process.
python
import gdb, os, re
out = gdb.execute("info proc mappings", to_string=True)
exe = os.path.realpath(gdb.selected_inferior().progspace.filename)
starts = [int(m.group(1), 16) for m in re.finditer(r"^\s*(0x[0-9a-f]+)\s+0x[0-9a-f]+\s+0x[0-9a-f]+\s+0x[0-9a-f]+\s+\S+\s+(\S+)\s*$", out, re.M)
          if os.path.realpath(m.group(2)) == exe]
gdb.execute("set $base = %d" % min(starts))
end
