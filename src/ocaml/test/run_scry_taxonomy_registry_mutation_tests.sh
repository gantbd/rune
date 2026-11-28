#!/bin/sh
set -eu

here=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
root=${RUNE_ROOT:-$(CDPATH= cd -- "$here/../../.." && pwd)}
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT HUP INT TERM
case_root="$tmp/candidate"
mkdir "$case_root"
git -C "$root" archive HEAD | tar -x -C "$case_root"
candidate="$case_root/src/ocaml/scry.ml"
baseline_copy="$tmp/scry.ml.baseline"
cp "$candidate" "$baseline_copy"
baseline_sha=$(shasum -a 256 "$baseline_copy" | awk '{print $1}')
scry="$case_root/src/ocaml/_build/default/scry.exe"

quoted_rows='intent values outcomes who what when where why how extent examples precondition rationale row-key-preimage row-order aggregate-preimage path-law duplicate-law scope'
digest_rows='DCBUILD3_sha256 DCCARGO3_sha256 a_joint_tree_sha256_or_zero aggregate-sha256 b_joint_tree_sha256_or_zero cargo_sha256 dc0g1_sha256 dc0g2_sha256 dc0i1_sha256 dc0p1_sha256 dc0s2_sha256 executable_sha256 fabric_sha256 inner_manifest_sha256_or_zero ir-sha256 ir_sha256 mu_receipt_sha256 outer_dc0c1_sha256_or_zero post_overlay_tree_sha256 proof_sha256 public_manifest_sha256 rustc_sha256 scry-executable-sha256 sha256 source-sha256 source_review_sha256 source_sha256 stage0_result_tree_sha256 stage1_result_tree_sha256 typed_ir_sha256 v2_contract_sha256 v2_fsm_sha256'
decimal_rows='allocation-count allocation_count artifact-count byte-length capacity child-count child_evidence_count count detail fact-count input-length ir-length ir_length item-count length limit memory offset ordinal phase receipt-count row-count row_count size source-length source_length status subject-count target-row-count tool-count version work'

restore_candidate() {
  cp "$baseline_copy" "$candidate"
  test "$(shasum -a 256 "$candidate" | awk '{print $1}')" = "$baseline_sha"
  test "$(shasum -a 256 "$root/src/ocaml/scry.ml" | awk '{print $1}')" = "$baseline_sha"
}

remove_role_row() {
  list=$1
  row=$2
  ROLE_LIST="$list" ROLE_ROW="$row" perl -0pi -e '
    BEGIN { $list = $ENV{"ROLE_LIST"}; $row = $ENV{"ROLE_ROW"}; }
    $count = s/(let \Q$list\E =.*?")\Q$row\E(")/${1}__omitted__${2}/s;
    die "role row not unique\n" unless $count == 1;
  ' "$candidate"
  test "$(shasum -a 256 "$candidate" | awk '{print $1}')" != "$baseline_sha"
}

build_mutant() {
  (cd "$case_root/src/ocaml" && opam exec -- dune build ./frontdoor/rune.exe ./scry.exe) \
    >"$tmp/build.out" 2>"$tmp/build.err"
}

run_removed_role() {
  category=$1
  row=$2
  restore_candidate
  case "$category" in
    quoted) list=quoted_string_field_heads ;;
    digest) list=digest_hex_field_heads ;;
    decimal) list=decimal_u64_field_heads ;;
  esac
  remove_role_row "$list" "$row"
  build_mutant
  source="$tmp/$category-$row.rune"
  case "$category" in
    quoted)
      value=$(printf '%0129d' 0 | tr 0 q)
      printf '(config taxonomy (%s "%s"))\n' "$row" "$value" >"$source"
      expected=3
      ;;
    digest)
      value=A$(printf '%063d' 0)
      printf '(config taxonomy (%s %s))\n' "$row" "$value" >"$source"
      expected=0
      ;;
    decimal)
      printf '(config taxonomy (%s 01))\n' "$row" >"$source"
      expected=0
      ;;
  esac
  set +e
  "$scry" "$source" >"$tmp/run.out" 2>"$tmp/run.err"
  actual=$?
  set -e
  test "$actual" -eq "$expected"
  restore_candidate
  printf 'KILLED omitted-%s-role %s\n' "$category" "$row"
}

quoted_count=0
for row in $quoted_rows; do
  run_removed_role quoted "$row"
  quoted_count=$((quoted_count + 1))
done

digest_count=0
for row in $digest_rows; do
  run_removed_role digest "$row"
  digest_count=$((digest_count + 1))
done

decimal_count=0
for row in $decimal_rows; do
  run_removed_role decimal "$row"
  decimal_count=$((decimal_count + 1))
done

restore_candidate
perl -0pi -e 's/else if exact_hex && index = 1 then Hex_payload/else if false && exact_hex && index = 1 then Hex_payload/' "$candidate"
test "$(shasum -a 256 "$candidate" | awk '{print $1}')" != "$baseline_sha"
build_mutant
hex8194=$(printf '%08194d' 0)
cat >"$tmp/hex-selector.rune" <<EOF
(domain byte-chunk-materialize-v4
  (version 4)
  (module ByteChunkMaterializeV4)
  (types (request (literal (hex "$hex8194"))))
  (ports)
  (functions)
  (codecs))
EOF
set +e
"$scry" "$tmp/hex-selector.rune" >"$tmp/run.out" 2>"$tmp/run.err"
hex_status=$?
set -e
test "$hex_status" -eq 3
restore_candidate
printf 'KILLED omitted-hex-selector byte-chunk-materialize-v4/literal/hex\n'

test "$quoted_count" -eq 19
test "$digest_count" -eq 32
test "$decimal_count" -eq 32
test "$(shasum -a 256 "$root/src/ocaml/scry.ml" | awk '{print $1}')" = "$baseline_sha"
printf 'PASS taxonomy registry rows=%d quoted=%d digest=%d decimal=%d hex=%d exact restoration\n' \
  $((quoted_count + digest_count + decimal_count + 1)) \
  "$quoted_count" "$digest_count" "$decimal_count" 1
