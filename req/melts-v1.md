# MELTS, first slice (v1): `rune melts record`

Status: **implemented, first slice (2026-12-17):** the producer of `rune.melts/1`, profile `boolean-single/1`. `src/ocaml/frontdoor/melts.ml`; tests in `src/ocaml/test/run_melts_v1_tests.sh` with the independent reader `melts_reader.py`. The composed profile, the semantic player in Rune, the Rune canonical form of the bundle and the observation map are not done (section 5).

## 1. What it is

Given a machine woven to a `machine-kernel-v1` object, `rune melts record OBJECT.rune.obj --run R --producer P --generation G --answer true|false --out DIR [--ns T1,...,T6]` writes the three files of a bundle: `machine.json` (the boolean table of the pinned machine), `records.jsonl` (the six records of the one decision) and `manifest.json` (the pin of both). It prints the digest of the manifest, which is the trusted digest a reader must be given out of band. A reader that follows the contract verifies the bundle from the files alone.

The table is read from the object, not written by hand: the initial state has exactly two edges, one gated by a literal and the other by its negation, neither with a precondition, an effect or an invocation. The one attempt is then run by the kernel itself (`Kernel_native.run`, the same step `rune invoke machine-kernel-v1` runs), with the host's answer as the Maybe answer, and the producer refuses to write a bundle in which the kernel and the table disagree. Nothing is performed: the kernel requests no effect, and the producer reads no clock unless no `--ns` was given.

## 2. Identities

An element is named by the path of names from the machine, never by a position: `machine:M/state:S`, `machine:M/edge:S>T` (`#K` for the K-th edge between the same two states, K from 2), `machine:M/gate:G`, `machine:M/signal:E`. Names are unique within a scope (Scry refuses a name declared twice), so a path is a key; adding an unrelated state or edge changes no other identity, and the test holds this. The same path is the subject of a fault in a refusal report (next slice), so a refusal and an observation of one element name it alike.

## 3. Laws

1. **The bytes are the contract.** Keys are sorted, there are no spaces, each line ends in LF, and the digests are over those exact bytes; the manifest pins `machine.json` and `records.jsonl`.
2. **The kernel decides, the table checks.** A bundle is written only if the kernel's own step took the edge, reached the state and named the signal that the table gives for the answer.
3. **Recording changes nothing.** The object is read and never written; the kernel's own reply for the same answers is what the bundle records.
4. **Whole or nothing.** A refused call leaves no manifest. The same call again reuses the bundle; a different bundle at the same place is a conflict, and nothing is overwritten.
5. **The host owns time.** `--ns` is six nondecreasing integers given by the host; without it the host clock is read at each record and never goes back. The kernel never sees a clock.

## 4. Tests

For both branches the bundle is read by the independent reader of this repository and, when `MELTS_EXTERNAL_READER` names a script taking the directory and the trusted digest, by that reader too; both say `verified` through record 6. Tampering is found as the verdict it is: a truncated tail and a missing file are incomplete; reordered records, a changed record, a replaced machine and a replaced manifest are invalid; a flipped answer with every digest recomputed is divergent. A machine that is not a boolean table (both gates positive, three edges out of the initial state), an answer that is no boolean, time going back, a name with a space and a source in place of an object are refused with nothing written. Seven mutants of the producer are caught. An edge between the same two states twice and a gate that is not the negation are held by the kernel's agreement check as well as by the table check, so those two mutants are equivalent and are not kept.

## 5. The Oracle teaches it

The topic `observing` (`rune oracle observing`, `src/ocaml/teaching/rune-oracle-observing-v1.grounding.rune`, pinned like the other tables) teaches what a record of a run is, how to make one, how an element is named, what the bundle pins, who owns time, the five verdicts and what a verified bundle does not say. Held by `run_oracle_observing_v1_tests.sh`: the view and the receipt are exact; every command an entry gives as an `Example` is run on a woven machine, and the bundle it writes is verified by the independent reader; an `Example, refused` is refused with the code it cites and writes no manifest; every `[code NAME]` that an entry cites is a code the command prints; and what the entries say of names and of time is read back from the bundle. Six mutants are caught.

The rule for what follows: a capability of Rune is not finished until the Oracle teaches it and the test runs what the Oracle says.

## 6. Not yet

- The Rune canonical form of the bundle (a `melts-bundle` dialect that Scry validates, a table that the Oracle teaches, corpus cases), with the JSON Lines files as its projection and a test that the two say the same.
- The observation map as a dialect derived from the validated IR, so that a consumer holding the source recovers every identity.
- The semantic player in Rune: re-running the kernel with the recorded answers from the bundle, which compares the table with the machine itself.
- The composed profile (several streams, protected inputs, effects, restart, loss and seal), after the contract for it is agreed.
