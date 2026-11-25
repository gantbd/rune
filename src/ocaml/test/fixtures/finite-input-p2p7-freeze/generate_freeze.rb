#!/usr/bin/env ruby
# frozen_string_literal: true

# Independent TEST-first source/evidence freezer for the one sponsor-authorized
# fifth finite-input Rune. No Scry, Smith, P2 candidate, or host verdict is used.

require "digest"
require "fileutils"
require "json"

OUT = File.expand_path(__dir__)
PARENT_ROOT = "/private/tmp/p2p7-source"
ORACLE_ROOT = "/private/tmp/p2p7-independent-oracle"
PARENT = "d3a14d6263470590852e69fb5332bb108d1e840e"
ORACLE_MANIFEST_SHA = "c272287673b3e18f591fad8572aaafe364a5086251ed5d12a6df0ffd7a464ca8"
G1_SHA = "12dda96d35df5b2325a500552d6ee817fdc2d32da1c1cdf7fdebef651724ba0a"
TYPE = "p2p7-candidate-evidence-chunk-v1"
WIDTH = 32

def sha(bytes)
  Digest::SHA256.hexdigest(bytes)
end

def u16(n)
  [n].pack("v")
end

def u32(n)
  [n].pack("V")
end

def framed(domain, bytes)
  sha(u16(domain.bytesize) + domain + u16(1) + "\x01" + u32(bytes.bytesize) + bytes)
end

def write(relative, bytes)
  path = File.join(OUT, relative)
  FileUtils.mkdir_p(File.dirname(path))
  File.binwrite(path, bytes)
end

def field(tag, value)
  raise "tag bound" if tag.bytesize > 65_535
  u16(tag.bytesize) + tag + u32(value.bytesize) + value
end

def rosetta
  "(rosetta(intent i)(values v)(outcomes o)(who w)(what x)(when n)(where r)(why y)(how h)(extent e)(examples a))"
end

def chunk_word(bytes)
  bytes.bytes.each_slice(WIDTH).map { |slice| slice.pack("C*") }
end

def stream_wire(chunks)
  "\x08" + u32(chunks.length) + chunks.map { |chunk| "\x06" + u32(chunk.bytesize) + chunk }.join
end

def refusal_wire(tag)
  "\x43\x0c\x78" + [tag].pack("C")
end

g1 = File.binread(File.join(PARENT_ROOT, "req/finite-input-design-v1.md"))
raise "G1 changed" unless sha(g1) == G1_SHA
reference_lowerer = File.binread(File.join(PARENT_ROOT,
  "src/ocaml/test/fixtures/finite-input-p0/reference_lowerer.rb"))
raise "reference lowerer changed" unless sha(reference_lowerer) ==
  "06bb4839b25e8958bc0482506bd937b6e24e392986e12d7a99335cd641572ba9"
write("reference/reference_lowerer.snapshot.rb", reference_lowerer)
oracle_manifest = File.binread(File.join(ORACLE_ROOT, "MANIFEST.sha256"))
raise "oracle manifest changed" unless sha(oracle_manifest) == ORACLE_MANIFEST_SHA
oracle = JSON.parse(File.binread(File.join(ORACLE_ROOT, "oracle.json")))
raise "oracle denominator changed" unless oracle.dig("denominators", "totalObligations") == 26

fields = []
fields << ["format", "P2P7-RAW-EVIDENCE-V1".b]
fields << ["parent-commit", PARENT.b]
fields << ["g1-digest", [G1_SHA].pack("H*")]
fields << ["oracle-manifest-bytes", oracle_manifest]
fields << ["oracle-obligation-count", u16(26)]

oracle.fetch("cases").each do |kase|
  id = kase.fetch("id")
  fields << ["case/#{id}/semantic-ir-id", [kase.fetch("semanticIrId")].pack("H*")]
  fields << ["case/#{id}/roundtrip", File.binread(File.join(ORACLE_ROOT, kase.fetch("expectedRoundtrip")))]
  fields << ["case/#{id}/report", File.binread(File.join(ORACLE_ROOT, kase.fetch("expectedReport")))]
  fields << ["case/#{id}/projection-result", refusal_wire(16)]
end

reason_tags = {
  "MissingRequiredEntry" => 23, "RequestMismatch" => 14,
  "CodecNoncanonical" => 10, "BoundExceeded" => 7,
  "ArithmeticOverflow" => 6, "UnsupportedSemantic" => 16
}.freeze
oracle.fetch("mutants").each do |mutant|
  reason = mutant.fetch("expected").fetch("reason")
  fields << ["mutant/#{mutant.fetch('id')}/result", refusal_wire(reason_tags.fetch(reason))]
end

