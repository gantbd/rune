#!/usr/bin/env ruby
# Independent RFTB-v1 decoder/re-encoder and hostile oracle. No Smith code is loaded.

require "digest"
require "json"

ROOT = File.expand_path("../../../../..", __dir__)
LAW_DIGEST = "12dda96d35df5b2325a500552d6ee817fdc2d32da1c1cdf7fdebef651724ba0a"
LAW_SOURCE_ID = "5da6527ab2714c0c79240aa5baabd16f563d1f066e2d56a9bbe060c10d514261"
MAX_ARTIFACT = 16_777_216

class Refusal < StandardError
  attr_reader :reason
  def initialize(reason)
    @reason = reason
    super(reason)
  end
end

class Cursor
  attr_reader :offset
  def initialize(bytes)
    @bytes = bytes
    @offset = 0
  end
  def take(n)
    raise Refusal, "CodecMalformed" if n.negative? || @offset + n > @bytes.bytesize
    value = @bytes.byteslice(@offset, n)
    @offset += n
    value
  end
  def u8; take(1).unpack1("C"); end
  def u16; take(2).unpack1("v"); end
  def u32; take(4).unpack1("V"); end
  def u64; take(8).unpack1("Q<"); end
  def done?; @offset == @bytes.bytesize; end
end

def refuse(reason)
  raise Refusal, reason
end

def atom(cursor)
  length = cursor.u16
  refuse("CodecNoncanonical") if length.zero?
  refuse("BoundExceeded") if length > 128
  bytes = cursor.take(length)
  value = bytes.dup.force_encoding(Encoding::UTF_8)
  refuse("CodecMalformed") unless value.valid_encoding?
  refuse("CodecNoncanonical") unless value.match?(/\A[A-Za-z0-9][A-Za-z0-9._-]*\z/)
  value
end

def decode(bytes)
  refuse("BoundExceeded") if bytes.bytesize > MAX_ARTIFACT
  cursor = Cursor.new(bytes)
  offsets = {}
  refuse("CodecMalformed") unless cursor.take(4) == "RFTB".b
  offsets["version"] = cursor.offset
  version = cursor.u16
  refuse("UnsupportedSemantic") unless version == 1
  offsets["source-id"] = cursor.offset
  source_id = cursor.take(32).unpack1("H*")
  offsets["law-source-id"] = cursor.offset
  law_source_id = cursor.take(32).unpack1("H*")
  offsets["law-digest"] = cursor.offset
  law_digest = cursor.take(32).unpack1("H*")
  offsets["ir-id"] = cursor.offset
  ir_id = cursor.take(32).unpack1("H*")
  offsets["symbol-atom"] = cursor.offset
  symbol = atom(cursor)
  offsets["width"] = cursor.offset
  width = cursor.u8
  offsets["bound"] = cursor.offset
  bound = cursor.u16
  refuse("BoundExceeded") if bound > 65_535
  offsets["costs"] = cursor.offset
  costs = {"on-symbol" => cursor.u64, "on-end" => cursor.u64,
           "transition" => cursor.u64, "emit" => cursor.u64}
  offsets["state-count"] = cursor.offset
  state_count = cursor.u32
  refuse("BoundExceeded") if state_count > 65_535
  offsets["states"] = cursor.offset
  states = []
  state_count.times { states << atom(cursor) }
  refuse("CodecNoncanonical") unless states.uniq.length == states.length
  offsets["initial-index"] = cursor.offset
  initial = cursor.u32
  refuse("UnresolvedReference") unless initial < states.length
  offsets["signal-count"] = cursor.offset
  signal_count = cursor.u32
  refuse("BoundExceeded") if signal_count > 65_535
  offsets["signals"] = cursor.offset
  signals = []
  signal_count.times { signals << atom(cursor) }
  refuse("CodecNoncanonical") unless signals.uniq.length == signals.length
  offsets["transition-count"] = cursor.offset
  transition_count = cursor.u32
  refuse("BoundExceeded") if transition_count > 65_535
  transitions = []
  transition_count.times do |expected_ordinal|
    transition_offset = cursor.offset
    ordinal = cursor.u32
    refuse("CodecNoncanonical") unless ordinal == expected_ordinal
    from = cursor.u32
    to = cursor.u32
    refuse("UnresolvedReference") unless from < states.length && to < states.length
    tag = cursor.u8
    input = case tag
            when 1
              length = cursor.u8
              refuse("BoundExceeded") if length > width
              {"kind" => "OnSymbol", "payloadHex" => cursor.take(length).unpack1("H*")}
            when 2
              {"kind" => "OnEnd"}
            else
              refuse("CodecMalformed")
            end
    emit_count = cursor.u16
    emits = []
    emit_count.times do
      index = cursor.u32
      refuse("UnresolvedReference") unless index < signals.length
      emits << index
    end
    transitions << {"ordinal" => ordinal, "from" => from, "to" => to,
                     "input" => input, "emits" => emits, "offset" => transition_offset}
  end
  refuse("CodecMalformed") unless cursor.done?
  {
    "sourceBytesId" => source_id, "lawSourceBytesId" => law_source_id,
    "lawDigest" => law_digest, "semanticIrId" => ir_id, "type" => symbol,
    "width" => width, "bound" => bound, "costs" => costs,
    "states" => states, "initialIndex" => initial, "signals" => signals,
    "transitions" => transitions, "offsets" => offsets
  }
