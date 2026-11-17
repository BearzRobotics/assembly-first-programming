# Independent challenge: the thermometer

`challenge_thermo.zig` holds the solution and its three tests (`zig build test`). The points that matter:

- **The transaction** is a write of the pointer byte (selecting register 0), a *repeated start* and a read of two bytes: the first is acknowledged, the **last is not** (that is how a master says "enough").
- **The conversion**: the two bytes are one big-endian 16-bit value. The temperature is 12 bits, two's complement, left-justified: so reinterpret as a *signed* 16-bit number and shift right by four **arithmetically** (`>>` on a signed integer in Zig is arithmetic), which keeps the sign. `0x1910` is 401 (25.0625 C); `0xFA80` is -88 (-5.5 C). A logical shift gives 4,056 for the second: a thermometer that reads +253 C on a cold morning.
- **A missing chip must be an error**, not a zero: each `writeByte` reports whether the device acknowledged, and the third test has the chip answer at another address.
