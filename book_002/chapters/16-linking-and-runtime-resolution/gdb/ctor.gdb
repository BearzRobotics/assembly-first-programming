break before_main
commands
silent
python
f = gdb.newest_frame(); names = []
while f is not None and len(names) < 4:
    names.append(f.name()); f = f.older()
print("the constructor was called from: " + " <- ".join(names))
end
end
run
kill
