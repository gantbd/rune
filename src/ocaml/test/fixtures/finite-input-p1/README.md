# Independent P1 TEST-first oracle

Frozen input commit: `1014deac2e5e60f390f6fb14479872e83d5e8b4e`.

This packet was generated without invoking or inspecting a P1 candidate. It reads only the
sealed G0/G1/G2 inputs and the four frozen P0 canonical IR fixtures listed in `INPUTS.json`.
`generate_oracle.rb` contains a separate S-expression reader, IR extractor, bounded Symbol/Stream
decoder, and total Step/RunWord evaluator.

Exact fixture counts:

- RunWord rows: 21 (12 literal G0 rows, 8 G2 rows, 1 exact 72-symbol oracle row)
- decoder partition rows: 36
- Step rows: 4039
- hostile canonical result-class codec rows: 26
- canonical/hostile phase codec rows: 19
- required mutation obligations: 20
- total executable expectation rows: 4141

Canonical-byte boundary: `inputBytesHex`, `resultClassBytesHex`, and `phaseBytesHex` are exact bytes
defined by G1. Step has no separately specified canonical outcome wire in G1, so Step expectations
are exact typed fields in canonical JSON; this packet deliberately does not invent a semantic wire.
Trace rows contain only deterministic post-decision fields and are never evaluator input.

Coverage includes all frozen declared literals at every frozen state, explicit OnEnd, wrong type,
W+1, cursor exhaustion, event/stream substitution, Running/Ended/Refused phases, exact/minus-one
budget boundaries, accumulated U64 overflow, full-consumption codec hostility, N/W boundary
partitions, all-candidate ambiguity, literal G0 costs/results, and exact state/cursor/output traces.
