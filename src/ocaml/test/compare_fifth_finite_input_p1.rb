#!/usr/bin/env ruby
# Independent P1 fifth-source expectations. The frozen packet, not the candidate,
# supplies every word, mutation, cost, trace, and refusal expectation.

require "json"
require "open3"

root = ENV.fetch("RUNE_ROOT", File.expand_path("../../..", __dir__))
candidate = ENV.fetch("FINITE_INPUT_P1", File.join(root, "src/ocaml/_build/default/p1/finite_input_p1.exe"))
law = ENV.fetch("FINITE_INPUT_LAW", File.join(root, "req/finite-input-design-v1.md"))
freeze = File.join(__dir__, "fixtures/finite-input-p2p7-freeze")
ir = File.join(__dir__, "fixtures/finite-input-p0/expected/rune-p2p7-smith-custody-test-v1.semantic-ir.sexp")
ledger = JSON.parse(File.binread(File.join(freeze, "FREEZE.json")))
expected_success = JSON.parse(File.binread(File.join(freeze, "p1/expected-success.json")))
expected_refusals = JSON.parse(File.binread(File.join(freeze, "p1/refusal-cases.json"))).to_h { |row| [row.fetch("id"), row] }

def invoke(candidate, mode, law, ir, request)
  stdout, stderr, status = Open3.capture3(
    candidate, mode, "--stage0-law", law, "--ir", ir,
    stdin_data: JSON.generate(request)
  )
  abort "#{mode} candidate failed before producing a semantic result: #{stderr}" unless status.success?
  JSON.parse(stdout)
end

def stream_chunks(wire)
  abort "fixture stream is too short" if wire.bytesize < 5 || wire.getbyte(0) != 8
  count = wire.byteslice(1, 4).unpack1("V")
  cursor = 5
  chunks = Array.new(count) do
    abort "truncated fixture stream" if cursor + 5 > wire.bytesize
    abort "invalid fixture symbol tag" unless wire.getbyte(cursor) == 6
    length = wire.byteslice(cursor + 1, 4).unpack1("V")
    cursor += 5
    abort "truncated fixture symbol" if cursor + length > wire.bytesize
    wire.byteslice(cursor, length).tap { cursor += length }
  end
  abort "trailing fixture stream bytes" unless cursor == wire.bytesize
  chunks
end

def stream_wire(chunks)
  "\x08".b + [chunks.length].pack("V") +
    chunks.map { |chunk| "\x06".b + [chunk.bytesize].pack("V") + chunk }.join
end

def run_request(wire, budget)
  { "inputBytesHex" => wire.unpack1("H*"), "initialBudget" => budget }
end

def success_projection(expected)
  expected.reject { |key, _| %w[schema initialBudget stream].include?(key) }
end

def assert_equal(id, expected, actual)
  return if expected == actual
  warn "FAIL #{id}\nexpected=#{expected.inspect}\nactual=#{actual.inspect}"
  exit 1
end

def expected_run_refusal(row, canonical_trace)
  trace = canonical_trace.first(row.fetch("expectedPrefixLength")).map(&:dup)
  budget_delta = row.fetch("expectedPrefixBudgetDelta")
  trace.each { |step| step["remainingBudget"] -= budget_delta }
  terminal = row.fetch("expectedTerminalStep")
  trace << terminal unless terminal.nil?
  row.fetch("expectedTopLevel").merge("trace" => trace)
end

success_wire = File.binread(File.join(freeze, expected_success.fetch("stream")))
budget = expected_success.fetch("initialBudget")
success_request = run_request(success_wire, budget)
expected_success_result = success_projection(expected_success)

# Canonical success: one independently frozen byte-complete expectation.
assert_equal("canonical-success", expected_success_result,
             invoke(candidate, "run-word", law, ir, success_request))

# Ten independently frozen evidence mutants, each followed by canonical
# restoration. No expected/pass bit is present in candidate input.
ledger.fetch("mutations").each do |row|
  result = invoke(candidate, "run-word", law, ir,
                  run_request(File.binread(File.join(freeze, row.fetch("stream"))), budget))
  assert_equal("mutant.#{row.fetch("id")}",
               expected_run_refusal(row, expected_success.fetch("trace")), result)
  assert_equal("restore.#{row.fetch("id")}", expected_success_result,
               invoke(candidate, "run-word", law, ir, success_request))
end

chunks = stream_chunks(success_wire)

# Six refusal boundaries from the frozen ledger.
wrong_first = chunks.map(&:dup)
wrong_first[0].setbyte(0, wrong_first[0].getbyte(0) ^ 1)
row = expected_refusals.fetch("wrong-first-symbol")
assert_equal("wrong-first-symbol", expected_run_refusal(row, expected_success.fetch("trace")),
             invoke(candidate, "run-word", law, ir, run_request(stream_wire(wrong_first), budget)))

row = expected_refusals.fetch("premature-end-after-prefix")
assert_equal("premature-end-after-prefix", expected_run_refusal(row, expected_success.fetch("trace")),
             invoke(candidate, "run-word", law, ir,
                    run_request(stream_wire(chunks[0, chunks.length - 1]), budget)))

n_plus_one = stream_wire(chunks + ["".b])
row = expected_refusals.fetch("n-plus-one-stream")
assert_equal("n-plus-one-stream", expected_run_refusal(row, expected_success.fetch("trace")),
             invoke(candidate, "run-word", law, ir, run_request(n_plus_one, budget)))

row = expected_refusals.fetch("budget-success-minus-one")
assert_equal("budget-success-minus-one", expected_run_refusal(row, expected_success.fetch("trace")),
             invoke(candidate, "run-word", law, ir, run_request(success_wire, budget - 1)))

step_snapshot = {
  "state" => "q0", "phase" => "Running", "refusal" => nil, "cursor" => 0,
  "streamHex" => (chunks + ["".b]).map { |chunk| chunk.unpack1("H*") },
  "outputs" => [], "cost" => 0, "budget" => budget
}
step_event = {
  "kind" => "OnSymbol", "type" => ledger.fetch("symbolType"),
  "payloadHex" => chunks.fetch(0).unpack1("H*")
}
step_result = invoke(candidate, "step", law, ir, { "snapshot" => step_snapshot, "event" => step_event })
assert_equal("standalone-refused-n-plus-one",
             expected_refusals.fetch("standalone-refused-n-plus-one").fetch("expectedStep"), step_result)

absorbing_snapshot = step_snapshot.merge(
  "phase" => "Refused", "refusal" => "NoTransition", "streamHex" => [chunks.fetch(0).unpack1("H*")]
)
absorbing_result = invoke(candidate, "step", law, ir, { "snapshot" => absorbing_snapshot, "event" => step_event })
assert_equal("absorbing-valid-refusal",
             expected_refusals.fetch("absorbing-valid-refusal").fetch("expectedStep"), absorbing_result)

# Independent clean rerun after every mutation/refusal boundary.
assert_equal("clean-rerun", expected_success_result,
             invoke(candidate, "run-word", law, ir, success_request))

denominators = ledger.fetch("denominators")
actual_total = 1 + ledger.fetch("mutations").length + expected_refusals.length +
               ledger.fetch("mutations").length + 1
assert_equal("denominator.total", denominators.fetch("totalExecutableExpectations"), actual_total)
puts "PASS #{actual_total} fifth-source P1 executable expectations"
