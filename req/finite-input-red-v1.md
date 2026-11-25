# Finite-input Rune candidate: strict RED qualification v1

Status: external `PreProjection`/RED qualification only. The attached files are candidate Rune sources, not admitted Rune, canonical IR, executable TEST evidence, semantic proof, or PASS. This document has no semantic authority. The exact candidate bytes must remain unchanged through the GREEN re-gate; any byte or law change restarts G0.

## Custody and incumbent refusal

Baseline commit: `2c8d649ede86be4fbe7a9e231120505b2af2e973`.

| Candidate | bytes | raw SHA-256 | SourceBytesId |
|---|---:|---|---|
| `fsm/rune-finite-input-advanced-test.machine.rune` | 17988 | `c672bff7867f6ef224458b276d1f31cbac0e61bf31e7abb4b82c7b7e5e815734` | `c9ccb14c1bca52ec1bfe693f9f89abb6f2a75c35ec531b68fd09d9fc2f2b3571` |
| `fsm/rune-finite-input-result-oracle-test.machine.rune` | 91928 | `91c29ef10c79f09fb3a5b0bba5f43bc5f9ccd7d6175743dc69719f17ea1ba25e` | `8f3b2d1b05f284fda6987a6169247e34a49bfeb18c0fa1c0a0cbc8956d861863` |
| `fsm/fixtures/rune-finite-input-overlap-mutant.machine.rune` | 17988 | `23c9031e4a8e7167a19b24dd4c73562b29924c962569c4c76f91c39057536890` | `9c7825492f19ac4de49baaa9d9c23c7673aa82a3bcce9c605166fc1651a1cd06` |

`SourceBytesId = SHA-256(U16LE(domain-byte-length) || UTF8("rune-source-bytes-v1") || U16LE(1) || U8(1) || U32LE(source-byte-length) || exact-source-bytes)`.

Reproducible incumbent identity: source parent commit `2c8d649ede86be4fbe7a9e231120505b2af2e973`; build command `cd src/ocaml && opam exec -- dune build scry.exe`; opam switch `default`; OCaml `5.4.1`; dune `3.22.2`; resulting `_build/default/scry.exe` raw SHA-256 `5368b1fb92be0967e79bf8da7af4e9a271a2299a1879dd0daa13fde33bcf0b06`. The manifest-bound `evidence/g0-scry-rebuilds.txt` records two clean local builds with identical bytes and explicitly limits the claim. The separately installed `/Users/brian/.bin/scry` is not a custody identity for this packet.

Each exact candidate returns exit status 3 and no stdout. The advanced and mutant sources return:

`scry: 1:1: node rune: machine 'rune-finite-input-advanced-test': unknown clause (input-symbol …) — the grammar is closed (skip not)`

The result-oracle source returns the same refusal with machine name `rune-finite-input-result-oracle-test`. This is the required RED result. It proves only incumbent closed-grammar refusal and custody, never future semantics.

## Proposed finite wire

- Symbol: `06 || payload-length-U32LE || payload`, with payload length at most 32.
- Stream: `08 || symbol-count-U32LE || symbol*`, with count at most the machine's declared finite `(input-stream (vector N SymbolType))` bound and mandatory full byte consumption. `N` is encoded in the admitted type and may range only from 0 through 65535. The Advanced candidate declares `N=11`; the result-oracle candidate declares `N=72`. This is one generic vector law and one codec tag, not separate Rune kinds or profiles.
- Expected result class uses only existing canonical wire pieces: `40 || 0b` for `Advanced` with absent refusal; `43 || 0c || 78 || canonical-refusal-tag` for `Refused(reason)`.
- Canonical refusal tags used here: `NoTransition=01`, `AmbiguousTransition=02`, `BoundExceeded=07`, `CodecMalformed=09`, `MissingRequiredEntry=17`, `UnexpectedEntry=18`.
- Cursor is U32LE. Cost is `DecodeSteps-U64LE || SemanticSteps-U64LE`.
- `OutputDigest = HashFramed("rune-test-output-v1", [(1, exact-output-bytes)])`.
- `TupleDigest = HashFramed("rune-test-case-preprojection-v1", fields 1..11)`: case source bytes, ordinal U32LE, UTF-8 case ID, UTF-8 `RunWord`, exact encoded input, canonical expected-result-class bytes, cursor U32LE, exact output, OutputDigest, exact cost bytes, exact proposed-codec UTF-8.
- Exact proposed-codec string bound into each of the twelve Advanced-operation tuples: `symbol=06|u32le-length|payload<=32;stream=08|u32le-count<=11|symbol*;full-consumption;outcome=40+0b-advanced|43+0c+78+canonical-refusal-tag;cursor=u32le;cost=u64le-decode+u64le-semantic`. Its `<=11` is the Advanced candidate's declared instantiation of the generic stream law; the enclosing result-oracle stream independently instantiates the same law with `N=72`.

