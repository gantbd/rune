#!/usr/bin/env ruby
# Independent design gate for the ordinary TEST Rune and Smith CODE Rune.

require "digest"
require "json"
require "open3"

root = ARGV.fetch(0)
scry = ARGV.fetch(1)
law = File.binread(File.join(root, "req/finite-input-design-v1.md"))
generic_smith_path = File.join(root, "fsm/smith.machine.rune")
smith_path = File.join(root, "fsm/smith-finite-input-custody.machine.rune")
test_path = File.join(root, "fsm/rune-p2p7-smith-custody-test-v1.machine.rune")
test_ir_path = File.join(root, "src/ocaml/test/fixtures/finite-input-p0/expected/rune-p2p7-smith-custody-test-v1.semantic-ir.sexp")
freeze_root = File.join(root, "src/ocaml/test/fixtures/finite-input-p2p7-freeze")
freeze = JSON.parse(File.binread(File.join(freeze_root, "FREEZE.json")))

def sha(bytes)
  Digest::SHA256.hexdigest(bytes)
end

def framed(domain, bytes)
  Digest::SHA256.hexdigest([domain.bytesize].pack("v") + domain + [1].pack("v") +
    "\x01".b + [bytes.bytesize].pack("V") + bytes)
end

def assert(label, condition)
  abort "FAIL #{label}" unless condition
end

assert("G1 digest", sha(law) == "12dda96d35df5b2325a500552d6ee817fdc2d32da1c1cdf7fdebef651724ba0a")
test_bytes = File.binread(test_path)
test_ir_bytes = File.binread(test_ir_path)
assert("TEST source", sha(test_bytes) == freeze.fetch("sourceRawSha256"))
assert("TEST SourceBytesId", framed("rune-source-bytes-v1", test_bytes) == "8ae008c064645f49451eab5d9ee492910821910999ae33c78a2186bfed91ee7b")
assert("TEST IR", sha(test_ir_bytes) == "c64f068bb551cbe45ce1f3c911c9c2a4c5b8fd05ecbf6c2b013699d8e75e2048")
assert("TEST SemanticIrId", framed("rune-semantic-ir-v1", test_ir_bytes) == "873a617418ce873c6c98a45a9a9c436f930417d37e67f826baace3b715735072")

generic_smith = File.binread(generic_smith_path)
assert("generic Smith unchanged", sha(generic_smith) == "45928c7d3013be9fe76afa55cec748e599138fae3ab9561ae97eb15fb9492c15")
smith = File.binread(smith_path)
assert("custody Smith source digest", sha(smith) == "337670f359546fb630884aeeee476922a233c2167b94ee98ee1594307f472706")
smith_ir, scry_error, scry_status = Open3.capture3(scry, smith_path)
abort "FAIL Smith Scry: #{scry_error}" unless scry_status.success?
assert("custody Smith IR digest", sha(smith_ir) == "3fc480f43e750ad75e57dac1f6bfd2b7010a57388095d76ccec04546b244defb")

required = [
  /\(transition \(from validated-finite-input\) \(to retained-finite-input\)\s+\(on retain-finite-input\)/m,
  /\(transition \(from retained-finite-input\) \(to failed\)\s+\(on refuse-unsupported-semantic\)/m
]
required.each_with_index { |pattern, i| assert("Smith custody transition #{i + 1}", smith_ir.scan(pattern).length == 1) }
forbidden = [
  /\(transition \(from validated-finite-input\) \(to (?!retained-finite-input\))[^)]*\)/,
  /\(transition \(from retained-finite-input\) \(to (?!failed\))[^)]*\)/
]
forbidden.each_with_index { |pattern, i| assert("no custody bypass #{i + 1}", smith_ir.scan(pattern).empty?) }
assert("custody starts validated", smith_ir.match?(/\(initial validated-finite-input\)/))
assert("custody has exactly two transitions", smith_ir.scan(/\(transition \(from /).length == 2)
assert("no generic dispatch in custody", !smith_ir.include?("(from dispatched)"))
assert("no compatibility path in custody", !smith_ir.include?("compatibility-assessed"))

word = File.binread(File.join(freeze_root, "evidence/raw-evidence-word.bin"))
assert("evidence header", word.start_with?("P2P7E1\x00".b))
cursor = 7
fields = []
while cursor < word.bytesize
  assert("field tag prefix", cursor + 2 <= word.bytesize)
  tag_length = word.byteslice(cursor, 2).unpack1("v")
  cursor += 2
  assert("field tag", cursor + tag_length + 4 <= word.bytesize)
  tag = word.byteslice(cursor, tag_length)
  cursor += tag_length
  value_length = word.byteslice(cursor, 4).unpack1("V")
  cursor += 4
  assert("field value", cursor + value_length <= word.bytesize)
  value = word.byteslice(cursor, value_length)
  cursor += value_length
  fields << [tag, value]
end
assert("evidence full consumption", cursor == word.bytesize)
assert("no host verdict fields", fields.none? { |tag, _| tag == "pass" || tag == "expected" || tag.start_with?("host/") })

case_ids = %w[code advanced-test result-oracle-test overlap-mutant]
semantic_ids = {
  "code" => "66a213634320af1eba59ade6fc6466345bc91a19fb5f075a46bf8acb67fabe6c",
  "advanced-test" => "8e7a2968db6c157a2c9dcb3e9d3d9c28336a0a3647052c0ae01d4d9754ce68a8",
  "result-oracle-test" => "352710aa69d6e4e870b02c92311ce90f335d1499b571d98f9e6c89cb9910f713",
  "overlap-mutant" => "912523f97db4c2cd369da3d137374438759f6bd68c0fd0d57292e34484003768"
}

case_ids.each do |id|
  entries = fields.to_h
  report_bytes = entries.fetch("case/#{id}/report")
  report = JSON.parse(report_bytes)
  roundtrip = entries.fetch("case/#{id}/roundtrip")
  asserted_id = entries.fetch("case/#{id}/semantic-ir-id").unpack1("H*")
  refusal = entries.fetch("case/#{id}/projection-result")
  assert("#{id} SemanticIrId", asserted_id == semantic_ids.fetch(id))
  assert("#{id} report schema", report.fetch("schema") == "smith-finite-input-custody-report-v1")
  assert("#{id} report operation", report.fetch("operation") == "recognize-roundtrip-hard-refuse")
  assert("#{id} report law", report.fetch("stage0LawDigest") == sha(law))
  assert("#{id} report identity", report.fetch("semanticIrId") == asserted_id)
  assert("#{id} input bytes", report.fetch("inputBytes") == roundtrip.bytesize)
  assert("#{id} input hash", report.fetch("inputRawSha256") == sha(roundtrip))
  assert("#{id} roundtrip bytes", report.fetch("roundtripBytes") == roundtrip.bytesize)
  assert("#{id} roundtrip hash", report.fetch("roundtripRawSha256") == sha(roundtrip))
  assert("#{id} obligation", report.fetch("obligation") == "finite-input-v1")
  assert("#{id} report refusal", report.fetch("projection") == {"kind" => "Refused", "reason" => "UnsupportedSemantic", "tag" => 16})
  assert("#{id} refusal wire", refusal == "\x43\x0c\x78\x10".b)
end

puts "PASS P2.7 canonical TEST/CODE design and 26 frozen obligations"

