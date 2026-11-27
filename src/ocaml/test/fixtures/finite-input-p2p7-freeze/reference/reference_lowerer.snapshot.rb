#!/usr/bin/env ruby
# frozen_string_literal: true

# Independent bounded reference lowerer for the four frozen finite-input Runes.
# This implementation does not execute or import candidate Scry.

require "digest"
require "fileutils"
require "json"

OUT = File.expand_path(__dir__)
ROOT = File.expand_path("../../../../..", OUT)
SOURCES = [
  "fsm/rune-finite-input-code-v1.machine.rune",
  "fsm/rune-finite-input-advanced-test.machine.rune",
  "fsm/rune-finite-input-result-oracle-test.machine.rune",
  "fsm/fixtures/rune-finite-input-overlap-mutant.machine.rune"
].freeze
SOURCE_HASHES = {
  "fsm/rune-finite-input-code-v1.machine.rune" => "237ed4ca370def33d364b352bcef0074057a4753cd70e865b071569512275bc6",
  "fsm/rune-finite-input-advanced-test.machine.rune" => "c672bff7867f6ef224458b276d1f31cbac0e61bf31e7abb4b82c7b7e5e815734",
  "fsm/rune-finite-input-result-oracle-test.machine.rune" => "3fc3c1cb68b9f45e705c6c97ad22cd55792349b855111764464950e478919e74",
  "fsm/fixtures/rune-finite-input-overlap-mutant.machine.rune" => "23c9031e4a8e7167a19b24dd4c73562b29924c962569c4c76f91c39057536890"
}.freeze
G1_HASH = "12dda96d35df5b2325a500552d6ee817fdc2d32da1c1cdf7fdebef651724ba0a"

class Parser
  def initialize(bytes)
    @s = bytes
    @i = 0
    raise "source exceeds independent 2 MiB bound" if bytes.bytesize > 2 * 1024 * 1024
  end

  def parse_one
    value = parse
    ws
    raise "trailing source bytes at #{@i}" unless @i == @s.bytesize
    value
  end

  private

  def ws
    @i += 1 while @i < @s.bytesize && [9, 10, 13, 32].include?(@s.getbyte(@i))
  end

  def parse
    ws
    raise "unexpected end" if @i >= @s.bytesize
    case @s.getbyte(@i)
    when 40 then list
    when 34 then string
    else atom
    end
  end

  def list
    @i += 1
    values = []
    loop do
      ws
      raise "unterminated list" if @i >= @s.bytesize
      if @s.getbyte(@i) == 41
        @i += 1
        return values
      end
      values << parse
      raise "node bound exceeded" if values.length > 200_000
    end
  end

  def string
    @i += 1
    out = +""
    loop do
      raise "unterminated string" if @i >= @s.bytesize
      c = @s.getbyte(@i)
      @i += 1
      return out if c == 34
      if c == 92
        raise "truncated escape" if @i >= @s.bytesize
        e = @s.getbyte(@i)
        @i += 1
        out << case e
               when 92 then "\\"
               when 34 then '"'
               when 110 then "\n"
               when 114 then "\r"
               when 116 then "\t"
               when 98 then "\b"
               else raise "unsupported escape"
               end
      else
        out << c
      end
    end
  end

  def atom
    start = @i
    @i += 1 while @i < @s.bytesize && ![9, 10, 13, 32, 40, 41, 34].include?(@s.getbyte(@i))
    raise "empty atom" if @i == start
    @s.byteslice(start, @i - start)
  end
end

