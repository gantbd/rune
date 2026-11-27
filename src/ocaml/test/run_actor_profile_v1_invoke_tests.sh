#!/usr/bin/env bash
set -euo pipefail

root="$(cd "$(dirname "$0")/../../.." && pwd)"
ocaml="$root/src/ocaml"
fixture="$root/src/rust/smith/test/fixtures/native-aot.machine.rune"
generator="$ocaml/test/fixtures/actor-profile-v1/make_transcript.rb"
runner_manifest="$root/src/rust/smith/test/actor_profile_v1_runner/Cargo.toml"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
runner_target="$work/runner-target"
runner_bin="$runner_target/debug/rune-actor-profile-v1-qualified-runner"
evidence_dir="${ACTOR_PROFILE_EVIDENCE_DIR:-}"
if test -n "$evidence_dir"; then
  mkdir -p "$evidence_dir"
  : > "$evidence_dir/generated-artifacts.sha256"
fi

cd "$ocaml"
opam exec -- dune build ./scry.exe actor/actor_invoke.exe actor/actor_profile_test.exe p1/invoke.exe frontdoor/rune.exe
opam exec -- dune exec actor/actor_profile_test.exe
cargo build --manifest-path "$root/src/rust/Cargo.toml" -p smith --bin smith >/dev/null
opam exec -- dune exec ./scry.exe -- "$fixture" > "$work/actor.ir"
build_runner() {
  local source="$1" generated="$2"
  SMITH_SCRY="$ocaml/_build/default/scry.exe" \
    "$root/src/rust/target/debug/smith" compile "$source" --target rust > "$generated"
  if test -n "$evidence_dir"; then
    generated_sha="$(shasum -a 256 "$generated" | awk '{print $1}')"
    source_sha="$(shasum -a 256 "$source" | awk '{print $1}')"
    printf '%s source=%s generated=%s\n' "$source" "$source_sha" "$generated_sha" \
      >> "$evidence_dir/generated-artifacts.sha256"
  fi
  ACTOR_GENERATED_RS="$generated" CARGO_TARGET_DIR="$runner_target" cargo build --offline --quiet \
    --manifest-path "$runner_manifest" --features actor-profile-v1
}
build_runner "$fixture" "$work/generated.rs"

# A replaced Scry can emit several excluded and unknown fields. Engrave must
# report the same closed-category order as Invoke, sort every unknown field by
# canonical UTF-8 bytes, and refuse before writing any target byte.
cat > "$work/hostile-scry" <<'SH'
#!/bin/sh
printf '%s\n' '(actor hostile (states ready done) (initial ready) (events (event advance)) (ambient world) (guards (guard guarded)) (zeta x) (alpha x) (transitions (transition (from ready) (to done) (on advance) (do mutate) (when guarded) (omega x) (beta x))) (rungs (rung ready compelled)) (postconditions))'
SH
chmod +x "$work/hostile-scry"
if "$root/src/rust/target/debug/smith" compile "$fixture" --target rust \
    --scry "$work/hostile-scry" > "$work/hostile-scry.out" 2> "$work/hostile-scry.err"; then
  echo 'FAIL: Engrave admitted hostile Scry Actor IR' >&2
  exit 1
fi
if test -s "$work/hostile-scry.out"; then
  echo 'FAIL: Engrave wrote target bytes before hostile Actor IR refusal' >&2
  exit 1
fi
expected='unsupported semantics: transitions.guard, guards, transitions.effects, ambient, unknown:alpha, unknown:beta, unknown:omega, unknown:zeta'
if ! grep -Fq "$expected" "$work/hostile-scry.err"; then
  echo 'FAIL: Engrave hostile-field diagnostic drifted from Invoke category/order' >&2
  sed -n '1,120p' "$work/hostile-scry.err" >&2
  exit 1
fi

