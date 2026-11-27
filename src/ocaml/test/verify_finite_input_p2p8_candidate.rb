#!/usr/bin/env ruby
# Candidate-independent primitive-8 comparator. Exact expected artifacts and
# identities come exclusively from the frozen TEST-first oracle.

require "digest"
require "json"
require "open3"
require "tmpdir"

root, candidate = ARGV.fetch(0), ARGV.fetch(1)
oracle_root = File.join(root, "src/ocaml/test/fixtures/finite-input-p2p8-oracle")
oracle = JSON.parse(File.binread(File.join(oracle_root, "oracle.json")))
inputs = JSON.parse(File.binread(File.join(root, "src/ocaml/test/fixtures/finite-input-p1/INPUTS.json")))
law = File.join(root, "req/finite-input-design-v1.md")
wrong_law = File.join(root, "req/finite-input-code-v1.md")
law_digest = oracle.fetch("lawDigest")

def assert(label, condition)
  abort "FAIL #{label}" unless condition
end

def invoke(candidate, args)
  Open3.capture3(candidate, *args)
end

def project_args(law, law_digest, machine, artifact, artifact_id)
  ["--stage0-law", law, "--stage0-law-digest", law_digest,
   "--source", machine.fetch("sourcePath"),
   "--source-bytes-id", machine.fetch("sourceBytesId"),
   "--semantic-ir", machine.fetch("irPath"),
   "--semantic-ir-id", machine.fetch("semanticIrId"),
   "--artifact-output", artifact, "--artifact-id-output", artifact_id]
end

signals = {"code" => ["finite-input-accepted"], "advanced" => ["test-passed"],
           "resultOracle" => ["test-passed"]}
mutants = 0
restorations = 0

