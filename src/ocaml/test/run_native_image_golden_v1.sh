#!/bin/sh
# Golden: the engraved images of the aarch64 Mach-O targets are byte-for-byte pinned, so the
# split of the encoder into plan, isa, abi and container layers (req/native-targets-v1.md) is
# provably a rename-and-move. Regenerate with GOLDEN_WRITE=1 only for an intended image change.
set -eu
here=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
root=${RUNE_ROOT:-$(CDPATH= cd -- "$here/../../.." && pwd)}
ocaml="$root/src/ocaml"
rune="$ocaml/_build/default/frontdoor/rune.exe"
golden="$here/native_image_golden_v1.sha256"
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT HUP INT TERM
if [ "$(uname -s)-$(uname -m)" != Darwin-arm64 ]; then echo 'SKIP native image golden: needs arm64 macOS'; exit 0; fi
(cd "$ocaml" && opam exec -- dune build ./frontdoor/rune.exe)
r='(rosetta (intent "x") (values v) (outcomes "x") (who "x") (what "x") (when "x") (where "x") (why "x") (how "x") (extent "x") (examples "x"))'
printf '(machine door %s (initial closed) (state closed %s) (state open %s) (edge (from closed) (to open) %s) (edge (from open) (to closed) %s))\n' "$r" "$r" "$r" "$r" "$r" >"$tmp/door.machine.rune"
printf '(machine gate %s (initial a) (state a %s) (state b %s) (edge (from a) (to b) %s (precondition "a is ready")))\n' "$r" "$r" "$r" "$r" >"$tmp/gate.machine.rune"
printf '(machine gated %s (initial a) (condition ready %s) (state a %s) (state b %s) (state c %s) (gate human-ok %s (criteria (all (human) (may approve)))) (gate pick %s (criteria (any (ready) (all (agent) (not (distinct)))))) (gate ask %s (criteria (all (claim x y) (approved)))) (edge (from a) (to b) (gate human-ok) %s) (edge (from a) (to c) (gate pick) %s) (edge (from b) (to c) (gate ask) %s))\n' "$r" "$r" "$r" "$r" "$r" "$r" "$r" "$r" "$r" "$r" "$r" >"$tmp/gated.machine.rune"
printf '(machine effectful %s (initial a) (permits read write) (condition ready %s) (state a %s) (state b (permits read) %s) (state c %s) (gate pick %s (criteria (any (ready) (all (agent) (not (distinct)))))) (edge (from a) (to b) (reads notes) (writes log) %s) (edge (from b) (to c) (reads notes) %s) (edge (from a) (to c) (gate pick) %s))\n' "$r" "$r" "$r" "$r" "$r" "$r" "$r" "$r" "$r" >"$tmp/effectful.machine.rune"
printf '(machine ring %s (initial a) (state a %s) (state b %s) (state c %s) (edge (from a) (to b) %s (precondition "p1")) (edge (from b) (to c) %s) (edge (from c) (to a) %s (precondition "p3")) (edge (from a) (to c) %s))\n' "$r" "$r" "$r" "$r" "$r" "$r" "$r" "$r" >"$tmp/ring.machine.rune"
out="$tmp/now.sha256"; : >"$out"
for name in door gate ring gated effectful; do
  "$rune" weave --profile machine-kernel-v1 --entry "$name" "$tmp/$name.machine.rune" 2>/dev/null || { echo "FAIL weave $name" >&2; exit 1; }
  "$rune" engrave --target aarch64-apple-darwin-machine-kernel-v1 "$tmp/$name.machine.rune.obj" -o "$tmp/$name.img" 2>"$tmp/e.err" || { echo "FAIL engrave $name: $(head -c 200 "$tmp/e.err")" >&2; exit 1; }
  echo "machine-kernel-v1 $name $(shasum -a 256 "$tmp/$name.img" | cut -d' ' -f1)" >>"$out"
done
cp "$here/fixtures/domain/scalars.domain.rune" "$tmp/"
"$rune" weave --profile domain-native-v1 --entry Scalars "$tmp/scalars.domain.rune" 2>/dev/null || { echo "FAIL weave scalars" >&2; exit 1; }
"$rune" engrave --target aarch64-apple-darwin-domain-native-v1 "$tmp/scalars.domain.rune.obj" -o "$tmp/scalars.img" 2>"$tmp/e.err" || { echo "FAIL engrave scalars: $(head -c 200 "$tmp/e.err")" >&2; exit 1; }
echo "domain-native-v1 scalars $(shasum -a 256 "$tmp/scalars.img" | cut -d' ' -f1)" >>"$out"
if [ "${GOLDEN_WRITE:-0}" = 1 ]; then cp "$out" "$golden"; echo "wrote $golden"; exit 0; fi
if cmp -s "$out" "$golden"; then echo "PASS native image golden: $(wc -l <"$out" | tr -d ' ') engraved images are byte-identical to the pinned hashes"; else
  echo "FAIL native image golden: engraved image bytes changed" >&2; diff "$golden" "$out" >&2 || true; exit 1; fi
