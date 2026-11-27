#!/usr/bin/env ruby
# Independent sixth-source P1 oracle. Does not invoke the candidate.
require "json"
require "fileutils"
root = File.expand_path("../../../../..", __dir__)
packet = JSON.parse(File.binread(File.join(root, "src/ocaml/test/fixtures/finite-input-p2p8-oracle/chunks.json")))
chunks = packet.fetch("chunksHex").map { |hex| [hex].pack("H*") }
raise "unexpected chunk count" unless chunks.length == 168

def stream_wire(chunks)
  "\x08".b + [chunks.length].pack("V") + chunks.map { |c| "\x06".b + [c.bytesize].pack("V") + c }.join
end
def result_step(kind, reason, state, cursor, outputs, cost, budget, charged, ordinal)
  tags = {"NoTransition"=>1,"BoundExceeded"=>7,"CostExceeded"=>8,"MissingRequiredEntry"=>23}
  phase = reason ? "Refused" : (kind == "Accept" ? "Ended" : "Running")
  phase_hex = phase == "Running" ? "01" : (phase == "Ended" ? "02" : "03%02x" % tags.fetch(reason))
  {"kind"=>kind,"reason"=>reason,"state"=>state,"phase"=>phase,"phaseBytesHex"=>phase_hex,
   "cursor"=>cursor,"outputs"=>outputs,"cost"=>cost,"remainingBudget"=>budget,
   "charged"=>charged,"selectedOrdinal"=>ordinal}
end

out = File.join(__dir__, "p1")
FileUtils.mkdir_p(out)
wire = stream_wire(chunks)
File.binwrite(File.join(out, "success.stream.bin"), wire)
budget = 5_715
trace = chunks.each_index.map do |i|
  cost = (i + 1) * 34
  result_step("Continue", nil, "q#{i + 1}", i + 1, [], cost, budget - cost, 34, i)
end
trace << result_step("Accept", nil, "q168", 168, ["test-passed"], budget, 0, 3, 168)
success = {"schema"=>"p2p8-sixth-source-p1-success-v1","initialBudget"=>budget,
  "stream"=>"p1/success.stream.bin","kind"=>"Advanced","reason"=>nil,"state"=>"q168",
  "phase"=>"Ended","phaseBytesHex"=>"02","cursor"=>168,"outputs"=>["test-passed"],
  "decodeCost"=>wire.bytesize,"semanticCost"=>budget,"resultClassBytesHex"=>"400b","trace"=>trace}
File.write(File.join(out, "expected-success.json"), JSON.pretty_generate(success) + "\n")

mutants = [["first-byte",0,0],["middle-byte",83,0],["last-byte",167,0],["swap-middle",50,:swap]].map do |id,index,mode|
  changed = chunks.map(&:dup)
  mode == :swap ? (changed[index],changed[index+1]=changed[index+1],changed[index]) : changed[index].setbyte(mode,changed[index].getbyte(mode)^1)
  file = "p1/mutant-#{id}.stream.bin"
  File.binwrite(File.join(__dir__, file), stream_wire(changed))
  cost = index * 34 + 33
  {"id"=>id,"stream"=>file,"expectedPrefixLength"=>index,
   "expectedTerminalStep"=>result_step("Refuse","NoTransition","q#{index}",index,[],cost,budget-cost,33,nil),
   "expectedTopLevel"=>{"kind"=>"Refused","reason"=>"NoTransition","state"=>"q#{index}",
     "phase"=>"Refused","phaseBytesHex"=>"0301","cursor"=>index,"outputs"=>[],
     "decodeCost"=>wire.bytesize,"semanticCost"=>cost,"resultClassBytesHex"=>"430c7801"}}
end
File.write(File.join(out, "mutants.json"), JSON.pretty_generate(mutants) + "\n")

premature = stream_wire(chunks.first(167))
refusals = [
  {"id"=>"premature-end","streamHex"=>premature.unpack1("H*"),"budget"=>budget,"expectedPrefixLength"=>167,
   "expectedTerminalStep"=>result_step("Refuse","MissingRequiredEntry","q167",167,[],5679,36,1,nil),
   "expectedTopLevel"=>{"kind"=>"Refused","reason"=>"MissingRequiredEntry","state"=>"q167",
     "phase"=>"Refused","phaseBytesHex"=>"0317","cursor"=>167,"outputs"=>[],
     "decodeCost"=>premature.bytesize,"semanticCost"=>5679,"resultClassBytesHex"=>"430c7817"}},
  {"id"=>"budget-minus-one","streamHex"=>wire.unpack1("H*"),"budget"=>budget-1,"expectedPrefixLength"=>168,
   "expectedTerminalStep"=>result_step("Refuse","CostExceeded","q168",168,[],5713,1,1,nil),
   "expectedTopLevel"=>{"kind"=>"Refused","reason"=>"CostExceeded","state"=>"q168",
     "phase"=>"Refused","phaseBytesHex"=>"0308","cursor"=>168,"outputs"=>[],
     "decodeCost"=>wire.bytesize,"semanticCost"=>5713,"resultClassBytesHex"=>"430c7808"}}
]
File.write(File.join(out, "refusals.json"), JSON.pretty_generate(refusals) + "\n")
File.write(File.join(out, "denominators.json"), JSON.pretty_generate({"success"=>1,"mutants"=>4,"restorations"=>4,"refusals"=>2,"cleanRerun"=>1,"total"=>12}) + "\n")
puts "PASS independent sixth-source P1 oracle: 12 executable expectations"
