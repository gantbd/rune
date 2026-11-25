#!/usr/bin/env ruby
# Compares candidate outputs with the independently sealed P1 fixture packet.

require "json"
require "open3"

root = ENV.fetch("RUNE_ROOT", File.expand_path("../../..", __dir__))
fixtures = File.join(__dir__, "fixtures/finite-input-p1")
executable = ENV.fetch("FINITE_INPUT_P1", File.join(root, "src/ocaml/_build/default/p1/finite_input_p1.exe"))
law = ENV.fetch("FINITE_INPUT_LAW", File.join(root, "req/finite-input-design-v1.md"))
ir_root = ENV.fetch("P0_IR_ROOT", File.join(__dir__, "fixtures/finite-input-p0/expected"))
irs = {
  "code" => "rune-finite-input-code-v1.semantic-ir.sexp",
  "advanced" => "rune-finite-input-advanced-test.semantic-ir.sexp",
  "resultOracle" => "rune-finite-input-result-oracle-test.semantic-ir.sexp",
  "overlap" => "rune-finite-input-overlap-mutant.semantic-ir.sexp"
}.transform_values { |name| File.join(ir_root, name) }

def invoke(executable, mode, law, requests, ir = nil)
  arguments = [executable, mode, "--stage0-law", law]
  arguments += ["--ir", ir] if ir
  stdout, stderr, status = Open3.capture3(*arguments, stdin_data: JSON.generate(requests))
  abort "#{mode} failed: #{stderr}" unless status.success?
  JSON.parse(stdout)
end

failures = []
decoder = JSON.parse(File.binread(File.join(fixtures, "decoder-cases.json"))).fetch("cases")
actual = invoke(executable, "decode", law,
                decoder.map { |row| row.slice("width", "bound", "inputBytesHex") })
decoder.zip(actual).each do |row, observed|
  failures << [row["id"], row["expected"], observed] unless row["expected"] == observed
end

steps = JSON.parse(File.binread(File.join(fixtures, "step-cases.json"))).fetch("cases")
steps.group_by { |row| row["machine"] }.each do |machine, rows|
  actual = invoke(executable, "step", law,
                  rows.map { |row| row.slice("snapshot", "event") }, irs.fetch(machine))
  rows.zip(actual).each do |row, observed|
    failures << [row["id"], row["expected"], observed] unless row["expected"] == observed
  end
end

runs = JSON.parse(File.binread(File.join(fixtures, "runword-cases.json"))).fetch("cases")
runs.group_by { |row| row["machine"] }.each do |machine, rows|
  actual = invoke(executable, "run-word", law,
                  rows.map { |row| row.slice("inputBytesHex", "initialBudget") }, irs.fetch(machine))
  rows.zip(actual).each do |row, observed|
    failures << [row["id"], row["expected"], observed] unless row["expected"] == observed
  end
end

{
  "hostile-result-codec.json" => "decode-result-class",
  "hostile-phase-codec.json" => "decode-phase"
}.each do |filename, mode|
  rows = JSON.parse(File.binread(File.join(fixtures, filename))).fetch("cases")
  actual = invoke(executable, mode, law, rows.map { |row| row.slice("bytesHex") })
  rows.zip(actual).each do |row, observed|
    expected = row.fetch("referenceDecoded")
    failures << [row["id"], expected, observed] unless expected == observed
  end
end

unless failures.empty?
  warn "FAIL #{failures.length}"
  failures.first(20).each do |id, expected, observed|
    warn "#{id}\n expected=#{expected}\n observed=#{observed}"
  end
  exit 1
end

total = decoder.length + steps.length + runs.length + 26 + 19
puts "PASS #{total} independent P1 expectation rows"
