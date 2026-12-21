# Animation plans

| # | Plan | Severity | Status |
| --- | --- | --- | --- |
| 001 | Make window presence motion visible and controlled | HIGH | DONE |

Recommended order:

1. Plan 001 is implemented and verified. A compositor restart is required for
   the built binary to become the active eswm process.

Plan 001 depends on the eswm compositor source and Kit's installer being
updated together. The current live eswm configuration can be used for a feel
check before rebuilding the compositor.
