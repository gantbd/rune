#!/bin/sh
# Consumer contract v0 (req/consumer-contract-v0.md): the documented binaries exist and nothing retired
# is shipped; every documented verb behaves as written (exit codes, nothing published on refusal, the
# --list-targets row shape, the typed engrave refusal line, scry keeps rosetta and citations); the
# helpers print their frozen usage and exit 2. Run against bin/ after `make link`.
set -eu
here=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
root=${RUNE_ROOT:-$(CDPATH= cd -- "$here/../../.." && pwd)}
bin="$root/bin"
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT HUP INT TERM
failures=0
fail() { echo "  FAIL $1" >&2; failures=$((failures + 1)); }
rc() { "$@" >"$tmp/out" 2>"$tmp/err" && echo 0 || echo $?; }

# 1. binaries: the documented set exists; the retired names do not
for b in rune rune_loader ref_resolve lattice_check fold_check corpus_check flow_export distinguishability_prover machine_path_check preservation_prover t6_prover invoke; do
  [ -e "$bin/$b" ] || fail "documented binary missing: bin/$b"
done
for b in scry smith; do [ ! -e "$bin/$b" ] || fail "retired binary shipped: bin/$b"; done
extra=$(ls "$bin" | grep -vxE 'rune|rune_loader|ref_resolve|lattice_check|fold_check|corpus_check|flow_export|distinguishability_prover|machine_path_check|preservation_prover|t6_prover|invoke' || true)
[ -z "$extra" ] || fail "undocumented binary in bin/: $extra"

R="$bin/rune"
# 2. verbs and exit codes
[ "$(rc "$R" oracle)" = 0 ] && [ -s "$tmp/out" ] || fail "oracle"
[ "$(rc "$R" bogus)" = 2 ] && grep -q '^usage:' "$tmp/out" "$tmp/err" 2>/dev/null || fail "unknown subcommand must print usage and exit 2"
printf '(machine' >"$tmp/bad.machine.rune"
[ "$(rc "$R" scry "$tmp/bad.machine.rune" -o "$tmp/bad.rune.ir")" = 2 ] || fail "scry refusal must exit 2"
[ ! -e "$tmp/bad.rune.ir" ] || fail "scry refusal published an output"
[ "$(rc "$R" scry "$tmp/absent.rune" -o "$tmp/absent.rune.ir")" = 2 ] || fail "scry of a missing file must exit 2"

# 3. scry keeps rosetta and citations, writes a file, escapes non-ASCII as decimal bytes
g="$root/fsm/rune-oracle-core-v7.grounding.rune"
cp "$g" "$tmp/g.grounding.rune"
[ "$(rc "$R" scry "$tmp/g.grounding.rune" -o "$tmp/g.rune.ir")" = 0 ] || fail "scry of a grounding rune"
grep -q '(rosetta' "$tmp/g.rune.ir" || fail "IR lost the rosetta form"
u="$here/fixtures/citation-grammar/valid-with-rationale.grounding.rune"
cp "$u" "$tmp/u.grounding.rune"
[ "$(rc "$R" scry "$tmp/u.grounding.rune" -o "$tmp/u.rune.ir")" = 0 ] || fail "scry of a citation grounding"
grep -q '(citation' "$tmp/u.rune.ir" || fail "IR lost the citation form"
grep -q '\\226\\128\\148' "$tmp/u.rune.ir" || fail "non-ASCII is not written as decimal byte escapes (contract section 3)"

# 4. engrave
"$R" engrave --list-targets >"$tmp/list" || fail "--list-targets"
awk -F'\t' 'NF != 4 || ($3 != "implemented" && $3 != "designed") || $1 !~ /^[a-z0-9]+\/[a-z0-9]+$/ { bad = 1 } END { exit bad }' "$tmp/list" || fail "--list-targets row shape"
grep -q 'implemented' "$tmp/list" || fail "no implemented target listed"
printf 'not an object' >"$tmp/x.rune.obj"
[ "$(rc "$R" engrave --os plan9 --arch mips "$tmp/x.rune.obj" -o "$tmp/x.out")" = 2 ] || fail "engrave refusal must exit 2"
grep -q '^rune: engrave: [A-Za-z]*: ' "$tmp/err" || fail "typed engrave refusal line: $(head -c 120 "$tmp/err")"
[ ! -e "$tmp/x.out" ] || fail "engrave refusal published an output"

# 4b. scribe: a canonical file passes --check, a non-canonical one is listed and exits 2, a refused one exits 2
python3 "$here/uglify.py" "$root/fsm/rune-engrave-target-layers-v1.machine.rune" "$tmp/s.machine.rune"
[ "$(rc "$R" scribe --check "$tmp/s.machine.rune")" = 2 ] && grep -qF "$tmp/s.machine.rune" "$tmp/out" || fail "scribe --check must list a non-canonical file and exit 2"
[ "$(rc "$R" scribe "$tmp/s.machine.rune")" = 0 ] && [ "$(rc "$R" scribe --check "$tmp/s.machine.rune")" = 0 ] || fail "scribe in place then --check must be clean"
[ "$(rc "$R" scribe --check "$tmp/bad.machine.rune")" = 2 ] || fail "scribe of a refused source must exit 2"

# 5. helpers print their frozen usage and exit 2 with no arguments
for pair in "rune_loader:usage: rune_loader ENTRY.rune --namespace NS=DIR" "ref_resolve:usage: ref_resolve NAMESPACE:barename --namespace NS=DIR" \
            "fold_check:usage: fold_check FOLD.rune TAG [TAG ...] [--roles-dir DIR]" "lattice_check:usage: lattice_check LATTICE.rune NS:ROLE NS:ROLE [NS:ROLE ...] --namespace NS=DIR"; do
  name=${pair%%:*}; want=${pair#*:}
  [ "$(rc "$bin/$name")" = 2 ] || fail "$name with no arguments must exit 2"
  grep -qF "$want" "$tmp/err" "$tmp/out" || fail "$name usage line changed"
done
[ "$failures" = 0 ] || { echo "FAIL consumer contract v0: $failures failure(s)" >&2; exit 1; }
echo "PASS consumer contract v0: documented binaries exact, no retired names, verbs and exit codes as written, scry keeps rosetta, list rows and typed refusals shaped, helpers' usage frozen"
