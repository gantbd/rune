#!/usr/bin/env ruby
# Independent non-initial-state RAET/RAER oracle.
require "digest"

abort "usage: make_resume_transcript.rb SOURCE IR CASE RAET_OUT RAER_OUT" unless ARGV.length == 5
source_path, ir_path, scenario, raet_path, raer_path = ARGV
source = File.binread(source_path)
ir = File.binread(ir_path)
classifier = File.binread(File.expand_path("../../../../../profile/actor-execution-profile-v1.classifier", __dir__))
u32 = ->(n) { [n].pack("N") }
u64 = ->(n) { [n].pack("Q>") }
text = ->(s) { u32.call(s.bytesize) + s.b }
frame = ->(s) { u64.call(s.bytesize) + s.b }
sha = ->(s) { Digest::SHA256.digest(s) }
digest = ->(label, *fields) { sha.call(([label] + fields).map { |field| frame.call(field) }.join) }
classifier_id = sha.call(classifier)
source_id = sha.call(source)
ir_id = sha.call(ir)

state, exchanges, counters, outcome = case scenario
when "non-initial-advance"
  fields = ["actor-profile-resume", "warm", "done", "finished", "postcondition", "no outgoing edge exists"]
  identity = sha.call(fields.map { |field| frame.call(field) }.join)
  descriptor = fields.map { |field| text.call(field) }.join + identity
  exchange = u32.call(0) + "\x00" + descriptor + "\x01"
  ["warm", [exchange], [1, 1, 0, 1, 0, 1], "\x00" + text.call("done") + text.call("finished")]
when "non-initial-terminal"
  ["done", [], [0, 0, 0, 0, 0, 0], "\x01\x00"]
else
  abort "unknown case #{scenario.inspect}"
end

raet = "RAET\x01" + classifier_id + source_id + ir_id + text.call(state) +
  u32.call(exchanges.length) + exchanges.join
File.binwrite(raet_path, raet)
raer = "RAER\x01" + classifier_id + source_id + ir_id +
  digest.call("actor-transcript-v1", raet) + text.call(state) +
  counters.map { |counter| u64.call(counter) }.join + outcome
File.binwrite(raer_path, raer)
