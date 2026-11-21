# Chapter 24, exercise 1: four unknown files

```console
$ for f in out/demo/unknown/*.bin; do printf '%s  ' $f; head -c 6 $f | xxd -p; done
```

| file | first bytes | what it is | evidence |
|---|---|---|---|
| a.bin | `5a504b020100` | **ZPK, version 2** (byte 3 is `02`; flags `01 00`) | `ZPK` magic; `zpk.py out/demo/unknown/a.bin` parses it |
| b.bin | `d75153420d0a` | **neither** a known file to `file` (`data`): it is QSB (the challenge format) | `file -b` says `data`; the magic `d7 'QSB' 0d 0a` |
| c.bin | `1f8b08000000` | **gzip** | `1f 8b 08`; `file` says gzip compressed data |
| d.bin | `7f454c460201` | **ELF**, 64-bit, little endian | `7f 45 4c 46 02 01`; `file` says ELF 64-bit LSB |

(a.bin is `out/wild.zpk`, b.bin `mystery1.qsb`, c.bin a gzip of `notes.txt`, d.bin a copy of `zpkw`.)
