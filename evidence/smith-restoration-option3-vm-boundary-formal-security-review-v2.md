# Smith restoration Option 3 VM boundary — formal/security review v2

Verdict: **DESIGN HOLD / TEST CLOSED / NO EXECUTION**.

## Exact subject

- successor commit: `7ab369d275283b3448b76071e7293b36a967d2ed`;
- design SHA-256:
  `99f4fe10e5e2b2e18c40c34590d03c10a300e6302b68d527f9c0101ba9875b74`;
- independent TEST charter SHA-256:
  `d8801fc4eebb95473f4b31c85cce03327f26d6dd581bca4d5bb1fc4a3337a78a`;
- FSM SHA-256:
  `3d14c2537ed988e5bfa8ad9cb8355e26246c31ae451d9cf6a6a8057e2bb5a156`;
- design self-check SHA-256:
  `372ac7efc5676e3803a5519d8bf9bd12dfa562f55135ff8c1d247505210480aa`;
- predecessor independent HOLD:
  `5403196a4588f3d77e0b33ebe6b2709949e7db64` / SHA-256
  `a1dca570aa51ea9cdb1ece925d5a78606ab6c0629a3289798fb8356f7bd49440`;
- public VZ header authority `VZVirtualMachine.h` SHA-256:
  `7a3f24cc0e9e622c0da0c507a755190749a79ee7e139d6c8b77b12ee760ce46f`.

The successor materially closes the prior effect-channel inventory, PID1/cgroup and
capability boundary, candidate-blind escape/resource fixtures, thirteen-role offline
artifact custody, and fail-closed quarantine nonclaim. Three exact authority blockers
remain.

## J1 — the closed byte vocabulary is not closed

Section 1 requires decoders to check a declared length immediately after magic and
version, but the displayed `VMA1`, `VMC1`, `VMF1`, `VMR1`, `VMS1`, `VMO1`, and `VMQ1`
layouts contain no declared-length field. An encoder following the record equations
and a decoder following the mandated order cannot agree.

`Id32` is also ill-typed: it applies `Bytes(len(domain))` and then appends
`ASCII(domain)`, although `Bytes(n)` was defined as a framing operation over `n` exact
bytes, not over an integer. The domain must have one exact frame equation.

Finally, `DeviceRows`, `FileRows`, and the exact VM bounds record have no member byte
schemas, legal tags, ordering, uniqueness, or maxima. `VMR1.observed` and `.limit` do
not have a total meaning per reason/fixture. Consequently `ConfigurationId`,
`BoundsId`, `VMO1`, `ExpectedRowId`, and downstream evidence IDs are not mechanically
derivable by two independent encoders. H4 is not closed and the expected corpus cannot
freeze.

## J2 — normal stop and destructive stop are conflated

The sole event tag 7 is `stop-callback`. The PASS sequence contains tag 7 after normal
guest poweroff, while the forced-stop sequence also uses tag 7 for destructive stop.
The public VZ authority exposes different facts:

- `guestDidStopVirtualMachine:` reports that the guest turned itself off; and
- `stopWithCompletionHandler:` completes a destructive host stop and returns nil only
  when that stop succeeds.

One event tag cannot prove which authority occurred. A normal guest-stop delegate is
not the destructive kill-all theorem, and a destructive stop error cannot be rewritten
as a normal stop. The registry needs distinct tags, exact callback/state collision
order, legal sequences, and receipt fields for guest-stop delegate, destructive-stop
request, destructive-stop completion/error, and the independently read exact
`VZVirtualMachineStateStopped` state.

## J3 — watchdog intervention does not bound a failed controller

The watchdog can request controller termination but has no VM stop capability. The
design explicitly says it cannot claim the VM stopped. If the controller hangs or
crashes before a successful stop callback plus exact Stopped-state read, the VM may
remain live, continue consuming its bounded CPU/memory, and continue writing its
bounded disk/serial channels until external human recovery. Quarantine correctly
prevents false PASS, but it does not satisfy the wall deadline, teardown, or kill-all
custody requirement.

A successor must freeze one supported external lifecycle authority that remains valid
after controller failure and can request destructive stop, wait for completion, read
exact Stopped state, close/drain effects, and prove terminal quiescence. If the public
VZ object cannot be safely controlled across processes, the controller itself must be
inside a separately supervised boundary whose termination has a public VM-destruction
guarantee. Lacking either proof, watchdog timeout is permanent quarantine and Option 3
cannot claim bounded teardown.

## Preserved closures and vetoes

The following design direction remains sound and must not be weakened:

- exactly three guest-to-host effects: bounded output disk, fixed terminal serial,
  bounded diagnostic serial; serial is nonauthorizing and output is the sole semantic
  artifact channel;
- immutable read-only root/input, fixed-size output, absent network/share/socket/
  entropy/Rosetta/passthrough devices;
- PID1-only cgroup authority, dropped workload identity/capabilities, `no_new_privs`,
  seccomp, namespaces, and independent host maxima;
- positive pre-stop canaries plus post-Stopped effect silence;
- all thirteen artifact roles with offline source/license/build-or-exception custody;
- uncertainty and evidence overflow reach quarantine only, never PASS; and
- no Docker substitution or candidate-derived expectation.

DESIGN remains HOLD if any successor infers a byte schema, reuses one stop event for
two authorities, treats controller death as VM death, allows the watchdog to assert
Stopped without observing the public completion/state facts, or converts quarantine
into delayed PASS.

## Mu gates

The existing sponsor decisions remain necessary but cannot waive J1--J3:

1. accept the exact macOS/Virtualization.framework, Linux kernel, guest init, and
   filesystem/toolchain set as TCB;
2. approve all thirteen offline artifact sources, licenses, signatures/build
   provenance or exact exceptions, storage, and revocation policy;
3. approve the exact bounds record and dev-only versus later production scope;
4. approve the controller/watchdog lifecycle architecture only after it supplies an
   independent kill-all authority under controller failure; and
5. authorize candidate-blind corpus work only after the byte algebra and stop-event
   authority are exact.

No provisioning, VM, image, download, Docker query, build, acquisition, snapshot,
expectation corpus, candidate, implementation, admission, release, or production
action occurred. A successor requires fresh independent review.
