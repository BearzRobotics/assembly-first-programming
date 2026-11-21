/* zpkw_mixed.c - an implementation written from the spec, EXCEPT that the CRC routine was copied in from a decompiler window
 * "because it is only a CRC". Exercise 2 of Chapter 28 is to find which function it is. */
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

typedef unsigned char byte;
typedef unsigned int uint;

static uint DAT_00104040[256];

static void make_table(void)
{
    for (uint n = 0; n < 256; n++) {
        uint c = n;
        for (int k = 0; k < 8; k++)
            c = (c & 1) ? 0xEDB88320u ^ (c >> 1) : c >> 1;
        DAT_00104040[n] = c;
    }
}

uint crc32_of(byte *param_1, long param_2)
{
  uint uVar1;
  byte *pbVar3;
  byte *pbVar2;

  if (param_2 == 0) {
    uVar1 = 0xffffffff;
  }
  else {
    uVar1 = 0xffffffff;
    pbVar3 = param_1;
    do {
      pbVar2 = pbVar3 + 1;
      uVar1 = uVar1 >> 8 ^ DAT_00104040[(byte)((byte)uVar1 ^ *pbVar3)];
      pbVar3 = pbVar2;
    } while (param_1 + param_2 != pbVar2);
  }
  return ~uVar1;
}

/* run-length pairs (count 1..255, byte); returns the length written */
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

static void le(uint8_t *p, uint32_t v, int w) { for (int i = 0; i < w; i++) p[i] = v >> (8 * i); }
static void be32(uint8_t *p, uint32_t v) { for (int i = 0; i < 4; i++) p[i] = v >> (24 - 8 * i); }

int main(int argc, char **argv)
{
    int first = 1, version = 1;
    if (first < argc && !strcmp(argv[first], "-2")) { version = 2; first++; }
    if (argc - first < 2) {
        fputs("usage: zpkw [-2] OUT FILE...\n", stderr);
        return 2;
    }
    const char *dest = argv[first];
    int nfiles = argc - first - 1;
    uint32_t stamp = getenv("ZPK_MTIME") ? (uint32_t)strtoul(getenv("ZPK_MTIME"), NULL, 10) : 1700000000u;
    make_table();

    size_t cap = 4096, len = 16;
    uint8_t *file = calloc(1, cap);
    for (int k = 0; k < nfiles; k++) {
        const char *path = argv[first + 1 + k];
        FILE *in = fopen(path, "rb");
        if (!in) { perror(path); return 1; }
        fseek(in, 0, SEEK_END);
        long size = ftell(in);
        rewind(in);
        uint8_t *raw = malloc(size + 1), *runs = malloc(2 * (size_t)size + 2);
        if (fread(raw, 1, size, in) != (size_t)size) { perror(path); return 1; }
        fclose(in);
        const char *slash = strrchr(path, '/');
        const char *base = slash ? slash + 1 : path;
        size_t nl = strlen(base);
        if (nl > 255) { fprintf(stderr, "zpkw: name too long: %s\n", base); return 1; }
        size_t packed = pack_runs(raw, size, runs);
        int use_runs = packed < (size_t)size;
        size_t stored = use_runs ? packed : (size_t)size;
        if (len + nl + stored + 32 > cap) { cap = (len + nl + stored + 32) * 2; file = realloc(file, cap); }
        uint8_t *p = file + len;
        *p++ = (uint8_t)nl;
        memcpy(p, base, nl); p += nl;
        *p++ = (uint8_t)use_runs;
        if (version == 2) { le(p, stamp, 4); p += 4; }
        be32(p, (uint32_t)size); p += 4;
        be32(p, (uint32_t)stored); p += 4;
        le(p, crc32_of(raw, size), 4); p += 4;
        memcpy(p, use_runs ? runs : raw, stored); p += stored;
        len = p - file;
        free(raw); free(runs);
    }
    memcpy(file, "ZPK", 3);
    file[3] = (uint8_t)version;
    le(file + 4, version == 2, 2);
    le(file + 6, nfiles, 2);
    le(file + 8, (uint32_t)len, 4);
    le(file + 12, crc32_of(file + 16, len - 16), 4);
    FILE *out = fopen(dest, "wb");
    if (!out) { perror(dest); return 1; }
    fwrite(file, 1, len, out);
    fclose(out);
    return 0;
}
