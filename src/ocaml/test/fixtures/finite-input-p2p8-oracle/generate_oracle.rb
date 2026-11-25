#!/usr/bin/env ruby
# Independent TEST-first RFTB-v1 oracle. It does not invoke Smith or candidate code.

require "digest"
require "fileutils"
require "json"

root = File.expand_path("../../../../..", __dir__)
inputs_path = File.join(root, "src/ocaml/test/fixtures/finite-input-p1/INPUTS.json")
inputs = JSON.parse(File.binread(inputs_path))
law = File.binread(File.join(root, "req/finite-input-design-v1.md"))
out = File.join(__dir__, "expected")
FileUtils.mkdir_p(out)

LAW_DIGEST = "12dda96d35df5b2325a500552d6ee817fdc2d32da1c1cdf7fdebef651724ba0a"
LAW_SOURCE_ID = "5da6527ab2714c0c79240aa5baabd16f563d1f066e2d56a9bbe060c10d514261"

def u8(n)
  [n].pack("C")
end

def u16(n)
  [n].pack("v")
end

def u32(n)
  [n].pack("V")
end

def u64(n)
  [n].pack("Q<")
end

def atom(value)
  bytes = value.encode(Encoding::UTF_8).b
  raise "invalid atom" if bytes.empty? || bytes.bytesize > 128 || !bytes.force_encoding(Encoding::UTF_8).valid_encoding?
  u16(bytes.bytesize) + bytes.b
end

def framed(domain, bytes)
  Digest::SHA256.digest(u16(domain.bytesize) + domain.b + u16(1) + u8(1) + u32(bytes.bytesize) + bytes)
end

def artifact(machine, signals)
  states = machine.fetch("states")
  transitions = machine.fetch("transitions")
  state_index = states.each_with_index.to_h
  signal_index = signals.each_with_index.to_h
  body = +"RFTB".b
  body << u16(1)
  body << [machine.fetch("sourceBytesId")].pack("H*")
  body << [LAW_SOURCE_ID].pack("H*")
  body << [LAW_DIGEST].pack("H*")
  body << [machine.fetch("semanticIrId")].pack("H*")
  body << atom(machine.fetch("type"))
  body << u8(machine.fetch("width"))
  body << u16(machine.fetch("bound"))
  costs = machine.fetch("costs")
  %w[on-symbol on-end transition emit].each { |key| body << u64(costs.fetch(key)) }
  body << u32(states.length)
  states.each { |state| body << atom(state) }
  body << u32(state_index.fetch(machine.fetch("initial")))
  body << u32(signals.length)
  signals.each { |signal| body << atom(signal) }
  body << u32(transitions.length)
  transitions.each_with_index do |transition, ordinal|
    raise "nonconsecutive ordinal" unless transition.fetch("ordinal") == ordinal
    body << u32(ordinal)
    body << u32(state_index.fetch(transition.fetch("from")))
    body << u32(state_index.fetch(transition.fetch("to")))
    label = transition.fetch("input")
    case label.fetch("kind")
    when "OnSymbol"
      literal = [label.fetch("payloadHex")].pack("H*")
      raise "wrong symbol type" unless label.fetch("type") == machine.fetch("type")
      raise "literal bound" if literal.bytesize > machine.fetch("width")
      body << u8(1) << u8(literal.bytesize) << literal
    when "OnEnd"
      body << u8(2)
    else
      raise "unsupported label"
    end
    emits = transition.fetch("emits")
    body << u16(emits.length)
    emits.each { |signal| body << u32(signal_index.fetch(signal)) }
  end
  raise "artifact bound" if body.bytesize > 16_777_216
  body
end

raise "G1 law mismatch" unless Digest::SHA256.hexdigest(law) == LAW_DIGEST

subjects = {
  "code" => ["rune-finite-input-code-v1", ["finite-input-accepted"]],
  "advanced" => ["rune-finite-input-advanced-test", ["test-passed"]],
  "resultOracle" => ["rune-finite-input-result-oracle-test", ["test-passed"]]
}

