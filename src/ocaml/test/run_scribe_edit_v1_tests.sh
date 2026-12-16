#!/bin/sh
# The edit sentences of `rune scribe` (req/scribe-edit-v1.md): a sentence changes exactly what it says, the result is canonical,
# only an admitted result is written and a refused edit changes nothing and leaves nothing behind. The meaning of a sentence is
# held by an independent checker (scribe_edit_check.py: its own reader, its own deltas, machines built from nothing and compared
# with the same machine written down directly). Each injected fault in the edit module is caught.
set -eu
export PYTHONDONTWRITEBYTECODE=1
here=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
root=${RUNE_ROOT:-$(CDPATH= cd -- "$here/../../.." && pwd)}
ocaml="$root/src/ocaml"
rune="$ocaml/_build/default/frontdoor/rune.exe"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT HUP INT TERM
script=$(CDPATH= cd -- "$(dirname "$0")" && pwd)/$(basename "$0")
build() { (cd "$ocaml" && opam exec -- dune build ./frontdoor/rune.exe ./scry.exe 2>/dev/null); }
[ "${1:-}" = "--mutant" ] || build || { echo "FAIL build" >&2; [ -n "${MUTANT_CHILD:-}" ] && exit 5; exit 1; }
chk="$here/scribe_edit_check.py"
failures=0
fail() { echo "  FAIL $1" >&2; failures=$((failures + 1)); }
sha() { shasum -a 256 "$1" | cut -d' ' -f1; }

KEYS_WITH="with values test with who w with what w with when w with where w with why w with how w with extent w with examples w"

