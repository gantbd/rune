#!/usr/bin/env ruby
# frozen_string_literal: true

# Independent P1 oracle generator. It reads only the sealed G0/G1/G2 subjects
# and P0 fixtures at the frozen commit. It never invokes Scry or candidate P1.

require "json"
require "digest"
require "fileutils"

ROOT = ENV.fetch("P1_ORACLE_FROZEN_ROOT", "/private/tmp/rune-finite-input-red")
OUT = "/private/tmp/p1-independent-oracle"
COMMIT = "1014deac2e5e60f390f6fb14479872e83d5e8b4e"
U64_MAX = (1 << 64) - 1

REFUSAL_TAG = {
  "NoTransition" => 1, "AmbiguousTransition" => 2,
  "ArithmeticOverflow" => 6, "BoundExceeded" => 7,
  "CostExceeded" => 8, "CodecMalformed" => 9,
  "RequestMismatch" => 14, "UnsupportedSemantic" => 16,
  "TypeMismatch" => 21, "MissingRequiredEntry" => 23,
  "UnexpectedEntry" => 24
}.freeze

INPUTS = {
  "g0Manifest" => "G0-MANIFEST.sha256",
  "g1Manifest" => "G1-DESIGN-MANIFEST.sha256",
  "g2Manifest" => "G2-DESIGN-MANIFEST.sha256",
  "g0Law" => "req/finite-input-red-v1.md",
  "g1Law" => "req/finite-input-design-v1.md",
  "g2Law" => "req/finite-input-code-v1.md",
  "g0Ledger" => "fsm/fixtures/rune-finite-input-preprojection-cases-v1.json",
  "codeSource" => "fsm/rune-finite-input-code-v1.machine.rune",
  "advancedSource" => "fsm/rune-finite-input-advanced-test.machine.rune",
  "resultOracleSource" => "fsm/rune-finite-input-result-oracle-test.machine.rune",
  "overlapSource" => "fsm/fixtures/rune-finite-input-overlap-mutant.machine.rune",
  "codeIr" => "src/ocaml/test/fixtures/finite-input-p0/expected/rune-finite-input-code-v1.semantic-ir.sexp",
  "advancedIr" => "src/ocaml/test/fixtures/finite-input-p0/expected/rune-finite-input-advanced-test.semantic-ir.sexp",
  "resultOracleIr" => "src/ocaml/test/fixtures/finite-input-p0/expected/rune-finite-input-result-oracle-test.semantic-ir.sexp",
  "overlapIr" => "src/ocaml/test/fixtures/finite-input-p0/expected/rune-finite-input-overlap-mutant.semantic-ir.sexp",
  "p0OracleManifest" => "src/ocaml/test/fixtures/finite-input-p0/oracle-manifest.json",
  "p0OracleChecksums" => "src/ocaml/test/fixtures/finite-input-p0/SHA256SUMS"
}.freeze

def bytes(path)
  File.binread(File.join(ROOT, path))
end

def hex(s); s.unpack1("H*"); end
def unhex(s); [s].pack("H*"); end
def u32(n); [n].pack("V"); end
def u64(n); [n].pack("Q<"); end
def u16(n); [n].pack("v"); end
def sha(s); Digest::SHA256.hexdigest(s); end

def hash_framed(domain, fields)
  preimage = u16(domain.bytesize) + domain.b + u16(fields.length)
  fields.each_with_index { |payload, i| preimage << [i + 1].pack("C") << u32(payload.bytesize) << payload }
  sha(preimage)
end

def framed_id(domain, payload)
  hash_framed(domain, [payload])
end

def refusal_wire(reason)
  [0x43, 0x0c, 0x78, REFUSAL_TAG.fetch(reason)].pack("C*")
end

def result_wire(kind, reason = nil)
  kind == "Advanced" ? [0x40, 0x0b].pack("C*") : refusal_wire(reason)
end

def decode_result_class(encoded)
  return { "kind" => "Advanced", "reason" => nil } if encoded == [0x40, 0x0b].pack("C*")
  if encoded.bytesize == 4 && encoded.byteslice(0, 3) == [0x43, 0x0c, 0x78].pack("C*")
    pair = REFUSAL_TAG.find { |_, tag| tag == encoded.getbyte(3) }
    return { "kind" => "Refused", "reason" => pair[0] } if pair
  end
  { "kind" => "Refused", "reason" => "CodecMalformed" }
end

def decode_phase(encoded)
  return { "phase" => "Running", "reason" => nil } if encoded == "\x01".b
  return { "phase" => "Ended", "reason" => nil } if encoded == "\x02".b
  if encoded.bytesize == 2 && encoded.getbyte(0) == 3
    pair = REFUSAL_TAG.find { |_, tag| tag == encoded.getbyte(1) }
    return { "phase" => "Refused", "reason" => pair[0] } if pair
  end
  { "phase" => nil, "reason" => "CodecMalformed" }
end

