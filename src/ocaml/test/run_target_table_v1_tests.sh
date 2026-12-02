#!/bin/sh
# The target table (fsm/rune-target-table-v1.config.rune) is DATA. Scry confirms it as a config Rune;
# an independent checker (target_table_check.py) checks its referential integrity; and every injected
# mistake in it must be caught by Scry or by the checker, so the check can fail.
set -eu
export PYTHONDONTWRITEBYTECODE=1
here=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
root=${RUNE_ROOT:-$(CDPATH= cd -- "$here/../../.." && pwd)}
scry="$root/src/ocaml/_build/default/scry.exe"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT HUP INT TERM
(cd "$root/src/ocaml" && opam exec -- dune build ./scry.exe)
src="$root/fsm/rune-target-table-v1.config.rune"

cp "$src" "$tmp/c.config.rune"
"$scry" "$tmp/c.config.rune" >"$tmp/c.ir" 2>"$tmp/c.err" || { echo "FAIL Scry refused the target table: $(head -c 200 "$tmp/c.err")" >&2; exit 1; }
python3 "$here/target_table_check.py" "$src" >/dev/null || { echo "FAIL checker refused the target table" >&2; exit 1; }

mutant() { # name, python replace expr on text `s`
  python3 - "$src" "$tmp/m.config.rune" "$2" <<'PY'
import sys, re
def R(text, a, b):
    # layout-insensitive replace of the first occurrence: any run of whitespace in the anchor matches any run
    pat = r'\s+'.join(re.escape(t) for t in a.split())
    return re.sub(pat, lambda m: b, text, count=1)
s = open(sys.argv[1]).read(); o = s; exec(sys.argv[3]); assert s != o, 'mutation did not apply'; open(sys.argv[2], 'w').write(s)
PY
  if "$scry" "$tmp/m.config.rune" >"$tmp/m.ir" 2>/dev/null && python3 "$here/target_table_check.py" "$tmp/m.config.rune" >/dev/null 2>&1; then
    echo "FAIL mutant survived: $1" >&2; exit 1
  fi
  echo "caught: $1"
}
mutant "unknown isa"               's = R(s, "(isa a64) (container elf)", "(isa riscv) (container elf)")'
mutant "unknown container"         's = R(s, "(container pe) (abi", "(container coff) (abi")'
mutant "unknown abi"               's = R(s, "(abi linux-syscall) (signing none)\n      (readiness designed)\n      (profiles machine-kernel-v1)\n      (grounds-in))\n    (target x86-64-apple", "(abi bsd) (signing none)\n      (readiness designed)\n      (profiles machine-kernel-v1)\n      (grounds-in))\n    (target x86-64-apple")'
mutant "implemented without receipt" 's = R(s, "(grounds-in (receipt test-engrave-machine-kernel))", "(grounds-in)")'
mutant "designed cites a receipt"  's = R(s, "(readiness designed)\n      (profiles machine-kernel-v1)\n      (grounds-in))\n    (target x86-64-apple", "(readiness designed)\n      (profiles machine-kernel-v1)\n      (grounds-in (receipt test-engrave-machine-kernel)))\n    (target x86-64-apple")'
mutant "unregistered receipt"      's = R(s, "(receipt test-engrave-machine-kernel)", "(receipt test-nothing)")'
mutant "mach-o unsigned"           's = R(s, "(container mach-o) (abi darwin-libsystem) (signing ad-hoc-required)\n      (readiness designed)", "(container mach-o) (abi darwin-libsystem) (signing none)\n      (readiness designed)")'
mutant "elf signed"                's = R(s, "(abi linux-syscall) (signing none)\n      (readiness designed)\n      (profiles machine-kernel-v1)\n      (grounds-in))\n    (target x86-64-apple", "(abi linux-syscall) (signing ad-hoc-required)\n      (readiness designed)\n      (profiles machine-kernel-v1)\n      (grounds-in))\n    (target x86-64-apple")'
mutant "duplicate composition"     's = R(s, "(isa a64) (container elf) (abi linux-syscall)", "(isa x86-64) (container elf) (abi linux-syscall)")'
mutant "targets out of order"      'a="    (target aarch64-unknown-linux"; b="    (target x86-64-apple-darwin"; i=s.index(a); j=s.index(b); s = s[:i] + s[j:s.index("    (target x86-64-pc-windows")] + s[i:j] + s[s.index("    (target x86-64-pc-windows"):]'
mutant "first already implemented" 's = R(s, "(first x86-64-unknown-linux", "(first aarch64-apple-darwin")'
mutant "first not a target"        's = R(s, "(first x86-64-unknown-linux", "(first sparc-sun-solaris")'
mutant "no profile"                's = R(s, "(profiles machine-kernel-v1)\n      (grounds-in))\n    (target x86-64-pc", "(profiles)\n      (grounds-in))\n    (target x86-64-pc")'
echo "PASS target table v1: Scry confirms, checker passes, 13 mutants caught"
