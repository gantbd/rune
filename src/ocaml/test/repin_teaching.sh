#!/bin/sh
# Writes the pins of the teaching tables and of the authoring chapter into oracle_core.ml after a table has changed (the Oracle refuses a table whose sha256 is not the pin).
set -eu
here=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
root=${RUNE_ROOT:-$(CDPATH= cd -- "$here/../../.." && pwd)}
python3 - "$root" <<'PY'
import sys, re, hashlib, os
root = sys.argv[1]
t = os.path.join(root, 'src/ocaml/teaching')
core = os.path.join(root, 'src/ocaml/frontdoor/oracle_core.ml')
s = open(core).read()
def dig(f): return hashlib.sha256(open(os.path.join(t, f), 'rb').read()).hexdigest()
def table_file(n): return 'rune-refusal-teaching-machine-data-v1.grounding.rune' if n == 'machine-data' else f'rune-refusal-teaching-{n}-v1.grounding.rune'
for n in re.findall(r'\("([a-z-]+)", "[0-9a-f]{64}"\)', s):
    s = re.sub(r'\("%s", "[0-9a-f]{64}"\)' % n, '("%s", "%s")' % (n, dig(table_file(n))), s)
s = re.sub(r'let observing_table_digest = "[0-9a-f]{64}"', 'let observing_table_digest = "%s"' % dig('rune-oracle-observing-v1.grounding.rune'), s)
s = re.sub(r'let authoring_table_digest = "[0-9a-f]{64}"', 'let authoring_table_digest = "%s"' % dig('rune-oracle-authoring-v1.grounding.rune'), s)
open(core, 'w').write(s)
PY
