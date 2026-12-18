.PHONY: test-scribe-edit test-scribe-edit-corpus test-quick test-fast test-sha256-stream test-container-layout test-container-body test-container-cascade test-container-tag test-container-frame test-machine-product test-machine-compose test-scry-composition test-weave-composition test-invoke-composition test-engrave-composition test-engrave-fixed test-fixed-geometry test-symbol-bounds test-table-stream-model test-table-stream-header test-table-stream test-scry-admission test-scry-atom-closure test-refusal-teaching test-oracle-topic test-oracle-authoring test-oracle-observing test-admission-property test-composition-admission-property test-mutation-hygiene test-refusal-corpus test-refusal-record test-melts test-scry-forms test-stream-certificate test-layout-model test-flat test-machine-data-stream test-sha256 test-machine-data-engrave test-machine-data-invoke test-atom-resolution test-machine-data-weave test-scry-limits test-data-forms qualify-atoms test-atom-receipts test-completeness test-refine test-expand test-scribe-repo test-weave-targets test-augur test-scribe test-consumer-contract test-engrave-targets test-elf-execution test-x86-64-encoder test-container-elf test-isa-subset test-native-golden test-target-table test-standalone help build rust ocaml link self-assess test-observation test-machine-kernel test-kernel-unification test-engrave-machine-kernel test-self-hosting test-domain-native test-sexp-reference test-lifecycle-driver test-machine-data-design test-machine-data-fsms test-lowering-catalogue test-target-table test-scribe test-augur test-consumer-contract test-engrave-targets test-container-elf test-elf-execution test-isa-subset test-x86-64-encoder test-native-golden test-oracle test-lifecycle test-projection test-tool-entrypoints test-scry-file-profile test-flow-export test-language-grammar test-actor-profile-v1 clean clean-links

RUST_DIR := src/rust
OCAML_DIR := src/ocaml
BIN_DIR := bin

OCAML_BINS := t6_prover preservation_prover distinguishability_prover lattice_check ref_resolve rune_loader fold_check corpus_check machine_path_check flow_export

help:
	@echo "Build:"
	@echo "  make build       build Rune's Rust and OCaml toolchain and refresh bin symlinks"
	@echo "  make test-fast       self-assess without the mutation checks (not a gate)"
	@echo "  make self-assess run language/toolchain checks using Rune-owned fixtures only"
	@echo "  make rust        build the Rust tool workspace"
	@echo "  make ocaml       build the OCaml workspace"
	@echo "  make link        refresh bin symlinks only"
	@echo "  make clean       clean both build trees and remove bin symlinks"
	@echo "Qualification:"
	@echo "  make test-tool-entrypoints  verify rune scry/invoke/engrave routing parity"
	@echo "  make test-lifecycle         verify Weave composition, BCM4 Invoke, and literal native Engrave"
	@echo "  make test-projection        verify weave --target rust over machine and domain IR: projection, codecs, custody, refusals, rustc"
	@echo "  make test-machine-kernel    verify the machine-kernel-v1 Weave profile: closed admission, deterministic table object, kernel decision order"
	@echo "  make test-engrave-machine-kernel verify the signed machine-kernel-v1 executable equals Invoke for every request"
	@echo "  make test-self-hosting      verify Rune lifecycle FSMs run natively through Scry, Weave, and Engrave and match their IR"
	@echo "  make test-domain-native     verify scalar domain IR compiles natively: encoders equal the assembler, results equal compiled Rust"
	@echo "  make test-kernel-unification verify the machine kernel equals Actor Profile v1 on every machine both admit"
	@echo "  make test-sexp-reference    verify the executable spec of the canonical s-expression printer equals OCaml on every repo IR"
	@echo "  make test-observation       verify Oracle L16 terminal observations: RED/USE/golden signals, refusals as evidence, inert sinks"
	@echo "  make test-oracle            verify the exact Rune Oracle v7 authority and receipts"
	@echo "  make test-scry-file-profile        verify bounded regular-file Scry custody, reuse, conflict, and refusals"
	@echo "  make test-flow-export       qualify the closed flow projection fixtures"
	@echo "  make test-language-grammar  qualify isolated accepted-dialect fixtures"
	@echo "  make test-actor-profile-v1  qualify the Smith-free Actor Profile (shared codecs and OCaml actor)"
	@echo "Knowledge corpus:"
	@echo "  Consumer-facing FSMs and SMEs are assessed by the sibling runes repository"

