#!/bin/sh
set -eu

here=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
root=${RUNE_ROOT:-$(CDPATH= cd -- "$here/../../.." && pwd)}
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT HUP INT TERM
production="$root/src/ocaml/frontdoor/composition_core.ml"
baseline=$(shasum -a 256 "$production" | awk '{print $1}')

run_mutant() {
  label=$1
  expression=$2
  case_root="$tmp/$label"
  mkdir "$case_root"
  git -C "$root" archive HEAD | tar -x -C "$case_root"
  candidate="$case_root/src/ocaml/frontdoor/composition_core.ml"
  before=$(shasum -a 256 "$candidate" | awk '{print $1}')
  perl -0pi -e "$expression" "$candidate"
  after=$(shasum -a 256 "$candidate" | awk '{print $1}')
  test "$before" != "$after"
  set +e
  RUNE_ROOT="$case_root" sh \
    "$case_root/src/ocaml/test/run_composition_facade_v1_tests.sh" \
    >"$tmp/$label.out" 2>"$tmp/$label.err"
  mutant_status=$?
  set -e
  if [ "$mutant_status" -eq 0 ]; then
    echo "SURVIVED composition mutant: $label" >&2
    exit 1
  fi
  test "$(shasum -a 256 "$production" | awk '{print $1}')" = "$baseline"
  printf 'KILLED %s\n' "$label"
}

run_mutant suffix-content-sniff \
  's/else None/else Some Source/'
run_mutant profile-inference \
  's/\| \(Source \| Typed_ir\), _, _ ->\n        error "engrave" "InvocationMalformed" "provide-profile-and-entry"/| (Source | Typed_ir), _, _ -> `Bound ("byte-chunk-materialize-v4", "literal_one")/'
run_mutant overwrite-conflict \
  's/error phase "OutputConflict" "destination-differs"/()/'
run_mutant bypass-object-inspection \
  's/match Weave_core\.inspect_object bytes with/match Ok ("literal_one", "") with/'
run_mutant duplicate-scry-phase \
  's/ignore \(scry_to_path ~scry_path ~form:Default_output input path\);/ignore (scry_to_path ~scry_path ~form:Default_output input path); ignore (scry_to_path ~scry_path ~form:Default_output input path);/'
run_mutant checkpoint-deletion \
  's/  stop\n    ~stderr_bytes:/  (match kind with Source -> Sys.remove (derive_object (derive_ir input)) | Typed_ir -> Sys.remove (derive_object input) | Neutral_object -> ());\n  stop\n    ~stderr_bytes:/'
run_mutant premature-final-refusal \
  's/  let phase_receipt =\n/  let phase_receipt =\n    error "engrave" "MissingObjectEngraveImplementation" "unavailable";\n/'
run_mutant fake-final-success \
  's/let run_engrave ~scry_path arguments = render \(invoke \(fun \(\) -> run_engrave ~scry_path arguments\)\)/let run_engrave ~scry_path:_ _arguments = 0/'
run_mutant path-in-object-identity \
  's/let object_bytes = read "weave" ~maximum:Weave_core\.max_object scratch in/let object_bytes = read "weave" ~maximum:Weave_core.max_object scratch ^ destination in/'

test "$(shasum -a 256 "$production" | awk '{print $1}')" = "$baseline"
sh "$root/src/ocaml/test/run_composition_facade_v1_tests.sh" >/dev/null
test "$(shasum -a 256 "$production" | awk '{print $1}')" = "$baseline"
echo 'PASS composition facade high-value mutants killed and exact source restored'
