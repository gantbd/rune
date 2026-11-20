# Theory-by-domain canvas: Rune and Dendrite

This is a bounded survey of the shared Rune toolchain and its Dendrite serving
boundary, not a certification of every SME entry or every line of code. The
inventory at review time is 47 OCaml/Rust source files under `rune/src` and 16
Elixir source files under `dendrite/lib`. The rows below inspect representative
decision-bearing paths. The 46 roles reachable from `sme/triggers.fold.rune`
still require entry-by-entry warrant review before anyone can claim that the
whole ambient corpus is theoretically grounded.

Use `grounding-ambient-sme` at a material SME recommendation. `theory` identifies
the warrant and transfer assumptions, `researcher` checks its primary source,
and `rigor` challenges the inference. This canvas is an index into that work,
not a replacement for reading those role bodies. A formal model proves a
property *within the model*; a standard states a contract or accepted practice;
an executable check supplies local evidence. None implies the other two.

| Domain and code anchor | Foundational model and bounded claim | Standard or authoritative contract | Applied evidence and remaining limit |
| --- | --- | --- | --- |
| Rune grammar and typed validation — `src/ocaml/scry.ml` | A parse tree belongs to an accepted language only when syntax and semantic predicates hold: `valid(x) = parse(x) ∧ constraints(x)`. Rejection is a structural claim, not proof that authored prose is true. | [OCaml language manual](https://ocaml.org/manual/) governs implementation semantics; Rune's own `req/language-surface.md` and Scry define the domain contract. | Positive and negative Scry fixtures, including malformed grounding, fold, FSM, and flow cases. The accepted-language boundary is testable; SME adequacy remains a human/domain judgment. |
| Machine pathways — `src/ocaml/machine_path_check.ml` | For graph `G=(V,E)`, all declared states must be reachable from the initial state and able to reach the terminal. A required stage `m` dominates terminal `t` when `t ∉ Reach(G−{m}, initial)`. This is structural dominance, not runtime execution or success. | Rune FSM definitions are the authoritative contract; [ISO/IEC/IEEE 29119-3:2021](https://www.iso.org/standard/79429.html) covers test documentation, not FSM correctness. | `machine_path_check` verifies sinks, reachability, and required stages; FSM/ITDD tests assert selected routes. A passing graph can still encode the wrong user outcome. |
| Dependency closure — `src/ocaml/rune_loader.ml` | Three-color DFS over **resolved file paths**: an edge into gray is a cycle; black is fully explored. This distinguishes a cycle from a shared diamond. | The `rune-loader.machine.rune` contract and Rune reference-resolution rules, not a generic network standard. | Diamond, alias, missing-reference, and cycle fixtures. Resolved-path identity is local filesystem identity, not semantic equivalence of two Rune bodies. |
| Projection and recovery — `src/rust/smith/src/main.rs`, `src/rust/shared/src/ir.rs` | A useful roundtrip law is `decode(encode(x)) = x` for the represented value. Smith's tests establish recovery for tested inputs, often through embedded Rune source; presentation alone can be lossy. | [Rust Reference](https://doc.rust-lang.org/reference/) governs the implementation language; Rune IR and Scry define the exchange semantics. | Smith roundtrip tests compare recovered canonical values. They do not prove arbitrary Markdown/diagram edits preserve Rune meaning. |
| Architectural flows and provenance — `src/ocaml/flow/flow_model.ml`, `dendrite/lib/rune_mcp/surface_projection.ex` | A typed directed multigraph models entities/boundaries and labelled edges. Source and projection digests identify exact bytes, not the truth of a flow claim. | [RDF 1.1 Concepts](https://www.w3.org/TR/rdf11-concepts/), [SHACL](https://www.w3.org/TR/shacl/), and [PROV-O](https://www.w3.org/TR/prov-o/) cover graph representation, constraint checking, and provenance respectively. | Rune checks unique IDs and in-graph references; generated SHACL Core checks RDF shape/cardinality/type. No conforming external SHACL run was available here; neither graph layer verifies real network, identity, or data movement. |
| Identity and authorization — `dendrite/lib/dendrite/auth.ex`, `dendrite/lib/dendrite/auth/gate.ex` | Token acceptance is a predicate over issuance record, expiry, and audience. `authenticated(caller)` does not by itself imply `authorized(caller, action, resource)`. Opaque-token entropy and secure secret comparison address guessing/timing, not all access-control policy. | [RFC 6749](https://www.rfc-editor.org/rfc/rfc6749) defines the client-credentials grant; [NIST SP 800-63-4](https://www.nist.gov/publications/nist-sp-800-63-4-digital-identity-guidelines) is current digital-identity guidance. | Auth and HTTP gate tests exercise token issuance, rejection, expiry, and audience. The in-memory token map does not currently prune expired entries; assess capacity/lifecycle before treating long-running issuance as bounded. |
| Network and OTP runtime — `dendrite/lib/dendrite/http.ex`, `dendrite/lib/rune_mcp/server.ex`, `dendrite/lib/rune_mcp/subprocess.ex` | Model requests as state transitions with explicit failure/timeout paths. A local timeout bounds a call; it does not automatically prove every descendant process or distributed request is terminated. | [RFC 9110](https://www.rfc-editor.org/rfc/rfc9110.html) for HTTP semantics; [Erlang/OTP design principles](https://www.erlang.org/docs/25/design_principles/users_guide.html) for process/supervision design. | Dendrite tests cover supervision, HTTP, and timeout behavior. Real deployment and cross-process failure evidence remain separate from unit tests. |
| SME routing and evidence identity — `sme/triggers.fold.rune`, `dendrite/lib/rune_mcp/surface_projection.ex` | Fold is a deterministic set union over matched tags; the source/surface SHA-256 digests provide version identity. Neither routing nor a digest proves that an SME's recommendation is adequate. | [PROV-O](https://www.w3.org/TR/prov-o/) provides a provenance vocabulary; Rune fold and Dendrite query contracts own the actual routing semantics. | `fold_check`, `query_fold`, and surface tests check role routing and exact-content attribution. Material entries still need the theory→source→assumptions→counterexample review in `req/theory-grounding.md`. |

## Findings to keep separate

Critical to this request: the previous theory role gave a warrant/source check,
but did not explicitly demand a code observation, applicable mathematical
model, standard, and falsifying applied check. `sme/theory.grounding.rune` now
asks for that chain while refusing decorative mathematics. The identity and
architecture SME citations were brought to the current NIST 800-63-4 and
ISO/IEC/IEEE 42010:2022 editions; tester's test-documentation citation is
updated to 29119-3:2021. Edition currency does not certify the advice built
on it.

Adjacent, retained for follow-up rather than silently folded into this
theory change:

- `dendrite/lib/rune_mcp/server.ex`'s module documentation still says there
  is no `DynamicSupervisor` and no subprocess timeout; its implementation and
  tests now use both. Correct this documentation in a Dendrite-owned slice.
- Dendrite's in-memory opaque-token store retains expired token records until
  process restart. Capacity and revocation policy deserve an identity/operations
  review; this survey does not infer an exploitable vulnerability from that fact.
- The generated SHACL graph has no external-processor conformance result in
  this environment. Keep Rune-side graph checks and RDF-side SHACL claims
  distinct, and add a conforming processor run when the dependency is available.
- This is a representative code-path canvas, not a per-entry review of all 46
  routed roles, and it has not canvassed Axon, Engram, Forge, or Pies. A file
  inventory alone finds 759, 559, 21, and 818 source/script files respectively
  in those projects (the count is not a code or theory audit). Review their
  runtime boundaries and the remaining ambient entries by domain before
  making a workspace-wide claim. Prioritize identity/network/data and
  instrumentation attack paths where a false assurance claim matters most;
  then cover language/runtime, UI, operations, and human/outcome domains.
