.PHONY: help build rust ocaml link self-assess test-tool-entrypoints test-scry-stdin test-flow-export test-theory-grounding test-corpus-self-assessment test-grounding test-sme-surfaces test-routed-sme-surfaces test-tui-grounding test-data-lifecycle-grounding test-audit-routing test-itdd test-bdd test-uadd test-development-adversary test-fsm-cycle-routing test-context-engineering-grounding test-harness-grounding test-rust-grounding test-tech-stack-grounding test-cross-cutting-doctrines test-domain-doctrine-expansion test-operational-decision-disciplines test-release-packaging-routing test-smith-grounding-roundtrip test-domain-artifact test-native-aot-spike clean clean-links

RUST_DIR := src/rust
OCAML_DIR := src/ocaml
BIN_DIR := bin

RUST_BINS := smith forge ley term
OCAML_BINS := scry t6_prover preservation_prover distinguishability_prover lattice_check ref_resolve rune_loader fold_check corpus_check machine_path_check flow_export

help:
	@echo "Build:"
	@echo "  make build       build runes/src/{rust,ocaml} and refresh bin symlinks"
	@echo "  make self-assess  run Rune-owned corpus structure, routing, method, and roundtrip checks"
	@echo "  make test-tool-entrypoints  compare canonical Invoke/Engrave entrypoints with Scry/Smith compatibility behavior"
	@echo "  make test-scry-stdin  verify exact Rune validation over a non-seekable stdin pipe"
	@echo "  make test-flow-export  validate flow runes and render Mermaid, PlantUML, RDF, and SHACL"
	@echo "  make test-theory-grounding  verify invocable theory grounding for ambient SMEs"
	@echo "  make test-corpus-self-assessment  check local corpus syntax and cross-file routes"
	@echo "  make rust        build the Rust tool workspace"
	@echo "  make ocaml       build the OCaml workspace"
	@echo "  make link        refresh bin symlinks only"
	@echo "  make test-grounding  verify shared SME/FSM responsibility boundaries"
	@echo "  make test-sme-surfaces  verify layered SME surface grammar"
	@echo "  make test-routed-sme-surfaces  verify every routed SME has all three surfaces"
	@echo "  make test-tui-grounding  verify terminal-UI grounding and routing"
	@echo "  make test-data-lifecycle-grounding  verify retention/disposition grounding"
	@echo "  make test-audit-routing  verify retrospective implementation-audit routing"
	@echo "  make test-itdd      verify TDD/ITDD selection, framing, and SME routing"
	@echo "  make test-bdd       verify BDD/instrumented-BDD frames and SME routing"
	@echo "  make test-uadd      verify user-acceptance-driven development and its real acceptance gate"
	@echo "  make test-development-adversary  verify SME separation and adversarial gates in all development frames"
	@echo "  make test-fsm-cycle-routing  verify FSM cycle-shape grounding routing"
	@echo "  make test-context-engineering-grounding  verify model-context grounding and routing"
	@echo "  make test-harness-grounding  verify test-harness engineering grounding and routing"
	@echo "  make test-rust-grounding  verify layered Rust engineering grounding"
	@echo "  make test-tech-stack-grounding  verify attributable Axon/Dendrite language kernels"
	@echo "  make test-cross-cutting-doctrines  verify attributable strategy-to-SRE doctrine kernels"
	@echo "  make test-domain-doctrine-expansion  verify data/network/identity/humanism/creativity/refactoring plus activity FSMs"
	@echo "  make test-operational-decision-disciplines  verify privacy/cost/outcome doctrine plus activity FSMs"
	@echo "  make test-release-packaging-routing  verify release decisions recall packaging grounding"
	@echo "  make test-smith-grounding-roundtrip  verify lossless grounding Markdown roundtrip"
	@echo "  make test-domain-artifact  qualify the closed non-Turing domain artifact and domain-rust material"
	@echo "  make test-native-aot-spike  qualify the native kernel, trust/authorization, reproducible bundle, and benchmark"
	@echo "  make clean       clean both build trees and remove bin symlinks"

build: rust ocaml link

self-assess: build
	$(MAKE) test-tool-entrypoints test-scry-stdin test-flow-export test-theory-grounding test-corpus-self-assessment test-sme-surfaces test-routed-sme-surfaces test-development-adversary test-itdd test-bdd test-uadd test-fsm-cycle-routing test-smith-grounding-roundtrip test-domain-artifact

test-tool-entrypoints:
	sh $(OCAML_DIR)/test/run_tool_entrypoint_compatibility_tests.sh

test-scry-stdin:
	sh $(OCAML_DIR)/test/run_scry_stdin_tests.sh

test-flow-export:
	sh $(OCAML_DIR)/test/run_flow_export_tests.sh

