# Exercise 5: which changes break which users?

Within ABI version 1, an existing program (already compiled) must keep working with the new library.

| change | compatible? | why |
|---|---|---|
| add a function (`ztimer_reschedule`) | **yes** | old programs do not call it; a **new version node** (`ZTIMER_1.1`) in the version script keeps the old symbols at `ZTIMER_1.0`; the minor number grows |
| rename a function | **no** | an old program asks the dynamic linker for the old name and fails to start |
| add a field to `ztimer_handle` | **no** | the handle is passed **by value**: its size is part of the calling convention; an old program passes 8 bytes and the library reads more |
| change a code (`ZTIMER_ERR_STALE` from -3 to -5) | **no** | old programs compare against the number they were compiled with |
| `ztimer_cancel` answers `ZTIMER_ERR_ARG` instead of `ZTIMER_ERR_STALE` for a slot number out of range | **no** (behaviour) | the header says "never existed" is `STALE`; a program relying on it changes behaviour without any link error: the worst kind |
| a faster heap inside | **yes** | nothing visible changes |

The layout and codes are checked mechanically: `accept.py` compiles a file of static assertions against the header (`sizeof(ztimer_handle)
== 8`, the field offsets, the four codes), and with an extra field in the handle, or a changed code, the compilation fails.

```values
handle_with_extra_field_compiles = no
changed_code_compiles = no
unchanged_header_compiles = yes
```
