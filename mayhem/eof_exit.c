// mayhem/eof_exit.c — terminal and input-stream stand-in linked into every ttyplot fuzz/test binary
// (-Wl,--wrap=select,--wrap=read,--wrap=gettimeofday). It wraps only libc calls; no ttyplot code
// is replaced, only the environment ttyplot normally runs in is simulated.
//
// select(): ttyplot is interactive. After stdin reaches EOF it shows "input stream closed" and
//   waits in select() for the user to press 'q' on /dev/tty or hit Ctrl-C. Under a fuzzer there
//   is no user, so every input would hang. Once ttyplot stops watching stdin (it saw EOF), raise
//   SIGINT — exactly what Ctrl-C does — so ttyplot's own signal pipe ends the main loop and calls
//   endwin().
//
// read() on stdin: ttyplot's normal input is a live producer (`ping | ttyplot`, a script printing
//   one sample per second), so each record arrives in its own read() on its own main-loop
//   wake-up. A fuzz input is a whole file, which one read() would swallow in a single chunk. Return
//   at most one line per read() on stdin, so every line is handled on its own wake-up as it would
//   be from a live stream. Other descriptors (the signal pipe, /dev/tty) are passed through.
//
// gettimeofday(): rate mode (-r) divides each sample's delta by the time since the previous
//   sample, taken from gettimeofday() once per wake-up. Real wall-clock deltas would make every
//   run differ (and all records of one chunk would get dt == 0). Simulate a producer emitting one
//   line per second: the clock starts at a fixed epoch and advances exactly 1 s on every call, so
//   every record gets the same deterministic dt > 0 and an input replays identically. The clock
//   text in the header is separately frozen by ttyplot's own FAKETIME switch.
#include <signal.h>
#include <stddef.h>
#include <sys/select.h>
#include <sys/time.h>
#include <sys/types.h>
#include <unistd.h>

int __real_select(int, fd_set *, fd_set *, fd_set *, struct timeval *);
ssize_t __real_read(int, void *, size_t);

int __wrap_select(int n, fd_set *r, fd_set *w, fd_set *e, struct timeval *t) {
    if (r && !FD_ISSET(STDIN_FILENO, r)) raise(SIGINT);
    return __real_select(n, r, w, e, t);
}

ssize_t __wrap_read(int fd, void *buf, size_t count) {
    if (fd != STDIN_FILENO || count == 0) return __real_read(fd, buf, count);
    char *p = buf;
    size_t len = 0;
    while (len < count) {
        ssize_t r = __real_read(fd, p + len, 1);
        if (r < 0) return len ? (ssize_t)len : r;
        if (r == 0) break;
        if (p[len++] == '\n') break;
    }
    return (ssize_t)len;
}

int __wrap_gettimeofday(struct timeval *tv, void *tz) {
    static time_t fake_sec = 1700000000;
    (void)tz;
    if (tv) {
        tv->tv_sec = fake_sec++;
        tv->tv_usec = 0;
    }
    return 0;
}
