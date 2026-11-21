/* A ZPK writer. Table-driven CRC, two-pointer run-length coder, everything in main(). */
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

static uint32_t table[256];

static void make_crc_table(void)
{
    for (int n = 0; n < 256; n++) {
        uint32_t c = (uint32_t)n;
        for (int k = 0; k < 8; k++) {
            if (c & 1)
                c = 0xEDB88320u ^ (c >> 1);
            else
                c >>= 1;
        }
        table[n] = c;
    }
}

static uint32_t update_crc(uint32_t crc, const unsigned char *buf, size_t len)
{
    uint32_t c = crc ^ 0xFFFFFFFFu;
    for (size_t n = 0; n < len; n++)
        c = table[(c ^ buf[n]) & 0xff] ^ (c >> 8);
    return c ^ 0xFFFFFFFFu;
}

static size_t encode_runs(const unsigned char *in, size_t len, unsigned char *out)
{
    size_t w = 0;
    size_t r = 0;
    while (r < len) {
        size_t e = r + 1;
        while (e < len && in[e] == in[r] && e - r < 255)
            e++;
        out[w++] = (unsigned char)(e - r);
        out[w++] = in[r];
        r = e;
    }
    return w;
}

static void w16(unsigned char *p, unsigned v) { p[0] = v & 255; p[1] = (v >> 8) & 255; }
static void w32(unsigned char *p, uint32_t v) { w16(p, v & 65535); w16(p + 2, v >> 16); }
static void w32b(unsigned char *p, uint32_t v) { p[0] = v >> 24; p[1] = (v >> 16) & 255; p[2] = (v >> 8) & 255; p[3] = v & 255; }

int main(int argc, char *argv[])
{
    int ver = 1, ai = 1;
    if (argc > 1 && strcmp(argv[1], "-2") == 0) {
        ver = 2;
        ai = 2;
    }
    if (argc - ai < 2) {
        fprintf(stderr, "usage: zpkw [-2] OUT FILE...\n");
        return 2;
    }
    const char *outpath = argv[ai];
    int n_in = argc - ai - 1;
    uint32_t ts = 1700000000u;
    char *env = getenv("ZPK_MTIME");
    if (env)
        ts = (uint32_t)strtoul(env, NULL, 10);
    make_crc_table();

    unsigned char *img = malloc(16);
    size_t used = 16;
    memset(img, 0, 16);
    for (int i = 0; i < n_in; i++) {
        const char *fn = argv[ai + 1 + i];
        FILE *fp = fopen(fn, "rb");
        if (!fp) {
            perror(fn);
            return 1;
        }
        fseek(fp, 0, SEEK_END);
        long sz = ftell(fp);
        fseek(fp, 0, SEEK_SET);
        unsigned char *data = malloc((size_t)sz + 1);
        unsigned char *enc = malloc((size_t)sz * 2 + 2);
        if (fread(data, 1, (size_t)sz, fp) != (size_t)sz) {
            perror(fn);
            return 1;
        }
        fclose(fp);
        const char *last = strrchr(fn, '/');
        const char *nm = last ? last + 1 : fn;
        size_t nlen = strlen(nm);
        if (nlen > 255) {
            fprintf(stderr, "zpkw: name too long: %s\n", nm);
            return 1;
        }
        size_t el = encode_runs(data, (size_t)sz, enc);
        int packed = el < (size_t)sz;
        size_t stored = packed ? el : (size_t)sz;
        img = realloc(img, used + 1 + nlen + 1 + 4 + 12 + stored);
        unsigned char *q = img + used;
        *q++ = (unsigned char)nlen;
        memcpy(q, nm, nlen);
        q += nlen;
        *q++ = packed ? 1 : 0;
        if (ver == 2) {
            w32(q, ts);
            q += 4;
        }
        w32b(q, (uint32_t)sz);
        w32b(q + 4, (uint32_t)stored);
        w32(q + 8, update_crc(0, data, (size_t)sz));
        q += 12;
        memcpy(q, packed ? enc : data, stored);
        q += stored;
        used = (size_t)(q - img);
        free(data);
        free(enc);
    }
    img[0] = 'Z'; img[1] = 'P'; img[2] = 'K';
    img[3] = (unsigned char)ver;
    w16(img + 4, ver == 2 ? 1 : 0);
    w16(img + 6, (unsigned)n_in);
    w32(img + 8, (uint32_t)used);
    w32(img + 12, update_crc(0, img + 16, used - 16));
    FILE *fo = fopen(outpath, "wb");
    if (!fo) {
        perror(outpath);
        return 1;
    }
    fwrite(img, 1, used, fo);
    fclose(fo);
    return 0;
}
