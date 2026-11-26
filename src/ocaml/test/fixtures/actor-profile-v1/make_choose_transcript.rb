#!/usr/bin/env ruby
require "digest"
abort "usage: make_choose_transcript.rb SOURCE IR CASE RAET_OUT RAER_OUT" unless ARGV.length == 5
source_path, ir_path, scenario, raet_path, raer_path = ARGV
source=File.binread(source_path);ir=File.binread(ir_path)
classifier=File.binread(File.expand_path("../../../../../profile/actor-execution-profile-v1.classifier",__dir__))
u32=->(n){[n].pack("N")};u64=->(n){[n].pack("Q>")};text=->(s){u32.call(s.bytesize)+s.b}
frame=->(s){u64.call(s.bytesize)+s.b};sha=->(s){Digest::SHA256.digest(s)}
d=->(label,*fields){sha.call(([label]+fields).map{|x|frame.call(x)}.join)}
cid=sha.call(classifier);sid=sha.call(source);iid=sha.call(ir)
obligation=lambda do |kind,expression|
  fields=["actor-profile-choose","ready","done","selected",kind,expression]
  id=sha.call(fields.map{|x|frame.call(x)}.join)
  [fields.map{|x|text.call(x)}.join+id,id]
end
one,one_id=obligation.call("precondition","one")
two,two_id=obligation.call("precondition","two")
post,post_id=obligation.call("postcondition","selection advanced")
evalx=->(ordinal,desc,answer){u32.call(ordinal)+"\x00"+desc+(answer ? "\x01":"\x00")}
candidate=lambda do |ordinal|
  id=d.call("actor-candidate-v1",cid,sid,iid,u32.call(ordinal),"ready","done","selected")
  [u32.call(ordinal)+text.call("ready")+text.call("done")+text.call("selected")+id,id]
end
c0,_=candidate.call(0);c1,_=candidate.call(1);candidates=[c0,c1]
set_id=d.call("actor-candidate-set-v1",cid,sid,iid,"ready",*candidates)
choose=lambda do |ordinal,choice|
  encoded=case choice when :declined then "\x00" else "\x01"+u32.call(choice) end
  u32.call(ordinal)+"\x02"+text.call("ready")+u32.call(2)+candidates.join+set_id+encoded
end
tampered_c1_id=d.call("actor-candidate-v1",cid,sid,iid,u32.call(1),"ready","done","other")
tampered_c1=u32.call(1)+text.call("ready")+text.call("done")+text.call("other")+tampered_c1_id
tampered_set=d.call("actor-candidate-set-v1",cid,sid,iid,"ready",c0,tampered_c1)
tampered_choose=u32.call(2)+"\x02"+text.call("ready")+u32.call(2)+c0+tampered_c1+
  tampered_set+"\x01"+u32.call(0)
codec_mismatch_choose=u32.call(2)+"\x02"+text.call("ready")+u32.call(2)+candidates.join+
  ("\x00"*32)+"\x01"+u32.call(0)
case scenario
when "choose-0","choose-1"
  index=scenario[-1].to_i
  exchanges=[evalx.call(0,one,true),evalx.call(1,two,true),choose.call(2,index),evalx.call(3,post,true)]
  counters=[2,3,0,2,1,4];outcome="\x00"+text.call("done")+text.call("selected")
when "declined"
  exchanges=[evalx.call(0,one,true),evalx.call(1,two,true),choose.call(2,:declined)]
  counters=[2,2,0,2,1,3];outcome="\x01\x06"
when "out-of-range"
  exchanges=[evalx.call(0,one,true),evalx.call(1,two,true),choose.call(2,2)]
  counters=[2,2,0,2,1,3];outcome="\x01\x07"+u64.call(2)+u64.call(2)
when "all-fail-first"
  exchanges=[evalx.call(0,one,false),evalx.call(1,two,false)]
  counters=[2,2,0,0,0,2];outcome="\x01\x01"+one_id
when "eligible-overrides-first"
  exchanges=[evalx.call(0,one,false),evalx.call(1,two,true),evalx.call(2,post,true)]
  counters=[2,3,0,1,0,3];outcome="\x00"+text.call("done")+text.call("selected")
when "candidate-set-mismatch"
  exchanges=[evalx.call(0,one,true),evalx.call(1,two,true),tampered_choose]
  counters=[2,2,0,2,1,2]
  outcome="\x02\x0b"+u32.call(2)+"\x01"+set_id+"\x01"+tampered_set
when "candidate-set-codec-mismatch"
  exchanges=[evalx.call(0,one,true),evalx.call(1,two,true),codec_mismatch_choose]
  counters=[0,0,0,0,0,0]
  outcome="\x02\x0b"+u32.call(2)+"\x01"+set_id+"\x01"+("\x00"*32)
else abort "unknown scenario #{scenario.inspect}"
end
raet="RAET\x01"+cid+sid+iid+text.call("ready")+u32.call(exchanges.length)+exchanges.join
File.binwrite(raet_path,raet)
tid=d.call("actor-transcript-v1",raet)
raer="RAER\x01"+cid+sid+iid+tid+text.call("ready")+counters.map{|n|u64.call(n)}.join+outcome
File.binwrite(raer_path,raer)
