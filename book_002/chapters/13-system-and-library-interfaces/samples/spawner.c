/* spawner.c - creates a process, runs another program in it, waits for it, and handles a signal it sends to itself. */
#include <signal.h>
#include <stdio.h>
#include <string.h>
#include <sys/wait.h>
#include <unistd.h>

static volatile sig_atomic_t got;
static void on_usr1(int sig) { got = sig; }

int main(void) {
    struct sigaction sa;
    memset(&sa, 0, sizeof sa);
    sa.sa_handler = on_usr1;
    sigaction(SIGUSR1, &sa, NULL);
    pid_t pid = fork();
    if (pid == 0) {
        execl("/bin/echo", "echo", "child says hi", (char *)NULL);
        _exit(127);
    }
    int status;
    waitpid(pid, &status, 0);
    kill(getpid(), SIGUSR1);
    printf("child exit %d, signal %d\n", WEXITSTATUS(status), (int)got);
    return 0;
}
