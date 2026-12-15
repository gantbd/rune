(* A small, domain-neutral flow graph. Scry and flow_export share this parser so
   a graph accepted for rendering has exactly the same structural checks. *)

module Sexp = Sexplib0.Sexp

type item = { id : string; kind : string; label : string; attrs : (string * string) list }
type node = { item : item; boundary : string option }
type edge = { item : item; source : string; target : string }
type t = { name : string; boundaries : item list; nodes : node list; edges : edge list }

let identifier s =
  let valid_first = function 'a'..'z' | 'A'..'Z' | '_' -> true | _ -> false in
  let valid_rest = function 'a'..'z' | 'A'..'Z' | '0'..'9' | '_' | '-' -> true | _ -> false in
  String.length s > 0 && valid_first s.[0] && String.for_all valid_rest s

(* [parse_named] refuses with closed rule names (the teaching table "dialects"); [at] is the token to locate.
   [parse] keeps the readable messages for the exporter. *)
let parse_named sexp =
  let errors = ref [] in
  let fail ?(at = "") rule fmt = Printf.ksprintf (fun s -> errors := (rule, at, s) :: !errors) fmt in
  let required_id ctx s =
    if not (identifier s) then fail ~at:s "flow-identifier-invalid" "%s: invalid identifier %S" ctx s
  in
  let properties ctx clauses =
    let label = ref None and within = ref None and attrs = ref [] in
    let seen = Hashtbl.create 8 in
    List.iter (function
      | Sexp.List [Sexp.Atom "label"; Sexp.Atom s] ->
        if !label <> None then fail ~at:s "flow-label-duplicate" "%s: duplicate label" ctx else label := Some s
      | Sexp.List [Sexp.Atom "in"; Sexp.Atom id] ->
        if !within <> None then fail ~at:id "flow-in-duplicate" "%s: duplicate in" ctx else within := Some id;
        required_id ctx id
      | Sexp.List [Sexp.Atom "attr"; Sexp.Atom key; Sexp.Atom value] ->
        required_id ctx key;
        if Hashtbl.mem seen key then fail ~at:key "flow-attr-duplicate" "%s: duplicate attr %s" ctx key;
        Hashtbl.replace seen key ();
        attrs := (key, value) :: !attrs
      | _ -> fail ~at:ctx "flow-property-unknown" "%s: expected (label TEXT), (in BOUNDARY), or (attr KEY VALUE)" ctx
    ) clauses;
    let label = match !label with
      | Some s when String.trim s <> "" -> s
      | _ -> fail ~at:ctx "flow-label-missing" "%s: nonempty label required" ctx; ""
    in
    (label, !within, List.rev !attrs)
  in
  let names = Hashtbl.create 16 in
  let unique kind id =
    required_id kind id;
    if Hashtbl.mem names id then fail ~at:id "flow-identifier-duplicate" "duplicate graph identifier %s" id;
    Hashtbl.replace names id kind
  in
  let result = match sexp with
    | Sexp.List (Sexp.Atom "flow" :: Sexp.Atom name :: forms) ->
      required_id "flow" name;
      let boundaries = ref [] and nodes = ref [] and edges = ref [] in
      List.iter (function
        | Sexp.List (Sexp.Atom "boundary" :: Sexp.Atom id :: props) ->
          unique "boundary" id;
          let label, within, attrs = properties ("boundary " ^ id) props in
          if within <> None then fail ~at:id "flow-in-on-non-node" "boundary %s: (in ...) is only valid on nodes" id;
          boundaries := { id; kind = "boundary"; label; attrs } :: !boundaries
        | Sexp.List (Sexp.Atom "node" :: Sexp.Atom id :: Sexp.Atom kind :: props) ->
          unique "node" id; required_id ("node " ^ id ^ " kind") kind;
          let label, boundary, attrs = properties ("node " ^ id) props in
          nodes := { item = { id; kind; label; attrs }; boundary } :: !nodes
        | Sexp.List (Sexp.Atom "edge" :: Sexp.Atom id :: Sexp.Atom kind ::
                     Sexp.Atom source :: Sexp.Atom target :: props) ->
          unique "edge" id; required_id ("edge " ^ id ^ " kind") kind;
          required_id ("edge " ^ id ^ " source") source;
          required_id ("edge " ^ id ^ " target") target;
          let label, within, attrs = properties ("edge " ^ id) props in
          if within <> None then fail ~at:id "flow-in-on-non-node" "edge %s: (in ...) is only valid on nodes" id;
          edges := { item = { id; kind; label; attrs }; source; target } :: !edges
        | _ -> fail "flow-form-unknown" "flow: expected boundary, node, or edge declaration"
      ) forms;
      let boundaries = List.rev !boundaries and nodes = List.rev !nodes
      and edges = List.rev !edges in
      if nodes = [] then fail ~at:name "flow-no-node" "flow: at least one node is required";
      let has_node id = List.exists (fun (n : node) -> n.item.id = id) nodes in
      let has_boundary id = List.exists (fun b -> b.id = id) boundaries in
      List.iter (fun (n : node) -> match n.boundary with
        | Some id when not (has_boundary id) -> fail ~at:id "flow-boundary-unknown" "node %s: unknown boundary %s" n.item.id id
        | _ -> ()) nodes;
      List.iter (fun (e : edge) ->
        if not (has_node e.source) then fail ~at:e.source "flow-edge-source-unknown" "edge %s: unknown source %s" e.item.id e.source;
        if not (has_node e.target) then fail ~at:e.target "flow-edge-target-unknown" "edge %s: unknown target %s" e.item.id e.target
      ) edges;
      Some { name; boundaries; nodes; edges }
    | _ -> fail "flow-head" "expected (flow NAME (boundary ...) (node ...) (edge ...) ...)"; None
  in
  match result, List.rev !errors with
  | Some graph, [] -> Ok graph
  | _, errors -> Error errors

