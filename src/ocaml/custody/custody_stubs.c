#include <caml/alloc.h>
#include <caml/fail.h>
#include <caml/memory.h>
#include <caml/mlvalues.h>

#include <errno.h>
#include <fcntl.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <sys/types.h>
#include <unistd.h>

#ifndef RENAME_EXCL
#define RENAME_EXCL 0x00000004
#endif

static void fail_errno(const char *stage) {
  char message[160];
  snprintf(message, sizeof(message), "%s:%d", stage, errno);
  caml_failwith(message);
}

static int same_identity(const struct stat *a, const struct stat *b) {
  return S_ISREG(a->st_mode) && S_ISREG(b->st_mode)
      && a->st_dev == b->st_dev && a->st_ino == b->st_ino;
}

static int same_snapshot(const struct stat *a, const struct stat *b) {
  return same_identity(a, b) && a->st_size == b->st_size
#if defined(__APPLE__)
      && a->st_mtimespec.tv_sec == b->st_mtimespec.tv_sec
      && a->st_mtimespec.tv_nsec == b->st_mtimespec.tv_nsec
      && a->st_ctimespec.tv_sec == b->st_ctimespec.tv_sec
      && a->st_ctimespec.tv_nsec == b->st_ctimespec.tv_nsec
#else
      && a->st_mtim.tv_sec == b->st_mtim.tv_sec
      && a->st_mtim.tv_nsec == b->st_mtim.tv_nsec
      && a->st_ctim.tv_sec == b->st_ctim.tv_sec
      && a->st_ctim.tv_nsec == b->st_ctim.tv_nsec
#endif
      ;
}

static void split_path(const char *path, char **directory, char **basename) {
  char *copy = strdup(path);
  char *slash;
  if (copy == NULL) fail_errno("strdup");
  slash = strrchr(copy, '/');
  if (slash == NULL) {
    *directory = strdup(".");
    *basename = copy;
  } else {
    *basename = strdup(slash + 1);
    if (slash == copy) slash[1] = '\0'; else *slash = '\0';
    *directory = copy;
  }
  if (*directory == NULL || *basename == NULL || **basename == '\0') {
    free(*directory); free(*basename); caml_failwith("invalid-path");
  }
}

static int open_parent(const char *path, char **basename) {
  char *directory = NULL;
  int dirfd;
  split_path(path, &directory, basename);
  dirfd = open(directory, O_RDONLY | O_DIRECTORY | O_CLOEXEC | O_NOFOLLOW);
  free(directory);
  if (dirfd < 0) { free(*basename); fail_errno("open-parent"); }
  return dirfd;
}

CAMLprim value caml_rune_custody_anonymous_temp(value unit) {
  CAMLparam1(unit);
  char path[] = "/tmp/rune-capture-XXXXXX";
  int fd = mkstemp(path);
  if (fd < 0) fail_errno("capture-create");
  if (unlink(path) != 0) { close(fd); fail_errno("capture-unlink"); }
  CAMLreturn(Val_int(fd));
}

CAMLprim value caml_rune_custody_read_regular(value v_path, value v_maximum) {
  CAMLparam2(v_path, v_maximum);
  CAMLlocal1(result);
  const char *path = String_val(v_path);
  size_t maximum = Long_val(v_maximum);
  char *basename = NULL;
  char *buffer = NULL;
  int dirfd = -1, fd = -1;
  struct stat entry, opened, after, final_entry;
  size_t used = 0;
  ssize_t count;

  dirfd = open_parent(path, &basename);
  if (fstatat(dirfd, basename, &entry, AT_SYMLINK_NOFOLLOW) != 0) goto fail;
  if (!S_ISREG(entry.st_mode)) { errno = EINVAL; goto fail; }
  fd = openat(dirfd, basename, O_RDONLY | O_CLOEXEC | O_NOFOLLOW | O_NONBLOCK);
  if (fd < 0 || fstat(fd, &opened) != 0 || !same_identity(&entry, &opened)) goto fail;
  if (opened.st_size < 0 || (uint64_t)opened.st_size > maximum) {
    free(basename); close(fd); close(dirfd); caml_failwith("source-bound");
  }
  buffer = malloc(maximum + 1);
  if (buffer == NULL) goto fail;
  while (used <= maximum) {
    count = read(fd, buffer + used, maximum + 1 - used);
    if (count < 0) { if (errno == EINTR) continue; goto fail; }
    if (count == 0) break;
    used += (size_t)count;
  }
  if (used > maximum) {
    free(buffer); free(basename); close(fd); close(dirfd); caml_failwith("source-bound");
  }
  if (fstat(fd, &after) != 0 || !same_snapshot(&opened, &after)) goto fail;
  if (fstatat(dirfd, basename, &final_entry, AT_SYMLINK_NOFOLLOW) != 0
      || !same_identity(&opened, &final_entry)) goto fail;
  result = caml_alloc_initialized_string(used, buffer);
  free(buffer); free(basename); close(fd); close(dirfd);
  CAMLreturn(result);
fail:
  free(buffer); free(basename); if (fd >= 0) close(fd); if (dirfd >= 0) close(dirfd);
  fail_errno("read-custody");
  CAMLreturn(Val_unit);
}

