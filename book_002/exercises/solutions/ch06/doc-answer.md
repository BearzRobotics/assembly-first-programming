# Chapter 6, documentation exercise - `createBookmark`

In the Ghidra API javadoc (`docs/GhidraAPI_javadoc.zip`), the page of `ghidra.program.flatapi.FlatProgramAPI` (which `GhidraScript` inherits) says:

> `createBookmark(Address address, String category, String note)` - Creates a NOTE bookmark at the specified address. NOTE: if a NOTE bookmark already exists at the address, it will be replaced. This is intentional and is done to match the behavior of setting bookmarks from the UI.

So **a second bookmark at the same address replaces the first**; it does not add a second one (and the `category` may be `null`). Verification (`check_ch06.py`): create `First` and then `Second` at `0x401220` with `ReBookmark.java`; the listing shows `1 bookmarks` and the category is `Second`. Consequence for an investigation: if you want two notes about one place, use two addresses, or put both in one comment.