manifest = {
  "schema" => "rune-finite-input-rftb-v1-independent-oracle",
  "candidateInspected" => false,
  "candidateInvoked" => false,
  "lawDigest" => LAW_DIGEST,
  "lawSourceBytesId" => LAW_SOURCE_ID,
  "inputsSha256" => Digest::SHA256.hexdigest(File.binread(inputs_path)),
  "subjects" => []
}

evidence = +"P2P8E1\x00".b

subjects.each do |key, (file_stem, signals)|
  machine = inputs.fetch("machines").fetch(key)
  bytes = artifact(machine, signals)
  artifact_id = framed("rune-finite-input-table-artifact-v1", bytes).unpack1("H*")
  file = "#{file_stem}.rftb"
  File.binwrite(File.join(out, file), bytes)
  evidence << u16(key.bytesize) << key.b << u32(bytes.bytesize) << bytes
  evidence << [artifact_id].pack("H*")
  manifest.fetch("subjects") << {
    "key" => key,
    "source" => machine.fetch("sourcePath"),
    "semanticIrId" => machine.fetch("semanticIrId"),
    "file" => "expected/#{file}",
    "bytes" => bytes.bytesize,
    "rawSha256" => Digest::SHA256.hexdigest(bytes),
    "artifactId" => artifact_id,
    "states" => machine.fetch("states").length,
    "signals" => signals.length,
    "transitions" => machine.fetch("transitions").length
  }
end

File.binwrite(File.join(__dir__, "raw-evidence-word.bin"), evidence)
chunks = evidence.bytes.each_slice(32).map { |slice| slice.pack("C*") }
File.write(File.join(__dir__, "chunks.json"), JSON.pretty_generate({
  "schema" => "p2p8-rftb-test-symbol-stream-v1",
  "symbolType" => "p2p8-rftb-evidence-chunk-v1",
  "width" => 32,
  "count" => chunks.length,
  "wordBytes" => evidence.bytesize,
  "wordRawSha256" => Digest::SHA256.hexdigest(evidence),
  "chunksHex" => chunks.map { |chunk| chunk.unpack1("H*") }
}) + "\n")

rosetta = '(rosetta(intent i)(values v)(outcomes o)(who w)(what x)(when n)(where r)(why y)(how h)(extent e)(examples a))'
source = +"(machine rune-p2p8-rftb-test-v1\n"
source << "  #{rosetta}\n"
source << "  (input-symbol p2p8-rftb-evidence-chunk-v1 (bytes 32))\n"
source << "  (input-stream (vector #{chunks.length} p2p8-rftb-evidence-chunk-v1))\n"
source << "  (input-cost (on-symbol 33) (on-end 1) (transition 1) (emit 1))\n"
source << "  (initial q0)\n"
(0..chunks.length).each { |index| source << "  (state q#{index} #{rosetta})\n" }
source << "  (state refused #{rosetta})\n"
source << "  (signal test-passed #{rosetta})\n"
chunks.each_with_index do |chunk, index|
  source << "  (edge (from q#{index}) (to q#{index + 1}) (on-symbol p2p8-rftb-evidence-chunk-v1 #{chunk.bytesize}:#{chunk.unpack1('H*')}) #{rosetta})\n"
end
source << "  (edge (from q#{chunks.length}) (to q#{chunks.length}) (on-end) (emit test-passed) #{rosetta})\n"
source << ")\n"
test_path = File.join(root, "fsm/rune-p2p8-rftb-test-v1.machine.rune")
File.binwrite(test_path, source)
manifest["testRune"] = {
  "path" => "fsm/rune-p2p8-rftb-test-v1.machine.rune",
  "bytes" => source.bytesize,
  "rawSha256" => Digest::SHA256.hexdigest(source),
  "sourceBytesId" => framed("rune-source-bytes-v1", source).unpack1("H*"),
  "symbolCount" => chunks.length
}
File.write(File.join(__dir__, "oracle.json"), JSON.pretty_generate(manifest) + "\n")
puts "PASS independent RFTB-v1 oracle #{manifest.fetch('subjects').length} exact artifacts"
