/* kvd.c - the server of the KVP protocol (the answer key of Chapter 25: the reader gets only the stripped binary).
 *
 *   usage: kvd PORT        serves 127.0.0.1:PORT over TCP (KVP, binary) and UDP (discovery, text), for one TCP session, then exits.
 *
 * KVP ("key-value protocol"), invented for this book. A frame, in both directions:
 *     type u8 | seq u8 | length u16 BIG endian | payload (length bytes) | check u8 = sum of all the bytes before it, modulo 256
 *   requests:  0x01 HELLO  "KVP", version u8 (1), client name (rest)      0x02 SET  klen u8, key, value (rest)
 *              0x03 GET key   0x04 DEL key   0x05 LIST (empty)            0x0f BYE (empty)
 *   responses: 0x81 WELCOME  session u32 BE, max value length u16 BE      0x80 OK (empty)    0x82 VALUE value
 *              0x83 NOTFOUND (empty)   0x84 LISTING count u16 BE, then klen u8 + key for each key, in byte order
 *              0x8f ERROR  code u8, text (rest)
 *   The response carries the request's seq. The first request of a session must be HELLO. A value is at most 64 bytes; the store holds 8 keys.
 *   error codes: 1 bad checksum, 2 unknown request, 3 value too long, 4 HELLO first, 5 bad HELLO, 6 bad payload, 7 store full
 *   UDP: a datagram "KVP?" is answered with "KVP1 tcp=PORT\n". */
#include <arpa/inet.h>
#include <poll.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/socket.h>
#include <unistd.h>

#define MAXV 64
#define MAXK 8

static char keys[MAXK][256];
static char vals[MAXK][256];
static int vlen[MAXK];
static int nkeys;

static int readn(int fd, uint8_t *p, size_t n)
{
    while (n) {
        ssize_t r = read(fd, p, n);
        if (r <= 0) return -1;
        p += r; n -= r;
    }
    return 0;
}

static void send_frame(int fd, int type, int seq, const uint8_t *payload, int len)
{
    uint8_t buf[2048];
    buf[0] = type; buf[1] = seq; buf[2] = len >> 8; buf[3] = len;
    memcpy(buf + 4, payload, len);
    unsigned sum = 0;
    for (int i = 0; i < 4 + len; i++) sum += buf[i];
    buf[4 + len] = sum & 0xFF;
    if (write(fd, buf, 5 + len) < 0) perror("write");
}

static void error(int fd, int seq, int code, const char *text)
{
    uint8_t p[64];
    p[0] = code;
    memcpy(p + 1, text, strlen(text));
    send_frame(fd, 0x8f, seq, p, 1 + (int)strlen(text));
}

static int find(const char *k, int kl)
{
    for (int i = 0; i < nkeys; i++)
        if ((int)strlen(keys[i]) == kl && memcmp(keys[i], k, kl) == 0) return i;
    return -1;
}

static int cmpkeys(const void *a, const void *b) { return strcmp(*(char **)a, *(char **)b); }

/* compiled with -DKVP2 this is kvd2, the challenge server: protocol version 2 adds two requests (0x06 and 0x07, see below) that only a
 * session that said version 2 in its HELLO may use, one response type (0x85), and a discovery answer that says "KVP2". */
#ifdef KVP2
#define VERSION_MAX 2
#else
#define VERSION_MAX 1
#endif

