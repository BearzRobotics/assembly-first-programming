/* zpkw.c - the writer of the ZPK archive format (the answer key of Chapter 24: the reader gets only the stripped binary).
 *
 *   usage: zpkw [-2] OUT FILE...
 *
 * ZPK ("zip, but pocket-sized") is a format invented for this book. Layout, all in this file:
 *   header, 16 bytes:  "ZPK", version (1 or 2), flags (u16 LE; bit 0 = entries carry a time stamp, set in version 2),
 *                      entry count (u16 LE), total file length (u32 LE), CRC-32 of bytes 16..end (u32 LE)
 *   entry:             name length (u8), name, method (u8: 0 stored, 1 run-length), [version 2: mtime (u32 LE)],
 *                      raw length (u32 BIG endian), stored length (u32 BIG endian), CRC-32 of the raw data (u32 LE), stored data
 *   run-length method: pairs (count u8 in 1..255, byte); chosen only when it is strictly smaller than the raw data.
 * The time stamp of every entry is the environment variable ZPK_MTIME (decimal), default 1700000000. */
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

static uint32_t crc_table[256];

static void crc_init(void)
{
    for (uint32_t n = 0; n < 256; n++) {
        uint32_t c = n;
        for (int k = 0; k < 8; k++)
            c = (c & 1) ? 0xEDB88320u ^ (c >> 1) : c >> 1;
        crc_table[n] = c;
    }
}

static uint32_t crc32_of(const uint8_t *p, size_t n)
{
    uint32_t c = 0xFFFFFFFFu;
    while (n--)
        c = crc_table[(c ^ *p++) & 0xFF] ^ (c >> 8);
    return c ^ 0xFFFFFFFFu;
}

static void le16(uint8_t *p, uint32_t v) { p[0] = v; p[1] = v >> 8; }
static void le32(uint8_t *p, uint32_t v) { p[0] = v; p[1] = v >> 8; p[2] = v >> 16; p[3] = v >> 24; }
static void be32(uint8_t *p, uint32_t v) { p[3] = v; p[2] = v >> 8; p[1] = v >> 16; p[0] = v >> 24; }

static size_t rle(const uint8_t *in, size_t n, uint8_t *out)
{
    size_t o = 0;
    for (size_t i = 0; i < n;) {
        size_t run = 1;
        while (i + run < n && in[i + run] == in[i] && run < 255)
            run++;
        out[o++] = (uint8_t)run;
        out[o++] = in[i];
        i += run;
    }
    return o;
}

int main(int argc, char **argv)
{
    int version = 1, a = 1;
    if (a < argc && strcmp(argv[a], "-2") == 0) { version = 2; a++; }
    if (argc - a < 2) {
        fprintf(stderr, "usage: zpkw [-2] OUT FILE...\n");
        return 2;
    }
    const char *outname = argv[a++];
    int count = argc - a;
    const char *mt = getenv("ZPK_MTIME");
    uint32_t mtime = mt ? (uint32_t)strtoul(mt, NULL, 10) : 1700000000u;
    crc_init();

    size_t cap = 16, len = 16;
    uint8_t *buf = calloc(1, cap);
    for (int i = 0; i < count; i++) {
        const char *path = argv[a + i];
        FILE *f = fopen(path, "rb");
        if (!f) { perror(path); return 1; }
        fseek(f, 0, SEEK_END);
        long n = ftell(f);
        fseek(f, 0, SEEK_SET);
        uint8_t *raw = malloc(n + 1), *packed = malloc(2 * n + 2);
        if (fread(raw, 1, n, f) != (size_t)n) { perror(path); return 1; }
        fclose(f);
        const char *name = strrchr(path, '/');
        name = name ? name + 1 : path;
        size_t nl = strlen(name);
        if (nl > 255) { fprintf(stderr, "zpkw: name too long: %s\n", name); return 1; }
        size_t pn = rle(raw, n, packed);
        int method = pn < (size_t)n;
        const uint8_t *data = method ? packed : raw;
        size_t dn = method ? pn : (size_t)n;

        size_t need = len + 1 + nl + 1 + 4 + 12 + dn;
        if (need > cap) { cap = need * 2; buf = realloc(buf, cap); }
        uint8_t *p = buf + len;
        *p++ = (uint8_t)nl;
        memcpy(p, name, nl); p += nl;
        *p++ = (uint8_t)method;
        if (version == 2) { le32(p, mtime); p += 4; }
        be32(p, (uint32_t)n); p += 4;
        be32(p, (uint32_t)dn); p += 4;
        le32(p, crc32_of(raw, n)); p += 4;
        memcpy(p, data, dn); p += dn;
        len = p - buf;
        free(raw); free(packed);
    }
    memcpy(buf, "ZPK", 3);
    buf[3] = (uint8_t)version;
    le16(buf + 4, version == 2 ? 1 : 0);
    le16(buf + 6, count);
    le32(buf + 8, (uint32_t)len);
    le32(buf + 12, crc32_of(buf + 16, len - 16));
    FILE *o = fopen(outname, "wb");
    if (!o) { perror(outname); return 1; }
    fwrite(buf, 1, len, o);
    fclose(o);
    return 0;
}
