# Exercise 1: the table of headers (spoilers)

| File | Version | Flags | Channels | Records declared | Records present |
|---|---:|---:|---:|---:|---:|
| `kettle_v1.sgl` | 1 | 0 | (none stored) | 31 | 31 |
| `pump_v1.sgl` | 1 | 0 | (none stored) | 41 | 41 |
| `greenhouse_v2.sgl` | 2 | 0 | 3 | 45 | 45 |
| `greenhouse_v2f.sgl` | 2 | 1 | 3 | 45 | 45 |
| `lab_v3.sgl` | 3 | 0 | 2 | 51 | 51 |
| `lab_v3z.sgl` | 3 | 1 | 2 | 51 | 51 |
| `corrupt_v2.sgl` | 2 | 0 | 3 | 45 | 45 |
| `truncated_v1.sgl` | 1 | 0 | (none stored) | 31 | 25 |

`truncated_v1.sgl` declares more records than it holds: 212 bytes = 12 + 8 × 25 [C06]. The version is byte 4 and the flags byte 5 in every file [C01]; the count is at offset 6 (16 bits) in version 1 [C02], at offset 12 (32 bits) in version 2 [C07], in the META chunk in version 3 [C13]; the channels are byte 6 of version 2 [C07] and the first byte of the CHAN chunk in version 3 [C13]. The checker computes the table from the files and compares it with this one.
