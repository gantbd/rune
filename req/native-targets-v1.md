# Native targets v1 (design)

Status: **design-only.** Nothing here changes Weave, Invoke or Engrave. Data: `fsm/rune-target-table-v1.config.rune`. Checks: `src/ocaml/test/run_target_table_v1_tests.sh`.

## 1. The object is neutral

A `.rune.obj` (RUNEFAB1) is a self-bound, target-free machine: tables, the sealed step certificate and question plan, and the initial state. It carries no instruction bytes and no container format. Two consumers read it:

- **Invoke / the reference VM** interpret it directly, through the single step law `Machine_kernel.attempt`.
- **Engrave** wraps an *image* around it for one target.

**Neutral law.** A target may add an image and nothing else. For every object, instance, answer stream and chunking, the reply bytes of the image equal the reply bytes of Invoke and of the reference VM. A target that cannot meet this refuses; it is never approximated or emulated by another.

## 2. A target is three independent choices

`target = isa × container × abi` (plus a signing rule that the container fixes).

| Layer | Job | Reads |
| --- | --- | --- |
| isa | turn the sealed step law into instructions | the table, only to lay out data |
| container | wrap code and data bytes in a loadable file (ELF, Mach-O, PE) | the bytes it is given |
| abi | read the request on fd 0, write the reply on fd 1, exit | nothing of the machine |

Neither layer reads the machine's tables for meaning. Meaning lives only in the step law, so a new target cannot change what a machine does.

## 3. The table

Engrave names a target `<triple>-<profile>`. The triple is the key of the closed table; an unknown triple refuses `UnknownEngraveTarget`, and a row whose readiness is `designed` refuses `MissingTargetImplementation`. Readiness is `implemented` only with a differential receipt named in `grounds-in`.

| Triple | isa | container | abi | readiness |
| --- | --- | --- | --- | --- |
| aarch64-apple-darwin | a64 | mach-o | darwin-libsystem | implemented |
| x86-64-unknown-linux | x86-64 | elf | linux-syscall | designed, **first** |
| aarch64-unknown-linux | a64 | elf | linux-syscall | designed |
| x86-64-apple-darwin | x86-64 | mach-o | darwin-libsystem | designed |
| x86-64-pc-windows | x86-64 | pe | win32-import | designed, deferred (import table) |

## 4. Why x86-64 Linux first

No signing, a stable syscall ABI, runs in any container and in CI, and it adds both a new isa layer and a new container layer at once. aarch64 Linux then needs only a new container+abi pair, and x86-64 Darwin only a new isa pair, each reusing a proven layer.

## 5. Oracle that can fail

1. **Differential.** Reference VM and each engraved image on the same instances, answer streams and chunkings; compare reply bytes. A target is `implemented` only with this receipt.
2. **Layer mutants.** One per layer: a wrong instruction encoding, a wrong container header field, a wrong syscall number, each must fail the differential.
3. **Table mutants.** The 13 in `run_target_table_v1_tests.sh` (unknown isa/container/abi, receipt rules, signing rules, ordering, order.first).
4. **Execution.** Foreign-architecture images run under a container or emulator; if none is available the test reports an explicit skip with its reason and the target stays `designed`.

## 6. The layering FSM and the seams that exist today

`fsm/rune-engrave-target-layers-v1.machine.rune` (a body: acyclic, exits `image-published` and `held`; Scry, Weave, Engrave and walk checked in `run_machine_data_v1_fsms_tests.sh`) orders the work: resolve the row, build the neutral plan, lower with the isa, bind the abi, lay out the container, satisfy signing, recheck the lineage, publish.

The aarch64 Mach-O encoder (`native_machine_image.ml`) already has these seams, so the refactor is a rename-and-move and not a rewrite:

| Layer | Today |
| --- | --- |
| neutral plan | `table_bytes`, the request and reply protocol, `lineage`, `max_image` |
| isa | the `Aarch64` module and `program_sites` |
| abi | the `_read`, `_write`, `_exit` imports bound through the GOT (`got_adrps`, `bind_stream`); Darwin has no stable raw syscall ABI, so its abi is `darwin-libsystem`, unlike Linux |
| container and signing | `build` (Mach-O header, load commands, ad hoc signature) |

Two facts follow. The isa and abi layers are not independent in the program text (`got_adrps` couples them), so the design makes the abi bind call sites the isa leaves as declared holes. And the neutral plan is the one place a byte-for-byte cross-target check is free: two rows given one object must produce identical plan bytes.

### Status of the split

Done, byte-identical: `machine_plan.ml` (table bytes, lineage) and `macho_container.ml` (Mach-O and ad hoc signature builder) are carved out of `native_machine_image.ml`, and `domain_native.ml` uses the container directly. `run_native_image_golden_v1.sh` pins six engraved images (five machine-kernel-v1, one domain-native-v1) by sha256; the split changed no byte.

