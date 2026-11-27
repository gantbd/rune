# Runes corpus separation

The active Dendrite-facing knowledge corpus moved from this repository to the
sibling `runes/` repository. Rune retains the language, deterministic tools,
compiler/tool FSMs, qualification machines, fixtures, and immutable historical
evidence. No active Rune build or self-assessment reads the sibling corpus.

The custody manifest in `../runes/migration/rune-corpus-split-v1.json` binds the
81 SME/fold artifacts and 29 advisory FSMs by their exact SHA-256 digests. Seven
unambiguously corpus-owned requirements moved with them. Historical evidence and
old paths remain historical claims and were not rewritten.

## Dormant corpus-test residuals removed from Rune

The following scripts tested live advisory corpus content rather than Rune
language semantics. They were removed from the active language repository. Their
last Rune path and exact pre-removal digest are retained here so a Runes-owned
test may deliberately recover and adapt one without treating it as compiler law.
Implementation-coupled scripts were not transplanted automatically.

| SHA-256 | Former Rune path |
| --- | --- |
| `385ebc5f9a0617fd2b4a558741f38dc8fa83fc866f9e416e0214f856d7a2750b` | `src/ocaml/test/run_audit_routing_tests.sh` |
| `bbf6aa0d664a0452f60038409c04e8d725a759e768a30d07a600b2cad6b983b4` | `src/ocaml/test/run_bdd_tests.sh` |
| `3b2326691ac2a8a5807624c10a34751431ae518b2a9982234d564b41073ac8dc` | `src/ocaml/test/run_bounded_agent_development_tests.sh` |
| `e9b10c63cc82902c6396a346530092c3f23844154bd68b7fc98991b34e9127d3` | `src/ocaml/test/run_context_engineering_grounding_tests.sh` |
| `ac17635be5507966c93c9b93abc7dce0a1122bf3b72563b15a4f69daac8a1f59` | `src/ocaml/test/run_corpus_self_assessment_tests.sh` |
| `df627812a9ff594d1145cb6fad87017286c71db011b140da1eb677ae426ac8ae` | `src/ocaml/test/run_cross_cutting_doctrine_tests.sh` |
| `b1464e36a10ef08420549779a3eac9b1583b334cb6245b65e8ff5129234ba4ce` | `src/ocaml/test/run_data_lifecycle_grounding_tests.sh` |
| `73164daf816845f1a496ee328ef6b82910924133d57ae4f193c85f684308ffc2` | `src/ocaml/test/run_development_adversary_tests.sh` |
| `37c8c0e39fa9738824f42d988a83c6ac58d676f22a1487fea1368ba3ab517dc4` | `src/ocaml/test/run_domain_doctrine_expansion_tests.sh` |
| `5c3c1aff431cbb33c82707d4e8e936fe0f6f2180739791c1b80eb522a6a5ba26` | `src/ocaml/test/run_fsm_cycle_routing_tests.sh` |
| `fba44f0f14898b19eaeb8dd2d9fa27548cbecb13b182b253c5cc3363ec7ec9b6` | `src/ocaml/test/run_grounding_boundary_tests.sh` |
| `6f71c7600bb26696156c05a614bc170cf002708b6d58d0b9e20b8fbdf3d7fb7b` | `src/ocaml/test/run_itdd_tests.sh` |
| `dee5931fcb111f1c059fee2cb6e0fe9f823966ef57008cb27a128090efe77d83` | `src/ocaml/test/run_operational_decision_disciplines_tests.sh` |
| `ba46cdaf0e9e7482c7c6cd83dfa31f2a0155902da3d46d5d838e6a101160543c` | `src/ocaml/test/run_release_packaging_routing_tests.sh` |
| `96c7a02f9c04482acd16585eed642a94a7e1f5b10434e873da977348a8edca81` | `src/ocaml/test/run_routed_sme_surface_coverage_tests.sh` |
| `dfa9eb5836d823da4ef830779baf3b3ef4ba743e9b8b25c2c6a4f30c30e4400e` | `src/ocaml/test/run_rust_grounding_tests.sh` |
| `a5296593f833f7a82f99d55400a5f3cdc751dd4f596f59e12c808095c67f55d0` | `src/ocaml/test/run_tech_stack_grounding_tests.sh` |
| `bf4222564e76ff39832ffc19cc239533235a5ff8aa8a975bbaca42630b846095` | `src/ocaml/test/run_test_harness_grounding_tests.sh` |
| `96cbbf3d037139d0a32e042e207d921721b54dbcbb2be379b8e34c0006d422ba` | `src/ocaml/test/run_theory_grounding_tests.sh` |
| `6931a9b0657b27658a59fa53fa2399019a963977137a259dcef5942998c3a722` | `src/ocaml/test/run_tui_grounding_tests.sh` |
| `8e354a01b7478a7acc2b7eb642f24042bcb4acb36435a4a2daf9dae5936ed3b6` | `src/ocaml/test/run_uadd_tests.sh` |

## Boundary

Rune may validate any Rune source supplied by a caller, including Runes corpus
files, but it must not discover, load, or judge that corpus implicitly. Runes and
Dendrite own corpus routing, SME adequacy, method selection, and live-corpus
conformance. Any future shared check must accept explicit caller-supplied paths
and must not restore a repository-level dependency from Rune to Runes.
