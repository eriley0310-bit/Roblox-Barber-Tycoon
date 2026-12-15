# Testing

## What has actually been done
- Unit tests run in Studio during Play (21/21 on 2026-12-14). Manual rows below say RUN with a date when checked;
  anything without one is NOT RUN.
- Gameplay tests are driven through the Studio-only `ServerStorage.BarberTestBridge` (see CLAUDE.md).
- Studio playtests with API access use the live DataStore, so test runs change the tester's real save.

## Automated (pure logic)
`require(game.ServerScriptService.Server.Tests.UnitTests).Run()` in the server command bar during Play.
Covers: Format, Validate, TableUtil, Signal, Migrations, DefaultData, config consistency, stage plans, satisfaction
and business maths, customer state machine, tutorial config, hair strands/fades, plot ring layout, equipment maths, furniture placement
and saved-layout cleanup.

## Manual checklist - Phase 1 (NOT RUN unless marked)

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
| 10 | Server shutdown with players | Data saved within BindToClose window, including the last player to leave (run in Studio 2026-12-14: pass) |
| 11 | 8 players join | Each gets a distinct plot around the ring, each spawns facing its own shop; the 9th is kicked with a message (needs Server Size 8) |
| 12 | Player leaves | Shop destroyed, plot freed, next joiner can use it |
| 13 | Mobile emulator | HUD scales, buttons >= 48px, nothing off-screen |
| 15 | Scenery after pressing Play | Plots in a circle facing a central plaza (paths, benches, trees, fountain, 4 equipment shop buildings), ring road with sidewalks and crossings, forest and hills outside the ring, no ground flicker. **RUN 2026-12-14: pass** (screenshots) |
| 16 | Scenery on a low-end phone / emulator | Acceptable framerate; if not, reduce `WorldConfig.Forest.Rows` and `Hills.Count` |
| 14 | Economy via command bar (`EconomyService.Spend/Earn`) | Negative/zero/fractional/NaN rejected; insufficient funds rejected; duplicate key rejected; ledger entries have unique ids. **RUN 2026-12-14: pass** (via TestBridge Earn/Spend) |


## Manual checklist - M1 customers & haircuts (edge cases, RUN 2026-12-14 unless noted)
Starter shop has 1 chair and 3 waiting seats; customer cap = stations + chairs + 2 = 6.

| # | Scenario | Expected | Result |
| --- | --- | --- | --- |
| 1 | Full visit: arrive, greet, seat, haircut, pay, review, leave | Paid once (+tip), reputation moves, customer despawns | Pass ($15/$16 paid, ledger +1 per payment) |
| 2 | Spawn 8 customers at once | Only 6 exist | Pass (7th/8th refused) |
| 3 | Two customers want the one chair | Exactly one reserves it, the rest queue | Pass |
| 4 | Queue full | Extra customers go home ("TooBusy"); new arrivals turned away at the door | Pass |
| 5 | Chair frees up | Head of queue (first to join) gets it; newcomers join at the back | Pass |
| 6 | Patience runs out (`SetPatience` 3 s) | Queued customers leave, -0.6 reputation each; seated customer drains at half speed; chair, prompt and queue cleared | Pass |
| 7 | Close the shop mid-flow | Running haircut finishes and pays; customers already inside are served; new arrivals turn back | Pass |
| 8 | Character reset mid-haircut | Session cancelled when the old character is removed (~5 s); movement restored; customer stays seated; haircut can restart | Pass |
| 9 | Owner leaves mid-haircut (Kick) | Shop destroyed, customers despawned, no warnings or errors | Pass |
| 10 | Second player tries to greet / start / open another owner's shop | Refused; other owners' prompts hidden | NOT RUN: needs Test > Clients and Servers, 2 players. Server checks read in code |
| 11 | Double payment: same idempotency key twice; replay Hit/Skip/Cancel after the cut | Second payment `DuplicatePayment`; cash, ledger and served count unchanged | Pass |
| 12 | Bad amounts (0, -5, 1.5, NaN, 1e12, inf) and overspend | `InvalidAmount` / `InsufficientFunds` | Pass |
| 13 | Client exploits (wrong/old session ids, junk values, 40-hit burst, Skip on required steps) | Ignored, rate limited, no errors | Pass (fake-player agent run) |

## Manual checklist - M2 equipment store (RUN 2026-12-14 unless noted)

| # | Scenario | Expected | Result |
| --- | --- | --- | --- |
| 1 | Click GEAR on the left rail | Store pops open with Cutting / Styling tabs, one row per tool at LV 1/3 | Pass |
| 2 | Buy a tool you can afford | Cash drops by the price, toast, row shows the next level and price | Pass (Clippers Pro, $350) |
| 3 | Buy a tool you can't afford | "You don't have enough cash" toast above the store, nothing changes | Pass |
| 4 | Buy past level 3 | `EquipmentMaxed`, row shows flat MAXED! | Pass (Clippers Elite with a real click; clicking MAXED! changes nothing) |
| 5 | Haircut with an upgraded tool | That tool's stages have a wider zone and slower bar; other stages unchanged | Pass (Pro 0.364 vs 0.28; Elite 0.448, sweep 2.38 s) |
| 6 | Rejoin after buying | Levels kept | Pass (stop and restart Play) |
| 7 | Phone size / gamepad | Store fits and can be used | Rail on a phone: pass (lifted above the shop card). Store on a phone, gamepad: NOT RUN |

## Manual checklist - M2 build mode (RUN 2026-12-14 unless noted)

| # | Scenario | Expected | Result |
| --- | --- | --- | --- |
| 1 | Press B or the BUILD square | Overhead camera, roof hidden; bottom panel with the catalog; grid and red no-build areas on the shop floor | Pass (screenshots) |
| 2 | Pick Waiting Chair, aim at the floor | Box snaps to the grid, lime when free, red when blocked; R turns it | Pass (real mouse moves, seen on screen) |
| 3 | Buy a chair / a second station | Cash drops, toast, item appears, station or seat usable | Pass |
| 4 | Place on the entrance, staff door or another item | Refused, nothing charged | Pass |
| 5 | Move an item with a turn | Item rebuilt at the new cell | Pass |
| 6 | Sell an item / the last station | +50% refund / `FurnitureLastOne` | Pass |
| 7 | Edit while the shop is open or has customers | `FurnitureShopBusy`, nothing changes | Pass (open) |
| 8 | Rejoin after editing | Layout kept | Pass (stop and restart Play) |
| 9 | Open with the extra chair | Customers use it; cap = stations + chairs + 2 | Pass (7) |
| 10 | Real mouse clicks | Click on a blocked cell does nothing; click on a free cell buys there; click an item selects it (highlight, MOVE / SELL $45); MOVE then click moves it; SELL refunds | Pass (2026-12-14, overhead camera held by the test) |
| 10b | Touch, gamepad, phone size | Same with tap + PLACE, and A / Y / B | Phone size (Galaxy A06): pass, panel clear of the shop card, room fits above it. Touch, gamepad: NOT RUN |
| 11 | Station placed mid-room | Customers and barber still reach it | Customer: pass (walked in and sat, cell (1, 6)). Barber haircut there: NOT RUN |
| 12 | Move the welcome desk | Customers check in at its new spot | Pass (cell (1, 6)) |
| 13 | Click the shelf, then the lamp (floor under it) | Selected with MOVE / BACK only; MOVE + click moves it; kept after rejoin | Pass |
| 14 | Leave build mode | Player's camera and view back, roof and ceiling lights shown, grid gone | Pass |

## Required scenarios not yet applicable
Pathfinding failure, employee removal, campaign expiry: arrive with Phases 4-5.