class SexpParser
  def initialize(s); @s = s; @i = 0; end
  def parse
    value = one
    ws
    raise "trailing S-expression bytes at #{@i}" unless @i == @s.bytesize
    value
  end
  def ws; @i += 1 while @i < @s.bytesize && @s.getbyte(@i).chr.match?(/\s/); end
  def one
    ws
    raise "unexpected EOF" if @i >= @s.bytesize
    case @s.getbyte(@i)
    when 40
      @i += 1; a = []
      loop do
        ws
        raise "unclosed list" if @i >= @s.bytesize
        if @s.getbyte(@i) == 41 then @i += 1; return a end
        a << one
      end
    when 34
      @i += 1; out = +""
      loop do
        raise "unclosed string" if @i >= @s.bytesize
        c = @s.getbyte(@i); @i += 1
        return out if c == 34
        if c == 92
          raise "bad escape" if @i >= @s.bytesize
          e = @s.getbyte(@i); @i += 1
          out << ({110 => "\n", 114 => "\r", 116 => "\t", 92 => "\\", 34 => '"'}[e] || e.chr)
        else
          out << c
        end
      end
    else
      j = @i
      @i += 1 while @i < @s.bytesize && ![40, 41].include?(@s.getbyte(@i)) && !@s.getbyte(@i).chr.match?(/\s/)
      @s.byteslice(j...@i)
    end
  end
end

def child(node, head)
  node.drop(1).find { |x| x.is_a?(Array) && x[0] == head }
end

def children(node, head)
  node.drop(1).select { |x| x.is_a?(Array) && x[0] == head }
end

def parse_machine(path, source_path)
  ir_bytes = bytes(path)
  source_bytes = bytes(source_path)
  root = SexpParser.new(ir_bytes).parse
  raise "not actor" unless root[0] == "actor"
  states = child(root, "states").drop(1)
  initial = child(root, "initial")[1]
  input = child(root, "input")
  symbol = child(input, "symbol")
  stream = child(input, "stream")
  cost = child(input, "cost")
  type = symbol[1]
  width = child(symbol, "bytes")[1].to_i
  vector = child(stream, "vector")
  n = vector[1].to_i
  costs = %w[on-symbol on-end transition emit].to_h { |h| [h, child(cost, h)[1].to_i] }
  transitions_node = child(root, "transitions")
  transitions = children(transitions_node, "transition").each_with_index.map do |t, ordinal|
    inp = child(t, "input")
    label = if inp[1] == "end"
      { "kind" => "OnEnd" }
    else
      sym = inp[1]
      len, payload = sym[2].split(":", 2)
      raise "literal length mismatch" unless len.to_i == payload.bytesize / 2
      { "kind" => "OnSymbol", "type" => sym[1], "payloadHex" => payload }
    end
    { "ordinal" => ordinal, "from" => child(t, "from")[1], "to" => child(t, "to")[1],
      "input" => label, "emits" => child(t, "emits").drop(1) }
  end
  {
    "name" => root[1], "sourcePath" => source_path, "irPath" => path,
    "sourceSha256" => sha(source_bytes), "sourceBytesId" => framed_id("rune-source-bytes-v1", source_bytes),
    "irSha256" => sha(ir_bytes), "semanticIrId" => framed_id("rune-semantic-ir-v1", ir_bytes),
    "type" => type, "width" => width, "bound" => n, "costs" => costs,
    "states" => states, "initial" => initial, "transitions" => transitions
  }
end

def decode_stream(encoded, width, bound)
  i = 0
  read = lambda do |n|
    available = [n, encoded.bytesize - i].min
    piece = encoded.byteslice(i, available) || "".b
    i += available
    [piece, available == n]
  end
  tag, ok = read.call(1)
  return [{ "reason" => "CodecMalformed", "decodeSteps" => i }, nil] unless ok && tag.getbyte(0) == 8
  raw, ok = read.call(4)
  return [{ "reason" => "CodecMalformed", "decodeSteps" => i }, nil] unless ok
  count = raw.unpack1("V")
  return [{ "reason" => "BoundExceeded", "decodeSteps" => i }, nil] if count > bound
  symbols = []
  count.times do
    stag, ok = read.call(1)
    return [{ "reason" => "CodecMalformed", "decodeSteps" => i }, nil] unless ok && stag.getbyte(0) == 6
    lraw, ok = read.call(4)
    return [{ "reason" => "CodecMalformed", "decodeSteps" => i }, nil] unless ok
    len = lraw.unpack1("V")
    return [{ "reason" => "BoundExceeded", "decodeSteps" => i }, nil] if len > width
    payload, ok = read.call(len)
    return [{ "reason" => "CodecMalformed", "decodeSteps" => i }, nil] unless ok
    symbols << payload
  end
  if i != encoded.bytesize
    read.call(1)
    return [{ "reason" => "CodecMalformed", "decodeSteps" => i }, nil]
  end
  [{ "reason" => nil, "decodeSteps" => i }, symbols]
end

def reserve(snapshot, delta)
  return [false, "ArithmeticOverflow"] if snapshot["cost"] > U64_MAX - delta
  return [false, "CostExceeded"] if snapshot["budget"] < delta
  [true, nil]
end

def refused(snapshot, reason, charge = 0, selected = nil)
  s = Marshal.load(Marshal.dump(snapshot))
  s["phase"] = "Refused"
  s["refusal"] = reason
  s["budget"] -= charge
  s["cost"] += charge
  { "kind" => "Refuse", "reason" => reason, "state" => s["state"], "phase" => s["phase"],
    "phaseBytesHex" => hex([3, REFUSAL_TAG.fetch(reason)].pack("C*")),
    "cursor" => s["cursor"], "outputs" => s["outputs"], "cost" => s["cost"],
    "remainingBudget" => s["budget"], "charged" => charge, "selectedOrdinal" => selected,
    "snapshot" => s }
