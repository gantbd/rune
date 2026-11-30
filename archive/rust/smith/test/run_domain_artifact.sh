#!/usr/bin/env bash
set -euo pipefail

here="$(cd "$(dirname "$0")" && pwd)"
root="$(cd "$here/../../../.." && pwd)"
smith="${SMITH:-$root/src/rust/target/debug/smith}"
scry="${SCRY:-$root/src/ocaml/_build/default/scry.exe}"
fixture="$here/fixtures/domain/aegis-v2-acceptance.domain.rune"
semantic_test="$here/fixtures/domain/aegis-v2-request-semantics.domain-test.rune"
ledger="$here/fixtures/domain/ledger.domain.rune"
scratch="$(mktemp -d "${TMPDIR:-/tmp}/rune-domain.XXXXXX")"
trap 'rm -rf "$scratch"' EXIT

"$scry" "$root/fsm/domain-artifact-tests.machine.rune" >/dev/null
"$scry" "$root/fsm/domain-artifact.machine.rune" >/dev/null
"$scry" "$root/fsm/domain-semantic-artifact-tests.machine.rune" >/dev/null
"$scry" "$root/fsm/domain-semantic-artifact.machine.rune" >/dev/null
"$scry" "$fixture" >"$scratch/aegis.ir"
"$smith" compatibility "$fixture" --target domain-rust --scry "$scry" >"$scratch/compat.json"
jq -e '.artifact_kind=="domain" and .target=="domain-rust" and .status=="complete" and (.unsupported|length)==0' "$scratch/compat.json" >/dev/null
"$smith" compatibility "$semantic_test" --target domain-test-rust --scry "$scry" >"$scratch/test-compat.json"
jq -e '.artifact_kind=="domain-test" and .target=="domain-test-rust" and .status=="complete" and (.unsupported|length)==0' "$scratch/test-compat.json" >/dev/null

SMITH_OBSERVATIONS="$scratch/observations.jsonl" "$smith" compile "$fixture" --target domain-rust --scry "$scry" >"$scratch/aegis.rs"
"$smith" compile "$fixture" --target domain-rust --scry "$scry" >"$scratch/aegis-repeat.rs"
cmp "$scratch/aegis.rs" "$scratch/aegis-repeat.rs"
rustc --edition=2021 --crate-type=lib "$scratch/aegis.rs" -o "$scratch/libaegis.rlib"
"$smith" compile "$semantic_test" --target domain-test-rust --scry "$scry" >"$scratch/aegis-test.rs"
"$smith" compile "$semantic_test" --target domain-test-rust --scry "$scry" >"$scratch/aegis-test-repeat.rs"
cmp "$scratch/aegis-test.rs" "$scratch/aegis-test-repeat.rs"
rustc --edition=2021 --test "$scratch/aegis-test.rs" -o "$scratch/aegis-test"
"$scratch/aegis-test"

required=(
  CompatibilityProfileV2 OwnerVectorV2 SessionIdentityV2 CommandIdentityV2 CommandV2 OutcomeV2 RefusalV2 FenceV2 ReplyV2 CloseDispositionV2
  AEGISW02 RequestFrameV2 NegotiationOfferV2 NegotiationDispositionV2 encode_request_v2 decode_request_v2 encode_reply_v2 decode_reply_v2
  OwnerRecordV2 OwnerStoreV2Request OwnerAuditV2Request ServiceV2 OwnerStoreResultV2 start resume_start execute close_session
  ServicePortV2Request ClientErrorV2 NotSentV2 OutcomeUnknownV2 FencedClientV2 observe_close connect_v2
)
[[ "${#required[@]}" -eq 34 ]]
for symbol in "${required[@]}"; do
  grep -q "$symbol" "$scratch/aegis.rs" || { echo "missing generated Aegis acceptance symbol: $symbol" >&2; exit 1; }
done

cat >"$scratch/harness.rs" <<EOF
include!("$scratch/aegis.rs");
use aegis_v2_acceptance::*;
fn main() {
    let request = RequestFrameV2 {
        profile: CompatibilityProfileV2(7),
        command: CommandV2 { identity: CommandIdentityV2 { value: 11, digest: 12 }, action: 13 },
    };
    let expected: [u8; 32] = [7,0,0,0,0,0,0,0, 11,0,0,0,0,0,0,0, 12,0,0,0,0,0,0,0, 13,0,0,0,0,0,0,0];
    let mut bytes = [0u8; RequestFrameV2::MAX_ENCODED_LEN];
    let count = encode_request_v2(&request, &mut bytes).unwrap();
    assert_eq!(&bytes[..count], &expected);
    assert_eq!(decode_request_v2(&expected).unwrap(), request);
    assert_eq!(decode_request_v2(&expected[..31]), Err(CodecError::Truncated));
    let mut trailing = expected.to_vec(); trailing.push(0);
    assert_eq!(decode_request_v2(&trailing), Err(CodecError::Trailing));
    let reply = ReplyV2::Fenced(FenceV2 { generation: 17 });
    let expected_reply: [u8; 10] = [1,0, 17,0,0,0,0,0,0,0];
    let mut reply_bytes = [0u8; ReplyV2::MAX_ENCODED_LEN];
    let reply_count = encode_reply_v2(&reply, &mut reply_bytes).unwrap();
    assert_eq!(&reply_bytes[..reply_count], &expected_reply);
    assert_eq!(decode_reply_v2(&expected_reply).unwrap(), reply);
    assert_eq!(decode_reply_v2(&[9,0]), Err(CodecError::InvalidTag));
}
EOF
rustc --edition=2021 "$scratch/harness.rs" -o "$scratch/harness"
"$scratch/harness"

