#!/usr/bin/env ruby
# Post-seal custody check. It does not rerun the provenance-time generator.

require "digest"
require "json"

packet = ARGV.fetch(0)
expected_manifest = "5e0bdd31233b6039e8fad77931f8ae5eaa17415248e662bb88cb0f3206f5e9e8"
manifest_path = File.join(packet, "MANIFEST.sha256")
abort "sealed P1 oracle manifest changed" unless Digest::SHA256.file(manifest_path).hexdigest == expected_manifest

inputs = JSON.parse(File.binread(File.join(packet, "INPUTS.json")))
abort "wrong frozen input commit" unless inputs.fetch("frozenCommit") == "1014deac2e5e60f390f6fb14479872e83d5e8b4e"
abort "candidate contaminated oracle" unless inputs.fetch("candidateP1Inspected") == false &&
                                            inputs.fetch("candidateP1Invoked") == false &&
                                            inputs.fetch("expectationsDerivedFromCandidate") == false

expected = {
  "runWord" => 21,
  "decoder" => 36,
  "step" => 4039,
  "hostileResultCodec" => 26,
  "hostilePhaseCodec" => 19,
  "mutants" => 20
}
abort "oracle denominator table changed" unless inputs.fetch("counts") == expected

actual = {
  "runWord" => JSON.parse(File.binread(File.join(packet, "runword-cases.json"))).fetch("cases").length,
  "decoder" => JSON.parse(File.binread(File.join(packet, "decoder-cases.json"))).fetch("cases").length,
  "step" => JSON.parse(File.binread(File.join(packet, "step-cases.json"))).fetch("cases").length,
  "hostileResultCodec" => JSON.parse(File.binread(File.join(packet, "hostile-result-codec.json"))).fetch("cases").length,
  "hostilePhaseCodec" => JSON.parse(File.binread(File.join(packet, "hostile-phase-codec.json"))).fetch("cases").length,
  "mutants" => JSON.parse(File.binread(File.join(packet, "mutants.json"))).fetch("mutants").length
}
abort "oracle fixture denominators changed" unless actual == expected
abort "G0 literal denominator changed" unless
  JSON.parse(File.binread(File.join(packet, "runword-cases.json"))).fetch("cases")
      .count { |row| row.fetch("id").start_with?("g0-") } == 12

puts "PASS sealed P1 oracle custody and denominators"
