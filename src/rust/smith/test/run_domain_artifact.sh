#!/usr/bin/env bash
set -euo pipefail

here="$(cd "$(dirname "$0")" && pwd)"
root="$(cd "$here/../../../.." && pwd)"
smith="${SMITH:-$root/src/rust/target/debug/smith}"
scry="${SCRY:-$root/src/ocaml/_build/default/scry.exe}"
fixture="$here/fixtures/domain/aegis-v2-acceptance.domain.rune"
ledger="$here/fixtures/domain/ledger.domain.rune"
scratch="$(mktemp -d "${TMPDIR:-/tmp}/rune-domain.XXXXXX")"
trap 'rm -rf "$scratch"' EXIT

"$scry" "$root/fsm/domain-artifact-tests.machine.rune" >/dev/null
"$scry" "$root/fsm/domain-artifact.machine.rune" >/dev/null
"$scry" "$fixture" >"$scratch/aegis.ir"
"$smith" compatibility "$fixture" --target domain-rust --scry "$scry" >"$scratch/compat.json"
jq -e '.artifact_kind=="domain" and .target=="domain-rust" and .status=="complete" and (.unsupported|length)==0' "$scratch/compat.json" >/dev/null

SMITH_OBSERVATIONS="$scratch/observations.jsonl" "$smith" compile "$fixture" --target domain-rust --scry "$scry" >"$scratch/aegis.rs"
rustc --edition=2021 --crate-type=lib "$scratch/aegis.rs" -o "$scratch/libaegis.rlib"

required=(
  CompatibilityProfileV2 OwnerVectorV2 SessionIdentityV2 CommandIdentityV2 CommandV2 OutcomeV2 RefusalV2 FenceV2 ReplyV2 CloseDispositionV2
  AEGISW02 RequestFrameV2 NegotiationOfferV2 NegotiationDispositionV2 encode_request_v2 decode_request_v2 encode_reply_v2 decode_reply_v2
  OwnerRecordV2 OwnerStoreV2 OwnerClockV2 ServiceV2 start open_session execute close_session observe_close
  ServicePortV2 ClientErrorV2 NotSentV2 OutcomeUnknownV2 FencedClientV2 UnixPortV2 connect_v2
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
        command: CommandV2 { identity: CommandIdentityV2(11), action: 13 },
    };
    let expected: [u8; 24] = [7,0,0,0,0,0,0,0, 11,0,0,0,0,0,0,0, 13,0,0,0,0,0,0,0];
    let mut bytes = [0u8; RequestFrameV2::MAX_ENCODED_LEN];
    let count = encode_request_v2(&request, &mut bytes).unwrap();
    assert_eq!(&bytes[..count], &expected);
    assert_eq!(decode_request_v2(&expected).unwrap(), request);
    assert_eq!(decode_request_v2(&expected[..23]), Err(CodecError::Truncated));
    let mut trailing = expected.to_vec(); trailing.push(0);
    assert_eq!(decode_request_v2(&trailing), Err(CodecError::Trailing));
    let reply = ReplyV2::Fenced(FenceV2 { generation: 17 });
    let expected_reply: [u8; 10] = [1,0, 17,0,0,0,0,0,0,0];
    let mut reply_bytes = [0u8; ReplyV2::MAX_ENCODED_LEN];
    let reply_count = encode_reply_v2(&reply, &mut reply_bytes).unwrap();
    assert_eq!(&reply_bytes[..reply_count], &expected_reply);
    assert_eq!(decode_reply_v2(&expected_reply).unwrap(), reply);
    assert_eq!(decode_reply_v2(&[9,0]), Err(CodecError::InvalidTag));
    assert_eq!(ServiceV2::start(29), ServiceV2 { generation: 29 });
}
EOF
rustc --edition=2021 "$scratch/harness.rs" -o "$scratch/harness"
"$scratch/harness"

[[ ! -s "$scratch/rejected.rs" ]]
if "$smith" compile "$root/src/ocaml/test/fixtures/domain/reject-duplicate.domain.rune" --target domain-rust --scry "$scry" >"$scratch/duplicate.rs" 2>"$scratch/duplicate.err"; then
  echo "Smith accepted a duplicate domain field" >&2; exit 1
fi
[[ ! -s "$scratch/duplicate.rs" ]]
if "$scry" "$root/src/ocaml/test/fixtures/domain/reject-template.domain.rune" >"$scratch/template.ir" 2>"$scratch/template.err"; then
  echo "Scry accepted a host-language escape" >&2; exit 1
fi
if "$smith" compile "$root/src/ocaml/test/fixtures/domain/reject-unknown-type.domain.rune" --target domain-rust --scry "$scry" >"$scratch/rejected.rs" 2>"$scratch/rejected.err"; then
  echo "Smith accepted an unresolved domain type" >&2; exit 1
fi
[[ ! -s "$scratch/rejected.rs" ]]

mkdir "$scratch/build"
cp "$fixture" "$scratch/build/aegis.domain.rune"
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
