#!/bin/sh
# Qualify rune weave --target rust over domain IR (rust-domain-v1, slice 1a):
# exact projection, receipt, determinism, canonical codecs against independently
# stated bytes, typed refusals, and compilation under rustc -D warnings.
set -eu

here=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
root=${RUNE_ROOT:-$(CDPATH= cd -- "$here/../../.." && pwd)}
ocaml="$root/src/ocaml"
rune="$ocaml/_build/default/frontdoor/rune.exe"
fixtures="$here/fixtures/domain"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT HUP INT TERM

(cd "$ocaml" && opam exec -- dune build ./frontdoor/rune.exe ./scry.exe)

cp "$fixtures/ledger.domain.rune" "$fixtures/kitchen.domain.rune" "$tmp/"

# --- source route publishes exactly module and receipt, bound to the exact IR
"$rune" weave --target rust --out-dir "$tmp/ledger" "$tmp/ledger.domain.rune" >"$tmp/o" 2>"$tmp/e"
test ! -s "$tmp/o"; test ! -s "$tmp/e"
test "$(ls "$tmp/ledger" | wc -l | tr -d ' ')" -eq 2
ir_sha=$(shasum -a 256 "$tmp/ledger.domain.rune.ir" | awk '{print $1}')
rs_sha=$(shasum -a 256 "$tmp/ledger/ledger.rs" | awk '{print $1}')
printf 'rune-projection-receipt-v1\ntarget rust-domain-v1\nsource-ir-sha256 %s\noutput ledger.rs\noutput-sha256 %s\n' \
  "$ir_sha" "$rs_sha" >"$tmp/receipt.expected"
cmp "$tmp/ledger/ledger.projection.receipt" "$tmp/receipt.expected"
grep -q "^// source-ir-sha256: $ir_sha$" "$tmp/ledger/ledger.rs"
grep -q 'pub const TYPED_IR_SHA256: &str = "sha256:'"$ir_sha"'";' "$tmp/ledger/ledger.rs"
grep -q 'CompareAndSwap { arg0: u64, arg1: Entry }' "$tmp/ledger/ledger.rs"

# --- IR route is byte-identical (determinism); exact reuse; conflict refuses
"$rune" weave --target rust --out-dir "$tmp/ledger-ir" "$tmp/ledger.domain.rune.ir"
cmp "$tmp/ledger/ledger.rs" "$tmp/ledger-ir/ledger.rs"
"$rune" weave --target rust --out-dir "$tmp/ledger" "$tmp/ledger.domain.rune.ir"
printf '// tampered\n' >"$tmp/ledger/ledger.rs"
set +e
"$rune" weave --target rust --out-dir "$tmp/ledger" "$tmp/ledger.domain.rune.ir" >"$tmp/o" 2>"$tmp/e"
status=$?
set -e
test "$status" -eq 2; grep -q OutputConflict "$tmp/e"; test "$(cat "$tmp/ledger/ledger.rs")" = '// tampered'

# --- ledger: independent codec bytes (little-endian, enum u16 tags)
cat >"$tmp/ledger_main.rs" <<'EOF'
use gen::ledger::*;
fn main() {
    let e = Entry { id: EntryId(1), value: 2 };
    let mut buf = [0u8; 16];
    assert_eq!(encode_entry(&e, &mut buf), Ok(16));
    assert_eq!(buf, [1, 0, 0, 0, 0, 0, 0, 0, 2, 0, 0, 0, 0, 0, 0, 0]);
    assert_eq!(decode_entry(&buf), Ok(e.clone()));
    assert_eq!(decode_entry(&buf[..15]), Err(CodecError::Truncated));
    let mut long = [0u8; 17];
    long[..16].copy_from_slice(&buf);
    assert_eq!(decode_entry(&long), Err(CodecError::Trailing));
    let mut small = [0u8; 15];
    assert_eq!(encode_entry(&e, &mut small), Err(CodecError::Truncated));
    assert!(same_id(EntryId(3), EntryId(3)));
    assert!(!same_id(EntryId(3), EntryId(4)));
    let r = AppendResult::Duplicate(EntryId(9));
    let mut b = [0u8; 10];
    assert_eq!(r.encode(&mut b), Ok(10));
    assert_eq!(b, [1, 0, 9, 0, 0, 0, 0, 0, 0, 0]);
    assert_eq!(AppendResult::decode(&[2, 0, 0, 0, 0, 0, 0, 0, 0, 0]), Err(CodecError::InvalidTag));
}
EOF
(cd "$tmp" && rustc --edition 2021 --crate-type lib -D warnings --crate-name gen ledger-ir/ledger.rs -o libgen_ledger.rlib \
  && rustc --edition 2021 -D warnings --extern gen=libgen_ledger.rlib ledger_main.rs -o ledger_bin && ./ledger_bin)

