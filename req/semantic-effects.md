# Native semantic effect declarations

Status: implemented surface grammar; runtime interpretation is consumer-owned.

Rune carries semantic recall and elevation as closed declarations on executable
`state` and `machine` nodes. They are not `(context ...)` grounding tags and
they do not lower into Rune's actor IR. A consumer reads them from the validated
`rune-source` echo and freezes them in its own content-addressed execution
contract.

```rune
(semantic-read
  (semantic-key "architecture.workspace")
  (tags architecture workspace)
  (purpose "recall the current workspace architecture")
  (required true)
  (limit 16))

(semantic-elevation
  (semantic-key "architecture.workspace")
  (tags architecture workspace)
  (scope workspace))
```

Both declaration bags are closed. Every listed child occurs exactly once.
`semantic-key` is non-empty and at most 512 bytes. `tags` is a sorted, unique
list of at most 64 values matching `[a-z0-9][a-z0-9._:/-]*`; the list may be
empty. `purpose` is non-empty
and at most 128 bytes. `required` is `true` or `false`; `limit` is an integer
from 1 through 256; and `scope` is `workspace` or `room`.

`semantic-read` is permitted on an executable `state` or `machine`.
`semantic-elevation` additionally requires an explicit
`(epistemic-tier maybe)` on that same node. Explicit authorship is intentional:
inherited tier is a consumer projection and must not make a runtime write
authority appear implicitly. Gates and signals cannot carry either declaration.
Duplicate declarations are rejected rather than interpreted first-wins.

Scry validates only this closed authoring surface. It does not select claims,
read storage, derive candidates, publish memory, or infer a no-candidate branch.
Those effects remain the runtime consumer's responsibility.
