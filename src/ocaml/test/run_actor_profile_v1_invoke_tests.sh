#!/usr/bin/env bash
set -euo pipefail

root="$(cd "$(dirname "$0")/../../.." && pwd)"
ocaml="$root/src/ocaml"
fixture="$root/src/rust/smith/test/fixtures/native-aot.machine.rune"
generator="$ocaml/test/fixtures/actor-profile-v1/make_transcript.rb"
runner_main="$ocaml/test/fixtures/actor-profile-v1/runner_main.rs"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT

cd "$ocaml"
opam exec -- dune build ./scry.exe actor/actor_invoke.exe p1/invoke.exe frontdoor/rune.exe
opam exec -- dune exec ./scry.exe -- "$fixture" > "$work/actor.ir"
cargo build --manifest-path "$root/src/rust/Cargo.toml" -p smith -q
SMITH_SCRY="$ocaml/_build/default/scry.exe" \
  "$root/src/rust/target/debug/smith" compile "$fixture" --target rust > "$work/generated.rs"
cp "$runner_main" "$work/main.rs"
printf '[package]\nname="actor-profile-differential"\nversion="0.0.0"\nedition="2021"\n\n[features]\nactor-profile-v1=[]\n\n[dependencies]\nshared={path="%s"}\n\n[[bin]]\nname="runner"\npath="main.rs"\n' \
  "$root/src/rust/shared" > "$work/Cargo.toml"

for scenario in advance pre-denied post-denied; do
  ruby "$generator" "$fixture" "$work/actor.ir" "$scenario" "$work/$scenario.raet" \
    "$work/$scenario.expected.raer"
  _build/default/frontdoor/rune.exe invoke actor "$fixture" \
    --transcript "$work/$scenario.raet" > "$work/$scenario.raer"
  test "$(dd if="$work/$scenario.raer" bs=1 count=4 2>/dev/null)" = RAER
  cmp "$work/$scenario.expected.raer" "$work/$scenario.raer"
  cargo run --offline -q --manifest-path "$work/Cargo.toml" --features actor-profile-v1 --bin runner -- \
    "$work/$scenario.raet" > "$work/$scenario.engraved.raer"
  cmp "$work/$scenario.expected.raer" "$work/$scenario.engraved.raer"
done

ruby -e '
  expected={"advance"=>[0,nil],"pre-denied"=>[1,1],"post-denied"=>[1,4]}
  expected.each do |name,(outcome,refusal)|
    bytes=File.binread(File.join(ARGV[0],"#{name}.raer")); offset=5+(32*4)
    n=bytes.byteslice(offset,4).unpack1("N"); offset+=4+n+(6*8)
    abort "#{name}: outcome" unless bytes.getbyte(offset)==outcome
    abort "#{name}: refusal" if refusal && bytes.getbyte(offset+1)!=refusal
  end
' "$work"

# A bounded hostile mutation must refuse canonically; restoring the admitted
# vector must reproduce the original result byte-for-byte.
cp "$work/advance.raet" "$work/hostile.raet"
printf '\377' | dd of="$work/hostile.raet" bs=1 seek=4 count=1 conv=notrunc 2>/dev/null
_build/default/frontdoor/rune.exe invoke actor "$fixture" \
  --transcript "$work/hostile.raet" > "$work/hostile.raer"
_build/default/frontdoor/rune.exe invoke actor "$fixture" \
  --transcript "$work/advance.raet" > "$work/restored.raer"
cmp "$work/advance.raer" "$work/restored.raer"

dd if=/dev/zero of="$work/over-bound.raet" bs=1048576 count=2 2>/dev/null
printf '\000' >> "$work/over-bound.raet"
_build/default/frontdoor/rune.exe invoke actor "$fixture" \
  --transcript "$work/over-bound.raet" > "$work/over-bound.raer"
ruby -e '
  b=File.binread(ARGV[0]);o=5+(32*4);n=b.byteslice(o,4).unpack1("N");o+=4+n+(6*8)
  abort "over-bound transcript did not yield TranscriptRefused/BoundExceeded" unless b.getbyte(o)==2 && b.getbyte(o+1)==8
' "$work/over-bound.raer"

echo "actor-profile-v1 invoke qualification: PASS"
