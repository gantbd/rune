#!/bin/sh
# Every role reachable from the canonical fold must provide the complete
# layered SME contract. The fold table is the denominator; hand-maintained role
# lists would let a newly routed legacy role bypass this gate.
set -u

HERE="$(cd "$(dirname "$0")" && pwd)"
ROOT="$(cd "$HERE/../../.." && pwd)"
SCRY="${SCRY:-$ROOT/bin/scry}"
TRIGGERS="${TRIGGERS:-$ROOT/sme/triggers.fold.rune}"
PASS=0
FAIL=0

roles="$({
  awk '/^  \(rule / {
    for (i = 3; i <= NF; i++) {
      gsub(/[()]/, "", $i)
      if ($i != "") print $i
    }
  }' "$TRIGGERS"
} | sort -u)"

for role in $roles; do
  file="$ROOT/sme/$role.grounding.rune"

  if [ ! -f "$file" ]; then
    FAIL=$((FAIL + 1))
    printf 'FAIL routed role %s has no grounding file\n' "$role"
    continue
  fi

  if ! "$SCRY" "$file" >/dev/null 2>&1; then
    FAIL=$((FAIL + 1))
    printf 'FAIL routed role %s does not pass scry\n' "$role"
    continue
  fi

  missing=""
  for depth in ambient activated reference; do
    count="$(grep -c "^  (surface $depth" "$file" || true)"
    if [ "$count" -ne 1 ]; then
      missing="$missing $depth=$count"
    fi
  done

  anonymous_ambient="$({
    awk '
      /^  \(surface ambient/ { ambient = 1; next }
      ambient && /^  \(surface / { ambient = 0 }
      ambient && /^    \(entry (guidance|question|hazard|probe|reference) / { count++ }
      END { print count + 0 }
    ' "$file"
  })"

  if [ -n "$missing" ]; then
    FAIL=$((FAIL + 1))
    printf 'FAIL routed role %s surface coverage:%s\n' "$role" "$missing"
  elif [ "$anonymous_ambient" -ne 0 ]; then
    FAIL=$((FAIL + 1))
    printf 'FAIL routed role %s ambient surface lacks stable entry ids\n' "$role"
  else
    PASS=$((PASS + 1))
  fi
done

printf 'routed-sme-surface-coverage: %s complete roles, %s failures\n' "$PASS" "$FAIL"
[ "$FAIL" -eq 0 ]