def emit_atom(value)
  return value if value.match?(/\A[^\s()";]+\z/) && !value.empty?
  escaped = value.each_byte.map do |byte|
    case byte
    when 92 then "\\\\"
    when 34 then '\\"'
    when 10 then "\\n"
    when 13 then "\\r"
    when 9 then "\\t"
    when 8 then "\\b"
    else byte.chr
    end
  end.join
  '"' + escaped + '"'
end

def unquoted_atom?(value)
  !value.empty? && value.match?(/\A[^\s()";]+\z/)
end

def emit(value)
  return emit_atom(value) unless value.is_a?(Array)
  body = +""
  value.each_with_index do |item, index|
    previous = value[index - 1] if index.positive?
    body << " " if index.positive? && previous.is_a?(String) && item.is_a?(String) &&
                          unquoted_atom?(previous) && unquoted_atom?(item)
    body << emit(item)
  end
  "(" + body + ")"
end

def clauses(node, head)
  node.drop(2).select { |x| x.is_a?(Array) && x[0] == head }
end

def one(node, head)
  xs = clauses(node, head)
  raise "expected exactly one #{head}" unless xs.length == 1
  xs[0]
end

def edge_clauses(edge, head)
  edge.drop(1).select { |x| x.is_a?(Array) && x[0] == head }
end

def edge_one(edge, head)
  xs = edge_clauses(edge, head)
  raise "expected exactly one edge #{head}" unless xs.length == 1
  xs[0]
end

def rosetta(node)
  r = one(node, "rosetta")
  result = {}
  r.drop(1).each do |field|
    raise "bad rosetta field" unless field.is_a?(Array) && field[0].is_a?(String)
    result[field[0]] = field.drop(1)
  end
  %w[intent values outcomes who what when where why how extent examples].each do |k|
    raise "missing rosetta #{k}" unless result.key?(k)
  end
  result
end

def lower(source)
  root = Parser.new(source).parse_one
  raise "not one machine" unless root.is_a?(Array) && root[0] == "machine" && root[1].is_a?(String)
  raise "machine form bound" if root.length > 100_000

  name = root[1]
  symbol = one(root, "input-symbol")
  stream = one(root, "input-stream")
  cost = one(root, "input-cost")
  initial = one(root, "initial")
  states = clauses(root, "state")
  signals = clauses(root, "signal")
  edges = clauses(root, "edge")
  raise "finite declarations malformed" unless symbol.length == 3 && stream.length == 2 && cost.length == 5
  raise "initial malformed" unless initial.length == 2

  type = symbol[1]
  width = symbol[2]
  vector = stream[1]
  raise "symbol declaration malformed" unless width.is_a?(Array) && width[0] == "bytes" && width.length == 2
  raise "stream declaration malformed" unless vector.is_a?(Array) && vector[0] == "vector" && vector.length == 3 && vector[2] == type
  expected_cost_heads = %w[on-symbol on-end transition emit]
  raise "cost order malformed" unless cost.drop(1).map(&:first) == expected_cost_heads

  state_names = states.map { |s| s[1] }
  signal_names = signals.map { |s| s[1] }
  raise "duplicate state" unless state_names.uniq == state_names
  raise "duplicate signal" unless signal_names.uniq == signal_names

  transitions = []
  emitted = []
  outgoing = Hash.new(0)
  edges.each do |edge|
    from = edge_one(edge, "from")[1]
    to = edge_one(edge, "to")[1]
    labels = edge_clauses(edge, "on-symbol") + edge_clauses(edge, "on-end")
    raise "edge must have one input label" unless labels.length == 1
    label = labels[0]
    input = if label[0] == "on-end"
              raise "on-end arity" unless label.length == 1
              ["input", "end"]
            else
              raise "on-symbol arity/type" unless label.length == 3 && label[1] == type
              ["input", ["symbol", label[1], label[2]]]
            end
    emits = edge_clauses(edge, "emit").map { |e| raise "emit arity" unless e.length == 2; e[1] }
    emitted.concat(emits)
    outgoing[from] += 1
    transitions << ["transition", ["from", from], ["to", to], input, ["emits", *emits]]
  end

  top_r = rosetta(root)
  compass = ["compass", ["intent", *top_r["intent"]], ["values", *top_r["values"]], ["outcomes", *top_r["outcomes"]]]
  narrative = ["narrative", *%w[who what when where why how extent examples].map { |k| [k, *top_r[k]] }]
  input = ["input", ["symbol", type, width], ["stream", vector], ["cost", *cost.drop(1)]]
  events = ["events", *emitted.uniq.sort.map { |e| ["event", e] }]
  rungs = ["rungs", *state_names.select { |s| outgoing[s] > 0 }.map { |s| ["rung", s, "compelled"] }]
  posts = ["postconditions", *states.map { |s| ["postcondition", ["state", s[1]], rosetta(s)["outcomes"]] }]

  actor = ["actor", name, ["states", *state_names], ["initial", initial[1]], input, events,
           compass, narrative, ["rune-source", root]]
  actor << rungs if rungs.length > 1
  actor << posts
  actor << ["transitions", *transitions]
  emit(actor) + "\n"
end

def u16le(n)
  [n].pack("v")
end

def u32le(n)
  [n].pack("V")
end

def framed(domain, value)
  Digest::SHA256.hexdigest(u16le(domain.bytesize) + domain + u16le(1) + [1].pack("C") + u32le(value.bytesize) + value)
end

def deep_copy(value)
  Marshal.load(Marshal.dump(value))
end

FileUtils.mkdir_p(File.join(OUT, "expected"))
FileUtils.mkdir_p(File.join(OUT, "hostile"))

actual_g1_hash = Digest::SHA256.file(File.join(ROOT, "req/finite-input-design-v1.md")).hexdigest
raise "G1 schema bytes changed" unless actual_g1_hash == G1_HASH

records = []
expected_by_source = {}
SOURCES.each do |relative|
  source = File.binread(File.join(ROOT, relative))
  source_hash = Digest::SHA256.hexdigest(source)
  raise "frozen source changed: #{relative}" unless source_hash == SOURCE_HASHES.fetch(relative)
  ir = lower(source)
  base = File.basename(relative, ".machine.rune")
  path = File.join(OUT, "expected", "#{base}.semantic-ir.sexp")
  File.binwrite(path, ir)
  expected_by_source[relative] = ir
  records << {
    "source" => relative,
    "sourceRawSha256" => source_hash,
    "fixture" => path.delete_prefix(OUT + "/"),
    "fixtureBytes" => ir.bytesize,
    "fixtureRawSha256" => Digest::SHA256.hexdigest(ir),
    "semanticIrId" => framed("rune-semantic-ir-v1", ir)
  }
end

code_ir = expected_by_source.fetch(SOURCES[0])
code_ast = Parser.new(code_ir).parse_one

def find_input(actor)
  actor.find { |x| x.is_a?(Array) && x[0] == "input" }
end

def find_transitions(actor)
  actor.find { |x| x.is_a?(Array) && x[0] == "transitions" }
end

hostile = []
def hostile_write(hostile, name, bytes, refusal)
  path = File.join(OUT, "hostile", "#{name}.semantic-ir.sexp")
  File.binwrite(path, bytes)
  hostile << { "fixture" => path.delete_prefix(OUT + "/"), "rawSha256" => Digest::SHA256.hexdigest(bytes), "expectedRefusal" => refusal }
end

hostile_write(hostile, "trailing-byte", code_ir + "x", { "reason" => "CodecMalformed", "tag" => 9 })
hostile_write(hostile, "malformed-unclosed", code_ir.sub(/\)\n\z/, "\n"), { "reason" => "CodecMalformed", "tag" => 9 })
hostile_write(hostile, "trailing-space", code_ir + " ", { "reason" => "CodecNoncanonical", "tag" => 10 })
hostile_write(hostile, "extra-newline", code_ir + "\n", { "reason" => "CodecNoncanonical", "tag" => 10 })
hostile_write(hostile, "leading-whitespace", " " + code_ir, { "reason" => "CodecNoncanonical", "tag" => 10 })
hostile_write(hostile, "pretty-printed", code_ir.sub(")(initial", ")\n(initial"), { "reason" => "CodecNoncanonical", "tag" => 10 })

reordered = deep_copy(code_ast)
input = find_input(reordered)
input[1], input[2] = input[2], input[1]
hostile_write(hostile, "reordered-input-fields", emit(reordered) + "\n", { "reason" => "CodecNoncanonical", "tag" => 10 })

missing = deep_copy(code_ast)
find_input(missing).delete_at(3)
hostile_write(hostile, "missing-input-cost", emit(missing) + "\n", { "reason" => "MissingRequiredEntry", "tag" => 23 })

duplicate = deep_copy(code_ast)
dup_input = find_input(duplicate)
dup_input.insert(2, deep_copy(dup_input[1]))
hostile_write(hostile, "duplicate-input-symbol", emit(duplicate) + "\n", { "reason" => "DuplicateDeclaration", "tag" => 19 })

legacy = deep_copy(code_ast)
transition = find_transitions(legacy)[1]
transition[3] = ["on", "finite-input-accepted"]
hostile_write(hostile, "legacy-on-in-finite-transition", emit(legacy) + "\n", { "reason" => "UnsupportedSemantic", "tag" => 16 })

manifest = {
  "schema" => "p0-independent-oracle-v1",
  "method" => "bounded independent Ruby S-expression parser, finite-input actor-IR lowerer, canonical compact serializer, and independent SHA-256 framing",
  "candidateScryInvoked" => false,
  "g0Commit" => "0ee68684393e1c4b75d293995ab78605e395706b",
  "g1DesignSha256" => G1_HASH,
  "g2CodeSourceSha256" => "237ed4ca370def33d364b352bcef0074057a4753cd70e865b071569512275bc6",
  "expected" => records,
  "hostile" => hostile
}
File.binwrite(File.join(OUT, "oracle-manifest.json"), JSON.pretty_generate(manifest) + "\n")