end

def step(machine, snapshot, event)
  before = Marshal.load(Marshal.dump(snapshot))
  if snapshot["phase"] == "Refused"
    return refused(snapshot, snapshot.fetch("refusal"), 0)
  end
  if snapshot["phase"] == "Ended"
    charge = event["kind"] == "OnEnd" ? machine["costs"]["on-end"] : machine["costs"]["on-symbol"]
    ok, why = reserve(snapshot, charge)
    return refused(snapshot, why, 0) unless ok
    return refused(snapshot, "UnexpectedEntry", charge)
  end

  outgoing = machine["transitions"].select { |t| t["from"] == snapshot["state"] }
  selected = nil
  charge = 0
  if event["kind"] == "OnSymbol"
    return refused(snapshot, "TypeMismatch", 0) unless event["type"] == machine["type"]
    payload = unhex(event["payloadHex"])
    return refused(snapshot, "BoundExceeded", 0) if payload.bytesize > machine["width"]
    return refused(snapshot, "UnexpectedEntry", 0) if snapshot["cursor"] >= snapshot["stream"].length
    canonical = snapshot["stream"][snapshot["cursor"]]
    preflight = machine["costs"]["on-symbol"]
    if canonical != payload
      ok, why = reserve(snapshot, preflight)
      return refused(snapshot, why, 0) unless ok
      return refused(snapshot, "RequestMismatch", preflight)
    end
    candidates = outgoing.select { |t| t["input"]["kind"] == "OnSymbol" }
    k = candidates.length
    charge = [1, k].max * machine["costs"]["on-symbol"]
    ok, why = reserve(snapshot, charge)
    return refused(snapshot, why, 0) unless ok
    hits = candidates.select { |t| t["input"]["type"] == event["type"] && t["input"]["payloadHex"] == event["payloadHex"] }
    reason = if k == 0
      outgoing.any? { |t| t["input"]["kind"] == "OnEnd" } ? "UnexpectedEntry" : "NoTransition"
    elsif hits.empty? then "NoTransition"
    elsif hits.length > 1 then "AmbiguousTransition"
    end
    return refused(snapshot, reason, charge) if reason
    selected = hits[0]
  else
    preflight = machine["costs"]["on-end"]
    if snapshot["cursor"] != snapshot["stream"].length
      ok, why = reserve(snapshot, preflight)
      return refused(snapshot, why, 0) unless ok
      return refused(snapshot, "MissingRequiredEntry", preflight)
    end
    candidates = outgoing.select { |t| t["input"]["kind"] == "OnEnd" }
    k = candidates.length
    charge = [1, k].max * machine["costs"]["on-end"]
    ok, why = reserve(snapshot, charge)
    return refused(snapshot, why, 0) unless ok
    return refused(snapshot, "MissingRequiredEntry", charge) if k == 0
    return refused(snapshot, "AmbiguousTransition", charge) if k > 1
    selected = candidates[0]
  end

  # Candidate/event comparison is an independently reserved positive charge.
  # A later transition/output preflight failure retains that comparison charge
  # while preserving state, cursor, and outputs atomically.
  charged = Marshal.load(Marshal.dump(snapshot))
  charged["budget"] -= charge
  charged["cost"] += charge
  transition_charge = machine["costs"]["transition"] + selected["emits"].length * machine["costs"]["emit"]
  ok, why = reserve(charged, transition_charge)
  unless ok
    result = refused(charged, why, 0)
    result["charged"] = charge
    return result
  end
  total = charge + transition_charge
  s = Marshal.load(Marshal.dump(charged))
  s["budget"] -= transition_charge
  s["cost"] += transition_charge
  s["state"] = selected["to"]
  s["outputs"] += selected["emits"]
  if event["kind"] == "OnSymbol"
    s["cursor"] += 1
    kind = "Continue"
  else
    s["phase"] = "Ended"
    kind = "Accept"
  end
  { "kind" => kind, "reason" => nil, "state" => s["state"], "phase" => s["phase"],
    "phaseBytesHex" => (kind == "Continue" ? "01" : "02"),
    "cursor" => s["cursor"], "outputs" => s["outputs"], "cost" => s["cost"],
    "remainingBudget" => s["budget"], "charged" => total,
    "selectedOrdinal" => selected["ordinal"], "snapshot" => s, "before" => before }
end

