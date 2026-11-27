#!/usr/bin/env ruby
# frozen_string_literal: true

# Runs the exact frozen independent P0 reference lowerer definitions against
# the fifth source. It does not import or invoke candidate Scry.

require "digest"
require "fileutils"
require "json"

FREEZE_ROOT = File.expand_path(__dir__)
snapshot_path = File.join(FREEZE_ROOT, "reference/reference_lowerer.snapshot.rb")
snapshot = File.binread(snapshot_path)
expected_snapshot = "06bb4839b25e8958bc0482506bd937b6e24e392986e12d7a99335cd641572ba9"
raise "reference lowerer snapshot changed" unless Digest::SHA256.hexdigest(snapshot) == expected_snapshot

prefix = snapshot.split('FileUtils.mkdir_p(File.join(OUT, "expected"))', 2).first
raise "reference lowerer boundary missing" unless prefix && prefix.include?("def lower(source)")
eval(prefix, TOPLEVEL_BINDING, snapshot_path)

source_path = File.join(FREEZE_ROOT, "source/rune-p2p7-smith-custody-test-v1.machine.rune")
source = File.binread(source_path)
ir = lower(source)
FileUtils.mkdir_p(File.join(FREEZE_ROOT, "p0"))
ir_path = File.join(FREEZE_ROOT, "p0/rune-p2p7-smith-custody-test-v1.semantic-ir.sexp")
File.binwrite(ir_path, ir)

manifest = JSON.parse(File.binread(File.join(FREEZE_ROOT, "FREEZE.json")))
expected_source_hash = manifest.fetch("sourceRawSha256")
raise "source changed" unless Digest::SHA256.hexdigest(source) == expected_source_hash

record = {
  "schema" => "p2p7-fifth-source-p0-oracle-v1",
  "candidateScryInvoked" => false,
  "referenceLowererSha256" => expected_snapshot,
  "source" => manifest.fetch("source"),
  "sourceBytes" => source.bytesize,
  "sourceRawSha256" => expected_source_hash,
  "sourceBytesId" => framed("rune-source-bytes-v1", source),
  "canonicalIr" => "p0/rune-p2p7-smith-custody-test-v1.semantic-ir.sexp",
  "canonicalIrBytes" => ir.bytesize,
  "canonicalIrRawSha256" => Digest::SHA256.hexdigest(ir),
  "semanticIrId" => framed("rune-semantic-ir-v1", ir)
}
File.binwrite(File.join(FREEZE_ROOT, "p0/oracle.json"), JSON.pretty_generate(record) + "\n")
puts "ir=#{ir.bytesize} semanticIrId=#{record.fetch('semanticIrId')}"
