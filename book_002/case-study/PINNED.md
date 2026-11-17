# What is pinned, and how it was checked

| | |
|---|---|
| Program | curl and libcurl |
| Version | **8.23.0** (released 2026-10-14) |
| Download | <https://curl.se/download/curl-8.23.0.tar.gz> |
| sha256 | `e3de77cfa6367083c776a26647fc9f633b538c06c3baa73d931a252ac8f72b49` (the value published on <https://curl.se/info>, and the value of the file downloaded; `make` checks it before unpacking) |
| Signature | `curl-8.23.0.tar.gz.asc` from the same directory, made with the RSA key `27ED EAF2 2F3A BCEB 50DB 9A12 5CC9 08FD B71E 12C2`. Checked with `gpg --verify` against the key file at <https://daniel.haxx.se/mykey.asc>: **"Good signature from Daniel Stenberg"**. gpg also printed `This key is not certified with a trusted signature`: that means this machine had no web of trust to link the key to its owner, so the signature proves the tarball matches the key published on the author's own site, not more. The sha256 on curl.se is the check `make` repeats. |
| Compiler | gcc 15.2.0 (Ubuntu 26.04), x86-64; no `-march` flags |
| Source revision | the release tarball (no git revision is needed: the tarball is the revision) |
| Build | three variants, out of tree, static libcurl linked into the `curl` tool, HTTP and FILE only, no TLS, no compression, no IPv6, no threaded resolver: see the Makefile's `CONFIGURE_FLAGS` and `README.md` |

## Why these configure flags

- `--without-ssl` and no other libraries: nothing to download or pin besides curl itself, and the program that remains is the part this book can follow end to end. **The price:** this curl cannot speak `https://`. Chapter text must say so; Windows and TLS are out of scope for this build.
- `--disable-threaded-resolver --disable-ipv6`: name resolution is a plain `getaddrinfo` call in the same thread, so one transfer is one thread, and `strace` and a debugger see a single flow.
- `--disable-shared --enable-static`: libcurl is inside the `curl` binary. Without it, `curl` would be a thin program calling into `libcurl.so`, and every investigation would have two binaries.
- Everything protocol-shaped except `file` and `http` is switched off (FTP, LDAP, RTSP, DICT, TELNET, POP3, IMAP, SMTP, GOPHER, MQTT, TFTP, SMB), plus NTLM, HSTS, Alt-Svc, WebSockets, Unix sockets, the built-in manual.
