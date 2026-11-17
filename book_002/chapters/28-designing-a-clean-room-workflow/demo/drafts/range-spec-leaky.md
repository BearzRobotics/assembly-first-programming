# curl -r: draft 0 (analyst, NOT for the implementer)

`curl -r ARG URL` sends `Range: bytes=ARG`. The work is done by `Curl_range` at 0x8ac50, which begins:

```
   8ac50:	endbr64
   8ac54:	push   r14
   8ac56:	push   rbx
```

and a parameter called param_1 holds the connection. An all-digit ARG gets a minus sign appended.
