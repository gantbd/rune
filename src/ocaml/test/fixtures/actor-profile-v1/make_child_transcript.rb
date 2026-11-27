#!/usr/bin/env ruby
require "digest"
abort "usage: make_child_transcript.rb SOURCE IR CASE RAET_OUT RAER_OUT" unless ARGV.length == 5
source_path,ir_path,scenario,raet_path,raer_path=ARGV
source=File.binread(source_path);ir=File.binread(ir_path)
classifier=File.binread(File.expand_path("../../../../../profile/actor-execution-profile-v1.classifier",__dir__))
u32=->(n){[n].pack("N")};u64=->(n){[n].pack("Q>")};text=->(s){u32.call(s.bytesize)+s.b}
frame=->(s){u64.call(s.bytesize)+s.b};sha=->(s){Digest::SHA256.digest(s)}
d=->(label,*fields){sha.call(([label]+fields).map{|x|frame.call(x)}.join)}
cid=sha.call(classifier);sid=sha.call(source);iid=sha.call(ir)
inv_fields=["invoked-parent","ready","done","completed","invoke","packet-publication"]
inv_id=sha.call(inv_fields.map{|x|frame.call(x)}.join)
inv_desc=inv_fields.values_at(0,1,2,3,5).map{|x|text.call(x)}.join+inv_id
post_fields=["invoked-parent","ready","done","completed","postcondition","the exact child has settled successfully"]
post_id=sha.call(post_fields.map{|x|frame.call(x)}.join)
post_desc=post_fields.map{|x|text.call(x)}.join+post_id
settle=->(verdict){u32.call(0)+"\x01"+inv_desc+[verdict].pack("C")}
other_fields=["invoked-parent","ready","done","completed","invoke","different-valid-child"]
other_id=sha.call(other_fields.map{|x|frame.call(x)}.join)
other_desc=other_fields.values_at(0,1,2,3,5).map{|x|text.call(x)}.join+other_id
case scenario
when "child-succeeded"
  exchanges=[settle.call(0),u32.call(1)+"\x00"+post_desc+"\x01"]
  counters=[1,1,1,1,0,2];outcome="\x00"+text.call("done")+text.call("completed")
when "child-refused"
  exchanges=[settle.call(1)];counters=[1,0,1,0,0,1];outcome="\x01\x02"+inv_id
when "child-unknown"
  exchanges=[settle.call(2)];counters=[1,0,1,0,0,1];outcome="\x01\x03"+inv_id
when "invocation-substitution"
  exchanges=[u32.call(0)+"\x01"+other_desc+"\x00"]
  counters=[1,0,1,0,0,0]
  outcome="\x02\x0a"+u32.call(0)+"\x01"+inv_id+"\x01"+other_id
else abort "unknown scenario #{scenario.inspect}"
end
raet="RAET\x01"+cid+sid+iid+text.call("ready")+u32.call(exchanges.length)+exchanges.join
File.binwrite(raet_path,raet)
tid=d.call("actor-transcript-v1",raet)
raer="RAER\x01"+cid+sid+iid+tid+text.call("ready")+counters.map{|n|u64.call(n)}.join+outcome
File.binwrite(raer_path,raer)