build: rust ocaml link

self-assess: build
	$(MAKE) test-standalone test-tool-entrypoints test-oracle test-observation test-machine-kernel test-kernel-unification test-engrave-machine-kernel test-self-hosting test-domain-native test-sexp-reference test-lifecycle-driver test-machine-data-design test-machine-data-fsms test-lowering-catalogue test-atom-receipts test-target-table test-scribe test-scribe-edit test-scribe-edit-corpus test-scribe-repo test-weave-targets test-augur test-expand test-refine test-completeness test-data-forms test-scry-limits test-machine-data-weave test-atom-resolution test-machine-data-invoke test-machine-data-stream test-machine-data-engrave test-sha256 test-sha256-stream test-container-layout test-container-body test-container-cascade test-container-tag test-container-frame test-machine-product test-machine-compose test-scry-composition test-weave-composition test-invoke-composition test-engrave-composition test-engrave-fixed test-fixed-geometry test-symbol-bounds test-table-stream-model test-table-stream-header test-table-stream test-scry-admission test-scry-atom-closure test-refusal-teaching test-oracle-topic test-oracle-authoring test-oracle-observing test-admission-property test-composition-admission-property test-mutation-hygiene test-refusal-corpus test-refusal-record test-melts test-scry-forms test-stream-certificate test-flat test-layout-model test-consumer-contract test-engrave-targets test-container-elf test-elf-execution test-isa-subset test-x86-64-encoder test-native-golden test-lifecycle test-projection test-scry-file-profile test-flow-export test-language-grammar test-actor-profile-v1

# The baseline checks of every suite; the mutation checks are skipped and said to be skipped. For day-to-day work, never a gate.
test-fast:
	MUTANT_SKIP=1 $(MAKE) self-assess

test-lifecycle:
	sh $(OCAML_DIR)/test/run_composition_facade_v1_tests.sh
	sh $(OCAML_DIR)/test/run_bcm4_object_invoke_v1_tests.sh
	sh $(OCAML_DIR)/test/run_bcm4_literal_native_v1_tests.sh

test-projection:
	sh $(OCAML_DIR)/test/run_weave_project_rust_v1_tests.sh
	sh $(OCAML_DIR)/test/run_weave_project_rust_domain_v1_tests.sh
	sh $(OCAML_DIR)/test/run_rust_quality_gates_tests.sh

test-kernel-unification:
	sh $(OCAML_DIR)/test/run_kernel_unification_v1_tests.sh

test-lowering-catalogue:
	sh $(OCAML_DIR)/test/run_lowering_catalogue_v1_tests.sh

test-machine-data-fsms:
	sh $(OCAML_DIR)/test/run_machine_data_v1_fsms_tests.sh

test-machine-data-design:
	sh $(OCAML_DIR)/test/run_machine_data_v1_design_tests.sh

test-standalone:
	@sh src/ocaml/test/run_standalone_gate.sh .

qualify-atoms:
	cd src/ocaml && opam exec -- dune build ./frontdoor/atom_oracle.exe ./frontdoor/rune.exe ./scry.exe
	cd src/ocaml/test && PYTHONDONTWRITEBYTECODE=1 python3 atom_qualify.py write

test-machine-data-engrave:
	@sh src/ocaml/test/run_machine_data_engrave_v1_tests.sh

test-sha256:
	@sh src/ocaml/test/run_sha256_v1_tests.sh

test-sha256-stream:
	@sh src/ocaml/test/run_sha256_stream_v1_tests.sh

test-container-layout:
	@sh src/ocaml/test/run_container_layout_v1_tests.sh

test-container-body:
	@sh src/ocaml/test/run_container_body_v1_tests.sh

test-container-cascade:
	@sh src/ocaml/test/run_container_cascade_v1_tests.sh