# every check; prints one FAIL line for each that does not hold; the status is the number of failures
checks() {
  bad=0
  fail() { echo "  FAIL $1" >&2; bad=$((bad + 1)); }
  d="$tmp/w"; rm -rf "$d"; mkdir "$d"; cd "$d"

  # 1. machines built from nothing equal the same machines written down directly
  mkdir "$d/gen"
  python3 "$chk" buildup "$rune" "$d/gen" 30 || fail "a machine built from nothing differs from the one written directly (see above)"

  # a base machine: a, b, c in a chain, one signal
  # shellcheck disable=SC2086
  "$rune" scribe new machine base because "the base" $KEYS_WITH then add state a then add state b then add state c then set initial to a \
    then add signal go then add edge from a to b emitting go then add edge from b to c in base.machine.rune 2>/dev/null || fail "the base machine was not built"
  cp base.machine.rune base0

  # 2. each sentence changes exactly what it says, and the result is canonical
  ok() { # NAME FILE: the file is canonical and admitted
    "$rune" scribe --check "$2" >/dev/null 2>&1 || fail "$1: the result is not canonical"
    "$ocaml/_build/default/scry.exe" "$2" >/dev/null 2>&1 || fail "$1: the result is not admitted"
  }
  cp base0 w1.machine.rune
  "$rune" scribe add state d because "a fourth state" then add edge from c to d in w1.machine.rune 2>/dev/null || fail "add state and edge"
  ok "add state, edge" w1.machine.rune
  python3 "$chk" delta remove w1.machine.rune base0 kind=state name=d 2>/dev/null && fail "the delta checker accepts a wrong delta" || true
  cp w1.machine.rune w2.machine.rune
  "$rune" scribe remove edge from c to d then remove state d in w2.machine.rune 2>/dev/null || fail "remove edge and state"
  cmp -s w2.machine.rune base0 || fail "adding and removing a state and an edge does not return the machine"
  cp base0 w3.machine.rune
  "$rune" scribe rename state c to omega in w3.machine.rune 2>/dev/null || fail "rename state"
  python3 "$chk" delta rename base0 w3.machine.rune a=c b=omega || fail "rename state: a state or the end of an edge was missed"
  ok rename w3.machine.rune
  cp base0 w3b.machine.rune
  "$rune" scribe rename state a to alpha in w3b.machine.rune 2>/dev/null || fail "rename the initial state"
  python3 "$chk" delta rename base0 w3b.machine.rune a=a b=alpha || fail "rename state: the start of an edge or the initial state was missed"
  grep -q '(initial alpha)' w3b.machine.rune || fail "rename state: the initial state was not renamed"
  ok rename-initial w3b.machine.rune
  cp base0 w4.machine.rune
  "$rune" scribe set initial to b then add edge from c to a in w4.machine.rune 2>/dev/null || fail "set initial"
  [ "$(grep -c '(initial' w4.machine.rune)" = 1 ] || fail "set initial left two initial forms"
  grep -q '(initial b)' w4.machine.rune || fail "set initial did not set"
  cp w4.machine.rune w4b.machine.rune
  "$rune" scribe set initial to b in w4b.machine.rune 2>/dev/null; cmp -s w4.machine.rune w4b.machine.rune || fail "set initial twice is not the same as once"
  cp base0 w5.machine.rune
  "$rune" scribe add state to because "a state called to" then add edge from c to to in w5.machine.rune 2>/dev/null || fail "a name that equals a keyword"
  ok keyword-name w5.machine.rune

  # 3. a refused edit changes nothing and leaves nothing behind, and says everything that is wrong
  before=$(sha base.machine.rune); ls -A >"$tmp/ls0"
  "$rune" scribe add edge from a to nowhere then add edge from nowhere2 to b in base.machine.rune >/dev/null 2>"$tmp/err" && fail "a refused edit passed"
  [ "$(sha base.machine.rune)" = "$before" ] || fail "a refused edit changed the file"
  ls -A >"$tmp/ls1"; cmp -s "$tmp/ls0" "$tmp/ls1" || fail "a refused edit left a file behind"
  grep -q 'rule=edge-to-undeclared' "$tmp/err" && grep -q 'rune scry also: rule=edge-from-undeclared' "$tmp/err" || fail "a refused edit did not print every fault Scry found"
  # the batch is one admission: a sentence that fails after one that holds leaves the file alone
  "$rune" scribe add state e because "fine" then add state a in base.machine.rune >/dev/null 2>"$tmp/err" && fail "a duplicate state passed"
  [ "$(sha base.machine.rune)" = "$before" ] || fail "an earlier sentence of a refused batch was kept"
  grep -q 'already there' "$tmp/err" || fail "a duplicate state was not named"
  # a sentence that is not a sentence says the sentences
  "$rune" scribe add edge a b in base.machine.rune >/dev/null 2>"$tmp/err" && fail "a malformed sentence passed"
  grep -q 'add edge from A to B' "$tmp/err" || fail "a malformed sentence did not show the sentence"
  "$rune" scribe add state "two words" in base.machine.rune >/dev/null 2>"$tmp/err" && fail "a name with a space passed"
  grep -q 'is not a name' "$tmp/err" || fail "a name with a space was not refused as a name"
  "$rune" scribe add state x in missing.machine.rune >/dev/null 2>"$tmp/err" && fail "an edit of a file that is not there passed"
  [ ! -e missing.machine.rune ] || fail "an edit of a missing file made it"
  "$rune" scribe new machine base because x $KEYS_WITH in base.machine.rune >/dev/null 2>&1 && fail "new machine replaced a file"
  [ "$(sha base.machine.rune)" = "$before" ] || fail "new machine changed an existing file"
  "$rune" scribe add state x in notasource.txt >/dev/null 2>&1 && fail "a file that is not a .rune source passed"

  # 4. --dry shows what a run writes and writes nothing
  "$rune" scribe --dry add state z because "dry" then add edge from c to z in base.machine.rune >"$tmp/dry" 2>/dev/null || fail "--dry refused a good edit"
  [ "$(sha base.machine.rune)" = "$before" ] || fail "--dry wrote"
  cp base.machine.rune dry.machine.rune; "$rune" scribe add state z because "dry" then add edge from c to z in dry.machine.rune 2>/dev/null
  cmp -s "$tmp/dry" dry.machine.rune || fail "--dry is not what a run writes"

  # an escape form is added once and removed once
  cp base0 form.machine.rune
  "$rune" scribe add form '(component y (u 16))' in form.machine.rune 2>/dev/null || fail "add form"
  grep -q '(component y (u 16))' form.machine.rune || fail "add form did not add the form"
  "$rune" scribe add form '(component y (u 16))' in form.machine.rune >/dev/null 2>&1 && fail "the same form was added twice"
  "$rune" scribe remove form '(component y (u 16))' in form.machine.rune 2>/dev/null || fail "remove form"
  cmp -s form.machine.rune base0 || fail "add form and remove form do not return the machine"

  # 5. two edges between one pair of states are told apart by what they contain
  cp base0 amb.machine.rune
  "$rune" scribe add edge from b to c containing '(precondition "second")' because "second edge" in amb.machine.rune 2>/dev/null || fail "a second edge between two states"
  "$rune" scribe remove edge from b to c in amb.machine.rune >/dev/null 2>"$tmp/err" && fail "an ambiguous remove edge passed"
  grep -q '2 edges' "$tmp/err" || fail "an ambiguous remove edge did not say how many"
  "$rune" scribe remove edge from b to c containing '(precondition "second")' in amb.machine.rune 2>/dev/null || fail "remove edge with containing"
  cmp -s amb.machine.rune base0 || fail "remove edge with containing did not return the machine"

  # 6. the format verb is unchanged, with the bare form as its alias
  cp base0 f1.machine.rune; cp base0 f2.machine.rune
  "$rune" scribe format f1.machine.rune 2>/dev/null; "$rune" scribe f2.machine.rune 2>/dev/null; cmp -s f1.machine.rune f2.machine.rune || fail "scribe format and the bare form differ"
  # 6b. the data and the composition bases, built by sentences and admitted
  # shellcheck disable=SC2086
  "$rune" scribe new machine d because "data" $KEYS_WITH then add state s0 then add state t then add state s2 then set initial to s0 \
    then set input symbol word to 1 bytes then set input stream to 8 of word then set input cost to 2 1 1 1 then add component x as '(u 8)' \
    then add edge from s0 to t on symbol word setting x to '(symbol)' then add edge from s0 to s2 on end \
    then add edge from t to s2 when x is between 0 and 9 then add edge from t to s2 when x is between 10 and 255 in data0.machine.rune 2>/dev/null || fail "the data base machine was not built"
  # shellcheck disable=SC2086
  "$rune" scribe new composition c because "comp" $KEYS_WITH then add stage s of mach then add input i of 4 bytes \
    then add run r of s instance i stream i bound 8 then set output to r in comp0.composition.rune 2>/dev/null || fail "the composition base was not built"
  cp base0 base0.machine.rune
  # shellcheck disable=SC2086
  "$rune" scribe new machine p because "parent" $KEYS_WITH then add state start then add state done then add state held then set initial to start \
    then add machine phase because "one phase" then within machine phase add state a then within machine phase add state b \
    then within machine phase add state ok then within machine phase add state bad then within machine phase set initial to a \
    then within machine phase add edge from a to b then within machine phase add edge from b to ok then within machine phase add edge from b to bad \
    then within machine phase add exit ok to done then within machine phase add exit bad to held \
    then add edge from start to phase then add edge from phase to done then add edge from phase to held in nest0.machine.rune 2>/dev/null || fail "the nested base machine was not built"
  # a sentence within a machine changes that machine and not the root
  cp nest0.machine.rune nest1.machine.rune
  "$rune" scribe within machine phase rename state ok to fine in nest1.machine.rune 2>/dev/null || fail "rename within a nested machine"
  grep -q '(state fine' nest1.machine.rune && grep -q '(ok done)\|(fine done)' nest1.machine.rune || fail "rename within renamed no state or exit"
  grep -q '(state start' nest1.machine.rune && grep -q '(state done' nest1.machine.rune || fail "a sentence within a machine changed the root"
  "$rune" scribe within machine nope add state z in nest1.machine.rune >/dev/null 2>"$tmp/err" && fail "within a machine that is not there passed"
  grep -q 'there is no machine nope' "$tmp/err" || fail "a missing machine was not named"
  "$rune" scribe within machine phase new machine q because x $KEYS_WITH in nest2.machine.rune >/dev/null 2>&1 && fail "within a new file passed"

  # 6c. a place decides the order, and a composition keeps its output last
  order() { python3 "$chk" names "$1" | tr -d '\n'; }
  cp base0 pl.machine.rune
  "$rune" scribe add state d because "x" first then add state e because "x" after state a then add state f because "x" before state c then add edge from c to d then add edge from d to e then add edge from e to f in pl.machine.rune 2>/dev/null || fail "placed states"
  order pl.machine.rune | grep -q 'state:d state:a state:e state:b state:f state:c' || fail "first, after and before do not place states: $(order pl.machine.rune)"
  cp base0 pl2.machine.rune
  "$rune" scribe add state z because "x" then add edge from c to z before edge from b to c in pl2.machine.rune 2>/dev/null || fail "an edge placed before another"
  order pl2.machine.rune | grep -q 'edge:a>b edge:c>z edge:b>c' || fail "before edge does not place an edge: $(order pl2.machine.rune)"
  "$rune" scribe add state q before state nope in pl2.machine.rune >/dev/null 2>"$tmp/err" && fail "a place that is not there passed"
  grep -q 'there is no state nope' "$tmp/err" || fail "a missing place was not named"
  cp comp0.composition.rune pl.composition.rune
  "$rune" scribe add input j of 2 bytes first then add input k of 2 bytes in pl.composition.rune 2>/dev/null || fail "placed inputs"
  order pl.composition.rune | grep -q 'rosetta:- input:j stage:s input:i let:r input:k output:r' || fail "a composition: first, last and the output last: $(order pl.composition.rune)"
  cp comp0.composition.rune pl2.composition.rune
  "$rune" scribe add run r2 of s instance i stream r bound 8 before run r in pl2.composition.rune >/dev/null 2>&1 && fail "a name used before its statement passed"
  cp comp0.composition.rune pl3.composition.rune
  "$rune" scribe set output to r then add let k as '(zeros 4)' in pl3.composition.rune 2>/dev/null || fail "set output twice or add let"
  order pl3.composition.rune | grep -q 'output:r$' || fail "the output is not last after set output and add let: $(order pl3.composition.rune)"

  # 6d. real machines and compositions of the repository are built from nothing by sentences and equal their canonical layout
  mkdir "$d/corp"
  python3 "$chk" corpus "$rune" "$d/corp" "$root/fsm/rune-container-body-v1.machine.rune" "$root/fsm/rune-lifecycle-driver-v1.machine.rune" \
    "$root/fsm/rune-sha256-v1.machine.rune" "$root/src/ocaml/test/fixtures/compose/container-cascade-v1.composition.rune" "$root/fsm/actor-execution-profile-v1-tests.machine.rune" >/dev/null || fail "a real file built from nothing differs from its canonical layout"

  # 7. the Oracle teaches only what runs: every example of an edit entry of the authoring chapter is run on the base machine
  # and does what the entry says (refused where it says refused)
  python3 - "$rune" "$ocaml/teaching/rune-oracle-authoring-v1.grounding.rune" "$d" "$d/ex" <<'PY' || fail "an example of the authoring chapter does not do what its entry says (see above)"
import re, shlex, subprocess, sys, os, shutil
rune, table, d, work = sys.argv[1:]
os.makedirs(work, exist_ok=True)
bases = {'': ('base0', '.machine.rune'), 'nested': ('nest0.machine.rune', '.machine.rune'), 'data': ('data0.machine.rune', '.machine.rune'), 'composition': ('comp0.composition.rune', '.composition.rune')}
entries = re.findall(r'\(entry (edit[a-z-]*) (?:guidance|hazard) "(.*?)"\)', open(table).read(), re.S)
bad = 0
ran = 0
for name, text in entries:
    for m in re.finditer(r'Example(?: \((data|composition|nested)\))?(, refused)?: rune scribe (.*?) in FILE', text):
        base, suffix = bases[m.group(1) or '']
        refused = bool(m.group(2))
        words = shlex.split(m.group(3))
        f = os.path.join(work, f'{name}-{ran}{suffix}')
        if words[:1] != ['new']:
            shutil.copy(os.path.join(d, base), f)
        before = open(f).read() if os.path.exists(f) else None
        r = subprocess.run([rune, 'scribe', *words, 'in', f], capture_output=True, text=True)
        ran += 1
        if refused:
            if r.returncode != 2 or (open(f).read() if os.path.exists(f) else None) != before:
                print(f'  {name}: the example should be refused and leave the file alone: {r.returncode} {r.stderr[:200]}'); bad += 1
        elif r.returncode != 0:
            print(f'  {name}: the example is refused: {r.stderr[:300]}'); bad += 1
        elif subprocess.run([rune, 'scribe', '--check', f], capture_output=True).returncode != 0:
            print(f'  {name}: the example does not leave a canonical file'); bad += 1
if ran < 20:
    print(f'  only {ran} examples in the edit entries'); bad += 1
sys.exit(1 if bad else 0)
PY
  cd "$tmp"
  return $bad
}