end

def u8(n); [n].pack("C"); end
def u16(n); [n].pack("v"); end
def u32(n); [n].pack("V"); end
def u64(n); [n].pack("Q<"); end
def encode_atom(value); u16(value.bytesize) + value.b; end

def encode(value)
  bytes = +"RFTB".b << u16(1)
  identity_hex = [value.fetch("sourceBytesId"), value.fetch("lawSourceBytesId"),
                  value.fetch("lawDigest"), value.fetch("semanticIrId")].join
  bytes << [identity_hex].pack("H*")
  bytes << encode_atom(value.fetch("type")) << u8(value.fetch("width")) << u16(value.fetch("bound"))
  %w[on-symbol on-end transition emit].each { |key| bytes << u64(value.fetch("costs").fetch(key)) }
  bytes << u32(value.fetch("states").length)
  value.fetch("states").each { |state| bytes << encode_atom(state) }
  bytes << u32(value.fetch("initialIndex"))
  bytes << u32(value.fetch("signals").length)
  value.fetch("signals").each { |signal| bytes << encode_atom(signal) }
  bytes << u32(value.fetch("transitions").length)
  value.fetch("transitions").each do |transition|
    bytes << u32(transition.fetch("ordinal")) << u32(transition.fetch("from")) << u32(transition.fetch("to"))
    label = transition.fetch("input")
    if label.fetch("kind") == "OnSymbol"
      literal = [label.fetch("payloadHex")].pack("H*")
      bytes << u8(1) << u8(literal.bytesize) << literal
    else
      bytes << u8(2)
    end
    bytes << u16(transition.fetch("emits").length)
    transition.fetch("emits").each { |index| bytes << u32(index) }
  end
  bytes
end

def framed(domain, bytes)
  Digest::SHA256.hexdigest(u16(domain.bytesize) + domain.b + u16(1) + u8(1) + u32(bytes.bytesize) + bytes)
end

def assert(label, condition)
  abort "FAIL #{label}" unless condition
end

def expected_transitions(machine, signal_names)
  state_index = machine.fetch("states").each_with_index.to_h
  signal_index = signal_names.each_with_index.to_h
  machine.fetch("transitions").map do |transition|
    label = transition.fetch("input")
    input = if label.fetch("kind") == "OnSymbol"
              {"kind" => "OnSymbol", "payloadHex" => label.fetch("payloadHex")}
            else
              {"kind" => "OnEnd"}
            end
    {"ordinal" => transition.fetch("ordinal"),
     "from" => state_index.fetch(transition.fetch("from")),
     "to" => state_index.fetch(transition.fetch("to")),
     "input" => input,
     "emits" => transition.fetch("emits").map { |name| signal_index.fetch(name) }}
  end
