#!/bin/sh
# P0 only: exact-law/source admission, finite-input parse/validate/lower,
# canonical IR encode/decode/re-encode, and SemanticIrId.

set -u

HERE="$(cd "$(dirname "$0")" && pwd)"
ROOT="$(cd "$HERE/../../.." && pwd)"
SCRY="${SCRY:-$ROOT/src/ocaml/_build/default/scry.exe}"
LAW="${FINITE_INPUT_LAW:-$ROOT/req/finite-input-design-v1.md}"
CODE="$ROOT/fsm/rune-finite-input-code-v1.machine.rune"
ADVANCED="$ROOT/fsm/rune-finite-input-advanced-test.machine.rune"
RESULT_ORACLE="$ROOT/fsm/rune-finite-input-result-oracle-test.machine.rune"
OVERLAP="$ROOT/fsm/fixtures/rune-finite-input-overlap-mutant.machine.rune"
P2P7_TEST="$ROOT/fsm/rune-p2p7-smith-custody-test-v1.machine.rune"
P2P8_TEST="$ROOT/fsm/rune-p2p8-rftb-test-v1.machine.rune"
LEGACY_STDIN="$ROOT/src/ocaml/test/fixtures/scry-stdin/one.machine.rune"
REFERENCE="$ROOT/src/ocaml/test/fixtures/finite-input-p0"
P2P7_FREEZE="$ROOT/src/ocaml/test/fixtures/finite-input-p2p7-freeze"
P2P8_FREEZE="$ROOT/src/ocaml/test/fixtures/finite-input-p2p8-freeze"
EXPECTED_LAW="12dda96d35df5b2325a500552d6ee817fdc2d32da1c1cdf7fdebef651724ba0a"

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT HUP INT TERM
PASS=0
FAIL=0
FAILS=""

ok() { PASS=$((PASS + 1)); printf '  ok  %s\n' "$1"; }
bad() { FAIL=$((FAIL + 1)); FAILS="${FAILS}\n  FAIL $1"; }

expect_reject() {
  desc="$1"; needle="$2"; shift 2
  : >"$TMP/stdout"; : >"$TMP/stderr"
  "$SCRY" "$@" >"$TMP/stdout" 2>"$TMP/stderr"; rc=$?
  if [ "$rc" -eq 0 ]; then bad "$desc: expected non-zero refusal"
  elif [ -s "$TMP/stdout" ]; then bad "$desc: emitted output before refusal"
  elif grep -Fq -- "$needle" "$TMP/stderr"; then ok "$desc"
  else bad "$desc: missing refusal '$needle' ($(cat "$TMP/stderr"))"
  fi
}

expect_reject_with_stdin() {
  desc="$1"; needle="$2"; stdin_file="$3"; shift 3
  : >"$TMP/stdout"; : >"$TMP/stderr"
  "$SCRY" "$@" <"$stdin_file" >"$TMP/stdout" 2>"$TMP/stderr"; rc=$?
  if [ "$rc" -eq 0 ]; then bad "$desc: expected non-zero refusal"
  elif [ -s "$TMP/stdout" ]; then bad "$desc: emitted output before refusal"
  elif grep -Fq -- "$needle" "$TMP/stderr"; then ok "$desc"
  else bad "$desc: missing refusal '$needle' ($(cat "$TMP/stderr"))"
  fi
}

expect_accept() {
  desc="$1"; file="$2"; fixture="$3"
  if "$SCRY" --stage0-law "$LAW" "$file" >"$TMP/out" 2>"$TMP/err"; then
    if [ ! -s "$TMP/out" ] || [ -s "$TMP/err" ]; then
      bad "$desc: expected nonempty IR and empty stderr"
    elif cmp -s "$TMP/out" "$REFERENCE/expected/$fixture"; then ok "$desc"
    else bad "$desc: candidate IR differs from independent byte fixture"
    fi
  else
    bad "$desc: $(cat "$TMP/err")"
  fi
}

expect_accept_exact() {
  desc="$1"; file="$2"; fixture="$3"
  if "$SCRY" --stage0-law "$LAW" "$file" >"$TMP/out" 2>"$TMP/err"; then
    if [ ! -s "$TMP/out" ] || [ -s "$TMP/err" ]; then
      bad "$desc: expected nonempty IR and empty stderr"
    elif cmp -s "$TMP/out" "$fixture"; then ok "$desc"
    else bad "$desc: candidate IR differs from independent byte fixture"
    fi
  else
    bad "$desc: $(cat "$TMP/err")"
  fi
}

echo "finite-input P0 tests"

if (cd "$P2P7_FREEZE" && ruby verify_freeze.rb >/dev/null); then
  ok "independent fifth-source freeze manifest"
else bad "independent fifth-source freeze verification failure"; fi

if (cd "$P2P8_FREEZE" && shasum -a 256 -c MANIFEST.sha256 >/dev/null && ruby verify_freeze.rb >/dev/null); then
  ok "independent sixth-source freeze manifest"
