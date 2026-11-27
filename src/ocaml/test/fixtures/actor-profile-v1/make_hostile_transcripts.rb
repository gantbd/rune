#!/usr/bin/env ruby
# encoding: ASCII-8BIT
require "digest"
require "fileutils"
abort "usage: make_hostile_transcripts.rb SOURCE IR OUTDIR" unless ARGV.length == 3
source_path,ir_path,outdir=ARGV;FileUtils.mkdir_p(outdir)
source=File.binread(source_path);ir=File.binread(ir_path)
classifier=File.binread(File.expand_path("../../../../../profile/actor-execution-profile-v1.classifier",__dir__))
u32=->(n){[n].pack("N")};u64=->(n){[n].pack("Q>")};text=->(s){u32.call(s.bytesize)+s.b}
frame=->(s){u64.call(s.bytesize)+s.b};sha=->(s){Digest::SHA256.digest(s)}
d=->(label,*fields){sha.call(([label]+fields).map{|x|frame.call(x)}.join)}
cid=sha.call(classifier);sid=sha.call(source);iid=sha.call(ir);zero="\x00"*32
obligation=lambda do |kind,expression|
  fields=["native-aot-fixture","ready","done","advanced",kind,expression]
  id=sha.call(fields.map{|x|frame.call(x)}.join)
  [fields.map{|x|text.call(x)}.join+id,id]
end
pre,pre_id=obligation.call("precondition","owner evidence is current")
post,_post_id=obligation.call("postcondition","transition is complete")
evalx=->(ord,desc,answer){u32.call(ord)+"\x00"+desc+(answer ? "\x01":"\x00")}
transcript=lambda do |classifier_id,source_id,ir_id,state,exchanges|
  "RAET\x01"+classifier_id+source_id+ir_id+text.call(state)+u32.call(exchanges.length)+exchanges.join
end
valid=transcript.call(cid,sid,iid,"ready",[evalx.call(0,pre,true),evalx.call(1,post,true)])
inv_fields=["native-aot-fixture","ready","done","advanced","invoke","unexpected-child"]
inv_id=sha.call(inv_fields.map{|x|frame.call(x)}.join)
inv_desc=inv_fields.values_at(0,1,2,3,5).map{|x|text.call(x)}.join+inv_id
bad_pre=pre.byteslice(0,pre.bytesize-32)+zero

cases={
  "missing"=>[transcript.call(cid,sid,iid,"ready",[]),0,0,[1,1,0,0,0,0],nil,nil],
  "surplus"=>[transcript.call(cid,sid,iid,"ready",[evalx.call(0,pre,true),evalx.call(1,post,true),evalx.call(2,post,true)]),1,2,[1,2,0,1,0,2],nil,nil],
  "duplicate-ordinal"=>[transcript.call(cid,sid,iid,"ready",[evalx.call(0,pre,true),evalx.call(0,post,true)]),2,0,[0,0,0,0,0,0],nil,nil],
  "reordered-ordinal"=>[transcript.call(cid,sid,iid,"ready",[evalx.call(1,pre,true)]),3,1,[0,0,0,0,0,0],nil,nil],
  "stale-classifier"=>[transcript.call(zero,sid,iid,"ready",[evalx.call(0,pre,true),evalx.call(1,post,true)]),4,0xffffffff,[1,1,0,0,0,0],cid,zero],
  "source-substitution"=>[transcript.call(cid,zero,iid,"ready",[evalx.call(0,pre,true),evalx.call(1,post,true)]),9,0xffffffff,[1,1,0,0,0,0],sid,zero],
  "ir-substitution"=>[transcript.call(cid,sid,zero,"ready",[evalx.call(0,pre,true),evalx.call(1,post,true)]),9,0xffffffff,[1,1,0,0,0,0],iid,zero],
  "state-substitution"=>[transcript.call(cid,sid,iid,"invented",[evalx.call(0,pre,true),evalx.call(1,post,true)]),9,0xffffffff,[0,0,0,0,0,0],nil,nil],
  "descriptor-mismatch"=>[transcript.call(cid,sid,iid,"ready",[evalx.call(0,bad_pre,true)]),10,0,[0,0,0,0,0,0],pre_id,zero],
  "response-kind"=>[transcript.call(cid,sid,iid,"ready",[u32.call(0)+"\x01"+inv_desc+"\x00"]),12,0,[1,1,0,0,0,0],nil,nil],
  "trailing"=>[valid+"\x00",7,0xffffffff,[0,0,0,0,0,0],nil,nil],
  "malformed"=>[valid.byteslice(0,4)+"\xff"+valid.byteslice(5..),5,0xffffffff,[0,0,0,0,0,0],nil,nil],
  "truncated"=>[valid.byteslice(0,valid.bytesize-1),6,1,[0,0,0,0,0,0],nil,nil]
}

cases.each do |name,(raet,tag,ordinal,counters,expected,actual)|
  fault="\x02"+[tag].pack("C")+u32.call(ordinal)
  fault+=(expected ? "\x01"+expected : "\x00")
  fault+=(actual ? "\x01"+actual : "\x00")
  raer="RAER\x01"+cid+sid+iid+d.call("actor-transcript-v1",raet)+text.call("ready")+
    counters.map{|n|u64.call(n)}.join+fault
  File.binwrite(File.join(outdir,"#{name}.raet"),raet)
  File.binwrite(File.join(outdir,"#{name}.expected.raer"),raer)
end
