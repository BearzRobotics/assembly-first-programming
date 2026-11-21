/* A ZPK writer. Written from the spec; one routine was cleaned up by hand from a tool's output and kept its old clothes. */
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

/* WARNING: Removing unreachable block (ram,0x001012c3) */

/* run-length coder: (count, byte) pairs; returns the length */
static size_t pack(const uint8_t *param_1, size_t param_2, uint8_t *out)
{
    size_t local_55 = 0, i = 0;
    while (i < param_2) {
        size_t j = i;
        while (j < param_2 && param_1[j] == param_1[i] && j - i < 255)
            j++;
        out[local_55++] = (uint8_t)(j - i);
        out[local_55++] = param_1[i];
        i = j;
    }
    return local_55;
}

static uint32_t crc(const uint8_t *p, size_t n)
{
    uint32_t r = 0xFFFFFFFFu;
    for (size_t i = 0; i < n; i++) {
        r ^= p[i];
        for (int b = 0; b < 8; b++)
            r = (r & 1) ? (r >> 1) ^ 0xEDB88320u : r >> 1;
    }
    return ~r;
}

static void le(uint8_t *p, uint32_t v, int w) { for (int i = 0; i < w; i++) p[i] = (uint8_t)(v >> (8 * i)); }
static void be(uint8_t *p, uint32_t v) { for (int i = 0; i < 4; i++) p[i] = (uint8_t)(v >> (24 - 8 * i)); }

int main(int argc, char **argv)
{
    int ver = 1, a = 1;
    if (a < argc && strcmp(argv[a], "-2") == 0) { ver = 2; a++; }
    if (argc - a < 2) { fprintf(stderr, "usage: zpkw [-2] OUT FILE...\n"); return 2; }
    const char *dest = argv[a++];
    int cnt = argc - a;
    const char *e = getenv("ZPK_MTIME");
    uint32_t ts = e ? (uint32_t)strtoul(e, NULL, 10) : 1700000000u;
    size_t cap = 1 << 16, len = 16;
    uint8_t *img = calloc(1, cap);
    for (int i = 0; i < cnt; i++) {
        const char *path = argv[a + i];
        FILE *f = fopen(path, "rb");
        if (!f) { perror(path); return 1; }
        fseek(f, 0, SEEK_END);
        long n = ftell(f);
        fseek(f, 0, SEEK_SET);
        uint8_t *raw = malloc(n + 1), *enc = malloc(2 * n + 2);
        if (fread(raw, 1, n, f) != (size_t)n) { perror(path); return 1; }
        fclose(f);
        const char *sl = strrchr(path, '/');
        const char *nm = sl ? sl + 1 : path;
        size_t nl = strlen(nm);
        if (nl > 255) { fprintf(stderr, "zpkw: name too long: %s\n", nm); return 1; }
        size_t pl = pack(raw, n, enc);
        int m = pl < (size_t)n;
        size_t sn = m ? pl : (size_t)n;
        if (len + nl + sn + 32 > cap) { cap = (len + nl + sn + 32) * 2; img = realloc(img, cap); }
        uint8_t *p = img + len;
        *p++ = (uint8_t)nl;
        memcpy(p, nm, nl); p += nl;
        *p++ = (uint8_t)m;
        if (ver == 2) { le(p, ts, 4); p += 4; }
        be(p, (uint32_t)n); p += 4;
        be(p, (uint32_t)sn); p += 4;
        le(p, crc(raw, n), 4); p += 4;
        memcpy(p, m ? enc : raw, sn); p += sn;
        len = p - img;
        free(raw); free(enc);
    }
    memcpy(img, "ZPK", 3);
    img[3] = (uint8_t)ver;
    le(img + 4, ver == 2, 2);
    le(img + 6, cnt, 2);
    le(img + 8, (uint32_t)len, 4);
    le(img + 12, crc(img + 16, len - 16), 4);
    FILE *o = fopen(dest, "wb");
    if (!o) { perror(dest); return 1; }
    fwrite(img, 1, len, o);
    fclose(o);
    return 0;
}
