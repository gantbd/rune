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

cp "$fixtures/ledger.domain.rune" "$fixtures/kitchen.domain.rune" "$fixtures/bags.domain.rune" "$fixtures/chunks.domain.rune" "$fixtures/ledger.domain-test.rune" "$tmp/"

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
# layout-independent: the constant carries the exact IR digest however it is wrapped
tr -d ' \n' <"$tmp/ledger/ledger.rs" | grep -q 'pubconstTYPED_IR_SHA256:&str="sha256:'"$ir_sha"'";'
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

# --- bags: bounded sequences, sets, maps, fold; capacity, ordering, and codec law
"$rune" weave --target rust --out-dir "$tmp/bags" "$tmp/bags.domain.rune"
(cd "$tmp" && rustc --edition 2021 --crate-type lib -D warnings --crate-name gen bags/bags.rs -o libgen_bags.rlib)
cat >"$tmp/bags_main.rs" <<'EOF'
use gen::bags::*;
fn main() {
    let c0 = empty_cart();
    assert_eq!(line_count(c0.clone()), 0);
    let c1 = add_line(c0, Line { sku: 7, qty: 2 }).unwrap();
    let c2 = add_line(c1, Line { sku: 8, qty: 3 }).unwrap();
    assert_eq!(line_count(c2.clone()), 2);
    assert_eq!(total_qty(c2.clone()), 5);
    let c3 = add_line(c2.clone(), Line { sku: 9, qty: 4 }).unwrap();
    assert_eq!(add_line(c3, Line { sku: 10, qty: 1 }), None); // capacity 3

    let t1 = tag(c2.clone(), 5).unwrap();
    assert!(has_tag(t1.clone(), 5));
    assert_eq!(tag(t1.clone(), 5).unwrap(), t1); // idempotent insert
    let t2 = tag(t1.clone(), 6).unwrap();
    assert_eq!(tag(t2.clone(), 7), None); // capacity 2
    assert!(!has_tag(untag(t2, 5), 5));

    let s1 = stock_set(t1, 9, Qty(4)).unwrap();
    assert_eq!(stock_of(s1.clone(), 9), Some(Qty(4)));
    assert!(stocked(s1.clone(), 9));
    let s2 = stock_set(s1, 9, Qty(11)).unwrap(); // overwrite keeps one entry
    assert_eq!(stock_of(s2.clone(), 9), Some(Qty(11)));
    let s3 = stock_set(s2.clone(), 10, Qty(1)).unwrap();
    assert_eq!(stock_set(s3, 12, Qty(1)), None); // capacity 2
    assert_eq!(stock_of(stock_clear(s2, 9), 9), None);

    // Canonical codec: u32 LE length, then items in insertion order.
    let c = stock_set(tag(c2, 5).unwrap(), 9, Qty(4)).unwrap();
    let mut buf = [0u8; 256];
    let n = encode_cart(&c, &mut buf).unwrap();
    let expected: Vec<u8> = [
        &[2, 0, 0, 0][..], &[7, 0, 0, 0, 0, 0, 0, 0], &[2, 0, 0, 0, 0, 0, 0, 0],
        &[8, 0, 0, 0, 0, 0, 0, 0], &[3, 0, 0, 0, 0, 0, 0, 0],
        &[1, 0, 0, 0], &[5, 0, 0, 0, 0, 0, 0, 0],
        &[1, 0, 0, 0], &[9, 0, 0, 0, 0, 0, 0, 0], &[4, 0, 0, 0, 0, 0, 0, 0],
    ].concat();
    assert_eq!(&buf[..n], &expected[..]);
    assert_eq!(decode_cart(&buf[..n]), Ok(c.clone()));
    assert_eq!(decode_cart(&buf[..n - 1]), Err(CodecError::Truncated));
    let mut long = expected.clone();
    long.push(0);
    assert_eq!(decode_cart(&long), Err(CodecError::Trailing));
    let mut over = expected.clone();
    over[0] = 4; // sequence length above its bound of 3
    assert_eq!(decode_cart(&over), Err(CodecError::InvalidTag));
    // duplicate set element: tags [5, 5]
    let dup: Vec<u8> = [
        &[0, 0, 0, 0][..], &[2, 0, 0, 0], &[5, 0, 0, 0, 0, 0, 0, 0], &[5, 0, 0, 0, 0, 0, 0, 0], &[0, 0, 0, 0],
    ].concat();
    assert_eq!(decode_cart(&dup), Err(CodecError::InvalidTag));
    // duplicate map key: stock [(1,1),(1,2)]
    let dupk: Vec<u8> = [
        &[0, 0, 0, 0][..], &[0, 0, 0, 0], &[2, 0, 0, 0],
        &[1, 0, 0, 0, 0, 0, 0, 0], &[1, 0, 0, 0, 0, 0, 0, 0],
        &[1, 0, 0, 0, 0, 0, 0, 0], &[2, 0, 0, 0, 0, 0, 0, 0],
    ].concat();
    assert_eq!(decode_cart(&dupk), Err(CodecError::InvalidTag));
}
EOF
(cd "$tmp" && rustc --edition 2021 -D warnings --extern gen=libgen_bags.rlib bags_main.rs -o bags_bin && ./bags_bin)

