#!/usr/bin/env ruby
# Independent sixth-source lowering before any P0 candidate edit.

require "digest"
require "fileutils"
require "json"

root = File.expand_path("../../../../..", __dir__)
snapshot_path = File.join(root, "src/ocaml/test/fixtures/finite-input-p2p7-freeze/reference/reference_lowerer.snapshot.rb")
snapshot = File.binread(snapshot_path)
snapshot_sha = "06bb4839b25e8958bc0482506bd937b6e24e392986e12d7a99335cd641572ba9"
raise "reference lowerer snapshot changed" unless Digest::SHA256.hexdigest(snapshot) == snapshot_sha
prefix = snapshot.split('FileUtils.mkdir_p(File.join(OUT, "expected"))', 2).first
raise "reference lowerer boundary missing" unless prefix && prefix.include?("def lower(source)")
eval(prefix, TOPLEVEL_BINDING, snapshot_path)

source_relative = "fsm/rune-p2p8-rftb-test-v1.machine.rune"
source = File.binread(File.join(root, source_relative))
source_sha = "a94d1bb6d35fec591f5a8473895a7b5dd0b9fda4a96cac78c83ef2ef4d5ec9a8"
source_id = "73f5583f449cfee5501eaaaf343f22d01d24efeab1182025acf928c923a4d54b"
raise "sixth source changed" unless Digest::SHA256.hexdigest(source) == source_sha
raise "sixth source identity changed" unless framed("rune-source-bytes-v1", source) == source_id

ir = lower(source)
FileUtils.mkdir_p(File.join(__dir__, "p0"))
ir_relative = "p0/rune-p2p8-rftb-test-v1.semantic-ir.sexp"
File.binwrite(File.join(__dir__, ir_relative), ir)
record = {
  "schema" => "p2p8-sixth-source-p0-oracle-v1",
  "candidateScryInvoked" => false,
  "referenceLowererSha256" => snapshot_sha,
  "source" => source_relative,
  "sourceBytes" => source.bytesize,
  "sourceRawSha256" => source_sha,
  "sourceBytesId" => source_id,
  "canonicalIr" => ir_relative,
  "canonicalIrBytes" => ir.bytesize,
  "canonicalIrRawSha256" => Digest::SHA256.hexdigest(ir),
  "semanticIrId" => framed("rune-semantic-ir-v1", ir),
  "evidenceWord" => "src/ocaml/test/fixtures/finite-input-p2p8-oracle/raw-evidence-word.bin",
  "evidenceWordRawSha256" => "c1578eb32a64a827ee49f8f64e09f7bf44609a01f19107093cb1767cbbb500f2"
}
File.binwrite(File.join(__dir__, "oracle.json"), JSON.pretty_generate(record) + "\n")
puts "ir=#{ir.bytesize} semanticIrId=#{record.fetch('semanticIrId')}"
