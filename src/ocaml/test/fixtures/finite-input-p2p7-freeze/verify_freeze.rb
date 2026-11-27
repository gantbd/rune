#!/usr/bin/env ruby
# frozen_string_literal: true

require "digest"
require "json"

ROOT = File.expand_path(__dir__)
failures = []
freeze = JSON.parse(File.binread(File.join(ROOT, "FREEZE.json")))
p0 = JSON.parse(File.binread(File.join(ROOT, "p0/oracle.json")))
source = File.binread(File.join(ROOT, freeze.fetch("source")))
ir = File.binread(File.join(ROOT, p0.fetch("canonicalIr")))
word = File.binread(File.join(ROOT, "evidence/raw-evidence-word.bin"))
stream = File.binread(File.join(ROOT, "evidence/raw-evidence-stream.bin"))

failures << "source hash" unless Digest::SHA256.hexdigest(source) == freeze.fetch("sourceRawSha256")
failures << "source bytes" unless source.bytesize == freeze.fetch("sourceBytes")
failures << "source id" unless freeze.fetch("sourceBytesId") == p0.fetch("sourceBytesId")
failures << "IR hash" unless Digest::SHA256.hexdigest(ir) == p0.fetch("canonicalIrRawSha256")
failures << "IR bytes" unless ir.bytesize == p0.fetch("canonicalIrBytes")
failures << "candidate authority" unless freeze.fetch("candidateInspectedOrInvoked") == false && p0.fetch("candidateScryInvoked") == false
failures << "oracle manifest" unless freeze.fetch("oracleManifestSha256") == "c272287673b3e18f591fad8572aaafe364a5086251ed5d12a6df0ffd7a464ca8"
failures << "oracle obligations" unless freeze.fetch("oracleObligations") == 26 && freeze.dig("denominators", "oracleObligations") == 26
failures << "chunk count" unless freeze.fetch("streamBound") == JSON.parse(File.binread(File.join(ROOT, "evidence/chunks.json"))).fetch("count")
failures << "word hash" unless Digest::SHA256.hexdigest(word) == freeze.fetch("evidenceWordRawSha256")
failures << "stream decode cost" unless stream.bytesize == freeze.dig("costs", "successDecodeCost")
failures << "source cap" unless source.bytesize <= 2 * 1024 * 1024
failures << "IR does not exercise raised cap" unless ir.bytesize > 2 * 1024 * 1024
failures << "IR exceeds admitted 4 MiB cap" unless ir.bytesize <= 4 * 1024 * 1024
resolution = File.binread(File.join(ROOT, "RESOLUTION.md"))
failures << "transport resolution commit" unless resolution.include?("e9a6bcfa717a76d773152384662c4a0143a42f0f")
failures << "transport resolution binary" unless resolution.include?("0217ea427b18b1c36ed85b1172b5e8418e2866eefeea09eb4b29af1a23e5cb04")
failures << "parent lineage changed" unless freeze.fetch("parentCommit") == "d3a14d6263470590852e69fb5332bb108d1e840e"
failures << "mutant denominator" unless freeze.fetch("mutations").length == 10
failures << "refusal denominator" unless freeze.fetch("p1Refusals").length == 6
failures << "host expected/pass flag" if word.include?("host/pass") || word.include?("host/expected") || word.include?("expectedReport")

File.readlines(File.join(ROOT, "MANIFEST.sha256"), chomp: true).each do |line|
  expected, path = line.split("  ", 2)
  next if path == "MANIFEST.sha256"
  actual = Digest::SHA256.file(File.join(ROOT, path)).hexdigest rescue "missing"
  failures << "manifest #{path}" unless actual == expected
end if File.exist?(File.join(ROOT, "MANIFEST.sha256"))

if failures.empty?
  puts "PASS frozen design; RESOLVED P2P7-RAW-FSM-IR-TRANSPORT-001"
else
  warn failures.join("\n")
  exit 1
end
