# Chapter 16: Python's open() wraps the same system calls; failures are exceptions that carry errno.
import errno, os
data = bytes((97 + i % 26) for i in range(10000))
with open("/tmp/ch16_py.txt", "wb") as f:
    f.write(data)
with open("/tmp/ch16_py.txt", "rb") as f:
    back = f.read()
print("Python: read back", len(back), "bytes with f.read()")
with open("/tmp/ch16_py.tmp", "wb") as f:
    f.write(data); f.flush(); os.fsync(f.fileno())
os.replace("/tmp/ch16_py.tmp", "/tmp/ch16_py2.txt")
print("Python: write, flush, fsync, then os.replace (the save recipe of Section 16.7) worked")
try:
    open("/no/such/file")
except OSError as e:
    print("Python: open('/no/such/file') ->", type(e).__name__, "errno", e.errno, errno.errorcode[e.errno], "-", e.strerror)