The container builder is shared by the cells that can share it. Decisions (owner, 2026-12-01):

| Cell | Status |
| --- | --- |
| `native_machine_image.ml`, `domain_native.ml` | on `Macho_container` (byte-identical, golden pinned) |
| `program_resource_constructor.ml` | its byte setters and segment and section writers now come from `Macho_container`; its fixed layout and authority pins are unchanged, and `program_resource_constructor_test` (receipts, row encoder) passes before and after |
| `native_literal_core.ml` (BCM4) | **frozen.** An FSM states its exact length and SHA as a custody precondition and 12 mutants anchor on its text; it stays untouched until that review closes. |
| `native_transducer_object.ml` | dormant: deliberately not compiled (a test asserts `dune` never names it), so there is nothing to fold or verify |

## 7. The ELF container and the isa subset (data, with checks)

- `fsm/rune-container-elf-v1.config.rune`: one static ELF64 executable, no interpreter, no sections, one read+execute `PT_LOAD` covering the file plus a non-executable `PT_GNU_STACK`; the machine field and page alignment are the only per-isa facts. `elf_reference.py` is the byte-exact reference builder a later OCaml container must match; its independent validator and the system's `file` and `objdump` accept the x86-64 and aarch64 reference images and the validator rejects 18 corruptions (`run_container_elf_v1_tests.sh`).
- `fsm/rune-isa-subset-v1.config.rune`: 24 isa-neutral operations, each with an a64 form named in the real `aarch64.ml` and an x86-64 form stated as an assembler sample. `isa_subset_check.py` checks coverage in both isas, the a64 names against the source, and every x86-64 sample against the system assembler and disassembler; 9 mutants are caught (`run_isa_subset_v1_tests.sh`).

**Implemented.** `elf_container.ml` builds the image in OCaml; `run_container_elf_v1_tests.sh` compares it with `elf_reference.py` on 84 images (both machines, program lengths 1 to 1031, constant lengths 0 to 4096), both refusals and the size bound, and 8 mutants of the module are each caught by that comparison. Nothing calls it yet: no row of the target table reads it, and no ELF target is engravable until the x86-64 encoder exists.

**Encoder.** `x86_64.ml` encodes every form of the isa subset (registers 0 to 15, base plus displacement and rip-relative memory, immediates, conditions, short and near branches). `run_x86_64_encoder_v1_tests.sh` compares 18,066 encodings with the system assembler byte for byte and catches 15 injected encoder faults. Not yet in the encoder, found while writing it: a Linux abi needs a `syscall` operation (and an a64 `svc`), because `call-import` is the Darwin libSystem shape; the isa-subset table must gain that operation before the Linux abi can be bound.

**Execution (closed for the container).** `run_elf_execution_v1_tests.sh` runs the reference-built and the OCaml-built images in real Linux containers (docker, `linux/amd64` and `linux/arm64`): an exit-status program and a stdin-to-stdout echo program each behave exactly, and an image whose entry is the ELF header dies (SIGSEGV on x86-64, SIGILL on aarch64). A host with no reachable docker daemon reports SKIP with its reason. This proves the container, not a machine: the Linux target rows stay `designed` until a step-law image for them exists and equals Invoke (section 5, differential).

## 8. Target selection, the Go way (implemented for the host)

Modelled on `GOOS` and `GOARCH`: a target is an `(os, arch)` pair; the default is the host the toolchain was built for (`darwin/arm64` here, taken from the compiler's own configuration at build time, never from the environment); the supported pairs are a closed list; a pair outside it refuses.

- `rune engrave OBJECT.rune.obj [-o OUT]` resolves the host pair and the object's own profile to a native image. `--os` and `--arch` select another pair. `--list-targets` prints the closed list with readiness.
- Refusals are typed and publish nothing: `UnknownEngraveTarget` (pair not in the list), `MissingTargetImplementation` (the row is `designed`), `UnsupportedProfileOrEntry` (explicit pair, profile without a native image). With no flags, an object whose profile has no native image keeps its previous behaviour.
- Cross-engraving needs no external toolchain (the encoders are pure), as with Go; only running a foreign image needs a container.
- The BCM4 literal target stays explicit-only (`--target`), because that cell is frozen.
- `run_engrave_targets_v1_tests.sh` checks that plain, host and explicit engraves equal the pinned golden hashes, that the list equals the target table, that refusals are typed and empty, and catches 6 resolver mutants.

## 9. Not decided here

- The isa/container/abi decomposition of the *existing* Mach-O encoder (a refactor, designed in its own FSM first).
- Instruction selection for x86-64 (the catalogue's lowerings gain an `x86-64` entry per atom; fidelity phases are computed as before).
- PE and the Windows import table.
- Reading the table from Engrave (a profile bump, per the growth rule).
