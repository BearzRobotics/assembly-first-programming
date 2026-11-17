# Exercise 2: decode the protective MBR by hand

Sector 0 of `out/gpt.img`, bytes 446-461 (the first partition entry): `00 00 02 00 ee 14 10 04 01 00 00 00 ff ff 00 00`.

- `00` status (not bootable); `00 02 00` the first sector in CHS: head 0, sector 2, cylinder 0 (LBA 1 is the second sector of the first track);
- `ee` the type: "GPT protective", which tells an old tool that the whole disk is in use so that it will not repartition it;
- `14 10 04` the last sector (LBA 65535) in CHS: head 0x14 = 20, sector 0x10 = 16 (the low six bits of the middle byte), cylinder 4 (the top two bits of the middle byte are cylinder bits 8-9, here 0, and the last byte holds the low eight). On a disk too big for CHS (more than about 8 GiB with the usual 255 heads and 63 sectors) tools write `ff ff ff` here;
- `01 00 00 00` first LBA = 1; `ff ff 00 00` size = 65,535 sectors = the whole disk except sector 0.
The signature `55 aa` at bytes 510-511 follows. `check_ch11.py` decodes the same bytes from the image.
