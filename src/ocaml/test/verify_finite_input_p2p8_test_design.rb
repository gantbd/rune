#!/usr/bin/env ruby

require "digest"
require "json"
require "open3"

root = ARGV.fetch(0)
scry = ARGV.fetch(1)
fixture_root = File.join(root, "src/ocaml/test/fixtures/finite-input-p2p8-oracle")
manifest = JSON.parse(File.binread(File.join(fixture_root, "oracle.json")))
chunks = JSON.parse(File.binread(File.join(fixture_root, "chunks.json")))
word = File.binread(File.join(fixture_root, "raw-evidence-word.bin"))
source_path = File.join(root, manifest.fetch("testRune").fetch("path"))
source = File.binread(source_path)

def assert(label, condition)
  abort "FAIL #{label}" unless condition
end

assert("G1 digest", Digest::SHA256.hexdigest(File.binread(File.join(root, "req/finite-input-design-v1.md"))) == manifest.fetch("lawDigest"))
assert("three subjects", manifest.fetch("subjects").length == 3)
assert("oracle independent", manifest.fetch("candidateInspected") == false && manifest.fetch("candidateInvoked") == false)
assert("word digest", Digest::SHA256.hexdigest(word) == chunks.fetch("wordRawSha256"))
assert("word bytes", word.bytesize == chunks.fetch("wordBytes"))
actual_chunks = word.bytes.each_slice(32).map { |slice| slice.pack("C*").unpack1("H*") }
assert("chunk reconstruction", actual_chunks == chunks.fetch("chunksHex"))
assert("chunk count", actual_chunks.length == chunks.fetch("count"))
assert("TEST source digest", Digest::SHA256.hexdigest(source) == manifest.fetch("testRune").fetch("rawSha256"))
assert("TEST source bytes", source.bytesize == manifest.fetch("testRune").fetch("bytes"))
assert("one Rune kind", source.start_with?("(machine rune-p2p8-rftb-test-v1\n"))
assert("typed alphabet", source.include?("(input-symbol p2p8-rftb-evidence-chunk-v1 (bytes 32))"))
assert("bounded stream", source.include?("(input-stream (vector #{actual_chunks.length} p2p8-rftb-evidence-chunk-v1))"))
actual_chunks.each_with_index do |hex, index|
  length = hex.length / 2
  edge = "(edge (from q#{index}) (to q#{index + 1}) (on-symbol p2p8-rftb-evidence-chunk-v1 #{length}:#{hex})"
  assert("exact edge #{index}", source.scan(edge).length == 1)
end
assert("one explicit terminal", source.scan(/\(on-end\) \(emit test-passed\)/).length == 1)
assert("no host verdict", !source.match?(/host|expected-pass|evidence-sealed|receipt|workspace|observer/i))

stdout, stderr, status = Open3.capture3(scry, "--stage0-law", File.join(root, "req/finite-input-design-v1.md"), source_path)
assert("current parser RED", status.exitstatus == 3 && stdout.empty?)
assert("exact-source refusal", stderr == "scry: finite-input source bytes are not authorized by P0: #{manifest.fetch('testRune').fetch('sourceBytesId')}\n")

system("ruby", File.join(fixture_root, "verify_oracle.rb"), exception: true)
puts "PASS P2.8 canonical TEST design: 3 exact artifacts, #{actual_chunks.length} symbols, 34 hostile structures, current-parser RED"
