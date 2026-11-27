#!/usr/bin/env ruby
# Candidate-independent primitive-7 comparator. Expected IR/report/refusal bytes
# come only from the sealed TEST evidence word.

require "digest"
require "json"
require "open3"
require "tmpdir"

root = ARGV.fetch(0)
candidate = ARGV.fetch(1)
freeze_root = File.join(root, "src/ocaml/test/fixtures/finite-input-p2p7-freeze")
word = File.binread(File.join(freeze_root, "evidence/raw-evidence-word.bin"))
law = File.join(root, "req/finite-input-design-v1.md")
wrong_law = File.join(root, "req/finite-input-code-v1.md")
g1 = "12dda96d35df5b2325a500552d6ee817fdc2d32da1c1cdf7fdebef651724ba0a"

def assert(label, condition)
  abort "FAIL #{label}" unless condition
end

def fields(bytes)
  assert("word header", bytes.start_with?("P2P7E1\x00".b))
  cursor = 7
  out = {}
  while cursor < bytes.bytesize
    tag_length = bytes.byteslice(cursor, 2).unpack1("v"); cursor += 2
    tag = bytes.byteslice(cursor, tag_length); cursor += tag_length
    value_length = bytes.byteslice(cursor, 4).unpack1("V"); cursor += 4
    value = bytes.byteslice(cursor, value_length); cursor += value_length
    abort "duplicate evidence tag #{tag}" if out.key?(tag)
    out[tag] = value
  end
  assert("word full consumption", cursor == bytes.bytesize)
  out
end

def invoke(candidate, arguments)
  Open3.capture3(candidate, *arguments)
end

def assert_refusal(label, candidate, arguments, reason, report, roundtrip)
  stdout, stderr, status = invoke(candidate, arguments)
  assert("#{label} nonzero", !status.success?)
  assert("#{label} zero target stdout", stdout.empty?)
  assert("#{label} reason", stderr.include?(reason))
  assert("#{label} no report", !File.exist?(report))
  assert("#{label} no roundtrip", !File.exist?(roundtrip))
end

evidence = fields(word)
ids = %w[code advanced-test result-oracle-test overlap-mutant]

