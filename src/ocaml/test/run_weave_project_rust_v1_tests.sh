#!/bin/sh
# Qualify rune weave --target rust (rust-machine-v1): exact projection, determinism,
# atomic output-directory custody, closed refusals, and compilation of the emitted
# Rust (including Rune's own parent lifecycle machine).
set -eu

here=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
root=${RUNE_ROOT:-$(CDPATH= cd -- "$here/../../.." && pwd)}
ocaml="$root/src/ocaml"
rune="$ocaml/_build/default/frontdoor/rune.exe"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT HUP INT TERM

(cd "$ocaml" && opam exec -- dune build ./frontdoor/rune.exe ./scry.exe)

rosetta() {
  printf '(rosetta (intent "x") (values v) (outcomes "x") (who "x") (what "x") (when "x") (where "x") (why "x") (how "x") (extent "x") (examples "x"))'
}

# machine NAME INITIAL STATE... -- EDGE_FROM:EDGE_TO ...
machine() {
  name=$1 initial=$2; shift 2
  {
    printf '(machine %s\n  ' "$name"; rosetta; printf '\n  (initial %s)\n' "$initial"
    while [ $# -gt 0 ] && [ "$1" != -- ]; do
      printf '  (state %s ' "$1"; rosetta; printf ')\n'; shift
    done
    [ $# -gt 0 ] && shift
    for edge in "$@"; do
      printf '  (edge (from %s) (to %s) ' "${edge%%:*}" "${edge##*:}"; rosetta; printf ')\n'
    done
    printf ')\n'
  }
}

mkdir "$tmp/w"
machine door closed closed open -- closed:open open:closed >"$tmp/w/door.machine.rune"

# --- source route: Scry then projection; module and receipt published
"$rune" weave --target rust --out-dir "$tmp/out" "$tmp/w/door.machine.rune" \
  >"$tmp/o" 2>"$tmp/e"
test ! -s "$tmp/o"
test ! -s "$tmp/e"
test -f "$tmp/w/door.machine.rune.ir"
test -f "$tmp/out/door.rs"
test -f "$tmp/out/door.projection.receipt"
test "$(ls "$tmp/out" | wc -l | tr -d ' ')" -eq 2

# Receipt binds target, exact IR, output name, and exact output bytes.
ir_sha=$(shasum -a 256 "$tmp/w/door.machine.rune.ir" | awk '{print $1}')
rs_sha=$(shasum -a 256 "$tmp/out/door.rs" | awk '{print $1}')
printf 'rune-projection-receipt-v1\ntarget rust-machine-v1\nsource-ir-sha256 %s\noutput door.rs\noutput-sha256 %s\n' \
  "$ir_sha" "$rs_sha" >"$tmp/receipt.expected"
cmp "$tmp/out/door.projection.receipt" "$tmp/receipt.expected"
grep -q "^// source-ir-sha256: $ir_sha$" "$tmp/out/door.rs"
grep -q '^    #!\[forbid(unsafe_code)\]$' "$tmp/out/door.rs"
grep -q '(State::Closed, Event::ClosedOpen) => Some(State::Open),' "$tmp/out/door.rs"

# --- IR route is byte-identical to the source route; determinism; exact reuse
"$rune" weave --target rust --out-dir "$tmp/out-ir" "$tmp/w/door.machine.rune.ir"
cmp "$tmp/out/door.rs" "$tmp/out-ir/door.rs"
cmp "$tmp/out/door.projection.receipt" "$tmp/out-ir/door.projection.receipt"
"$rune" weave --target rust --out-dir "$tmp/out" "$tmp/w/door.machine.rune.ir"
cmp "$tmp/out/door.rs" "$tmp/out-ir/door.rs"

# --- conflict refuses without overwrite
printf '// tampered\n' >"$tmp/out/door.rs"
set +e
"$rune" weave --target rust --out-dir "$tmp/out" "$tmp/w/door.machine.rune.ir" >"$tmp/o" 2>"$tmp/e"
status=$?
set -e
test "$status" -eq 2
grep -q 'OutputConflict' "$tmp/e"
test "$(cat "$tmp/out/door.rs")" = '// tampered'

# --- emitted Rust compiles under -D warnings and behaves
cat >"$tmp/main.rs" <<'EOF'
#[path = "out-ir/door.rs"]
mod gen;
use gen::door::*;
fn main() {
    assert_eq!(INITIAL, State::Closed);
    assert_eq!(step(INITIAL, Event::ClosedOpen), Some(State::Open));
    assert_eq!(step(State::Open, Event::OpenClosed), Some(State::Closed));
    assert_eq!(step(State::Closed, Event::OpenClosed), None);
}
EOF
(cd "$tmp" && rustc --edition 2021 -D warnings main.rs -o doorbin && ./doorbin)

# --- Rune's own parent lifecycle machine projects and compiles
cp "$root/fsm/rune-parent-lifecycle-v6.machine.rune" "$tmp/w/lifecycle.machine.rune"
"$rune" weave --target rust --out-dir "$tmp/self" "$tmp/w/lifecycle.machine.rune"
lifecycle=$(ls "$tmp/self"/*.rs | head -1)
test "$(ls "$tmp/self" | wc -l | tr -d ' ')" -eq 2
rustc --edition 2021 --crate-type lib -D warnings "$lifecycle" -o "$tmp/self/lib.rlib"
grep -q 'AuthorityUnbound' "$lifecycle"

# --- refusals: closed taxonomy, exit 2, and no output directory left behind
refuse() {
  label=$1 code=$2; shift 2
  set +e
  "$rune" "$@" >"$tmp/o" 2>"$tmp/e"
  status=$?
  set -e
  test "$status" -eq 2
  test ! -s "$tmp/o"
  grep -q "$code" "$tmp/e"
  echo "  ok refused $label ($code)"
}

refuse unknown-language UnknownWeaveTarget weave --target go --out-dir "$tmp/r1" "$tmp/w/door.machine.rune.ir"
test ! -e "$tmp/r1"
refuse designed-language MissingTargetImplementation weave --target typescript --out-dir "$tmp/r1" "$tmp/w/door.machine.rune.ir"
test ! -e "$tmp/r1"
refuse missing-out-dir InvocationMalformed weave --target rust "$tmp/w/door.machine.rune.ir"
refuse profile-with-target InvocationMalformed weave --target rust --profile p --entry e --out-dir "$tmp/r2" "$tmp/w/door.machine.rune.ir"
refuse input-suffix InputSuffixMismatch weave --target rust --out-dir "$tmp/r3" "$tmp/w/door.machine.rune.obj"
cp "$root/fsm/rune-oracle-core-v7.grounding.rune" "$tmp/w/grounding.rune"
refuse non-machine-head UnsupportedIrHead weave --target rust --out-dir "$tmp/r4" "$tmp/w/grounding.rune"
test ! -e "$tmp/r4"

machine clash a-b a-b a_b -- a-b:a_b >"$tmp/w/clash.machine.rune"
refuse name-collision NameCollision weave --target rust --out-dir "$tmp/r5" "$tmp/w/clash.machine.rune"
test ! -e "$tmp/r5"
machine match closed closed open -- closed:open >"$tmp/w/match.machine.rune"
refuse keyword-module NameInvalid weave --target rust --out-dir "$tmp/r6" "$tmp/w/match.machine.rune"
test ! -e "$tmp/r6"

# A noncanonical IR refuses before any output.
printf '(actor door (states closed) (initial closed) (events) (transitions))' >"$tmp/w/loose.rune.ir"
refuse noncanonical-ir IrInvalid weave --target rust --out-dir "$tmp/r7" "$tmp/w/loose.rune.ir"
test ! -e "$tmp/r7"

# Semantic clauses a pure step table cannot honour refuse; they are never silently ignored.
sed 's/(on closed__open)/(on closed__open) (when g)/' "$tmp/w/door.machine.rune.ir" >"$tmp/w/guarded.rune.ir"
cmp -s "$tmp/w/guarded.rune.ir" "$tmp/w/door.machine.rune.ir" && { echo 'FAIL guard injection did not apply' >&2; exit 1; }
refuse transition-guard UnsupportedConstruct weave --target rust --out-dir "$tmp/r8" "$tmp/w/guarded.rune.ir"
test ! -e "$tmp/r8"
sed 's/^ (transitions/ (guards (guard g))\n (transitions/' "$tmp/w/door.machine.rune.ir" >"$tmp/w/guards.rune.ir"
refuse top-level-guards UnsupportedConstruct weave --target rust --out-dir "$tmp/r9" "$tmp/w/guards.rune.ir"
test ! -e "$tmp/r9"

echo 'PASS rune weave --target rust: exact projection, receipt, determinism, custody, refusals, and compilation'
