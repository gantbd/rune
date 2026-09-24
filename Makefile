.PHONY: help build rust ocaml link test-grounding test-tui-grounding test-data-lifecycle-grounding test-audit-routing test-itdd clean clean-links

RUST_DIR := src/rust
OCAML_DIR := src/ocaml
BIN_DIR := bin

RUST_BINS := smith forge ley term
OCAML_BINS := scry t6_prover preservation_prover distinguishability_prover lattice_check ref_resolve rune_loader fold_check

help:
	@echo "Build:"
	@echo "  make build       build runes/src/{rust,ocaml} and refresh bin symlinks"
	@echo "  make rust        build the Rust tool workspace"
	@echo "  make ocaml       build the OCaml workspace"
	@echo "  make link        refresh bin symlinks only"
	@echo "  make test-grounding  verify shared SME/FSM responsibility boundaries"
	@echo "  make test-tui-grounding  verify terminal-UI grounding and routing"
	@echo "  make test-data-lifecycle-grounding  verify retention/disposition grounding"
	@echo "  make test-audit-routing  verify retrospective implementation-audit routing"
	@echo "  make test-itdd      verify instrumented-TDD framing and SME routing"
	@echo "  make clean       clean both build trees and remove bin symlinks"

build: rust ocaml link

rust:
	cd $(RUST_DIR) && cargo build

ocaml:
	cd $(OCAML_DIR) && opam exec -- dune build

test-grounding:
	sh $(OCAML_DIR)/test/run_grounding_boundary_tests.sh

test-tui-grounding:
	sh $(OCAML_DIR)/test/run_tui_grounding_tests.sh

test-data-lifecycle-grounding:
	sh $(OCAML_DIR)/test/run_data_lifecycle_grounding_tests.sh

test-audit-routing:
	sh $(OCAML_DIR)/test/run_audit_routing_tests.sh

test-itdd:
	sh $(OCAML_DIR)/test/run_itdd_tests.sh

link:
	mkdir -p $(BIN_DIR)
	@set -e; \
	for bin in $(RUST_BINS); do \
		ln -sf ../$(RUST_DIR)/target/debug/$$bin $(BIN_DIR)/$$bin; \
	done; \
	for bin in $(OCAML_BINS); do \
		ln -sf ../$(OCAML_DIR)/_build/default/$$bin.exe $(BIN_DIR)/$$bin; \
	done

clean: clean-links
	cd $(RUST_DIR) && cargo clean
	cd $(OCAML_DIR) && opam exec -- dune clean

clean-links:
	@set -e; \
	for bin in $(RUST_BINS) $(OCAML_BINS); do \
		rm -f $(BIN_DIR)/$$bin; \
	done
