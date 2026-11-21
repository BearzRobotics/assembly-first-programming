# Chapter 5, exercise 4: a virtual call

`nm out/shapes` gives `_ZTV6Circle` at `0x402058`. The words there (readable with `objdump -s --start-address=0x402058 --stop-address=0x402080 out/shapes`) are:

| Address | Content | What it is |
|---|---|---|
| `0x402058` | `0` | offset-to-top |
| `0x402060` | `0` | the RTTI pointer (null: built with `-fno-rtti`) |
| `0x402068` | `0x4014c0` | `Circle::~Circle()` (complete object destructor) |
| `0x402070` | `0x4014e8` | `Circle::~Circle()` (deleting destructor) |
| `0x402078` | `0x4013ca` | `Circle::area() const` |

Every `Circle` holds `0x402068`, the address of the first *function* slot (that is the `PTR__Circle_00402068` of the decompiler). The slot at `0x10` from it is `0x402078`, whose content is `0x4013ca`, the address of `area`. The first two slots are the two destructors, which is why the first user-declared virtual function is at offset `0x10`.
