//! Rust codegen — emits an FSM state enum and an evidence-driven transition
//! operation. Authored signals are outputs; pre/postconditions, rungs, lineage,
//! typed refusal and content-free observation remain on the public path.
//!
//! AST-to-AST (ADR-0182): the rune IR (`shared::ir::Actor`) is lowered to a Rust
//! AST with `quote!`, *parsed back with `syn`* to prove it is real Rust, and
//! formatted by `prettyplease` — correct by construction, not string templating.
//! Only the header comment is prepended as text (comments aren't AST nodes).

use proc_macro2::TokenStream;
use quote::{format_ident, quote};
use sha2::{Digest, Sha256};
use shared::case::to_upper_camel;
use shared::ir::Actor;
use std::collections::{BTreeMap, BTreeSet};

#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Lineage {
    pub source_sha256: String,
    pub actor_profile_source_sha256: String,
    pub typed_ir_sha256: String,
    pub smith_sha256: String,
    pub target: String,
    pub format_version: u32,
}

impl Lineage {
    pub fn bound(source: &[u8], typed_ir: &[u8], smith: &[u8]) -> Self {
        Self {
            source_sha256: sha256(source),
            actor_profile_source_sha256: sha256(source),
            typed_ir_sha256: sha256(typed_ir),
            smith_sha256: sha256(smith),
            target: "rust".into(),
            format_version: 1,
        }
    }

    pub fn bound_with_profile_source(
        canonical_source: &[u8],
        exact_source: &[u8],
        typed_ir: &[u8],
        smith: &[u8],
    ) -> Self {
        Self {
            source_sha256: sha256(canonical_source),
            actor_profile_source_sha256: sha256(exact_source),
            typed_ir_sha256: sha256(typed_ir),
            smith_sha256: sha256(smith),
            target: "rust".into(),
            format_version: 1,
        }
    }

    fn unbound() -> Self {
        Self {
            source_sha256: "unbound".into(),
            actor_profile_source_sha256: "unbound".into(),
            typed_ir_sha256: "unbound".into(),
            smith_sha256: "unbound".into(),
            target: "rust".into(),
            format_version: 1,
        }
    }
}

fn sha256(bytes: &[u8]) -> String {
    format!("sha256:{:x}", Sha256::digest(bytes))
}

fn obligation_digest(parts: &[&str]) -> String {
    let mut hasher = Sha256::new();
    for part in parts {
        hasher.update((part.len() as u64).to_be_bytes());
        hasher.update(part.as_bytes());
    }
    format!("sha256:{:x}", hasher.finalize())
}

pub fn render(actor: &Actor) -> String {
    render_with_lineage(actor, &Lineage::unbound())
}