def run_word(machine, encoded, budget = U64_MAX)
  dec, symbols = decode_stream(encoded, machine["width"], machine["bound"])
  unless symbols
    return { "kind" => "Refused", "reason" => dec["reason"], "state" => machine["initial"],
      "phase" => "Refused", "phaseBytesHex" => hex([3, REFUSAL_TAG.fetch(dec["reason"])].pack("C*")),
      "cursor" => 0, "outputs" => [], "decodeCost" => dec["decodeSteps"], "semanticCost" => 0,
      "resultClassBytesHex" => hex(refusal_wire(dec["reason"])), "trace" => [] }
  end
  snap = { "state" => machine["initial"], "phase" => "Running", "refusal" => nil,
    "cursor" => 0, "stream" => symbols, "outputs" => [], "cost" => 0, "budget" => budget }
  trace = []
  symbols.each do |payload|
    event = { "kind" => "OnSymbol", "type" => machine["type"], "payloadHex" => hex(payload) }
    r = step(machine, snap, event)
    trace << r.reject { |k, _| k == "snapshot" || k == "before" }
    if r["kind"] == "Refuse"
      return { "kind" => "Refused", "reason" => r["reason"], "state" => r["state"], "phase" => "Refused",
        "phaseBytesHex" => hex([3, REFUSAL_TAG.fetch(r["reason"])].pack("C*")), "cursor" => r["cursor"],
        "outputs" => r["outputs"], "decodeCost" => dec["decodeSteps"], "semanticCost" => r["cost"],
        "resultClassBytesHex" => hex(refusal_wire(r["reason"])), "trace" => trace }
    end
    snap = r["snapshot"]
  end
  r = step(machine, snap, { "kind" => "OnEnd" })
  trace << r.reject { |k, _| k == "snapshot" || k == "before" }
  if r["kind"] == "Accept"
    { "kind" => "Advanced", "reason" => nil, "state" => r["state"], "phase" => "Ended",
      "phaseBytesHex" => "02", "cursor" => r["cursor"], "outputs" => r["outputs"],
      "decodeCost" => dec["decodeSteps"], "semanticCost" => r["cost"],
      "resultClassBytesHex" => hex(result_wire("Advanced")), "trace" => trace }
  else
    { "kind" => "Refused", "reason" => r["reason"], "state" => r["state"], "phase" => "Refused",
      "phaseBytesHex" => hex([3, REFUSAL_TAG.fetch(r["reason"])].pack("C*")), "cursor" => r["cursor"],
      "outputs" => r["outputs"], "decodeCost" => dec["decodeSteps"], "semanticCost" => r["cost"],
      "resultClassBytesHex" => hex(refusal_wire(r["reason"])), "trace" => trace }
  end
end

def stream_wire(payloads)
  [8].pack("C") + u32(payloads.length) + payloads.map { |p| [6].pack("C") + u32(p.bytesize) + p }.join
end

def canonical_json(obj); JSON.pretty_generate(obj) + "\n"; end

actual_commit = `git -C #{ROOT} rev-parse HEAD`.strip
raise "wrong checkout #{actual_commit}" unless actual_commit == COMMIT

input_identities = INPUTS.transform_values do |path|
  { "path" => path, "bytes" => bytes(path).bytesize, "sha256" => sha(bytes(path)) }
end
raise "G1 law identity changed" unless input_identities["g1Law"]["sha256"] == "12dda96d35df5b2325a500552d6ee817fdc2d32da1c1cdf7fdebef651724ba0a"

machines = {
  "code" => parse_machine(INPUTS["codeIr"], INPUTS["codeSource"]),
  "advanced" => parse_machine(INPUTS["advancedIr"], INPUTS["advancedSource"]),
  "resultOracle" => parse_machine(INPUTS["resultOracleIr"], INPUTS["resultOracleSource"]),
  "overlap" => parse_machine(INPUTS["overlapIr"], INPUTS["overlapSource"])
}

p0_manifest = JSON.parse(bytes(INPUTS["p0OracleManifest"]))
machines.each_value do |machine|
  frozen = p0_manifest.fetch("expected").find { |row| row["source"] == machine["sourcePath"] }
  raise "P0 identity row missing for #{machine["sourcePath"]}" unless frozen
  raise "P0 IR hash mismatch for #{machine["name"]}" unless frozen["fixtureRawSha256"] == machine["irSha256"]
  raise "P0 SemanticIrId mismatch for #{machine["name"]}" unless frozen["semanticIrId"] == machine["semanticIrId"]
end

g0 = JSON.parse(bytes(INPUTS["g0Ledger"]))
run_rows = []
g0["cases"].each do |c|
  mkey = c["caseId"] == "overlap-mutant" ? "overlap" : "advanced"
  result = run_word(machines[mkey], unhex(c["encodedInputHex"]))
  expected_kind = c["expectedResultClass"] == "Advanced" ? "Advanced" : "Refused"
  expected_reason = c["expectedResultClass"] == "Advanced" ? nil : c["expectedResultClass"]
  checks = {
    "kind" => result["kind"] == expected_kind,
    "reason" => result["reason"] == expected_reason,
    "resultBytes" => result["resultClassBytesHex"] == c["expectedResultBytesHex"],
    "cursor" => u32(result["cursor"]).unpack1("H*") == c["cursorU32LEHex"],
    "decodeCost" => result["decodeCost"] == c["decodeSteps"],
    "semanticCost" => result["semanticCost"] == c["semanticSteps"],
    "outputBytes" => hex(result["outputs"].join.b) == c["outputHex"],
    "outputDigest" => hash_framed("rune-test-output-v1", [result["outputs"].join.b]) == c["outputDigestHex"],
    "tupleDigest" => hash_framed("rune-test-case-preprojection-v1", [
      bytes(c["caseSourcePath"]), u32(c["ordinal"]), c["caseId"].b, c["operation"].b,
      unhex(c["encodedInputHex"]), unhex(c["expectedResultBytesHex"]), unhex(c["cursorU32LEHex"]),
      unhex(c["outputHex"]), unhex(c["outputDigestHex"]), unhex(c["costBytesHex"]), g0["codec"].b
    ]) == c["tupleDigestHex"]
  }
  raise "G0 mismatch #{c["caseId"]}: #{checks}" unless checks.values.all?
  run_rows << { "id" => "g0-#{c["ordinal"].to_s.rjust(2, '0')}-#{c["caseId"]}", "machine" => mkey,
    "provenance" => "literal frozen G0 ledger row", "inputBytesHex" => c["encodedInputHex"],
    "initialBudget" => U64_MAX, "expected" => result, "g0Checks" => checks }