Dir.mktmpdir("p2p7-candidate") do |tmp|
  valid = {}
  ids.each do |id|
    valid[id] = {
      ir: evidence.fetch("case/#{id}/roundtrip"),
      semantic_id: evidence.fetch("case/#{id}/semantic-ir-id").unpack1("H*"),
      report: evidence.fetch("case/#{id}/report")
    }
  end

  run_valid = lambda do |id, suffix|
    row = valid.fetch(id)
    input = File.join(tmp, "#{suffix}.ir")
    report = File.join(tmp, "#{suffix}.report")
    roundtrip = File.join(tmp, "#{suffix}.roundtrip")
    File.binwrite(input, row.fetch(:ir))
    stdout, stderr, status = invoke(candidate, [
      "--stage0-law", law, "--stage0-law-digest", g1,
      "--semantic-ir-id", row.fetch(:semantic_id), "--ir", input,
      "--roundtrip-output", roundtrip, "--report-output", report
    ])
    assert("#{suffix} hard refusal exit", status.exitstatus == 16)
    assert("#{suffix} zero target stdout", stdout.empty?)
    assert("#{suffix} typed refusal", stderr == "smith finite-input-custody: Refused UnsupportedSemantic 16\n")
    assert("#{suffix} exact roundtrip", File.binread(roundtrip) == row.fetch(:ir))
    assert("#{suffix} exact report", File.binread(report) == row.fetch(:report))
  end

  ids.each { |id| run_valid.call(id, "valid-#{id}") }

  code = valid.fetch("code")
  mutant_number = 0
  mutate = lambda do |name, bytes, extra, reason, law_path = law, claimed_id = code.fetch(:semantic_id), claimed_law = g1|
    mutant_number += 1
    input = File.join(tmp, "mutant-#{mutant_number}-#{name}.ir")
    report = File.join(tmp, "mutant-#{mutant_number}.report")
    roundtrip = File.join(tmp, "mutant-#{mutant_number}.roundtrip")
    File.binwrite(input, bytes)
    args = []
    args += ["--stage0-law", law_path] if law_path
    args += ["--stage0-law-digest", claimed_law] if claimed_law
    args += ["--semantic-ir-id", claimed_id, "--ir", input,
             "--roundtrip-output", roundtrip, "--report-output", report]
    args += extra
    assert_refusal(name, candidate, args, reason, report, roundtrip)
    run_valid.call("code", "restore-#{mutant_number}")
  end

  omitted = code.fetch(:ir).sub(/\(cost\(on-symbol [^)]*\)\(on-end [^)]*\)\(transition [^)]*\)\(emit [^)]*\)\)/, "")
  assert("omission changed", omitted != code.fetch(:ir))
  mutate.call("omission-input-cost", omitted, [], "MissingRequiredEntry")

  advanced = valid.fetch("advanced-test")
  mutate.call("substitution-ir-under-code-identity", advanced.fetch(:ir), [], "RequestMismatch")

  reordered = code.fetch(:ir).sub(/\(input(\(symbol[^\n]*?\))(\(stream[^\n]*?\))(\(cost[^\n]*?\))\)/) { "(input#{$3}#{$1}#{$2})" }
  assert("reorder changed", reordered != code.fetch(:ir))
  mutate.call("reorder-input-fields", reordered, [], "CodecNoncanonical")

  overbound = "x".b * (4 * 1024 * 1024 + 1)
  mutate.call("bound-ir-transport", overbound, [], "BoundExceeded")

  overflow = code.fetch(:ir).sub("(on-symbol 1)", "(on-symbol 18446744073709551615)")
  mutate.call("overflow-u64-cost", overflow, [], "ArithmeticOverflow")

  mutate.call("host-authority-project-true", code.fetch(:ir), ["--projection-allowed"], "UnsupportedSemantic")
  mutate.call("stage0-digest-missing", code.fetch(:ir), [], "RequestMismatch", nil, code.fetch(:semantic_id), nil)
  mutate.call("stage0-law-substituted", code.fetch(:ir), [], "RequestMismatch", wrong_law)
  mutate.call("stage0-digest-claim-mismatch", code.fetch(:ir), [], "RequestMismatch", law, code.fetch(:semantic_id), "02#{g1[2..]}")
  mutate.call("candidate-expected-report-injection", code.fetch(:ir), ["--expected-report", "host.json"], "UnsupportedSemantic")

  p0_oracle = JSON.parse(File.binread(File.join(root,
    "src/ocaml/test/fixtures/finite-input-p0/oracle-manifest.json")))
  p0_oracle.fetch("hostile").each do |row|
    fixture = File.binread(File.join(root, "src/ocaml/test/fixtures/finite-input-p0", row.fetch("fixture")))
    expected = row.fetch("expectedRefusal").fetch("reason")
    mutate.call("p0-#{File.basename(row.fetch("fixture"), ".semantic-ir.sexp")}", fixture, [], expected)
  end

  stdout, stderr, status = invoke(candidate, ["--projection-allowed"])
  assert("hostile missing-law nonzero", !status.success?)
  assert("hostile missing-law zero target", stdout.empty?)
  assert("hostile missing-law authority dominates", stderr.include?("RequestMismatch"))

  dominance_input = File.join(tmp, "dominance.ir")
  dominance_roundtrip = File.join(tmp, "dominance.roundtrip")
  dominance_report = File.join(tmp, "dominance.report")
  File.binwrite(dominance_input, code.fetch(:ir))
  stdout, stderr, status = invoke(candidate, [
    "--stage0-law", wrong_law, "--stage0-law-digest", "00",
    "--semantic-ir-id", code.fetch(:semantic_id), "--ir", dominance_input,
    "--roundtrip-output", dominance_roundtrip, "--report-output", dominance_report,
    "--projection-allowed"
  ])
  assert("hostile wrong-law nonzero", !status.success?)
  assert("hostile wrong-law zero target", stdout.empty?)
  assert("hostile wrong-law authority dominates", stderr.include?("RequestMismatch"))
  assert("hostile wrong-law no report", !File.exist?(dominance_report))
  assert("hostile wrong-law no roundtrip", !File.exist?(dominance_roundtrip))

  # Evidence outputs commit as a pair. A pre-existing second destination must
  # leave the first absent and the existing file byte-identical.
  collision_input = File.join(tmp, "collision.ir")
  collision_roundtrip = File.join(tmp, "collision.roundtrip")
  collision_report = File.join(tmp, "collision.report")
  File.binwrite(collision_input, code.fetch(:ir))
  File.binwrite(collision_report, "sentinel")
  stdout, stderr, status = invoke(candidate, [
    "--stage0-law", law, "--stage0-law-digest", g1,
    "--semantic-ir-id", code.fetch(:semantic_id), "--ir", collision_input,
    "--roundtrip-output", collision_roundtrip, "--report-output", collision_report
  ])
  assert("collision nonzero", !status.success?)
  assert("collision zero target stdout", stdout.empty?)
  assert("collision reason", stderr.include?("RequestMismatch"))
  assert("collision no partial roundtrip", !File.exist?(collision_roundtrip))
  assert("collision preserves report", File.binread(collision_report) == "sentinel")

  run_valid.call("code", "clean-rerun")
end

puts "PASS primitive-7 4 roundtrips + 4 reports + 4 refusals + 10 custody mutants + 10 P0 codec mutants + 20 restorations + clean rerun"

