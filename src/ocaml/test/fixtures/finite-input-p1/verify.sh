#!/bin/sh
set -eu

HERE=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
ROOT=${P1_ORACLE_FROZEN_ROOT:-/private/tmp/rune-finite-input-red}
FROZEN=1014deac2e5e60f390f6fb14479872e83d5e8b4e

test "$(git -C "$ROOT" rev-parse HEAD)" = "$FROZEN"
cd "$HERE"
ruby -c generate_oracle.rb >/dev/null
P1_ORACLE_FROZEN_ROOT="$ROOT" ruby generate_oracle.rb >/dev/null
/usr/bin/shasum -a 256 -c MANIFEST.sha256

ruby -rjson -e '
  inputs = JSON.parse(File.binread("INPUTS.json"))
  counts = inputs.fetch("counts")
  abort "wrong G0 denominator" unless JSON.parse(File.binread("runword-cases.json")).fetch("cases").count { |x| x.fetch("id").start_with?("g0-") } == 12
  abort "empty denominator" unless counts.values.all? { |n| n > 0 }
  puts JSON.generate(counts)
'
