type refusal = {
  ordinal : int;
  detail : int;
  row : int;
  expected : int64;
  actual : int64;
}

type authorized_success = {
  image : string;
  runexe : string;
  runetc : string;
  admission_work : int64;
  execution_work : int64;
  semantic_memory : int64;
}

type authorized_outcome =
  | Authorized_success of authorized_success
  | Authorized_refusal of {
      refusal : refusal;
      runexe : string option;
      runetc : string option;
    }

val execute_authorized :
  plan:string ->
  program_capability:Program_resource_constructor.instantiated ->
  input:string ->
  authorized_outcome