for scenario in advance pre-denied post-denied; do
  ruby "$generator" "$fixture" "$work/actor.ir" "$scenario" "$work/$scenario.raet" \
    "$work/$scenario.expected.raer"
  _build/default/frontdoor/rune.exe invoke actor "$fixture" \
    --transcript "$work/$scenario.raet" > "$work/$scenario.raer"
  test "$(dd if="$work/$scenario.raer" bs=1 count=4 2>/dev/null)" = RAER
  cmp "$work/$scenario.expected.raer" "$work/$scenario.raer"
  "$runner_bin" "$work/$scenario.raet" > "$work/$scenario.engraved.raer"
  cmp "$work/$scenario.expected.raer" "$work/$scenario.engraved.raer"
done

choose_fixture="$ocaml/test/fixtures/actor-profile-v1/choose.machine.rune"
opam exec -- dune exec ./scry.exe -- "$choose_fixture" > "$work/choose.ir"
build_runner "$choose_fixture" "$work/generated.rs"
for scenario in choose-0 choose-1 declined out-of-range all-fail-first eligible-overrides-first \
  candidate-set-mismatch candidate-set-codec-mismatch; do
  ruby "$ocaml/test/fixtures/actor-profile-v1/make_choose_transcript.rb" \
    "$choose_fixture" "$work/choose.ir" "$scenario" "$work/$scenario.raet" "$work/$scenario.expected.raer"
  _build/default/frontdoor/rune.exe invoke actor "$choose_fixture" \
    --transcript "$work/$scenario.raet" > "$work/$scenario.raer"
  cmp "$work/$scenario.expected.raer" "$work/$scenario.raer"
  "$runner_bin" "$work/$scenario.raet" > "$work/$scenario.engraved.raer"
  cmp "$work/$scenario.expected.raer" "$work/$scenario.engraved.raer"
done

child_fixture="$root/src/rust/smith/test/fixtures/invoked.machine.rune"
opam exec -- dune exec ./scry.exe -- "$child_fixture" > "$work/child.ir"
build_runner "$child_fixture" "$work/generated.rs"
for scenario in child-succeeded child-refused child-unknown invocation-substitution; do
  ruby "$ocaml/test/fixtures/actor-profile-v1/make_child_transcript.rb" \
    "$child_fixture" "$work/child.ir" "$scenario" "$work/$scenario.raet" "$work/$scenario.expected.raer"
  _build/default/frontdoor/rune.exe invoke actor "$child_fixture" \
    --transcript "$work/$scenario.raet" > "$work/$scenario.raer"
  cmp "$work/$scenario.expected.raer" "$work/$scenario.raer"
  "$runner_bin" "$work/$scenario.raet" > "$work/$scenario.engraved.raer"
  cmp "$work/$scenario.expected.raer" "$work/$scenario.engraved.raer"
done

terminal_fixture="$ocaml/test/fixtures/scry-stdin/one.machine.rune"
opam exec -- dune exec ./scry.exe -- "$terminal_fixture" > "$work/terminal.ir"
build_runner "$terminal_fixture" "$work/generated.rs"
ruby "$ocaml/test/fixtures/actor-profile-v1/make_terminal_transcript.rb" \
  "$terminal_fixture" "$work/terminal.ir" "$work/terminal.raet" "$work/terminal.expected.raer"
_build/default/frontdoor/rune.exe invoke actor "$terminal_fixture" \
  --transcript "$work/terminal.raet" > "$work/terminal.raer"
cmp "$work/terminal.expected.raer" "$work/terminal.raer"
"$runner_bin" "$work/terminal.raet" > "$work/terminal.engraved.raer"
cmp "$work/terminal.expected.raer" "$work/terminal.engraved.raer"

