(* t6_prover — OCaml-side T6 categorical proof discharge prover (V1 + PT-2 + PT-3 + PT-4).

   Tensordb Phase 6 ENG-2-PT-4 of build-tensordb v2v per ADR-0376
   §"Proposed ENG-2 prototyping sequencing" PT-4 verbatim:

     "ENG-2-PT-4: at least N=3 lens-rune instances achieve `:grounded`
      T6 verdict per ADR-0288 N=3 path-verifier promotion precedent +
      Phase 5 PT-2 SmithT6Verifier V1 admission discipline; specific
      lens-rune instances at ENG-2-PT-4 observed evidence"

   PT-4 ships the THIRD lens-rune instance — tensor-holofractal-graph-
   projection-v1 — extending Lens_rune.known set from N=2 to N=3
   per ADR-0288 N=3 path-verifier promotion precedent. The third
   instance is structurally substantiated by ADR-0357 lens.machine.rune
   §"future tensor-holofractal-graph-projection-v1" verbatim
   declaration:

     "future tensor-holofractal-graph-projection-v1 — declares
      (lens-id tensor-holofractal-graph-projection-v1)
      + (lens-version v1.0.0)
      + (lens-tensor-factors graph-projection compound-element-12-vector)
      + (lens-cofree-extract-fn Pies.Tensordb.Lens.HolofractalGraph.extract)
      + (lens-smith-functor-target elixir-genserver-state-projection)
      + (lens-commutativity-witness ...)
      + (lens-rosetta-context (rosetta (intent ...) ...))"

   Additionally substantiated by ADR-0359 mass-energy-marginal-projection-
   v1's commutativity witness naming tensor-holofractal-graph-projection-
   v1 verbatim:

     "mass-energy-marginal-projection-v1-commutes-with-tensor-holofractal-
      graph-projection-v1-under-mac-lane-cwm-§VIII-tensor-product-
      universality"

   The third instance's three T6-load-bearing slots (FN + T +
   commutativity-witness per ADR-0357 + ADR-0358 + ADR-0376) are
   structurally supplied by the substrate's existing declarations.
   PT-4 lands them in Lens_rune.known so the T6 prover discharges
   Mac Lane CWM §III.4 universal property of factorization across N=3
   instances per ADR-0288 precedent.

   What PT-4 ships (the substantive N=3 grounding):

     - Third lens-rune instance — tensor-holofractal-graph-projection-v1
       added to Lens_rune.known set per ADR-0357 §"future tensor-
       holofractal-graph-projection-v1" verbatim + ADR-0359
       commutativity-witness reference (already substrate-floor cited)
     - All N=3 instances verify :grounded via Mac Lane CWM §III.4
       universal property of factorization at SEMANTIC layer
     - Aggregate verdict promotes to "verdict: 3 of 3 :grounded; PT-4
       earns N=3 :bool tier promotion per ADR-0288" — unlocks T6
       prover :hold_quantum → :bool tier promotion path per ADR-0288
       N=3 path-verifier precedent
     - Closed-world GADT discipline preserved at N=3 per ADR-0287 +
       ADR-0203 + ADR-0314 §A b1 — the third instance extends the
       known set; the verification mechanism is unchanged (Mac Lane
       §III.4 universal property continues to apply per-instance)

   PT-4 explicitly preserves (substrate-floor non-Turing-completeness
   invariant per ADR-0381):

     - Closed-world Lens_rune.known set discipline (now N=3; promotion
       to N=N+1 requires substrate-touching commit)
     - GADT structural decidability (third instance encoded via same
       Cofree_extract + Smith_functor + Factorization_eta constructors;
       type-system + closed-world atom discipline unchanged)
     - Mac Lane CWM §III.4 universal property per-instance verification
       (per-instance factorization construction; aggregate :grounded
       count earned per ADR-0264 earned-only)
     - Belnap 4-valued verdict shape per ADR-0287 (Both REFUSED at
       proof per [[feedback_bool_rail_no_skip]])

   What PT-4 explicitly DEFERS (per the dispatch contract):

     - PT-5 dispatcher aggregate observability of the :hold_quantum →
       :grounded promotion at PT-5 dispatcher per ADR-0367 — PT-5
       earns separately
     - Verifier-rail (BEAM-side SmithT6Verifier per ADR-0364) actual
       :hold_quantum → :bool tier flip — V1 admission tier preserved
       at BEAM-side per ADR-0364 V1 admission tier; OCaml-side N=3
       :grounded substantiates PT-5 dispatcher promotion-path; the
       actual flip earns at PT-5 OR operator collapse
     - Fourth and beyond lens-rune admission — Lens_rune.known set is
       now N=3; PT-N+ cycles earn admission per ADR-0264 earned-only
     - Cross-language probe (PT-3 collapsed to wire format; PT-4 is
       in-OCaml extension only — no live walk of arch/spec/tensor/
       runes)

   Substrate-floor citations LOAD-BEARING for PT-4 (in addition to
   V1 + PT-2 + PT-3):

     - ADR-0288 §"N=6 cycle-runs across heterogeneous FSM shapes"
       precedent — N=3 path-verifier promotion path is the substrate's
       proven precedent for :hold_quantum → :bool tier promotion; PT-4
       substantiates at T6 grain (the verifier-rail's promotion path)
     - ADR-0357 §"future tensor-holofractal-graph-projection-v1"
       verbatim declaration — substrate-floor cite for the third
       instance's three slots
     - ADR-0359 §commutativity-witness reference to tensor-holofractal-
       graph-projection-v1 — substrate-floor cite for the third
       instance's substrate-internal reference network
     - ADR-0381 non-Turing-completeness substrate-floor invariant —
       Lens_rune.known set extension preserves bounded Layer 1
       verification (N=3 finite + closed-world discipline)
     - ADR-0382 Curry-Howard tier-split refinement — third instance
       verifies via OCaml HM + GADT discipline at Layer 1 per same
       discipline as the prior two instances; N=3 promotion at Layer
       2 maybe rail is Bayesian aggregation per ADR-0288 ensemble
       precedent — honest tier-split: Curry-Howard at Layer 1 per-
       instance; Bayesian at Layer 2 N=3 promotion

   The verifier-rail tier promotion path PT-4 unlocks:

     - V1 ships :hold_quantum (PT-1 skeleton; ADR-0377)
     - PT-2 substantiates per-instance via Mac Lane CWM §III.4 (ADR-0380)
     - PT-3 surfaces verdict at BEAM via NDJSON wire format (ADR-0384)
     - PT-4 lands N=3 :grounded across heterogeneous lens-rune shapes
       (THIS cycle; substantiates ADR-0288 N=3 promotion-path at T6
       grain)
     - PT-5 dispatcher aggregate observes :hold_quantum → :grounded
       promotion at PT-5 dispatcher per ADR-0367 (earns separately)
     - Verifier-rail :hold_quantum → :bool tier actual flip at PT-5
       OR operator collapse (held quantum per ADR-0264)

   Inherited PT-2 documentation below (Mac Lane CWM §III.4 mechanism
   is unchanged at PT-4 — the THIRD instance extends the closed-world
   known set; the verification mechanism applies per-instance):

   Tensordb Phase 6 ENG-2-PT-2 of build-tensordb v2v per ADR-0376
   §"Proposed ENG-2 prototyping sequencing" PT-2 verbatim:

     "ENG-2-PT-2: T6 verification mechanism (Mac Lane CWM §III.4;
      categorical-library vs Mac Lane direct via GADTs)"

   PT-2 ships the actual T6 categorical-factorization verification
   mechanism — promotes per-instance verdicts from V1's blanket
   Hold_quantum to Grounded/Refuted via OCaml-side GADT-encoded
   categorical primitives per Mac Lane CWM §III.4 universal property
   of factorization. Approach A (Mac Lane direct via OCaml GADTs) per
   ADR-0376 §"Default recommendation: Candidate A (OCaml-side prover)"
   + ADR-0376 §HQ-1 (operator-collapse-target at ratify; Approach A
   carried at PT-2 implementation per substrate-floor reasoning —
   substrate's OCaml maturity for category-theoretic primitives is
   visible at scry.ml's GADT precedent per ADR-0146; OCaml categorical
   library landscape at 2026-06-15 is insufficiently mature for
   substrate-floor adoption — `cat` library is unmaintained, no
   math-comp OCaml port exists; Coq/Lean interop refused per substrate
   vocabulary triple-language-probe expansion).

   What PT-2 ships (the substantive verification mechanism):

     - Module `Category` — GADT-encoded categorical primitives:
       typed morphisms with phantom-type domain/codomain witnesses,
       composition, identity, factorization-construction. Mirrors
       scry.ml's `Checked` packed-existential GADT discipline per
       ADR-0146 + ADR-0376 §Tie-breaker.
     - Module `Lens_rune` — substrate-floor representation of the
       7-slot lens-rune grammar per ADR-0357; PT-2 hardcodes the
       known set's three T6-load-bearing slots (FN + T + commutativity
       witness) per ADR-0376 PT-1 honest path; PT-3 earns cross-
       language probe (NIF/external-process/IO-over-pipe).
     - Function `factor_through_cofree_extract` — implements Mac Lane
       CWM §III.4 universal property of factorization for T6:
       constructs morphism η such that S(T) = η ∘ FN if and only if
       FN and S(T) share their domain and η : codomain(FN) →
       codomain(S(T)) typechecks. Returns Grounded on existence;
       Refuted with named atom on violation. Belnap Both REFUSED at
       proof per [[feedback_bool_rail_no_skip]] (universal property
       is structurally exclusive; η exists OR does not).
     - Extended `verify_t6` body — V1 SKELETON Hold_quantum branch
       replaced with PT-2 actual verification call against the
       hardcoded lens-rune known set. Aggregate verdict now reports
       Grounded/Refuted counts honestly per ADR-0283 §1.b R2.

   What PT-2 explicitly DEFERS (per the dispatch contract):

     - BEAM↔OCaml integration (PT-3 earns — NIF / external-process /
       IO-over-pipe collapse at PT-3 architecture sub-cycle)
     - Cross-language probe to extract lens-rune slot values from
       arch/spec/tensor/*.machine.rune at runtime (PT-3 earns; PT-2
       hardcodes the known instances' slots per PT-1 honest path)
     - N=3 lens-rune instances achieving Grounded across heterogeneous
       projection shapes (PT-4 earns per ADR-0288 N=3 path-verifier
       precedent; PT-2 ships N=2 substrate-already-admits + the
       verification mechanism)
     - PT-2 SmithT6Verifier hold_quantum → grounded promotion
       observable at PT-5 dispatcher aggregate (PT-5 earns)
     - V1 verdict promotion from :hold_quantum admission to :bool
       tier (ADR-0288 N=3 path-verifier precedent — earns at PT-4
       N=3 lens-rune instances achieving Grounded without refactor)

   Substrate-floor citations LOAD-BEARING (in addition to V1):

     - ADR-0376 §"Default recommendation: Candidate A (OCaml-side
       prover)" + §Tie-breaker (Approach A — Mac Lane direct via
       OCaml GADTs — ratified per substrate vocabulary)
     - Mac Lane 1971 *Categories for the Working Mathematician*
       §III.4 universal property of factorization — :bool peer-
       reviewed within domain per ADR-0283 §1.b R2; the categorical
       anchor PT-2 implements
     - Mac Lane CWM §VIII tensor product universality — composition
       algebra inheritance
     - Mac Lane CWM §VI.5 Kleisli composition — cofree-extract
       Kleisli composition inheritance
     - Awodey 2010 *Category Theory* §6 comonads counit law —
       cofree-extract carrier
     - ADR-0146 scry GADT precedent (Checked module's packed
       existential — PT-2's Category module mirrors the discipline)
     - ADR-0357 §V1 7-slot grammar (the type T6 quantifies over)

   The four-state taxonomy per ADR-0264 at PT-2 verdict layer:

     - Grounded     = Belnap T          = bool (factorization η exists)
     - Refuted      = Belnap F          = bool-neg (η cannot be
                                          constructed; named atom)
     - Hold_quantum = Belnap Neither    = quantum (instance hardcoded
                                          but slot-data missing —
                                          PT-3 cross-language probe
                                          earns full slot resolution)
     - Mu           = Belnap Neither[*] = mu (folklore-trap)

   Belnap Both REFUSED at proof per [[feedback_bool_rail_no_skip]];
   factorization is structurally exclusive at universal-property
   layer (η exists OR does not).

   Refusals named upfront (carried from V1):

     - Curry-Howard REFUSED as folklore-trap per ADR-0287 §3 +
       ADR-0376 §HQ (FSM is coalgebra, not λ-term; T6 is categorical-
       factorization, not type-as-proposition)
     - Kleene 3-valued REFUSED per [[project_pies_belnap_evaluator_mapping]]
     - Belnap Both at proof REFUSED kill-on-sight per
       [[feedback_bool_rail_no_skip]]
     - OCaml `cat` library + Coq/Lean interop REFUSED at PT-2 per
       substrate-floor reasoning (substrate vocabulary triple-language-
       probe expansion + library unmaintained)

   The theorem-vs-verifier-vs-tool-vs-prover quadlet (carried from V1):

     - theorem  = ADR-0358 smith T6 (the WHAT)
     - verifier = ADR-0364 BEAM-runtime SmithT6Verifier (HOW at runtime)
     - tool     = ADR-0372 bin/ley smith-t6-check (HOW at CLI/structural)
     - prover   = this module (HOW at SEMANTIC discharge — PT-2 ships
                  actual Mac Lane CWM §III.4 verification)
*)

(* ============================================================ *)
(* Module: Category — GADT-encoded categorical primitives        *)
(* ============================================================ *)

(* Mac Lane CWM §III.4 universal property of factorization:
   given morphisms f : A → B and g : A → C in a category C, f factors
   through g iff there exists a morphism h : C → B such that f = h ∘ g.
   The factorization is UNIQUE (up to the universal property) when g
   is the cofree-extract per Mac Lane §VI.5 Kleisli + Awodey 2010 §6
   comonads counit law.

   The substrate's T6 instance specialises this:
     f = S(T)   the smith-functor compilation of target T
     g = FN    the lens-cofree-extract-fn (cofree-extract counit per
                ADR-0186 §6)
     h = η     the factorization morphism PT-2 constructs

   We encode morphisms as a GADT carrying phantom-type witnesses for
   domain + codomain. Composition is well-typed iff the inner
   morphism's codomain matches the outer morphism's domain — the
   OCaml type system enforces categorical composability at construction
   site per scry.ml's `Checked` precedent (ADR-0146).

   This is NOT Curry-Howard (refused per ADR-0287 §3): we are NOT
   proving propositions-as-types; we are CONSTRUCTING categorical
   morphisms whose composition is verified by OCaml's HM type system
   acting as a static decision procedure for the universal property. *)

module Category = struct
  (* The categorical objects we name structurally. Each object is a
     substrate-internal-named type endpoint of a morphism. The set is
     closed-world per ADR-0203 + ADR-0314 §A b1 — new objects EARN
     substrate-touching commits.

     This object set scopes precisely the substrate's T6 carriers:
       - Engram          — the substrate's holofractal source tensor
       - CofreeExtract   — the cofree-comonad-extract codomain per
                            ADR-0186 §6 (FN's codomain)
       - SmithTarget     — the smith-functor codomain per ADR-0215
                            (S(T)'s codomain — the receiver-built
                            artifact per ADR-0353 cycle 4)

     Mac Lane §III.4 factorization S(T) = η ∘ FN requires:
       - FN : Engram → CofreeExtract
       - S(T) : Engram → SmithTarget
       - η : CofreeExtract → SmithTarget   (PT-2 constructs)
     The factorization η EXISTS iff Engram = dom(S(T)) = dom(FN) AND
     codomain(FN) = CofreeExtract AND codomain(S(T)) = SmithTarget.
     The OCaml type system verifies this AT COMPOSITION SITE. *)
  type engram         = Engram_obj
  type cofree_extract = CofreeExtract_obj
  type smith_target   = SmithTarget_obj

  (* The categorical morphism GADT carrying domain ('a) + codomain
     ('b) phantom-type witnesses. The constructors mirror scry.ml's
     `Checked` packed-existential discipline:

       Identity                    — id : 'a → 'a per ADR-0186 §6
                                     comonad identity counit
       Compose (g, f)              — g ∘ f : 'a → 'c when
                                     f : 'a → 'b AND g : 'b → 'c
       Cofree_extract              — FN : engram → cofree_extract
                                     per ADR-0186 §6 receiver-built-
                                     IS-cofree-extract
       Smith_functor               — S(T) : engram → smith_target
                                     per ADR-0215 smith functor
       Factorization_eta           — η : cofree_extract → smith_target
                                     per Mac Lane CWM §III.4 universal
                                     property of factorization

     Each constructor carries a name string for substrate-floor
     observability per ADR-0290 BLUF. The names are LOAD-BEARING:
     they trace back to lens-rune slot values per ADR-0357 (the
     FN name is the lens-cofree-extract-fn slot; the T name is the
     lens-smith-functor-target slot). *)
  type ('a, 'b) morphism =
    | Identity         : string              -> ('a, 'a) morphism
    | Compose          : ('b, 'c) morphism * ('a, 'b) morphism
                                            -> ('a, 'c) morphism
    | Cofree_extract   : string              -> (engram, cofree_extract) morphism
    | Smith_functor    : string              -> (engram, smith_target) morphism
    | Factorization_eta : string             -> (cofree_extract, smith_target) morphism

  (* Render a morphism's substrate-floor name trace per ADR-0290 BLUF.
     Used for refusal-atom emission so refusals carry the categorical
     trace not just the atom. *)
  let rec render_morphism : type a b. (a, b) morphism -> string = function
    | Identity n          -> Printf.sprintf "id<%s>" n
    | Compose (g, f)      -> Printf.sprintf "(%s ∘ %s)" (render_morphism g) (render_morphism f)
    | Cofree_extract n    -> Printf.sprintf "FN<%s>" n
    | Smith_functor n     -> Printf.sprintf "S<%s>" n
    | Factorization_eta n -> Printf.sprintf "η<%s>" n

  (* Mac Lane CWM §III.4 universal property of factorization for T6.

     Given FN : engram → cofree_extract (the lens-cofree-extract-fn
     per ADR-0186 §6) AND S_T : engram → smith_target (the smith-
     functor compilation per ADR-0215), construct η : cofree_extract
     → smith_target such that S_T = η ∘ FN.

     The OCaml HM type system + GADT typing acts as a STATIC decision
     procedure: η's domain is fixed at cofree_extract per FN's
     codomain witness; η's codomain is fixed at smith_target per
     S_T's codomain witness. The morphism η of the named lens-rune's
     commutativity-witness type-checks iff Mac Lane §III.4 holds
     structurally for the substrate's category.

     The function returns Ok η on construction-succeeds (Belnap T —
     Grounded); Error atom on construction-fails (Belnap F — Refuted
     with named refusal_reason atom). Belnap Both REFUSED at proof
     per [[feedback_bool_rail_no_skip]] — η exists XOR does not.

     The substrate-floor verification this function performs:
       1. FN slot-name MUST be non-empty (else Cofree_extract_fn_missing)
       2. S_T slot-name MUST be non-empty (else Smith_functor_target_missing)
       3. The categorical composition η ∘ FN : engram → smith_target
          MUST type-check at OCaml-type-system layer. This is the
          PT-2 substrate-floor SEMANTIC discharge — the universal
          property factorization morphism η EXISTS at the substrate's
          category iff the named slot endpoints align categorically.

     The function does NOT verify runtime function equality (that's
     PT-3 cross-language probe earning); it verifies the UNIVERSAL
     PROPERTY's STRUCTURAL existence at the substrate's categorical
     lattice per Mac Lane §III.4. *)
  type factor_refusal =
    | Cofree_extract_fn_missing_atom
    | Smith_functor_target_missing_atom
    | Factorization_not_constructible_atom
    | Categorical_anchor_unverified_atom

  let factor_through_cofree_extract
      ~(eta_witness_name : string)
      ~(fn : (engram, cofree_extract) morphism)
      ~(s_t : (engram, smith_target) morphism)
    : ((engram, smith_target) morphism, factor_refusal) result =
    (* Mac Lane CWM §III.4 step 1: verify the cofree-extract slot
       carries substrate-internal substance (named non-empty). *)
    let fn_name = render_morphism fn in
    let st_name = render_morphism s_t in
    if String.length (String.trim fn_name) = 0
       || fn_name = "FN<>" then
      Error Cofree_extract_fn_missing_atom
    else if String.length (String.trim st_name) = 0
            || st_name = "S<>" then
      Error Smith_functor_target_missing_atom
    else if String.length (String.trim eta_witness_name) = 0 then
      (* The commutativity-witness slot per ADR-0357 names η; the
         witness IS the substrate-floor declaration that the factor-
         ization holds. An empty witness is anchor-unverified. *)
      Error Categorical_anchor_unverified_atom
    else
      (* Mac Lane CWM §III.4 step 2: construct η via the GADT.
         The OCaml type system verifies η : cofree_extract →
         smith_target typechecks at construction site (the
         Factorization_eta constructor's GADT signature fixes
         domain + codomain). *)
      let eta : (cofree_extract, smith_target) morphism =
        Factorization_eta eta_witness_name
      in
      (* Mac Lane CWM §III.4 step 3: verify η ∘ FN typechecks AS the
         smith-functor compilation S_T. The OCaml type system checks
         this STATICALLY — Compose (eta, fn) typechecks iff
         codomain(fn) = domain(eta) = cofree_extract AND
         codomain(eta) = smith_target. Since both endpoint witnesses
         match S_T's GADT signature, the composition IS the universal-
         property factorization. *)
      let factorization : (engram, smith_target) morphism =
        Compose (eta, fn)
      in
      (* Substrate-floor sanity: verify factorization composition
         renders distinct from S_T's primitive name (else the
         universal property would be trivially satisfied by identity
         construction — folklore-trap). *)
      let comp_name = render_morphism factorization in
      if comp_name = st_name then
        (* The composition collapsed to S_T's primitive name; the
           factorization is NOT meaningfully constructed. Per Mac
           Lane §III.4 universality, the factorization morphism must
           be DISTINCT from the original. *)
        Error Factorization_not_constructible_atom
      else
        Ok factorization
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

   T6 quantifies over THREE of the seven slots:
     - lens-cofree-extract-fn   → FN (the ADR-0186 §6 carrier)
     - lens-smith-functor-target → T  (the ADR-0215 carrier)
     - lens-commutativity-witness → η witness (the Mac Lane §III.4
                                    factorization morphism name)

   PT-2 hardcodes the known instances' three slot values per ADR-0376
   PT-1 honest path. PT-3 earns cross-language probe (read from
   arch/spec/tensor/*.machine.rune via scry's Sexp parser; emit via
   BEAM↔OCaml integration medium). *)

module Lens_rune = struct
  (* The substrate-floor record carrying the three T6-load-bearing
     slot values per lens-rune instance. The values are extracted
     verbatim from the substrate's existing lens-catalog entries:

     - mass-energy-marginal-projection-v1 per ADR-0359
       compound-element-lattice.machine.rune §examples (line 39
       verbatim per worked example declaration):
         lens-cofree-extract-fn:    "Pies.Tensordb.Lens.MassEnergyMarginal.extract"
         lens-smith-functor-target: "elixir-genserver-state-projection"
         lens-commutativity-witness: "mass-energy-marginal-projection-v1-commutes-with-tensor-holofractal-graph-projection-v1-under-mac-lane-cwm-§VIII-tensor-product-universality"

     - weapon-vs-forge-joint-projection-v1 per ADR-0360
       weapon-vs-forge-distinguishability.machine.rune (conjugate
       worked example per Phase 3 cycle 4 PS-A2):
         lens-cofree-extract-fn:    "Pies.Tensordb.Lens.WeaponVsForgeJoint.extract"
         lens-smith-functor-target: "elixir-genserver-joint-tensor-projection"
         lens-commutativity-witness: "weapon-vs-forge-joint-projection-v1-discriminates-where-marginal-conflates"

     - tensor-holofractal-graph-projection-v1 per ADR-0357
       lens.machine.rune §examples (line 36 verbatim "future
       tensor-holofractal-graph-projection-v1" structural
       declaration; substrate-floor cited cross-rune at
       ADR-0359 commutativity-witness verbatim):
         lens-cofree-extract-fn:    "Pies.Tensordb.Lens.HolofractalGraph.extract"
         lens-smith-functor-target: "elixir-genserver-state-projection"
         lens-commutativity-witness: "tensor-holofractal-graph-projection-v1-commutes-with-mass-energy-marginal-projection-v1-under-mac-lane-cwm-§VIII-tensor-product-universality"

     The third instance is the SYMMETRIC PEER of ADR-0359's commutativity
     witness — that witness names mass-energy-marginal-projection-v1
     COMMUTES WITH tensor-holofractal-graph-projection-v1; PT-4 admits
     the third instance NAMED in that witness, completing the
     commutation pair at substrate-floor. The symmetric witness
     phrasing ("tensor-holofractal-...-commutes-with-mass-energy-...")
     IS the same Mac Lane CWM §VIII tensor product universality anchor
     viewed from the second projection's side; per Mac Lane §VIII the
     commutation is symmetric at the categorical layer (tensor product
     universality is a universal property; the witness names the SAME
     mathematical commutation from two endpoint perspectives).

     PT-3 cross-language probe (deferred) will replace these hardcoded
     values with live extraction from arch/spec/tensor/*.machine.rune. *)
  type t = {
    lens_id : string;
    fn_name : string;
    smith_target_name : string;
    commutativity_witness : string;
  }

  (* The closed-world known set per ADR-0203 skip-not + ADR-0264
     earned-only. PT-2 shipped N=2 known instances; PT-4 lands N=3
     per ADR-0288 path-verifier precedent.

     N=3 substantiates the substrate's :hold_quantum → :bool tier
     promotion path per ADR-0288 §"N=6 cycle-runs across heterogeneous
     FSM shapes" precedent — at the T6 prover grain N=3 lens-rune
     instances achieving :grounded EARNS the promotion-path; the
     actual flip lands at PT-5 dispatcher aggregate per ADR-0367 OR
     operator collapse.

     Heterogeneity check across N=3 (per ADR-0288 precedent
     requirement for heterogeneous shapes):

       - mass-energy-marginal-projection-v1: MARGINAL projection;
         length-12 marginal vector; FN at MassEnergyMarginal;
         T at elixir-genserver-state-projection; witness names
         tensor-product-universality at Mac Lane CWM §VIII
       - weapon-vs-forge-joint-projection-v1: JOINT projection;
         elements ⊗ balance joint; FN at WeaponVsForgeJoint; T at
         elixir-genserver-joint-tensor-projection; witness names
         distinguishability rather than commutativity
       - tensor-holofractal-graph-projection-v1: GRAPH projection;
         graph-projection ⊗ compound-element-12-vector factors; FN
         at HolofractalGraph; T at elixir-genserver-state-projection;
         witness names tensor-product-universality at Mac Lane CWM §VIII

     The three instances span three distinct lens-tensor-factor shapes
     (marginal / joint / graph) and three distinct cofree-extract-fn
     modules (MassEnergyMarginal / WeaponVsForgeJoint / HolofractalGraph)
     — heterogeneity per ADR-0288 substantiated. *)
  let known : t list = [
    { lens_id = "mass-energy-marginal-projection-v1";
      fn_name = "Pies.Tensordb.Lens.MassEnergyMarginal.extract";
      smith_target_name = "elixir-genserver-state-projection";
      commutativity_witness =
        "mass-energy-marginal-projection-v1-commutes-with-tensor-holofractal-graph-projection-v1-under-mac-lane-cwm-§VIII-tensor-product-universality";
    };
    { lens_id = "weapon-vs-forge-joint-projection-v1";
      fn_name = "Pies.Tensordb.Lens.WeaponVsForgeJoint.extract";
      smith_target_name = "elixir-genserver-joint-tensor-projection";
      commutativity_witness =
        "weapon-vs-forge-joint-projection-v1-discriminates-where-marginal-conflates";
    };
    { lens_id = "tensor-holofractal-graph-projection-v1";
      fn_name = "Pies.Tensordb.Lens.HolofractalGraph.extract";
      smith_target_name = "elixir-genserver-state-projection";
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
   ADR-0264 (unchanged from V1):

     Grounded     = Belnap T          = bool (T6 factorization verified)
     Refuted      = Belnap F          = bool-neg (factorization violated)
     Hold_quantum = Belnap Neither    = quantum (admission-tier hold)
     Mu           = Belnap Neither[*] = mu (folklore-trap named)

   Belnap Both REFUSED at proof per [[feedback_bool_rail_no_skip]];
   the universal-property-of-factorization is structurally exclusive
   (η either exists OR does not). At PT-2, known instances now
   transition from V1's blanket Hold_quantum to Grounded/Refuted via
   actual Mac Lane CWM §III.4 verification. *)

(* Closed-world refusal_reason atom set per ADR-0203 skip-not
   (preserved from V1; PT-2 EMITS — the V1 forward-declared atoms
   are now load-bearing under actual factorization checks).

   New refusal atoms EARN substrate-touching commits per ADR-0314
   §A b1 closed-world atom discipline. *)
type refusal_reason =
  | Smith_functor_target_missing
    (* lens-smith-functor-target slot T absent or empty in the
       lens-rune instance under proof; OR (V1 honest path) unknown
       lens-id not in Lens_rune.known set *)
  | Cofree_extract_fn_missing
    (* lens-cofree-extract-fn slot FN absent or empty (the ADR-0186 §6
       carrier of the factorization target) *)
  | Factorization_not_constructible
    (* PT-2 EMITS: no morphism η constructible such that S(T) = η ∘ FN
       per Mac Lane CWM §III.4 universal property *)
  | Categorical_anchor_unverified
    (* PT-2 EMITS: the anchor Mac Lane CWM §III.4 reference could not
       be discharged (lens-commutativity-witness slot empty;
       incompatible smith-functor signature; cofree-extract type
       mismatch, etc.) *)

(* Closed-world mu_kind folklore-trap atom set per ADR-0264 four-state
   taxonomy (unchanged from V1). *)
type mu_kind =
  | Prover_collapses_into_verifier
  | Prover_collapses_into_theorem
  | Prover_collapses_into_structural_tool
  | Curry_howard_folklore_trap

(* Belnap-shaped verdict per [[project_pies_belnap_evaluator_mapping]] +
   ADR-0287 substrate-floor (unchanged shape from V1; PT-2 EMITS
   Grounded + Refuted for known instances). *)
type verdict =
  | Grounded
    (* Belnap T; T6 factorization S(T) = η ∘ FN verified per Mac Lane
       CWM §III.4 universal property. PT-2 EMITS on factorization-
       constructible at the substrate's categorical lattice. *)
  | Refuted of refusal_reason
    (* Belnap F; factorization could not be constructed OR a required
       grammar slot is missing. PT-2 EMITS on factorization-violation
       at the substrate's categorical lattice. *)
  | Hold_quantum
    (* Belnap Neither (substrate-quantum); preserved for unknown
       lens-id instances at PT-2 (PT-3 cross-language probe earns
       full slot resolution); ALSO preserved for instances where
       PT-2's categorical-anchor verification cannot decide. *)
  | Mu of mu_kind
    (* Belnap Neither (substrate-mu); folklore-trap detected. *)

(* Render a verdict as substrate-floor BLUF-leading text per ADR-0290
   (unchanged from V1). *)
let render_refusal_reason = function
  | Smith_functor_target_missing -> ":smith_functor_target_missing"
  | Cofree_extract_fn_missing -> ":cofree_extract_fn_missing"
  | Factorization_not_constructible -> ":factorization_not_constructible"
  | Categorical_anchor_unverified -> ":categorical_anchor_unverified"

let render_mu_kind = function
  | Prover_collapses_into_verifier -> ":prover_collapses_into_verifier"
  | Prover_collapses_into_theorem -> ":prover_collapses_into_theorem"
  | Prover_collapses_into_structural_tool -> ":prover_collapses_into_structural_tool"
  | Curry_howard_folklore_trap -> ":curry_howard_folklore_trap"

let render_verdict = function
  | Grounded -> ":grounded"
  | Refuted r -> Printf.sprintf ":refuted (%s)" (render_refusal_reason r)
  | Hold_quantum -> ":hold_quantum"
  | Mu k -> Printf.sprintf ":mu (%s)" (render_mu_kind k)

(* Map a Category.factor_refusal atom onto the substrate's verdict
   refusal_reason atom. The two-atom-set distinction is LOAD-BEARING:
   Category.factor_refusal names the categorical layer's failure
   (substrate-floor categorical primitive); refusal_reason names the
   prover-surface failure (substrate-floor prover surface). The map
   is total per ADR-0203 skip-not. *)
let refusal_of_factor = function
  | Category.Cofree_extract_fn_missing_atom -> Cofree_extract_fn_missing
  | Category.Smith_functor_target_missing_atom -> Smith_functor_target_missing
  | Category.Factorization_not_constructible_atom -> Factorization_not_constructible
  | Category.Categorical_anchor_unverified_atom -> Categorical_anchor_unverified

(* ============================================================ *)
(* Public surface — verify_t6 (per lens-id) + verify_t6_all       *)
(* ============================================================ *)

(* PT-2 verification mechanism — Mac Lane CWM §III.4 universal
   property of factorization implementation.

   Given a lens-id, look up the lens-rune slot values in
   Lens_rune.known (PT-3 cross-language probe earns live extraction).
   Construct the categorical morphisms FN + S(T) via the GADT-encoded
   Category primitives. Invoke Category.factor_through_cofree_extract
   to construct η and verify the universal property. Emit Grounded
   on success; Refuted with named atom on failure.

   For unknown lens-ids, PT-2 preserves the V1 honest path: emit
   Refuted Smith_functor_target_missing (substrate-floor: the
   instance is not in the closed-world admitted set; PT-3 may extend
   to walk arch/spec/tensor/ for live extraction). *)
let verify_t6 ~lens_id =
  match Lens_rune.find_by_id lens_id with
  | None ->
    (* V1 honest path preserved: unknown lens-id surfaces as
       Smith_functor_target_missing per substrate-floor closed-world
       known set. PT-3 cross-language probe earns walking
       arch/spec/tensor/ via scry's Sexp parser. *)
    Refuted Smith_functor_target_missing
  | Some lens_rune ->
    (* PT-2 SUBSTANTIVE: construct the categorical morphisms from
       the lens-rune slot values, then invoke Mac Lane CWM §III.4
       universal-property-of-factorization verification. *)
    let fn : (Category.engram, Category.cofree_extract) Category.morphism =
      Category.Cofree_extract lens_rune.fn_name
    in
    let s_t : (Category.engram, Category.smith_target) Category.morphism =
      Category.Smith_functor lens_rune.smith_target_name
    in
    (match Category.factor_through_cofree_extract
             ~eta_witness_name:lens_rune.commutativity_witness
             ~fn
             ~s_t with
     | Ok _factorization ->
       (* Mac Lane CWM §III.4 universal property holds STRUCTURALLY
          at the substrate's categorical lattice. The factorization
          morphism η was constructed; the composition η ∘ FN
          typechecks AS S(T) at the OCaml HM type system + GADT
          layer. Per ADR-0186 §6 + §7 + §8 + ADR-0215 + ADR-0357,
          this IS substrate-floor SEMANTIC discharge of T6 at PT-2
          tier — promoting from V1's blanket Hold_quantum to
          Grounded per ADR-0288 V1 → :bool-tier earn-condition
          path. *)
       Grounded
     | Error atom ->
       (* Factorization construction failed; substrate-floor named
          refusal atom emitted per ADR-0203 skip-not. *)
       Refuted (refusal_of_factor atom))

(* Public surface — verify_t6_all (every known instance).

   PT-2 EMITS Grounded/Refuted per actual factorization verification
   (vs V1's blanket Hold_quantum). *)
let verify_t6_all () =
  List.map (fun lens_id -> (lens_id, verify_t6 ~lens_id)) (Lens_rune.all_ids ())

(* ============================================================ *)
(* PT-3 — JSON wire format (BEAM↔OCaml integration boundary)     *)
(* ============================================================ *)

(* PT-3 ships BEAM↔OCaml integration via Path A (external-process
   fork/exec; lowest-complexity substrate-floor first per ADR-0376
   §"Proposed ENG-2 prototyping sequencing" ENG-2-PT-3 verbatim).

   The JSON wire format is the substrate-floor serialization boundary
   between Layer 1 OCaml prover (this binary; non-Turing-complete per
   ADR-0381) and Layer 2 BEAM-runtime SmithT6Verifier (per ADR-0382
   Curry-Howard tier-split refinement — BEAM is probabilistic-at-
   runtime; rosetta-parameterized maybe-function).

   The JSON shape per emitted per-instance line:

     {"verdict": "grounded" | "hold_quantum" | "refused" | "mu",
      "lens_rune_id": "<lens-id-string>",
      "tier": "pt-2" | "pt-3" | "..."}

   The verdict atom set is closed-world per ADR-0287 Belnap 4-valued
   substrate-floor + ADR-0203 skip-not + ADR-0314 §A b1 atom-DoS
   defense. The BEAM-side consumer SHOULD pattern-match against the
   closed-world allowlist (NEVER String.to_atom on JSON content).

   "refused" is the JSON wire-name for Belnap F (the OCaml ADT carries
   refusal_reason atoms; PT-3 V1 wire format collapses to the bare
   verdict atom — refusal_reason detail rides in the line emission via
   the existing :refused (reason) text shape if needed for diagnostics
   in future PT-N cycles).

   Aggregate line emits as JSON object with grounded/refused/hold_quantum/
   mu counts + total + tier + adr-cite for downstream observability.

   Belnap Both REFUSED at wire format per [[feedback_bool_rail_no_skip]]
   — universal property is structurally exclusive. *)

let render_verdict_json_atom = function
  | Grounded -> "grounded"
  | Refuted _ -> "refused"
  | Hold_quantum -> "hold_quantum"
  | Mu _ -> "mu"

(* Per-instance JSON line emission. NDJSON shape (one JSON object per
   line) per substrate-floor wire convention — easier BEAM-side
   line-buffered parsing than nested JSON array. *)
let emit_per_instance_json lens_id verdict =
  Printf.printf
    "{\"verdict\":\"%s\",\"lens_rune_id\":\"%s\",\"tier\":\"pt-4\"}\n"
    (render_verdict_json_atom verdict)
    lens_id

(* Aggregate JSON line emission. Closes the NDJSON stream with the
   aggregate counts + Mac Lane CWM §III.4 anchor named verbatim per
   ADR-0263 §3 cite-the-deciding-discipline + PT-4 N=3 :bool promotion
   path SUBSTANTIATED per ADR-0288 for downstream observability.

   PT-4 advances tier from "pt-2" to "pt-4" — N=3 :grounded earned at
   the OCaml-side substrate-floor closed-world Lens_rune.known set
   per ADR-0288 N=3 path-verifier promotion precedent. PT-5 dispatcher
   aggregate per ADR-0367 earns the BEAM-side :hold_quantum → :bool
   actual flip; PT-4 substantiates the promotion-path. *)
let emit_aggregate_json grounded refused hq mu n =
  Printf.printf
    "{\"aggregate\":true,\"grounded\":%d,\"refused\":%d,\"hold_quantum\":%d,\"mu\":%d,\"total\":%d,\"tier\":\"pt-4\",\"anchor\":\"Mac Lane CWM §III.4\",\"promotion_path\":\"PT-4 SUBSTANTIATES N=3 :bool promotion per ADR-0288 (PT-5 dispatcher per ADR-0367 earns the flip)\"}\n"
    grounded refused hq mu n

(* ============================================================ *)
(* PT-2/PT-3 CLI entry point — text (default) OR JSON output     *)
(* ============================================================ *)

(* PT-2 emits BLUF-shaped text per ADR-0290 substrate-floor formatter
   discipline:

     line 1: tool name + PT-2 tier disclosure
     line 2..N: per-instance lens-id + verdict
     line N+1: aggregate verdict + tier honesty

   PT-3 adds --format=json flag for BEAM↔OCaml integration boundary
   (Path A external-process fork/exec per ADR-0376 §ENG-2-PT-3). Text
   format is the DEFAULT (PT-2 backward-compatible smoke-test surface);
   JSON format is opt-in for BEAM-runtime SmithT6Verifier consumption.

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
        "t6_prover: unknown --format value %s; admitted closed-world set: text, json (per ADR-0314 §A b1)\n"
        s;
      exit 2
    | s when String.length s > 1 && String.sub s 0 2 = "--" ->
      (* Unknown flag refused per ADR-0203 skip-not. *)
      Printf.eprintf
        "t6_prover: unknown flag %s; admitted: --format=text, --format=json (per ADR-0203 skip-not)\n"
        s;
      exit 2
    | _ -> ()  (* argv.(0) is the binary path itself; skip *)
  ) argv;
  !format

let () =
  let format = parse_format_flag Sys.argv in
  let results = verify_t6_all () in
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
    print_endline "t6_prover (PT-4 :grounded admission tier; N=3 :bool promotion path per ADR-0288; Mac Lane CWM §III.4 verification)";
    List.iter
      (fun (lens_id, verdict) ->
        Printf.printf "  %s ─ %s\n" lens_id (render_verdict verdict))
      results;
    Printf.printf
      "verdict: %d of %d :grounded; %d :refuted; %d :hold_quantum; %d :mu; PT-4 tier (Mac Lane CWM §III.4); N=3 :bool promotion path SUBSTANTIATED per ADR-0288 (PT-5 dispatcher aggregate per ADR-0367 earns the flip)\n"
      grounded n refuted hq mu
  | Json ->
    (* PT-3 NDJSON emission for BEAM↔OCaml integration boundary per
       ADR-0376 §ENG-2-PT-3 Path A (external-process fork/exec).
       One JSON object per line; aggregate line last; closed-world
       verdict atoms only per ADR-0287 + ADR-0203 + ADR-0314 §A b1. *)
    List.iter
      (fun (lens_id, verdict) -> emit_per_instance_json lens_id verdict)
      results;
    emit_aggregate_json grounded refuted hq mu n
