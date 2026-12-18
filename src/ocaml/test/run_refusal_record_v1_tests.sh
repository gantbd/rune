#!/bin/sh
# The refusal report in Rune (`rune scry --format rune SOURCE`, the dialect `refusal-report`; req/admission-and-oracle-roadmap-v1.md).
# For every case of the refusal corpus the report is read by an independent reader (refusal_record_check.py), says what the .expect file says, names the digest of the
# source, is printed again byte for byte from what was read, and is admitted by Scry; a source Scry admits has an empty report. Each check of the validator and each part
# of the emitter, removed, is caught.
set -eu
export PYTHONDONTWRITEBYTECODE=1
here=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
root=${RUNE_ROOT:-$(CDPATH= cd -- "$here/../../.." && pwd)}
ocaml="$root/src/ocaml"
rune="$ocaml/_build/default/frontdoor/rune.exe"
scry="$ocaml/_build/default/scry.exe"
corpus="$here/corpus/refusals"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT HUP INT TERM
script=$(CDPATH= cd -- "$(dirname "$0")" && pwd)/$(basename "$0")
build() { (cd "$ocaml" && opam exec -- dune build ./frontdoor/rune.exe ./scry.exe 2>/dev/null); }
[ "${1:-}" = "--mutant" ] || [ "${1:-}" = "--suite" ] || build || { echo "FAIL build" >&2; [ -n "${MUTANT_CHILD:-}" ] && exit 5; exit 1; }
failures=0
fail() { echo "  FAIL $1" >&2; failures=$((failures + 1)); }

suite() { # QUIET: 1 is the fail-fast run of the mutants (the cases that carry reports with causes and the cases of the report rules only)
  if [ "$1" = 1 ]; then
    QUICK=1 CORPUS_FILTER=report-case python3 "$here/refusal_record_check.py" "$rune" "$scry" "$corpus" >/dev/null || return 1
    QUICK=1 CORPUS_FILTER=total-report python3 "$here/refusal_record_check.py" "$rune" "$scry" "$corpus" >/dev/null || return 1
    QUICK=1 CORPUS_FILTER=a-parenthesis-never python3 "$here/refusal_record_check.py" "$rune" "$scry" "$corpus" >/dev/null || return 1
    return 0
  fi
  python3 "$here/refusal_record_check.py" "$rune" "$scry" "$corpus"
}

. "$here/mutant_lib.sh"; mut_targets="./frontdoor/rune.exe ./scry.exe"; modrel=src/ocaml/scry.ml; mutant_init "$@"
if [ "$mut_mode" = all ]; then suite 0 || fail "the refusal records of the corpus"; fi
mutant "the report leaves out what a fault follows from" '(match f.f_after with [] -> "" | cs -> " (after " ^ String.concat " " cs ^ ")")' '""'
mutant "the report leaves out the facts" '(fun x -> " " ^ report_atom x) f.f_facts))' '(fun x -> " " ^ report_atom x) []))'
mutant "the report names no digest" 'if source = "" then String.make 64 '"'"'0'"'"' else Sha256.hex (Sha256.digest source)' 'if true then String.make 64 '"'"'0'"'"' else Sha256.hex (Sha256.digest source)'
mutant "the report is not admitted without its one digest" 'if digests <> 1 then add' 'if digests > 1 then add'
mutant "a rule that nobody teaches is admitted in a report" '| None -> add "refusal-fault-rule-unknown" [] rule' '| None -> ()'
mutant "facts that do not fill the entry are admitted" 'if List.length facts <> slots then add' 'if false && List.length facts <> slots then add'
mutant "a subject of a kind nobody names is admitted" 'if not (List.mem kind fault_kinds) then add' 'if false && not (List.mem kind fault_kinds) then add'
mutant "a fault may name causes the table does not give" 'if (not !malformed) && causes <> expected then add' 'if false && causes <> expected then add'
mutant "a fault may be written twice" 'if not !malformed then twice [] parsed;' 'if false then twice [] parsed;'
mutant "a report may begin with a cascade" 'if causes <> [] then add "refusal-first-not-root"' 'if false && causes <> [] then add "refusal-first-not-root"'
mutant "a report may keep its faults in any order" 'if compare (key a) (key b) > 0 then' 'if false && compare (key a) (key b) > 0 then'
mutant "a parse error is placed at column 0" 'col = pos.col + 1 in' 'col = pos.col in'
run_mutants
[ "$failures" = 0 ] && echo "PASS refusal-record-v1" || { echo "FAIL refusal-record-v1: $failures"; exit 1; }
