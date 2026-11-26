#!/usr/bin/env ruby
# Independent Actor Profile v1 RAET vector author.  It deliberately does not
# call Invoke, Engrave, or either implementation's codec.
require "digest"

abort "usage: make_transcript.rb SOURCE IR CASE RAET_OUT RAER_OUT" unless ARGV.length == 5
source_path, ir_path, scenario, out_path, result_path = ARGV
source = File.binread(source_path)
ir = File.binread(ir_path)
classifier = File.binread(File.expand_path("../../../../../profile/actor-execution-profile-v1.classifier", __dir__))

u32 = ->(n) { [n].pack("N") }
u64 = ->(n) { [n].pack("Q>") }
text = ->(s) { u32.call(s.bytesize) + s.b }
frame = ->(s) { u64.call(s.bytesize) + s.b }
sha = ->(s) { Digest::SHA256.digest(s) }
classifier_id = sha.call(classifier)
source_id = sha.call(source)
ir_id = sha.call(ir)

obligation = lambda do |kind, expression|
  fields = ["native-aot-fixture", "ready", "done", "advanced", kind, expression]
  identity = sha.call(fields.map { |field| frame.call(field) }.join)
  [fields.map { |field| text.call(field) }.join + identity, identity]
end

pre, pre_id = obligation.call("precondition", "owner evidence is current")
post, post_id = obligation.call("postcondition", "transition is complete")
exchange = lambda do |ordinal, descriptor, answer|
  u32.call(ordinal) + "\x00" + descriptor + (answer ? "\x01" : "\x00")
end

exchanges = case scenario
when "advance" then [exchange.call(0, pre, true), exchange.call(1, post, true)]
when "pre-denied" then [exchange.call(0, pre, false)]
when "post-denied" then [exchange.call(0, pre, true), exchange.call(1, post, false)]
else abort "unknown case #{scenario.inspect}"
end

bytes = "RAET" + "\x01" + classifier_id + source_id + ir_id + text.call("ready") +
  u32.call(exchanges.length) + exchanges.join
File.binwrite(out_path, bytes)

transcript_id = sha.call(frame.call("actor-transcript-v1") + frame.call(bytes))
counters, outcome = case scenario
when "advance"
  [[1, 2, 0, 1, 0, 2], "\x00" + text.call("done") + text.call("advanced")]
when "pre-denied"
  [[1, 1, 0, 0, 0, 1], "\x01\x01" + pre_id]
when "post-denied"
  [[1, 2, 0, 1, 0, 2], "\x01\x04" + post_id]
end
result = "RAER" + "\x01" + classifier_id + source_id + ir_id + transcript_id +
  text.call("ready") + counters.map { |n| u64.call(n) }.join + outcome
File.binwrite(result_path, result)