resume_fixture="$ocaml/test/fixtures/actor-profile-v1/resume.machine.rune"
opam exec -- dune exec ./scry.exe -- "$resume_fixture" > "$work/resume.ir"
build_runner "$resume_fixture" "$work/generated.rs"
for scenario in non-initial-advance non-initial-terminal; do
  ruby "$ocaml/test/fixtures/actor-profile-v1/make_resume_transcript.rb" \
    "$resume_fixture" "$work/resume.ir" "$scenario" "$work/$scenario.raet" \
    "$work/$scenario.expected.raer"
  _build/default/frontdoor/rune.exe invoke actor "$resume_fixture" \
    --transcript "$work/$scenario.raet" > "$work/$scenario.raer"
  cmp "$work/$scenario.expected.raer" "$work/$scenario.raer"
  "$runner_bin" "$work/$scenario.raet" > "$work/$scenario.engraved.raer"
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
build_runner "$fixture" "$work/generated.rs"
ruby "$ocaml/test/fixtures/actor-profile-v1/make_hostile_transcripts.rb" \
  "$fixture" "$work/actor.ir" "$work/hostile-matrix"
for hostile_case in missing surplus duplicate-ordinal reordered-ordinal stale-classifier \
  source-substitution ir-substitution state-substitution descriptor-mismatch response-kind \
  trailing malformed truncated; do
  _build/default/frontdoor/rune.exe invoke actor "$fixture" \
    --transcript "$work/hostile-matrix/$hostile_case.raet" > "$work/$hostile_case.raer"
  "$runner_bin" "$work/hostile-matrix/$hostile_case.raet" > "$work/$hostile_case.engraved.raer"
  cmp "$work/hostile-matrix/$hostile_case.expected.raer" "$work/$hostile_case.raer"
  cmp "$work/hostile-matrix/$hostile_case.expected.raer" "$work/$hostile_case.engraved.raer"
done

cp "$work/advance.raet" "$work/hostile.raet"
printf '\377' | dd of="$work/hostile.raet" bs=1 seek=4 count=1 conv=notrunc 2>/dev/null
_build/default/frontdoor/rune.exe invoke actor "$fixture" \
  --transcript "$work/hostile.raet" > "$work/hostile.raer"
"$runner_bin" "$work/hostile.raet" > "$work/hostile.engraved.raer"
cmp "$work/hostile.raer" "$work/hostile.engraved.raer"
_build/default/frontdoor/rune.exe invoke actor "$fixture" \
  --transcript "$work/advance.raet" > "$work/restored.raer"
cmp "$work/advance.raer" "$work/restored.raer"

dd if=/dev/zero of="$work/over-bound.raet" bs=1048576 count=2 2>/dev/null
printf '\000' >> "$work/over-bound.raet"
_build/default/frontdoor/rune.exe invoke actor "$fixture" \
  --transcript "$work/over-bound.raet" > "$work/over-bound.raer"
"$runner_bin" "$work/over-bound.raet" > "$work/over-bound.engraved.raer"
cmp "$work/over-bound.raer" "$work/over-bound.engraved.raer"
ruby -e '
  b=File.binread(ARGV[0]);o=5+(32*4);n=b.byteslice(o,4).unpack1("N");o+=4+n+(6*8)
  abort "over-bound transcript did not yield TranscriptRefused/BoundExceeded" unless b.getbyte(o)==2 && b.getbyte(o+1)==8
' "$work/over-bound.raer"

if test -n "$evidence_dir"; then
  ruby -rdigest -e '
    root, output = ARGV
    files = Dir.glob(File.join(root, "**", "*"), File::FNM_DOTMATCH).select do |path|
      File.file?(path) && path !~ %r{/runner-target/} &&
        File.basename(path).match?(/(?:\.raet|\.raer|\.ir|generated\.rs)\z/)
    end
    File.open(output, "wb") do |file|
      files.sort.each do |path|
        relative = path.delete_prefix(root + "/")
        file.puts "#{Digest::SHA256.file(path).hexdigest}  #{relative}"
      end
    end
  ' "$work" "$evidence_dir/differential-artifacts.sha256"
fi

echo "actor-profile-v1 Invoke/Engrave differential qualification: PASS"
