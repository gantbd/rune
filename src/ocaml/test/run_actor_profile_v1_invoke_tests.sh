#!/usr/bin/env bash
set -euo pipefail

root="$(cd "$(dirname "$0")/../../.." && pwd)"
ocaml="$root/src/ocaml"
fixture="$root/src/rust/smith/test/fixtures/native-aot.machine.rune"
generator="$ocaml/test/fixtures/actor-profile-v1/make_transcript.rb"
smith="$root/src/rust/target/debug/smith"
qualified_runner="$root/src/rust/smith/test/run_actor_profile_v1_qualified_runner.sh"
runner_main="$ocaml/test/fixtures/actor-profile-v1/runner_main.rs"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT

cd "$ocaml"
opam exec -- dune build ./scry.exe actor/actor_invoke.exe p1/invoke.exe frontdoor/rune.exe
cargo build --manifest-path "$root/src/rust/Cargo.toml" -p smith --bin smith >/dev/null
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
  "$qualified_runner" "$smith" "$ocaml/_build/default/scry.exe" "$fixture" \
    "$work/$scenario.raet" > "$work/$scenario.engraved.raer"
  test "$(dd if="$work/$scenario.raer" bs=1 count=4 2>/dev/null)" = RAER
  cmp "$work/$scenario.expected.raer" "$work/$scenario.raer"
  cmp "$work/$scenario.expected.raer" "$work/$scenario.engraved.raer"
  cargo run --offline -q --manifest-path "$work/Cargo.toml" --features actor-profile-v1 --bin runner -- \
    "$work/$scenario.raet" > "$work/$scenario.engraved.raer"
  cmp "$work/$scenario.expected.raer" "$work/$scenario.engraved.raer"
done

choose_fixture="$ocaml/test/fixtures/actor-profile-v1/choose.machine.rune"
opam exec -- dune exec ./scry.exe -- "$choose_fixture" > "$work/choose.ir"
SMITH_SCRY="$ocaml/_build/default/scry.exe" \
  "$root/src/rust/target/debug/smith" compile "$choose_fixture" --target rust > "$work/generated.rs"
for scenario in choose-0 choose-1 declined out-of-range all-fail-first eligible-overrides-first; do
  ruby "$ocaml/test/fixtures/actor-profile-v1/make_choose_transcript.rb" \
    "$choose_fixture" "$work/choose.ir" "$scenario" "$work/$scenario.raet" "$work/$scenario.expected.raer"
  _build/default/frontdoor/rune.exe invoke actor "$choose_fixture" \
    --transcript "$work/$scenario.raet" > "$work/$scenario.raer"
  cmp "$work/$scenario.expected.raer" "$work/$scenario.raer"
  cargo run --offline -q --manifest-path "$work/Cargo.toml" --features actor-profile-v1 --bin runner -- \
    "$work/$scenario.raet" > "$work/$scenario.engraved.raer"
  cmp "$work/$scenario.expected.raer" "$work/$scenario.engraved.raer"
done

child_fixture="$root/src/rust/smith/test/fixtures/invoked.machine.rune"
opam exec -- dune exec ./scry.exe -- "$child_fixture" > "$work/child.ir"
SMITH_SCRY="$ocaml/_build/default/scry.exe" \
  "$root/src/rust/target/debug/smith" compile "$child_fixture" --target rust > "$work/generated.rs"
for scenario in child-succeeded child-refused child-unknown; do
  ruby "$ocaml/test/fixtures/actor-profile-v1/make_child_transcript.rb" \
    "$child_fixture" "$work/child.ir" "$scenario" "$work/$scenario.raet" "$work/$scenario.expected.raer"
  _build/default/frontdoor/rune.exe invoke actor "$child_fixture" \
    --transcript "$work/$scenario.raet" > "$work/$scenario.raer"
  cmp "$work/$scenario.expected.raer" "$work/$scenario.raer"
  cargo run --offline -q --manifest-path "$work/Cargo.toml" --features actor-profile-v1 --bin runner -- \
    "$work/$scenario.raet" > "$work/$scenario.engraved.raer"
  cmp "$work/$scenario.expected.raer" "$work/$scenario.engraved.raer"
done

terminal_fixture="$ocaml/test/fixtures/scry-stdin/one.machine.rune"
opam exec -- dune exec ./scry.exe -- "$terminal_fixture" > "$work/terminal.ir"
SMITH_SCRY="$ocaml/_build/default/scry.exe" \
  "$root/src/rust/target/debug/smith" compile "$terminal_fixture" --target rust > "$work/generated.rs"
ruby "$ocaml/test/fixtures/actor-profile-v1/make_terminal_transcript.rb" \
  "$terminal_fixture" "$work/terminal.ir" "$work/terminal.raet" "$work/terminal.expected.raer"
_build/default/frontdoor/rune.exe invoke actor "$terminal_fixture" \
  --transcript "$work/terminal.raet" > "$work/terminal.raer"
cmp "$work/terminal.expected.raer" "$work/terminal.raer"
cargo run --offline -q --manifest-path "$work/Cargo.toml" --features actor-profile-v1 --bin runner -- \
  "$work/terminal.raet" > "$work/terminal.engraved.raer"
cmp "$work/terminal.expected.raer" "$work/terminal.engraved.raer"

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
"$qualified_runner" "$smith" "$ocaml/_build/default/scry.exe" "$fixture" \
  "$work/hostile.raet" > "$work/hostile.engraved.raer"
cmp "$work/hostile.raer" "$work/hostile.engraved.raer"
_build/default/frontdoor/rune.exe invoke actor "$fixture" \
  --transcript "$work/advance.raet" > "$work/restored.raer"
cmp "$work/advance.raer" "$work/restored.raer"

dd if=/dev/zero of="$work/over-bound.raet" bs=1048576 count=2 2>/dev/null
printf '\000' >> "$work/over-bound.raet"
_build/default/frontdoor/rune.exe invoke actor "$fixture" \
  --transcript "$work/over-bound.raet" > "$work/over-bound.raer"
"$qualified_runner" "$smith" "$ocaml/_build/default/scry.exe" "$fixture" \
  "$work/over-bound.raet" > "$work/over-bound.engraved.raer"
cmp "$work/over-bound.raer" "$work/over-bound.engraved.raer"
ruby -e '
  b=File.binread(ARGV[0]);o=5+(32*4);n=b.byteslice(o,4).unpack1("N");o+=4+n+(6*8)
  abort "over-bound transcript did not yield TranscriptRefused/BoundExceeded" unless b.getbyte(o)==2 && b.getbyte(o+1)==8
' "$work/over-bound.raer"

echo "actor-profile-v1 Invoke/Engrave differential qualification: PASS"