if grep -Eq 'pub trait (OwnerStoreV2|OwnerAuditV2|ServicePortV2)|std::time|SystemTime|thread::sleep|retry' "$scratch/aegis.rs"; then
  echo "generated domain rail contains effect execution, ambient time, or retry authority" >&2; exit 1
fi

[[ ! -s "$scratch/rejected.rs" ]]
if "$smith" compile "$root/src/ocaml/test/fixtures/domain/reject-duplicate.domain.rune" --target domain-rust --scry "$scry" >"$scratch/duplicate.rs" 2>"$scratch/duplicate.err"; then
  echo "Smith accepted a duplicate domain field" >&2; exit 1
fi
[[ ! -s "$scratch/duplicate.rs" ]]
if "$scry" "$root/src/ocaml/test/fixtures/domain/reject-template.domain.rune" >"$scratch/template.ir" 2>"$scratch/template.err"; then
  echo "Scry accepted a host-language escape" >&2; exit 1
fi
for mutant in reject-port-synthesis reject-ambient-time reject-hidden-io reject-auto-retry reject-forged-result reject-unbounded; do
  if "$scry" "$root/src/ocaml/test/fixtures/domain/$mutant.domain.rune" >"$scratch/$mutant.ir" 2>"$scratch/$mutant.err"; then
    echo "Scry accepted forbidden semantic mutant: $mutant" >&2; exit 1
  fi
  [[ ! -s "$scratch/$mutant.ir" ]]
done
if "$smith" compile "$root/src/ocaml/test/fixtures/domain/reject-nonexhaustive.domain.rune" --target domain-rust --scry "$scry" >"$scratch/nonexhaustive.rs" 2>"$scratch/nonexhaustive.err"; then
  echo "Smith accepted a nonexhaustive decision" >&2; exit 1
fi
[[ ! -s "$scratch/nonexhaustive.rs" ]]
if "$smith" compile "$root/src/ocaml/test/fixtures/domain/reject-recursion.domain.rune" --target domain-rust --scry "$scry" >"$scratch/recursion.rs" 2>"$scratch/recursion.err"; then
  echo "Smith accepted recursive domain execution" >&2; exit 1
fi
[[ ! -s "$scratch/recursion.rs" ]]
if "$smith" compile "$root/src/ocaml/test/fixtures/domain/reject-unknown-type.domain.rune" --target domain-rust --scry "$scry" >"$scratch/rejected.rs" 2>"$scratch/rejected.err"; then
  echo "Smith accepted an unresolved domain type" >&2; exit 1
fi
[[ ! -s "$scratch/rejected.rs" ]]

cp "$semantic_test" "$scratch/stale.domain-test.rune"
cp "$fixture" "$scratch/aegis-v2-acceptance.domain.rune"
sed -i.bak 's/262aab69a669c9eab0895711315e56db0480d534ef2bf6b2351eadd970914af3/aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa/' "$scratch/stale.domain-test.rune"
if "$smith" compile "$scratch/stale.domain-test.rune" --target domain-test-rust --scry "$scry" >"$scratch/stale.rs" 2>"$scratch/stale.err"; then
  echo "Smith accepted a stale domain-test subject digest" >&2; exit 1
fi
[[ ! -s "$scratch/stale.rs" ]]

mkdir "$scratch/build"
cp "$fixture" "$scratch/build/aegis.domain.rune"
cp "$fixture" "$scratch/build/aegis-v2-acceptance.domain.rune"
cp "$ledger" "$scratch/build/ledger.domain.rune"
cat >"$scratch/build/workspace.smith" <<'EOF'
(smith domain-qualification
  (craft "aegis.domain.rune" (domain-rust "generated/aegis.rs"))
  (craft "ledger.domain.rune" (domain-rust "generated/ledger.rs")))
EOF
(cd "$scratch/build" && "$smith" build --manifest workspace.smith --scry "$scry") >/dev/null
rustc --edition=2021 --crate-type=lib "$scratch/build/generated/aegis.rs" -o "$scratch/build/aegis.rlib"
rustc --edition=2021 --crate-type=lib "$scratch/build/generated/ledger.rs" -o "$scratch/build/ledger.rlib"

cat >"$scratch/build/cross-kind.smith" <<'EOF'
(smith cross-kind
  (craft "aegis.domain.rune" (domain-rust "generated/forbidden.rs") (markdown "generated/forbidden.md")))
EOF
if (cd "$scratch/build" && "$smith" build --manifest cross-kind.smith --scry "$scry") >/dev/null 2>&1; then
  echo "Smith accepted cross-kind material leakage" >&2; exit 1
fi
[[ ! -e "$scratch/build/generated/forbidden.rs" && ! -e "$scratch/build/generated/forbidden.md" ]]

jq -e 'select(.command=="compile" and .target=="domain-rust" and .outcome=="success") |
  .red.requests==1 and .red.errors==0 and .red.duration_micros>=0 and
  .use.candidate_count==1 and .use.output_count==1 and
  .golden_signals.traffic==1 and .golden_signals.errors==0 and
  (.lineage.source_sha256|startswith("sha256:")) and
  (.lineage.typed_ir_sha256|startswith("sha256:")) and
  (.lineage.smith_sha256|startswith("sha256:"))' "$scratch/observations.jsonl" >/dev/null

echo "PASS: closed generic domain artifact, exact 34-symbol Aegis shape, canonical codecs, fail-closed mutants, multifile build, and RED/USE/golden evidence"
