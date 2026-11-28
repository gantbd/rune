#!/bin/sh
set -eu

here=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
root=${RUNE_ROOT:-$(CDPATH= cd -- "$here/../../.." && pwd)}
ocaml="$root/src/ocaml"
rune="$ocaml/_build/default/frontdoor/rune.exe"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT HUP INT TERM
capture_names_before=$(find /private/tmp -maxdepth 1 -name 'rune-capture-*' -print 2>/dev/null | sort)

(cd "$ocaml" && opam exec -- dune build ./frontdoor/rune.exe ./scry.exe)

# The terminal Scry settlement region is allocation-free by construction.
sed -n '/caml_rune_custody_settle_scry_destination/,/static uint64_t read_u64be/p' \
  "$ocaml/custody/custody_stubs.c" >"$tmp/settlement.c"
if grep -E 'malloc|calloc|realloc|strdup|caml_alloc|caml_copy|caml_fail|caml_raise' \
  "$tmp/settlement.c" >/dev/null; then
  echo 'post-evidence custody settlement contains allocation or exception path' >&2
  exit 1
fi
cp "$root/fsm/rune-parent-lifecycle-v1.machine.rune" "$tmp/source.rune"
"$rune" scry "$tmp/source.rune" -o "$tmp/expected.rune.ir"

ln -s source.rune "$tmp/source-link.rune"
set +e
"$rune" scry "$tmp/source-link.rune" -o "$tmp/source-link.rune.ir" \
  >"$tmp/source-entry-link.out" 2>"$tmp/source-entry-link.err"
source_entry_link_status=$?
set -e
test "$source_entry_link_status" -eq 2
test ! -e "$tmp/source-link.rune.ir"

mkdir "$tmp/real-parent"
cp "$tmp/source.rune" "$tmp/real-parent/source.rune"
ln -s real-parent "$tmp/link-parent"
set +e
"$rune" scry "$tmp/link-parent/source.rune" -o "$tmp/linked-source.rune.ir" \
  >"$tmp/source-link.out" 2>"$tmp/source-link.err"
source_link_status=$?
set -e
test "$source_link_status" -eq 2
test ! -e "$tmp/linked-source.rune.ir"

set +e
"$rune" scry "$tmp/source.rune" -o "$tmp/link-parent/output.rune.ir" \
  >"$tmp/parent-link.out" 2>"$tmp/parent-link.err"
parent_link_status=$?
set -e
test "$parent_link_status" -eq 2
test ! -e "$tmp/real-parent/output.rune.ir"

ln -s expected.rune.ir "$tmp/destination-link.rune.ir"
set +e
"$rune" scry "$tmp/source.rune" -o "$tmp/destination-link.rune.ir" \
  >"$tmp/destination-link.out" 2>"$tmp/destination-link.err"
destination_link_status=$?
set -e
test "$destination_link_status" -eq 2
test -L "$tmp/destination-link.rune.ir"

cp "$tmp/expected.rune.ir" "$tmp/reuse.rune.ir"
reuse_inode_before=$(stat -f '%d:%i' "$tmp/reuse.rune.ir")
"$rune" scry "$tmp/source.rune" -o "$tmp/reuse.rune.ir"
reuse_inode_after=$(stat -f '%d:%i' "$tmp/reuse.rune.ir")
test "$reuse_inode_before" = "$reuse_inode_after"
cmp "$tmp/expected.rune.ir" "$tmp/reuse.rune.ir"

printf sentinel >"$tmp/conflict.rune.ir"
conflict_before=$(shasum -a 256 "$tmp/conflict.rune.ir" | awk '{print $1}')
set +e
"$rune" scry "$tmp/source.rune" -o "$tmp/conflict.rune.ir" \
  >"$tmp/conflict.out" 2>"$tmp/conflict.err"
conflict_status=$?
set -e
test "$conflict_status" -eq 2
test "$(shasum -a 256 "$tmp/conflict.rune.ir" | awk '{print $1}')" = "$conflict_before"

"$rune" scry "$tmp/source.rune" -o "$tmp/new.rune.ir"
cmp "$tmp/expected.rune.ir" "$tmp/new.rune.ir"
test -z "$(find "$tmp" -name '.rune-custody-*' -print)"

# Race a no-replace creator against publication.  Either participant may win;
# Rune must never overwrite the independently published sentinel.
iteration=0
while test "$iteration" -lt 64; do
  destination="$tmp/race-$iteration.rune.ir"
  set +e
  "$rune" scry "$tmp/source.rune" -o "$destination" \
    >"$tmp/race-$iteration.out" 2>"$tmp/race-$iteration.err" &
  rune_pid=$!
  (set -C; printf sentinel >"$destination") 2>/dev/null
  creator_status=$?
  wait "$rune_pid"
  rune_status=$?
  set -e
  test ! -e "/tmp/rune-capture-$rune_pid-1"
  test ! -e "/tmp/rune-capture-$rune_pid-2"
  if test "$creator_status" -eq 0; then
    test "$rune_status" -eq 2
    test "$(cat "$destination")" = sentinel
  else
    test "$rune_status" -eq 0
    cmp "$tmp/expected.rune.ir" "$destination"
  fi
  iteration=$((iteration + 1))
done
test -z "$(find "$tmp" -name '.rune-custody-*' -print)"
capture_names_after=$(find /private/tmp -maxdepth 1 -name 'rune-capture-*' -print 2>/dev/null | sort)
test "$capture_names_after" = "$capture_names_before"

echo 'PASS retained-parent no-follow custody, exact reuse, conflict, and no-replace race'
