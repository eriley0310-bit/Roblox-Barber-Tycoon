# Testing

## What has actually been done
- **No Roblox Studio or Luau toolchain was available** in the authoring environment (an attempt to fetch the Luau analyzer
  was blocked), so **nothing has been executed, type-checked or linted**. The code was reviewed by reading only.
- Treat every item below as **NOT RUN** until you tick it.

## Automated (pure logic) - NOT RUN
`require(game.ServerScriptService.Server.Tests.UnitTests).Run()` in the server command bar during Play.
Covers: Format, Validate, TableUtil, Signal, Migrations, DefaultData, config consistency.

## Manual checklist - Phase 1 (all NOT RUN)

| # | Scenario | Expected |
| --- | --- | --- |
| 1 | New player joins | Gets a plot + shop, $500, HUD shows $500 / 2.0 stars / Startup Barber, spawns in front of shop |
| 2 | Returning player joins | Same cash and ledger as at last leave |
| 3 | Open/close via podium prompt | Sign toggles OPEN/CLOSED, HUD status and toast update |
| 4 | Open/close via HUD button, `O`, controller `Y` | Same result |
| 5 | Another player triggers your podium prompt | Rejected with "Only the shop owner..." toast |
| 6 | Spam the toggle | Rate limited, no crash |
| 7 | Studio API access disabled | Warning in Output; in-memory data; game still playable |
| 8 | Simulated load failure (live) | Player kicked, no data written |
| 9 | Leave then rejoin quickly | Waits on session lock, then loads; no data loss |
| 10 | Server shutdown with players | Data saved within BindToClose window |
| 11 | 8 players join | Each gets a distinct plot around the ring, each spawns facing its own shop; the 9th is kicked with a message (needs Server Size 8) |
| 12 | Player leaves | Shop destroyed, plot freed, next joiner can use it |
| 13 | Mobile emulator | HUD scales, buttons >= 48px, nothing off-screen |
| 15 | Scenery after pressing Play | Plots in a circle facing a central plaza (paths, benches, trees, fountain, 4 equipment shop buildings), ring road with sidewalks and crossings, forest and hills outside the ring, no ground flicker. **RUN 2026-12-14: pass** (screenshots) |
| 16 | Scenery on a low-end phone / emulator | Acceptable framerate; if not, reduce `WorldConfig.Forest.Rows` and `Hills.Count` |
| 14 | Economy via command bar (`EconomyService.Spend/Earn`) | Negative/zero/fractional/NaN rejected; insufficient funds rejected; duplicate key rejected; ledger entries have unique ids |

## Required scenarios not yet applicable
Haircut disconnects, duplicate service payment, station/customer claim races, pathfinding failure, furniture blocking,
employee removal, campaign expiry: arrive with Phases 2-5.