if [ "${1:-}" != "--suite" ] && [ "${1:-}" != "--mutant" ]; then
  ( set +e; checks ) || { echo "FAIL scribe-edit-v1" >&2; exit 1; }
  [ "${CHECKS_ONLY:-0}" = 1 ] && { echo "PASS scribe-edit-v1 (checks only)"; exit 0; }
fi

suite() { ( set +e; checks ) >/dev/null 2>&1 && return 0; return 1; }
. "$here/mutant_lib.sh"; mut_targets="./frontdoor/rune.exe ./scry.exe"; modrel=src/ocaml/frontdoor/scribe_edit.ml; mutant_init "$@"
mutant "a state may be added twice" 'if exists kind n then refuse "add %s: a %s called %s is already there" kind kind n;' 'ignore (exists kind n);'
mutant "remove edge removes the ambiguous pair" '| many -> refuse "remove edge: %d edges run from %s to %s; say which with containing FORM" (List.length many) a b)' '| many -> rebuild (List.filter (fun c -> not (List.memq c many)) children))'
mutant "rename misses the target of an edge" 'Form [ Token (("from" | "to") as k); t ] -> Form [ Token k; swap t ]' 'Form [ Token ("from" as k); t ] -> Form [ Token k; swap t ]'
mutant "rename misses the initial state" '| Form (Token "initial" :: t :: rest) -> Form (Token "initial" :: swap t :: rest)' '| Form (Token "initial" :: t :: rest) -> Form (Token "initial" :: t :: rest)'
mutant "set initial adds a second initial" 'if List.exists (fun c -> head_name c = Some head) children then begin' 'if false then begin'
mutant "because sets the intent only" '| Some text, ("intent" | "outcomes") -> Some (Form [ Token key; Token (quote text) ])' '| Some text, "intent" -> Some (Form [ Token key; Token (quote text) ])'
mutant "a child takes no keys from the rosetta of its machine" 'let base = rosetta_of children in' 'let base = None in'
mutant "emitting is dropped from an edge" '| Emitting s -> Some (Form [ Token "emit"; Token s ])' '| Emitting _ -> None'
mutant "a name may hold a space" 'let valid_atom s =
  s <> "" &&' 'let valid_atom s =
  true ||'