pub fn render_with_lineage(actor: &Actor, lineage: &Lineage) -> String {
    let type_prefix = to_upper_camel(&actor.name);
    let state_ty = format_ident!("{}State", type_prefix);
    let signal_ty = format_ident!("{}Signal", type_prefix);
    let rung_ty = format_ident!("{}Rung", type_prefix);
    let obligation_kind_ty = format_ident!("{}ObligationKind", type_prefix);
    let obligation_ty = format_ident!("{}Obligation", type_prefix);
    let invocation_ty = format_ident!("{}Invocation", type_prefix);
    let invocation_verdict_ty = format_ident!("{}InvocationVerdict", type_prefix);
    let candidate_ty = format_ident!("{}Candidate", type_prefix);
    let evaluator_ty = format_ident!("{}Evaluator", type_prefix);
    let chooser_ty = format_ident!("{}Chooser", type_prefix);
    let observer_ty = format_ident!("{}Observer", type_prefix);
    let observation_ty = format_ident!("{}Observation", type_prefix);
    let observation_outcome_ty = format_ident!("{}ObservationOutcome", type_prefix);
    let refusal_ty = format_ident!("{}Refusal", type_prefix);
    let advanced_ty = format_ident!("{}Advanced", type_prefix);
    let lineage_ty = format_ident!("{}Lineage", type_prefix);
    let lineage_const = format_ident!("{}_LINEAGE", type_prefix.to_uppercase());

    let state_variants: Vec<_> = actor
        .states
        .iter()
        .map(|s| format_ident!("{}", to_upper_camel(s)))
        .collect();
    let state_ir_arms: Vec<_> = actor
        .states
        .iter()
        .map(|state| {
            let variant = format_ident!("{}", to_upper_camel(state));
            quote! { Self::#variant => #state }
        })
        .collect();
    let state_from_ir_arms: Vec<_> = actor
        .states
        .iter()
        .map(|state| {
            let variant = format_ident!("{}", to_upper_camel(state));
            quote! { #state => Some(Self::#variant) }
        })
        .collect();

    let signal_set: BTreeSet<&str> = actor.transitions.iter().map(|t| t.event.as_str()).collect();
    let signal_variants: Vec<_> = signal_set
        .iter()
        .map(|e| format_ident!("{}", to_upper_camel(e)))
        .collect();
    let signal_ir_arms: Vec<_> = signal_set
        .iter()
        .map(|signal| {
            let variant = format_ident!("{}", to_upper_camel(signal));
            quote! { Self::#variant => #signal }
        })
        .collect();

    let initial = format_ident!("{}", to_upper_camel(&actor.initial));
    let machine = actor.name.as_str();

    let source_sha256 = lineage.source_sha256.as_str();
    let actor_profile_source_sha256 = lineage.actor_profile_source_sha256.as_str();
    let typed_ir_sha256 = lineage.typed_ir_sha256.as_str();
    let smith_sha256 = lineage.smith_sha256.as_str();
    let lineage_target = lineage.target.as_str();
    let format_version = lineage.format_version;

    let rung_by_state: BTreeMap<&str, &str> = actor
        .rungs
        .iter()
        .map(|(state, rung)| (state.as_str(), rung.as_str()))
        .collect();
    let postconditions_by_state: BTreeMap<&str, &[String]> = actor
        .postconditions
        .iter()
        .map(|(state, outcomes)| (state.as_str(), outcomes.as_slice()))
        .collect();

    let mut transitions_by_state: BTreeMap<&str, Vec<(usize, &shared::ir::Transition)>> =
        BTreeMap::new();
    for (index, transition) in actor.transitions.iter().enumerate() {
        transitions_by_state
            .entry(transition.from_state.as_str())
            .or_default()
            .push((index, transition));
    }

    let advance_arms: Vec<TokenStream> = actor
        .states
        .iter()
        .filter_map(|state| {
            let outgoing = transitions_by_state.get(state.as_str())?;
            let state_variant = format_ident!("{}", to_upper_camel(state));
            let rung_variant = match rung_by_state.get(state.as_str()).copied() {
                Some("compelled") => format_ident!("Compelled"),
                Some("choose") => format_ident!("Choose"),
                Some(other) => panic!("smith: unclassified Actor rung value: {other}"),
                None => panic!("smith: unclassified Actor missing explicit rung for {state}"),
            };

            let eligibility: Vec<TokenStream> = outgoing
                .iter()
                .map(|(index, transition)| {
                    let index = *index;
                    let ordinal = u32::try_from(index)
                        .expect("smith: Actor transition ordinal exceeds profile u32");
                    let to_variant = format_ident!("{}", to_upper_camel(&transition.to_state));
                    let signal_variant = format_ident!("{}", to_upper_camel(&transition.event));
                    let from_exact = transition.from_state.as_str();
                    let to_exact = transition.to_state.as_str();
                    let signal_exact = transition.event.as_str();
                    let precondition_check = if let Some(precondition) = transition.precondition.as_deref() {
                        let digest = obligation_digest(&[
                            machine,
                            &transition.from_state,
                            &transition.to_state,
                            &transition.event,
                            "precondition",
                            precondition,
                        ]);
                        quote! {
                            {
                                let obligation = #obligation_ty {
                                    machine: #machine,
                                    from: #from_exact,
                                    to: #to_exact,
                                    signal: #signal_exact,
                                    kind: #obligation_kind_ty::Precondition,
                                    digest: #digest,
                                    expression: #precondition,
                                };
                                *evaluated_obligations = evaluated_obligations.saturating_add(1);
                                if !evaluator.evaluate(&obligation) {
                                    eligible_transition = false;
                                    if first_refusal.is_none() {
                                        first_refusal = Some(#refusal_ty::PreconditionDenied {
                                            obligation_digest: #digest,
                                        });
                                    }
                                }
                            }
                        }
                    } else {
                        quote! {}
                    };
                    let invocation_check = if let Some(child) = transition.invoke.as_deref() {
                        let digest = obligation_digest(&[
                            machine,
                            &transition.from_state,
                            &transition.to_state,
                            &transition.event,
                            "invoke",
                            child,
                        ]);
                        quote! {
                            if eligible_transition {
                                let invocation = #invocation_ty {
                                    machine: #machine,
                                    from: #from_exact,
                                    to: #to_exact,
                                    signal: #signal_exact,
                                    child: #child,
                                    digest: #digest,
                                };
                                *child_lookups = child_lookups.saturating_add(1);
                                match evaluator.settle_invocation(&invocation) {
                                    #invocation_verdict_ty::Succeeded => {}
                                    #invocation_verdict_ty::Refused => {
                                        eligible_transition = false;
                                        if first_refusal.is_none() {
                                            first_refusal = Some(#refusal_ty::InvokedMachineRefused {
                                                invocation_digest: #digest,
                                            });
                                        }
                                    }
                                    #invocation_verdict_ty::Unknown => {
                                        eligible_transition = false;
                                        if first_refusal.is_none() {
                                            first_refusal = Some(#refusal_ty::InvokedMachineUnknown {
                                                invocation_digest: #digest,
                                            });
                                        }
                                    }
                                }
                            }
                        }
                    } else {
                        quote! {}
                    };
                    quote! {
                        {
                            *inspected_edges = inspected_edges.saturating_add(1);
                            let mut eligible_transition = true;
                            #precondition_check
                            #invocation_check
                            if eligible_transition {
                                eligible.push(#candidate_ty {
                                    edge: #index,
                                    authored_edge_ordinal: #ordinal,
                                    from_state: #from_exact,
                                    to_state: #to_exact,
                                    emitted_signal: #signal_exact,
                                    state: Self::#to_variant,
                                    signal: #signal_ty::#signal_variant,
                                });
                            }
                        }
                    }
                })
                .collect();

            let selected_arms: Vec<TokenStream> = outgoing
                .iter()
                .map(|(index, transition)| {
                    let index = *index;
                    let to_variant = format_ident!("{}", to_upper_camel(&transition.to_state));
                    let signal_variant = format_ident!("{}", to_upper_camel(&transition.event));
                    let from_exact = transition.from_state.as_str();
                    let to_exact = transition.to_state.as_str();
                    let signal_exact = transition.event.as_str();
                    let postcondition_checks: Vec<TokenStream> = postconditions_by_state
                        .get(transition.to_state.as_str())
                        .copied()
                        .unwrap_or(&[])
                        .iter()
                        .map(|postcondition| {
                            let digest = obligation_digest(&[
                                machine,
                                &transition.from_state,
                                &transition.to_state,
                                &transition.event,
                                "postcondition",
                                postcondition,
                            ]);
                            quote! {
                                {
                                    let obligation = #obligation_ty {
                                        machine: #machine,
                                        from: #from_exact,
                                        to: #to_exact,
                                        signal: #signal_exact,
                                        kind: #obligation_kind_ty::Postcondition,
                                        digest: #digest,
                                        expression: #postcondition,
                                    };
                                    *evaluated_obligations = evaluated_obligations.saturating_add(1);
                                    if !evaluator.evaluate(&obligation) {
                                        return Err(#refusal_ty::PostconditionDenied {
                                            obligation_digest: #digest,
                                        });
                                    }
                                }
                            }
                        })
                        .collect();
                    quote! {
                        #index => {
                            #(#postcondition_checks)*
                            Ok(#advanced_ty {
                                state: Self::#to_variant,
                                signal: #signal_ty::#signal_variant,
                                lineage: &#lineage_const,
                            })
                        }
                    }
                })
                .collect();

            Some(quote! {
                Self::#state_variant => {
                    let rung = #rung_ty::#rung_variant;
                    let mut eligible: Vec<#candidate_ty> = Vec::new();
                    let mut first_refusal: Option<#refusal_ty> = None;
                    #(#eligibility)*
                    *eligible_transitions = eligible.len();
                    *candidate_capacity = eligible.capacity();

                    if eligible.is_empty() {
                        return Err(first_refusal.unwrap_or(#refusal_ty::NoEligibleTransition));
                    }

                    let selected = if eligible.len() == 1 {
                        0
                    } else {
                        match rung {
                            #rung_ty::Compelled => {
                                return Err(#refusal_ty::CompelledCardinality {
                                    eligible: eligible.len(),
                                });
                            }
                            #rung_ty::Choose => {
                                *chooser_calls = chooser_calls.saturating_add(1);
                                match chooser.choose(self, &eligible) {
                                    Some(index) if index < eligible.len() => index,
                                    Some(index) => {
                                        return Err(#refusal_ty::ChoiceOutOfRange {
                                            selected: index,
                                            eligible: eligible.len(),
                                        });
                                    }
                                    None => return Err(#refusal_ty::ChoiceDeclined),
                                }
                            }
                        }
                    };

                    match eligible[selected].edge {
                        #(#selected_arms,)*
                        _ => Err(#refusal_ty::InvalidGeneratedEdge),
                    }
                }
            })
        })
        .collect();

    let tokens = quote! {
        #[derive(Clone, Copy, Debug, PartialEq, Eq, Hash)]
        pub enum #state_ty {
            #(#state_variants,)*
        }

        #[derive(Clone, Copy, Debug, PartialEq, Eq, Hash)]
        pub enum #signal_ty {
            #(#signal_variants,)*
        }

        impl #signal_ty {
            pub const fn as_ir_str(self) -> &'static str {
                match self {
                    #(#signal_ir_arms,)*
                }
            }
        }

        #[derive(Clone, Copy, Debug, PartialEq, Eq, Hash)]
        pub enum #rung_ty {
            Compelled,
            Choose,
        }

        #[derive(Clone, Copy, Debug, PartialEq, Eq, Hash)]
        pub enum #obligation_kind_ty {
            Precondition,
            Postcondition,
        }

        #[derive(Clone, Copy, Debug, PartialEq, Eq)]
        pub struct #obligation_ty {
            pub machine: &'static str,
            pub from: &'static str,
            pub to: &'static str,
            pub signal: &'static str,
            pub kind: #obligation_kind_ty,
            pub digest: &'static str,
            pub expression: &'static str,
        }

        #[derive(Clone, Copy, Debug, PartialEq, Eq)]
        pub struct #invocation_ty {
            pub machine: &'static str,
            pub from: &'static str,
            pub to: &'static str,
            pub signal: &'static str,
            pub child: &'static str,
            pub digest: &'static str,
        }

        #[derive(Clone, Copy, Debug, PartialEq, Eq)]
        pub enum #invocation_verdict_ty {
            Succeeded,
            Refused,
            Unknown,
        }

        #[derive(Clone, Copy, Debug, PartialEq, Eq)]
        pub struct #candidate_ty {
            edge: usize,
            pub authored_edge_ordinal: u32,
            pub from_state: &'static str,
            pub to_state: &'static str,
            pub emitted_signal: &'static str,
            pub state: #state_ty,
            pub signal: #signal_ty,
        }

        pub trait #evaluator_ty {
            fn evaluate(&mut self, obligation: &#obligation_ty) -> bool;

            fn settle_invocation(
                &mut self,
                _invocation: &#invocation_ty,
            ) -> #invocation_verdict_ty {
                #invocation_verdict_ty::Unknown
            }
        }

        pub trait #chooser_ty {
            fn choose(
                &mut self,
                state: #state_ty,
                eligible: &[#candidate_ty],
            ) -> Option<usize>;
        }

        pub trait #observer_ty {
            fn observe(&mut self, observation: &#observation_ty);
        }

        #[derive(Clone, Copy, Debug, PartialEq, Eq)]
        pub struct #lineage_ty {
            pub source_sha256: &'static str,
            pub actor_profile_source_sha256: &'static str,
            pub typed_ir_sha256: &'static str,
            pub smith_sha256: &'static str,
            pub target: &'static str,
            pub format_version: u32,
        }

        pub const #lineage_const: #lineage_ty = #lineage_ty {
            source_sha256: #source_sha256,
            actor_profile_source_sha256: #actor_profile_source_sha256,
            typed_ir_sha256: #typed_ir_sha256,
            smith_sha256: #smith_sha256,
            target: #lineage_target,
            format_version: #format_version,
        };

        #[derive(Clone, Copy, Debug, PartialEq, Eq)]
        pub enum #refusal_ty {
            NoEligibleTransition,
            PreconditionDenied { obligation_digest: &'static str },
            InvokedMachineRefused { invocation_digest: &'static str },
            InvokedMachineUnknown { invocation_digest: &'static str },
            PostconditionDenied { obligation_digest: &'static str },
            CompelledCardinality { eligible: usize },
            ChoiceDeclined,
            ChoiceOutOfRange { selected: usize, eligible: usize },
            InvalidGeneratedEdge,
        }

        #[derive(Clone, Copy, Debug, PartialEq, Eq)]
        pub enum #observation_outcome_ty {
            Advanced,
            NoEligibleTransition,
            PreconditionDenied,
            InvokedMachineRefused,
            InvokedMachineUnknown,
            PostconditionDenied,
            CompelledCardinality,
            ChoiceDeclined,
            ChoiceOutOfRange,
            InvalidGeneratedEdge,
        }

        #[derive(Clone, Copy, Debug, PartialEq, Eq)]
        pub struct #observation_ty {
            pub lineage: &'static #lineage_ty,
            pub outcome: #observation_outcome_ty,
            pub obligation_digest: Option<&'static str>,
            pub duration_nanos: u64,
            pub inspected_edges: usize,
            pub evaluated_obligations: usize,
            pub child_lookups: usize,
            pub eligible_transitions: usize,
            pub chooser_calls: usize,
            pub candidate_capacity: usize,
            pub resource_error: bool,
            pub saturation: bool,
        }

        #[derive(Clone, Copy, Debug, PartialEq, Eq)]
        pub struct #advanced_ty {
            pub state: #state_ty,
            pub signal: #signal_ty,
            pub lineage: &'static #lineage_ty,
        }

        impl #state_ty {
            pub const INITIAL: Self = Self::#initial;

            pub const fn as_ir_str(self) -> &'static str {
                match self {
                    #(#state_ir_arms,)*
                }
            }

            pub fn from_ir_str(value: &str) -> Option<Self> {
                match value {
                    #(#state_from_ir_arms,)*
                    _ => None,
                }
            }

            pub fn advance<E, C, O>(
                self,
                evaluator: &mut E,
                chooser: &mut C,
                observer: &mut O,
            ) -> Result<#advanced_ty, #refusal_ty>
            where
                E: #evaluator_ty,
                C: #chooser_ty,
                O: #observer_ty,
            {
                let started = std::time::Instant::now();
                let mut inspected_edges = 0usize;
                let mut evaluated_obligations = 0usize;
                let mut child_lookups = 0usize;
                let mut eligible_transitions = 0usize;
                let mut chooser_calls = 0usize;
                let mut candidate_capacity = 0usize;
                let result = self.advance_inner(
                    evaluator,
                    chooser,
                    &mut inspected_edges,
                    &mut evaluated_obligations,
                    &mut child_lookups,
                    &mut eligible_transitions,
                    &mut chooser_calls,
                    &mut candidate_capacity,
                );
                let (outcome, obligation_digest) = match result {
                    Ok(_) => (#observation_outcome_ty::Advanced, None),
                    Err(#refusal_ty::NoEligibleTransition) =>
                        (#observation_outcome_ty::NoEligibleTransition, None),
                    Err(#refusal_ty::PreconditionDenied { obligation_digest }) =>
                        (#observation_outcome_ty::PreconditionDenied, Some(obligation_digest)),
                    Err(#refusal_ty::InvokedMachineRefused { invocation_digest }) =>
                        (#observation_outcome_ty::InvokedMachineRefused, Some(invocation_digest)),
                    Err(#refusal_ty::InvokedMachineUnknown { invocation_digest }) =>
                        (#observation_outcome_ty::InvokedMachineUnknown, Some(invocation_digest)),
                    Err(#refusal_ty::PostconditionDenied { obligation_digest }) =>
                        (#observation_outcome_ty::PostconditionDenied, Some(obligation_digest)),
                    Err(#refusal_ty::CompelledCardinality { .. }) =>
                        (#observation_outcome_ty::CompelledCardinality, None),
                    Err(#refusal_ty::ChoiceDeclined) =>
                        (#observation_outcome_ty::ChoiceDeclined, None),
                    Err(#refusal_ty::ChoiceOutOfRange { .. }) =>
                        (#observation_outcome_ty::ChoiceOutOfRange, None),
                    Err(#refusal_ty::InvalidGeneratedEdge) =>
                        (#observation_outcome_ty::InvalidGeneratedEdge, None),
                };
                let observation = #observation_ty {
                    lineage: &#lineage_const,
                    outcome,
                    obligation_digest,
                    duration_nanos: u64::try_from(started.elapsed().as_nanos()).unwrap_or(u64::MAX),
                    inspected_edges,
                    evaluated_obligations,
                    child_lookups,
                    eligible_transitions,
                    chooser_calls,
                    candidate_capacity,
                    resource_error: false,
                    saturation: false,
                };
                let _ = std::panic::catch_unwind(std::panic::AssertUnwindSafe(|| {
                    observer.observe(&observation);
                }));
                result
            }

            fn advance_inner<E, C>(
                self,
                evaluator: &mut E,
                chooser: &mut C,
                inspected_edges: &mut usize,
                evaluated_obligations: &mut usize,
                child_lookups: &mut usize,
                eligible_transitions: &mut usize,
                chooser_calls: &mut usize,
                candidate_capacity: &mut usize,
            ) -> Result<#advanced_ty, #refusal_ty>
            where
                E: #evaluator_ty,
                C: #chooser_ty,
            {
                let _ = (
                    &*inspected_edges,
                    &*evaluated_obligations,
                    &*child_lookups,
                    &*eligible_transitions,
                    &*chooser_calls,
                    &*candidate_capacity,
                );
                match self {
                    #(#advance_arms,)*
                    _ => Err(#refusal_ty::NoEligibleTransition),
                }
            }
        }

        /// Canonical Actor Execution Profile v1 adapter.  It is additive: the
        /// raw evaluator, chooser, and observer traits above remain unchanged.
        /// Consumers enable the `actor-profile-v1` feature and provide Rune's
        /// `shared` crate to obtain the RAET -> controller -> RAER entrypoint.
        #[cfg(feature = "actor-profile-v1")]
        pub mod actor_profile_v1 {
            use super::*;
            use shared::actor_profile as profile;
            use std::cell::RefCell;
            use std::rc::Rc;

            #[derive(Debug)]
            struct Core {
                replay: Option<profile::TranscriptReplay>,
                source: profile::Digest32,
                typed_ir: profile::Digest32,
            }

            struct Evaluator {
                core: Rc<RefCell<Core>>,
            }

            impl #evaluator_ty for Evaluator {
                fn evaluate(&mut self, obligation: &#obligation_ty) -> bool {
                    let kind = match obligation.kind {
                        #obligation_kind_ty::Precondition => profile::ObligationKind::Precondition,
                        #obligation_kind_ty::Postcondition => profile::ObligationKind::Postcondition,
                    };
                    let descriptor = profile::ObligationDescriptor {
                        machine: obligation.machine.into(),
                        from: obligation.from.into(),
                        to: obligation.to.into(),
                        signal: obligation.signal.into(),
                        kind,
                        expression: obligation.expression.into(),
                        digest: profile::obligation_digest(
                            obligation.machine,
                            obligation.from,
                            obligation.to,
                            obligation.signal,
                            kind,
                            obligation.expression,
                        ),
                    };
                    self.core
                        .borrow_mut()
                        .replay
                        .as_mut()
                        .expect("qualified runner retains replay during controller call")
                        .evaluate(&descriptor)
                }

                fn settle_invocation(
                    &mut self,
                    invocation: &#invocation_ty,
                ) -> #invocation_verdict_ty {
                    let descriptor = profile::InvocationDescriptor {
                        machine: invocation.machine.into(),
                        from: invocation.from.into(),
                        to: invocation.to.into(),
                        signal: invocation.signal.into(),
                        child: invocation.child.into(),
                        digest: profile::invocation_digest(
                            invocation.machine,
                            invocation.from,
                            invocation.to,
                            invocation.signal,
                            invocation.child,
                        ),
                    };
                    match self
                        .core
                        .borrow_mut()
                        .replay
                        .as_mut()
                        .expect("qualified runner retains replay during controller call")
                        .settle_invocation(&descriptor)
                    {
                        profile::InvocationVerdict::Succeeded => #invocation_verdict_ty::Succeeded,
                        profile::InvocationVerdict::Refused => #invocation_verdict_ty::Refused,
                        profile::InvocationVerdict::Unknown => #invocation_verdict_ty::Unknown,
                    }
                }
            }

            struct Chooser {
                core: Rc<RefCell<Core>>,
            }

            impl #chooser_ty for Chooser {
                fn choose(
                    &mut self,
                    state: #state_ty,
                    eligible: &[#candidate_ty],
                ) -> Option<usize> {
                    let core = self.core.borrow();
                    let candidates: Vec<profile::Candidate> = eligible
                        .iter()
                        .map(|candidate| {
                            let digest = profile::candidate_digest(
                                &profile::classifier_identity(),
                                &core.source,
                                &core.typed_ir,
                                candidate.authored_edge_ordinal,
                                candidate.from_state,
                                candidate.to_state,
                                candidate.emitted_signal,
                            );
                            profile::Candidate {
                                authored_edge_ordinal: candidate.authored_edge_ordinal,
                                from_state: candidate.from_state.into(),
                                to_state: candidate.to_state.into(),
                                emitted_signal: candidate.emitted_signal.into(),
                                digest,
                            }
                        })
                        .collect();
                    drop(core);
                    self.core
                        .borrow_mut()
                        .replay
                        .as_mut()
                        .expect("qualified runner retains replay during controller call")
                        .choose(state.as_ir_str(), &candidates)
                }
            }

            #[derive(Default)]
            struct Observer {
                buffered: Option<#observation_ty>,
            }

            impl #observer_ty for Observer {
                fn observe(&mut self, observation: &#observation_ty) {
                    self.buffered = Some(*observation);
                }
            }

            fn malformed_generated_result() -> profile::SemanticOutcome {
                profile::SemanticOutcome::MachineRefused(
                    profile::MachineRefusal::InvalidGeneratedEdge,
                )
            }

            fn semantic_outcome(
                raw: Result<#advanced_ty, #refusal_ty>,
            ) -> Result<profile::SemanticOutcome, profile::TranscriptFault> {
                let outcome = match raw {
                    Ok(advanced) => profile::SemanticOutcome::Advanced {
                        final_state: advanced.state.as_ir_str().into(),
                        emitted_signal: advanced.signal.as_ir_str().into(),
                    },
                    Err(#refusal_ty::NoEligibleTransition) =>
                        profile::SemanticOutcome::MachineRefused(
                            profile::MachineRefusal::NoEligibleTransition,
                        ),
                    Err(#refusal_ty::PreconditionDenied { obligation_digest }) =>
                        profile::parse_prefixed_digest(obligation_digest)
                            .map(profile::MachineRefusal::PreconditionDenied)
                            .map(profile::SemanticOutcome::MachineRefused)
                            .unwrap_or_else(malformed_generated_result),
                    Err(#refusal_ty::InvokedMachineRefused { invocation_digest }) =>
                        profile::parse_prefixed_digest(invocation_digest)
                            .map(profile::MachineRefusal::InvokedMachineRefused)
                            .map(profile::SemanticOutcome::MachineRefused)
                            .unwrap_or_else(malformed_generated_result),
                    Err(#refusal_ty::InvokedMachineUnknown { invocation_digest }) =>
                        profile::parse_prefixed_digest(invocation_digest)
                            .map(profile::MachineRefusal::InvokedMachineUnknown)
                            .map(profile::SemanticOutcome::MachineRefused)
                            .unwrap_or_else(malformed_generated_result),
                    Err(#refusal_ty::PostconditionDenied { obligation_digest }) =>
                        profile::parse_prefixed_digest(obligation_digest)
                            .map(profile::MachineRefusal::PostconditionDenied)
                            .map(profile::SemanticOutcome::MachineRefused)
                            .unwrap_or_else(malformed_generated_result),
                    Err(#refusal_ty::CompelledCardinality { eligible }) =>
                        profile::SemanticOutcome::MachineRefused(
                            profile::MachineRefusal::CompelledCardinality(
                                u64::try_from(eligible).map_err(|_| {
                                    profile::TranscriptFault::unavailable(
                                        profile::TranscriptFaultTag::CounterOverflow,
                                    )
                                })?,
                            ),
                        ),
                    Err(#refusal_ty::ChoiceDeclined) =>
                        profile::SemanticOutcome::MachineRefused(
                            profile::MachineRefusal::ChoiceDeclined,
                        ),
                    Err(#refusal_ty::ChoiceOutOfRange { selected, eligible }) =>
                        profile::SemanticOutcome::MachineRefused(
                            profile::MachineRefusal::ChoiceOutOfRange {
                                selected: u64::try_from(selected).map_err(|_| {
                                    profile::TranscriptFault::unavailable(
                                        profile::TranscriptFaultTag::CounterOverflow,
                                    )
                                })?,
                                eligible: u64::try_from(eligible).map_err(|_| {
                                    profile::TranscriptFault::unavailable(
                                        profile::TranscriptFaultTag::CounterOverflow,
                                    )
                                })?,
                            },
                        ),
                    Err(#refusal_ty::InvalidGeneratedEdge) => malformed_generated_result(),
                };
                Ok(outcome)
            }

            /// Run one exact RAET attempt and emit canonical RAER bytes.
            /// Request/lineage binding failures return before RAER construction.
            pub fn encode_transcript_fault(
                state: #state_ty,
                transcript_digest: profile::Digest32,
                fault: profile::TranscriptFault,
            ) -> Result<Vec<u8>, profile::TranscriptFault> {
                let source = profile::parse_prefixed_digest(
                    #lineage_const.actor_profile_source_sha256,
                )
                .ok_or_else(|| profile::TranscriptFault::unavailable(
                    profile::TranscriptFaultTag::LineageMismatch,
                ))?;
                let typed_ir = profile::parse_prefixed_digest(#lineage_const.typed_ir_sha256)
                    .ok_or_else(|| profile::TranscriptFault::unavailable(
                        profile::TranscriptFaultTag::LineageMismatch,
                    ))?;
                profile::encode_result(&profile::ResultRecord {
                    classifier_identity: profile::classifier_identity(),
                    source_sha256: source,
                    typed_ir_sha256: typed_ir,
                    transcript_digest,
                    initial_state: state.as_ir_str().into(),
                    counters: profile::Counters::default(),
                    outcome: profile::SemanticOutcome::TranscriptRefused(fault),
                })
            }

            pub fn encode_unbound_transcript_fault(
                transcript_digest: profile::Digest32,
                fault: profile::TranscriptFault,
            ) -> Result<Vec<u8>, profile::TranscriptFault> {
                encode_transcript_fault(#state_ty::INITIAL, transcript_digest, fault)
            }

            pub fn run_bytes(
                state: #state_ty,
                bytes: &[u8],
            ) -> Result<Vec<u8>, profile::TranscriptFault> {
                match profile::decode_transcript(bytes) {
                    Ok(transcript) => run(state, transcript),
                    Err(fault) => encode_transcript_fault(
                        state,
                        profile::transcript_digest(bytes),
                        fault,
                    ),
                }
            }

            pub fn run_transcript_bytes(
                bytes: &[u8],
            ) -> Result<Vec<u8>, profile::TranscriptFault> {
                match profile::decode_transcript(bytes) {
                    Ok(transcript) => match #state_ty::from_ir_str(&transcript.current_state) {
                        Some(state) => run(state, transcript),
                        None => encode_unbound_transcript_fault(
                            transcript.digest,
                            profile::TranscriptFault::unavailable(
                                profile::TranscriptFaultTag::LineageMismatch,
                            ),
                        ),
                    },
                    Err(fault) => encode_unbound_transcript_fault(
                        profile::transcript_digest(bytes),
                        fault,
                    ),
                }
            }

            fn run(
                state: #state_ty,
                transcript: profile::Transcript,
            ) -> Result<Vec<u8>, profile::TranscriptFault> {
                let source = profile::parse_prefixed_digest(
                    #lineage_const.actor_profile_source_sha256,
                )
                    .ok_or_else(|| profile::TranscriptFault::unavailable(
                        profile::TranscriptFaultTag::LineageMismatch,
                    ))?;
                let typed_ir = profile::parse_prefixed_digest(#lineage_const.typed_ir_sha256)
                    .ok_or_else(|| profile::TranscriptFault::unavailable(
                        profile::TranscriptFaultTag::LineageMismatch,
                    ))?;
                let initial_state = state.as_ir_str().to_owned();
                let transcript_digest = transcript.digest;
                let replay = profile::TranscriptReplay::bind(
                    transcript,
                    profile::classifier_identity(),
                    source,
                    typed_ir,
                    state.as_ir_str(),
                );
                let core = Rc::new(RefCell::new(Core {
                    replay: Some(replay),
                    source,
                    typed_ir,
                }));
                let mut evaluator = Evaluator { core: core.clone() };
                let mut chooser = Chooser { core: core.clone() };
                let mut observer = Observer::default();
                let provisional = state.advance(&mut evaluator, &mut chooser, &mut observer);
                drop(evaluator);
                drop(chooser);

                let observation = observer.buffered.expect(
                    "generated controller always supplies one privately buffered observation",
                );
                let mut core = Rc::try_unwrap(core)
                    .expect("qualified runner exclusively owns replay after controller return")
                    .into_inner();
                let replay = core.replay.take().expect("qualified runner owns replay");
                let (evaluated, child_lookups, chooser_calls) = replay.callback_counters();
                let consumed = replay.consumed_exchanges();
                let outcome = match replay.finish() {
                    Ok(_) => semantic_outcome(provisional)?,
                    Err(fault) => profile::SemanticOutcome::TranscriptRefused(fault),
                };
                let counters = profile::Counters {
                    inspected_edges: u64::try_from(observation.inspected_edges).map_err(|_| {
                        profile::TranscriptFault::unavailable(
                            profile::TranscriptFaultTag::CounterOverflow,
                        )
                    })?,
                    evaluated_obligations: evaluated,
                    child_lookups,
                    eligible_candidates: u64::try_from(observation.eligible_transitions).map_err(|_| {
                        profile::TranscriptFault::unavailable(
                            profile::TranscriptFaultTag::CounterOverflow,
                        )
                    })?,
                    chooser_calls,
                    consumed_exchanges: consumed,
                };
                profile::encode_result(&profile::ResultRecord {
                    classifier_identity: profile::classifier_identity(),
                    source_sha256: source,
                    typed_ir_sha256: typed_ir,
                    transcript_digest,
                    initial_state,
                    counters,
                    outcome,
                })
            }
        }
    };

    // Parse the generated tokens as a full Rust file — this is the proof that the
    // lowering produced valid Rust; then format. (Panics only on a smith bug.)
    let file: syn::File =
        syn::parse2(tokens).expect("smith: lowered FSM is not valid Rust (codegen bug)");

    let mut out = String::new();
    out.push_str(&actor.context_comment("//")); // lens get (ADR-0150); empty if no context
    out.push_str("// Generated by smith from the typed IR of ");
    out.push_str(&actor.name);
    out.push_str(".rune. Do not edit by hand.\n\n");
    out.push_str(&prettyplease::unparse(&file));
    out
}

#[cfg(test)]
mod tests {
    use super::*;
    use shared::ir::{Event, Transition};
    use std::process::Command;

    fn door() -> Actor {
        Actor {
            name: "door".to_string(),
            states: vec!["closed".into(), "open".into(), "locked".into()],
            initial: "closed".into(),
            events: vec![
                shared::ir::Event {
                    name: "open".into(),
                },
                shared::ir::Event {
                    name: "close".into(),
                },
            ],
            compass: None,
            narrative: Vec::new(),
            ambient: None,
            guards: Vec::new(),
            gates: Vec::new(),
            effect_decls: Vec::new(),
            source_override: None,
            permits: Vec::new(),
            criteria: Vec::new(),
            rungs: vec![
                ("closed".into(), "compelled".into()),
                ("open".into(), "compelled".into()),
            ],
            relations: Vec::new(),
            postconditions: Vec::new(),
            conditions: Vec::new(),
            transitions: vec![
                Transition {
                    from_state: "closed".into(),
                    to_state: "open".into(),
                    event: "open".into(),
                    guard: None,
                    invoke: None,
                    effects: Vec::new(),
                    precondition: None,
                },
                Transition {
                    from_state: "open".into(),
                    to_state: "closed".into(),
                    event: "close".into(),
                    guard: None,
                    invoke: None,
                    effects: Vec::new(),
                    precondition: None,
                },
            ],
        }
    }

    #[test]
    fn emits_state_enum() {
        let s = render(&door());
        assert!(s.contains("pub enum DoorState"));
        assert!(s.contains("Closed,"));
        assert!(s.contains("Locked,"));
    }

    #[test]
    fn emits_evidence_driven_advance_and_output_signals() {
        let s = render(&door());
        assert!(s.contains("INITIAL: Self = Self::Closed"));
        assert!(s.contains("pub fn advance<E, C, O>"));
        assert!(s.contains("pub trait DoorObserver"));
        assert!(s.contains("observer.observe(&observation)"));
        assert!(s.contains("signal: DoorSignal::Open"));
        assert!(!s.contains("pub fn step(self, event:"));
    }

    #[test]
    fn emits_lineage_bound_evidence_driven_advance_instead_of_event_input() {
        let mut actor = door();
        actor.source_override = Some("(machine door ...)".into());
        actor.transitions[0].precondition = Some("door may open".into());
        actor.postconditions = vec![("open".into(), vec!["door is open".into()])];
        actor.rungs = vec![
            ("closed".into(), "compelled".into()),
            ("open".into(), "compelled".into()),
        ];

        let s = render(&actor);
        assert!(s.contains("pub struct DoorLineage"));
        assert!(s.contains("source_sha256"));
        assert!(s.contains("typed_ir_sha256"));
        assert!(s.contains("pub trait DoorEvaluator"));
        assert!(s.contains("pub fn advance"));
        assert!(s.contains("DoorSignal::Open"));
        assert!(s.contains("DoorRefusal::PreconditionDenied"));
        assert!(s.contains("DoorRefusal::PostconditionDenied"));
        assert!(s.contains("DoorRung::Compelled"));
        assert!(!s.contains("pub fn step(self, event:"));
    }

    #[test]
    fn actor_profile_lineage_hashes_exact_noncanonical_source_bytes() {
        let canonical = b"(machine door)\n";
        let exact = b"(machine   door)\n";
        let lineage = Lineage::bound_with_profile_source(canonical, exact, b"ir", b"smith");
        assert_eq!(lineage.source_sha256, sha256(canonical));
        assert_eq!(lineage.actor_profile_source_sha256, sha256(exact));
        assert_ne!(lineage.source_sha256, lineage.actor_profile_source_sha256);

        let generated = render_with_lineage(&door(), &lineage);
        assert!(generated.contains(&format!("actor_profile_source_sha256: {:?}", sha256(exact))));
    }

    #[test]
    fn profile_ports_preserve_exact_ir_spelling_and_candidate_identity() {
        let mut actor = door();
        actor.states = vec!["ready-state".into(), "DONE_state".into()];
        actor.initial = "ready-state".into();
        actor.transitions.truncate(1);
        actor.transitions[0].from_state = "ready-state".into();
        actor.transitions[0].to_state = "DONE_state".into();
        actor.transitions[0].event = "emit-signal".into();
        actor.transitions[0].precondition = Some("exact obligation".into());
        actor.transitions[0].invoke = Some("child-machine".into());
        actor.rungs = vec![("ready-state".into(), "compelled".into())];

        let generated = render(&actor);
        assert!(generated.contains("from: \"ready-state\""));
        assert!(generated.contains("to: \"DONE_state\""));
        assert!(generated.contains("signal: \"emit-signal\""));
        assert!(generated.contains("authored_edge_ordinal: 0u32"));
        assert!(generated.contains("from_state: \"ready-state\""));
        assert!(generated.contains("to_state: \"DONE_state\""));
        assert!(generated.contains("emitted_signal: \"emit-signal\""));
        assert!(generated.contains("Self::ReadyState => \"ready-state\""));
        assert!(generated.contains("=> \"DONE_state\""));
        assert!(generated.contains("Self::EmitSignal => \"emit-signal\""));
        assert!(generated.contains("\"ready-state\" => Some(Self::ReadyState)"));

        let expected_invocation = obligation_digest(&[
            "door",
            "ready-state",
            "DONE_state",
            "emit-signal",
            "invoke",
            "child-machine",
        ]);
        assert!(generated.contains(&expected_invocation));
    }

    #[test]
    fn invoked_child_refusal_and_unknown_cannot_advance_parent() {
        let mut actor = door();
        actor.transitions.truncate(1);
        actor.transitions[0].invoke = Some("packet-publication".into());
        actor.rungs = vec![("closed".into(), "compelled".into())];

        let generated = render(&actor);
        let harness = r#"
#[derive(Clone, Copy)]
struct Eval { verdict: DoorInvocationVerdict }
impl DoorEvaluator for Eval {
    fn evaluate(&mut self, _: &DoorObligation) -> bool { true }
    fn settle_invocation(&mut self, invocation: &DoorInvocation) -> DoorInvocationVerdict {
        assert_eq!(invocation.child, "packet-publication");
        assert_eq!(invocation.machine, "door");
        assert_eq!(invocation.from, "closed");
        assert_eq!(invocation.to, "open");
        assert_eq!(invocation.signal, "open");
        self.verdict
    }
}
struct Choose;
impl DoorChooser for Choose {
    fn choose(&mut self, _: DoorState, _: &[DoorCandidate]) -> Option<usize> { None }
}
struct Observe;
impl DoorObserver for Observe {
    fn observe(&mut self, observation: &DoorObservation) {
        assert_eq!(observation.inspected_edges, 1);
        assert_eq!(observation.evaluated_obligations, 0);
        assert_eq!(observation.child_lookups, 1);
        assert_eq!(observation.chooser_calls, 0);
    }
}
struct PanicObserve;
impl DoorObserver for PanicObserve {
    fn observe(&mut self, _: &DoorObservation) { panic!("observer sink failure"); }
}

fn advance(verdict: DoorInvocationVerdict) -> Result<DoorAdvanced, DoorRefusal> {
    DoorState::INITIAL.advance(&mut Eval { verdict }, &mut Choose, &mut Observe)
}

fn advance_with_panicking_observer() -> Result<DoorAdvanced, DoorRefusal> {
    DoorState::INITIAL.advance(
        &mut Eval { verdict: DoorInvocationVerdict::Succeeded },
        &mut Choose,
        &mut PanicObserve,
    )
}

fn main() {
    assert!(matches!(
        advance(DoorInvocationVerdict::Unknown),
        Err(DoorRefusal::InvokedMachineUnknown { .. })
    ));
    assert!(matches!(
        advance(DoorInvocationVerdict::Refused),
        Err(DoorRefusal::InvokedMachineRefused { .. })
    ));
    let advanced = advance(DoorInvocationVerdict::Succeeded).expect("settled child must permit parent");
    assert_eq!(advanced.state, DoorState::Open);
    assert_eq!(advanced.signal, DoorSignal::Open);
    let after_observer_panic = advance_with_panicking_observer()
        .expect("observer panic cannot rewrite the semantic result");
    assert_eq!(after_observer_panic, advanced);
}
"#;
        let nonce = std::time::SystemTime::now()
            .duration_since(std::time::UNIX_EPOCH)
            .unwrap_or_default()
            .as_nanos();
        let directory = std::env::temp_dir().join(format!("smith-invoke-test-{nonce:x}"));
        std::fs::create_dir(&directory).expect("create invocation test directory");
        let source = directory.join("main.rs");
        let binary = directory.join("main");
        std::fs::write(&source, format!("{generated}\n{harness}"))
            .expect("write invocation candidate");
        let compile = Command::new("rustc")
            .args(["--edition=2021"])
            .arg(&source)
            .arg("-o")
            .arg(&binary)
            .status()
            .expect("invoke rustc");
        assert!(
            compile.success(),
            "generated invocation candidate must compile"
        );
        let run = Command::new(&binary)
            .status()
            .expect("run invocation candidate");
        assert!(run.success(), "generated invocation semantics must hold");
        std::fs::remove_dir_all(directory).expect("clean invocation test directory");
    }

    #[test]
    fn qualified_transcript_adapter_preserves_raw_ports_and_sticky_faults() {
        let mut actor = door();
        actor.transitions.truncate(1);
        actor.transitions[0].invoke = Some("packet-publication".into());
        actor.rungs = vec![("closed".into(), "compelled".into())];
        let generated = render_with_lineage(&actor, &Lineage::bound(b"source", b"ir", b"smith"));
        assert!(generated.contains("pub fn run_bytes("));
        assert!(generated.contains("pub fn run_transcript_bytes("));
        assert!(!generated.contains("run_initial_bytes"));
        assert!(generated.contains("fn run("));
        assert!(
            !generated.contains("pub fn run("),
            "decoded Transcript execution must remain private so every public attempt crosses canonical RAET decoding"
        );
        let harness = r#"
use shared::actor_profile as profile;
use std::cell::RefCell;
use std::rc::Rc;

struct Eval { replay: Rc<RefCell<profile::TranscriptReplay>> }
impl DoorEvaluator for Eval {
    fn evaluate(&mut self, _: &DoorObligation) -> bool { unreachable!() }
    fn settle_invocation(&mut self, invocation: &DoorInvocation) -> DoorInvocationVerdict {
        let descriptor = profile::InvocationDescriptor {
            machine: invocation.machine.into(),
            from: invocation.from.into(),
            to: invocation.to.into(),
            signal: invocation.signal.into(),
            child: invocation.child.into(),
            digest: profile::invocation_digest(
                invocation.machine, invocation.from, invocation.to,
                invocation.signal, invocation.child,
            ),
        };
        match self.replay.borrow_mut().settle_invocation(&descriptor) {
            profile::InvocationVerdict::Succeeded => DoorInvocationVerdict::Succeeded,
            profile::InvocationVerdict::Refused => DoorInvocationVerdict::Refused,
            profile::InvocationVerdict::Unknown => DoorInvocationVerdict::Unknown,
        }
    }
}

struct Choose { replay: Rc<RefCell<profile::TranscriptReplay>>, source: profile::Digest32, ir: profile::Digest32 }
impl DoorChooser for Choose {
    fn choose(&mut self, state: DoorState, eligible: &[DoorCandidate]) -> Option<usize> {
        let candidates: Vec<profile::Candidate> = eligible.iter().map(|candidate| {
            let digest = profile::candidate_digest(
                &profile::classifier_identity(), &self.source, &self.ir,
                candidate.authored_edge_ordinal, candidate.from_state,
                candidate.to_state, candidate.emitted_signal,
            );
            profile::Candidate {
                authored_edge_ordinal: candidate.authored_edge_ordinal,
                from_state: candidate.from_state.into(),
                to_state: candidate.to_state.into(),
                emitted_signal: candidate.emitted_signal.into(),
                digest,
            }
        }).collect();
        self.replay.borrow_mut().choose(state.as_ir_str(), &candidates)
    }
}

#[derive(Default)]
struct Observe { buffered: Option<DoorObservation> }
impl DoorObserver for Observe {
    fn observe(&mut self, observation: &DoorObservation) { self.buffered = Some(*observation); }
}

fn transcript(child: &str) -> profile::Transcript {
    let source = profile::sha256(b"source");
    let ir = profile::sha256(b"ir");
    let descriptor = profile::InvocationDescriptor {
        machine: "door".into(), from: "closed".into(), to: "open".into(),
        signal: "open".into(), child: child.into(),
        digest: profile::invocation_digest("door", "closed", "open", "open", child),
    };
    let model = profile::Transcript {
        classifier_identity: profile::classifier_identity(), source_sha256: source,
        typed_ir_sha256: ir, current_state: "closed".into(),
        exchanges: vec![profile::Exchange::SettleInvocation {
            ordinal: 0, descriptor, verdict: profile::InvocationVerdict::Succeeded,
        }],
        exact_bytes: Vec::new(), digest: [0u8; 32],
    };
    profile::decode_transcript(&profile::encode_transcript(&model).unwrap()).unwrap()
}

fn run(child: &str) -> (Result<DoorAdvanced, DoorRefusal>, DoorObservation, Result<u64, profile::TranscriptFault>) {
    let transcript = transcript(child);
    let source = transcript.source_sha256;
    let ir = transcript.typed_ir_sha256;
    let state = DoorState::from_ir_str(&transcript.current_state).expect("bound state");
    let replay = Rc::new(RefCell::new(profile::TranscriptReplay::bind(
        transcript, profile::classifier_identity(), source, ir, state.as_ir_str(),
    )));
    let mut evaluator = Eval { replay: replay.clone() };
    let mut chooser = Choose { replay: replay.clone(), source, ir };
    let mut observer = Observe::default();
    let raw = state.advance(&mut evaluator, &mut chooser, &mut observer);
    drop(evaluator);
    drop(chooser);
    let replay = Rc::try_unwrap(replay).expect("adapter owns the final replay").into_inner();
    let finish = replay.finish();
    (raw, observer.buffered.expect("observation is privately buffered"), finish)
}

fn main() {
    let (raw, observation, finish) = run("packet-publication");
    assert!(raw.is_ok());
    assert_eq!(finish.unwrap(), 1);
    assert_eq!(observation.inspected_edges, 1);
    assert_eq!(observation.child_lookups, 1);

    let (provisional, buffered, fault) = run("different-valid-child");
    assert!(matches!(provisional, Err(DoorRefusal::InvokedMachineUnknown { .. })));
    assert_eq!(buffered.child_lookups, 1);
    assert_eq!(fault.unwrap_err().tag, profile::TranscriptFaultTag::DescriptorMismatch);
    // The qualified runner discards `provisional` and `buffered` on this path.

    let healthy_transcript = transcript("packet-publication");
    let healthy = actor_profile_v1::run_bytes(
        DoorState::INITIAL,
        &healthy_transcript.exact_bytes,
    ).unwrap();
    assert_eq!(&healthy[..5], b"RAER\x01");
    assert_eq!(healthy[191], 0, "healthy raw result is released");
    let refused_transcript = transcript("different-valid-child");
    let refused = actor_profile_v1::run_bytes(
        DoorState::INITIAL,
        &refused_transcript.exact_bytes,
    ).unwrap();
    assert_eq!(&refused[..5], b"RAER\x01");
    assert_eq!(refused[191], 2, "sticky fault overrides provisional result");

    let mut hostile = transcript("packet-publication").exact_bytes;
    hostile[4] = 0xff;
    let codec_refused = actor_profile_v1::run_bytes(DoorState::INITIAL, &hostile).unwrap();
    assert_eq!(codec_refused[191], 2);
    assert_eq!(codec_refused[192], profile::TranscriptFaultTag::MalformedCodec as u8);
}
"#;
        let nonce = std::time::SystemTime::now()
            .duration_since(std::time::UNIX_EPOCH)
            .unwrap_or_default()
            .as_nanos();
        let directory = std::env::temp_dir().join(format!("smith-profile-adapter-{nonce:x}"));
        let source_directory = directory.join("src");
        std::fs::create_dir_all(&source_directory).expect("create adapter test directory");
        let shared = std::path::Path::new(env!("CARGO_MANIFEST_DIR"))
            .parent()
            .expect("rust workspace")
            .join("shared");
        std::fs::write(
            directory.join("Cargo.toml"),
            format!(
                "[package]\nname = \"actor-profile-adapter-check\"\nversion = \"0.0.0\"\nedition = \"2021\"\n\n[features]\nactor-profile-v1 = []\n\n[dependencies]\nshared = {{ path = {:?} }}\n",
                shared
            ),
        )
        .expect("write adapter manifest");
        std::fs::write(
            source_directory.join("main.rs"),
            format!("{generated}\n{harness}"),
        )
        .expect("write adapter source");
        let run = Command::new("cargo")
            .args([
                "run",
                "--offline",
                "--quiet",
                "--features",
                "actor-profile-v1",
            ])
            .current_dir(&directory)
            .env("CARGO_TARGET_DIR", directory.join("target"))
            .status()
            .expect("run qualified adapter candidate");
        assert!(run.success(), "qualified adapter semantics must hold");

        let terminal = Actor {
            name: "terminal-profile".into(),
            states: vec!["done".into()],
            initial: "done".into(),
            ..Actor::default()
        };
        let terminal_generated = render_with_lineage(
            &terminal,
            &Lineage::bound(b"terminal-source", b"terminal-ir", b"smith"),
        );
        let terminal_harness = r#"
fn main() {
    let result = actor_profile_v1::run_transcript_bytes(b"not-a-transcript")
        .expect("terminal profile emits canonical codec refusal");
    assert_eq!(&result[..5], b"RAER\x01");
}
"#;
        std::fs::write(
            source_directory.join("main.rs"),
            format!("{terminal_generated}\n{terminal_harness}"),
        )
        .expect("write terminal adapter source");
        let terminal_run = Command::new("cargo")
            .args([
                "run",
                "--offline",
                "--quiet",
                "--features",
                "actor-profile-v1",
            ])
            .current_dir(&directory)
            .env("CARGO_TARGET_DIR", directory.join("target"))
            .status()
            .expect("run terminal qualified adapter candidate");
        assert!(
            terminal_run.success(),
            "zero-transition admitted profile must retain generic runner wrappers"
        );

        let compelled = Actor {
            name: "compelled-profile".into(),
            states: vec!["ready".into(), "alpha".into(), "beta".into()],
            initial: "ready".into(),
            events: vec![
                Event {
                    name: "alpha-signal".into(),
                },
                Event {
                    name: "beta-signal".into(),
                },
            ],
            transitions: vec![
                Transition {
                    from_state: "ready".into(),
                    to_state: "alpha".into(),
                    event: "alpha-signal".into(),
                    guard: None,
                    invoke: None,
                    effects: Vec::new(),
                    precondition: None,
                },
                Transition {
                    from_state: "ready".into(),
                    to_state: "beta".into(),
                    event: "beta-signal".into(),
                    guard: None,
                    invoke: None,
                    effects: Vec::new(),
                    precondition: None,
                },
            ],
            rungs: vec![("ready".into(), "compelled".into())],
            ..Actor::default()
        };
        let compelled_generated = render_with_lineage(
            &compelled,
            &Lineage::bound(b"compelled-source", b"compelled-ir", b"smith"),
        );
        let compelled_harness = r#"
use shared::actor_profile as profile;
fn u64_at(bytes: &[u8], offset: usize) -> u64 {
    u64::from_be_bytes(bytes[offset..offset + 8].try_into().unwrap())
}
fn main() {
    let model = profile::Transcript {
        classifier_identity: profile::classifier_identity(),
        source_sha256: profile::sha256(b"compelled-source"),
        typed_ir_sha256: profile::sha256(b"compelled-ir"),
        current_state: "ready".into(), exchanges: Vec::new(),
        exact_bytes: Vec::new(), digest: [0; 32],
    };
    let bytes = profile::encode_transcript(&model).unwrap();
    let result = actor_profile_v1::run_transcript_bytes(&bytes).unwrap();
    let counters = 5 + (32 * 4) + 4 + "ready".len();
    assert_eq!(u64_at(&result, counters), 2, "inspected edges");
    assert_eq!(u64_at(&result, counters + 8), 0, "evaluated obligations");
    assert_eq!(u64_at(&result, counters + 16), 0, "child lookups");
    assert_eq!(u64_at(&result, counters + 24), 2, "eligible candidates");
    assert_eq!(u64_at(&result, counters + 32), 0, "chooser calls");
    assert_eq!(u64_at(&result, counters + 40), 0, "consumed exchanges");
    let outcome = counters + 48;
    assert_eq!(result[outcome], 1, "machine refusal");
    assert_eq!(result[outcome + 1], 5, "compelled cardinality");
    assert_eq!(u64_at(&result, outcome + 2), 2, "eligible count payload");
}
"#;
        std::fs::write(
            source_directory.join("main.rs"),
            format!("{compelled_generated}\n{compelled_harness}"),
        )
        .expect("write compelled adapter source");
        let compelled_run = Command::new("cargo")
            .args([
                "run",
                "--offline",
                "--quiet",
                "--features",
                "actor-profile-v1",
            ])
            .current_dir(&directory)
            .env("CARGO_TARGET_DIR", directory.join("target"))
            .status()
            .expect("run compelled qualified adapter candidate");
        assert!(
            compelled_run.success(),
            "compelled multi-candidate refusal must remain canonical"
        );
        std::fs::remove_dir_all(directory).expect("clean adapter test directory");
    }
}
