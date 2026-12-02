(* Weave's closed list of target languages (req/weave-as-smith-v0.md; data: fsm/rune-weave-targets-v1.config.rune).
   Weave's only guarantee is valid target code or the neutral object. A language outside the list refuses,
   a designed one refuses, nothing falls back. The list must equal the config; run_weave_targets_v1_tests.sh checks it. *)

type readiness = Implemented | Designed

type row = { language : string; readiness : readiness; oracle : string }

let rows =
  [ { language = "d2"; readiness = Designed; oracle = "none" };
    { language = "elixir"; readiness = Designed; oracle = "none" };
    { language = "erlang"; readiness = Designed; oracle = "none" };
    { language = "gleam"; readiness = Designed; oracle = "none" };
    { language = "markdown"; readiness = Designed; oracle = "none" };
    { language = "mermaid"; readiness = Designed; oracle = "none" };
    { language = "nif"; readiness = Designed; oracle = "none" };
    { language = "nl"; readiness = Designed; oracle = "none" };
    { language = "plantuml"; readiness = Designed; oracle = "none" };
    { language = "rust"; readiness = Implemented; oracle = "rustc" };
    { language = "typescript"; readiness = Designed; oracle = "none" } ]

type refusal = Unknown_target | Missing_implementation

let resolve language =
  match List.find_opt (fun r -> r.language = language) rows with
  | None -> Error Unknown_target
  | Some { readiness = Designed; _ } -> Error Missing_implementation
  | Some r -> Ok r.language

let list_targets () =
  String.concat ""
    (List.map
       (fun r ->
         Printf.sprintf "%s\t%s\t%s\n" r.language
           (match r.readiness with Implemented -> "implemented" | Designed -> "designed")
           r.oracle)
       rows)
