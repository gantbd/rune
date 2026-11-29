#include <caml/alloc.h>
#include <caml/fail.h>
#include <caml/memory.h>
#include <caml/mlvalues.h>

#include <errno.h>
#include <fcntl.h>
#include <limits.h>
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

CAMLprim value caml_rune_custody_anonymous_channel(value unit) {
  CAMLparam1(unit);
  CAMLlocal1(result);
  char path[] = "/tmp/rune-channel-XXXXXX";
  int creator = mkstemp(path);
  int read_fd, write_fd;
  if (creator < 0) fail_errno("channel-create");
  if (fchmod(creator, 0600) != 0) {
    close(creator); unlink(path); fail_errno("channel-mode");
  }
  read_fd = open(path, O_RDONLY | O_CLOEXEC);
  write_fd = open(path, O_WRONLY | O_CLOEXEC);
  if (read_fd < 0 || write_fd < 0) {
    if (read_fd >= 0) close(read_fd);
    if (write_fd >= 0) close(write_fd);
    close(creator); unlink(path); fail_errno("channel-open");
  }
  if (unlink(path) != 0) {
    close(read_fd); close(write_fd); close(creator); fail_errno("channel-unlink");
  }
  close(creator);
  result = caml_alloc_tuple(2);
  Store_field(result, 0, Val_int(read_fd));
  Store_field(result, 1, Val_int(write_fd));
  CAMLreturn(result);
}

CAMLprim value caml_rune_custody_write_once_at_zero(value v_fd, value v_bytes,
                                                     value v_length) {
  CAMLparam3(v_fd, v_bytes, v_length);
  int fd = Int_val(v_fd);
  const char *bytes = String_val(v_bytes);
  size_t length = Long_val(v_length);
  ssize_t count;
  struct stat observed;
  if (length > caml_string_length(v_bytes)) CAMLreturn(Val_false);
  do { count = pwrite(fd, bytes, length, 0); }
  while (count < 0 && errno == EINTR);
  if (count < 0 || (size_t)count != length || fstat(fd, &observed) != 0
      || !S_ISREG(observed.st_mode) || (size_t)observed.st_size != length)
    CAMLreturn(Val_false);
  CAMLreturn(Val_true);
}

CAMLprim value caml_rune_custody_evidence_fd_admitted(value v_fd) {
  CAMLparam1(v_fd);
  int fd = Int_val(v_fd);
  int flags = fcntl(fd, F_GETFL);
  struct stat observed;
  int admitted = flags >= 0 && (flags & O_ACCMODE) == O_RDWR
      && fstat(fd, &observed) == 0 && S_ISREG(observed.st_mode)
      && observed.st_nlink == 0 && observed.st_size == 0;
  CAMLreturn(Val_bool(admitted));
}

CAMLprim value caml_rune_custody_prepare_scry_destination(value v_path,
                                                           value v_maximum) {
  CAMLparam2(v_path, v_maximum);
  CAMLlocal2(result, basename_value);
  const char *path = String_val(v_path);
  const char *slash = strrchr(path, '/');
  const char *basename = slash == NULL ? path : slash + 1;
  size_t directory_length = slash == NULL ? 1 : (slash == path ? 1 : (size_t)(slash - path));
  size_t basename_length = strlen(basename);
  char directory[PATH_MAX];
  int dirfd;
  if (basename_length == 0 || basename_length > 1024 || directory_length >= sizeof(directory))
    caml_failwith("invalid-path");
  if (slash == NULL) { directory[0] = '.'; directory[1] = '\0'; }
  else if (slash == path) { directory[0] = '/'; directory[1] = '\0'; }
  else { memcpy(directory, path, directory_length); directory[directory_length] = '\0'; }
  dirfd = open(directory, O_RDONLY | O_DIRECTORY | O_CLOEXEC | O_NOFOLLOW);
  if (dirfd < 0) fail_errno("open-parent");
  basename_value = caml_copy_string(basename);
  result = caml_alloc_tuple(3);
  Store_field(result, 0, Val_int(dirfd));
  Store_field(result, 1, basename_value);
  Store_field(result, 2, v_maximum);
  CAMLreturn(result);
}