else bad "independent sixth-source freeze verification failure"; fi

if (cd "$REFERENCE" && shasum -a 256 -c SHA256SUMS >/dev/null); then
  ok "independent oracle packet checksums"
else bad "independent oracle packet checksum failure"; fi

actual_law="$(shasum -a 256 "$LAW" | awk '{print $1}')"
if [ "$actual_law" = "$EXPECTED_LAW" ]; then ok "exact authorized G1 law digest"
else bad "authorized G1 digest mismatch: $actual_law"; fi

expect_reject "finite input requires explicit law bytes" "requires --stage0-law" "$CODE"
expect_reject "finite input refuses alternate lean IR" "--lean is not permitted" \
  --stage0-law "$LAW" --lean "$CODE"
expect_reject "missing law path refuses before output" "cannot read Stage0 law bytes" \
  --stage0-law "$TMP/absent-law.md" "$CODE"

dd if=/dev/zero of="$TMP/oversized.bin" bs=1048576 count=2 2>/dev/null
printf x >>"$TMP/oversized.bin"
expect_reject "oversized Stage0 source refuses before parse" "source exceeds 2097152 bytes" \
  --stage0-law "$LAW" "$TMP/oversized.bin"
expect_reject "oversized Stage0 law refuses before digest" "law exceeds 2097152 bytes" \
  --stage0-law "$TMP/oversized.bin" "$CODE"
expect_reject "Stage0 source refuses unbounded stdin transport" "not stdin" \
  --stage0-law "$LAW" -
if "$SCRY" "$LEGACY_STDIN" >"$TMP/legacy-file.ir" 2>"$TMP/legacy-file.err" \
   && "$SCRY" - <"$LEGACY_STDIN" >"$TMP/legacy-stdin.ir" 2>"$TMP/legacy-stdin.err" \
   && cmp -s "$TMP/legacy-file.ir" "$TMP/legacy-stdin.ir"; then
  ok "legacy regular-file and stdin validation remain byte-identical"
else bad "legacy stdin capability changed"; fi
expect_reject "Stage0 source refuses character device" "not a regular file" \
  --stage0-law "$LAW" /dev/null
expect_reject "Stage0 source refuses /dev/stdin alias" "not a regular file" \
  --stage0-law "$LAW" /dev/stdin
expect_reject "Stage0 law refuses /dev/stdin alias" "not a regular file" \
  --stage0-law /dev/stdin "$CODE"
expect_reject_with_stdin "Stage0 source rejects regular redirected /dev/stdin alias" \
  "path is not a regular file" "$CODE" --stage0-law "$LAW" /dev/stdin
expect_reject_with_stdin "Stage0 law rejects regular redirected /dev/stdin alias" \
  "path is not a regular file" "$LAW" --stage0-law /dev/stdin "$CODE"
expect_reject_with_stdin "Stage0 source rejects regular redirected /dev/fd/0 alias" \
  "not a regular file" "$CODE" --stage0-law "$LAW" /dev/fd/0
expect_reject_with_stdin "Stage0 law rejects regular redirected /dev/fd/0 alias" \
  "not a regular file" "$LAW" --stage0-law /dev/fd/0 "$CODE"
mkfifo "$TMP/nonregular.fifo"
expect_reject "Stage0 law refuses FIFO without blocking" "not a regular file" \
  --stage0-law "$TMP/nonregular.fifo" "$CODE"

cp "$LAW" "$TMP/wrong-law.md"
printf '\n' >>"$TMP/wrong-law.md"
expect_reject "substituted law refuses before output" "Stage0 law digest mismatch" \
  --stage0-law "$TMP/wrong-law.md" "$CODE"
printf '%s' '(machine malformed' >"$TMP/malformed-source.rune"
expect_reject "wrong law dominates malformed source before parse" "Stage0 law digest mismatch" \
  --stage0-law "$TMP/wrong-law.md" "$TMP/malformed-source.rune"

cp "$CODE" "$TMP/mutated.rune"
printf '\n' >>"$TMP/mutated.rune"
expect_reject "changed source refuses the exact-byte allowlist" "source bytes are not authorized" \
  --stage0-law "$LAW" "$TMP/mutated.rune"

cp "$P2P7_TEST" "$TMP/mutated-p2p7.rune"
printf '\n' >>"$TMP/mutated-p2p7.rune"
expect_reject "changed fifth source refuses the exact-byte allowlist" "source bytes are not authorized" \
  --stage0-law "$LAW" "$TMP/mutated-p2p7.rune"

cp "$P2P8_TEST" "$TMP/mutated-p2p8.rune"
printf '\n' >>"$TMP/mutated-p2p8.rune"
expect_reject "changed sixth source refuses the exact-byte allowlist" "source bytes are not authorized" \
  --stage0-law "$LAW" "$TMP/mutated-p2p8.rune"

expect_accept "G2 CODE source matches independent IR" "$CODE" \
  "rune-finite-input-code-v1.semantic-ir.sexp"
