# Economy

All numbers are preliminary. Tune them in `src/shared/Config` (`EconomyConfig`, `ServiceConfig`, `RankConfig`).

## Rules enforced by EconomyService
- Amounts must be finite whole numbers in `[1, MaxSingleTransaction]`.
- Categories must be listed in `Constants/TransactionCategories`.
- Spending requires sufficient cash; a failed spend changes nothing.
- Optional idempotency keys make a repeated payment (`DuplicatePayment`) a no-op.
- Every change writes a ledger entry with a unique `TX-<guid>` id (last `MaxLedgerEntries` persisted).
- Only the server calls Spend/Earn; no remote accepts an amount.

## Starting values
- Cash $500, reputation 40/100 (2.0 stars), rank 1.
- Starting services: Basic Haircut ($15), Buzz Cut ($12).

## Balance targets (to validate in playtesting; not yet measured)
| Milestone | Target |
| --- | --- |
| First customer served | ~1 minute |
| First meaningful upgrade | ~5 minutes |
| First employee | ~15-25 minutes |
| First major expansion | ~45-90 minutes |

At $12-15 per cut, a first $60-100 upgrade needs roughly 5-8 customers; customer pacing is defined in Phase 2.

## Recovery
Basic services are always unlocked and never depend on purchasable equipment, so a player at $0 can still earn.

## Planned demand model (Phase 2+)
`Demand = Base x Reputation x Marketing x Location x Pricing x Event`, each multiplier clamped, and kept separate
from physical capacity so over-demand produces waiting/lost customers rather than unlimited NPC spawning.
