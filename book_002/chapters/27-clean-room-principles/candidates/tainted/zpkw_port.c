/* zpkw_port.c - "a clean rewrite", made by tidying up the decompiler's output of zpkw (the checksum, the table set-up and the run-length
 * loop were pasted from the decompilation and compiled; main() was rewritten by hand). It passes every compatibility test.
 * This file is the CONTAMINATED example of Chapter 27: do not imitate it. */
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

typedef unsigned char byte;
typedef unsigned int uint;
typedef unsigned long ulong;
typedef unsigned char undefined1;

static uint DAT_00104040[256];

uint FUN_00101380(byte *param_1,long param_2)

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

static void FUN_table_init(void)
{
  ulong uVar16;
  ulong uVar10;
  int iVar2;
  uint uVar13;

      uVar16 = 0;
      do {
        uVar10 = uVar16 & 0xffffffff;
        iVar2 = 8;
        do {
          uVar13 = (uint)uVar10 >> 1 ^ -((uint)uVar10 & 1) & 0xedb88320;
          uVar10 = (ulong)uVar13;
          iVar2 = iVar2 + -1;
        } while (iVar2 != 0);
        DAT_00104040[uVar16] = uVar13;
        uVar16 = uVar16 + 1;
      } while (uVar16 != 0x100);
}

/* returns the stored length (uVar18); *local_55 is the method, *local_70 the data to store */
static ulong FUN_rle(char *__ptr, ulong uVar10, char *__ptr_00, char *local_55, char **local_70)
{
  char cVar1;
  ulong uVar6;
  ulong uVar14;
  ulong uVar18;
  long lVar17;

          lVar17 = 0;
          uVar18 = 0;
          *local_70 = __ptr;
          if (uVar10 == 0) {
            *local_55 = 0;
            uVar18 = uVar10;
          }
          else {
            while (uVar6 = uVar18 + 1, uVar6 < uVar10) {
              cVar1 = *(char *)((long)__ptr + uVar18);
              uVar14 = 1;
              while ((*(char *)((long)__ptr + uVar6) == cVar1 && (uVar14 < 0xff))) {
                uVar14 = uVar14 + 1;
                uVar6 = uVar6 + 1;
                if (uVar10 <= uVar6) goto LAB_001015d7;
              }
              *(char *)((long)__ptr_00 + lVar17) = (char)uVar14;
              *(char *)((long)__ptr_00 + lVar17 + 1) = cVar1;
              if (uVar10 <= uVar6) goto LAB_001015ee;
              lVar17 = lVar17 + 2;
              uVar18 = uVar6;
            }
            uVar14 = 1;
LAB_001015d7:
            *(char *)((long)__ptr_00 + lVar17) = (char)uVar14;
            *(undefined1 *)((long)__ptr_00 + lVar17 + 1) = *(undefined1 *)((long)__ptr + uVar18);
LAB_001015ee:
            uVar18 = lVar17 + 2;
            if (uVar18 < uVar10) {
              *local_55 = 1;
              *local_70 = __ptr_00;
            }
            else {
              *local_55 = 0;
            }
          }
          if (uVar10 <= uVar18) {
            uVar18 = uVar10;
          }
  return uVar18;
}

static void put32le(uint8_t *p, uint32_t v) { p[0] = v; p[1] = v >> 8; p[2] = v >> 16; p[3] = v >> 24; }
static void put32be(uint8_t *p, uint32_t v) { p[0] = v >> 24; p[1] = v >> 16; p[2] = v >> 8; p[3] = v; }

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
    FUN_table_init();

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
        ulong dn = FUN_rle(raw, (ulong)n, packed, &method, &data);

        size_t need = len + 1 + nl + 1 + 4 + 12 + dn;
        if (need > cap) { cap = need * 2; buf = realloc(buf, cap); }
        uint8_t *p = buf + len;
        *p++ = (uint8_t)nl;
        memcpy(p, name, nl); p += nl;
        *p++ = (uint8_t)method;
        if (version == 2) { put32le(p, mtime); p += 4; }
        put32be(p, (uint32_t)n); p += 4;
        put32be(p, (uint32_t)dn); p += 4;
        put32le(p, FUN_00101380((byte *)raw, n)); p += 4;
        memcpy(p, data, dn); p += dn;
        len = p - buf;
        free(raw); free(packed);
    }
    memcpy(buf, "ZPK", 3);
    buf[3] = (uint8_t)version;
    buf[4] = version == 2; buf[5] = 0;
    buf[6] = count; buf[7] = count >> 8;
    put32le(buf + 8, (uint32_t)len);
    put32le(buf + 12, FUN_00101380(buf + 16, len - 16));
    FILE *o = fopen(outname, "wb");
    if (!o) { perror(outname); return 1; }
    fwrite(buf, 1, len, o);
    fclose(o);
    return 0;
}