let parse sexp =
  match parse_named sexp with
  | Ok graph -> Ok graph
  | Error errors -> Error (List.map (fun (_, _, text) -> text) errors)

let escaped s =
  let b = Buffer.create (String.length s) in
  String.iter (function
    | '\\' -> Buffer.add_string b "\\\\"
    | '"' -> Buffer.add_string b "\\\""
    | '\n' -> Buffer.add_string b "\\n"
    | '\r' -> Buffer.add_string b "\\r"
    | '\t' -> Buffer.add_string b "\\t"
    | c -> Buffer.add_char b c) s;
  Buffer.contents b

let diagram_label s =
  String.concat " " (String.split_on_char '\n' s)
  |> String.to_seq |> List.of_seq
  |> List.map (function
    | '"' -> "'" | '|' -> "/" | '<' -> "&lt;" | '>' -> "&gt;"
    | '\r' | '\t' -> " " | c -> String.make 1 c)
  |> String.concat ""

let mermaid graph =
  let b = Buffer.create 512 in
  let line fmt = Printf.kbprintf (fun b -> Buffer.add_char b '\n') b fmt in
  line "flowchart LR";
  let node_alias = Hashtbl.create 16 in
  List.iteri (fun i (n : node) -> Hashtbl.add node_alias n.item.id ("n" ^ string_of_int i)) graph.nodes;
  let draw_node (n : node) =
    line "  %s[\"%s\"]" (Hashtbl.find node_alias n.item.id) (diagram_label n.item.label)
  in
  List.iteri (fun i boundary ->
    line "  subgraph b%d[\"%s\"]" i (diagram_label boundary.label);
    List.iter (fun (n : node) -> if n.boundary = Some boundary.id then draw_node n) graph.nodes;
    line "  end") graph.boundaries;
  List.iter (fun (n : node) -> if n.boundary = None then draw_node n) graph.nodes;
  List.iter (fun (e : edge) ->
    line "  %s -->|\"%s: %s\"| %s"
      (Hashtbl.find node_alias e.source) e.item.kind
      (diagram_label e.item.label) (Hashtbl.find node_alias e.target)) graph.edges;
  Buffer.contents b

