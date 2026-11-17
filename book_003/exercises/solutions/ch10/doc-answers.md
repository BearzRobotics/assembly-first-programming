# Documentation exercise

1. `man 2 open`, O_EXCL: "When used in conjunction with O_CREAT, if the pathname already exists, then open() will fail with the error EEXIST."
   "...If the final component of the pathname is a symbolic link, then the open fails with the error EEXIST, regardless of the
   contents of the symbolic link." Experiment (checked by `check_ch10.py`): `O_CREAT|O_EXCL` on a path that is a dangling symbolic link fails with
   EEXIST, while `O_CREAT` alone would have created the file the link points at.
2. `man 2 getdents`: the `d_type` field may be `DT_UNKNOWN` on file systems that do not fill it in, so portable code falls back to `statx`.
   `sys.DirIter` returns the kind and the programs here use `statx` (they need the mode anyway). On this machine `DT_UNKNOWN` was not seen
   (btrfs and ext4 fill it in); the chapter says so.
3. `man 2 statx`: `stx_size` for a directory is file-system specific, which is why `zls` prints `-` for directories.
