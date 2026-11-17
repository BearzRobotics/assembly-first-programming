/* unknown2.c - the independent challenge of Chapter 13: a small tool whose interfaces the reader must document.
   It reads a configuration file (named by the environment variable TOOL_CONF, default ./tool.conf), appends to a log file,
   optionally contacts a peer on loopback, asks the kernel who it is, and rests for a moment. The reader gets it stripped. */
#include <arpa/inet.h>
#include <netinet/in.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/socket.h>
#include <sys/utsname.h>
#include <time.h>
#include <unistd.h>

int main(void) {
    const char *conf = getenv("TOOL_CONF");
    if (!conf) conf = "./tool.conf";
    FILE *f = fopen(conf, "r");
    if (!f) {
        fprintf(stderr, "no configuration\n");
        return 4;
    }
    char line[128], logpath[128] = "tool.log";
    int peer = 0;
    while (fgets(line, sizeof line, f)) {
        if (!strncmp(line, "log=", 4)) {
            strncpy(logpath, line + 4, sizeof logpath - 1);
            logpath[strcspn(logpath, "\n")] = 0;
        } else if (!strncmp(line, "peer=", 5)) {
            peer = atoi(line + 5);
        }
    }
    fclose(f);
    struct utsname u;
    uname(&u);
    FILE *log = fopen(logpath, "a");
    if (!log) return 5;
    fprintf(log, "start on %s\n", u.sysname);
    if (peer) {
        int s = socket(AF_INET, SOCK_STREAM, 0);
        struct sockaddr_in a = {0};
        a.sin_family = AF_INET;
        a.sin_port = htons((unsigned short)peer);
        inet_pton(AF_INET, "127.0.0.1", &a.sin_addr);
        if (connect(s, (struct sockaddr *)&a, sizeof a) == 0) {
            send(s, "ping\n", 5, 0);
            fprintf(log, "peer answered\n");
        } else {
            fprintf(log, "peer unreachable\n");
        }
        close(s);
    }
    struct timespec ts = {0, 10 * 1000 * 1000};
    nanosleep(&ts, NULL);
    fclose(log);
    return 0;
}
