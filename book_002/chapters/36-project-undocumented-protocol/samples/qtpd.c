/* qtpd.c - ANSWER KEY for the Chapter 36 project: server of "QTP/1", a small queue protocol (written for this book; harmless).
 * usage: qtpd PORT SECRETFILE     serves connections one after another on 127.0.0.1; every connection starts with fresh, empty queues.
 * The reader gets the stripped binary and a recording of its traffic; the protocol is not documented anywhere. */
#include <arpa/inet.h>
#include <stdarg.h>
#include <netinet/in.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/socket.h>
#include <unistd.h>

static char secret[64];

static unsigned crc32(const unsigned char *p, size_t n) {            /* CRC-32 (the one of zlib, gzip and PNG), bit by bit */
    unsigned c = 0xFFFFFFFFu;
    while (n--) { c ^= *p++; for (int k = 0; k < 8; k++) c = (c >> 1) ^ (0xEDB88320u & -(c & 1)); }
    return ~c;
}

#define MAXQ 8
#define DEPTH 16
#define MAXMSG 256
typedef struct { char name[9]; int n; unsigned id[DEPTH]; int len[DEPTH]; char data[DEPTH][MAXMSG]; } Queue;

static int rd(int fd, void *b, size_t n) {                           /* read exactly n bytes */
    size_t got = 0;
    while (got < n) { ssize_t r = read(fd, (char *)b + got, n - got); if (r <= 0) return -1; got += (size_t)r; }
    return 0;
}
static int line(int fd, char *b, size_t cap) {                       /* read up to '\n'; -1 closed, -2 too long */
    size_t n = 0;
    for (;;) {
        char c;
        if (read(fd, &c, 1) != 1) return -1;
        if (c == '\n') { b[n] = 0; return (int)n; }
        if (n + 1 >= cap) return -2;
        b[n++] = c;
    }
}
static void say(int fd, const char *fmt, ...) {
    char b[600]; va_list ap; va_start(ap, fmt); int n = vsnprintf(b, sizeof b, fmt, ap); va_end(ap);
    (void)!write(fd, b, (size_t)n);
}
static int goodname(const char *s) {
    size_t n = strlen(s);
    if (n < 1 || n > 8) return 0;
    for (; *s; s++) if (!((*s >= 'a' && *s <= 'z') || (*s >= '0' && *s <= '9'))) return 0;
    return 1;
}
static Queue *find(Queue *qs, int *nq, const char *name, int create) {
    for (int i = 0; i < *nq; i++) if (!strcmp(qs[i].name, name)) return &qs[i];
    if (!create || *nq >= MAXQ) return NULL;
    Queue *q = &qs[(*nq)++]; memset(q, 0, sizeof *q); strcpy(q->name, name); return q;
}

static void serve(int fd, unsigned conn) {
    static Queue qs[MAXQ]; int nq = 0; unsigned next = 1000;
    char nonce[16], l[160], user[32] = "";
    int authed = 0;
    snprintf(nonce, sizeof nonce, "%08x", 0xC0DE0000u + 0x101u * conn);
    say(fd, "QTP/1 %s\n", nonce);
    for (;;) {
        int n = line(fd, l, sizeof l);
        if (n == -2) { say(fd, "ERR 1 line too long\n"); return; }
        if (n < 0) return;
        char cmd[16] = "", a[64] = "", b[64] = "";
        int k = sscanf(l, "%15s %63s %63s", cmd, a, b);
        if (k < 1) { say(fd, "ERR 1 unknown command\n"); continue; }
        if (!strcmp(cmd, "AUTH")) {
            char t[128]; snprintf(t, sizeof t, "%s:%s", nonce, secret);
            char want[16]; snprintf(want, sizeof want, "%08x", crc32((unsigned char *)t, strlen(t)));
            if (k == 3 && strlen(a) < sizeof user && !strcmp(b, want)) { authed = 1; strcpy(user, a); say(fd, "OK welcome %s\n", a); continue; }
            say(fd, "ERR 2 bad digest\n"); return;
        }
        if (!strcmp(cmd, "QUIT")) { say(fd, "BYE\n"); return; }
        if (!authed) { say(fd, "ERR 2 auth required\n"); continue; }
        if (!strcmp(cmd, "PUT") && k == 3) {
            int len = atoi(b);
            if (len < 0 || len > MAXMSG) { say(fd, "ERR 3 too big\n"); return; }
            char data[MAXMSG];
            if (rd(fd, data, (size_t)len)) return;
            if (!goodname(a)) { say(fd, "ERR 1 bad name\n"); continue; }
            Queue *q = find(qs, &nq, a, 1);
            if (!q || q->n >= DEPTH) { say(fd, "ERR 6 queue full\n"); continue; }
            q->id[q->n] = next; q->len[q->n] = len; memcpy(q->data[q->n], data, (size_t)len); q->n++;
            say(fd, "OK %u\n", next++);
        } else if (!strcmp(cmd, "GET") && k == 2) {
            Queue *q = goodname(a) ? find(qs, &nq, a, 0) : NULL;
            if (!q || !q->n) { say(fd, "EMPTY\n"); continue; }
            say(fd, "MSG %u %d\n", q->id[0], q->len[0]);
            (void)!write(fd, q->data[0], (size_t)q->len[0]); (void)!write(fd, "\n", 1);
            for (int i = 1; i < q->n; i++) { q->id[i - 1] = q->id[i]; q->len[i - 1] = q->len[i]; memcpy(q->data[i - 1], q->data[i], MAXMSG); }
            q->n--;
        } else if (!strcmp(cmd, "LEN") && k == 2) {
            Queue *q = goodname(a) ? find(qs, &nq, a, 0) : NULL;
            say(fd, "LEN %d\n", q ? q->n : 0);
        } else if (!strcmp(cmd, "PURGE") && k == 2) {
            if (strcmp(user, "admin")) { say(fd, "ERR 5 forbidden\n"); continue; }
            Queue *q = goodname(a) ? find(qs, &nq, a, 0) : NULL;
            say(fd, "OK %d\n", q ? q->n : 0);
            if (q) q->n = 0;
        } else say(fd, "ERR 1 unknown command\n");
    }
}

int main(int argc, char **argv) {
    if (argc < 3) { fprintf(stderr, "usage: qtpd PORT SECRETFILE\n"); return 2; }
    FILE *f = fopen(argv[2], "r");
    if (!f || !fgets(secret, sizeof secret, f)) { fprintf(stderr, "qtpd: cannot read %s\n", argv[2]); return 2; }
    secret[strcspn(secret, "\r\n")] = 0; fclose(f);
    int s = socket(AF_INET, SOCK_STREAM, 0), one = 1;
    setsockopt(s, SOL_SOCKET, SO_REUSEADDR, &one, sizeof one);
    struct sockaddr_in a = { .sin_family = AF_INET, .sin_port = htons((unsigned short)atoi(argv[1])), .sin_addr.s_addr = htonl(INADDR_LOOPBACK) };
    if (bind(s, (struct sockaddr *)&a, sizeof a) || listen(s, 4)) { perror("qtpd"); return 1; }
    printf("ready\n"); fflush(stdout);
    for (unsigned conn = 0;; conn++) { int c = accept(s, NULL, NULL); if (c < 0) continue; serve(c, conn); close(c); }
}
