# Independent challenge: `imgtool stat`

`python3 challenge_accept.py`:

```text
unpatched reference, 44 stat cases : 0 pass (every case must fail: stat does not exist yet)
patched, 44 stat cases            : 44 pass
patched, 154 old cases             : 154 pass
```

`challenge-stat.patch` adds the command (`type`, `size`, `first cluster`, `clusters`, `fragments`) to the reference: a function that
walks a chain and counts the clusters and the runs of consecutive clusters, and the option table entry. The expected numbers come from the
fixture builder's record of the clusters it allocated (`manifest.json`, key `chains`), so they test the reader against the *writer*. The
FAT12/16 root directory has no clusters (`first cluster: 0`); the FAT32 root is a chain like any other directory.
