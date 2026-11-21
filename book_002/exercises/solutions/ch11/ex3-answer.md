# Chapter 11, exercise 3 - count the calls

```console
$ python3 ex3-callsites.py
45 direct calls of curl_url_set, in 16 functions:
  Curl_connect, Curl_getinfo, Curl_http, Curl_http_follow, Curl_peer_from_url, add_file_name_to_url, config2setopts, create_single, fwrite_xattr, get_url_file_name, glob_url, ipfs_url_rewrite, parse_proxy, start_req, tool_header_cb, writeString
```

**45 call sites in 16 functions** (the answer key's names; in the stripped program they are `FUN_...`). None is reached through a pointer: `addrtaken.py` shows that `curl_url_set`'s address is never loaded with `lea` and is in no relocation, so every use is a direct call. A function that is only ever called directly is the easy case; it is also a **hub** (a function used from many places is usually a library-style helper, and finding all its callers is how you see what a program uses it for: here, the URL being rewritten, a redirect being followed, a filename being extracted). Two of the callers, `Curl_http_follow` and `Curl_http`, are the HTTP protocol's own functions: even the code that builds the request parses URLs.
