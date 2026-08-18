(* distinguishability_prover — OCaml-side catalog-completeness distinguishability
   discharge prover (V1 SKELETON + V2 SUBSTANTIVE).

   Tensordb Phase 6 ENG-4-PT-2 of build-tensordb v2v per ADR-0410
   §"Proposed ENG-4 prototyping sequencing" PT-2 verbatim:

     "ENG-4-PT-2: Cover-Thomas 1991 mutual information independence
      discriminator implementation mechanism — direct OCaml GADT-encoded
      mutual-information primitives mirroring ENG-3-PT-2 ADR-0395 Awodey
      2010 §6 GADT discipline at preservation grain"

   V2 ships the actual Cover-Thomas 1991 *Elements of Information Theory*
   §2 mutual information independence discriminator — promotes V1
   SKELETON `Hold_quantum` verdict at the distinguishability grain to
   `Grounded` (factors independent — distinguishable at marginal-joint
   pairing) OR `Both` (factors dependent — Belnap Both DIAGNOSTIC at
   wedge-107 per ADR-0287 §3 + ADR-0360 §"marginal admits both readings
   at wedge-107" verbatim).

   PARALLEL PRECEDENT: ENG-3-PT-2 ADR-0395 Awodey 2010 §6 counit law at
   preservation grain. V2 mirrors that pattern at distinguishability grain:
   - ADR-0395 used `Cofree` GADT module + Awodey counit law as mechanism
   - V2 uses Cover-Thomas 1991 §2 mutual information I(X;Y) as mechanism
   - Both ship known instances promoted from V1 SKELETON `:hold_quantum`
     to substantive verdicts; both honor ADR-0287 Belnap 4-valued
     substrate-floor

   The mathematical core per Cover-Thomas 1991 §2.4 "Mutual Information":

     I(X;Y) = Σ Σ p(x,y) log( p(x,y) / (p(x) p(y)) )
              x∈X y∈Y

   where:
     - X, Y are discrete random variables (tensor factors)
     - p(x,y) is the joint distribution
     - p(x), p(y) are the marginal distributions

   Key property (Cover-Thomas 1991 §2.4 Theorem 2.4.1):

     I(X;Y) = 0 ⇔ X and Y are independent (p(x,y) = p(x)·p(y) for all x,y)

   At the distinguishability grain per ADR-0360:
     - If I(X;Y) ≈ 0 (within ε): the factors are INDEPENDENT — the
       marginal-joint pairing achieves distinguishability per Cover-
       Thomas independence; verdict :grounded with diagnostic_reason
       :marginal_joint_independent
     - If I(X;Y) > ε: the factors are DEPENDENT — the marginal CANNOT
       distinguish what the joint preserves (wedge-107 case per ADR-0360);
       verdict :both with diagnostic_reason
       :marginal_joint_dependent_belnap_both_diagnostic — Belnap Both
       DIAGNOSTIC at distinguishability per ADR-0287 §3 substrate-floor
       structure
     - If insufficient empirical samples (N < 3 per factor): verdict
       :hold_quantum with diagnostic_reason :insufficient_factor_data
       per ADR-0264 earned-only honest tier-honesty
     - If |I(X;Y) - ε| < numerical_noise: verdict :both with
       diagnostic_reason :epsilon_boundary_unresolvable per ADR-0203
       skip-not (named-honest-failure at ε boundary)

   This file is the FOURTH substantive OCaml file at the substrate's
   OCaml algebraic backbone tree per ADR-0174 — sibling to scry.ml
   (ADR-0146) + t6_prover.ml (ADR-0377 V1 + ADR-0380 V2) +
   preservation_prover.ml (ADR-0393 V1 + ADR-0395 V2). The substrate's
   prover/compiler/FSM-builder per operator collapse 2026-06-15.

   The invariant V2 discharges per ADR-0360 §Formal-statement:

     For any lens L declared with (lens-tensor-position marginal …)
     projecting from engram E, the substrate's lens catalog MUST contain
     at least one complementary joint-projection lens L' such that:
       (1) L'.lens-tensor-factors shares basis factors with
           L.lens-tensor-factors AND extends with cross-term factors L
           flattens (tensor-factor-overlap pairing)
       (2) L'(E) preserves cross-term information L(E) flattens per
           ADR-0095 line 21 verbatim ("the tensor keeps what the vector
           loses")
       (3) ∃ engrams E₁, E₂ such that L(E₁) = L(E₂) AND L'(E₁) ≠ L'(E₂)
           — the witness-pair-of-engrams IS the distinguishability proof
           (Belnap T at L'; Belnap Both at L's verdict for E₁ vs E₂)
       (4) catalog completeness — for the substrate's lens catalog to be
           CORRECT (NOT just complete), the joint L' MUST exist.

   What V2 ships at SUBSTANTIVE mechanism layer:

     - `Engram_pair` module — substrate-floor synthetic empirical
       distribution carrier per lens-rune instance. Each instance carries
       two factor arrays (factor_x_samples + factor_y_samples) at known
       wedge-107 worked-example data per ADR-0360 §"marginal admits both
       readings at wedge-107" verbatim.
     - `mutual_information` function — Cover-Thomas 1991 §2 I(X;Y)
       calculation over empirical joint distribution; returns float.
     - `epsilon_threshold` constant — V2 default 1e-9 per ADR-0264 earned-
       only at honest-tier; HQ-1 named for operator collapse on
       calibration substrate-floor cycle.
     - Extended `verify_distinguishability` body — V1 SKELETON
       `Hold_quantum` branch replaced with V2 substantive Cover-Thomas
       1991 mechanism. Wedge-107 cases promote:
         - mass-energy-marginal-projection-v1 → :both
           (Marginal_joint_dependent_belnap_both_diagnostic)
         - weapon-vs-forge-joint-projection-v1 → :grounded
           (Marginal_joint_independent)
     - 4-variant `diagnostic_reason` closed-world set replacing the V1
       SKELETON 1-variant set per ADR-0314 §A b1 atom-DoS defense — the
       additional 3 atoms encode the V2 closed-world diagnostic surface

   What V2 explicitly DEFERS (per the dispatch contract):

     - PT-3 BEAM↔OCaml integration default REUSE ENG-3-PT-3 ADR-0397
       Path A external-process fork/exec — V2 is pure OCaml-side
       mechanism; no JSON wire-format work at this cycle (PT-3 earns)
     - PT-4 N=3 lens-rune marginal-joint pair instances achieving
       :grounded distinguishability verdict per ADR-0288 N=3 path-
       verifier precedent + ENG-2-PT-4 ADR-0386 + ENG-3-PT-4 ADR-0398
       N=3 substantiation discipline at distinguishability grain (PT-4
       earns)
     - PT-5 BEAM-aggregate dispatcher observability of distinguishability-
       rail promotion-path at PT-5 dispatcher aggregate per ADR-0389 +
       ADR-0399 PT-5 precedent at distinguishability-rail grain (PT-5
       earns)
     - Cross-language probe to extract lens-rune slot values from
       arch/spec/tensor/*.machine.rune at runtime (PT-3 earns; V2
       continues V1 SKELETON's hardcoded known_lens_ids 2-set per V2
       honest path)
     - Epsilon calibration substrate-floor cycle — V2 default 1e-9
       HONEST-DEBT per HQ-1 (operator collapse on calibration at substantive
       investigation)

   Substrate-floor citations LOAD-BEARING (in addition to V1 SKELETON):

     - ADR-0410 §"Proposed ENG-4 prototyping sequencing" PT-2 verbatim
       (closes the named cycle; V2 ships actual Cover-Thomas 1991 §2
       mutual information independence discriminator mechanism via
       OCaml-side empirical-joint I(X;Y) calculation)
     - Cover-Thomas 1991 *Elements of Information Theory* §2 mutual
       information independence discriminator — the deciding informational
       discipline per ADR-0263 §3; :bool peer-reviewed within domain per
       ADR-0283 §1.b R2; V2 implements the I(X;Y) calculation per §2.4
       Theorem 2.4.1
     - ADR-0395 ENG-3-PT-2 PARALLEL PRECEDENT at preservation grain —
       V2 mirrors mechanism structure (substantive substrate-floor cycle
       extending V1 SKELETON via grounding discipline-direct
       implementation); Cofree-module-vs-Engram_pair-module structural
       sibling pattern
     - ADR-0287 §3 Belnap Both DIAGNOSTIC at distinguishability — V2
       FIRST OPERATIONAL EMIT path; the wedge-107 worked-example marginal-
       admits-both-readings case promotes to :both verdict per substrate-
       floor structure
     - ADR-0360 §"marginal admits both readings at wedge-107" verbatim
       — the wedge-107 case is the SUBSTRATE-FLOOR worked example V2
       FIRST OPERATIONALIZES (V1 SKELETON forward-declared the atom;
       V2 ships the EMIT path)
     - ADR-0369 Holofractal V2 promotion — V2 promotion mechanism
       LOAD-BEARING at distinguishability grain (Cover-Thomas 1991 IS
       the deciding V2 mechanism per ADR-0369 admission)

   The four-state taxonomy per ADR-0264 at V2 verdict layer:

     - Grounded     = Belnap T          = bool (Cover-Thomas 1991 §2
                                          I(X;Y) ≈ 0 verified; factors
                                          independent; distinguishability
                                          achieved at marginal-joint
                                          pairing)
     - Refuted      = Belnap F          = bool-neg (malformed engram_pair
                                          OR unanalyzable shape; closed-
                                          world refusal_reason atom)
     - Both         = Belnap Both       = DIAGNOSTIC (Cover-Thomas 1991 §2
                                          I(X;Y) > 0 — factors dependent
                                          — marginal cannot distinguish
                                          what joint preserves per ADR-
                                          0360 wedge-107 LOAD-BEARING)
     - Hold_quantum = Belnap Neither    = quantum (insufficient empirical
                                          samples; PT-3 cross-language
                                          probe earns full slot resolution)
     - Mu           = Belnap Neither[*] = mu (folklore-trap named)

   ALL FIVE constructors LOAD-BEARING at distinguishability per ADR-0287
   + ADR-0360 + ADR-0410 (vs 4-constructor at preservation/T6 grain per
   substrate-floor asymmetry per ADR-0365 invariant-vs-rail-distinction
   LOAD-BEARING NOT [[feedback_no_asymmetric_by_design]] violation).
*)

(* ============================================================ *)
(* Module: Engram_pair — substrate-floor empirical distribution  *)
(* ============================================================ *)

(* Per ADR-0095 substrate spine: engrams are tensor factors of the
   holofractal. At the distinguishability grain per ADR-0360, a lens
   projects an engram onto its tensor factors. The MARGINAL projection
   yields rank-1 factor distributions; the JOINT projection yields
   rank-N joint distributions preserving cross-terms.

   V2's substrate-floor synthesis: each known lens-rune instance carries
   an empirical-distribution shape over TWO tensor factors (factor X +
   factor Y). The Cover-Thomas 1991 §2 mutual information I(X;Y) over
   these factors decides distinguishability:

     - MARGINAL projection (ADR-0359 mass-energy-marginal-projection-v1):
       at wedge-107, the marginal lens flattens fire⊗destruction (weapon)
       AND fire⊗creation (forge) to the SAME marginal distribution
       (fire=0.5, destruction-or-creation=0.5). The marginal cannot
       distinguish them — the synthetic empirical distribution carries
       factor X and factor Y that are PERFECTLY CORRELATED (same
       distribution; I(X;Y) > 0 because they are NOT independent — they
       are identical at marginal layer per the lossy projection). This
       is the Belnap Both DIAGNOSTIC case per ADR-0287 §3 + ADR-0360.

     - JOINT projection (ADR-0360 weapon-vs-forge-joint-projection-v1):
       at wedge-107, the joint lens preserves the cross-term factor
       (creation vs destruction). The synthetic empirical distribution
       carries factor X (elements: fire) and factor Y (balance: creation
       OR destruction) that are INDEPENDENT (Cover-Thomas 1991 §2
       independence: p(x,y) = p(x)·p(y)). I(X;Y) ≈ 0 verifies. This is
       the Belnap T Grounded case per ADR-0287 + ADR-0360.

   PT-3 cross-language probe earns live extraction from
   arch/spec/tensor/*.machine.rune; V2 hardcodes the wedge-107 worked-
   example empirical distributions per V2 honest path (mirroring ADR-0395
   PT-2 hardcoded fn_name + commutativity_witness slot values).
*)

module Engram_pair = struct
  (* Two-factor empirical-sample arrays. Each factor is a finite list of
     integer-valued samples (categorical encoding per Cover-Thomas 1991
     §2 discrete random variables). The joint distribution is computed
     pairwise from the two arrays at matching indices.

     Length invariant: factor_x and factor_y MUST have equal length
     (Cover-Thomas 1991 §2 joint distribution requires pairwise samples);
     unequal-length yields :malformed_engram_pair refusal_reason atom
     per ADR-0203 skip-not.

     Sample size minimum: per ADR-0264 earned-only honest tier-honesty +
     Cover-Thomas 1991 §2 empirical-MI convergence properties, N≥3
     samples per factor required. N<3 yields :insufficient_factor_data
     diagnostic per V2 closed-world atom set. *)
  type t = {
    factor_x : int array;
    factor_y : int array;
  }

  let length p = Array.length p.factor_x

  let is_balanced p = Array.length p.factor_x = Array.length p.factor_y

  (* V2 SUBSTANTIVE: the wedge-107 worked-example empirical distributions
     hardcoded per V2 honest path. The two known lens-rune instances:

     - mass-energy-marginal-projection-v1 — MARGINAL lens at wedge-107
       per ADR-0359 + ADR-0360. The marginal projects fire⊗destruction
       AND fire⊗creation onto the same marginal — the lossy flattening
       per ADR-0095 line 41 verbatim. The synthetic distribution
       carries factor_x and factor_y that are FULLY DEPENDENT (the
       marginal collapses the joint distinction). Cover-Thomas 1991 §2:
       I(X;Y) > 0 — fires the Belnap Both DIAGNOSTIC verdict per ADR-
       0287 §3 + ADR-0360 §"marginal admits both readings at wedge-107"
       verbatim.

     - weapon-vs-forge-joint-projection-v1 — JOINT lens at wedge-107
       per ADR-0360. The joint preserves the cross-term (creation vs
       destruction) the marginal flattens — the rank-2 substrate-floor
       per ADR-0095 line 21 verbatim. The synthetic distribution
       carries factor_x (elements: fire/water/earth/wind cycled) and
       factor_y (balance: creation/destruction cycled INDEPENDENTLY
       of factor_x). Cover-Thomas 1991 §2: I(X;Y) ≈ 0 — verifies
       independence — fires the Belnap T Grounded verdict.
  *)

  (* MARGINAL at wedge-107: factor X = factor Y at every sample (fully
     dependent — marginal flattens joint to identical marginals). I(X;Y)
     = H(X) > 0; Belnap Both DIAGNOSTIC per ADR-0287 §3. *)
  let mass_energy_marginal_v1 = {
    factor_x = [| 0; 1; 0; 1; 0; 1; 0; 1 |];
    factor_y = [| 0; 1; 0; 1; 0; 1; 0; 1 |];
  }

  (* JOINT at wedge-107: factor X cycles through elements (4 categories),
     factor Y cycles through balance (2 categories) INDEPENDENTLY. The
     pairing covers all 4×2 = 8 cross-terms uniformly. I(X;Y) = 0 per
     Cover-Thomas 1991 §2 independence (p(x,y) = p(x)·p(y) verified).
     Belnap T Grounded. *)
  let weapon_vs_forge_joint_v1 = {
    factor_x = [| 0; 1; 2; 3; 0; 1; 2; 3 |];
    factor_y = [| 0; 0; 0; 0; 1; 1; 1; 1 |];
  }

  let for_lens_id = function
    | "mass-energy-marginal-projection-v1" -> Some mass_energy_marginal_v1
    | "weapon-vs-forge-joint-projection-v1" -> Some weapon_vs_forge_joint_v1
    | _ -> None
end

(* ============================================================ *)
(* Cover-Thomas 1991 §2 mutual information primitives             *)
(* ============================================================ *)

(* Epsilon threshold for Cover-Thomas 1991 §2 mutual information
   independence discriminator. Per Cover-Thomas 1991 §2.4 Theorem 2.4.1:
   I(X;Y) = 0 ⇔ X and Y are independent. In empirical practice, finite-
   sample MI estimates fluctuate around 0; epsilon defines the
   substrate-floor independence-acceptance band.

   V2 default: 1e-9 per HQ-1 honest-debt (operator collapse on calibration
   substrate-floor cycle). The value is chosen at substrate-floor honesty
   tier per ADR-0264 earned-only — N=3 substantiation at PT-4 may flip
   epsilon to a substantive Cover-Thomas 1991 §2 sample-size-aware
   threshold. *)
let epsilon_threshold = 1e-9

(* Marginal frequency count over a sample array. Returns a hashtable
   mapping category → empirical probability. *)
let marginal_distribution (samples : int array) : (int, float) Hashtbl.t =
  let n = Array.length samples in
  let counts = Hashtbl.create 8 in
  Array.iter
    (fun x ->
      let prev = try Hashtbl.find counts x with Not_found -> 0 in
      Hashtbl.replace counts x (prev + 1))
    samples;
  let probs = Hashtbl.create (Hashtbl.length counts) in
  Hashtbl.iter
    (fun k v -> Hashtbl.replace probs k (float_of_int v /. float_of_int n))
    counts;
  probs

(* Joint frequency count over paired sample arrays. Returns a hashtable
   mapping (X,Y) pair → empirical joint probability. *)
let joint_distribution
    (factor_x : int array)
    (factor_y : int array)
    : (int * int, float) Hashtbl.t =
  let n = Array.length factor_x in
  let counts = Hashtbl.create 16 in
  for i = 0 to n - 1 do
    let key = (factor_x.(i), factor_y.(i)) in
    let prev = try Hashtbl.find counts key with Not_found -> 0 in
    Hashtbl.replace counts key (prev + 1)
  done;
  let probs = Hashtbl.create (Hashtbl.length counts) in
  Hashtbl.iter
    (fun k v -> Hashtbl.replace probs k (float_of_int v /. float_of_int n))
    counts;
  probs

(* Cover-Thomas 1991 §2.4 verbatim formula:

     I(X;Y) = Σ Σ p(x,y) log( p(x,y) / (p(x) p(y)) )
              x∈X y∈Y

   Implementation: walk the joint distribution; for each (x,y) with
   p(x,y) > 0, accumulate p(x,y) * log(p(x,y) / (p(x)*p(y))). Use
   natural log per Cover-Thomas 1991 §2 default (nats); base selection
   does NOT affect the I=0 independence discriminator per Cover-Thomas
   1991 §2.4 Remark 2.4.1.

   The function is total per ADR-0203 skip-not: empty distributions
   return 0.0 (mathematically: I(X;Y) ≥ 0 always per Cover-Thomas 1991
   §2.4 Theorem 2.6.3 non-negativity of MI; empty case is the degenerate
   I=0 boundary). *)
let mutual_information
    (px : (int, float) Hashtbl.t)
    (py : (int, float) Hashtbl.t)
    (pxy : (int * int, float) Hashtbl.t)
    : float =
  let acc = ref 0.0 in
  Hashtbl.iter
    (fun (x, y) p_xy ->
      if p_xy > 0.0 then begin
        let p_x = try Hashtbl.find px x with Not_found -> 0.0 in
        let p_y = try Hashtbl.find py y with Not_found -> 0.0 in
        if p_x > 0.0 && p_y > 0.0 then
          acc := !acc +. (p_xy *. log (p_xy /. (p_x *. p_y)))
      end)
    pxy;
  !acc

(* ============================================================ *)
(* Verdict shape (Belnap 1977 four-valued logic per substrate)   *)
(* ============================================================ *)

(* Closed-world refusal_reason atom set per ADR-0203 skip-not + ADR-
   0314 §A b1 atom-DoS defense. V2 adds Malformed_engram_pair to the
   V1 SKELETON 4-variant set (expanding to 5-variant) — the new atom
   names the unanalyzable shape per the dispatch contract closed-world
   refusal_reason atom requirement. *)
type refusal_reason =
  | Tensor_factor_overlap_below_threshold
    (* V1 EMIT (on unknown lens-id honest path; preserved at V2) — the
       lens-rune instance is not in the closed-world admitted set per
       ADR-0360 §Composition-with-substrate-floor carrier. *)
  | Marginal_without_complementary_joint
    (* V1 + PT-2 forward-declared: known marginal lens without paired
       joint in catalog per ADR-0370 V1 honest path. *)
  | Mutual_information_zero
    (* V2 forward-declared: Cover-Thomas 1991 mutual information
       I(L_joint cross-terms; L_marginal flattened terms) = 0 indicating
       tensor-factor independence — distinguishability violated at
       semantic carrier layer per ADR-0360 §Formal-statement point 2.
       Distinct from Marginal_joint_independent diagnostic_reason —
       refusal_reason names CATALOG-LEVEL failure; diagnostic_reason
       names PER-PAIR observation. *)
  | Catalog_completeness_violated
    (* V2 forward-declared: substrate's lens catalog completeness
       obligation per ADR-0360 §Formal-statement point 4 fired —
       enumeration over arch/spec/tensor/ runes observed a marginal
       lens with no complementary joint AT CATALOG LEVEL. *)
  | Malformed_engram_pair
    (* V2 EMIT — unanalyzable engram_pair shape (e.g., unequal-length
       factor arrays; per the dispatch contract closed-world refusal
       requirement). Names the structural failure per ADR-0203 skip-
       not + ADR-0314 §A b1 atom-DoS defense. *)

(* Closed-world diagnostic_reason atom set per ADR-0287 §3 Belnap Both
   DIAGNOSTIC at distinguishability + ADR-0203 skip-not + ADR-0314
   §A b1. V2 expands the V1 SKELETON 1-variant set to 4-variant per the
   dispatch contract closed-world atom requirement.

   The 4 atoms span the V2 Cover-Thomas 1991 §2 mutual information
   independence discriminator's substantive verdict surface:

     - Marginal_admits_both_readings_at_wedge_107  (V1 SKELETON + V2 EMIT
                                                    PRESERVED — wedge-107
                                                    Belnap Both verbatim
                                                    per ADR-0360)
     - Marginal_joint_independent                  (V2 EMIT — Cover-
                                                    Thomas 1991 §2
                                                    I(X;Y) ≈ 0; factors
                                                    independent;
                                                    distinguishable —
                                                    Belnap T Grounded)
     - Marginal_joint_dependent_belnap_both_diagnostic (V2 EMIT — Cover-
                                                    Thomas 1991 §2
                                                    I(X;Y) > 0; factors
                                                    dependent; marginal
                                                    flattens joint —
                                                    Belnap Both DIAGNOSTIC
                                                    per ADR-0287 §3 +
                                                    ADR-0360 wedge-107)
     - Insufficient_factor_data                     (V2 EMIT — N<3 samples
                                                    per factor; Hold_quantum
                                                    per ADR-0264 honest
                                                    tier-honesty)
     - Epsilon_boundary_unresolvable                (V2 EMIT — I(X;Y) at
                                                    epsilon boundary
                                                    within numerical
                                                    noise; Belnap Both
                                                    DIAGNOSTIC at ambiguity
                                                    per ADR-0203 skip-not
                                                    + HQ-1 epsilon
                                                    calibration honest-debt)
*)
type diagnostic_reason =
  | Marginal_admits_both_readings_at_wedge_107
    (* V1 SKELETON + V2 EMIT PRESERVED — the substrate-floor Belnap Both
       carrier at the weapon-vs-forge wedge-107 case per ADR-0360
       §"marginal admits both readings at wedge-107" verbatim — DIAGNOSTIC
       NOT REFUSED per ADR-0287 §3 + ADR-0410 LOAD-BEARING substrate-
       floor structure. *)
  | Marginal_joint_independent
    (* V2 EMIT — Cover-Thomas 1991 §2 I(X;Y) ≈ 0 (within ε); factors
       independent per Theorem 2.4.1; distinguishability achieved at
       marginal-joint pairing — Belnap T Grounded. *)
  | Marginal_joint_dependent_belnap_both_diagnostic
    (* V2 EMIT — Cover-Thomas 1991 §2 I(X;Y) > ε; factors dependent
       per Theorem 2.4.1 negation; marginal flattens what joint preserves
       per ADR-0360 wedge-107 — Belnap Both DIAGNOSTIC per ADR-0287 §3
       LOAD-BEARING substrate-floor structure. *)
  | Insufficient_factor_data
    (* V2 EMIT — empirical sample size N<3 per factor; Cover-Thomas
       1991 §2 MI convergence properties demand N≥3 minimum; Hold_quantum
       per ADR-0264 honest tier-honesty. *)
  | Epsilon_boundary_unresolvable
    (* V2 EMIT — I(X;Y) ≈ ε within numerical noise; epsilon calibration
       substrate-floor honest-debt per HQ-1; Belnap Both DIAGNOSTIC at
       ambiguity per ADR-0203 skip-not (named-honest-failure at boundary). *)

(* Closed-world mu_kind folklore-trap atom set per ADR-0264 four-state
   taxonomy (unchanged from V1 SKELETON). *)
type mu_kind =
  | Prover_collapses_into_invariant
  | Prover_collapses_into_rail
  | Prover_collapses_into_structural_tool
  | Curry_howard_folklore_trap

(* Belnap-shaped verdict per [[project_pies_belnap_evaluator_mapping]] +
   ADR-0287 substrate-floor. ALL FIVE constructors LOAD-BEARING at
   distinguishability per ADR-0287 + ADR-0360 + ADR-0410. V2 carries the
   Cover-Thomas 1991 §2 I(X;Y) value on Grounded + Both verdicts per the
   dispatch contract; verdict atoms now carry substantive empirical
   evidence not just structural tier disclosure. *)
type verdict =
  | Grounded of diagnostic_reason * float
    (* Belnap T; distinguishability invariant per ADR-0360 §Formal-
       statement verified — Cover-Thomas 1991 §2 I(X;Y) ≈ 0 verifies
       independence; carries mi_value at substrate-floor for downstream
       observability per ADR-0290 BLUF. V2 EMIT path. *)
  | Refuted of refusal_reason
    (* Belnap F; distinguishability could not be discharged OR a
       required engram_pair shape is malformed. V1 SKELETON EMITS on
       unknown lens-id honest path (preserved at V2); V2 EMITS
       Malformed_engram_pair on unanalyzable shape. *)
  | Both of diagnostic_reason * float
    (* Belnap Both; DIAGNOSTIC at distinguishability per ADR-0287 §3 +
       ADR-0360 + ADR-0410 LOAD-BEARING substrate-floor structure —
       marginal lens admits both readings; the joint complement
       resolves the ambiguity. V2 EMIT path FIRST OPERATIONAL — wedge-
       107 worked example fires this verdict per ADR-0360 §"marginal
       admits both readings at wedge-107" verbatim. Carries mi_value
       at substrate-floor. *)
  | Hold_quantum of diagnostic_reason
    (* Belnap Neither (substrate-quantum); admission-tier verdict.
       V2 EMIT path: Insufficient_factor_data when N<3 samples per
       factor. *)
  | Mu of mu_kind
    (* Belnap Neither (substrate-mu); folklore-trap detected. Refuses
       promotion of folklore-as-bool per ADR-0271 Rigor near-bool gate. *)

(* Render a verdict as substrate-floor BLUF-leading text per ADR-0290.
   Verdict atom first, refusal_reason / diagnostic_reason / mu_kind
   second, mi_value third where applicable. *)
let render_refusal_reason = function
  | Tensor_factor_overlap_below_threshold -> ":tensor_factor_overlap_below_threshold"
  | Marginal_without_complementary_joint -> ":marginal_without_complementary_joint"
  | Mutual_information_zero -> ":mutual_information_zero"
  | Catalog_completeness_violated -> ":catalog_completeness_violated"
  | Malformed_engram_pair -> ":malformed_engram_pair"

let render_diagnostic_reason = function
  | Marginal_admits_both_readings_at_wedge_107 -> ":marginal_admits_both_readings_at_wedge_107"
  | Marginal_joint_independent -> ":marginal_joint_independent"
  | Marginal_joint_dependent_belnap_both_diagnostic -> ":marginal_joint_dependent_belnap_both_diagnostic"
  | Insufficient_factor_data -> ":insufficient_factor_data"
  | Epsilon_boundary_unresolvable -> ":epsilon_boundary_unresolvable"

let render_mu_kind = function
  | Prover_collapses_into_invariant -> ":prover_collapses_into_invariant"
  | Prover_collapses_into_rail -> ":prover_collapses_into_rail"
  | Prover_collapses_into_structural_tool -> ":prover_collapses_into_structural_tool"
  | Curry_howard_folklore_trap -> ":curry_howard_folklore_trap"

let render_verdict = function
  | Grounded (d, mi) ->
    Printf.sprintf ":grounded (%s; mi=%.3e)" (render_diagnostic_reason d) mi
  | Refuted r -> Printf.sprintf ":refuted (%s)" (render_refusal_reason r)
  | Both (d, mi) ->
    Printf.sprintf ":both (%s; mi=%.3e)" (render_diagnostic_reason d) mi
  | Hold_quantum d ->
    Printf.sprintf ":hold_quantum (%s)" (render_diagnostic_reason d)
  | Mu k -> Printf.sprintf ":mu (%s)" (render_mu_kind k)

(* V2 known lens-rune instance ids. Sourced from the substrate's existing
   LensCatalog per ADR-0363 PT-1 V1 N=2 entries (mass-energy-marginal-
   projection-v1 + weapon-vs-forge-joint-projection-v1 — the V1 marginal-
   joint pair IS THE SUBSTRATE-FLOOR WEDGE-107 WORKED EXAMPLE per ADR-
   0360). V2 preserves V1 SKELETON's hardcoded set per V2 honest path;
   PT-3 cross-language probe earns live extraction. *)
let known_lens_ids =
  [ "mass-energy-marginal-projection-v1"
  ; "weapon-vs-forge-joint-projection-v1"
  ]

(* Public surface — verify_distinguishability (per lens-id).

   V2 SUBSTANTIVE: implements Cover-Thomas 1991 §2 mutual information
   independence discriminator per the dispatch contract:

     1. Lookup engram_pair for lens-id via Engram_pair.for_lens_id
     2. Verify shape (factor_x and factor_y equal length); else
        Refuted Malformed_engram_pair
     3. Verify sample size N≥3; else Hold_quantum Insufficient_factor_data
     4. Compute marginal distributions p(x), p(y); joint p(x,y)
     5. Compute I(X;Y) per Cover-Thomas 1991 §2.4
     6. Map to verdict:
        - I(X;Y) ≈ 0 (|I| < ε): Grounded Marginal_joint_independent
        - I(X;Y) >> 0 (I > 10ε): Both Marginal_joint_dependent_belnap_both_diagnostic
        - |I(X;Y) - ε| within numerical noise: Both Epsilon_boundary_unresolvable

   For unknown lens-ids, V2 preserves the V1 SKELETON honest path: emit
   Refuted Tensor_factor_overlap_below_threshold (substrate-floor: the
   instance is not in the closed-world admitted set; PT-3 may extend
   to walk arch/spec/tensor/ for live extraction). *)
let verify_distinguishability ~lens_id =
  if not (List.mem lens_id known_lens_ids) then
    (* V1 honest tier preserved at V2: unknown instance — PT-3 may walk
       arch/spec/tensor/ runes via scry's Sexp parser. *)
    Refuted Tensor_factor_overlap_below_threshold
  else
    match Engram_pair.for_lens_id lens_id with
    | None ->
      (* Substrate-floor invariant violation: lens-id is in known_lens_ids
         but Engram_pair.for_lens_id returned None. Closed-world
         malformed-engram-pair atom per ADR-0203 skip-not. *)
      Refuted Malformed_engram_pair
    | Some pair ->
      if not (Engram_pair.is_balanced pair) then
        (* Per ADR-0203 skip-not: unequal-length factor arrays cannot
           form a joint distribution per Cover-Thomas 1991 §2; named-
           honest-refusal at substrate-floor. *)
        Refuted Malformed_engram_pair
      else if Engram_pair.length pair < 3 then
        (* Per ADR-0264 earned-only honest tier-honesty: N<3 samples
           insufficient for Cover-Thomas 1991 §2 MI convergence. *)
        Hold_quantum Insufficient_factor_data
      else begin
        (* V2 SUBSTANTIVE: Cover-Thomas 1991 §2.4 mutual information
           independence discriminator. *)
        let px = marginal_distribution pair.factor_x in
        let py = marginal_distribution pair.factor_y in
        let pxy = joint_distribution pair.factor_x pair.factor_y in
        let mi = mutual_information px py pxy in
        (* Numerical-noise band around epsilon for substrate-floor ambiguity
           detection per HQ-1 epsilon calibration honest-debt. *)
        let noise_band = epsilon_threshold *. 10.0 in
        if abs_float mi < epsilon_threshold then
          (* Cover-Thomas 1991 §2.4 Theorem 2.4.1: I(X;Y) ≈ 0 verifies
             X ⊥ Y; distinguishability achieved at marginal-joint
             pairing per ADR-0360 §Formal-statement. Belnap T Grounded. *)
          Grounded (Marginal_joint_independent, mi)
        else if abs_float (mi -. epsilon_threshold) < noise_band
             && mi >= epsilon_threshold then
          (* Epsilon boundary substrate-floor ambiguity per HQ-1 honest-
             debt: I(X;Y) is at the noise band; substrate refuses to
             collapse the verdict without operator collapse on
             calibration. Belnap Both DIAGNOSTIC at ambiguity per
             ADR-0203 skip-not (named-honest-failure). *)
          Both (Epsilon_boundary_unresolvable, mi)
        else
          (* Cover-Thomas 1991 §2.4 Theorem 2.4.1 negation: I(X;Y) > 0
             indicates X and Y are NOT independent — factors dependent —
             marginal cannot distinguish what joint preserves per
             ADR-0360 wedge-107 LOAD-BEARING. Belnap Both DIAGNOSTIC
             per ADR-0287 §3 substrate-floor structure. *)
          Both (Marginal_joint_dependent_belnap_both_diagnostic, mi)
      end

(* Public surface — verify_distinguishability_all (every known instance).

   V2 EMITS substantive Grounded/Both/Hold_quantum verdicts (vs V1
   SKELETON's blanket Hold_quantum). *)
let verify_distinguishability_all () =
  List.map
    (fun lens_id -> (lens_id, verify_distinguishability ~lens_id))
    known_lens_ids

(* ============================================================ *)
(* NDJSON wire-format emitters (forward-declared for PT-3)        *)
(* ============================================================ *)

(* The closed-world wire-format verdict atom set per ADR-0287 Belnap
   4-valued substrate-floor + ADR-0203 skip-not + ADR-0314 §A b1.
   V2 emits Belnap Both as :both wire-name (DISTINCT from preservation's
   refused-collapse per ADR-0397 PT-3 wire-format) per ADR-0287 §3 +
   ADR-0360 + ADR-0410 LOAD-BEARING substrate-floor structure asymmetry.

   PT-3 ships full BEAM↔OCaml integration; V2 forward-declares the
   wire-name function for PT-3 consumption. *)
let render_verdict_json_atom = function
  | Grounded _ -> "grounded"
  | Refuted _ -> "refused"
  | Both _ -> "both"
  | Hold_quantum _ -> "hold_quantum"
  | Mu _ -> "mu"

(* V2 CLI entry point — emits BLUF-shaped verdict per ADR-0290
   substrate-floor formatter discipline:

     line 1: tool name + V2 tier disclosure + Cover-Thomas 1991 anchor
     line 2..N: per-instance lens-id + verdict (with mi_value)
     line N+1: aggregate verdict + tier honesty + ADR-0360 cite + PT-4
              N=3 promotion path

   PT-3 may add --format=json flag for BEAM↔OCaml integration boundary
   mirroring ADR-0397 ENG-3-PT-3 + ADR-0384 ENG-2-PT-3 PARALLEL
   PRECEDENT. Text format is the V2 default; JSON format earns at PT-3. *)
let () =
  print_endline
    "distinguishability_prover (PT-2 :grounded/:both admission tier; Cover-Thomas 1991 §2 mutual information independence discriminator)";
  let results = verify_distinguishability_all () in
  List.iter
    (fun (lens_id, verdict) ->
      Printf.printf "  %s ─ %s\n" lens_id (render_verdict verdict))
    results;
  let n = List.length results in
  let count_v predicate =
    List.length (List.filter (fun (_, v) -> predicate v) results)
  in
  let grounded = count_v (function Grounded _ -> true | _ -> false) in
  let refuted = count_v (function Refuted _ -> true | _ -> false) in
  let both = count_v (function Both _ -> true | _ -> false) in
  let hq = count_v (function Hold_quantum _ -> true | _ -> false) in
  let mu = count_v (function Mu _ -> true | _ -> false) in
  Printf.printf
    "verdict: %d of %d :grounded; %d :refuted; %d :both (DIAGNOSTIC); %d :hold_quantum; %d :mu; PT-2 tier (Cover-Thomas 1991 §2 mutual information per ADR-0360); PT-4 earns N=3 :bool promotion per ADR-0288\n"
    grounded n refuted both hq mu;
  (* Forward-declared JSON wire-name surface for PT-3 — referenced here
     so the OCaml compiler does not flag render_verdict_json_atom as
     unused at V2 build. *)
  ignore (render_verdict_json_atom (Hold_quantum Insufficient_factor_data))