test-container-tag:
	@sh src/ocaml/test/run_container_tag_v1_tests.sh

test-container-frame:
	@sh src/ocaml/test/run_container_frame_v1_tests.sh

test-machine-product:
	@sh src/ocaml/test/run_machine_product_v1_tests.sh

test-machine-compose:
	@sh src/ocaml/test/run_machine_compose_v1_tests.sh

test-scry-composition:
	@sh src/ocaml/test/run_scry_composition_v1_tests.sh

test-weave-composition:
	@sh src/ocaml/test/run_weave_composition_v1_tests.sh

test-invoke-composition:
	@sh src/ocaml/test/run_invoke_composition_v1_tests.sh

test-fixed-geometry:
	@sh src/ocaml/test/run_fixed_geometry_v1_tests.sh

test-symbol-bounds:
	@sh src/ocaml/test/run_symbol_bounds_v1_tests.sh

test-table-stream-model:
	@sh src/ocaml/test/run_table_stream_model_v1_tests.sh

test-table-stream-header:
	@sh src/ocaml/test/run_table_stream_header_v1_tests.sh

test-table-stream:
	@sh src/ocaml/test/run_table_stream_v1_tests.sh

test-scry-admission:
	@sh src/ocaml/test/run_scry_admission_v1_tests.sh

test-scry-atom-closure:
	@sh src/ocaml/test/run_scry_atom_closure_v1_tests.sh

test-refusal-teaching:
	@sh src/ocaml/test/run_refusal_teaching_v1_tests.sh

test-oracle-topic:
	@sh src/ocaml/test/run_oracle_topic_v1_tests.sh

test-refusal-corpus:
	@sh src/ocaml/test/run_refusal_corpus_v1_tests.sh

test-mutation-hygiene:
	@sh src/ocaml/test/run_mutation_hygiene_v1_tests.sh

# the quick tier: seconds to a few minutes, no mutants, safe to run after every edit (the corpus holds every refusal rule, the table and the Oracle topics are checked, no suite mutates the tree)
test-quick:
	@cd $(OCAML_DIR) && opam exec -- dune build ./frontdoor/rune.exe ./scry.exe
	@MUTANT_SKIP=1 PROPERTY_CASES=60 $(MAKE) test-standalone test-refusal-teaching test-refusal-corpus test-oracle-topic test-oracle-authoring test-oracle-observing test-admission-property test-composition-admission-property test-mutation-hygiene

test-admission-property:
	@sh src/ocaml/test/run_admission_property_v1_tests.sh

test-melts:
	@sh src/ocaml/test/run_melts_v1_tests.sh

test-refusal-record:
	@sh src/ocaml/test/run_refusal_record_v1_tests.sh

test-composition-admission-property:
	@sh src/ocaml/test/run_composition_admission_property_v1_tests.sh

test-oracle-observing:
	@sh src/ocaml/test/run_oracle_observing_v1_tests.sh

test-oracle-authoring:
	@sh src/ocaml/test/run_oracle_authoring_v1_tests.sh

test-scry-forms:
	@sh src/ocaml/test/run_scry_forms_v1_tests.sh

test-engrave-fixed:
	@sh src/ocaml/test/run_engrave_fixed_v1_tests.sh

test-engrave-composition:
	@sh src/ocaml/test/run_engrave_composition_v1_tests.sh

test-stream-certificate:
	@sh src/ocaml/test/run_stream_certificate_v1_tests.sh

test-flat:
	@sh src/ocaml/test/run_flat_v1_tests.sh

test-layout-model:
	@sh src/ocaml/test/run_layout_model_v1_tests.sh

test-machine-data-invoke:
	@sh src/ocaml/test/run_machine_data_invoke_v1_tests.sh

test-machine-data-stream:
	@sh src/ocaml/test/run_machine_data_stream_v1_tests.sh

test-atom-resolution:
	@sh src/ocaml/test/run_atom_resolution_v1_tests.sh

test-machine-data-weave:
	@sh src/ocaml/test/run_machine_data_weave_v1_tests.sh

test-scry-limits:
	@sh src/ocaml/test/run_scry_limits_v3_tests.sh

