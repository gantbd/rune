# The shared mutation engine of the suites that mutate a source file and require their checks to catch it.
#
# A suite defines, before sourcing this file: root (the tree under test), script (its own absolute path), tmp (its private
# directory), here, and the functions build and suite (suite 1 is the quiet, fail-fast run). Then:
#
#   . "$here/mutant_lib.sh"; modrel=src/ocaml/frontdoor/x.ml; mutant_init "$@"
#   mutant  "description" 'OLD' 'NEW' [ARG [FILE]]  one mutation of $modrel (or FILE), OLD occurring exactly once; the suite runs with ARG
#   mutant2 "description" 'OLD1' 'NEW1' 'OLD2' 'NEW2'   a check made in two places, removed in both
#   run_mutants                                    run every recorded mutant and report in the order recorded
#
# Every mutant is applied to a private copy-on-write clone of the tree (cp -c on APFS), built there and checked there, so the tree
# under test is never edited: a mutant cannot be left behind by a killed run, and mutants run in parallel (MUTANT_JOBS, default 6).
# Results: 1 caught (the suite failed), 0 survived, 5 the mutant did not build, 4 the mutation did not apply exactly once.
mut_mode=all; mut_target=""; mut_n=0
mutant_init() {
  mut_dir="$tmp/mutants"; mkdir -p "$mut_dir"
  case "${1:-}" in
    --suite) suite "${MUT_ARG:-1}" >/dev/null 2>&1; exit $? ;;
    --mutant) mut_mode=one; mut_target=$2 ;;
  esac
}
mutant() { # DESCRIPTION OLD NEW [SUITE-ARGUMENT [FILE]]: the argument is what the suite is run with (default 1), the file what is mutated (default $modrel)
  mut_n=$((mut_n + 1))
  target=${5:-$modrel}; target=${target#"$root"/}
  printf '%s' "$1" >"$mut_dir/$mut_n.desc"; printf '%s' "$target" >"$mut_dir/$mut_n.file"; printf '%s' "${4:-1}" >"$mut_dir/$mut_n.arg"
  printf '%s' "$2" >"$mut_dir/$mut_n.old"; printf '%s' "$3" >"$mut_dir/$mut_n.new"
}
mutant2() { # DESCRIPTION OLD1 NEW1 OLD2 NEW2
  mutant "$1" "$2" "$3"
  printf '%s' "$4" >"$mut_dir/$mut_n.old2"; printf '%s' "$5" >"$mut_dir/$mut_n.new2"
}
mut_clone() { cp -cR "$1" "$2" 2>/dev/null || cp -R "$1" "$2"; }
mut_run_one() {
  d="$mut_dir/$1"; clone="$tmp/clone"
  mut_clone "$root" "$clone" || exit 3
  python3 - "$clone/$(cat "$d.file")" "$d" <<'PY' || exit 4
import sys, os
path, d = sys.argv[1:]
s = open(path).read()
pairs = [(open(d + '.old').read(), open(d + '.new').read())]
if os.path.exists(d + '.old2'): pairs.append((open(d + '.old2').read(), open(d + '.new2').read()))
for old, new in pairs:
    if s.count(old) != 1:
        print(f'the mutation does not apply exactly once ({s.count(old)}): {old[:100]}', file=sys.stderr); sys.exit(4)
    s = s.replace(old, new, 1)
open(path, 'w').write(s)
PY
  (cd "$clone/src/ocaml" && opam exec -- dune build $mut_targets 2>/dev/null) || { rm -rf "$clone"; exit 5; }
  RUNE_ROOT="$clone" MUTANT_CHILD=1 MUT_ARG="$(cat "$d.arg")" sh "$script" --suite
  rc=$?; rm -rf "$clone"; exit $rc
}
run_mutants() {
  [ "$mut_mode" = one ] && mut_run_one "$mut_target"
  # MUTANT_SKIP=1 (make test-fast): the baseline checks only; the mutants are named, not run, and never reported as caught
  if [ -n "${MUTANT_SKIP:-}" ]; then echo "  SKIP $mut_n mutants (MUTANT_SKIP set): the mutation checks did not run"; return 0; fi
  : >"$tmp/results"
  seq 1 "$mut_n" | xargs -P "${MUTANT_JOBS:-6}" -I{} sh -c 'sh "$0" --mutant {} >/dev/null 2>&1; echo "{} $?" >>"$1"' "$script" "$tmp/results"
  i=1
  while [ "$i" -le "$mut_n" ]; do
    rc=$(sed -n "s/^$i //p" "$tmp/results" | head -1); desc=$(cat "$mut_dir/$i.desc")
    case "$rc" in
      1) echo "  PASS caught: $desc" ;;
      0) fail "mutant not caught: $desc" ;;
      5) fail "mutant did not build: $desc" ;;
      4) fail "mutation does not apply: $desc" ;;
      *) fail "mutant run failed ($rc): $desc" ;;
    esac
    i=$((i + 1))
  done
}
