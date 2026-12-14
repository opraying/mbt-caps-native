#ifndef _FILE_OFFSET_BITS
#define _FILE_OFFSET_BITS 64
#endif

#include <moonbit.h>
#include <stdint.h>

#if !defined(_WIN32)
#include <errno.h>
#include <fcntl.h>
#include <stdlib.h>
#include <string.h>
#include <sys/file.h>
#include <sys/stat.h>
#include <unistd.h>

MOONBIT_FFI_EXPORT int32_t caps_linux_flock_acquire(moonbit_bytes_t path_utf8) {
  if (!path_utf8) return -1;
  int len = Moonbit_array_length(path_utf8);
  if (len <= 0 || memchr(path_utf8, '\0', (size_t)len) != NULL) return -1;
  char *cpath = (char *)malloc((size_t)len + 1);
  if (!cpath) return -1;
  memcpy(cpath, path_utf8, (size_t)len);
  cpath[len] = '\0';
  int fd = open(cpath, O_CREAT | O_RDWR | O_CLOEXEC, 0600);
  free(cpath);
  if (fd < 0) return -1;
  if (flock(fd, LOCK_EX | LOCK_NB) != 0) {
    close(fd);
    return -1;
  }
  return (int32_t)fd;
}

MOONBIT_FFI_EXPORT void caps_linux_flock_release(int32_t fd) {
  if (fd >= 0) {
    flock((int)fd, LOCK_UN);
    close((int)fd);
  }
}

MOONBIT_FFI_EXPORT int64_t caps_linux_stat_size(moonbit_bytes_t path_utf8) {
  if (!path_utf8) return -1;
  int len = Moonbit_array_length(path_utf8);
  if (len <= 0 || memchr(path_utf8, '\0', (size_t)len) != NULL) return -1;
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

MOONBIT_FFI_EXPORT int32_t caps_linux_pread(
    moonbit_bytes_t path_utf8,
    uint8_t *out_buf,
    int64_t offset,
    int32_t max_len,
    int64_t *total_out) {
  if (!path_utf8 || !out_buf || !total_out || offset < 0 || max_len < 0) {
    return -1;
  }
  int len = Moonbit_array_length(path_utf8);
  int buf_len = Moonbit_array_length(out_buf);
  if (len <= 0 || max_len > buf_len) return -1;
  if (memchr(path_utf8, '\0', (size_t)len) != NULL) return -1;
  char *cpath = (char *)malloc((size_t)len + 1);
  if (!cpath) return -1;
  memcpy(cpath, path_utf8, (size_t)len);
  cpath[len] = '\0';
  int fd = open(cpath, O_RDONLY | O_CLOEXEC);
  free(cpath);
  if (fd < 0) return -1;
  struct stat st;
  if (fstat(fd, &st) != 0) {
    close(fd);
    return -1;
  }
  if (S_ISDIR(st.st_mode)) {
    close(fd);
    return -2;
  }
  int64_t total = (int64_t)st.st_size;
  *total_out = total;
  if (max_len == 0 || offset >= total) {
    close(fd);
    return 0;
  }
  int32_t want = max_len;
  if ((int64_t)want > total - offset) {
    want = (int32_t)(total - offset);
  }
  int32_t got = 0;
  while (got < want) {
    ssize_t n = pread(fd, out_buf + got, (size_t)(want - got), (off_t)(offset + got));
    if (n > 0) {
      got += (int32_t)n;
    } else if (n == 0) {
      break;
    } else if (errno == EINTR) {
      continue;
    } else {
      close(fd);
      return -1;
    }
  }
  close(fd);
  return got;
}
#else
MOONBIT_FFI_EXPORT int32_t caps_linux_flock_acquire(moonbit_bytes_t path_utf8) {
  (void)path_utf8;
  return -1;
}

MOONBIT_FFI_EXPORT void caps_linux_flock_release(int32_t fd) {
  (void)fd;
}

MOONBIT_FFI_EXPORT int64_t caps_linux_stat_size(moonbit_bytes_t path_utf8) {
  (void)path_utf8;
  return -1;
}

MOONBIT_FFI_EXPORT int32_t caps_linux_pread(
    moonbit_bytes_t path_utf8,
    uint8_t *out_buf,
    int64_t offset,
    int32_t max_len,
    int64_t *total_out) {
  (void)path_utf8;
  (void)out_buf;
  (void)offset;
  (void)max_len;
  if (total_out) *total_out = 0;
  return -1;
}
#endif