test-theory-grounding:
	sh $(OCAML_DIR)/test/run_theory_grounding_tests.sh

test-corpus-self-assessment:
	sh src/ocaml/test/run_corpus_self_assessment_tests.sh

rust:
	cd $(RUST_DIR) && cargo build

ocaml:
	cd $(OCAML_DIR) && opam exec -- dune build

test-grounding:
	sh $(OCAML_DIR)/test/run_grounding_boundary_tests.sh

test-sme-surfaces:
	sh $(OCAML_DIR)/test/run_sme_surface_grammar_tests.sh

test-routed-sme-surfaces:
	sh $(OCAML_DIR)/test/run_routed_sme_surface_coverage_tests.sh

test-tui-grounding:
	sh $(OCAML_DIR)/test/run_tui_grounding_tests.sh

test-data-lifecycle-grounding:
	sh $(OCAML_DIR)/test/run_data_lifecycle_grounding_tests.sh

test-audit-routing:
	sh $(OCAML_DIR)/test/run_audit_routing_tests.sh

test-itdd:
	sh $(OCAML_DIR)/test/run_itdd_tests.sh

test-bdd:
	sh $(OCAML_DIR)/test/run_bdd_tests.sh

test-uadd:
	sh $(OCAML_DIR)/test/run_uadd_tests.sh

test-development-adversary:
	sh $(OCAML_DIR)/test/run_development_adversary_tests.sh

test-fsm-cycle-routing:
	sh $(OCAML_DIR)/test/run_fsm_cycle_routing_tests.sh

test-context-engineering-grounding:
	sh $(OCAML_DIR)/test/run_context_engineering_grounding_tests.sh

test-harness-grounding:
	sh $(OCAML_DIR)/test/run_test_harness_grounding_tests.sh

test-rust-grounding:
	sh $(OCAML_DIR)/test/run_rust_grounding_tests.sh

test-tech-stack-grounding:
	bash $(OCAML_DIR)/test/run_tech_stack_grounding_tests.sh

test-cross-cutting-doctrines:
	bash $(OCAML_DIR)/test/run_cross_cutting_doctrine_tests.sh

test-domain-doctrine-expansion:
	bash $(OCAML_DIR)/test/run_domain_doctrine_expansion_tests.sh

test-operational-decision-disciplines:
	bash $(OCAML_DIR)/test/run_operational_decision_disciplines_tests.sh

test-release-packaging-routing:
	sh $(OCAML_DIR)/test/run_release_packaging_routing_tests.sh

test-smith-grounding-roundtrip:
	sh $(OCAML_DIR)/test/run_smith_grounding_roundtrip_tests.sh

test-domain-artifact:
	bash $(RUST_DIR)/smith/test/run_domain_artifact.sh

test-native-aot-spike:
	bash $(RUST_DIR)/smith/test/run_native_aot_spike.sh
	bash $(RUST_DIR)/smith/test/run_native_aot_hypothesis.sh
	bash $(RUST_DIR)/smith/test/run_native_aot_smith_candidate.sh
	bash $(RUST_DIR)/smith/test/run_native_aot_trust_closure.sh
	bash $(RUST_DIR)/smith/test/run_native_aot_authorization.sh
	bash $(RUST_DIR)/smith/test/run_native_aot_release_bundle.sh
	bash $(RUST_DIR)/smith/test/run_native_aot_reproducibility.sh
	bash $(RUST_DIR)/smith/test/run_native_aot_build_environment.sh
	bash $(RUST_DIR)/smith/test/run_native_aot_transparency.sh
	bash $(RUST_DIR)/smith/test/run_native_aot_admission.sh
	bash $(RUST_DIR)/smith/test/run_native_aot_benchmark.sh

link:
	mkdir -p $(BIN_DIR)
	@set -e; \
	for bin in $(RUST_BINS); do \
		ln -sf ../$(RUST_DIR)/target/debug/$$bin $(BIN_DIR)/$$bin; \
	done; \
	for bin in $(OCAML_BINS); do \
		ln -sf ../$(OCAML_DIR)/_build/default/$$bin.exe $(BIN_DIR)/$$bin; \
	done; \
	ln -sf ../$(OCAML_DIR)/_build/default/frontdoor/rune.exe $(BIN_DIR)/rune; \
	ln -sf ../$(OCAML_DIR)/_build/default/p1/invoke.exe $(BIN_DIR)/invoke; \
	ln -sf ../$(RUST_DIR)/target/debug/smith $(BIN_DIR)/engrave

clean: clean-links
	cd $(RUST_DIR) && cargo clean
	cd $(OCAML_DIR) && opam exec -- dune clean

clean-links:
	@set -e; \
	for bin in $(RUST_BINS) $(OCAML_BINS) rune invoke engrave; do \
		rm -f $(BIN_DIR)/$$bin; \
	done
