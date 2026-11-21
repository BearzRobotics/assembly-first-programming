# Chapter 14, exercise 6: the cost of `malloc`

```console
$ strace -e trace=brk,mmap,munmap ./out/memuser 2>&1 >/dev/null
$ ltrace -e malloc+free+mmap+munmap ./out/memuser
```

- `malloc(100)` is the first allocation, so the library **creates the heap**: `brk(NULL)` (where does the data segment end?) and a second
  `brk` that moves the end up by **135168 bytes** (132 KiB). The 100 bytes come out of that area; the kernel is not asked again for
  small requests.
- `malloc(1048576)` is above the library's mapping threshold, so it is its own **`mmap` of 1052672 bytes**: the request plus **4096**
  (one page, for the allocator's bookkeeping), and `free` of it is an immediate `munmap`.

`check_ch14.py` reads the two `brk` results and the `mmap` size from a real run.
