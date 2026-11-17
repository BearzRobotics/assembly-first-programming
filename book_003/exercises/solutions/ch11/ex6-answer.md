# Exercise 6: how many requests?

`ex6_counts` prints 2048 requests for 1 MiB in 512-byte reads and 16 for 128 KiB reads (2048 / 128). The kernel's page cache and the device's
queue hide the cost at this scale, but the request count is what a device with a per-request cost (a network disk, a spinning disk's seek) sees.
