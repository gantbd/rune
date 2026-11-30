.PHONY: help build rust ocaml link self-assess test-oracle test-lifecycle test-tool-entrypoints test-scry-file-profile test-flow-export test-language-grammar test-smith-roundtrip test-domain-artifact test-actor-profile-v1 test-actor-profile-v1-mutations test-actor-profile-v1-release test-native-aot-spike clean clean-links

RUST_DIR := src/rust
OCAML_DIR := src/ocaml
BIN_DIR := bin

RUST_BINS := smith forge ley term
OCAML_BINS := scry t6_prover preservation_prover distinguishability_prover lattice_check ref_resolve rune_loader fold_check corpus_check machine_path_check flow_export

help:
	@echo "Build:"
	@echo "  make build       build Rune's Rust and OCaml toolchain and refresh bin symlinks"
	@echo "  make self-assess run language/toolchain checks using Rune-owned fixtures only"
	@echo "  make rust        build the Rust tool workspace"
	@echo "  make ocaml       build the OCaml workspace"
	@echo "  make link        refresh bin symlinks only"
	@echo "  make clean       clean both build trees and remove bin symlinks"
	@echo "Qualification:"
	@echo "  make test-tool-entrypoints  verify rune scry/invoke/engrave routing parity"
	@echo "  make test-lifecycle         verify Weave composition, BCM4 ObjectInvoke, and literal native Engrave"
	@echo "  make test-oracle            verify the exact Rune Oracle v7 authority and receipts"
	@echo "  make test-scry-file-profile        verify bounded regular-file Scry custody, reuse, conflict, and refusals"
	@echo "  make test-flow-export       qualify the closed flow projection fixtures"
	@echo "  make test-language-grammar  qualify isolated accepted-dialect fixtures"
	@echo "  make test-smith-roundtrip   verify presentation roundtrip on isolated fixtures"
	@echo "  make test-domain-artifact   qualify closed domain CODE/TEST materials"
	@echo "  make test-actor-profile-v1  qualify Invoke/Engrave Actor Profile equivalence"
	@echo "  make test-actor-profile-v1-mutations  prove Actor Profile regression sensitivity/restoration"
	@echo "  make test-actor-profile-v1-release  run the complete human-gated Actor Profile release qualification"
	@echo "  make test-native-aot-spike  run the bounded native transition-kernel suite"
	@echo "Knowledge corpus:"
	@echo "  Dendrite-facing FSMs and SMEs are assessed by the sibling runes repository"

build: rust ocaml link

self-assess: build
	$(MAKE) test-tool-entrypoints test-oracle test-lifecycle test-scry-file-profile test-flow-export test-language-grammar test-smith-roundtrip test-domain-artifact test-actor-profile-v1

test-lifecycle:
	sh $(OCAML_DIR)/test/run_composition_facade_v1_tests.sh
	sh $(OCAML_DIR)/test/run_bcm4_object_invoke_v1_tests.sh
	sh $(OCAML_DIR)/test/run_bcm4_literal_native_v1_tests.sh

test-oracle:
	sh $(OCAML_DIR)/test/run_oracle_core_v7_tests.sh

test-tool-entrypoints:
	sh $(OCAML_DIR)/test/run_tool_entrypoint_compatibility_tests.sh

test-scry-file-profile:
	sh $(OCAML_DIR)/test/run_scry_file_profile_v1_tests.sh

test-flow-export:
	sh $(OCAML_DIR)/test/run_flow_export_tests.sh

test-language-grammar:
	sh $(OCAML_DIR)/test/run_config_grammar_tests.sh
	sh $(OCAML_DIR)/test/run_citation_grammar_tests.sh
	sh $(OCAML_DIR)/test/run_fold_grammar_tests.sh
	sh $(OCAML_DIR)/test/run_semantic_effect_grammar_tests.sh
	sh $(OCAML_DIR)/test/run_sme_surface_grammar_tests.sh
	sh $(OCAML_DIR)/test/run_rune_loader_tests.sh

test-smith-roundtrip:
	sh $(OCAML_DIR)/test/run_smith_grounding_roundtrip_tests.sh

test-domain-artifact:
	bash $(RUST_DIR)/smith/test/run_domain_artifact.sh

test-actor-profile-v1:
	cargo test --manifest-path $(RUST_DIR)/Cargo.toml -p shared --lib
	cargo test --manifest-path $(RUST_DIR)/Cargo.toml -p smith
	cd $(OCAML_DIR) && opam exec -- dune runtest actor --force
	bash $(OCAML_DIR)/test/run_actor_profile_v1_invoke_tests.sh

test-actor-profile-v1-mutations:
	ruby $(OCAML_DIR)/test/run_actor_profile_v1_mutation_tests.rb

test-actor-profile-v1-release:
	bash $(OCAML_DIR)/test/run_actor_profile_v1_release_gate.sh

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

rust:
	cd $(RUST_DIR) && cargo build

ocaml:
	cd $(OCAML_DIR) && opam exec -- dune build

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
	ln -sf $(abspath $(RUST_DIR)/target/debug/rune-h4-evaluator-bootstrap) \
	  $(OCAML_DIR)/_build/default/frontdoor/rune-h4-evaluator-bootstrap; \
	ln -sf ../$(OCAML_DIR)/_build/default/p1/invoke.exe $(BIN_DIR)/invoke; \
	ln -sf ../$(RUST_DIR)/target/debug/smith $(BIN_DIR)/engrave

clean: clean-links
	cd $(RUST_DIR) && cargo clean
	cd $(OCAML_DIR) && opam exec -- dune clean

clean-links:
	@set -e; \
	for bin in $(RUST_BINS) $(OCAML_BINS) rune invoke engrave; do \
		rm -f $(BIN_DIR)/$$bin; \
	done; \
	rm -f $(OCAML_DIR)/_build/default/frontdoor/rune-h4-evaluator-bootstrap
