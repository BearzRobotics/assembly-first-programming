# Chapter 9, exercise 4: the chunks

`./labserver.sh ./gdbb.sh gdb/s5-callback.gdb out/curl-stripped -s -o /dev/null http://127.0.0.1:18087/big.bin` shows **7** calls: six of 16,384 bytes and one of 1,696 (6 x 16,384 + 1,696 = 100,000).

**Why:** libcurl passes downloaded data to the write callback in pieces of at most `CURL_MAX_WRITE_SIZE`, which `include/curl/curl.h` defines as 16,384 (16 KiB). That is a documented upper bound on the size of a *call*; the library may deliver less in one call (a network read can return a short piece), and with this local transfer it happened to deliver full chunks. The last call carries the remainder.