end

def validate_authority(value, machine, signal_names)
  refuse("RequestMismatch") unless value.fetch("sourceBytesId") == machine.fetch("sourceBytesId")
  refuse("RequestMismatch") unless value.fetch("lawSourceBytesId") == LAW_SOURCE_ID
  refuse("RequestMismatch") unless value.fetch("lawDigest") == LAW_DIGEST
  refuse("RequestMismatch") unless value.fetch("semanticIrId") == machine.fetch("semanticIrId")
  refuse("RequestMismatch") unless value.fetch("type") == machine.fetch("type")
  refuse("RequestMismatch") unless value.fetch("width") == machine.fetch("width")
  refuse("RequestMismatch") unless value.fetch("bound") == machine.fetch("bound")
  refuse("RequestMismatch") unless value.fetch("costs") == machine.fetch("costs")
  refuse("RequestMismatch") unless value.fetch("states") == machine.fetch("states")
  refuse("RequestMismatch") unless value.fetch("initialIndex") == machine.fetch("states").index(machine.fetch("initial"))
  refuse("RequestMismatch") unless value.fetch("signals") == signal_names
  actual_transitions = value.fetch("transitions").map { |row| row.reject { |key, _| key == "offset" }}
  refuse("RequestMismatch") unless actual_transitions == expected_transitions(machine, signal_names)
  value
end

def expect_refusal(label, expected, bytes, machine, signal_names)
  begin
    validate_authority(decode(bytes), machine, signal_names)
    abort "FAIL #{label}: accepted"
  rescue Refusal => error
    abort "FAIL #{label}: #{error.reason}, expected #{expected}" unless error.reason == expected
  end
end

def expect_any_refusal(label, bytes, machine, signal_names)
  begin
    validate_authority(decode(bytes), machine, signal_names)
    abort "FAIL #{label}: accepted"
  rescue Refusal
    # Any closed typed refusal is sufficient for a structurally shifted vector.
  end
end

def validate_artifact_id(bytes, claimed)
  actual = framed("rune-finite-input-table-artifact-v1", bytes)
  refuse("RequestMismatch") unless claimed == actual
  actual
end

manifest = JSON.parse(File.binread(File.join(__dir__, "oracle.json")))
inputs = JSON.parse(File.binread(File.join(ROOT, "src/ocaml/test/fixtures/finite-input-p1/INPUTS.json")))
signals = {"code" => ["finite-input-accepted"], "advanced" => ["test-passed"], "resultOracle" => ["test-passed"]}

manifest.fetch("subjects").each do |subject|
  bytes = File.binread(File.join(__dir__, subject.fetch("file")))
  value = decode(bytes)
  machine = inputs.fetch("machines").fetch(subject.fetch("key"))
  validate_authority(value, machine, signals.fetch(subject.fetch("key")))
  assert("#{subject.fetch('key')} re-encode", encode(value) == bytes)
  assert("#{subject.fetch('key')} raw digest", Digest::SHA256.hexdigest(bytes) == subject.fetch("rawSha256"))
  assert("#{subject.fetch('key')} ArtifactId", framed("rune-finite-input-table-artifact-v1", bytes) == subject.fetch("artifactId"))
  validate_artifact_id(bytes, subject.fetch("artifactId"))
  assert("#{subject.fetch('key')} source ID", value.fetch("sourceBytesId") == machine.fetch("sourceBytesId"))
  assert("#{subject.fetch('key')} law source ID", value.fetch("lawSourceBytesId") == LAW_SOURCE_ID)
  assert("#{subject.fetch('key')} law digest", value.fetch("lawDigest") == LAW_DIGEST)
  assert("#{subject.fetch('key')} IR ID", value.fetch("semanticIrId") == machine.fetch("semanticIrId"))
  assert("#{subject.fetch('key')} type", value.fetch("type") == machine.fetch("type"))
  assert("#{subject.fetch('key')} width/bound", [value.fetch("width"), value.fetch("bound")] == [machine.fetch("width"), machine.fetch("bound")])
  assert("#{subject.fetch('key')} costs", value.fetch("costs") == machine.fetch("costs"))
  assert("#{subject.fetch('key')} states", value.fetch("states") == machine.fetch("states"))
  assert("#{subject.fetch('key')} initial", value.fetch("states").fetch(value.fetch("initialIndex")) == machine.fetch("initial"))
  assert("#{subject.fetch('key')} signals", value.fetch("signals") == signals.fetch(subject.fetch("key")))
