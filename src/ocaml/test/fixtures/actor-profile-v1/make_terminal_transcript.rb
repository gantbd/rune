#!/usr/bin/env ruby
require "digest"
abort "usage: make_terminal_transcript.rb SOURCE IR RAET_OUT RAER_OUT" unless ARGV.length == 4
source_path,ir_path,raet_path,raer_path=ARGV
source=File.binread(source_path);ir=File.binread(ir_path)
classifier=File.binread(File.expand_path("../../../../../profile/actor-execution-profile-v1.classifier",__dir__))
u32=->(n){[n].pack("N")};u64=->(n){[n].pack("Q>")};text=->(s){u32.call(s.bytesize)+s.b}
frame=->(s){u64.call(s.bytesize)+s.b};sha=->(s){Digest::SHA256.digest(s)}
d=->(label,*fields){sha.call(([label]+fields).map{|x|frame.call(x)}.join)}
cid=sha.call(classifier);sid=sha.call(source);iid=sha.call(ir)
raet="RAET\x01"+cid+sid+iid+text.call("done")+u32.call(0)
File.binwrite(raet_path,raet)
raer="RAER\x01"+cid+sid+iid+d.call("actor-transcript-v1",raet)+text.call("done")+
  ([0]*6).map{|n|u64.call(n)}.join+"\x01\x00"
File.binwrite(raer_path,raer)