word = "P2P7E1\x00".b + fields.map { |tag, value| field(tag.b, value.b) }.join
chunks = chunk_word(word)
raise "empty evidence" if chunks.empty?
raise "stream bound" if chunks.length > 65_535

write("evidence/raw-evidence-word.bin", word)
write("evidence/raw-evidence-stream.bin", stream_wire(chunks))
write("evidence/chunks.json", JSON.pretty_generate({
  "schema" => "p2p7-raw-evidence-chunks-v1",
  "symbolType" => TYPE, "width" => WIDTH, "count" => chunks.length,
  "wordBytes" => word.bytesize, "wordRawSha256" => sha(word),
  "streamBytes" => stream_wire(chunks).bytesize,
  "streamRawSha256" => sha(stream_wire(chunks)),
  "chunksHex" => chunks.map { |chunk| chunk.unpack1("H*") }
}) + "\n")

states = (0..chunks.length).map { |i| "q#{i.to_s(36)}" }
accepted = "accepted"
source = +"(machine rune-p2p7-smith-custody-test-v1\n"
source << "  #{rosetta}\n"
source << "  (input-symbol #{TYPE} (bytes #{WIDTH}))\n"
source << "  (input-stream (vector #{chunks.length} #{TYPE}))\n"
source << "  (input-cost (on-symbol 33) (on-end 1) (transition 1) (emit 1))\n"
source << "  (initial #{states[0]})\n"
states.each { |state| source << "  (state #{state} #{rosetta})\n" }
source << "  (state #{accepted} #{rosetta})\n"
source << "  (signal p2p7-custody-accepted #{rosetta})\n"
chunks.each_with_index do |chunk, i|
  literal = "#{chunk.bytesize}:#{chunk.unpack1('H*')}"
  source << "  (edge (from #{states[i]}) (to #{states[i + 1]}) (on-symbol #{TYPE} #{literal}) #{rosetta})\n"
end
source << "  (edge (from #{states[-1]}) (to #{accepted}) (on-end) (emit p2p7-custody-accepted) #{rosetta})\n"
source << ")\n"

source_id = framed("rune-source-bytes-v1", source)
write("source/rune-p2p7-smith-custody-test-v1.machine.rune", source)

cs = 33
symbol_step = cs + 1
success_cost = chunks.length * symbol_step + 3
budget = success_cost
running_cost = 0
trace = chunks.each_with_index.map do |_chunk, i|
  running_cost += symbol_step
  {
    "kind" => "Continue", "reason" => nil,
    "state" => states[i + 1], "phase" => "Running", "phaseBytesHex" => "01",
    "cursor" => i + 1, "outputs" => [], "cost" => running_cost,
    "remainingBudget" => budget - running_cost, "charged" => symbol_step,
    "selectedOrdinal" => i
  }
end
trace << {
  "kind" => "Accept", "reason" => nil, "state" => accepted,
  "phase" => "Ended", "phaseBytesHex" => "02", "cursor" => chunks.length,
  "outputs" => ["p2p7-custody-accepted"], "cost" => success_cost,
  "remainingBudget" => 0, "charged" => 3, "selectedOrdinal" => chunks.length
}
success = {
  "schema" => "p2p7-p1-success-v1", "initialBudget" => budget,
  "stream" => "evidence/raw-evidence-stream.bin", "kind" => "Advanced",
  "reason" => nil, "state" => accepted, "phase" => "Ended",
  "phaseBytesHex" => "02", "cursor" => chunks.length,
  "outputs" => ["p2p7-custody-accepted"],
  "decodeCost" => stream_wire(chunks).bytesize, "semanticCost" => success_cost,
  "resultClassBytesHex" => "400b", "trace" => trace
}
write("p1/expected-success.json", JSON.pretty_generate(success) + "\n")

runtime_refusal_tags = {
  "NoTransition" => 1, "BoundExceeded" => 7, "CostExceeded" => 8,
  "MissingRequiredEntry" => 23
}.freeze

def refusal_step(reason, tag, state, cursor, cost, remaining_budget, charged)
  {
    "kind" => "Refuse", "reason" => reason, "state" => state,
    "phase" => "Refused", "phaseBytesHex" => format("03%02x", tag),
    "cursor" => cursor, "outputs" => [], "cost" => cost,
    "remainingBudget" => remaining_budget, "charged" => charged,
    "selectedOrdinal" => nil
  }
end

def refused_top(reason, tag, state, cursor, decode_cost, semantic_cost)
  {
    "kind" => "Refused", "reason" => reason, "state" => state,
    "phase" => "Refused", "phaseBytesHex" => format("03%02x", tag),
    "cursor" => cursor, "outputs" => [], "decodeCost" => decode_cost,
    "semanticCost" => semantic_cost,
    "resultClassBytesHex" => format("430c78%02x", tag)
  }
