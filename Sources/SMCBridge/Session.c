#include "SMCBridge.h"
#include <sys/socket.h>
#include <sys/stat.h>
#include <sys/un.h>
#include <poll.h>
#include <fcntl.h>
#include <unistd.h>
#include <string.h>

static int open_socket(const char *path, struct sockaddr_un *addr) {
    addr->sun_len = sizeof(*addr);
    addr->sun_family = AF_UNIX;
    if (strlcpy(addr->sun_path, path, sizeof(addr->sun_path)) >= sizeof(addr->sun_path)) return -1;
    int fd = socket(AF_UNIX, SOCK_STREAM, 0);
    if (fd >= 0 && fcntl(fd, F_SETFD, FD_CLOEXEC) < 0) {
        close(fd);
        return -1;
    }
    return fd;
}

static int checked(int fd, uid_t uid, pid_t pid) {
    uid_t peer;
    gid_t group;
    pid_t actual;
    int enabled = 1;
    socklen_t len = sizeof(actual);
    if (fcntl(fd, F_SETFD, FD_CLOEXEC) == 0 &&
        getpeereid(fd, &peer, &group) == 0 && peer == uid &&
        (!pid || (getsockopt(fd, SOL_LOCAL, LOCAL_PEERPID, &actual, &len) == 0 && actual == pid)) &&
        setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &enabled, sizeof(enabled)) == 0) return fd;
    close(fd);
    return -1;
}

int session_listen(const char *path) {
    struct sockaddr_un addr = {0};
    int fd = open_socket(path, &addr);
    if (fd < 0) return -1;
    if (bind(fd, (struct sockaddr *)&addr, sizeof(addr)) == 0) {
        if (chmod(path, 0600) == 0 && listen(fd, 1) == 0) return fd;
        unlink(path);
    }
    close(fd);
    return -1;
}

int session_accept(int server, uint32_t expected_uid, int wait_ms) {
    struct pollfd listener = { .fd = server, .events = POLLIN };
    if (poll(&listener, 1, wait_ms) < 1 || !(listener.revents & POLLIN)) return -1;
    int fd = accept(server, NULL, NULL);
    return fd < 0 ? -1 : checked(fd, expected_uid, 0);
}

int session_connect(const char *path, uint32_t expected_uid, int expected_pid) {
    struct sockaddr_un addr = {0};
    int fd = open_socket(path, &addr);
    if (fd < 0) return -1;
    if (connect(fd, (struct sockaddr *)&addr, sizeof(addr)) == 0) {
        return checked(fd, expected_uid, expected_pid);
    }
    close(fd);
    return -1;
}
