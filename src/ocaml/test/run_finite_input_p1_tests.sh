#!/bin/sh
# P1 TEST-first gate: independent fixture custody precedes primitives 5-6.

set -eu

HERE="$(CDPATH= cd -- "$(dirname "$0")" && pwd)"
ROOT="${RUNE_ROOT:-$(CDPATH= cd -- "$HERE/../../.." && pwd)}"
ORACLE="$HERE/fixtures/finite-input-p1"
P1="${FINITE_INPUT_P1:-$ROOT/src/ocaml/_build/default/p1/finite_input_p1.exe}"
LAW="${FINITE_INPUT_LAW:-$ROOT/req/finite-input-design-v1.md}"
IR_ROOT="${P0_IR_ROOT:-$ROOT/src/ocaml/test/fixtures/finite-input-p0/expected}"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT HUP INT TERM

P0_MANIFEST_ROOT="${P0_MANIFEST_ROOT:-$ROOT}"
# The P0 manifest freezes the codec, its fixtures and its tests. It also lists the files that keep changing for other
# reasons (the Scry source, the two dune files, the P0 test script): those are held by running the suites, not by a
# digest, so they are left out of this check. The manifest itself stays byte-identical, because later manifests pin it.
(cd "$P0_MANIFEST_ROOT" && grep -v -E '  src/ocaml/(scry\.ml|dune|test/dune|test/run_finite_input_p0_tests\.sh)$' P0-CANDIDATE-MANIFEST.sha256 | shasum -a 256 -c -)

(cd "$ORACLE" && shasum -a 256 -c MANIFEST.sha256)
ruby "$HERE/verify_finite_input_p1_packet.rb" "$ORACLE"
if [ -d "$HERE/fixtures/finite-input-p1-inputs" ]; then
  (cd "$HERE/fixtures/finite-input-p1-inputs" && shasum -a 256 -c SHA256SUMS)
fi

if [ ! -x "$P1" ]; then
  echo "RED: finite_input_p1 candidate is absent" >&2
  exit 1
fi

RUNE_ROOT="$ROOT" FINITE_INPUT_P1="$P1" FINITE_INPUT_LAW="$LAW" \
  ruby "$HERE/compare_finite_input_p1.rb"

RUNE_ROOT="$ROOT" FINITE_INPUT_P1="$P1" FINITE_INPUT_LAW="$LAW" \
  ruby "$HERE/compare_fifth_finite_input_p1.rb"

RUNE_ROOT="$ROOT" FINITE_INPUT_P1="$P1" FINITE_INPUT_LAW="$LAW" \
  ruby "$HERE/compare_sixth_finite_input_p1.rb"

FIFTH_IR="$IR_ROOT/rune-p2p7-smith-custody-test-v1.semantic-ir.sexp"
cp "$FIFTH_IR" "$TMP/fifth-mutated.semantic-ir.sexp"
printf x >>"$TMP/fifth-mutated.semantic-ir.sexp"
if printf '%s\n' '{"inputBytesHex":"0800000000","initialBudget":1}' | \
    "$P1" run-word --stage0-law "$LAW" --ir "$TMP/fifth-mutated.semantic-ir.sexp" \
    >"$TMP/fifth-mutated.out" 2>"$TMP/fifth-mutated.err"; then
  echo "FAIL: mutated fifth SemanticIrId was accepted" >&2
  exit 1
fi
test ! -s "$TMP/fifth-mutated.out"
grep -q 'SemanticIrId is outside the frozen P0 allowlist' "$TMP/fifth-mutated.err"

SIXTH_IR="$ROOT/src/ocaml/test/fixtures/finite-input-p2p8-freeze/p0/rune-p2p8-rftb-test-v1.semantic-ir.sexp"
cp "$SIXTH_IR" "$TMP/sixth-mutated.semantic-ir.sexp"
printf x >>"$TMP/sixth-mutated.semantic-ir.sexp"
if printf '%s\n' '{"inputBytesHex":"0800000000","initialBudget":1}' | \
    "$P1" run-word --stage0-law "$LAW" --ir "$TMP/sixth-mutated.semantic-ir.sexp" \
    >"$TMP/sixth-mutated.out" 2>"$TMP/sixth-mutated.err"; then
  echo "FAIL: mutated sixth SemanticIrId was accepted" >&2
  exit 1
fi
test ! -s "$TMP/sixth-mutated.out"
grep -q 'SemanticIrId is outside the frozen P0 allowlist' "$TMP/sixth-mutated.err"

