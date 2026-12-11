#!/bin/sh
# The FSM design of machine-data-v1 (req/machine-data-fsm-design.md): three more Runes, each
# confirmed by Scry, built by Weave, engraved, and checked mechanically against the design rules.
#   - RuneScryExpansionV1, RuneRefinementCheckV1 and RuneEngraveMachineDataV1 and RuneBootstrapV1 are refinement BODIES: acyclic, ranked by the
#     authored state order, with exactly their declared terminal states as exits, each walked end
#     to end and held at every state;
#   - RuneInstanceLifecycleV1 is a DAEMON: it cycles across attempts and across park and resume,
#     and must not pass as a body; its image is walked through a park, a resume, an advance, a
#     refusal, and a transcript fault.
# The checks read the typed IR through tools independent of Weave (machine_walk.py).
set -eu
export PYTHONDONTWRITEBYTECODE=1

here=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
root=${RUNE_ROOT:-$(CDPATH= cd -- "$here/../../.." && pwd)}
ocaml="$root/src/ocaml"
rune="$ocaml/_build/default/frontdoor/rune.exe"
target=aarch64-apple-darwin-machine-kernel-v1
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT HUP INT TERM
if [ "$(uname -s)-$(uname -m)" != Darwin-arm64 ]; then echo 'SKIP machine-data-v1 FSMs: needs arm64 macOS'; exit 0; fi
(cd "$ocaml" && opam exec -- dune build ./frontdoor/rune.exe)

failures=0
fail() { echo "  FAIL $1" >&2; failures=$((failures + 1)); }

build() { # BASE MACHINE
  d="$tmp/$1"; mkdir "$d"; cp "$root/fsm/$1.machine.rune" "$d/"
  "$rune" scry "$d/$1.machine.rune" >"$d/scry.log" 2>&1 || { fail "$1: Scry refused: $(head -c 200 "$d/scry.log")"; return 1; }
  "$rune" weave --profile machine-kernel-v1 --entry "$2" "$d/$1.machine.rune.ir" >"$d/weave.log" 2>&1 || { fail "$1: Weave refused"; return 1; }
  "$rune" engrave --target $target "$d/$1.machine.rune.obj" -o "$d/image" >"$d/engrave.log" 2>&1 || { fail "$1: Engrave refused"; return 1; }
}

py() { PYTHONPATH="$here" python3 - "$@"; }

body() { # BASE MACHINE EXITS...
  base=$1 name=$2; shift 2; exits="$*"
  build "$base" "$name" || return 0
  d="$tmp/$base"
  py "$d/image" "$d/$base.machine.rune.ir" "$base" $exits <<'PY' || failures=$((failures + 1))
import sys, machine_walk as m
image, ir, base, *exits = sys.argv[1:]
states, edges = m.parse_ir(ir)
m.check_body(states, edges, exits)
assert not m.has_cycle(states, edges)
final = [e for e in exits if e != 'held'][0]
forward = [b for a, b in edges if a == states[0] or True]
# the forward path: follow the first non-held edge from each state
path, s = [], states[0]
while s != final:
    nxt = [b for a, b in edges if a == s and b != 'held'][0]
    path.append(nxt); s = nxt
assert m.walk(image, states, edges, path) == [states[0]] + path
# every state can be held with the first refusal
for i, st in enumerate(states):
    if st in exits: continue
    prefix, s = [], states[0]
    while s != st:
        nxt = [b for a, b in edges if a == s and b != 'held'][0]
        prefix.append(nxt); s = nxt
    assert m.walk(image, states, edges, prefix + ['held'])[-1] == 'held', f'{st} did not hold'
print(f'  {base}: acyclic and ranked, exits {sorted(exits)}, forward path {len(path)} edges, {len(states) - len(exits)} states each hold')
PY
}

