# Analyst's working notes (analysis room only: these never cross the wall)

- Range handling in the tool: the code that builds the `Range:` header is reached from the request builder; the string `Range: bytes=%s` is in the binary.
- For file:// URLs a different function parses the same text: `Curl_range` (0x8ac50 in the file; the unstripped sibling build names it), 0x139 bytes, it calls `curlx_str_number`.
- Strings in the binary near it: "bad range specification", "range overflow", "range end/step overflow". I have not seen the first two on screen.
- TODO: find out what the tool does with `-r` twice (later chapters).
