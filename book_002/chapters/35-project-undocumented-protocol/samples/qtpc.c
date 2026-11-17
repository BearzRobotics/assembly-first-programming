/* qtpc.c - ANSWER KEY: client of "QTP/1". usage: qtpc PORT USER SECRETFILE SCRIPTFILE
 * The script has one command per line:  put QUEUE TEXT | get QUEUE | len QUEUE | purge QUEUE | raw TEXT  (raw sends TEXT and a newline as typed).
 * It prints what it did and what the server answered, in human form (not the wire form). */
#include <arpa/inet.h>
#include <netinet/in.h>
#include <stdarg.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/socket.h>
#include <unistd.h>

static unsigned crc32(const unsigned char *p, size_t n) {
    unsigned c = 0xFFFFFFFFu;
    while (n--) { c ^= *p++; for (int k = 0; k < 8; k++) c = (c >> 1) ^ (0xEDB88320u & -(c & 1)); }
    return ~c;
}
static int fd;
static int rline(char *b, size_t cap) {
    size_t n = 0; char c;
    while (n + 1 < cap && read(fd, &c, 1) == 1) { if (c == '\n') { b[n] = 0; return (int)n; } b[n++] = c; }
    return -1;
}
static void out(const char *fmt, ...) { va_list ap; va_start(ap, fmt); vprintf(fmt, ap); va_end(ap); }
static void send_line(const char *fmt, ...) {
    char b[400]; va_list ap; va_start(ap, fmt); int n = vsnprintf(b, sizeof b, fmt, ap); va_end(ap);
    (void)!write(fd, b, (size_t)n);
}

int main(int argc, char **argv) {
    if (argc < 5) { fprintf(stderr, "usage: qtpc PORT USER SECRETFILE SCRIPTFILE\n"); return 2; }
    char secret[64] = "", l[300], nonce[16];
    FILE *sf = fopen(argv[3], "r"); if (!sf || !fgets(secret, sizeof secret, sf)) { fprintf(stderr, "qtpc: no secret\n"); return 2; } fclose(sf);
    secret[strcspn(secret, "\r\n")] = 0;
    fd = socket(AF_INET, SOCK_STREAM, 0);
    struct sockaddr_in a = { .sin_family = AF_INET, .sin_port = htons((unsigned short)atoi(argv[1])), .sin_addr.s_addr = htonl(INADDR_LOOPBACK) };
    if (connect(fd, (struct sockaddr *)&a, sizeof a)) { perror("qtpc: connect"); return 1; }
    if (rline(l, sizeof l) < 0 || sscanf(l, "QTP/1 %15s", nonce) != 1) { out("not a QTP/1 server\n"); return 1; }
    char t[128]; snprintf(t, sizeof t, "%s:%s", nonce, secret);
    send_line("AUTH %s %08x\n", argv[2], crc32((unsigned char *)t, strlen(t)));
    rline(l, sizeof l); out("auth: %s\n", l);
    if (strncmp(l, "OK", 2)) return 1;
    FILE *sc = fopen(argv[4], "r"); if (!sc) { fprintf(stderr, "qtpc: cannot read script\n"); return 2; }
    char s[300];
    while (fgets(s, sizeof s, sc)) {
        s[strcspn(s, "\r\n")] = 0;
        char op[16] = "", q[32] = "";
        int k = sscanf(s, "%15s %31s", op, q);
        const char *text = strchr(s, ' ') ? strchr(strchr(s, ' ') + 1, ' ') : NULL;
        if (k < 1) continue;
        if (!strcmp(op, "put") && text) {
            send_line("PUT %s %d\n", q, (int)strlen(text + 1)); (void)!write(fd, text + 1, strlen(text + 1));
            rline(l, sizeof l); out("put %s: %s\n", q, l);
        } else if (!strcmp(op, "get")) {
            send_line("GET %s\n", q); rline(l, sizeof l);
            unsigned id; int len;
            if (sscanf(l, "MSG %u %d", &id, &len) == 2) {
                char d[300] = ""; int got = 0; while (got < len + 1 && read(fd, d + got, 1) == 1) got++;
                d[len] = 0; out("get %s: #%u \"%s\"\n", q, id, d);
            } else out("get %s: %s\n", q, l);
        } else if (!strcmp(op, "len")) { send_line("LEN %s\n", q); rline(l, sizeof l); out("len %s: %s\n", q, l); }
        else if (!strcmp(op, "purge")) { send_line("PURGE %s\n", q); rline(l, sizeof l); out("purge %s: %s\n", q, l); }
        else if (!strcmp(op, "raw")) { send_line("%s\n", s + 4); rline(l, sizeof l); out("raw: %s\n", l); }
    }
    send_line("QUIT\n"); rline(l, sizeof l); out("quit: %s\n", l);
    return 0;
}
