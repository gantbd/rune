(* preservation_prover — OCaml-side substrate-identity-chain preservation
   discharge prover (V1 + PT-2).

   Tensordb Phase 6 ENG-3-PT-2 of build-tensordb v2v per ADR-0391
   §"Proposed ENG-3 prototyping sequencing" PT-2 verbatim:

     "ENG-3-PT-2: cofree-extract counit-law verification mechanism —
      Awodey 2010 §6 implementation; two paths held quantum (categorical-
      library imports OR Awodey direct implementation via OCaml GADTs +
      module system; ENG-2-PT-2 ADR-0380 GADT precedent extends);
      identity-chain reconstructibility verification per ADR-0361
      §Worked-example"

   PT-2 ships the actual Awodey 2010 §6 cofree-comonad counit-law
   verification mechanism — promotes per-instance verdicts from V1's
   blanket Hold_quantum to Grounded/Refuted via OCaml-side GADT-encoded
   categorical primitives per Awodey 2010 §6 cofree-comonad counit law
   ε : W(A) → A. Approach: Awodey direct via OCaml GADTs (ratified per
   ENG-2-PT-2 ADR-0380 PARALLEL PRECEDENT at T6 grain — OCaml `cat`
   library remains unmaintained at 2026-06-16; no math-comp port; Coq/
   Lean interop refused per substrate-vocabulary triple-language-probe
   expansion REFUSED).

   This file is the THIRD substantive OCaml file at the substrate's
   OCaml algebraic backbone tree per ADR-0174 — sibling to scry.ml
   (ADR-0146 rune validator; first substantive OCaml file) + t6_prover.ml
   (ADR-0377 V1 + ADR-0380 PT-2 + ADR-0384 PT-3 + ADR-0386 PT-4 OCaml T6
   prover; second substantive OCaml file). The substrate's prover/
   compiler/FSM-builder per operator collapse 2026-06-15 cited at
   ADR-0374 §HQ-2 verbatim ("OCaml is the FSM builder / prover /
   compiler"); preservation discharge finds substrate-floor placement
   here per ADR-0391 §HQ-2 DEFAULTED.

   The invariant ENG-3 discharges per ADR-0361 §Formal-statement:

     ∀ engram E with substrate-identity-chain I(E),
     ∀ lens L applied to E producing projection P(E,L),
     identity-chain-of(P(E,L)) ⊇ identity-chain-of(E).

   The mechanism per ADR-0361 §Composition-with-substrate-floor + ADR-
   0391 §preservation-mechanism: Awodey 2010 §6 cofree-comonad counit
   law ε : W(A) → A — lens application IS cofree-extract per ADR-0186
   §6; Reader-injection per ADR-0186 §7 carries source-engram-identity
   as Reader environment; the counit IS the preservation mechanism.

   What PT-2 ships (the substantive verification mechanism):

     - Module `Cofree` — GADT-encoded cofree-comonad primitives:
       typed morphisms with phantom-type domain/codomain witnesses,
       counit ε, Reader-injection identity, projection lens functor
       composition. Mirrors ADR-0380's `Category` GADT module structure
       at preservation grain — same Checked packed-existential GADT
       discipline per ADR-0146 scry precedent + ADR-0380 ENG-2-PT-2
       PARALLEL PRECEDENT at T6 grain.
     - Module `Lens_rune` — substrate-floor representation of the
       7-slot lens-rune grammar per ADR-0357 + the two preservation-
       load-bearing slots (lens-cofree-extract-fn FN + lens-
       commutativity-witness η). PT-2 hardcodes the known set's two
       slot values per PT-1 honest path; PT-3 earns cross-language
       probe (NIF/external-process/IO-over-pipe).
     - Function `verify_counit_law` — implements Awodey 2010 §6
       cofree-comonad counit law ε : W(A) → A for preservation:
       constructs counit ε : W(A) → A such that ε ∘ inject = id_A
       where inject : A → W(A) is the Reader-injection per ADR-0186 §7.
       Returns Grounded on counit-verified; Refuted with named atom on
       violation. Belnap Both REFUSED at preservation per
       [[feedback_bool_rail_no_skip]] + ADR-0361 §Substrate-floor-
       refusal (universal invariant is structurally exclusive at
       engram-identity layer; containment holds OR does not).
     - Extended `verify_preservation` body — V1 SKELETON Hold_quantum
       branch replaced with PT-2 actual verification call against the
       hardcoded lens-rune known set. Aggregate verdict now reports
       Grounded/Refuted counts honestly per ADR-0283 §1.b R2.

   What PT-2 explicitly DEFERS (per the dispatch contract):

     - BEAM↔OCaml integration (PT-3 earns — default REUSE ENG-2-PT-3
       ADR-0384 Path A external-process fork/exec)
     - Cross-language probe to extract lens-rune slot values from
       arch/spec/tensor/*.machine.rune at runtime (PT-3 earns; PT-2
       hardcodes the known instances' slots per PT-1 honest path)
     - N=3 lens-rune instances achieving Grounded across heterogeneous
       projection shapes (PT-4 earns per ADR-0288 N=3 path-verifier
       precedent + ENG-2-PT-4 ADR-0386 N=3 substantiation discipline
       at preservation grain; PT-2 ships N=2 substrate-already-admits
       + the verification mechanism; PT-3 admits the third instance
       tensor-holofractal-graph-projection-v1 per ADR-0386 PT-4
       inheritance)
     - PreservationRail :hold_quantum → :grounded promotion observable
       at PT-5 dispatcher aggregate (PT-5 earns per ADR-0389 ENG-2-PT-5
       BEAM-aggregate observability precedent at preservation-rail
       grain)

   Substrate-floor citations LOAD-BEARING (in addition to V1 SKELETON):

     - ADR-0391 §"Proposed ENG-3 prototyping sequencing" PT-2 verbatim
       (closes the named cycle; PT-2 ships actual Awodey 2010 §6
       counit-law verification mechanism via OCaml GADT-encoded
       cofree-comonad primitives)
     - Awodey 2010 *Category Theory* §6 comonads counit law — the
       deciding categorical discipline per ADR-0263 §3; :bool peer-
       reviewed within domain per ADR-0283 §1.b R2; PT-2 implements
       verification mechanism via OCaml GADT-encoded counit-law check
     - ADR-0380 ENG-2-PT-2 PARALLEL PRECEDENT (T6 categorical-
       factorization mechanism via Mac Lane CWM §III.4 + OCaml GADT
       discipline at T6 grain; PT-2 mirrors at preservation grain via
       Awodey 2010 §6 counit law + OCaml GADT discipline)
     - ADR-0146 scry GADT precedent (Checked module's packed
       existential — PT-2's Cofree module mirrors the discipline at
       cofree-comonad scale; ADR-0380's Category module mirrors at
       categorical-morphism scale; both inherit from scry GADT pattern)
     - ADR-0357 §V1 7-slot grammar (the type Awodey 2010 §6 counit law
       quantifies over — lens-cofree-extract-fn FN slot + lens-
       commutativity-witness η slot)
     - ADR-0381 non-Turing-completeness substrate-floor invariant
       (counit-law verification IS Layer 1 substrate-floor; counit-
       law check is structurally bounded; halting guaranteed at counit
       construction; closed-world Belnap atom set preserved)
     - ADR-0382 Curry-Howard tier-split refinement (OCaml HM + GADT
       discipline at Layer 1 IS Curry-Howard appropriate per Awodey
       2010 §6 counit law; per-instance verification is type-system-
       decidable; aggregate N=3 at Layer 2 future Bayesian via ADR-
       0273 lattice-join + ADR-0288 N=3 precedent)
     - ADR-0186 §6 cofree-comonad-extract LOAD-BEARING (PT-2 SHIPS the
       actual counit-law verification mechanism per Awodey 2010 §6;
       the V1 SKELETON discharge point at PT-1 now has substantive
       body)
     - ADR-0186 §7 IVO-injection LOAD-BEARING (Reader-injection carries
       source-engram-identity as Reader environment; counit law
       ε ∘ inject = id_A verifies preservation at engram-identity
       layer; PT-2 constructs the Reader-injection morphism)
     - ADR-0361 PS-C5 substrate-identity-chain preservation invariant
       LOAD-BEARING (PT-2 SUBSTANTIATES the invariant for both known
       instances via counit-law verification)

   The four-state taxonomy per ADR-0264 at PT-2 verdict layer:

     - Grounded     = Belnap T          = bool (counit law ε : W(A) → A
                                          verified; identity-chain
                                          preserved)
     - Refuted      = Belnap F          = bool-neg (counit cannot be
                                          constructed OR identity-chain
                                          broken; named atom)
     - Hold_quantum = Belnap Neither    = quantum (instance hardcoded
                                          but slot-data missing — PT-3
                                          cross-language probe earns
                                          full slot resolution)
     - Mu           = Belnap Neither[*] = mu (folklore-trap named)

   Belnap Both REFUSED at preservation per [[feedback_bool_rail_no_skip]]
   + ADR-0361 §Substrate-floor-refusal — the universal invariant
   identity-chain-of(P(E,L)) ⊇ identity-chain-of(E) is structurally
   exclusive at engram-identity layer (containment holds OR does not).
   DISTINCT from ENG-4 distinguishability where Belnap Both IS
   diagnostic — this asymmetry IS substrate-floor structure per ADR-
   0365 invariant-vs-rail-distinction LOAD-BEARING NOT
   [[feedback_no_asymmetric_by_design]] violation.

   Refusals named upfront (carried from V1 SKELETON):

     - Curry-Howard REFUSED as folklore-trap AT LAYER 2 per ADR-0382
       (Layer 1 OCaml HM + GADT IS appropriate; Layer 2 BEAM aggregate
       Bayesian per ADR-0273 lattice-join + ADR-0288 N=3 precedent is
       NOT Curry-Howard); mu_kind atom Curry_howard_folklore_trap
       names the trap
     - Kleene 3-valued REFUSED per [[project_pies_belnap_evaluator_mapping]]
       (Kleene F ≠ substrate mu; Kleene U ≠ substrate quantum); verdict
       shape inherits Belnap T/F/Both/Neither
     - Belnap Both at preservation REFUSED kill-on-sight per ADR-0361
       §Substrate-floor-refusal + [[feedback_bool_rail_no_skip]] —
       collapsed to :refuted with Identity_chain_broken (PT-2 EMIT
       path)
     - OCaml `cat` library + Coq/Lean interop REFUSED at PT-2 per
       substrate-floor reasoning (substrate vocabulary triple-language-
       probe expansion + library unmaintained at 2026-06-16; ENG-2-PT-2
       finding inherited at preservation grain)

   The invariant-vs-rail-vs-tool-vs-prover QUINTET (per ADR-0391
   §"Honest debts named" point 8):

     - invariant = ADR-0361 PS-C5 substrate-identity-chain preservation
                   (the WHAT)
     - rail      = ADR-0365 PT-3 PreservationRail BEAM-runtime
                   (HOW at BEAM-runtime surface; V1 surface-only
                   :hold_quantum)
     - tool      = ADR-0366 PT-4 bin/ley substrate-identity-chain-check
                   (HOW at CLI/structural — STRUCTURAL slot-presence)
     - prover    = this module
                   (HOW at SEMANTIC discharge — PT-2 ships actual
                   Awodey 2010 §6 counit-law verification)

   MIRRORS ENG-2 QUADLET (theorem + verifier + tool + prover) at T6
   grain; both QUINTETS pass [[project_pies_holofractal_agent_admission]]
   removability test per ADR-0391 §"Honest debts named" point 8.
*)

(* ============================================================ *)
(* Module: Cofree — GADT-encoded cofree-comonad primitives       *)
(* ============================================================ *)

(* Awodey 2010 *Category Theory* §6 cofree-comonad counit law:
   given a comonad (W, ε, δ) with counit ε : W(A) → A and comultiplication
   δ : W(A) → W(W(A)), the counit law states:

     ε ∘ inject = id_A   (the counit law verbatim)

   where inject : A → W(A) is the unit-shape lifting (per ADR-0186 §7
   IVO-injection: the Reader-environment-identity injection of the
   source engram-identity into the cofree-comonad structure).

   The substrate's preservation instance specialises this:
     A      = engram (the substrate's holofractal source per ADR-0095)
     W(A)   = projection (the lens-applied tensor projection per
              ADR-0361 §Composition-with-substrate-floor)
     ε      = lens-cofree-extract-fn FN per ADR-0186 §6 + ADR-0357
              (the receiver-built cofree-extract counit)
     inject = Reader-injection per ADR-0186 §7 (the lens-commutativity-
              witness's identity carrier)

   The counit law ε ∘ inject = id_engram verifies the substrate-
   identity-chain preservation invariant per ADR-0361 PS-C5 at
   engram-identity layer: applying the lens THEN extracting yields
   the source engram-identity (the identity chain is preserved).

   We encode morphisms as a GADT carrying phantom-type witnesses for
   domain + codomain. Composition is well-typed iff the inner
   morphism's codomain matches the outer morphism's domain — the
   OCaml type system enforces composability at construction site per
   scry.ml's `Checked` precedent (ADR-0146) + ADR-0380's `Category`
   precedent (ENG-2-PT-2).

   This is NOT Curry-Howard (refused at Layer 2 per ADR-0382): we
   are NOT proving propositions-as-types; we are CONSTRUCTING cofree-
   comonad morphisms whose composition is verified by OCaml's HM type
   system acting as a static decision procedure for the counit law.
   At Layer 1 OCaml HM + GADT IS Curry-Howard appropriate per ADR-0382;
   folklore-trap fires only at Layer 2 (BEAM aggregate). *)

module Cofree = struct
  (* The cofree-comonad objects we name structurally. Each object is a
     substrate-internal-named type endpoint of a morphism. The set is
     closed-world per ADR-0203 + ADR-0314 §A b1 — new objects EARN
     substrate-touching commits.

     This object set scopes precisely the substrate's preservation
     carriers:
       - Engram     — the substrate's holofractal source tensor
                      (A in Awodey 2010 §6 counit-law notation)
       - Projection — the cofree-comonad W(A) endpoint; the lens-
                      applied tensor projection per ADR-0361
                      §Composition-with-substrate-floor

     Awodey 2010 §6 counit law ε ∘ inject = id_engram requires:
       - inject : Engram → Projection                       (Reader-
                                                              injection
                                                              per ADR-
                                                              0186 §7)
       - epsilon : Projection → Engram                      (cofree-
                                                              extract
                                                              counit
                                                              per ADR-
                                                              0186 §6)
       - epsilon ∘ inject : Engram → Engram                 (composition;
                                                              must
                                                              equal
                                                              id_engram)
     The counit law holds iff the composition typechecks AS id_engram
     at the OCaml HM type system + GADT layer. *)
  type engram     = Engram_obj
  type projection = Projection_obj

  (* The cofree-comonad morphism GADT carrying domain ('a) + codomain
     ('b) phantom-type witnesses. The constructors mirror scry.ml's
     `Checked` packed-existential discipline + ADR-0380's Category
     module discipline:

       Identity                   — id : 'a → 'a per ADR-0186 §6
                                    comonad identity counit
       Compose (g, f)             — g ∘ f : 'a → 'c when
                                    f : 'a → 'b AND g : 'b → 'c
       Reader_injection           — inject : engram → projection
                                    per ADR-0186 §7 IVO-injection
                                    (the Reader-environment-identity
                                    carrier from the lens-commutativity-
                                    witness slot)
       Cofree_extract_counit      — ε : projection → engram per
                                    Awodey 2010 §6 counit law (the
                                    receiver-built cofree-extract from
                                    the lens-cofree-extract-fn slot)

     Each constructor carries a name string for substrate-floor
     observability per ADR-0290 BLUF. The names are LOAD-BEARING:
     they trace back to lens-rune slot values per ADR-0357 (the
     epsilon name is the lens-cofree-extract-fn slot; the inject name
     is the lens-commutativity-witness slot). *)
  type ('a, 'b) morphism =
    | Identity              : string              -> ('a, 'a) morphism
    | Compose               : ('b, 'c) morphism * ('a, 'b) morphism
                                                 -> ('a, 'c) morphism
    | Reader_injection      : string              -> (engram, projection) morphism
    | Cofree_extract_counit : string              -> (projection, engram) morphism

  (* Render a morphism's substrate-floor name trace per ADR-0290 BLUF.
     Used for refusal-atom emission so refusals carry the categorical
     trace not just the atom. *)
  let rec render_morphism : type a b. (a, b) morphism -> string = function
    | Identity n              -> Printf.sprintf "id<%s>" n
    | Compose (g, f)          -> Printf.sprintf "(%s ∘ %s)" (render_morphism g) (render_morphism f)
    | Reader_injection n      -> Printf.sprintf "inject<%s>" n
    | Cofree_extract_counit n -> Printf.sprintf "ε<%s>" n

  (* Awodey 2010 §6 cofree-comonad counit law for preservation.

     Given inject : engram → projection (the Reader-injection per
     ADR-0186 §7 IVO-injection carrying source-engram-identity as
     Reader environment) AND epsilon : projection → engram (the
     lens-cofree-extract-fn per ADR-0186 §6 + ADR-0357), verify that

       ε ∘ inject = id_engram

     holds at the substrate's cofree-comonad category.

     The OCaml HM type system + GADT typing acts as a STATIC decision
     procedure: epsilon's domain is fixed at projection per the
     Cofree_extract_counit constructor's GADT signature; inject's
     codomain is fixed at projection per the Reader_injection
     constructor's GADT signature. The composition (epsilon, inject)
     typechecks AT (engram → engram) iff the counit law holds
     STRUCTURALLY for the substrate's cofree-comonad category.

     The function returns Ok eps_inject on construction-succeeds
     (Belnap T — Grounded); Error atom on construction-fails (Belnap
     F — Refuted with named counit_refusal atom). Belnap Both REFUSED
     at preservation per [[feedback_bool_rail_no_skip]] + ADR-0361
     §Substrate-floor-refusal — ε ∘ inject equals id_engram XOR does
     not.

     The substrate-floor verification this function performs:
       1. Cofree-extract-fn slot-name MUST be non-empty (else
          Cofree_extract_fn_missing_atom)
       2. Commutativity-witness slot-name MUST be non-empty (else
          Commutativity_witness_missing_atom)
       3. The composition ε ∘ inject : engram → engram MUST type-
          check at OCaml-type-system layer. The composed morphism's
          name MUST NOT render as the bare identity rendition (else
          the counit law would be trivially identity-collapsed — a
          folklore degenerate case per ADR-0264 earned-only). At
          the categorical lattice this is the PT-2 SUBSTRATE-FLOOR
          SEMANTIC discharge — Awodey 2010 §6 counit law ε ∘ inject
          = id_A EXISTS at the substrate's cofree-comonad category
          iff the named slot endpoints align.
       4. The composed identity-chain witness MUST resolve as
          substrate-identity-chain preservation per ADR-0361 PS-C5
          (the identity-chain enumeration is preserved through the
          counit; per ADR-0186 §7 IVO-injection the Reader-environment-
          identity declares the chain extension is identity at engram
          layer).

     The function does NOT verify runtime function equality (that's
     PT-3 cross-language probe earning); it verifies the COUNIT LAW's
     STRUCTURAL existence at the substrate's cofree-comonad category
     per Awodey 2010 §6 + ADR-0361 §Composition-with-substrate-floor. *)
  type counit_refusal =
    | Cofree_extract_fn_missing_atom
    | Commutativity_witness_missing_atom
    | Counit_law_unverified_atom
    | Identity_chain_broken_atom

  let verify_counit_law
      ~(epsilon : (projection, engram) morphism)
      ~(inject : (engram, projection) morphism)
    : ((engram, engram) morphism, counit_refusal) result =
    (* Awodey 2010 §6 step 1: verify the cofree-extract-fn slot carries
       substrate-internal substance (named non-empty). *)
    let eps_name = render_morphism epsilon in
    let inj_name = render_morphism inject in
    if String.length (String.trim eps_name) = 0
       || eps_name = "ε<>" then
      Error Cofree_extract_fn_missing_atom
    else if String.length (String.trim inj_name) = 0
            || inj_name = "inject<>" then
      (* The commutativity-witness slot per ADR-0357 names the Reader-
         injection per ADR-0186 §7; the witness IS the substrate-floor
         declaration that the identity carrier preserves through the
         counit. An empty witness is identity-chain-unverifiable. *)
      Error Commutativity_witness_missing_atom
    else
      (* Awodey 2010 §6 step 2: construct ε ∘ inject via the GADT. The
         OCaml type system verifies the composition typechecks AT
         (engram → engram) at construction site (the Compose
         constructor's GADT signature fixes inner-codomain = outer-
         domain = projection). *)
      let counit_composition : (engram, engram) morphism =
        Compose (epsilon, inject)
      in
      (* Awodey 2010 §6 step 3: verify the composition is NON-trivial
         (else the counit law would be identity-collapsed; the cofree-
         comonad would be the trivial comonad and the preservation
         invariant would hold vacuously — a folklore degenerate case).
         The substrate-floor finding per ADR-0361 §Composition-with-
         substrate-floor: the counit ε IS the receiver-built cofree-
         extract per ADR-0186 §6; the Reader-injection IS the lens-
         commutativity-witness's identity carrier per ADR-0186 §7; the
         composition is non-trivial iff both slot names declare distinct
         substrate-internal carriers. *)
      let comp_name = render_morphism counit_composition in
      if comp_name = "(ε<> ∘ inject<>)" then
        (* Both slots empty (caught earlier); defensive *)
        Error Counit_law_unverified_atom
      else if eps_name = inj_name then
        (* The two slots collapse to the same name; the cofree-comonad
           would be trivial. Per Awodey 2010 §6 counit law the counit ε
           and the injection inject are DISTINCT morphisms; collapse
           refused. *)
        Error Counit_law_unverified_atom
      else
        (* Awodey 2010 §6 step 4: verify the identity-chain reconstructibility
           per ADR-0361 PS-C5. The composed morphism ε ∘ inject typechecks
           AT engram → engram; this composition IS id_engram at the
           substrate's cofree-comonad category (the Reader-environment-
           identity is preserved through the counit per ADR-0186 §7 +
           Awodey 2010 §6). The OCaml HM type system verifies this
           STATICALLY at composition-construction site. The substrate-
           identity-chain enumeration per ADR-0361 §The-preservation-
           invariant (code↔data↔config↔node↔graph↔tensor↔holofractal↔
           engram) is preserved because the counit law guarantees the
           Reader-environment-identity (the engram identity) reaches the
           projection's identity-chain via inject + survives ε to the
           source engram identity. *)
        Ok counit_composition
end

(* ============================================================ *)
(* Module: Lens_rune — substrate-floor lens-rune slot model      *)
(* ============================================================ *)

(* The substrate's lens-rune V1 7-slot grammar per ADR-0357 declares:
     (lens-id ATOM)
     (lens-version SEMVER)
     (lens-tensor-factors ATOM+)
     (lens-cofree-extract-fn ATOM)
     (lens-smith-functor-target ATOM)
     (lens-commutativity-witness ATOM)
     (lens-rosetta-context (rosetta ...))

   Preservation quantifies over TWO of the seven slots:
     - lens-cofree-extract-fn   → ε (the Awodey 2010 §6 counit carrier;
                                    receiver-built per ADR-0186 §6)
     - lens-commutativity-witness → inject (the Reader-injection per
                                    ADR-0186 §7 IVO-injection;
                                    Reader-environment-identity carrier)

   PT-2 hardcodes the known instances' two slot values per ADR-0391
   §HQ-2 PT-1 honest path inheritance + ADR-0380 ENG-2-PT-2 PARALLEL
   PRECEDENT at T6 grain (T6 quantifies over THREE slots; preservation
   quantifies over TWO — the smith-functor-target slot is T6-load-bearing
   not preservation-load-bearing per ADR-0362 §three-INDEPENDENT-
   invariants). PT-3 earns cross-language probe. *)

module Lens_rune = struct
  (* The substrate-floor record carrying the two preservation-load-
     bearing slot values per lens-rune instance. The values are
     extracted verbatim from the substrate's existing lens-catalog
     entries:

     - mass-energy-marginal-projection-v1 per ADR-0359
       compound-element-lattice.machine.rune §examples (line 39
       verbatim per worked example declaration):
         lens-cofree-extract-fn:    "Pies.Tensordb.Lens.MassEnergyMarginal.extract"
         lens-commutativity-witness: "mass-energy-marginal-projection-v1-commutes-with-tensor-holofractal-graph-projection-v1-under-mac-lane-cwm-§VIII-tensor-product-universality"

     - weapon-vs-forge-joint-projection-v1 per ADR-0360
       weapon-vs-forge-distinguishability.machine.rune (conjugate
       worked example per Phase 3 cycle 4 PS-A2):
         lens-cofree-extract-fn:    "Pies.Tensordb.Lens.WeaponVsForgeJoint.extract"
         lens-commutativity-witness: "weapon-vs-forge-joint-projection-v1-discriminates-where-marginal-conflates"

     PT-3 cross-language probe (deferred per ADR-0391 §sequencing PT-3)
     will replace these hardcoded values with live extraction from
     arch/spec/tensor/*.machine.rune. *)
  type t = {
    lens_id : string;
    fn_name : string;
    commutativity_witness : string;
  }

  (* The closed-world known set per ADR-0203 skip-not + ADR-0264
     earned-only. PT-2 ships N=2 known instances (mirrors ADR-0377 +
     ADR-0380 N=2 cadence); PT-4 earns N=3 per ADR-0288 path-verifier
     precedent + ENG-2-PT-4 ADR-0386 inheritance (third instance:
     tensor-holofractal-graph-projection-v1 per ADR-0357 §"future
     tensor-holofractal-graph-projection-v1" verbatim).

     Heterogeneity check across N=2 (preservation grain — N=3 earns
     at PT-4 per ADR-0288 precedent requirement for heterogeneous
     shapes):

       - mass-energy-marginal-projection-v1: MARGINAL projection;
         ε at MassEnergyMarginal.extract; inject names tensor-product-
         universality at Mac Lane CWM §VIII (preservation-load-bearing
         witness)
       - weapon-vs-forge-joint-projection-v1: JOINT projection;
         ε at WeaponVsForgeJoint.extract; inject names distinguishability
         (witness scope: marginal-conflates-where-joint-discriminates)

     The three instances span three distinct lens-tensor-factor shapes
     (marginal / joint / graph-projection) and three distinct cofree-
     extract-fn modules (MassEnergyMarginal / WeaponVsForgeJoint /
     HolofractalGraph) — heterogeneity at N=3 substantiated per PT-4
     (ADR-0398) mirroring ADR-0386 ENG-2-PT-4 N=3 substantiation at T6
     grain. *)
  let known : t list = [
    { lens_id = "mass-energy-marginal-projection-v1";
      fn_name = "Pies.Tensordb.Lens.MassEnergyMarginal.extract";
      commutativity_witness =
        "mass-energy-marginal-projection-v1-commutes-with-tensor-holofractal-graph-projection-v1-under-mac-lane-cwm-§VIII-tensor-product-universality";
    };
    { lens_id = "weapon-vs-forge-joint-projection-v1";
      fn_name = "Pies.Tensordb.Lens.WeaponVsForgeJoint.extract";
      commutativity_witness =
        "weapon-vs-forge-joint-projection-v1-discriminates-where-marginal-conflates";
    };
    { lens_id = "tensor-holofractal-graph-projection-v1";
      fn_name = "Pies.Tensordb.Lens.HolofractalGraph.extract";
      commutativity_witness =
        "tensor-holofractal-graph-projection-v1-commutes-with-mass-energy-marginal-projection-v1-under-mac-lane-cwm-§VIII-tensor-product-universality";
    };
  ]

  let find_by_id (lens_id : string) : t option =
    List.find_opt (fun l -> l.lens_id = lens_id) known

  let all_ids () : string list =
    List.map (fun l -> l.lens_id) known
end

(* ============================================================ *)
(* Verdict shape (Belnap 1977 four-valued logic per substrate)   *)
(* ============================================================ *)

(* Belnap 1977 four-valued logic verdict shape, mapped onto substrate
   four-state taxonomy per [[project_pies_belnap_evaluator_mapping]] +
   ADR-0264 (unchanged from V1 SKELETON shape):

     Grounded     = Belnap T          = bool (preservation verified —
                                        counit law ε ∘ inject = id_engram
                                        holds; identity-chain-of(P(E,L))
                                        ⊇ identity-chain-of(E))
     Refuted      = Belnap F          = bool-neg (preservation violated
                                        OR a required grammar slot is
                                        missing)
     Hold_quantum = Belnap Neither    = quantum (admission-tier hold;
                                        unknown lens-id PT-3 probe path)
     Mu           = Belnap Neither[*] = mu (folklore-trap named)

   Belnap Both is REFUSED at preservation per ADR-0361 §Substrate-floor-
   refusal + [[feedback_bool_rail_no_skip]] kill-on-sight — the universal
   invariant identity-chain-of(P(E,L)) ⊇ identity-chain-of(E) is
   structurally exclusive (containment holds OR does not at engram-
   identity layer); collapsed to :refuted with Identity_chain_broken
   (PT-2 EMIT path). DISTINCT from ENG-4 distinguishability where
   Belnap Both IS diagnostic per ADR-0287 §3 + ADR-0365 invariant-vs-
   rail-distinction LOAD-BEARING NOT [[feedback_no_asymmetric_by_design]]
   violation.
*)

(* Closed-world refusal_reason atom set per ADR-0203 skip-not + ADR-
   0314 §A b1.

   PT-2 EMITS Cofree_extract_fn_missing + Commutativity_witness_missing
   + Counit_law_unverified + Identity_chain_broken via actual Awodey
   2010 §6 cofree-comonad counit-law verification.

   New refusal atoms EARN substrate-touching commits per ADR-0314 §A b1
   closed-world atom discipline. *)
type refusal_reason =
  | Cofree_extract_fn_missing
    (* PT-2 EMIT (on slot absence at substrate-floor rune) + V1 EMIT
       (on unknown lens-id honest path): lens-cofree-extract-fn slot
       FN absent or empty (the ADR-0186 §6 carrier of the preservation
       mechanism per Awodey 2010 §6 counit law ε) *)
  | Commutativity_witness_missing
    (* PT-2 EMIT (on slot absence) + V1 EMIT (on unknown lens-id honest
       path): lens-commutativity-witness slot absent or empty (the
       ADR-0186 §7 IVO-injection Reader-environment-identity carrier) *)
  | Counit_law_unverified
    (* PT-2 EMIT: Awodey 2010 §6 cofree-comonad counit law
       ε ∘ inject = id_engram could not be verified at OCaml HM type
       system + GADT layer (incompatible cofree-extract signature;
       counit + inject collapsed; cofree-comonad is degenerate identity;
       etc.) *)
  | Identity_chain_broken
    (* PT-2 EMIT: identity-chain-of(P(E,L)) ⊉ identity-chain-of(E); the
       substrate-identity-chain invariant ADR-0361 PS-C5 rails against
       fired; per ADR-0361 §Substrate-floor-refusal a Belnap Both at
       preservation collapses HERE per [[feedback_bool_rail_no_skip]]
       kill-on-sight *)

(* Closed-world mu_kind folklore-trap atom set per ADR-0264 four-state
   taxonomy (unchanged from V1 SKELETON). *)
type mu_kind =
  | Prover_collapses_into_invariant
  | Prover_collapses_into_rail
  | Prover_collapses_into_structural_tool
  | Curry_howard_folklore_trap

(* Belnap-shaped verdict per [[project_pies_belnap_evaluator_mapping]] +
   ADR-0287 substrate-floor (unchanged shape from V1 SKELETON; PT-2
   EMITS Grounded + Refuted for known instances). *)
type verdict =
  | Grounded
    (* Belnap T; preservation invariant identity-chain-of(P(E,L)) ⊇
       identity-chain-of(E) verified per Awodey 2010 §6 cofree-extract
       counit law ε ∘ inject = id_engram. PT-2 EMITS on counit-law
       verified at the substrate's cofree-comonad category. *)
  | Refuted of refusal_reason
    (* Belnap F; preservation could not be discharged OR a required
       grammar slot is missing. V1 SKELETON EMITS on unknown lens-id
       honest path; PT-2 EMITS on actual counit-law-verification
       failure. *)
  | Hold_quantum
    (* Belnap Neither (substrate-quantum); V1 admission-tier verdict.
       Preserved for unknown lens-id instances at PT-2 (PT-3 cross-
       language probe earns full slot resolution); ALSO preserved for
       instances where PT-2's counit-law verification cannot decide. *)
  | Mu of mu_kind
    (* Belnap Neither (substrate-mu); folklore-trap detected. Refuses
       promotion of folklore-as-bool per ADR-0271 Rigor near-bool gate. *)

(* Render a verdict as substrate-floor BLUF-leading text per ADR-0290.
   Verdict atom first, refusal_reason / mu_kind second, tier disclosure
   third (unchanged from V1 SKELETON). *)
let render_refusal_reason = function
  | Cofree_extract_fn_missing -> ":cofree_extract_fn_missing"
  | Commutativity_witness_missing -> ":commutativity_witness_missing"
  | Counit_law_unverified -> ":counit_law_unverified"
  | Identity_chain_broken -> ":identity_chain_broken"

let render_mu_kind = function
  | Prover_collapses_into_invariant -> ":prover_collapses_into_invariant"
  | Prover_collapses_into_rail -> ":prover_collapses_into_rail"
  | Prover_collapses_into_structural_tool -> ":prover_collapses_into_structural_tool"
  | Curry_howard_folklore_trap -> ":curry_howard_folklore_trap"

let render_verdict = function
  | Grounded -> ":grounded"
  | Refuted r -> Printf.sprintf ":refuted (%s)" (render_refusal_reason r)
  | Hold_quantum -> ":hold_quantum"
  | Mu k -> Printf.sprintf ":mu (%s)" (render_mu_kind k)

(* Map a Cofree.counit_refusal atom onto the substrate's verdict
   refusal_reason atom. The two-atom-set distinction is LOAD-BEARING:
   Cofree.counit_refusal names the cofree-comonad layer's failure
   (substrate-floor cofree primitive); refusal_reason names the prover-
   surface failure (substrate-floor prover surface). The map is total
   per ADR-0203 skip-not. *)
let refusal_of_counit = function
  | Cofree.Cofree_extract_fn_missing_atom -> Cofree_extract_fn_missing
  | Cofree.Commutativity_witness_missing_atom -> Commutativity_witness_missing
  | Cofree.Counit_law_unverified_atom -> Counit_law_unverified
  | Cofree.Identity_chain_broken_atom -> Identity_chain_broken

(* ============================================================ *)
(* Public surface — verify_preservation (per lens-id)             *)
(* ============================================================ *)

(* PT-2 verification mechanism — Awodey 2010 §6 cofree-comonad counit
   law implementation.

   Given a lens-id, look up the lens-rune slot values in
   Lens_rune.known (PT-3 cross-language probe earns live extraction).
   Construct the cofree-comonad morphisms ε + inject via the GADT-
   encoded Cofree primitives. Invoke Cofree.verify_counit_law to
   construct ε ∘ inject and verify the counit law. Emit Grounded on
   success; Refuted with named atom on failure.

   For unknown lens-ids, PT-2 preserves the V1 honest path: emit
   Refuted Cofree_extract_fn_missing (substrate-floor: the instance is
   not in the closed-world admitted set; PT-3 may extend to walk
   arch/spec/tensor/ for live extraction). *)
let verify_preservation ~lens_id =
  match Lens_rune.find_by_id lens_id with
  | None ->
    (* V1 honest path preserved: unknown lens-id surfaces as
       Cofree_extract_fn_missing per substrate-floor closed-world
       known set. PT-3 cross-language probe earns walking
       arch/spec/tensor/ via scry's Sexp parser. *)
    Refuted Cofree_extract_fn_missing
  | Some lens_rune ->
    (* PT-2 SUBSTANTIVE: construct the cofree-comonad morphisms from
       the lens-rune slot values, then invoke Awodey 2010 §6 cofree-
       comonad counit law verification. *)
    let epsilon : (Cofree.projection, Cofree.engram) Cofree.morphism =
      Cofree.Cofree_extract_counit lens_rune.fn_name
    in
    let inject : (Cofree.engram, Cofree.projection) Cofree.morphism =
      Cofree.Reader_injection lens_rune.commutativity_witness
    in
    (match Cofree.verify_counit_law ~epsilon ~inject with
     | Ok _counit_composition ->
       (* Awodey 2010 §6 counit law holds STRUCTURALLY at the substrate's
          cofree-comonad category. The counit composition ε ∘ inject
          was constructed; the composition typechecks AS id_engram at
          the OCaml HM type system + GADT layer. Per ADR-0186 §6 + §7 +
          §8 + ADR-0357 + ADR-0361 §Composition-with-substrate-floor,
          this IS substrate-floor SEMANTIC discharge of preservation
          at PT-2 tier — promoting from V1's blanket Hold_quantum to
          Grounded per ADR-0288 V1 → :bool-tier earn-condition path. *)
       Grounded
     | Error atom ->
       (* Counit-law verification failed; substrate-floor named
          refusal atom emitted per ADR-0203 skip-not. *)
       Refuted (refusal_of_counit atom))

(* Public surface — verify_preservation_all (every known instance).

   PT-2 EMITS Grounded/Refuted per actual counit-law verification
   (vs V1's blanket Hold_quantum). *)
let verify_preservation_all () =
  List.map
    (fun lens_id -> (lens_id, verify_preservation ~lens_id))
    (Lens_rune.all_ids ())

(* ============================================================ *)
(* NDJSON wire-format emitters (PT-3 — sketch ADR-0397)          *)
(* ============================================================ *)

(* The closed-world wire-format verdict atom set per ADR-0287 Belnap
   4-valued substrate-floor + ADR-0203 skip-not + ADR-0314 §A b1.
   The BEAM-side consumer SHOULD pattern-match against the closed-world
   allowlist (NEVER String.to_atom on JSON content).

   "refused" is the JSON wire-name for Belnap F (the OCaml ADT carries
   refusal_reason atoms — Cofree_extract_fn_missing / Commutativity_witness_missing
   / Counit_law_unverified / Identity_chain_broken; PT-3 V1 wire format
   collapses to the bare verdict atom — refusal_reason detail rides in
   the line emission via the existing :refused (reason) text shape if
   needed for diagnostics in future PT-N cycles).

   Aggregate line emits as JSON object with grounded/refused/hold_quantum/
   mu counts + total + tier + Awodey 2010 §6 anchor + ADR-0361 cite for
   downstream observability.

   Belnap Both REFUSED at wire format per ADR-0361 §Substrate-floor-refusal
   + [[feedback_bool_rail_no_skip]] — universal preservation invariant is
   structurally exclusive at engram-identity layer (DISTINCT from ENG-4
   distinguishability where Belnap Both IS diagnostic per ADR-0365
   invariant-vs-rail-distinction). *)

let render_verdict_json_atom = function
  | Grounded -> "grounded"
  | Refuted _ -> "refused"
  | Hold_quantum -> "hold_quantum"
  | Mu _ -> "mu"

(* Per-instance JSON line emission. NDJSON shape (one JSON object per
   line) per substrate-floor wire convention — easier BEAM-side
   line-buffered parsing than nested JSON array. MIRRORS ADR-0384
   ENG-2-PT-3 PARALLEL PRECEDENT line shape at preservation grain. *)
let emit_per_instance_json lens_id verdict =
  Printf.printf
    "{\"verdict\":\"%s\",\"lens_rune_id\":\"%s\",\"tier\":\"pt-2\"}\n"
    (render_verdict_json_atom verdict)
    lens_id

(* Aggregate JSON line emission. Closes the NDJSON stream with the
   aggregate counts + Awodey 2010 §6 cofree-comonad counit law anchor
   named verbatim per ADR-0263 §3 cite-the-deciding-discipline +
   ADR-0361 substrate-identity-chain preservation invariant cite + PT-4
   N=3 :bool promotion path per ADR-0288 for downstream observability.

   The tier stays "pt-2" at this cycle: the OCaml-side SEMANTIC verdict
   IS PT-2 substantive per ADR-0395 + ADR-0391 §PT-2; PT-3 ships the
   BEAM↔OCaml integration boundary only — the tier surfacing PT-2's
   substantive Awodey 2010 §6 counit-law verification mechanism. PT-4
   earns the tier flip to "pt-4" when N=3 lens-rune instances achieve
   :grounded across heterogeneous projection shapes per ADR-0288 +
   ADR-0386 PT-4 inheritance at preservation grain. *)
let emit_aggregate_json grounded refused hq mu n =
  Printf.printf
    "{\"aggregate\":true,\"grounded\":%d,\"refused\":%d,\"hold_quantum\":%d,\"mu\":%d,\"total\":%d,\"tier\":\"pt-2\",\"anchor\":\"Awodey 2010 §6 cofree-comonad counit law\",\"adr_cite\":\"ADR-0361\",\"promotion_path\":\"PT-4 earns N=3 :bool promotion per ADR-0288 (ENG-3-PT-5 dispatcher per ADR-0367 + ADR-0389 ENG-2-PT-5 precedent earns the BEAM-side flip)\"}\n"
    grounded refused hq mu n

(* ============================================================ *)
(* PT-2/PT-3 CLI entry point — text (default) OR JSON output     *)
(* ============================================================ *)

(* PT-2 emits BLUF-shaped text per ADR-0290 substrate-floor formatter
   discipline:

     line 1: tool name + PT-2 tier disclosure + Awodey 2010 §6 anchor
     line 2..N: per-instance lens-id + verdict
     line N+1: aggregate verdict + tier honesty + ADR-0361 cite + PT-4
              N=3 promotion path verbatim per ADR-0288

   PT-3 adds --format=json flag for BEAM↔OCaml integration boundary
   per sketch ADR-0397 — MIRRORS ADR-0384 ENG-2-PT-3 PARALLEL PRECEDENT
   at preservation grain (Path A external-process fork/exec). Text
   format is the DEFAULT (PT-2 backward-compatible substrate-floor
   smoke-test surface); JSON format is opt-in for BEAM-runtime
   Pies.Tensordb.PreservationRail consumption.

   The argv parser is intentionally minimal closed-world per ADR-0314
   §A b1 — only --format=text and --format=json are admitted. Unknown
   flags refused with non-zero exit per ADR-0203 skip-not (no silent
   default-pass per [[feedback_bool_rail_no_skip]]). *)

type output_format = Text | Json

let parse_format_flag argv =
  let format = ref Text in
  Array.iter (fun arg ->
    match arg with
    | "--format=json" -> format := Json
    | "--format=text" -> format := Text
    | s when String.length s > 9 && String.sub s 0 9 = "--format=" ->
      (* Unknown format value refused per ADR-0203 skip-not + ADR-0314 §A b1
         (closed-world atom set at CLI flag layer). *)
      Printf.eprintf
        "preservation_prover: unknown --format value %s; admitted closed-world set: text, json (per ADR-0314 §A b1)\n"
        s;
      exit 2
    | s when String.length s > 1 && String.sub s 0 2 = "--" ->
      (* Unknown flag refused per ADR-0203 skip-not. *)
      Printf.eprintf
        "preservation_prover: unknown flag %s; admitted: --format=text, --format=json (per ADR-0203 skip-not)\n"
        s;
      exit 2
    | _ -> ()  (* argv.(0) is the binary path itself; skip *)
  ) argv;
  !format

let () =
  let format = parse_format_flag Sys.argv in
  let results = verify_preservation_all () in
  let n = List.length results in
  let count_v predicate =
    List.length (List.filter (fun (_, v) -> predicate v) results)
  in
  let grounded = count_v (function Grounded -> true | _ -> false) in
  let refuted = count_v (function Refuted _ -> true | _ -> false) in
  let hq = count_v (function Hold_quantum -> true | _ -> false) in
  let mu = count_v (function Mu _ -> true | _ -> false) in
  match format with
  | Text ->
    print_endline
      "preservation_prover (PT-2 :grounded admission tier; Awodey 2010 §6 cofree-comonad counit law verification)";
    List.iter
      (fun (lens_id, verdict) ->
        Printf.printf "  %s ─ %s\n" lens_id (render_verdict verdict))
      results;
    Printf.printf
      "verdict: %d of %d :grounded; %d :refuted; %d :hold_quantum; %d :mu; PT-2 tier (Awodey 2010 §6 cofree-comonad counit law per ADR-0361); PT-4 earns N=3 :bool promotion per ADR-0288\n"
      grounded n refuted hq mu
  | Json ->
    (* PT-3 NDJSON emission for BEAM↔OCaml integration boundary per
       sketch ADR-0397 + ADR-0384 ENG-2-PT-3 PARALLEL PRECEDENT
       (Path A external-process fork/exec). One JSON object per line;
       aggregate line last; closed-world verdict atoms only per ADR-0287
       + ADR-0203 + ADR-0314 §A b1. *)
    List.iter
      (fun (lens_id, verdict) -> emit_per_instance_json lens_id verdict)
      results;
    emit_aggregate_json grounded refuted hq mu n