static int compare_existing_fixed(int dirfd, const char *basename,
                                  const char *bytes, size_t length,
                                  size_t maximum, size_t *compared) {
  struct stat entry, opened, after, final_entry;
  char buffer[4096];
  size_t offset = 0;
  int fd;
  *compared = 0;
  if (fstatat(dirfd, basename, &entry, AT_SYMLINK_NOFOLLOW) != 0) {
    if (errno == ENOENT) return 0;
    return -4;
  }
  if (!S_ISREG(entry.st_mode)) return -3;
  if (entry.st_size < 0 || (uint64_t)entry.st_size > maximum) return -2;
  if ((size_t)entry.st_size != length) return -1;
  fd = openat(dirfd, basename, O_RDONLY | O_CLOEXEC | O_NOFOLLOW);
  if (fd < 0 || fstat(fd, &opened) != 0 || !same_identity(&entry, &opened)) {
    if (fd >= 0) close(fd); return -4;
  }
  while (offset < length) {
    size_t wanted = length - offset < sizeof(buffer) ? length - offset : sizeof(buffer);
    ssize_t count = read(fd, buffer, wanted);
    size_t index;
    if (count < 0) { if (errno == EINTR) continue; close(fd); return -4; }
    if (count == 0) { close(fd); return -4; }
    for (index = 0; index < (size_t)count; index++) {
      /* compared includes the first unequal byte, matching frozen J. */
      /* No heap allocation occurs on this terminal path. */
      if (buffer[index] != bytes[offset + index]) {
        *compared = offset + index + 1; close(fd); return -1;
      }
    }
    offset += (size_t)count;
  }
  *compared = length;
  if (fstat(fd, &after) != 0 || !same_snapshot(&opened, &after)
      || fstatat(dirfd, basename, &final_entry, AT_SYMLINK_NOFOLLOW) != 0
      || !same_identity(&opened, &final_entry)) {
    close(fd); return -4;
  }
  close(fd);
  return 1;
}

