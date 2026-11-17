# Exercise 3: DNS on the wire

`ex3_dns_hex.py 19530` prints the response to the query for `mail.example.test`:

```text
0000  12 34 81 80 00 01 00 01 00 00 00 00 04 6d 61 69
0010  6c 07 65 78 61 6d 70 6c 65 04 74 65 73 74 00 00
0020  01 00 01 c0 0c 00 01 00 01 00 00 01 2c 00 04 0a
0030  01 02 04
```

- Header (offsets 0 to 11): id `12 34` (our query's), flags `81 80` (response, recursion desired, recursion available,
  rcode 0), one question, one answer.
- Question (12 to 34): the name as labels, `04 mail 07 example 04 test 00`, then type `00 01` (A) and class `00 01` (IN).
- Answer, starting at offset 35 (0x23): `c0 0c` is a **pointer** to offset 12, where the name already is. Then type `00 01`,
  class `00 01`, then the **ttl** at offsets 0x29 to 0x2c: `00 00 01 2c` = 300 seconds. rdlength `00 04`, and the IPv4
  address at 0x2f to 0x32: `0a 01 02 04` = 10.1.2.4.