static int compare_existing(int dirfd, const char *basename,
                            const char *bytes, size_t length, size_t maximum) {
  struct stat entry, opened, after, final_entry;
  char *buffer = NULL;
  size_t used = 0;
  ssize_t count;
  int fd;
  if (fstatat(dirfd, basename, &entry, AT_SYMLINK_NOFOLLOW) != 0) {
    if (errno == ENOENT) return 0;
    return -4;
  }
  if (!S_ISREG(entry.st_mode)) return -3;
  if (entry.st_size < 0 || (uint64_t)entry.st_size > maximum)
    return -2;
  fd = openat(dirfd, basename, O_RDONLY | O_CLOEXEC | O_NOFOLLOW);
  if (fd < 0 || fstat(fd, &opened) != 0 || !same_identity(&entry, &opened)) {
    if (fd >= 0) close(fd); return -4;
  }
  buffer = malloc(length + 1);
  if (buffer == NULL) { close(fd); return -4; }
  while (used <= length) {
    count = read(fd, buffer + used, length + 1 - used);
    if (count < 0) { if (errno == EINTR) continue; free(buffer); close(fd); return -4; }
    if (count == 0) break;
    used += (size_t)count;
  }
  if (fstat(fd, &after) != 0 || !same_snapshot(&opened, &after)
      || fstatat(dirfd, basename, &final_entry, AT_SYMLINK_NOFOLLOW) != 0
      || !same_identity(&opened, &final_entry)) {
    free(buffer); close(fd); return -4;
  }
  close(fd);
  if (used != length || memcmp(buffer, bytes, length) != 0) {
    free(buffer); return -1;
  }
  free(buffer);
  return 1;
}

CAMLprim value caml_rune_custody_publish_or_reuse(value v_path, value v_bytes,
                                                   value v_maximum) {
  CAMLparam3(v_path, v_bytes, v_maximum);
  const char *path = String_val(v_path), *bytes = String_val(v_bytes);
  size_t length = caml_string_length(v_bytes), maximum = Long_val(v_maximum), offset = 0;
  char *basename = NULL, temporary[96];
  int dirfd = -1, fd = -1;
  int existing;
  ssize_t count;
  static unsigned long counter = 0;
  if (length > maximum) caml_failwith("output-bound");
  dirfd = open_parent(path, &basename);
  existing = compare_existing(dirfd, basename, bytes, length, maximum);
  if (existing == 1) goto success;
  if (existing < 0) {
    free(basename); close(dirfd);
    if (existing == -1) caml_failwith("destination-conflict");
    if (existing == -2) caml_failwith("destination-bound");
    if (existing == -3) caml_failwith("destination-kind");
    caml_failwith("destination-changed");
  }
  snprintf(temporary, sizeof(temporary), ".rune-custody-%ld-%lu", (long)getpid(), ++counter);
  fd = openat(dirfd, temporary, O_WRONLY | O_CREAT | O_EXCL | O_CLOEXEC | O_NOFOLLOW, 0600);
  if (fd < 0) goto fail;
  while (offset < length) {
    count = write(fd, bytes + offset, length - offset);
    if (count < 0) { if (errno == EINTR) continue; goto fail; }
    offset += (size_t)count;
  }
  if (fsync(fd) != 0 || close(fd) != 0) { fd = -1; goto fail; }
  fd = -1;
#if defined(__APPLE__)
  if (renameatx_np(dirfd, temporary, dirfd, basename, RENAME_EXCL) != 0) {
#else
  if (linkat(dirfd, temporary, dirfd, basename, 0) != 0 || unlinkat(dirfd, temporary, 0) != 0) {
#endif
    int saved = errno;
    unlinkat(dirfd, temporary, 0);
    errno = saved;
    if (errno == EEXIST) {
      existing = compare_existing(dirfd, basename, bytes, length, maximum);
      if (existing == 1) goto success;
    }
    goto fail;
  }
success:
  free(basename); close(dirfd); CAMLreturn(Val_unit);
fail:
  if (fd >= 0) close(fd); if (dirfd >= 0) unlinkat(dirfd, temporary, 0);
  free(basename); if (dirfd >= 0) close(dirfd); fail_errno("publish-custody");
  CAMLreturn(Val_unit);
}