CAMLprim value caml_rune_custody_settle_scry_destination(value v_fd,
                                                          value v_basename,
                                                          value v_maximum,
                                                          value v_bytes) {
  CAMLparam4(v_fd, v_basename, v_maximum, v_bytes);
  int dirfd = Int_val(v_fd), fd = -1, existing, code = 0;
  const char *basename = String_val(v_basename), *bytes = String_val(v_bytes);
  size_t maximum = Long_val(v_maximum), length = caml_string_length(v_bytes);
  size_t compared = 0, offset = 0;
  char temporary[96];
  ssize_t count;
  static unsigned long counter = 0;
  if (length > maximum) CAMLreturn(Val_long(2));
  existing = compare_existing_fixed(dirfd, basename, bytes, length, maximum, &compared);
  if (existing == 1) CAMLreturn(Val_long((compared << 4) | 0));
  if (existing < 0) {
    code = existing == -1 ? 1 : existing == -2 ? 2 : existing == -3 ? 3 : 4;
    CAMLreturn(Val_long((compared << 4) | (size_t)code));
  }
  snprintf(temporary, sizeof(temporary), ".rune-scry-%ld-%lu", (long)getpid(), ++counter);
  fd = openat(dirfd, temporary, O_WRONLY | O_CREAT | O_EXCL | O_CLOEXEC | O_NOFOLLOW, 0600);
  if (fd < 0) CAMLreturn(Val_long(5));
  while (offset < length) {
    count = write(fd, bytes + offset, length - offset);
    if (count < 0) { if (errno == EINTR) continue; goto publish_fail; }
    offset += (size_t)count;
  }
  if (fsync(fd) != 0 || close(fd) != 0) { fd = -1; goto publish_fail; }
  fd = -1;
#if defined(__APPLE__)
  if (renameatx_np(dirfd, temporary, dirfd, basename, RENAME_EXCL) != 0) {
#else
  if (linkat(dirfd, temporary, dirfd, basename, 0) != 0 || unlinkat(dirfd, temporary, 0) != 0) {
#endif
    unlinkat(dirfd, temporary, 0);
    CAMLreturn(Val_long(5));
  }
  CAMLreturn(Val_long(0));
publish_fail:
  if (fd >= 0) close(fd);
  unlinkat(dirfd, temporary, 0);
  CAMLreturn(Val_long(5));
}

static uint64_t read_u64be(const unsigned char *bytes) {
  uint64_t value = 0;
  int index;
  for (index = 0; index < 8; index++) value = (value << 8) | bytes[index];
  return value;
}

static void write_u16be(unsigned char *bytes, uint16_t value) {
  bytes[0] = (unsigned char)(value >> 8); bytes[1] = (unsigned char)value;
}

static void write_u64be(unsigned char *bytes, uint64_t value) {
  int index;
  for (index = 0; index < 8; index++) bytes[index] = (unsigned char)(value >> (56 - 8 * index));
}

CAMLprim value caml_rune_custody_rewrite_scry_receipt(value v_bytes,
                                                       value v_observation) {
  CAMLparam2(v_bytes, v_observation);
  unsigned char *bytes = (unsigned char *)Bytes_val(v_bytes);
  size_t observation = Long_val(v_observation), code = observation & 0xf;
  size_t compared = observation >> 4;
  uint16_t ordinal = code == 1 ? 17 : 16;
  uint64_t work = read_u64be(bytes + 36), ir_length = read_u64be(bytes + 28);
  static const unsigned char digest16[32] = {
    0x23,0x33,0x6d,0xaf,0x29,0x28,0x0a,0xa5,0x5e,0x53,0xc1,0x88,0xf4,0xf2,0x09,0xea,
    0xf0,0x76,0x29,0xa1,0x72,0xba,0x37,0xcb,0xb0,0xff,0x66,0x20,0x0e,0x07,0xc3,0x3e };
  static const unsigned char digest17[32] = {
    0x10,0x04,0x42,0x83,0x95,0x25,0xf8,0xf0,0x38,0xe8,0x4d,0xc5,0x37,0x2b,0x97,0x43,
    0x30,0x9a,0xe0,0x2b,0x11,0x89,0x64,0x64,0x05,0x40,0xf1,0xdb,0x52,0x34,0xa0,0x2e };
  if (caml_string_length(v_bytes) < 284 || code == 0) CAMLreturn(Val_unit);
  if (code == 1) work = work - ir_length + compared + 47;
  else work += 47;
  write_u16be(bytes + 10, 1);
  write_u16be(bytes + 12, ordinal);
  write_u16be(bytes + 14, 1);
  bytes[16] = 8;
  write_u64be(bytes + 36, work);
  write_u64be(bytes + 76, 47);
  memcpy(bytes + 244, code == 1 ? digest17 : digest16, 32);
  CAMLreturn(Val_unit);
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
                            const char *bytes, size_t length, size_t maximum,
                            int required_execute, size_t *compared) {
  struct stat entry, opened, after, final_entry;
  char *buffer = NULL;
  size_t used = 0;
  ssize_t count;
  int fd;
  *compared = 0;
  if (fstatat(dirfd, basename, &entry, AT_SYMLINK_NOFOLLOW) != 0) {
    if (errno == ENOENT) return 0;
    return -4;
  }
  if (!S_ISREG(entry.st_mode)) return -3;
  if (required_execute && (entry.st_mode & S_IXUSR) == 0) return -5;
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
  if (used != length) { free(buffer); return -1; }
  while (*compared < length && buffer[*compared] == bytes[*compared])
    (*compared)++;
  if (*compared != length) {
    (*compared)++;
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
  size_t compared = 0;
  ssize_t count;
  static unsigned long counter = 0;
  if (length > maximum) caml_failwith("output-bound");
  dirfd = open_parent(path, &basename);
  existing = compare_existing(dirfd, basename, bytes, length, maximum, 0, &compared);
  if (existing == 1) goto success;
  if (existing < 0) {
    free(basename); close(dirfd);
    if (existing == -1) {
      char message[96];
      snprintf(message, sizeof(message), "destination-conflict:%zu", compared);
      caml_failwith(message);
    }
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
      existing = compare_existing(dirfd, basename, bytes, length, maximum, 0, &compared);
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

CAMLprim value caml_rune_custody_publish_executable_or_reuse(
    value v_path, value v_bytes, value v_maximum) {
  CAMLparam3(v_path, v_bytes, v_maximum);
  const char *path = String_val(v_path), *bytes = String_val(v_bytes);
  size_t length = caml_string_length(v_bytes), maximum = Long_val(v_maximum), offset = 0;
  char *basename = NULL, temporary[96];
  int dirfd = -1, fd = -1;
  int existing;
  size_t compared = 0;
  ssize_t count;
  struct stat prepared;
  static unsigned long counter = 0;
  if (length > maximum) caml_failwith("output-bound");
  dirfd = open_parent(path, &basename);
  existing = compare_existing(dirfd, basename, bytes, length, maximum, 1, &compared);
  if (existing == 1) goto success;
  if (existing < 0) {
    free(basename); close(dirfd);
    if (existing == -1) {
      char message[96];
      snprintf(message, sizeof(message), "destination-conflict:%zu", compared);
      caml_failwith(message);
    }
    if (existing == -2) caml_failwith("destination-bound");
    if (existing == -3) caml_failwith("destination-kind");
    if (existing == -5) caml_failwith("destination-mode");
    caml_failwith("destination-changed");
  }
  snprintf(temporary, sizeof(temporary), ".rune-exec-custody-%ld-%lu",
           (long)getpid(), ++counter);
  fd = openat(dirfd, temporary,
              O_WRONLY | O_CREAT | O_EXCL | O_CLOEXEC | O_NOFOLLOW, 0600);
  if (fd < 0) goto fail;
  while (offset < length) {
    count = write(fd, bytes + offset, length - offset);
    if (count < 0) { if (errno == EINTR) continue; goto fail; }
    offset += (size_t)count;
  }
  if (fchmod(fd, 0700) != 0 || fstat(fd, &prepared) != 0
      || !S_ISREG(prepared.st_mode) || (prepared.st_mode & 0777) != 0700
      || fsync(fd) != 0 || close(fd) != 0) {
    fd = -1; goto fail;
  }
  fd = -1;
#if defined(__APPLE__)
  if (renameatx_np(dirfd, temporary, dirfd, basename, RENAME_EXCL) != 0) {
#else
  if (linkat(dirfd, temporary, dirfd, basename, 0) != 0
      || unlinkat(dirfd, temporary, 0) != 0) {
#endif
    int saved = errno;
    unlinkat(dirfd, temporary, 0);
    errno = saved;
    if (errno == EEXIST) {
      existing = compare_existing(dirfd, basename, bytes, length, maximum, 1, &compared);
      if (existing == 1) goto success;
      if (existing == -5) {
        free(basename); close(dirfd); caml_failwith("destination-mode");
      }
    }
    goto fail;
  }
success:
  free(basename); close(dirfd); CAMLreturn(Val_unit);
fail:
  if (fd >= 0) close(fd);
  if (dirfd >= 0) unlinkat(dirfd, temporary, 0);
  free(basename);
  if (dirfd >= 0) close(dirfd);
  fail_errno("publish-executable-custody");
  CAMLreturn(Val_unit);
}