let plantuml graph =
  let b = Buffer.create 512 in
  let line fmt = Printf.kbprintf (fun b -> Buffer.add_char b '\n') b fmt in
  line "@startuml";
  line "left to right direction";
  let aliases = Hashtbl.create 16 in
  List.iteri (fun i (n : node) -> Hashtbl.add aliases n.item.id ("n" ^ string_of_int i)) graph.nodes;
  let draw_node (n : node) =
    line "rectangle \"%s\" as %s" (diagram_label n.item.label)
      (Hashtbl.find aliases n.item.id)
  in
  List.iteri (fun i boundary ->
    line "package \"%s\" as b%d {" (diagram_label boundary.label) i;
    List.iter (fun (n : node) -> if n.boundary = Some boundary.id then draw_node n) graph.nodes;
    line "}") graph.boundaries;
  List.iter (fun (n : node) -> if n.boundary = None then draw_node n) graph.nodes;
  List.iter (fun (e : edge) ->
    line "%s --> %s : %s: %s"
      (Hashtbl.find aliases e.source) (Hashtbl.find aliases e.target)
      e.item.kind (diagram_label e.item.label)) graph.edges;
  line "@enduml";
  Buffer.contents b

let iri_component s =
  let b = Buffer.create (String.length s) in
  String.iter (fun c ->
    match c with
    | 'a'..'z' | 'A'..'Z' | '0'..'9' | '_' | '-' -> Buffer.add_char b c
    | _ -> Buffer.add_string b (Printf.sprintf "%%%02X" (Char.code c))) s;
  Buffer.contents b

let rdf graph =
  let b = Buffer.create 1024 in
  let line fmt = Printf.kbprintf (fun b -> Buffer.add_char b '\n') b fmt in
  let base = "urn:rune:flow:" ^ iri_component graph.name ^ ":" in
  let entity kind id = "<" ^ base ^ kind ^ ":" ^ iri_component id ^ ">" in
  let graph_iri = entity "graph" graph.name in
  line "@prefix flow: <urn:rune:flow:v1:> .";
  line "%s a flow:Graph ; flow:name \"%s\" ." graph_iri (escaped graph.name);
  let attrs subject values =
    List.iter (fun (key, value) ->
      line "%s flow:attribute [ flow:key \"%s\" ; flow:value \"%s\" ] ."
        subject (escaped key) (escaped value)) values
  in
  List.iter (fun boundary ->
    let subject = entity "boundary" boundary.id in
    line "%s flow:boundary %s ." graph_iri subject;
    line "%s a flow:Boundary ; flow:id \"%s\" ; flow:label \"%s\" ."
      subject (escaped boundary.id) (escaped boundary.label);
    attrs subject boundary.attrs) graph.boundaries;
  List.iter (fun (n : node) ->
    let subject = entity "node" n.item.id in
    line "%s flow:node %s ." graph_iri subject;
    line "%s a flow:Node ; flow:id \"%s\" ; flow:kind \"%s\" ; flow:label \"%s\" ."
      subject (escaped n.item.id) (escaped n.item.kind) (escaped n.item.label);
    (match n.boundary with Some id -> line "%s flow:within %s ." subject (entity "boundary" id) | None -> ());
    attrs subject n.item.attrs) graph.nodes;
  List.iter (fun (e : edge) ->
    let subject = entity "edge" e.item.id in
    line "%s flow:edge %s ." graph_iri subject;
    line "%s a flow:Edge ; flow:id \"%s\" ; flow:kind \"%s\" ; flow:label \"%s\" ; flow:from %s ; flow:to %s ."
      subject (escaped e.item.id) (escaped e.item.kind) (escaped e.item.label)
      (entity "node" e.source) (entity "node" e.target);
    attrs subject e.item.attrs) graph.edges;
  Buffer.contents b

