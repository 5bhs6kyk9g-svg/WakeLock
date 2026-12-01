# Second review of `audit/reliability` (before any merge)

**Status:** code-reviewed and syntax-checked: all 16 Swift files parse. It is **not compiled or run**, and it is **not merged**. `main` and `release/v1.0-overnight-pass` remain the working, overnight-tested version.

## Verdict
The four fixes are logically sound. Every symbol they use exists on the branch: `Reconciler.defaultLead`, `Ledger.dismissedWindows` (var), `ArmedOccurrence.isTest/start/end`, `Reconciler.secondKey`. They match existing patterns. **Merge only after the gate below passes.**

| Fix | Assessment |
|---|---|
| Reconciler step 4: a ringing or running occurrence is no longer kept if its window was ended with I'M UP | Correct. `imUp()` calls `reconcile(reason: "after I'M UP")` at the end, so the duplicate copy is cancelled right after the press. Nothing else changes for mornings that weren't dismissed. |
| Reconciler step 5: `heldElsewhere` stops a second copy of the same fire seconds | Correct for the key-changed case. Side effect: during that edge-case morning, the *new* occurrence's health reads "partial", because some dates are held by the old copy. That's cosmetic, short-lived and only in this rare case. Acceptable. |
| `stateLoaded` / `ensureStateLoaded()`: no cancel or arm before saved state is readable | Correct and conservative. The worst case is a skipped reconcile, retried on the next launch or foreground. `imUp()` still runs on stale state, which is intended. |
| `imUp()` no longer gives up when AlarmKit's list can't be read; a failed verify read is no longer counted as success | Correct. Strictly safer than before. |
| Limit handling: never roll back a sequence that's running or imminent; `primaryKey` is now "next morning not yet started" | Correct. |
| Emergency disarm keeps `dismissedWindows` | Correct. |

## Optional hardening (not implemented, needs a compiler)
- Inside `imUp()`, also cancel the alarms of any other ledger occurrence whose window overlaps the target's window, instead of waiting for the reconcile that follows. The current code is already correct; this would only close the few-second gap if that reconcile exits early (e.g. `paused`).

## Merge gate (on the Mac)
1. `git checkout audit/reliability && swift test`: all 37 tests (34 existing + 3 new) must pass.
2. Do an Xcode device build with no new warnings.
3. On the device, repeat:
   - TESTING.md D1 and D2
   - a Quick test with I'M UP
   - one change to duration while armed (not ringing)
   - an overnight run
4. Only then merge into `main`, keeping `release/v1.0-overnight-pass` untouched as the fallback.
