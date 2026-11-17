/* fetchsample.c - a tiny HTTP/1.0 client: fetchsample PORT PATH. Connects to 127.0.0.1, sends one request, copies the body to standard output. */
#include <arpa/inet.h>
#include <netinet/in.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/socket.h>
#include <unistd.h>

int main(int argc, char **argv) {
    if (argc != 3) {
        fprintf(stderr, "usage: fetchsample PORT PATH\n");
        return 2;
    }
    int s = socket(AF_INET, SOCK_STREAM, 0);
    struct sockaddr_in a = {0};
    a.sin_family = AF_INET;
    a.sin_port = htons((unsigned short)atoi(argv[1]));
    inet_pton(AF_INET, "127.0.0.1", &a.sin_addr);
    if (connect(s, (struct sockaddr *)&a, sizeof a) < 0) {
        perror("connect");
        return 7;
    }
    char req[256];
    int n = snprintf(req, sizeof req, "GET %s HTTP/1.0\r\nHost: localhost\r\n\r\n", argv[2]);
    send(s, req, n, 0);
    char buf[4096];
    int in_body = 0;
    ssize_t r;
    char *body;
    while ((r = recv(s, buf, sizeof buf, 0)) > 0) {
        if (!in_body && (body = memmem(buf, r, "\r\n\r\n", 4))) {
            in_body = 1;
            write(1, body + 4, r - (body + 4 - buf));
        } else if (in_body) {
            write(1, buf, r);
        }
    }
    close(s);
    return 0;
}