end

# G2 literal rows and exact budget boundary.
code_word = stream_wire(["".b])
[
  ["code-exact", code_word, U64_MAX],
  ["code-empty", stream_wire([]), U64_MAX],
  ["code-width-plus-one", stream_wire(["\xaa".b]), U64_MAX],
  ["code-malformed-tag", "\x00".b, U64_MAX],
  ["code-trailing-byte", code_word + "\x00".b, U64_MAX],
  ["code-budget-zero", code_word, 0],
  ["code-budget-four", code_word, 4],
  ["code-budget-five", code_word, 5]
].each do |id, wire, budget|
  run_rows << { "id" => id, "machine" => "code", "provenance" => "G2 literal/budget partition",
    "inputBytesHex" => hex(wire), "initialBudget" => budget, "expected" => run_word(machines["code"], wire, budget) }
end

# Exact 72-symbol word consumed by the frozen result-oracle Rune.
ledger_symbols = g0["cases"].flat_map do |c|
  [unhex(c["tupleDigestHex"]), unhex(c["expectedResultBytesHex"]).ljust(32, "\x00"),
   unhex(c["cursorU32LEHex"]).ljust(32, "\x00"), unhex(c["outputHex"]).ljust(32, "\x00"),
   unhex(c["outputDigestHex"]), unhex(c["costBytesHex"]).ljust(32, "\x00")]
end
ledger_wire = stream_wire(ledger_symbols)
run_rows << { "id" => "result-oracle-exact-72", "machine" => "resultOracle",
  "provenance" => "six exact frozen G0 fields per case in declared order", "inputBytesHex" => hex(ledger_wire),
  "initialBudget" => U64_MAX, "expected" => run_word(machines["resultOracle"], ledger_wire) }

# Primitive 5 decoder partitions, including required law bounds not instantiated by a frozen machine.
decoder_rows = []
add_decode = lambda do |id, width, bound, wire, partition|
  result, symbols = decode_stream(wire, width, bound)
  decoder_rows << { "id" => id, "width" => width, "bound" => bound, "partition" => partition,
    "inputBytesHex" => hex(wire), "expected" => result.merge("symbolsHex" => symbols&.map { |x| hex(x) }) }
end
[[0, 0], [0, 1], [31, 11], [32, 72], [0, 65_535]].each do |width, bound|
  stem = "w#{width}-n#{bound}"
  add_decode.call("#{stem}-empty", width, bound, stream_wire([]), "count=0")
  add_decode.call("#{stem}-count-plus-one", width, bound, [8].pack("C") + u32(bound + 1), "count=N+1") if bound < 65_535
  payload = "\x5a".b * width
  add_decode.call("#{stem}-one-max", width, bound, stream_wire([payload]), "payload=W") if bound >= 1
  add_decode.call("#{stem}-count-at-bound", width, bound, stream_wire(Array.new(bound, payload)), "count=N") if bound > 1
  add_decode.call("#{stem}-width-plus-one", width, bound,
    [8].pack("C") + u32(1) + [6].pack("C") + u32(width + 1) + ("\x00".b * (width + 1)), "payload=W+1") if bound >= 1
  add_decode.call("#{stem}-trailing", width, bound, stream_wire([]) + "\x00".b, "full-consumption")
end
add_decode.call("bad-stream-tag", 32, 11, "\x00".b, "unknown stream tag")
(0..3).each { |n| add_decode.call("truncated-count-#{n}", 32, 11, "\x08".b + ("\x00".b * n), "truncated count") }
add_decode.call("bad-symbol-tag", 32, 11, "\x08\x01\x00\x00\x00\x00".b, "unknown symbol tag")
(0..3).each { |n| add_decode.call("truncated-length-#{n}", 32, 11, "\x08\x01\x00\x00\x00\x06".b + ("\x00".b * n), "truncated length") }
add_decode.call("truncated-payload", 32, 11, "\x08\x01\x00\x00\x00\x06\x02\x00\x00\x00\xaa".b, "insufficient payload")