WRONG_LAW="${FINITE_INPUT_WRONG_LAW:-$ROOT/req/finite-input-code-v1.md}"
for mode in decode run-word step decode-result-class decode-phase; do
  if printf '{}\n' | "$P1" "$mode" --stage0-law "$WRONG_LAW" \
      >"$ORACLE/.wrong-law.stdout" 2>"$ORACLE/.wrong-law.stderr"; then
    echo "FAIL: $mode accepted substituted Stage0 law" >&2
    exit 1
  fi
  test ! -s "$ORACLE/.wrong-law.stdout"
  grep -q 'Stage0 law digest mismatch' "$ORACLE/.wrong-law.stderr"
done
rm -f "$ORACLE/.wrong-law.stdout" "$ORACLE/.wrong-law.stderr"

expect_gate_refusal() {
  description="$1"; law_path="$2"
  if printf '{}\n' | "$P1" decode --stage0-law "$law_path" >"$TMP/out" 2>"$TMP/err"; then
    echo "FAIL: $description was accepted" >&2; exit 1
  fi
  test ! -s "$TMP/out"
  grep -q 'RequestMismatch' "$TMP/err"
}

dd if=/dev/zero of="$TMP/oversized-law" bs=1048576 count=2 2>/dev/null
printf x >>"$TMP/oversized-law"
mkfifo "$TMP/law-fifo"
ln -s "$LAW" "$TMP/law-symlink"
expect_gate_refusal "oversized law" "$TMP/oversized-law"
expect_gate_refusal "FIFO law" "$TMP/law-fifo"
expect_gate_refusal "symlink law" "$TMP/law-symlink"
expect_gate_refusal "device law" /dev/null

cat >"$TMP/negative-cursor.json" <<'EOF'
{"snapshot":{"state":"awaiting-symbol","phase":"Running","refusal":null,"cursor":-1,"streamHex":[""],"outputs":[],"cost":0,"budget":5},"event":{"kind":"OnSymbol","type":"finite-input-symbol-v1","payloadHex":""}}
EOF
"$P1" step --stage0-law "$LAW" \
  --ir "$IR_ROOT/rune-finite-input-code-v1.semantic-ir.sexp" \
  <"$TMP/negative-cursor.json" >"$TMP/negative-cursor.out" 2>"$TMP/negative-cursor.err"
grep -q '"reason": "UnexpectedEntry"' "$TMP/negative-cursor.out"
test ! -s "$TMP/negative-cursor.err"

sed 's/^(actor rune-finite-input-code-v1/(actor unauthorized-finite-input/' \
  "$IR_ROOT/rune-finite-input-code-v1.semantic-ir.sexp" >"$TMP/unauthorized.semantic-ir.sexp"
if printf '%s\n' '{"streamHex":[],"budget":5}' | "$P1" run-word --stage0-law "$LAW" \
    --ir "$TMP/unauthorized.semantic-ir.sexp" >"$TMP/unauthorized.out" 2>"$TMP/unauthorized.err"; then
  echo "FAIL: P1 admitted an IR outside the frozen P0 SemanticIrId allowlist" >&2
  exit 1
fi
test ! -s "$TMP/unauthorized.out"
grep -q 'SemanticIrId is outside the frozen P0 allowlist' "$TMP/unauthorized.err"

ruby -rjson -e 'puts JSON.generate({snapshot:{state:"awaiting-symbol",phase:"Running",refusal:nil,cursor:0,streamHex:[""],outputs:Array.new(1000,"accepted"),cost:0,budget:100},event:{kind:"OnSymbol",type:"finite-input-symbol-v1",payloadHex:""}})' \
  >"$TMP/output-capacity.json"
"$P1" step --stage0-law "$LAW" \
  --ir "$IR_ROOT/rune-finite-input-code-v1.semantic-ir.sexp" \
  <"$TMP/output-capacity.json" >"$TMP/output-capacity.out" 2>"$TMP/output-capacity.err"
grep -q '"reason": "BoundExceeded"' "$TMP/output-capacity.out"
test ! -s "$TMP/output-capacity.err"

for request in \
  '{"width":33,"bound":0,"inputBytesHex":"0800000000"}' \
  '{"width":0,"bound":65536,"inputBytesHex":"0800000000"}'
do
  printf '%s\n' "$request" | "$P1" decode --stage0-law "$LAW" >"$TMP/invalid-bound.out"
  grep -q '"reason": "BoundExceeded"' "$TMP/invalid-bound.out"
  grep -q '"decodeSteps": 0' "$TMP/invalid-bound.out"
