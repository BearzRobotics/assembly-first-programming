# Chapter 10, exercise 2 - the `file` protocol

```console
$ python3 ptrtable.py find file | grep Curl_protocol_file
  slot 0xbd780 (.data.rel.ro); the next slot holds 0xbd3c0  .data.rel.ro: Curl_protocol_file
$ python3 ptrtable.py dump 0xbd3c0 17
  [ 0] +0x00  0x71880  text: file_setup_connection
  [ 1] +0x08  0x710a0  text: file_do
  [ 2] +0x10  0x71050  text: file_done
  [ 3] +0x18  NULL
  [ 4] +0x20  0x71980  text: file_connect
  [ 5] .. [10]        NULL
  [11] +0x58  0x71930  text: file_disconnect
  [12] .. [16]        NULL
```

The scheme entry for `"file"` is the slot at `0xbd780` (the other three slots that point at the string are a description table, a record that points into `.bss`, and a list of names); its second slot points at a table of **17 slots, 5 filled**: slots 0, 1, 2, 4 and 11. The `do_it` of `file` sits in **slot 1**, the same position as HTTP's `Curl_http`: that is what makes it a vtable. The transfer state machine does not know which protocol it is running; it calls slot 1. The filled slots differ: `file` has a `connect` (slot 4) and a `disconnect` (slot 11) that HTTP lacks, and has none of HTTP's poll or response slots (8, 10, 12, 13, 16). `check_ch10.py` re-derives the table.