# Primitive 6 Step rows: every admitted machine state x every declared literal
# equivalence representative, plus end/type/bound/cursor/request/phase partitions.
step_rows = []
machines.each do |mkey, machine|
  literals = machine["transitions"].map { |t| t["input"]["payloadHex"] if t["input"]["kind"] == "OnSymbol" }.compact.uniq
  machine["states"].each do |state|
    literals.each_with_index do |lit, i|
      snap = { "state" => state, "phase" => "Running", "refusal" => nil, "cursor" => 0,
        "stream" => [unhex(lit)], "outputs" => [], "cost" => 0, "budget" => U64_MAX }
      event = { "kind" => "OnSymbol", "type" => machine["type"], "payloadHex" => lit }
      result = step(machine, snap, event)
      step_rows << { "id" => "#{mkey}-#{state}-literal-#{i}", "machine" => mkey,
        "partition" => "state x every distinct declared literal", "snapshot" => snap, "event" => event,
        "expected" => result.reject { |k, _| k == "snapshot" || k == "before" } }
    end
    end_snap = { "state" => state, "phase" => "Running", "refusal" => nil, "cursor" => 0,
      "stream" => [], "outputs" => [], "cost" => 0, "budget" => U64_MAX }
    end_result = step(machine, end_snap, { "kind" => "OnEnd" })
    step_rows << { "id" => "#{mkey}-#{state}-end", "machine" => mkey, "partition" => "explicit OnEnd",
      "snapshot" => end_snap, "event" => { "kind" => "OnEnd" },
      "expected" => end_result.reject { |k, _| k == "snapshot" || k == "before" } }
    sample = literals[0] || ""
    base_snap = { "state" => state, "phase" => "Running", "refusal" => nil, "cursor" => 0,
      "stream" => [unhex(sample)], "outputs" => [], "cost" => 0, "budget" => U64_MAX }
    premature = step(machine, base_snap, { "kind" => "OnEnd" })
    step_rows << { "id" => "#{mkey}-#{state}-premature-end", "machine" => mkey,
      "partition" => "OnEnd with cursor<count", "snapshot" => Marshal.load(Marshal.dump(base_snap)),
      "event" => { "kind" => "OnEnd" },
      "expected" => premature.reject { |k, _| k == "snapshot" || k == "before" } }
    [
      ["wrong-type", { "kind" => "OnSymbol", "type" => machine["type"] + "-other", "payloadHex" => sample }],
      ["cursor-exhausted", { "kind" => "OnSymbol", "type" => machine["type"], "payloadHex" => sample }]
    ].each do |part, event|
      snap = Marshal.load(Marshal.dump(base_snap))
      snap["cursor"] = snap["stream"].length if part == "cursor-exhausted"
      result = step(machine, snap, event)
      step_rows << { "id" => "#{mkey}-#{state}-#{part}", "machine" => mkey, "partition" => part,
        "snapshot" => snap, "event" => event, "expected" => result.reject { |k, _| k == "snapshot" || k == "before" } }
    end
    if machine["width"] > 0
      other = (unhex(sample).bytesize == 0 ? "\x00".b : unhex(sample).dup.tap { |x| x.setbyte(0, x.getbyte(0) ^ 1) })
      snap = Marshal.load(Marshal.dump(base_snap))
      result = step(machine, snap, { "kind" => "OnSymbol", "type" => machine["type"], "payloadHex" => hex(other) })
      step_rows << { "id" => "#{mkey}-#{state}-request-mismatch", "machine" => mkey, "partition" => "event != stream[cursor]",
        "snapshot" => snap, "event" => { "kind" => "OnSymbol", "type" => machine["type"], "payloadHex" => hex(other) },
        "expected" => result.reject { |k, _| k == "snapshot" || k == "before" } }
    end
    wide = "\x00".b * (machine["width"] + 1)
    wide_event = { "kind" => "OnSymbol", "type" => machine["type"], "payloadHex" => hex(wide) }
    wide_result = step(machine, base_snap, wide_event)
    step_rows << { "id" => "#{mkey}-#{state}-bound", "machine" => mkey, "partition" => "event payload W+1",
      "snapshot" => base_snap, "event" => wide_event,
      "expected" => wide_result.reject { |k, _| k == "snapshot" || k == "before" } }
    [["ended", "Ended", nil], ["absorbing", "Refused", "NoTransition"]].each do |part, phase, reason|
      snap = Marshal.load(Marshal.dump(end_snap)); snap["phase"] = phase; snap["refusal"] = reason
      preserved = machine["transitions"].flat_map { |t| t["emits"] }.first
      snap["outputs"] = [preserved] if preserved
      [{ "kind" => "OnEnd" }, { "kind" => "OnSymbol", "type" => machine["type"], "payloadHex" => sample }].each do |phase_event|
        suffix = phase_event["kind"] == "OnEnd" ? "end" : "symbol"
        result = step(machine, snap, phase_event)
        step_rows << { "id" => "#{mkey}-#{state}-#{part}-#{suffix}", "machine" => mkey,
          "partition" => "#{part} #{phase_event["kind"]}", "snapshot" => Marshal.load(Marshal.dump(snap)),
          "event" => phase_event,
          "expected" => result.reject { |k, _| k == "snapshot" || k == "before" } }
      end
    end
    # Budget exact-minus-one/exact for the state's end representative.
    charge = end_result["charged"]
    if charge > 0
      [charge - 1, charge].uniq.each do |budget|
        snap = Marshal.load(Marshal.dump(end_snap)); snap["budget"] = budget
        result = step(machine, snap, { "kind" => "OnEnd" })
        step_rows << { "id" => "#{mkey}-#{state}-end-budget-#{budget}", "machine" => mkey,
          "partition" => "remaining budget boundary", "snapshot" => snap, "event" => { "kind" => "OnEnd" },
          "expected" => result.reject { |k, _| k == "snapshot" || k == "before" } }
      end
    end
  end
end

