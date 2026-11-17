/* A ZPK writer: checksum, table, run-length coder, main. */
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

typedef unsigned char byte;
typedef unsigned int uint;
typedef unsigned long ulong;
typedef unsigned char u1;

static uint crc_tab[256];

uint crc_of(byte *buf,long count)

{
  uint reg;
  byte *cur;
  byte *nxt;

  if (count == 0) {
    reg = 0xffffffff;
  }
  else {
    reg = 0xffffffff;
    cur = buf;
    do {
      nxt = cur + 1;
      reg = reg >> 8 ^ crc_tab[(byte)((byte)reg ^ *cur)];
      cur = nxt;
    } while (buf + count != nxt);
  }
  return ~reg;
}

static void init_table(void)
{
  ulong idx;
  ulong val;
  int bits;
  uint res;

      idx = 0;
      do {
        val = idx & 0xffffffff;
        bits = 8;
        do {
          res = (uint)val >> 1 ^ -((uint)val & 1) & 0xedb88320;
          val = (ulong)res;
          bits = bits + -1;
        } while (bits != 0);
        crc_tab[idx] = res;
        idx = idx + 1;
      } while (idx != 0x100);
}

/* returns the stored length (stored); *method is the method, *chosen the data to store */
static ulong encode(char *src, ulong val, char *dst, char *method, char **chosen)
{
  char ch;
  ulong look;
  ulong run;
  ulong stored;
  long wpos;

          wpos = 0;
          stored = 0;
          *chosen = src;
          if (val == 0) {
            *method = 0;
            stored = val;
          }
          else {
            while (look = stored + 1, look < val) {
              ch = *(char *)((long)src + stored);
              run = 1;
              while ((*(char *)((long)src + look) == ch && (run < 0xff))) {
                run = run + 1;
                look = look + 1;
                if (val <= look) goto flush_last;
              }
              *(char *)((long)dst + wpos) = (char)run;
              *(char *)((long)dst + wpos + 1) = ch;
              if (val <= look) goto finish;
              wpos = wpos + 2;
              stored = look;
            }
            run = 1;
flush_last:
            *(char *)((long)dst + wpos) = (char)run;
            *(u1 *)((long)dst + wpos + 1) = *(u1 *)((long)src + stored);
finish:
            stored = wpos + 2;
            if (stored < val) {
              *method = 1;
              *chosen = dst;
            }
            else {
              *method = 0;
            }
          }
          if (val <= stored) {
            stored = val;
          }
  return stored;
}

static void wr_le(uint8_t *p, uint32_t v) { p[0] = v; p[1] = v >> 8; p[2] = v >> 16; p[3] = v >> 24; }
static void wr_be(uint8_t *p, uint32_t v) { p[0] = v >> 24; p[1] = v >> 16; p[2] = v >> 8; p[3] = v; }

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
    init_table();

    size_t cap = 16, len = 16;
    uint8_t *buf = calloc(1, cap);
    for (int i = 0; i < count; i++) {
        const char *path = argv[a + i];
        FILE *f = fopen(path, "rb");
        if (!f) { perror(path); return 1; }
        fseek(f, 0, SEEK_END);
        long n = ftell(f);
        fseek(f, 0, SEEK_SET);
        char *raw = malloc(n + 1), *packed = malloc(2 * n + 2);
        if (fread(raw, 1, n, f) != (size_t)n) { perror(path); return 1; }
        fclose(f);
        const char *name = strrchr(path, '/');
        name = name ? name + 1 : path;
        size_t nl = strlen(name);
        if (nl > 255) { fprintf(stderr, "zpkw: name too long: %s\n", name); return 1; }
        char method = 0;
        char *data = raw;
        ulong dn = encode(raw, (ulong)n, packed, &method, &data);

        size_t need = len + 1 + nl + 1 + 4 + 12 + dn;
        if (need > cap) { cap = need * 2; buf = realloc(buf, cap); }
        uint8_t *p = buf + len;
        *p++ = (uint8_t)nl;
        memcpy(p, name, nl); p += nl;
        *p++ = (uint8_t)method;
        if (version == 2) { wr_le(p, mtime); p += 4; }
        wr_be(p, (uint32_t)n); p += 4;
        wr_be(p, (uint32_t)dn); p += 4;
        wr_le(p, crc_of((byte *)raw, n)); p += 4;
        memcpy(p, data, dn); p += dn;
        len = p - buf;
        free(raw); free(packed);
    }
    memcpy(buf, "ZPK", 3);
    buf[3] = (uint8_t)version;
    buf[4] = version == 2; buf[5] = 0;
    buf[6] = count; buf[7] = count >> 8;
    wr_le(buf + 8, (uint32_t)len);
    wr_le(buf + 12, crc_of(buf + 16, len - 16));
    FILE *o = fopen(outname, "wb");
    if (!o) { perror(outname); return 1; }
    fwrite(buf, 1, len, o);
    fclose(o);
    return 0;
}