body rune-scry-expansion-v1 RuneScryExpansionV1 ir-published held
body rune-refinement-check-v1 RuneRefinementCheckV1 refinement-sealed held
body rune-engrave-machine-data-v1 RuneEngraveMachineDataV1 image-settled held
body rune-bootstrap-v1 RuneBootstrapV1 toolchain-self-hosted held
body rune-sexp-read-v1 RuneSexpReadV1 tree-published held
body rune-sha256-v1 RuneSha256V1 digest-emitted held
body rune-sha256-compress-v1 RuneSha256CompressV1 hash-folded held
body rune-scry-phase-v1 RuneScryPhaseV1 ir-sealed held
body rune-weave-phase-v1 RuneWeavePhaseV1 output-published held
body rune-engrave-phase-v1 RuneEngravePhaseV1 image-published held
body rune-engrave-target-layers-v1 RuneEngraveTargetLayersV1 image-published held
body rune-scry-limits-v3 RuneScryLimitsV3 limits-sealed held
body rune-scry-data-forms-v1 RuneScryDataFormsV1 data-ir-sealed held
body rune-product-step-v1 RuneProductStepV1 attempt-settled held
body rune-atom-native-lowering-v1 RuneAtomNativeLoweringV1 handed-to-equivalence held
body rune-weave-atom-resolution-v1 RuneWeaveAtomResolutionV1 resolution-sealed held
body rune-atom-equivalence-v1 RuneAtomEquivalenceV1 receipt-recorded held
body rune-product-denotation-v1 RuneProductDenotationV1 equivalence-sealed held
body rune-data-run-bound-v1 RuneDataRunBoundV1 run-bound-sealed held
body rune-data-indexed-storage-v1 RuneDataIndexedStorageV1 storage-settled held
body rune-data-stream-v1 RuneDataStreamV1 stream-settled held
body rune-data-word-atoms-v1 RuneDataWordAtomsV1 words-settled held
body rune-engrave-atoms-v1 RuneEngraveAtomsV1 atoms-engraved held
body rune-data-emit-v1 RuneDataEmitV1 emit-settled held
body rune-engrave-data-emit-v1 RuneEngraveDataEmitV1 image-settled held
body rune-engrave-data-stream-v1 RuneEngraveDataStreamV1 stream-settled held
body rune-flat-print-v1 RuneFlatPrintV1 flat-settled held
body rune-layout-width-v1 RuneLayoutWidthV1 layout-settled held
body rune-data-byte-output-v1 RuneDataByteOutputV1 byte-output-settled held
body rune-sha256-framing-v1 RuneSha256FramingV1 framing-settled held
body rune-engrave-container-layout-v1 RuneEngraveContainerLayoutV1 layout-settled held
body rune-engrave-container-body-v1 RuneEngraveContainerBodyV1 body-settled held
body rune-engrave-container-sig-v1 RuneEngraveContainerSigV1 file-settled held
body rune-engrave-container-tag-v1 RuneEngraveContainerTagV1 tags-settled held
body rune-engrave-container-frame-v1 RuneEngraveContainerFrameV1 frame-settled held
body rune-machine-product-v1 RuneMachineProductV1 product-settled held
body rune-weave-machine-compose-v1 RuneWeaveMachineComposeV1 composition-woven held
body rune-engrave-machine-compose-v1 RuneEngraveMachineComposeV1 composition-engraved held
body rune-engrave-machine-data-fixed-v1 RuneEngraveMachineDataFixedV1 stage-engraved held
body rune-engrave-fixed-geometry-v1 RuneEngraveFixedGeometryV1 record-sealed held
body rune-engrave-table-stream-v1 RuneEngraveTableStreamV1 table-sealed held
body rune-scry-data-admission-v1 RuneScryDataAdmissionV1 admission-sealed held
body rune-data-admission-shared-v1 RuneDataAdmissionSharedV1 admission-sealed held
body rune-scry-refusal-teaching-v1 RuneScryRefusalTeachingV1 line-sealed held
body rune-oracle-topic-v1 RuneOracleTopicV1 receipt-sealed held
body rune-engrave-container-v1 RuneEngraveContainerV1 container-settled held

# the daemon
base=rune-instance-lifecycle-v1
if build $base RuneInstanceLifecycleV1; then
  d="$tmp/$base"
  py "$d/image" "$d/$base.machine.rune.ir" <<'PY' || failures=$((failures + 1))