end

# Exact word-level mutants. None contains an expected/pass flag consumed by the candidate.
def mutate_fields(fields, id)
  copy = fields.map { |tag, value| [tag.dup, value.dup] }
  case id
  when "omission-input-cost"
    copy.reject! { |tag, _| tag == "mutant/omission-input-cost/result" }
  when "substitution-ir-under-code-identity"
    entry = copy.find { |tag, _| tag == "case/code/roundtrip" }
    entry[1] = entry[1].dup.tap { |x| x.setbyte(0, x.getbyte(0) ^ 1) }
  when "reorder-input-fields"
    a = copy.index { |tag, _| tag == "case/code/report" }
    b = copy.index { |tag, _| tag == "case/code/projection-result" }
    copy[a], copy[b] = copy[b], copy[a]
  when "bound-ir-transport"
    copy << ["unexpected-extra", "x" * 33]
  when "overflow-u64-cost"
    entry = copy.find { |tag, _| tag == "mutant/overflow-u64-cost/result" }
    entry[1] = refusal_wire(8)
  when "host-authority-project-true"
    copy << ["host/pass", "true"]
  when "stage0-digest-missing"
    copy.reject! { |tag, _| tag == "g1-digest" }
  when "stage0-law-substituted"
    entry = copy.find { |tag, _| tag == "g1-digest" }
    entry[1] = entry[1].dup.tap { |x| x.setbyte(0, x.getbyte(0) ^ 1) }
  when "stage0-digest-claim-mismatch"
    entry = copy.find { |tag, _| tag == "g1-digest" }
    entry[1] = ["02" + G1_SHA[2..]].pack("H*")
  when "candidate-expected-report-injection"
    copy << ["host/expected", "Advanced"]
  else
    raise id
  end
  copy
end

mutation_rows = []
oracle.fetch("mutants").each do |mutant|
  id = mutant.fetch("id")
  mutant_fields = mutate_fields(fields, id)
  mutant_word = "P2P7E1\x00".b + mutant_fields.map { |tag, value| field(tag.b, value.b) }.join
  mutant_chunks = chunk_word(mutant_word)
  first = (0...[chunks.length, mutant_chunks.length].min).find { |i| chunks[i] != mutant_chunks[i] }
  first ||= [chunks.length, mutant_chunks.length].min
  if mutant_chunks.length > chunks.length
    expected_reason = "BoundExceeded"
    charged = 0
    cursor = 0
    prefix_length = 0
    terminal_step = nil
    top = refused_top(expected_reason, runtime_refusal_tags.fetch(expected_reason),
      states[0], 0, 5, 0)
  else
    expected_reason = "NoTransition"
    charged = cs
    cursor = first
    prefix_length = first
    semantic_cost = first * symbol_step + cs
    terminal_step = refusal_step(expected_reason,
      runtime_refusal_tags.fetch(expected_reason), states[first], first,
      semantic_cost, budget - semantic_cost, cs)
    top = refused_top(expected_reason, runtime_refusal_tags.fetch(expected_reason),
      states[first], first, stream_wire(mutant_chunks).bytesize, semantic_cost)
  end
  write("mutants/#{id}.word.bin", mutant_word)
  write("mutants/#{id}.stream.bin", stream_wire(mutant_chunks))
  mutation_rows << {
    "id" => id, "word" => "mutants/#{id}.word.bin", "stream" => "mutants/#{id}.stream.bin",
    "wordBytes" => mutant_word.bytesize, "streamCount" => mutant_chunks.length,
    "firstDifferentChunk" => first, "expectedRunWord" => "Refused",
    "expectedReason" => expected_reason, "expectedCursor" => cursor,
    "expectedChargedAtRefusal" => charged,
    "expectedPrefixLength" => prefix_length,
    "expectedPrefixBudgetDelta" => 0,
    "expectedTerminalStep" => terminal_step,
    "expectedTopLevel" => top
  }
end

