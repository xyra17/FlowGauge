#include <net/if.h>
#include <net/if_mib.h>
#include <sys/sysctl.h>
#include <libproc.h>
#include <unistd.h>
#include <stdint.h>
int totals(const char *name, uint64_t *rx, uint64_t *tx) {
    unsigned idx = if_nametoindex(name);
    if (!idx) return 0;
    int mib[] = {CTL_NET, PF_LINK, NETLINK_GENERIC, IFMIB_IFDATA, (int)idx, IFDATA_GENERAL};
    struct ifmibdata data = {0};
    size_t len = sizeof(data);
    if (sysctl(mib, 6, &data, &len, NULL, 0)) return 0;
    *rx = data.ifmd_data.ifi_ibytes;
    *tx = data.ifmd_data.ifi_obytes;
    return 1;
}
int apppath(int pid, char *out) {return proc_pidpath(pid, out, PROC_PIDPATHINFO_MAXSIZE);}
#include <util.h>
#include <signal.h>
#include <fcntl.h>
#include <termios.h>

// nettop polls stdin even in CSV mode. A plain openpty + Process leaves it
// spinning on EOF when FlowGauge dies. Give it a controlling terminal so the
// kernel sends SIGHUP on loss of the master, including on SIGKILL or a crash.
pid_t start_nettop(int *master) {
    const pid_t owner = getpid();
    const pid_t child = forkpty(master, NULL, NULL, NULL);
    if (child < 0) return -1;
    if (child > 0) {
        fcntl(*master, F_SETFD, FD_CLOEXEC);
        return child;
    }

    // Keep the post-fork path in C and go directly to exec. Do not start a
    // detached reader if the owner disappeared during terminal setup.
    struct sigaction action = { .sa_handler = SIG_DFL };
    sigemptyset(&action.sa_mask);
    sigaction(SIGHUP, &action, NULL);
    sigaction(SIGTERM, &action, NULL);
    sigset_t empty;
    sigemptyset(&empty);
    sigprocmask(SIG_SETMASK, &empty, NULL);
    if (getppid() != owner || tcgetpgrp(STDIN_FILENO) != getpid()) _exit(126);
    // Low-overhead mode retains the two-second deltas and tunnel interfaces.
    execl("/usr/bin/nettop", "nettop", "-c", "-n", "-x", "-d", "-L", "0", "-s", "2",
          "-J", "interface,bytes_in,bytes_out", (char *)NULL);
    _exit(127);
}