end

base_path = File.join(__dir__, manifest.fetch("subjects").first.fetch("file"))
base = File.binread(base_path)
decoded = decode(base)
base_machine = inputs.fetch("machines").fetch("code")
base_signals = signals.fetch("code")
offsets = decoded.fetch("offsets")
mutations = []
mutate = lambda do |label, reason, at, replacement|
  bytes = base.dup
  bytes[at, replacement.bytesize] = replacement
  expect_refusal(label, reason, bytes, base_machine, base_signals)
  mutations << label
end
mutate.call("magic", "CodecMalformed", 0, "X")
mutate.call("version", "UnsupportedSemantic", offsets.fetch("version"), u16(2))
mutate.call("source identity", "RequestMismatch", offsets.fetch("source-id"), "\xff".b)
mutate.call("law source identity", "RequestMismatch", offsets.fetch("law-source-id"), "\xff".b)
mutate.call("law digest", "RequestMismatch", offsets.fetch("law-digest"), "\xff".b)
mutate.call("semantic IR identity", "RequestMismatch", offsets.fetch("ir-id"), "\xff".b)
mutate.call("symbol type", "RequestMismatch", offsets.fetch("symbol-atom") + 2, "X")
mutate.call("atom zero length", "CodecNoncanonical", offsets.fetch("symbol-atom"), u16(0))
mutate.call("atom length bound", "BoundExceeded", offsets.fetch("symbol-atom"), u16(129))
mutate.call("atom invalid UTF-8", "CodecMalformed", offsets.fetch("symbol-atom") + 2, "\xff".b)
mutate.call("width", "RequestMismatch", offsets.fetch("width"), u8(1))
mutate.call("bound", "RequestMismatch", offsets.fetch("bound"), u16(2))
mutate.call("cost", "RequestMismatch", offsets.fetch("costs"), u64(2))
mutate.call("state count bound", "BoundExceeded", offsets.fetch("state-count"), u32(65_536))
wrong_state_count = base.dup
wrong_state_count[offsets.fetch("state-count"), 4] = u32(2)
expect_any_refusal("state vector count", wrong_state_count, base_machine, base_signals)
mutations << "state-vector-count"
mutate.call("state field", "RequestMismatch", offsets.fetch("states") + 2, "X")
mutate.call("initial index", "UnresolvedReference", offsets.fetch("initial-index"), u32(3))
mutate.call("signal count bound", "BoundExceeded", offsets.fetch("signal-count"), u32(65_536))
mutate.call("signal field", "RequestMismatch", offsets.fetch("signals") + 2, "X")
mutate.call("transition count bound", "BoundExceeded", offsets.fetch("transition-count"), u32(65_536))
wrong_transition_count = base.dup
wrong_transition_count[offsets.fetch("transition-count"), 4] = u32(1)
expect_refusal("transition vector count", "CodecMalformed", wrong_transition_count, base_machine, base_signals)
mutations << "transition-vector-count"
first_transition = decoded.fetch("transitions").first.fetch("offset")
mutate.call("ordinal", "CodecNoncanonical", first_transition, u32(1))
mutate.call("from index", "UnresolvedReference", first_transition + 4, u32(3))
mutate.call("to index", "UnresolvedReference", first_transition + 8, u32(3))
mutate.call("input tag", "CodecMalformed", first_transition + 12, u8(0))
second_transition = decoded.fetch("transitions").fetch(1).fetch("offset")
mutate.call("signal index", "UnresolvedReference", second_transition + 15, u32(1))
expect_refusal("truncated", "CodecMalformed", base.byteslice(0, base.bytesize - 1), base_machine, base_signals)
expect_refusal("trailing", "CodecMalformed", base + "\x00".b, base_machine, base_signals)
expect_refusal("oversized artifact", "BoundExceeded", "\x00".b * (MAX_ARTIFACT + 1), base_machine, base_signals)
mutations.concat(%w[truncated trailing oversized-artifact])