expect_accept "frozen Advanced TEST matches independent IR" "$ADVANCED" \
  "rune-finite-input-advanced-test.semantic-ir.sexp"
expect_accept "frozen result-oracle TEST matches independent IR" "$RESULT_ORACLE" \
  "rune-finite-input-result-oracle-test.semantic-ir.sexp"
expect_accept "frozen overlap TEST matches independent IR without deduplication" "$OVERLAP" \
  "rune-finite-input-overlap-mutant.semantic-ir.sexp"
expect_accept "frozen P2.7 custody TEST matches independent IR" "$P2P7_TEST" \
  "rune-p2p7-smith-custody-test-v1.semantic-ir.sexp"
expect_accept_exact "frozen P2.8 RFTB TEST matches independent IR" "$P2P8_TEST" \
  "$P2P8_FREEZE/p0/rune-p2p8-rftb-test-v1.semantic-ir.sexp"

if "$SCRY" --stage0-law "$LAW" --emit-semantic-ir-id "$P2P7_TEST" \
    >"$TMP/p2p7.ir" 2>"$TMP/p2p7.id" \
   && cmp -s "$TMP/p2p7.ir" "$REFERENCE/expected/rune-p2p7-smith-custody-test-v1.semantic-ir.sexp" \
   && grep -q 'semantic-ir-id 873a617418ce873c6c98a45a9a9c436f930417d37e67f826baace3b715735072' "$TMP/p2p7.id"; then
  ok "fifth source canonical IR and SemanticIrId"
else bad "fifth source IR/identity mismatch: $(cat "$TMP/p2p7.id")"; fi

if "$SCRY" --stage0-law "$LAW" --emit-semantic-ir-id "$P2P8_TEST" \
    >"$TMP/p2p8.ir" 2>"$TMP/p2p8.id" \
   && cmp -s "$TMP/p2p8.ir" "$P2P8_FREEZE/p0/rune-p2p8-rftb-test-v1.semantic-ir.sexp" \
   && grep -q 'semantic-ir-id 78f3497421a757d740f4c36bba39e756ecb54c12681ee20d0f9d77fb06b14196' "$TMP/p2p8.id"; then
  ok "sixth source canonical IR and SemanticIrId"
else bad "sixth source IR/identity mismatch: $(cat "$TMP/p2p8.id")"; fi

if "$SCRY" --stage0-law "$LAW" --emit-semantic-ir-id "$CODE" \
    >"$TMP/code.ir" 2>"$TMP/code.id"; then
  lines="$(wc -l <"$TMP/code.ir" | tr -d ' ')"
  if [ "$lines" = 1 ]; then ok "canonical IR is one compact line"
  else bad "canonical IR expected one line, got $lines"; fi
  if grep -Fq '(input(symbol finite-input-symbol-v1(bytes 0))(stream(vector 1 finite-input-symbol-v1))(cost(on-symbol 1)(on-end 1)(transition 1)(emit 1)))' "$TMP/code.ir"; then
    ok "lossless finite-input IR section"
  else bad "finite-input IR section missing or reordered"; fi
  if grep -Fq '(input(symbol finite-input-symbol-v1 0:))(emits)' "$TMP/code.ir" \
     && grep -Fq '(input end)(emits finite-input-accepted)' "$TMP/code.ir"; then
    ok "typed transition inputs and authored emits lower losslessly"
  else bad "finite-input transition lowering mismatch"; fi
  if grep -Fq '(on ' "$TMP/code.ir"; then bad "finite-input IR contains forbidden derived (on EVENT)"
  else ok "finite-input IR has no derived output-as-input event"; fi
else
  bad "CODE lowering with SemanticIrId failed: $(cat "$TMP/code.id")"
fi

if "$SCRY" --stage0-law "$LAW" "$CODE" >"$TMP/code2.ir" 2>"$TMP/code2.err" \
   && [ -s "$TMP/code.ir" ] && cmp -s "$TMP/code.ir" "$TMP/code2.ir"; then
  ok "canonical IR bytes reproduce"
else bad "canonical IR reproduction failed or changed bytes"; fi

expected_ir_id="$(ruby -ropenssl -e '
  b=File.binread(ARGV[0]); d="rune-semantic-ir-v1".b
  p=[d.bytesize].pack("v")+d+[1].pack("v")+[1].pack("C")+[b.bytesize].pack("V")+b
  print OpenSSL::Digest::SHA256.hexdigest(p)
' "$REFERENCE/expected/rune-finite-input-code-v1.semantic-ir.sexp")"
actual_ir_id="$(sed -n 's/^semantic-ir-id //p' "$TMP/code.id")"
if [ "$actual_ir_id" = "$expected_ir_id" ]; then ok "SemanticIrId recomputes from exact canonical IR bytes"
else bad "SemanticIrId mismatch expected=$expected_ir_id actual=$actual_ir_id"; fi

echo "finite-input P0: $PASS passed, $FAIL failed"
if [ "$FAIL" -gt 0 ]; then printf '%b\n' "$FAILS"; exit 1; fi
exit 0