Dir.mktmpdir("p2p8-candidate") do |tmp|
  oracle.fetch("subjects").each do |subject|
    key = subject.fetch("key")
    machine = inputs.fetch("machines").fetch(key)
    expected = File.binread(File.join(oracle_root, subject.fetch("file")))
    artifact = File.join(tmp, "#{key}.rftb")
    artifact_id = File.join(tmp, "#{key}.id")
    args = project_args(law, law_digest, machine, artifact, artifact_id)
    stdout, stderr, status = invoke(candidate, args)
    assert("#{key} project exit", status.success?)
    assert("#{key} project stdout", stdout.empty?)
    assert("#{key} project stderr", stderr.empty?)
    assert("#{key} exact bytes", File.binread(artifact) == expected)
    assert("#{key} exact ArtifactId", File.binread(artifact_id) == subject.fetch("artifactId") + "\n")

    reencoded = File.join(tmp, "#{key}.reencoded")
    verified_id = File.join(tmp, "#{key}.verified-id")
    stdout, stderr, status = invoke(candidate, args[0, 12] +
      ["--verify-artifact", artifact, "--claimed-artifact-id", subject.fetch("artifactId"),
       "--reencoded-output", reencoded, "--artifact-id-output", verified_id])
    assert("#{key} verify exit", status.success?)
    assert("#{key} verify stdout/stderr", stdout.empty? && stderr.empty?)
    assert("#{key} reencode", File.binread(reencoded) == expected)
    assert("#{key} verify ArtifactId", File.binread(verified_id) == subject.fetch("artifactId") + "\n")
  end

  base_subject = oracle.fetch("subjects").first
  base_machine = inputs.fetch("machines").fetch(base_subject.fetch("key"))
  base = File.binread(File.join(oracle_root, base_subject.fetch("file")))
  base_args = project_args(law, law_digest, base_machine,
    File.join(tmp, "mutant-out"), File.join(tmp, "mutant-id"))[0, 12]

  overlap = inputs.fetch("machines").fetch("overlap")
  overlap_out = File.join(tmp, "overlap.rftb")
  overlap_id = File.join(tmp, "overlap.id")
  _, overlap_error, overlap_status = invoke(candidate,
    project_args(law, law_digest, overlap, overlap_out, overlap_id))
  assert("overlap outside projection allowlist", !overlap_status.success? && overlap_error.include?("RequestMismatch"))
  assert("overlap has no outputs", !File.exist?(overlap_out) && !File.exist?(overlap_id))

  substituted = base_machine.merge(
    "irPath" => inputs.fetch("machines").fetch("advanced").fetch("irPath"),
    "semanticIrId" => inputs.fetch("machines").fetch("advanced").fetch("semanticIrId"))
  substitution_out = File.join(tmp, "substitution.rftb")
  substitution_id = File.join(tmp, "substitution.id")
  _, substitution_error, substitution_status = invoke(candidate,
    project_args(law, law_digest, substituted, substitution_out, substitution_id))
  assert("source IR pair substitution", !substitution_status.success? && substitution_error.include?("RequestMismatch"))
  assert("substitution has no outputs", !File.exist?(substitution_out) && !File.exist?(substitution_id))

  run_mutant = lambda do |name, bytes, claimed_id = base_subject.fetch("artifactId"), prefix = base_args, expected_reason = nil|
    mutants += 1
    input = File.join(tmp, "mutant-#{mutants}-#{name}.rftb")
    output = File.join(tmp, "mutant-#{mutants}.out")
    id_output = File.join(tmp, "mutant-#{mutants}.id")
    File.binwrite(input, bytes)
    stdout, stderr, status = invoke(candidate, prefix +
      ["--verify-artifact", input, "--claimed-artifact-id", claimed_id,
       "--reencoded-output", output, "--artifact-id-output", id_output])
    assert("#{name} refused", !status.success?)
    assert("#{name} no stdout", stdout.empty?)
    assert("#{name} typed refusal", stderr.start_with?("smith finite-input-table: Refused "))
    assert("#{name} exact refusal",
      stderr == "smith finite-input-table: Refused #{expected_reason}\n") if expected_reason
    assert("#{name} no outputs", !File.exist?(output) && !File.exist?(id_output))

    restore = File.join(tmp, "restore-#{mutants}.rftb")
    restore_id = File.join(tmp, "restore-#{mutants}.id")
    File.binwrite(input, base)
    _, restore_err, restore_status = invoke(candidate, base_args +
      ["--verify-artifact", input, "--claimed-artifact-id", base_subject.fetch("artifactId"),
       "--reencoded-output", restore, "--artifact-id-output", restore_id])
    assert("#{name} restoration", restore_status.success? && restore_err.empty? && File.binread(restore) == base)
    restorations += 1
  end

  oversized_atom = base.dup
  oversized_atom[134, 2] = [129].pack("v")
  run_mutant.call("atom-length-bound", oversized_atom, base_subject.fetch("artifactId"), base_args, "BoundExceeded")
  invalid_utf8 = base.dup
  invalid_utf8.setbyte(136, 0xff)
  run_mutant.call("atom-invalid-utf8", invalid_utf8, base_subject.fetch("artifactId"), base_args, "CodecMalformed")
  wrong_width = base.dup
  wrong_width.setbyte(160, 1)
  run_mutant.call("width-substitution", wrong_width, base_subject.fetch("artifactId"), base_args, "RequestMismatch")
  wrong_cost = base.dup
  wrong_cost[163, 8] = [2].pack("Q<")
  run_mutant.call("cost-substitution", wrong_cost, base_subject.fetch("artifactId"), base_args, "RequestMismatch")

  [["magic", 0], ["version", 4], ["source-id", 6], ["law-source-id", 38],
   ["law-digest", 70], ["ir-id", 102],
   ["bound", 161], ["state-count", 195], ["state", 201],
   ["initial-index", 239], ["signal-count", 243], ["signal", 249],
   ["transition-count", 270], ["ordinal", 274], ["from-index", 278],
   ["to-index", 282], ["label", 286]].each do |name, offset|
    changed = base.dup
    changed.setbyte(offset, changed.getbyte(offset) ^ 0xff)
    run_mutant.call(name, changed)
  end
  run_mutant.call("truncated", base.byteslice(0, base.bytesize - 1))
  run_mutant.call("trailing", base + "\x00".b)
  run_mutant.call("oversized-transport", "\x00".b * 16_777_217,
    base_subject.fetch("artifactId"), base_args, "BoundExceeded")
  run_mutant.call("artifact-id", base, "00" * 32)
  run_mutant.call("substituted-law", base, base_subject.fetch("artifactId"),
    project_args(wrong_law, law_digest, base_machine, "x", "y")[0, 12])
  run_mutant.call("mismatched-law-claim", base, base_subject.fetch("artifactId"),
    project_args(law, "00" * 32, base_machine, "x", "y")[0, 12])

  # Output pair is atomic: a pre-existing second destination cannot leave the first.
  artifact = File.join(tmp, "collision.rftb")
  artifact_id = File.join(tmp, "collision.id")
  File.binwrite(artifact_id, "sentinel")
  _, stderr, status = invoke(candidate, project_args(law, law_digest, base_machine, artifact, artifact_id))
  assert("collision refused", !status.success? && stderr.include?("RequestMismatch"))
  assert("collision no partial artifact", !File.exist?(artifact))
  assert("collision preserves id", File.binread(artifact_id) == "sentinel")

  # Clean rerun after every mutation/restoration cycle.
  clean = File.join(tmp, "clean.rftb")
  clean_id = File.join(tmp, "clean.id")
  _, clean_err, clean_status = invoke(candidate, project_args(law, law_digest, base_machine, clean, clean_id))
  assert("clean rerun", clean_status.success? && clean_err.empty? && File.binread(clean) == base)
end

puts "PASS primitive-8 3 exact projections + 3 decode/re-encodes + #{mutants + 2} admission/transport/codec mutants + #{restorations} restorations + clean rerun"
