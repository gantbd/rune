#!/bin/sh
set -eu

here=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
root=${RUNE_ROOT:-$(CDPATH= cd -- "$here/../../.." && pwd)}
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT HUP INT TERM
production="$root/src/ocaml/custody/custody_stubs.c"
baseline=$(shasum -a 256 "$production" | awk '{print $1}')

run_mutant() {
  label=$1
  expression=$2
  case_root="$tmp/$label"
  mkdir "$case_root"
  git -C "$root" archive HEAD | tar -x -C "$case_root"
  candidate="$case_root/src/ocaml/custody/custody_stubs.c"
  before=$(shasum -a 256 "$candidate" | awk '{print $1}')
  perl -0pi -e "$expression" "$candidate"
  after=$(shasum -a 256 "$candidate" | awk '{print $1}')
  test "$before" != "$after"
  find /private/tmp -maxdepth 1 -name 'rune-capture-*' -print 2>/dev/null | sort >"$tmp/$label.before-captures"
  set +e
  RUNE_ROOT="$case_root" sh "$case_root/src/ocaml/test/run_scry_custody_gate_tests.sh" \
    >"$tmp/$label.out" 2>"$tmp/$label.err"
  mutant_status=$?
  set -e
  find /private/tmp -maxdepth 1 -name 'rune-capture-*' -print 2>/dev/null | sort >"$tmp/$label.after-captures"
  comm -13 "$tmp/$label.before-captures" "$tmp/$label.after-captures" | while IFS= read -r leaked; do
    case "$leaked" in /private/tmp/rune-capture-*) unlink "$leaked" ;; *) exit 1 ;; esac
  done
  test "$mutant_status" -ne 0
  test "$(shasum -a 256 "$production" | awk '{print $1}')" = "$baseline"
  printf 'KILLED %s\n' "$label"
}

run_mutant follow-parent-symlink \
  's/O_RDONLY \| O_DIRECTORY \| O_CLOEXEC \| O_NOFOLLOW/O_RDONLY | O_DIRECTORY | O_CLOEXEC/'
run_mutant accept-entry-symlink \
  's/if \(!S_ISREG\(entry.st_mode\)\) \{ errno = EINVAL; goto fail; \}//; s/O_RDONLY \| O_CLOEXEC \| O_NOFOLLOW \| O_NONBLOCK/O_RDONLY | O_CLOEXEC | O_NONBLOCK/; s/if \(fd < 0 \|\| fstat\(fd, &opened\) != 0 \|\| !same_identity\(&entry, &opened\)\) goto fail;/if (fd < 0 || fstat(fd, \&opened) != 0) goto fail;/; s/if \(fstatat\(dirfd, basename, &final_entry, AT_SYMLINK_NOFOLLOW\) != 0\n      \|\| !same_identity\(&opened, &final_entry\)\) goto fail;//'
run_mutant overwrite-publication \
  's/existing = compare_existing_fixed\(dirfd, basename, bytes, length, maximum, &compared\);/existing = 0; \/\* mutant bypasses preexisting entry settlement \*\//; s/, RENAME_EXCL/, 0/'
run_mutant retain-named-child-capture \
  's/if \(unlink\(path\) != 0\) \{ close\(fd\); fail_errno\("capture-unlink"\); \}/\/\* mutant retains addressable capture path \*\//'
run_mutant post-evidence-allocation \
  's/CAMLparam4\(v_fd, v_basename, v_maximum, v_bytes\);/CAMLparam4(v_fd, v_basename, v_maximum, v_bytes); (void)malloc(1);/'

test "$(shasum -a 256 "$production" | awk '{print $1}')" = "$baseline"
echo 'PASS custody mutants killed and exact source restored'
