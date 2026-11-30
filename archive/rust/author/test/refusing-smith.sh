#!/bin/sh
cat >/dev/null
if [ "${1:-}" = compatibility ]; then
  printf '%s\n' '{"version":1,"source":"-","actor":"fixture","target":"rust","status":"incomplete","preserved":[],"unsupported":["fixture-semantic"],"boundary":"fixture refusal"}'
  exit 0
fi
echo 'smith fixture: projection must not run after incomplete compatibility' >&2
exit 9