mutant "a batch is cut at nothing" '| "then" :: rest -> cut (List.rev current :: acc) [] rest' '| "then" :: rest -> cut acc current rest'
mutant "a refused edit is written anyway" 'with Stop r -> scribe_edit_refuse file ("the result is not admitted by scry, so nothing was written:\n" ^ String.trim r.stderr_bytes));' 'with Stop _ -> ());' 1 src/ocaml/frontdoor/composition_core.ml
mutant "--dry writes" 'if dry then { status = 0; stdout_bytes = text; stderr_bytes = "" }' 'if dry && false then { status = 0; stdout_bytes = text; stderr_bytes = "" }' 1 src/ocaml/frontdoor/composition_core.ml
mutant "an example of the chapter names a state that is not there" 'rune scribe remove edge from b to c then remove state c in FILE' 'rune scribe remove edge from b to c then remove state zz in FILE' 1 src/ocaml/teaching/rune-oracle-authoring-v1.grounding.rune
mutant "after places a form before its target" '| After t -> at (index_of t children + 1)' '| After t -> at (index_of t children)'
mutant "first places a form before the rosetta" 'Some (i, _) -> i + 1 | None -> 0 in' 'Some (i, _) -> i | None -> 0 in'
mutant "a composition output is not kept last" '| "composition", [ (i, _) ], h when h <> Some "output" -> at i' '| "composition", [ (i, _) ], h when h <> Some "output" && false -> at i'
mutant "setting swaps its component and its value" '| Setting (c, v) -> Some (Form [ Token "next"; Token c; v ])' '| Setting (c, v) -> Some (Form [ Token "next"; v; Token c ])'
mutant "on end is dropped from an edge" '| On_end -> Some (Form [ Token "on-end" ])' '| On_end -> None'
mutant "a run is made as a product" 'Form [ Token "let"; Token name; Form (Token kind :: Token stage :: List.filter_map part cs) ]' 'Form [ Token "let"; Token name; Form (Token (if kind = "run" then "product" else "run") :: Token stage :: List.filter_map part cs) ]'
mutant "a sentence within a machine is lost" 'Form (Token root :: Token name :: List.mapi (fun j c -> if j = i then nested else c) children)' 'Form (Token root :: Token name :: List.mapi (fun j c -> if j = i then (ignore nested; c) else c) children)'
mutant "an explicit rosetta is kept and another is made first" '(if explicit then [] else [ r ]) @ List.filter_map clause_form cs)' '(if explicit then [ r ] else [ r ]) @ List.filter_map clause_form cs)'
run_mutants
[ "$failures" = 0 ] || { echo "FAIL scribe-edit-v1: $failures failure(s)" >&2; exit 1; }
echo "PASS scribe-edit-v1: 30 machines built from nothing equal the machines written directly, sentences change what they say, a refused edit changes nothing, 21 mutants caught"