# --- chunks: byte-chunk intrinsics reuse the verbatim BCM4 runtime; IR4 and identity are
# checked against bytes and a sha256 computed here, independently of Scry and the emitter
"$rune" weave --target rust --out-dir "$tmp/chunks" "$tmp/chunks.domain.rune"
(cd "$tmp" && rustc --edition 2021 --crate-type lib -D warnings --crate-name gen chunks/chunks.rs -o libgen_chunks.rlib)
rust_bytes() { od -An -v -tu1 | tr -s ' \n' ' ' | sed 's/^ //; s/ $//; s/ /, /g'; }
lit_ir4=$(printf 'RBCMIR04\000\004BCM4\000\000\000\000\002\n\013')
lit_id=$(printf 'RBCMIR04\000\004BCM4\000\000\000\000\002\n\013' | shasum -a 256 | cut -c1-64)
id_array=$(printf '%s' "$lit_id" | sed 's/../0x&,/g; s/,$//')
empty_len=$(printf 'RBCMIR04\000\004BCM4\000\000\000\000\000' | wc -c | tr -d ' ')
cat >"$tmp/chunks_main.rs" <<EOF
use gen::chunks::*;
fn main() {
    let lit = literal_chunk();
    let expected_ir4: Vec<u8> = vec![$(printf 'RBCMIR04\000\004BCM4\000\000\000\000\002\n\013' | rust_bytes)];
    assert_eq!(lit.ir4(), &expected_ir4[..]);
    assert_eq!(lit.node_identity(), [$id_array]);
    // A literal takes no binding; its receipt ends with the materialized bytes.
    let receipt = lit.engrave(None).unwrap();
    assert_eq!(&receipt[..8], b"RBCMRC04");
    assert_eq!(&receipt[receipt.len() - 2..], &[10u8, 11][..]);
    assert_eq!(lit.engrave(Some(&[1u8][..])), Err(ByteChunkMaterializeBindingRefusalV4::SurplusBinding));
    // An empty literal is 19 bytes of IR4.
    assert_eq!(empty_chunk().ir4().len(), $empty_len);
    // A resource slice needs its binding and is 71 bytes of IR4.
    let slice = slice_chunk();
    assert_eq!(slice.ir4().len(), 71);
    assert_eq!(slice.engrave(None), Err(ByteChunkMaterializeBindingRefusalV4::MissingBinding));
    // Selection between chunks goes through ordinary calls.
    assert_eq!(pick(true), literal_chunk());
    assert_eq!(pick(false), empty_chunk());
    assert_ne!(pick(true), pick(false));
}
EOF
(cd "$tmp" && rustc --edition 2021 -D warnings --extern gen=libgen_chunks.rlib chunks_main.rs -o chunks_bin && ./chunks_bin)

mkdomain() {
  printf '(domain D\n  (version 1)\n  (module d)\n  (types %s)\n  (ports)\n  (functions %s)\n  (codecs))\n' "$2" "$3" >"$tmp/$1.domain.rune"
}

# --- domain-test: the TEST projection verifies the bound subject, then emits subject + cases
"$rune" weave --target rust --out-dir "$tmp/ledgertests" "$tmp/ledger.domain-test.rune" >"$tmp/o" 2>"$tmp/e"
test ! -s "$tmp/o"; test ! -s "$tmp/e"
test "$(ls "$tmp/ledgertests" | wc -l | tr -d ' ')" -eq 2
test_ir_sha=$(shasum -a 256 "$tmp/ledger.domain-test.rune.ir" | awk '{print $1}')
subject_sha=$(shasum -a 256 "$tmp/ledger.domain.rune" | awk '{print $1}')
out_sha=$(shasum -a 256 "$tmp/ledgertests/ledgertests.rs" | awk '{print $1}')
printf 'rune-projection-receipt-v1\ntarget rust-domain-test-v1\nsource-ir-sha256 %s\nsubject-sha256 %s\noutput ledgertests.rs\noutput-sha256 %s\n' \
  "$test_ir_sha" "$subject_sha" "$out_sha" >"$tmp/test-receipt.expected"
cmp "$tmp/ledgertests/ledgertests.projection.receipt" "$tmp/test-receipt.expected"
grep -q '^mod domain_test_ledgertests {$' "$tmp/ledgertests/ledgertests.rs"
(cd "$tmp" && rustc --edition 2021 --test -D warnings ledgertests/ledgertests.rs -o ledgertests_bin \
  && ./ledgertests_bin >ledgertests.run 2>&1)
grep -q 'test result: ok. 4 passed; 0 failed' "$tmp/ledgertests.run"

