#!/usr/bin/env ruby
require "digest"
require "json"

root = File.expand_path("../../../../..", __dir__)
oracle = JSON.parse(File.binread(File.join(__dir__, "oracle.json")))
source = File.binread(File.join(root, oracle.fetch("source")))
ir = File.binread(File.join(__dir__, oracle.fetch("canonicalIr")))
evidence = File.binread(File.join(root, oracle.fetch("evidenceWord")))

def framed(domain, bytes)
  Digest::SHA256.hexdigest([domain.bytesize].pack("v") + domain + [1].pack("v") +
    "\x01".b + [bytes.bytesize].pack("V") + bytes)
end

raise "candidate provenance" unless oracle.fetch("candidateScryInvoked") == false
raise "source bytes" unless source.bytesize == oracle.fetch("sourceBytes")
raise "source digest" unless Digest::SHA256.hexdigest(source) == oracle.fetch("sourceRawSha256")
raise "source identity" unless framed("rune-source-bytes-v1", source) == oracle.fetch("sourceBytesId")
raise "IR bytes" unless ir.bytesize == oracle.fetch("canonicalIrBytes")
raise "IR digest" unless Digest::SHA256.hexdigest(ir) == oracle.fetch("canonicalIrRawSha256")
raise "IR identity" unless framed("rune-semantic-ir-v1", ir) == oracle.fetch("semanticIrId")
raise "evidence digest" unless Digest::SHA256.hexdigest(evidence) == oracle.fetch("evidenceWordRawSha256")
puts "PASS P2.8 sixth-source independent freeze"