# --- kitchen: every slice-1a construct; compiles clean and behaves
"$rune" weave --target rust --out-dir "$tmp/kitchen" "$tmp/kitchen.domain.rune"
(cd "$tmp" && rustc --edition 2021 --crate-type lib -D warnings --crate-name gen kitchen/kitchen.rs -o libgen_kitchen.rlib)
cat >"$tmp/kitchen_main.rs" <<'EOF'
use gen::kitchen::*;
fn main() {
    assert_eq!(LIMIT, 100);
    assert_eq!(MAGIC, *b"abc");
    assert_eq!(add_cap(1, 2), Some(3));
    assert_eq!(add_cap(u64::MAX, 1), None);
    assert_eq!(add_cap(60, 50), None);
    assert_eq!(add_cap(60, 40), Some(100));
    assert!(is_big(11));
    assert!(!is_big(99));
    assert!(!is_big(5));
    assert_eq!(mk(0), Shape::Empty);
    assert_eq!(mk(3), Shape::One(Count(3)));
    assert_eq!(floor5(2), 5);
    assert_eq!(floor5(9), 9);
    assert_eq!(swap((7, true)), (true, 7));
    assert_eq!(fetch(Count(4)), StoreRequest::GetItem { arg0: Count(4) });
    assert!(calls(11));
    assert_eq!(sub_or(5, 3), 2);
    assert_eq!(sub_or(3, 5), 0);

    let item = make(Count(9), Digest([1, 2, 3, 4]));
    let mut buf = [0u8; 35];
    assert_eq!(encode_item(&item, &mut buf), Ok(35));
    let expected: [u8; 35] = [
        9, 0, 0, 0, 0, 0, 0, 0, // id
        1, // flag
        97, 98, 99, // raw
        0, // tag: None
        0, 7, 0, 0, 0, 0, 0, 0, 0, // both: Ok(7)
        1, 0, 0, 0, 0, 0, 0, 0, 0, // pair: (1, false)
        1, 2, 3, 4, // digest
    ];
    assert_eq!(buf, expected);
    assert_eq!(decode_item(&buf), Ok(item.clone()));
    let mut bad_flag = buf; bad_flag[8] = 2;
    assert_eq!(decode_item(&bad_flag), Err(CodecError::InvalidTag));
    let mut bad_opt = buf; bad_opt[12] = 2;
    assert_eq!(decode_item(&bad_opt), Err(CodecError::InvalidTag));
    assert_eq!(decode_item(&buf[..34]), Err(CodecError::Truncated));

    let mut s = [0u8; 12];
    assert_eq!(encode_shape(&Shape::One(Count(5)), &mut s), Ok(10));
    assert_eq!(&s[..10], &[1, 0, 5, 0, 0, 0, 0, 0, 0, 0]);
    assert_eq!(encode_shape(&Shape::Empty, &mut s), Ok(2));
    assert_eq!(&s[..2], &[0, 0]);
    assert_eq!(decode_shape(&[3, 0]), Err(CodecError::InvalidTag));
    assert_eq!(decode_shape(&[0, 0, 0]), Err(CodecError::Trailing));
}
EOF
(cd "$tmp" && rustc --edition 2021 -D warnings --extern gen=libgen_kitchen.rlib kitchen_main.rs -o kitchen_bin && ./kitchen_bin)

# --- refusals: closed taxonomy, exit 2, no output directory left behind
mkdomain() {
  printf '(domain D\n  (version 1)\n  (module d)\n  (types %s)\n  (ports)\n  (functions %s)\n  (codecs))\n' "$2" "$3" >"$tmp/$1.domain.rune"
}
refuse() {
  label=$1 code=$2 input=$3
  set +e
  "$rune" weave --target rust --out-dir "$tmp/r-$label" "$tmp/$input" >"$tmp/o" 2>"$tmp/e"
  status=$?
  set -e
  test "$status" -eq 2; test ! -s "$tmp/o"; grep -q "$code" "$tmp/e"; test ! -e "$tmp/r-$label"
  echo "  ok refused $label ($code)"
}
F='(newtype C u64)'
mkdomain unsup-type '(record R (field xs (bounded-seq u64 4)))' ''
refuse unsupported-type UnsupportedConstruct unsup-type.domain.rune
mkdomain array64 '(record R (field xs (array u64 4)))' ''
refuse non-u8-array UnsupportedConstruct array64.domain.rune
mkdomain unsup-expr "$F" '(function f (args (arg x u64)) (returns u64) (body (len (arg x))))'
refuse unsupported-expression UnsupportedConstruct unsup-expr.domain.rune
mkdomain mismatch "$F" '(function f (args (arg x u64)) (returns bool) (body (arg x)))'
refuse type-mismatch TypeMismatch mismatch.domain.rune
mkdomain shadow "$F" '(function f (args (arg x u64)) (returns u64) (body (let (bind x (u64 1)) (arg x))))'
refuse shadowing TypeMismatch shadow.domain.rune
mkdomain badmatch "$F" '(function f (args (arg x u64)) (returns u64) (body (match (some (arg x)) (case Some (bind y) (arg y)))))'
refuse nonexhaustive-match TypeMismatch badmatch.domain.rune
mkdomain recursion "$F" '(function f (args (arg x u64)) (returns u64) (body (call f (arg x))))'
refuse recursion RecursiveCall recursion.domain.rune
mkdomain mutual "$F" '(function f (args (arg x u64)) (returns u64) (body (call g (arg x)))) (function g (args (arg x u64)) (returns u64) (body (call f (arg x))))'
refuse mutual-recursion RecursiveCall mutual.domain.rune
mkdomain unknown "$F" '(function f (args (arg x u64)) (returns u64) (body (call nope (arg x))))'
refuse unknown-function IrInvalid unknown.domain.rune

echo 'PASS rune weave --target rust over domain IR: projection, receipt, determinism, codecs, custody, refusals, and compilation'