static void session(int fd)
{
    int hello = 0, ver = 1;
    (void)ver;
    for (;;) {
        uint8_t h[4], body[1100];
        if (readn(fd, h, 4) < 0) return;
        int type = h[0], seq = h[1], len = (h[2] << 8) | h[3];
        if (len > 1024 || readn(fd, body, len + 1) < 0) return;
        unsigned sum = h[0] + h[1] + h[2] + h[3];
        for (int i = 0; i < len; i++) sum += body[i];
        if ((sum & 0xFF) != body[len]) { error(fd, seq, 1, "bad checksum"); continue; }
        if (type != 0x01 && !hello && type != 0x0f) { error(fd, seq, 4, "hello first"); continue; }
        switch (type) {
        case 0x01: {
            if (len < 4 || memcmp(body, "KVP", 3) != 0 || body[3] < 1 || body[3] > VERSION_MAX) { error(fd, seq, 5, "bad hello"); break; }
            hello = 1;
            ver = body[3];
            uint8_t p[6] = {0, 0, 0x10, 0x00, 0, MAXV};
            send_frame(fd, 0x81, seq, p, 6);
            break;
        }
        case 0x02: {
            int kl = len ? body[0] : 0;
            if (len < 1 || 1 + kl > len || kl == 0) { error(fd, seq, 6, "bad payload"); break; }
            int vl = len - 1 - kl;
            if (vl > MAXV) { error(fd, seq, 3, "value too long"); break; }
            int i = find((char *)body + 1, kl);
            if (i < 0) {
                if (nkeys == MAXK) { error(fd, seq, 7, "store full"); break; }
                i = nkeys++;
                memcpy(keys[i], body + 1, kl); keys[i][kl] = 0;
            }
            memcpy(vals[i], body + 1 + kl, vl); vlen[i] = vl;
            send_frame(fd, 0x80, seq, NULL, 0);
            break;
        }
        case 0x03: {
            int i = find((char *)body, len);
            if (i < 0) send_frame(fd, 0x83, seq, NULL, 0);
            else send_frame(fd, 0x82, seq, (uint8_t *)vals[i], vlen[i]);
            break;
        }
        case 0x04: {
            int i = find((char *)body, len);
            if (i < 0) { send_frame(fd, 0x83, seq, NULL, 0); break; }
            memcpy(keys[i], keys[nkeys - 1], 256); memcpy(vals[i], vals[nkeys - 1], 256); vlen[i] = vlen[nkeys - 1];
            nkeys--;
            send_frame(fd, 0x80, seq, NULL, 0);
            break;
        }
        case 0x05: {
            char *order[MAXK];
            for (int i = 0; i < nkeys; i++) order[i] = keys[i];
            qsort(order, nkeys, sizeof(char *), cmpkeys);
            uint8_t p[2 + MAXK * 256];
            int n = 2;
            p[0] = nkeys >> 8; p[1] = nkeys;
            for (int i = 0; i < nkeys; i++) {
                p[n++] = (uint8_t)strlen(order[i]);
                memcpy(p + n, order[i], strlen(order[i])); n += strlen(order[i]);
            }
            send_frame(fd, 0x84, seq, p, n);
            break;
        }
#ifdef KVP2
        case 0x06: {                      /* COUNT: how many keys are stored -> 0x85 COUNTED, u16 BE */
            if (ver < 2) { error(fd, seq, 2, "unknown request"); break; }
            uint8_t p[2] = {nkeys >> 8, nkeys};
            send_frame(fd, 0x85, seq, p, 2);
            break;
        }
        case 0x07: {                      /* APPEND: klen u8, key, text (rest) added to the end of the value; NOTFOUND if no such key */
            if (ver < 2) { error(fd, seq, 2, "unknown request"); break; }
            int kl = len ? body[0] : 0;
            if (len < 1 || 1 + kl > len || kl == 0) { error(fd, seq, 6, "bad payload"); break; }
            int i = find((char *)body + 1, kl), vl = len - 1 - kl;
            if (i < 0) { send_frame(fd, 0x83, seq, NULL, 0); break; }
            if (vlen[i] + vl > MAXV) { error(fd, seq, 3, "value too long"); break; }
            memcpy(vals[i] + vlen[i], body + 1 + kl, vl); vlen[i] += vl;
            send_frame(fd, 0x80, seq, NULL, 0);
            break;
        }
#endif
        case 0x0f:
            send_frame(fd, 0x80, seq, NULL, 0);
            return;
        default:
            error(fd, seq, 2, "unknown request");
        }
    }
}

int main(int argc, char **argv)
{
    if (argc != 2) { fprintf(stderr, "usage: kvd PORT\n"); return 2; }
    int port = atoi(argv[1]), one = 1;
    struct sockaddr_in a = {.sin_family = AF_INET, .sin_port = htons(port)};
    inet_pton(AF_INET, "127.0.0.1", &a.sin_addr);
    int t = socket(AF_INET, SOCK_STREAM, 0), u = socket(AF_INET, SOCK_DGRAM, 0);
    setsockopt(t, SOL_SOCKET, SO_REUSEADDR, &one, sizeof one);
    if (bind(t, (struct sockaddr *)&a, sizeof a) || bind(u, (struct sockaddr *)&a, sizeof a) || listen(t, 1)) { perror("kvd"); return 1; }
    printf("ready\n");
    fflush(stdout);
    for (;;) {
        struct pollfd pf[2] = {{t, POLLIN, 0}, {u, POLLIN, 0}};
        poll(pf, 2, -1);
        if (pf[1].revents & POLLIN) {
            char d[64];
            struct sockaddr_in from;
            socklen_t fl = sizeof from;
            ssize_t n = recvfrom(u, d, sizeof d, 0, (struct sockaddr *)&from, &fl);
            if (n == 4 && memcmp(d, "KVP?", 4) == 0) {
                char r[32];
                int rl = snprintf(r, sizeof r, "KVP%d tcp=%d\n", VERSION_MAX, port);
                sendto(u, r, rl, 0, (struct sockaddr *)&from, fl);
            }
        }
        if (pf[0].revents & POLLIN) {
            int c = accept(t, NULL, NULL);
            session(c);
            close(c);
            return 0;
        }
    }
}
