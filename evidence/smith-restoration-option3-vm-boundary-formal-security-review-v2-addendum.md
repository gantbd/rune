# Smith restoration Option 3 VM boundary — formal/security review v2 addendum

Verdict remains **DESIGN HOLD / TEST CLOSED / NO EXECUTION**.

This addendum binds formal/security review commit
`d4942c9524e566b7a9fbda3dc4b25ab537a4792b` and exact subject
`7ab369d275283b3448b76071e7293b36a967d2ed`.
It records one additional independent blocker found while reconciling the separate
oracle review `318602dc8e71435f699c98479e3b5e2b6e915c1c` / SHA-256
`dadb84df2fe4a5399c3cb12fdf4addca8b0b3b8936100f94c017fb9967488bcc`.

## J4 — qualification success and operational quarantine are conflated

Fixtures 2--10 are intended to prove positively that double-forked, `setpgid`,
`setsid`, exec, held-serial, channel-free, CPU-active, delayed-output, and post-stop
canary activity cannot survive destructive stop plus exact `Stopped`. Yet their
expected `VMR1` outcome is `QUARANTINED`, the same outcome used for stop error, state
error, callback disagreement, watchdog intervention, and other uncertainty.

The event trace may show a successful forced stop, but the outcome algebra cannot
distinguish “the adversarial operational fixture was deliberately quarantined and the
boundary proof passed” from “the boundary is uncertain and qualification failed.” A
successfully observed neutral qualification row needs a distinct qualification verdict
or an exact two-level record: operational disposition plus independent TEST result.
Only the latter may advance the TEST FSM. An uncertain quarantine has no success edge.

This condition is additive to the original review's codec, stop-event, and watchdog
blockers. No Mu receipt may waive it. No provisioning or execution occurred.