# A false expectation must compile but fail when run: the emitted tests are real.
mktest() {
  name=$1 subject=$2 cases=$3
  digest=$(shasum -a 256 "$tmp/$subject" | awk '{print $1}')
  printf '(domain-test %s\n  (version 1)\n  (subject "%s" "sha256:%s")\n  (cases %s))\n' "$name" "$subject" "$digest" "$cases" >"$tmp/$name.domain-test.rune"
}
mktest FalseCase ledger.domain.rune '(case wrong (expect-true (call same_id (newtype EntryId (u64 1)) (newtype EntryId (u64 2)))))'
"$rune" weave --target rust --out-dir "$tmp/falsecase" "$tmp/FalseCase.domain-test.rune"
(cd "$tmp" && rustc --edition 2021 --test -D warnings falsecase/falsecase.rs -o falsecase_bin)
set +e
"$tmp/falsecase_bin" >"$tmp/falsecase.run" 2>&1
test $? -ne 0
set -e
grep -q 'test result: FAILED. 1 passed; 1 failed' "$tmp/falsecase.run"

# --- domain-test refusals (each leaves no output directory)
refuse_test() {
  label=$1 code=$2 input=$3
  set +e
  "$rune" weave --target rust --out-dir "$tmp/t-$label" "$tmp/$input" >"$tmp/o" 2>"$tmp/e"
  status=$?
  set -e
  test "$status" -eq 2; test ! -s "$tmp/o"; grep -q "$code" "$tmp/e"; test ! -e "$tmp/t-$label"
  echo "  ok refused $label ($code)"
}
# stale subject: one byte changed after the test bound its digest
cp "$tmp/ledger.domain.rune" "$tmp/stale.domain.rune"
mktest Stale stale.domain.rune '(case c (expect-true (bool true)))'
printf '\n' >>"$tmp/stale.domain.rune"
refuse_test stale-subject SubjectDigestMismatch Stale.domain-test.rune
# missing subject file
printf '(domain-test Missing\n  (version 1)\n  (subject "absent.domain.rune" "sha256:%s")\n  (cases (case c (expect-true (bool true)))))\n' "$subject_sha" >"$tmp/Missing.domain-test.rune"
refuse_test missing-subject InputUnavailableOrBound Missing.domain-test.rune
# subject with a wrong suffix
cp "$tmp/ledger.domain.rune" "$tmp/subject.txt"
mktest BadSuffix subject.txt '(case c (expect-true (bool true)))'
refuse_test subject-suffix InputSuffixMismatch BadSuffix.domain-test.rune
# traversal in the subject path
printf '(domain-test Escape\n  (version 1)\n  (subject "../ledger.domain.rune" "sha256:%s")\n  (cases (case c (expect-true (bool true)))))\n' "$subject_sha" >"$tmp/Escape.domain-test.rune"
refuse_test subject-traversal IrInvalid Escape.domain-test.rune
# case typing
mktest NotBool ledger.domain.rune '(case c (expect-true (u64 1)))'
refuse_test case-not-bool TypeMismatch NotBool.domain-test.rune
mktest EqMismatch ledger.domain.rune '(case c (expect-eq (u64 1) (bool true)))'
refuse_test eq-type-mismatch TypeMismatch EqMismatch.domain-test.rune
mktest NoArgs ledger.domain.rune '(case c (expect-true (arg x)))'
refuse_test arg-out-of-scope IrInvalid NoArgs.domain-test.rune
mktest DupCase ledger.domain.rune '(case c (expect-true (bool true))) (case c (expect-true (bool true)))'
refuse_test duplicate-case NameCollision DupCase.domain-test.rune
mktest Reserved ledger.domain.rune '(case lineage_is_bound (expect-true (bool true)))'
refuse_test reserved-case-name NameCollision Reserved.domain-test.rune
# a subject the domain projection itself refuses
mkdomain recsub '(newtype C u64)' '(function f (args (arg x u64)) (returns u64) (body (call f (arg x))))'
mktest RecTest recsub.domain.rune '(case c (expect-true (bool true)))'
refuse_test subject-refused RecursiveCall RecTest.domain-test.rune

# --- refusals: closed taxonomy, exit 2, no output directory left behind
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
mkdomain bcm4field '(record R (field c ByteChunkMaterializeResultV4))' ''
refuse byte-chunk-type-in-record UnsupportedConstruct bcm4field.domain.rune
mkdomain array64 '(record R (field xs (array u64 4)))' ''
refuse non-u8-array UnsupportedConstruct array64.domain.rune
mkdomain lenscalar "$F" '(function f (args (arg x u64)) (returns u64) (body (len (arg x))))'
refuse len-of-scalar TypeMismatch lenscalar.domain.rune
mkdomain pushwrong '(record R (field xs (bounded-seq u64 4)))' '(function f (args (arg r R)) (returns (option (bounded-seq u64 4))) (body (seq-push (get (arg r) xs) (bool true))))'
refuse seq-push-item-type TypeMismatch pushwrong.domain.rune
mkdomain emptyscalar "$F" '(function f (args) (returns u64) (body (empty)))'
refuse empty-without-collection TypeMismatch emptyscalar.domain.rune
mkdomain foldshadow '(record R (field xs (bounded-seq u64 4)))' '(function f (args (arg r R)) (returns u64) (body (fold (get (arg r) xs) (acc r (u64 0)) (item x) (arg r))))'
refuse fold-shadowing TypeMismatch foldshadow.domain.rune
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