(* A reusable SHACL Core shapes graph for the RDF vocabulary above. Rune's
   parser additionally checks IDs, duplicate attributes, and that endpoints
   and boundaries belong to this particular graph. Those are not claimed as
   SHACL results here. *)
let shacl = {|@prefix flow: <urn:rune:flow:v1:> .
@prefix sh: <http://www.w3.org/ns/shacl#> .
@prefix xsd: <http://www.w3.org/2001/XMLSchema#> .

flow:GraphShape a sh:NodeShape ;
  sh:targetClass flow:Graph ;
  sh:property [ sh:path flow:name ; sh:datatype xsd:string ; sh:minCount 1 ; sh:maxCount 1 ; sh:minLength 1 ] ;
  sh:property [ sh:path flow:node ; sh:class flow:Node ; sh:minCount 1 ] ;
  sh:property [ sh:path flow:edge ; sh:class flow:Edge ] ;
  sh:property [ sh:path flow:boundary ; sh:class flow:Boundary ] .

flow:BoundaryShape a sh:NodeShape ;
  sh:targetClass flow:Boundary ;
  sh:property [ sh:path flow:id ; sh:datatype xsd:string ; sh:minCount 1 ; sh:maxCount 1 ; sh:minLength 1 ] ;
  sh:property [ sh:path flow:label ; sh:datatype xsd:string ; sh:minCount 1 ; sh:maxCount 1 ; sh:minLength 1 ] ;
  sh:property [ sh:path flow:attribute ; sh:node flow:AttributeShape ] .

flow:NodeShape a sh:NodeShape ;
  sh:targetClass flow:Node ;
  sh:property [ sh:path flow:id ; sh:datatype xsd:string ; sh:minCount 1 ; sh:maxCount 1 ; sh:minLength 1 ] ;
  sh:property [ sh:path flow:kind ; sh:datatype xsd:string ; sh:minCount 1 ; sh:maxCount 1 ; sh:minLength 1 ] ;
  sh:property [ sh:path flow:label ; sh:datatype xsd:string ; sh:minCount 1 ; sh:maxCount 1 ; sh:minLength 1 ] ;
  sh:property [ sh:path flow:within ; sh:class flow:Boundary ; sh:maxCount 1 ] ;
  sh:property [ sh:path flow:attribute ; sh:node flow:AttributeShape ] .

flow:EdgeShape a sh:NodeShape ;
  sh:targetClass flow:Edge ;
  sh:property [ sh:path flow:id ; sh:datatype xsd:string ; sh:minCount 1 ; sh:maxCount 1 ; sh:minLength 1 ] ;
  sh:property [ sh:path flow:kind ; sh:datatype xsd:string ; sh:minCount 1 ; sh:maxCount 1 ; sh:minLength 1 ] ;
  sh:property [ sh:path flow:label ; sh:datatype xsd:string ; sh:minCount 1 ; sh:maxCount 1 ; sh:minLength 1 ] ;
  sh:property [ sh:path flow:from ; sh:class flow:Node ; sh:minCount 1 ; sh:maxCount 1 ] ;
  sh:property [ sh:path flow:to ; sh:class flow:Node ; sh:minCount 1 ; sh:maxCount 1 ] ;
  sh:property [ sh:path flow:attribute ; sh:node flow:AttributeShape ] .

flow:AttributeShape a sh:NodeShape ;
  sh:property [ sh:path flow:key ; sh:datatype xsd:string ; sh:minCount 1 ; sh:maxCount 1 ; sh:minLength 1 ] ;
  sh:property [ sh:path flow:value ; sh:datatype xsd:string ; sh:minCount 1 ; sh:maxCount 1 ] .
|}