import sys, machine_walk as m
image, ir = sys.argv[1:]
states, edges = m.parse_ir(ir)
assert m.has_cycle(states, edges), 'the instance lifecycle must cycle across attempts (it is a daemon, not a body)'
start = ['object-inspected', 'instance-ready', 'attempt-open']
# a park and resume, then an advance, then a refusal, each returning to a ready instance
trip = start + ['parked', 'attempt-open', 'attempt-advanced', 'instance-ready', 'attempt-open', 'attempt-refused', 'instance-ready']
assert m.walk(image, states, edges, trip)[-1] == 'instance-ready'
# a second park and resume inside one attempt, bounded by the exchange count
double = start + ['parked', 'attempt-open', 'parked', 'attempt-open', 'attempt-advanced', 'instance-ready']
assert m.walk(image, states, edges, double)[-1] == 'instance-ready'
# a transcript fault holds, from the open attempt
assert m.walk(image, states, edges, start + ['held'])[-1] == 'held'
# an object that cannot be inspected holds at once
assert m.walk(image, states, edges, ['held'])[-1] == 'held'
print(f'  {sys.argv[0] if False else "rune-instance-lifecycle-v1"}: cycles across attempts; park, resume, advance, refuse, and fault all walk')
PY
fi

# the eternal-oracle parity loop is a daemon too: it cycles across changes, and a broken parity is held
base=rune-oracle-parity-v1
if build $base RuneOracleParityV1; then
  d="$tmp/$base"
  py "$d/image" "$d/$base.machine.rune.ir" <<'PY' || failures=$((failures + 1))
import sys, machine_walk as m
image, ir = sys.argv[1:]
states, edges = m.parse_ir(ir)
assert m.has_cycle(states, edges), 'the parity loop must cycle across changes (a daemon)'
ok = ['change-detected', 'sides-bound', 'both-run', 'outputs-compared', 'oracle-checked', 'parity-recorded', 'parity-idle']
assert m.walk(image, states, edges, ok)[-1] == 'parity-idle'
# a disagreement holds, and only the human decision releases it back to idle
assert m.walk(image, states, edges, ['change-detected', 'sides-bound', 'both-run', 'held', 'parity-idle'])[-1] == 'parity-idle'
assert m.walk(image, states, edges, ['change-detected', 'sides-bound', 'both-run', 'outputs-compared', 'held'])[-1] == 'held'
# a blind oracle (an injected fault no longer caught) holds
assert m.walk(image, states, edges, ['change-detected', 'sides-bound', 'both-run', 'outputs-compared', 'oracle-checked', 'held'])[-1] == 'held'
print('  rune-oracle-parity-v1: cycles across changes; parity, disagreement, and a blind oracle each walk')
PY
fi

# the design rules can fail: an acyclic body made cyclic, or a daemon made acyclic, is refused
mkdir "$tmp/mutant"
py "$tmp/rune-scry-expansion-v1/rune-scry-expansion-v1.machine.rune.ir" <<'PY' || failures=$((failures + 1))
import sys, machine_walk as m
states, edges = m.parse_ir(sys.argv[1])
caught = 0
cyc = edges + [('expanded', 'forms-admitted')]
try: m.check_body(states, cyc, ['ir-published', 'held'])
except AssertionError: caught += 1
try: m.check_body(states, edges, ['ir-published'])
except AssertionError: caught += 1
try: m.check_body(states, [e for e in edges if e != ('expanded', 'names-checked')], ['ir-published', 'held'])
except AssertionError: caught += 1
assert caught == 3, 'the rank, exit and reachability checks must each refuse their mutant'
print('  caught: a back edge, an undeclared exit, and an unreachable exit are each refused')
PY

if [ "$failures" -ne 0 ]; then echo "FAIL machine-data-v1 FSMs: $failures failure(s)" >&2; exit 1; fi
echo 'PASS machine-data-v1 FSMs: bodies are acyclic, ranked and exit-exact; the instance daemon cycles and halts per attempt; all confirmed by Scry, built by Weave, engraved, and walked'
