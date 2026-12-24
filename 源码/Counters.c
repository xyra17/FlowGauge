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
#include <fcntl.h>
int terminalpair(int *master, int *slave) {
    if(openpty(master,slave,NULL,NULL,NULL)!=0)return -1;
    fcntl(*master,F_SETFD,FD_CLOEXEC);
    fcntl(*slave,F_SETFD,FD_CLOEXEC);
    return 0;
}
