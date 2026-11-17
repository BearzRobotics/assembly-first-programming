/* zpkw_clean.c - a ZPK writer written from the Chapter 23 format table and from watching zpkw run. It has never seen zpkw's code,
 * its disassembly or its decompilation.
 * Sources: the format table (Chapter 23, section 23.10), the behaviour observed in sections 23.4 to 23.7 (usage line, exit codes,
 * the "name too long" message). Usage: zpkw_clean [-2] OUT FILE... */
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

typedef struct { uint8_t *data; size_t len, cap; } Bytes;

static void put(Bytes *b, const void *src, size_t n)
{
    if (b->len + n > b->cap) {
        b->cap = (b->len + n) * 2 + 64;
        b->data = realloc(b->data, b->cap);
    }
    memcpy(b->data + b->len, src, n);
    b->len += n;
}

static void put_u8(Bytes *b, unsigned v) { uint8_t c = (uint8_t)v; put(b, &c, 1); }

static void put_le(Bytes *b, uint32_t v, int width)
{
    for (int i = 0; i < width; i++)
        put_u8(b, v >> (8 * i));
}

static void put_be32(Bytes *b, uint32_t v)
{
    for (int i = 3; i >= 0; i--)
        put_u8(b, v >> (8 * i));
}

/* CRC-32 (the zlib/PNG/gzip one), one bit at a time */
static uint32_t crc32_bits(const uint8_t *data, size_t n)
{
    uint32_t reg = ~0u;
    for (size_t i = 0; i < n; i++) {
        reg ^= data[i];
        for (int bit = 0; bit < 8; bit++)
            reg = (reg >> 1) ^ ((reg & 1) ? 0xEDB88320u : 0);
    }
    return ~reg;
}

/* run-length coding: (count 1..255, byte) pairs; returns the new length */
static size_t pack_runs(const uint8_t *src, size_t n, uint8_t *dst)
{
    size_t out = 0, i = 0;
    while (i < n) {
        size_t j = i;
        while (j < n && src[j] == src[i] && j - i < 255)
            j++;
        dst[out++] = (uint8_t)(j - i);
        dst[out++] = src[i];
        i = j;
    }
    return out;
}

int main(int argc, char **argv)
{
    int first = 1, version = 1;
    if (first < argc && !strcmp(argv[first], "-2")) {
        version = 2;
        first++;
    }
    if (argc - first < 2) {
        fputs("usage: zpkw [-2] OUT FILE...\n", stderr);
        return 2;
    }
    const char *dest = argv[first];
    int nfiles = argc - first - 1;
    uint32_t stamp = 1700000000u;
    if (getenv("ZPK_MTIME"))
        stamp = (uint32_t)strtoul(getenv("ZPK_MTIME"), NULL, 10);

    Bytes body = {0};
    for (int k = 0; k < nfiles; k++) {
        const char *path = argv[first + 1 + k];
        FILE *in = fopen(path, "rb");
        if (!in) {
            perror(path);
            return 1;
        }
        fseek(in, 0, SEEK_END);
        long size = ftell(in);
        rewind(in);
        uint8_t *raw = malloc(size + 1);
        uint8_t *runs = malloc(2 * (size_t)size + 2);
        if (fread(raw, 1, size, in) != (size_t)size) {
            perror(path);
            return 1;
        }
        fclose(in);

        const char *slash = strrchr(path, '/');
        const char *base = slash ? slash + 1 : path;
        if (strlen(base) > 255) {
            fprintf(stderr, "zpkw: name too long: %s\n", base);
            return 1;
        }
        size_t packed = pack_runs(raw, size, runs);
        int use_runs = packed < (size_t)size;

        put_u8(&body, (unsigned)strlen(base));
        put(&body, base, strlen(base));
        put_u8(&body, use_runs);
        if (version == 2)
            put_le(&body, stamp, 4);
        put_be32(&body, (uint32_t)size);
        put_be32(&body, (uint32_t)(use_runs ? packed : (size_t)size));
        put_le(&body, crc32_bits(raw, size), 4);
        put(&body, use_runs ? runs : raw, use_runs ? packed : (size_t)size);
        free(raw);
        free(runs);
    }

    Bytes file = {0};
    put(&file, "ZPK", 3);
    put_u8(&file, version);
    put_le(&file, version == 2 ? 1 : 0, 2);
    put_le(&file, nfiles, 2);
    put_le(&file, (uint32_t)(16 + body.len), 4);
    put_le(&file, crc32_bits(body.data, body.len), 4);
    put(&file, body.data, body.len);

    FILE *out = fopen(dest, "wb");
    if (!out) {
        perror(dest);
        return 1;
    }
    fwrite(file.data, 1, file.len, out);
    fclose(out);
    return 0;
}
