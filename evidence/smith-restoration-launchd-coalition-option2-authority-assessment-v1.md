# Smith restoration containment — Option 2 launchd/coalition authority assessment v1

Verdict: **DESIGN-ONLY HOLD / OPTION 2 NOT YET A BOOLEAN CUSTODY AUTHORITY**.

This assessment does not invoke `launchd` or `launchctl`, install a job, execute a
fixture, revise acquisition law, or authorize restoration work. It identifies the
minimum host-bound evidence that Option 2 would require and the conditions that force
Option 3.

## Bound local platform evidence

Host: macOS `26.6.2`, build `25G83`, SystemVersion.plist SHA-256
`6151cb883e5b48d43a33d4d41956405a1cd502e0c8622319388d943e2cb804a1`.

- `/usr/share/man/man5/launchd.plist.5`, SHA-256
  `1c5f5041c1d3492988bfa6f9dc6d969dfd072d20af2703c28d9a8f6ed6aaadcb`;
- `/usr/share/man/man1/launchctl.1`, SHA-256
  `cf8752dd8eb8c3370c7d03b333430aa68a665c907c475ea407cb1b6542083ae2`;
- SDK `sys/event.h`, SHA-256
  `435ed8fe99ae70c19404c3da14be6e2d217686ac256aed3b5df721b353dbb350`;
- SDK `kern/kcdata.h`, SHA-256
  `31c363afcef4994f1da27847221cb007e75002d2081d4d9c10b83c97fd398f90`;
- SDK `sys/syscall.h`, SHA-256
  `82f226f3d33f8afbef34c60e00c178b71ba3aef0e31626e25b36fdf431c2df54`.

The public launchd law is narrower than the required custody law:

1. `AbandonProcessGroup=false` makes launchd kill remaining processes with the
   **same process-group ID** when the job dies. It does not claim descendants that
   call `setsid` or `setpgid`, nor does it state a coalition-wide kill guarantee.
2. launchd domains manage service execution policy and Mach bootstrap namespaces;
   the manual does not define them as resource or process-containment domains.
3. `launchctl kill` sends a signal to the service if running. It does not promise a
   recursive descendant kill or an empty-coalition completion barrier.
4. `launchctl print` is explicitly “NOT API”; its structure must not be relied upon.
   `procinfo` is diagnostic-only and must not be relied upon in production.
5. SDK headers expose coalition identifiers and diagnostic snapshot structures, and
   list coalition syscalls, but do not expose a supported public create/adopt/list/
   kill-and-wait API with the required semantics.

Therefore a plist plus `bootout`, `kill`, `print`, `procinfo`, `ps`, or endpoint
inventories cannot algebraically prove complete launchd-coalition custody.

## Minimum evidence for an Option 2 successor

Before Option 2 could receive DESIGN GO, a candidate-blind packet would have to freeze:

1. **Exact job authority.** Content-addressed plist, absolute program and arguments,
   unique label and domain, `AbandonProcessGroup=false`, `KeepAlive=false`, no demand
   sockets/Mach services, finite nonzero `ExitTimeOut`, fixed working/root/stdout/
   stderr paths, fixed environment, user/group, umask, limits, sandbox profile, and
   exact OS/launchd/launchctl/platform binary and dependency closure.
2. **Exact membership authority.** A supported platform primitive that assigns the
   root and every fork/exec descendant to one immutable containment identity before
   any child instruction or effect, reports membership without PID-reuse ambiguity,
   follows `setsid`, `setpgid`, double-fork, exec, reparenting, and parent exit, and
   cannot be escaped or joined by an unrelated process.
3. **Exact kill-all authority.** One bounded operation that prevents new members,
   signals every member including TERM-ignoring descendants, escalates to KILL, and
   returns only after the containment identity is empty and unreusable. A launchctl
   command exit alone is not this barrier.
4. **Exact observation authority.** Complete, bounded, content-addressed event and
   membership records from the same authoritative primitive, including fork, exec,
   membership transition, signal, exit, reap, timeout, and final-empty proof. `ps`
   snapshots and undocumented `launchctl print` text are supplementary only.
5. **Effect confinement.** Before kill-all completes, every member must be unable to
   write outside the fixed root, create network/IPC/Mach endpoints, or retain a
   capability that outlives the containment identity. Killing later cannot undo an
   escaped effect.
6. **Neutral executable qualification.** On the exact host closure, run only frozen
   inert fixtures covering: same-group fork; `setpgid`; `setsid`; double-fork;
   parent-exits-first; rapid fork/exit; exec; TERM ignore; held stdout/stderr;
   concurrent fork at stop; deadline; denied effects; supervisor exception; and
   restart prevention. Repeat exact behavior, kill every mutant that drops a member
   or completion barrier, and seal all raw evidence. No restoration acquisition may
   supply the proof of its own custodian.
7. **Atomic cleanup and rollback.** Any bootstrap/start/attach/stop/evidence failure
   must leave the job absent, restart disabled, containment empty, all readers and
   descriptors closed, fixed-root effects fully scanned, and prior authority bytes
   unchanged.

## Veto criteria

Option 2 remains HOLD if any proposed proof:

- equates a launchd job with a documented coalition-wide kill boundary;
- relies on process-group cleanup while admitting `setsid` or `setpgid`;
- uses private/undocumented coalition SPI or raw syscall numbers as public authority;
- relies on `launchctl print`, `procinfo`, `ps`, polling, or PID-only identity for
  complete membership or final emptiness;
- permits stop/bootout/kill to return before a stable no-new-members and empty-state
  barrier;
- cannot prove cleanup after the supervisor itself fails;
- observes escaped effects only after they happen;
- requires unbounded privilege or ambient system-domain mutation; or
- is qualified by the Smith build/restoration acquisition it is intended to guard.

## Mu decision facts

On the bound public macOS evidence, launchd alone does not close the Boolean custody
requirement. Option 2 is viable only if Apple supplies a supported, host-bound
membership plus kill-and-wait primitive with the properties above, or if a stronger
effect-confinement law makes process escape nonauthorizing and harmless.

If complete descendant membership, non-escapable effects, and atomic kill-all/empty
proof remain required and no supported primitive exists, **Option 3 is forced**: use
a VM/container boundary whose lifecycle, resource namespace, network/filesystem
authority, kill-all operation, and destroyed/empty terminal state are explicit and
independently qualifiable. A passing launchd experiment without those authorities is
useful evidence, not a Boolean guarantee.
