# curl -r: draft 1 (analyst)

The routine that handles ranges for the tool first tests a flag byte at offset 0x9b9 of the connection structure; if it is set and the range
pointer at offset 0x828 is not null, it parses the text with two calls to the same number reader, then compares the two results.
