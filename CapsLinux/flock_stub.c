#include <moonbit.h>
#include <stdint.h>

#if !defined(_WIN32)
#include <fcntl.h>
#include <stdlib.h>
#include <string.h>
#include <sys/file.h>
#include <sys/stat.h>
#include <unistd.h>

int32_t caps_linux_flock_acquire(moonbit_bytes_t path_utf8) {
  int len = Moonbit_array_length(path_utf8);
  if (len <= 0) return -1;
  char *cpath = (char *)malloc((size_t)len + 1);
  if (!cpath) return -1;
  memcpy(cpath, path_utf8, (size_t)len);
  cpath[len] = '\0';
  int fd = open(cpath, O_CREAT | O_RDWR, 0600);
  free(cpath);
  if (fd < 0) return -1;
  if (flock(fd, LOCK_EX | LOCK_NB) != 0) {
    close(fd);
    return -1;
  }
  return (int32_t)fd;
}

void caps_linux_flock_release(int32_t fd) {
  if (fd >= 0) {
    flock((int)fd, LOCK_UN);
    close((int)fd);
  }
}

int64_t caps_linux_stat_size(moonbit_bytes_t path_utf8) {
  int len = Moonbit_array_length(path_utf8);
  if (len <= 0) return -1;
  char *cpath = (char *)malloc((size_t)len + 1);
  if (!cpath) return -1;
  memcpy(cpath, path_utf8, (size_t)len);
  cpath[len] = '\0';
  struct stat st;
  int rc = stat(cpath, &st);
  free(cpath);
  if (rc != 0) return -1;
  return (int64_t)st.st_size;
}
#else
int32_t caps_linux_flock_acquire(moonbit_bytes_t path_utf8) {
  (void)path_utf8;
  return -1;
}

void caps_linux_flock_release(int32_t fd) {
  (void)fd;
}

int64_t caps_linux_stat_size(moonbit_bytes_t path_utf8) {
  (void)path_utf8;
  return -1;
}
#endif
