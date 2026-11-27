#!/usr/bin/env ruby
# Independent P1 expectations for the replacement sixth source.
require "json"
require "open3"

root = ENV.fetch("RUNE_ROOT", File.expand_path("../../..", __dir__))
candidate = ENV.fetch("FINITE_INPUT_P1", File.join(root, "src/ocaml/_build/default/p1/finite_input_p1.exe"))
law = ENV.fetch("FINITE_INPUT_LAW", File.join(root, "req/finite-input-design-v1.md"))
freeze = File.join(__dir__, "fixtures/finite-input-p2p8-freeze")
ir = File.join(freeze, "p0/rune-p2p8-rftb-test-v1.semantic-ir.sexp")
success = JSON.parse(File.binread(File.join(freeze, "p1/expected-success.json")))
mutants = JSON.parse(File.binread(File.join(freeze, "p1/mutants.json")))
refusals = JSON.parse(File.binread(File.join(freeze, "p1/refusals.json")))
denominators = JSON.parse(File.binread(File.join(freeze, "p1/denominators.json")))

def invoke(candidate, law, ir, wire, budget)
  request = {"inputBytesHex"=>wire.unpack1("H*"),"initialBudget"=>budget}
  stdout, stderr, status = Open3.capture3(candidate, "run-word", "--stage0-law", law, "--ir", ir, stdin_data: JSON.generate(request))
  abort "candidate failed before semantic result: #{stderr}" unless status.success?
  JSON.parse(stdout)
end
def assert_equal(id, expected, actual)
  return if expected == actual
  abort "FAIL #{id}\nexpected=#{expected.inspect}\nactual=#{actual.inspect}"
end
def projection(success)
  success.reject { |key,_| %w[schema initialBudget stream].include?(key) }
end
def expected_refusal(row, canonical_trace, delta=0)
  trace = canonical_trace.first(row.fetch("expectedPrefixLength")).map(&:dup)
  trace.each { |step| step["remainingBudget"] -= delta }
  trace << row.fetch("expectedTerminalStep")
  row.fetch("expectedTopLevel").merge("trace"=>trace)
end

wire = File.binread(File.join(freeze, success.fetch("stream")))
budget = success.fetch("initialBudget")
expected_success = projection(success)
assert_equal("success", expected_success, invoke(candidate, law, ir, wire, budget))

mutants.each do |row|
  mutant_wire = File.binread(File.join(freeze, row.fetch("stream")))
  assert_equal("mutant.#{row.fetch('id')}", expected_refusal(row, success.fetch("trace")),
               invoke(candidate, law, ir, mutant_wire, budget))
  assert_equal("restore.#{row.fetch('id')}", expected_success, invoke(candidate, law, ir, wire, budget))
end

refusals.each do |row|
  delta = budget - row.fetch("budget")
  assert_equal("refusal.#{row.fetch('id')}", expected_refusal(row, success.fetch("trace"), delta),
               invoke(candidate, law, ir, [row.fetch("streamHex")].pack("H*"), row.fetch("budget")))
end
assert_equal("clean-rerun", expected_success, invoke(candidate, law, ir, wire, budget))
actual = 1 + mutants.length * 2 + refusals.length + 1
assert_equal("denominator", denominators.fetch("total"), actual)
puts "PASS #{actual} sixth-source P1 executable expectations"