done

cat >"$TMP/overbound-stream.json" <<'EOF'
{"snapshot":{"state":"awaiting-symbol","phase":"Running","refusal":null,"cursor":0,"streamHex":["",""],"outputs":[],"cost":0,"budget":5},"event":{"kind":"OnSymbol","type":"finite-input-symbol-v1","payloadHex":""}}
EOF
"$P1" step --stage0-law "$LAW" \
  --ir "$IR_ROOT/rune-finite-input-code-v1.semantic-ir.sexp" \
  <"$TMP/overbound-stream.json" >"$TMP/overbound-stream.out" 2>"$TMP/overbound-stream.err"
grep -q '"reason": "BoundExceeded"' "$TMP/overbound-stream.out"
grep -q '"charged": 0' "$TMP/overbound-stream.out"
test ! -s "$TMP/overbound-stream.err"

sed 's/"phase":"Running","refusal":null/"phase":"Refused","refusal":"NoTransition"/' \
  "$TMP/overbound-stream.json" >"$TMP/refused-overbound-stream.json"
"$P1" step --stage0-law "$LAW" \
  --ir "$IR_ROOT/rune-finite-input-code-v1.semantic-ir.sexp" \
  <"$TMP/refused-overbound-stream.json" >"$TMP/refused-overbound-stream.out"
grep -q '"reason": "BoundExceeded"' "$TMP/refused-overbound-stream.out"
grep -q '"charged": 0' "$TMP/refused-overbound-stream.out"

grep -qx 'type machine' "$HERE/../p1/finite_input_reference.mli"
! grep -q '^type machine = {' "$HERE/../p1/finite_input_reference.mli"

dd if=/dev/zero of="$TMP/oversized-request" bs=1048576 count=2 2>/dev/null
printf x >>"$TMP/oversized-request"
if "$P1" decode --stage0-law "$LAW" <"$TMP/oversized-request" >"$TMP/transport.out" 2>"$TMP/transport.err"; then
  echo "FAIL: oversized request transport was accepted" >&2; exit 1
fi
test ! -s "$TMP/transport.out"
grep -q 'RequestMismatch: request exceeds 2097152 bytes' "$TMP/transport.err"

dd if=/dev/zero of="$TMP/ir-at-cap" bs=1048576 count=4 2>/dev/null
dd if=/dev/zero of="$TMP/oversized-ir" bs=1048576 count=4 2>/dev/null
printf x >>"$TMP/oversized-ir"
mkfifo "$TMP/ir-fifo"
ln -s "$IR_ROOT/rune-finite-input-code-v1.semantic-ir.sexp" "$TMP/ir-symlink"

if printf '%s\n' '{"streamHex":[],"initialBudget":5}' | "$P1" run-word --stage0-law "$LAW" \
    --ir "$TMP/ir-at-cap" >"$TMP/transport.out" 2>"$TMP/transport.err"; then
  echo "FAIL: invalid IR exactly at the 4 MiB cap was accepted" >&2; exit 1
fi
test ! -s "$TMP/transport.out"
grep -q 'SemanticIrId is outside the frozen P0 allowlist' "$TMP/transport.err"

if printf '%s\n' '{"streamHex":[],"initialBudget":5}' | "$P1" run-word --stage0-law "$LAW" \
    --ir "$TMP/oversized-ir" >"$TMP/transport.out" 2>"$TMP/transport.err"; then
  echo "FAIL: IR above the 4 MiB cap was accepted" >&2; exit 1
fi
test ! -s "$TMP/transport.out"
grep -q 'RequestMismatch: IR exceeds 4194304 bytes' "$TMP/transport.err"

for ir_path in "$TMP/ir-fifo" "$TMP/ir-symlink" /dev/null /dev/stdin /dev/fd/0
do
  if printf '%s\n' '{"streamHex":[],"initialBudget":5}' | "$P1" run-word --stage0-law "$LAW" \
      --ir "$ir_path" >"$TMP/transport.out" 2>"$TMP/transport.err"; then
    echo "FAIL: unsafe IR transport was accepted: $ir_path" >&2; exit 1
  fi
  test ! -s "$TMP/transport.out"
  grep -q 'RequestMismatch' "$TMP/transport.err"
done

echo "PASS: P1 independent differential and exact fifth+sixth SemanticIrId gates"