# Checked U64 accumulated-cost overflow at the Step boundary.
machine = machines["code"]
overflow_snap = { "state" => machine["initial"], "phase" => "Running", "refusal" => nil, "cursor" => 0,
  "stream" => ["".b], "outputs" => [], "cost" => U64_MAX, "budget" => U64_MAX }
overflow_event = { "kind" => "OnSymbol", "type" => machine["type"], "payloadHex" => "" }
overflow_result = step(machine, overflow_snap, overflow_event)
step_rows << { "id" => "code-accumulated-cost-overflow", "machine" => "code",
  "partition" => "checked U64 accumulated cost overflow", "snapshot" => overflow_snap,
  "event" => overflow_event, "expected" => overflow_result.reject { |k, _| k == "snapshot" || k == "before" } }

mutants = [
  ["decoder-ignore-trailing", "primitive5", "G0 codec-trailing and every *-trailing row"],
  ["decoder-accept-w-plus-one", "primitive5", "element-33 and every *-width-plus-one row"],
  ["decoder-accept-n-plus-one", "primitive5", "every *-count-plus-one row"],
  ["decoder-partial-payload", "primitive5", "truncated-payload row"],
  ["first-true-wins", "primitive6", "G0 overlap-mutant"],
  ["consume-on-refusal", "primitive6", "NoTransition/Ambiguous/RequestMismatch rows require unchanged cursor"],
  ["double-consume", "primitive6", "every Continue row requires cursor+1 exactly"],
  ["event-stream-unbound", "primitive6", "every request-mismatch row"],
  ["ambient-eof", "primitive6", "empty RunWord explicitly calls OnEnd and no decoder row synthesizes end"],
  ["prefix-accept", "primitive6", "G0 vector-9"],
  ["ignore-trailing-symbol", "primitive6", "G0 vector-11/trailing-symbol"],
  ["budget-refill", "primitive6", "code budget 4 vs 5 and exact remaining-budget traces"],
  ["cost-undercharge", "primitive6", "all exact semantic costs and K-candidate overlap charges"],
  ["partial-output", "primitive6", "refusal rows preserve exact output prefix"],
  ["repeated-end-accept", "primitive6", "all Ended phase rows refuse UnexpectedEntry"],
  ["refusal-not-absorbing", "primitive6", "all Refused phase rows return same reason/cost zero"],
  ["overflow-wrap", "primitive6", "code-accumulated-cost-overflow"],
  ["host-verdict", "boundary", "all expected rows are generated from frozen IR/law; candidate is never invoked"],
  ["source-or-law-substitution", "entry", "input identity table and frozen commit/law checks"],
  ["observation-feedback", "instrumentation", "trace is derived after result and excluded from evaluator input"]
].map { |id, primitive, killed_by| { "id" => id, "primitive" => primitive, "mustBeKilledBy" => killed_by } }

hostile_result_codec = REFUSAL_TAG.map do |reason, tag|
  good = refusal_wire(reason)
  [
    { "id" => "#{reason}-trailing", "bytesHex" => hex(good + "\x00".b), "expectedRefusal" => "CodecMalformed" },
    { "id" => "#{reason}-truncated", "bytesHex" => hex(good.byteslice(0, good.bytesize - 1)), "expectedRefusal" => "CodecMalformed" }
  ]
end.flatten + [
  { "id" => "advanced-exact", "bytesHex" => "400b", "expected" => "Advanced" },
  { "id" => "advanced-trailing", "bytesHex" => "400b00", "expectedRefusal" => "CodecMalformed" },
  { "id" => "unknown-refusal-tag", "bytesHex" => "430c78ff", "expectedRefusal" => "CodecMalformed" },
  { "id" => "wrong-outcome-tag", "bytesHex" => "410b", "expectedRefusal" => "CodecMalformed" }
]
hostile_result_codec.each do |row|
  actual = decode_result_class(unhex(row["bytesHex"]))
  if row["expected"]
    raise "result codec mismatch #{row["id"]}" unless actual["kind"] == row["expected"]
  else
    raise "result codec hostility mismatch #{row["id"]}" unless actual["reason"] == row["expectedRefusal"]
  end
  row["referenceDecoded"] = actual
end

hostile_phase_codec = [
  { "id" => "running-exact", "bytesHex" => "01", "expectedPhase" => "Running" },
  { "id" => "ended-exact", "bytesHex" => "02", "expectedPhase" => "Ended" },
  { "id" => "empty", "bytesHex" => "", "expectedRefusal" => "CodecMalformed" },
  { "id" => "running-trailing", "bytesHex" => "0100", "expectedRefusal" => "CodecMalformed" },
  { "id" => "ended-trailing", "bytesHex" => "0200", "expectedRefusal" => "CodecMalformed" },
  { "id" => "refused-truncated", "bytesHex" => "03", "expectedRefusal" => "CodecMalformed" },
  { "id" => "refused-unknown", "bytesHex" => "03ff", "expectedRefusal" => "CodecMalformed" },
  { "id" => "unknown-phase", "bytesHex" => "ff", "expectedRefusal" => "CodecMalformed" }
] + REFUSAL_TAG.map do |reason, tag|
  { "id" => "refused-#{reason}", "bytesHex" => hex([3, tag].pack("C*")),
    "expectedPhase" => "Refused", "expectedReason" => reason }
