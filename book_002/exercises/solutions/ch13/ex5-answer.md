# Chapter 13, exercise 5: one request, two clients

Through `recproxy.py` (listening on 18314, forwarding to the server on 18313), the request line and headers each client sent:

| | `fetchsample` | curl 8.23.0 |
|---|---|---|
| request line | `GET /hello.txt HTTP/1.0` | `GET /hello.txt HTTP/1.1` |
| `Host:` | `localhost` | `127.0.0.1:18314` (the name *and the port* that were typed) |
| `User-Agent:` | **none** | `curl/8.23.0` |
| `Accept:` | **none** | `*/*` |

`fetchsample` sends only the one header HTTP/1.0 servers commonly want; curl sends four lines. The request line differs in its version,
which also decides whether the connection stays open (1.1) or closes after the response (1.0). A server that logged the headers
could tell the two clients apart at once, which is how a protocol reverse engineer tells *what* is talking. `check_ch13.py` parses
both requests from the proxy log.
