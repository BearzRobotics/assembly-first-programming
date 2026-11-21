# Chapter 10, exercise 6 - a header on the wire

```console
$ python3 urlflow.py send -H 'X-Lab: 1'
sendto was asked to send 98 bytes:
  "GET /hello.txt HTTP/1.1\r\nHost: 127.0.0.1:18097\r\nUser-Agent: curl/8.23.0\r\nAccept: */*\r\nX-Lab: 1\r\n\r\n"
```

The request grew from 88 to **98** bytes: exactly `len("X-Lab: 1") + 2` = 8 + 2 = **10**, the header text plus the carriage return and line feed that end every HTTP header line. The new header is placed **after** curl's own three (`Host`, `User-Agent`, `Accept`) and before the blank line. So the data path of `-H` ends in the same heap buffer as everything else in the request: the function chain of §10.7 is unchanged. `check_ch10.py` checks the lengths and the position.