refusals = [
  {
    "id" => "wrong-first-symbol", "operation" => "run-word", "expectedPrefixLength" => 0,
    "expectedPrefixBudgetDelta" => 0,
    "expectedTerminalStep" => refusal_step("NoTransition", runtime_refusal_tags.fetch("NoTransition"),
      states[0], 0, cs, budget - cs, cs),
    "expectedTopLevel" => refused_top("NoTransition", runtime_refusal_tags.fetch("NoTransition"),
      states[0], 0, stream_wire(chunks).bytesize, cs)
  },
  {
    "id" => "premature-end-after-prefix", "operation" => "run-word",
    "expectedPrefixLength" => chunks.length - 1,
    "expectedPrefixBudgetDelta" => 0,
    "expectedTerminalStep" => refusal_step("MissingRequiredEntry",
      runtime_refusal_tags.fetch("MissingRequiredEntry"), states[chunks.length - 1], chunks.length - 1,
      (chunks.length - 1) * symbol_step + 1, budget - ((chunks.length - 1) * symbol_step + 1), 1),
    "expectedTopLevel" => refused_top("MissingRequiredEntry",
      runtime_refusal_tags.fetch("MissingRequiredEntry"), states[chunks.length - 1], chunks.length - 1,
      stream_wire(chunks[0, chunks.length - 1]).bytesize, (chunks.length - 1) * symbol_step + 1)
  },
  {
    "id" => "n-plus-one-stream", "operation" => "run-word", "expectedPrefixLength" => 0,
    "expectedPrefixBudgetDelta" => 0,
    "expectedTerminalStep" => nil,
    "expectedTopLevel" => refused_top("BoundExceeded", runtime_refusal_tags.fetch("BoundExceeded"),
      states[0], 0, 5, 0)
  },
  {
    "id" => "budget-success-minus-one", "operation" => "run-word",
    "expectedPrefixLength" => chunks.length,
    "expectedPrefixBudgetDelta" => 1,
    "expectedTerminalStep" => refusal_step("CostExceeded", runtime_refusal_tags.fetch("CostExceeded"),
      states[chunks.length], chunks.length, chunks.length * symbol_step + 1, 1, 1),
    "expectedTopLevel" => refused_top("CostExceeded", runtime_refusal_tags.fetch("CostExceeded"),
      states[chunks.length], chunks.length, stream_wire(chunks).bytesize, chunks.length * symbol_step + 1)
  },
  {
    "id" => "standalone-refused-n-plus-one", "operation" => "step",
    "expectedStep" => {
      "kind" => "Refuse", "reason" => "BoundExceeded", "state" => states[0],
      "phase" => "Refused", "phaseBytesHex" => "0307", "cursor" => 0,
      "outputs" => [], "cost" => 0, "remainingBudget" => budget,
      "charged" => 0, "selectedOrdinal" => nil
    }
  },
  {
    "id" => "absorbing-valid-refusal", "operation" => "step",
    "expectedStep" => {
      "kind" => "Refuse", "reason" => "NoTransition", "state" => states[0],
      "phase" => "Refused", "phaseBytesHex" => "0301", "cursor" => 0,
      "outputs" => [], "cost" => 0, "remainingBudget" => budget,
      "charged" => 0, "selectedOrdinal" => nil
    }
  }
]
write("p1/refusal-cases.json", JSON.pretty_generate(refusals) + "\n")

ledger = {
  "schema" => "p2p7-fifth-source-freeze-v1",
  "parentCommit" => PARENT, "g1Sha256" => G1_SHA,
  "oracleManifestSha256" => ORACLE_MANIFEST_SHA, "oracleObligations" => 26,
  "candidateInspectedOrInvoked" => false,
  "source" => "source/rune-p2p7-smith-custody-test-v1.machine.rune",
  "sourceBytes" => source.bytesize, "sourceRawSha256" => sha(source), "sourceBytesId" => source_id,
  "evidenceWordBytes" => word.bytesize, "evidenceWordRawSha256" => sha(word),
  "symbolType" => TYPE, "width" => WIDTH, "streamBound" => chunks.length,
  "costs" => { "onSymbol" => cs, "onEnd" => 1, "transition" => 1, "emit" => 1,
    "successSemanticCost" => success_cost, "successDecodeCost" => stream_wire(chunks).bytesize },
  "denominators" => { "oracleObligations" => 26, "canonicalSuccess" => 1,
    "p2EvidenceMutants" => mutation_rows.length, "p1RefusalCases" => refusals.length,
    "restorationRuns" => mutation_rows.length, "cleanReruns" => 1,
    "totalExecutableExpectations" => 1 + mutation_rows.length + refusals.length + mutation_rows.length + 1 },
  "mutations" => mutation_rows,
  "p1Refusals" => refusals
}
write("FREEZE.json", JSON.pretty_generate(ledger) + "\n")

provenance = <<~TEXT
  P2.7 fifth-source independent freeze
  parent #{PARENT}
  g1 #{G1_SHA}
  oracle-manifest #{ORACLE_MANIFEST_SHA}
  oracle-obligations 26
  source-authority exact finite-input Rune plus raw literal evidence chunks
  digest-use raw-evidence-fields-only never verdict substitution
  host-expected-or-pass-fields absent from canonical word
  future-candidate inspected=false invoked=false
  generator deterministic local bounded no-network
TEXT
write("PROVENANCE.txt", provenance)

puts "source=#{source.bytesize} word=#{word.bytesize} chunks=#{chunks.length} cost=#{success_cost}"