test-data-forms:
	@sh src/ocaml/test/run_data_forms_v1_tests.sh

test-atom-receipts:
	@sh src/ocaml/test/run_atom_receipts_v1_tests.sh

test-completeness:
	sh src/ocaml/test/run_completeness_v1_tests.sh

test-refine:
	sh src/ocaml/test/run_refine_v1_tests.sh

test-expand:
	sh src/ocaml/test/run_expand_v1_tests.sh

test-augur:
	@sh src/ocaml/test/run_augur_v1_tests.sh

test-weave-targets:
	@sh src/ocaml/test/run_weave_targets_v1_tests.sh

test-scribe-repo:
	@sh src/ocaml/test/run_scribe_repo_v1_tests.sh

test-scribe:
	@sh src/ocaml/test/run_scribe_v1_tests.sh

test-scribe-edit:
	@sh src/ocaml/test/run_scribe_edit_v1_tests.sh

test-scribe-edit-corpus:
	@sh src/ocaml/test/run_scribe_edit_corpus_v1_tests.sh

test-consumer-contract:
	@sh src/ocaml/test/run_consumer_contract_v0_tests.sh

test-engrave-targets:
	@sh src/ocaml/test/run_engrave_targets_v1_tests.sh

test-container-elf:
	@sh src/ocaml/test/run_container_elf_v1_tests.sh

test-x86-64-encoder:
	@sh src/ocaml/test/run_x86_64_encoder_v1_tests.sh

test-elf-execution:
	@sh src/ocaml/test/run_elf_execution_v1_tests.sh

test-isa-subset:
	@sh src/ocaml/test/run_isa_subset_v1_tests.sh

test-native-golden:
	@sh src/ocaml/test/run_native_image_golden_v1.sh

test-target-table:
	@sh src/ocaml/test/run_target_table_v1_tests.sh

test-lifecycle-driver:
	sh $(OCAML_DIR)/test/run_lifecycle_driver_v1_tests.sh

test-sexp-reference:
	sh $(OCAML_DIR)/test/run_sexp_hum_reference_tests.sh

test-domain-native:
	sh $(OCAML_DIR)/test/run_domain_native_v1_tests.sh

test-self-hosting:
	sh $(OCAML_DIR)/test/run_self_hosting_v1_tests.sh

test-engrave-machine-kernel:
	sh $(OCAML_DIR)/test/run_engrave_machine_kernel_v1_tests.sh

test-machine-kernel:
	sh $(OCAML_DIR)/test/run_machine_kernel_v1_tests.sh

test-observation:
	sh $(OCAML_DIR)/test/run_observation_v1_tests.sh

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

test-actor-profile-v1:
	cargo test --manifest-path $(RUST_DIR)/Cargo.toml -p shared --lib
	cd $(OCAML_DIR) && opam exec -- dune runtest actor --force

rust:
	cd $(RUST_DIR) && cargo build

ocaml:
	cd $(OCAML_DIR) && opam exec -- dune build

link:
	mkdir -p $(BIN_DIR)
	@set -e; \
	for bin in $(OCAML_BINS); do \
		ln -sf ../$(OCAML_DIR)/_build/default/$$bin.exe $(BIN_DIR)/$$bin; \
	done; \
	ln -sf ../$(OCAML_DIR)/_build/default/frontdoor/rune.exe $(BIN_DIR)/rune; \
	ln -sf $(abspath $(RUST_DIR)/target/debug/rune-h4-evaluator-bootstrap) \
	  $(OCAML_DIR)/_build/default/frontdoor/rune-h4-evaluator-bootstrap; \
	ln -sf ../$(OCAML_DIR)/_build/default/p1/invoke.exe $(BIN_DIR)/invoke

clean: clean-links
	cd $(RUST_DIR) && cargo clean
	cd $(OCAML_DIR) && opam exec -- dune clean

clean-links:
	@set -e; \
	for bin in $(OCAML_BINS) rune invoke scry engrave smith forge ley term; do \
		rm -f $(BIN_DIR)/$$bin; \
	done; \
	rm -f $(OCAML_DIR)/_build/default/frontdoor/rune-h4-evaluator-bootstrap
