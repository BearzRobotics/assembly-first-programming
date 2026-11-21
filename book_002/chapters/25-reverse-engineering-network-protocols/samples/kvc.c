/* kvc.c - the client of the KVP protocol (see kvd.c for the protocol).
 *
 *   usage: kvc PORT COMMAND...      each COMMAND is one argument:  "set KEY VALUE", "get KEY", "del KEY", "list"
 *          kvc udp PORT             ask the UDP discovery service which TCP port to use
 * It says HELLO, runs the commands one by one (waiting for each answer), says BYE, and prints one line per answer. */
#include <arpa/inet.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/socket.h>
#include <unistd.h>

static int fd, seq;

static void send_frame(int type, const uint8_t *payload, int len)
{
    uint8_t buf[2048];
    buf[0] = type; buf[1] = ++seq; buf[2] = len >> 8; buf[3] = len;
    if (len) memcpy(buf + 4, payload, len);
    unsigned sum = 0;
    for (int i = 0; i < 4 + len; i++) sum += buf[i];
    buf[4 + len] = sum & 0xFF;
    if (write(fd, buf, 5 + len) < 0) perror("write");
}

static int read_frame(uint8_t *body, int *len)
{
    uint8_t h[4];
    size_t got = 0;
    while (got < 4) { ssize_t r = read(fd, h + got, 4 - got); if (r <= 0) return -1; got += r; }
    *len = (h[2] << 8) | h[3];
    got = 0;
    while (got < (size_t)*len + 1) { ssize_t r = read(fd, body + got, *len + 1 - got); if (r <= 0) return -1; got += r; }
    return h[0];
}

static int request(int type, const uint8_t *payload, int len, uint8_t *body, int *blen)
{
    send_frame(type, payload, len);
    return read_frame(body, blen);
}

int main(int argc, char **argv)
{
    if (argc >= 3 && strcmp(argv[1], "udp") == 0) {
        int u = socket(AF_INET, SOCK_DGRAM, 0);
        struct sockaddr_in a = {.sin_family = AF_INET, .sin_port = htons(atoi(argv[2]))};
        inet_pton(AF_INET, "127.0.0.1", &a.sin_addr);
        sendto(u, "KVP?", 4, 0, (struct sockaddr *)&a, sizeof a);
        char r[64];
        ssize_t n = recvfrom(u, r, sizeof r - 1, 0, NULL, NULL);
        if (n < 0) return 1;
        r[n] = 0;
        fputs(r, stdout);
        return 0;
    }
    if (argc < 2) { fprintf(stderr, "usage: kvc PORT COMMAND...\n"); return 2; }
    fd = socket(AF_INET, SOCK_STREAM, 0);
    struct sockaddr_in a = {.sin_family = AF_INET, .sin_port = htons(atoi(argv[1]))};
    inet_pton(AF_INET, "127.0.0.1", &a.sin_addr);
    if (connect(fd, (struct sockaddr *)&a, sizeof a)) { perror("kvc: connect"); return 1; }
    uint8_t body[1100];
    int blen;
    uint8_t hello[] = {'K', 'V', 'P', 1, 'k', 'v', 'c'};
    if (request(0x01, hello, sizeof hello, body, &blen) != 0x81) { fprintf(stderr, "kvc: no welcome\n"); return 1; }
    printf("session %02x%02x%02x%02x, max value %d\n", body[0], body[1], body[2], body[3], (body[4] << 8) | body[5]);
    for (int i = 2; i < argc; i++) {
        char *cmd = argv[i], *sp = strchr(cmd, ' ');
        uint8_t p[1100];
        int t, n = 0;
        char *arg = sp ? sp + 1 : "";
        if (strncmp(cmd, "set ", 4) == 0) {
            char *vs = strchr(arg, ' ');
            int kl = vs ? (int)(vs - arg) : (int)strlen(arg);
            p[n++] = kl; memcpy(p + n, arg, kl); n += kl;
            if (vs) { memcpy(p + n, vs + 1, strlen(vs + 1)); n += strlen(vs + 1); }
            t = request(0x02, p, n, body, &blen);
        } else if (strncmp(cmd, "get ", 4) == 0) {
            t = request(0x03, (uint8_t *)arg, strlen(arg), body, &blen);
        } else if (strncmp(cmd, "del ", 4) == 0) {
            t = request(0x04, (uint8_t *)arg, strlen(arg), body, &blen);
        } else if (strcmp(cmd, "list") == 0) {
            t = request(0x05, NULL, 0, body, &blen);
        } else if (strcmp(cmd, "raw") == 0) {
            t = request(0x77, NULL, 0, body, &blen);
        } else { fprintf(stderr, "kvc: unknown command %s\n", cmd); continue; }
        switch (t) {
        case 0x80: puts("ok"); break;
        case 0x82: printf("value: %.*s\n", blen, body); break;
        case 0x83: puts("not found"); break;
        case 0x84: {
            int c = (body[0] << 8) | body[1], pos = 2;
            printf("keys %d:", c);
            for (int k = 0; k < c; k++) { printf(" %.*s", body[pos], body + pos + 1); pos += 1 + body[pos]; }
            putchar('\n');
            break;
        }
        case 0x8f: printf("error %d: %.*s\n", body[0], blen - 1, body + 1); break;
        default: printf("?? %02x\n", t);
        }
    }
    request(0x0f, NULL, 0, body, &blen);
    close(fd);
    return 0;
}