end
hostile_phase_codec.each do |row|
  actual = decode_phase(unhex(row["bytesHex"]))
  if row["expectedPhase"]
    raise "phase codec mismatch #{row["id"]}" unless actual["phase"] == row["expectedPhase"] && actual["reason"] == row["expectedReason"]
  else
    raise "phase codec hostility mismatch #{row["id"]}" unless actual["reason"] == row["expectedRefusal"]
  end
  row["referenceDecoded"] = actual
end

# Keep fixture transport JSON byte-explicit. The evaluator uses byte strings,
# but no raw byte string is permitted to rely on host text encoding in output.
step_rows.each do |row|
  snapshot = row["snapshot"]
  snapshot["streamHex"] = snapshot.delete("stream").map { |payload| hex(payload) }
end

packet = {
  "schema" => "rune-finite-input-p1-independent-oracle-v1",
  "authority" => "independent TEST-first expectation only; exact sealed G0/G1/G2 plus frozen P0 IR",
  "nonclaims" => ["not Rune semantic authority", "not candidate output", "not admission or PASS", "no canonical Step wire is invented"],
  "candidateP1Inspected" => false,
  "candidateP1Invoked" => false,
  "expectationsDerivedFromCandidate" => false,
  "frozenCommit" => COMMIT,
  "inputs" => input_identities,
  "machines" => machines,
  "counts" => { "runWord" => run_rows.length, "decoder" => decoder_rows.length,
    "step" => step_rows.length, "hostileResultCodec" => hostile_result_codec.length,
    "hostilePhaseCodec" => hostile_phase_codec.length, "mutants" => mutants.length }
}

FileUtils.mkdir_p(OUT)
File.binwrite(File.join(OUT, "INPUTS.json"), canonical_json(packet))
File.binwrite(File.join(OUT, "runword-cases.json"), canonical_json({ "schema" => "p1-runword-cases-v1", "cases" => run_rows }))
File.binwrite(File.join(OUT, "decoder-cases.json"), canonical_json({ "schema" => "p1-decoder-cases-v1", "cases" => decoder_rows }))
File.binwrite(File.join(OUT, "step-cases.json"), canonical_json({ "schema" => "p1-step-cases-v1", "cases" => step_rows }))
File.binwrite(File.join(OUT, "hostile-result-codec.json"), canonical_json({ "schema" => "p1-hostile-result-codec-v1", "cases" => hostile_result_codec }))
File.binwrite(File.join(OUT, "hostile-phase-codec.json"), canonical_json({ "schema" => "p1-hostile-phase-codec-v1", "cases" => hostile_phase_codec }))
File.binwrite(File.join(OUT, "mutants.json"), canonical_json({ "schema" => "p1-mutant-obligations-v1", "mutants" => mutants }))

summary = <<~MD
  # Independent P1 TEST-first oracle

  Frozen input commit: `#{COMMIT}`.

  This packet was generated without invoking or inspecting a P1 candidate. It reads only the
  sealed G0/G1/G2 inputs and the four frozen P0 canonical IR fixtures listed in `INPUTS.json`.
  `generate_oracle.rb` contains a separate S-expression reader, IR extractor, bounded Symbol/Stream
  decoder, and total Step/RunWord evaluator.

  Exact fixture counts:

  - RunWord rows: #{run_rows.length} (12 literal G0 rows, 8 G2 rows, 1 exact 72-symbol oracle row)
  - decoder partition rows: #{decoder_rows.length}
  - Step rows: #{step_rows.length}
  - hostile canonical result-class codec rows: #{hostile_result_codec.length}
  - canonical/hostile phase codec rows: #{hostile_phase_codec.length}
  - required mutation obligations: #{mutants.length}
  - total executable expectation rows: #{run_rows.length + decoder_rows.length + step_rows.length + hostile_result_codec.length + hostile_phase_codec.length}

  Canonical-byte boundary: `inputBytesHex`, `resultClassBytesHex`, and `phaseBytesHex` are exact bytes
  defined by G1. Step has no separately specified canonical outcome wire in G1, so Step expectations
  are exact typed fields in canonical JSON; this packet deliberately does not invent a semantic wire.
  Trace rows contain only deterministic post-decision fields and are never evaluator input.

  Coverage includes all frozen declared literals at every frozen state, explicit OnEnd, wrong type,
  W+1, cursor exhaustion, event/stream substitution, Running/Ended/Refused phases, exact/minus-one
  budget boundaries, accumulated U64 overflow, full-consumption codec hostility, N/W boundary
  partitions, all-candidate ambiguity, literal G0 costs/results, and exact state/cursor/output traces.
MD
File.binwrite(File.join(OUT, "README.md"), summary)

files = %w[generate_oracle.rb verify.sh INPUTS.json README.md decoder-cases.json hostile-result-codec.json hostile-phase-codec.json mutants.json runword-cases.json step-cases.json]
manifest = files.map { |f| "#{sha(File.binread(File.join(OUT, f)))}  #{f}" }.join("\n") + "\n"
File.binwrite(File.join(OUT, "MANIFEST.sha256"), manifest)

puts JSON.generate(packet["counts"].merge("totalExpectationRows" => run_rows.length + decoder_rows.length + step_rows.length + hostile_result_codec.length + hostile_phase_codec.length))