The ordinary result-oracle candidate consumes, per case, six 32-byte symbols: TupleDigest; expected-result-class right-zero-padded; cursor right-zero-padded; output right-zero-padded; OutputDigest; cost right-zero-padded. It reaches its success signal only after all 72 symbols and explicit `on-end`.

## Exact result rows

Success output is UTF-8 `test-passed`; its OutputDigest is `f73d3920eea5c3bd771389c5d804355622859d082f3d770949108091349b397a`. Empty OutputDigest is `05e639911b84be5f233ce07c098626fa861e657483cab91634d18aadefc6a0c7`.

`fsm/fixtures/rune-finite-input-preprojection-cases-v1.json` is the independently authored, manifest-bound literal preimage ledger. It contains every exact case source path and hash, encoded input byte, ordinal, case ID, operation, expected result byte, cursor byte, output byte, OutputDigest, cost byte, proposed-codec byte string, finite derivation statement, and recomputed TupleDigest. Its authority is only the explicit codec and finite transition-table algebra written there; no candidate execution or projected output was used to derive an expectation.

| # | case | TupleDigest | expected-result bytes | cursor | output | decode/semantic cost |
|---:|---|---|---|---:|---|---:|
| 1 | exact-success | `8f0bc4909df8ccf731c056f482f9e802a603865d52de42281aca193920c96189` | `400b` | 10 | `test-passed` | 375/409 |
| 2 | element-31 | `a2665c41da09fbcf63529eeaab322dfdc76ada1d47d67bfcb1785f405025fbec` | `430c7801` | 0 | empty | 41/66 |
| 3 | element-33 | `9444eaa98091e413f9e0c09960a75ace748f1b5c62492203fa9273178e359f46` | `430c7807` | 0 | empty | 10/0 |
| 4 | vector-9 | `13b833af35e09ddfd261a6bd1c8c0884a4ddbfbeac671f66b69d41d47c1188be` | `430c7817` | 9 | empty | 338/373 |
| 5 | vector-11 | `fda5348d2be74cc7d5e5bd7a06bd4f351fa128125f20d28d4cc0177a467a8840` | `430c7818` | 10 | empty | 412/407 |
| 6 | malformed-tag | `db6313b9ddcd6a90f0132269cc79f7c7fc672e4a0b24441a4e3a700e20b7c383` | `430c7809` | 0 | empty | 1/0 |
| 7 | codec-trailing | `cba3f0cbfc3161c1de91caf43bea1bf7574a65e69ba615d866807b72feac3fd2` | `430c7809` | 0 | empty | 6/0 |
| 8 | wrong-symbol | `62911f8598aae9d72a7a6a584629df2b5deb53f4a4c2248c9bb8fe70cab7c13b` | `430c7801` | 0 | empty | 375/66 |
| 9 | premature-end | `3d408c71d52895a5753b0afd92bccef69e69ea2f85fea31a26e35026963e567a` | `430c7817` | 0 | empty | 5/1 |
| 10 | trailing-symbol | `a5a145da4284da34c2e978249d543e83cd24adcddaed54ca3ab1af01620c628d` | `430c7818` | 10 | empty | 412/407 |
| 11 | overlap-mutant | `e9cb22fbe05e2b943547d6f7b8acfd44ea6b265c1eed94b6c63e56c3752cc4ec` | `430c7802` | 0 | empty | 42/66 |
| 12 | failed-probe | `421770c45528387b7f6a38b55fa92c554f8bdd3360eb761e104922da60742cef` | `400b` | 10 | `test-passed` | 375/409 |

## Invalidation and post-CODE gate

No `SemanticIrId` or actual projected result is asserted. After canonical CODE admission, the actual `SemanticIrId`, decoded input, result class, cursor, output, cost, canonical bytes, and reference/Smith/Scry traces must replace the PreProjection qualification and reproduce under the exact frozen TEST bytes. Any mismatch, source change, candidate-derived expectation, private helper path, source echo, or host-supplied verdict invalidates the qualification.