advanced_subject = manifest.fetch("subjects").find { |subject| subject.fetch("key") == "advanced" }
advanced = File.binread(File.join(__dir__, advanced_subject.fetch("file")))
advanced_value = decode(advanced)
advanced_machine = inputs.fetch("machines").fetch("advanced")
advanced_signals = signals.fetch("advanced")
advanced_offsets = advanced_value.fetch("offsets")
state0 = advanced_offsets.fetch("states")
state1 = state0 + 4
duplicate_state = advanced.dup
duplicate_state[state1 + 2, 2] = "q0"
expect_refusal("state uniqueness", "CodecNoncanonical", duplicate_state, advanced_machine, advanced_signals)
mutations << "state-uniqueness"
reordered_states = advanced.dup
first_atom = reordered_states.byteslice(state0, 4)
second_atom = reordered_states.byteslice(state1, 4)
reordered_states[state0, 4] = second_atom
reordered_states[state1, 4] = first_atom
expect_refusal("state vector order", "RequestMismatch", reordered_states, advanced_machine, advanced_signals)
mutations << "state-vector-order"
advanced_transition = advanced_value.fetch("transitions").first.fetch("offset")
long_label = advanced.dup
long_label.setbyte(advanced_transition + 13, 33)
expect_refusal("label length bound", "BoundExceeded", long_label, advanced_machine, advanced_signals)
mutations << "label-length-bound"
changed_label = advanced.dup
changed_label.setbyte(advanced_transition + 14, changed_label.getbyte(advanced_transition + 14) ^ 0xff)
expect_refusal("label literal field", "RequestMismatch", changed_label, advanced_machine, advanced_signals)
mutations << "label-literal-field"

begin
  validate_artifact_id(base, "00" * 32)
  abort "FAIL external ArtifactId substitution: accepted"
rescue Refusal => error
  abort "FAIL external ArtifactId substitution: #{error.reason}" unless error.reason == "RequestMismatch"
end
mutations << "external-artifact-id"

# Identity checks are authorization checks after structural decode.
identity_subject = manifest.fetch("subjects").first
{
  "source-id" => inputs.fetch("machines").fetch("code").fetch("sourceBytesId"),
  "law-source-id" => LAW_SOURCE_ID,
  "law-digest" => LAW_DIGEST,
  "ir-id" => inputs.fetch("machines").fetch("code").fetch("semanticIrId")
}.each do |field, expected|
  altered = base.dup
  altered.setbyte(offsets.fetch(field), altered.getbyte(offsets.fetch(field)) ^ 0xff)
  value = decode(altered)
  expect_refusal(field, "RequestMismatch", altered, base_machine, base_signals) unless value.fetch({"source-id"=>"sourceBytesId", "law-source-id"=>"lawSourceBytesId", "law-digest"=>"lawDigest", "ir-id"=>"semanticIrId"}.fetch(field)) == expected
end

puts "PASS independent RFTB-v1 codec 3 decode/re-encode + #{mutations.length} hostile structures"
