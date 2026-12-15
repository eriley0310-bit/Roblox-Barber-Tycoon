# Game Design (summary of the master specification)

**Vision:** a 3D barber shop ownership simulator. Players physically operate, customise and manage a business rather than
standing on purchase buttons.

**Pillars:** Ownership, Progression, Strategy, Immersion, Customization, Satisfaction, Accessibility.

**Core loop:** customers discover the shop -> enter -> request a service -> wait -> are served by the player or an
employee -> pay/tip -> review -> player earns money, XP, reputation -> reinvest (equipment, staff, marketing, renovation)
-> more demand -> unlock services, expansions, locations.

**Start state:** $500, one chair, one mirror, one workstation, basic tools, small waiting area, basic services, starting reputation.

## Phase map
| Phase | Content | State |
| --- | --- | --- |
| 0 | Planning and architecture | Done (these docs) |
| 1 | Data, economy, plots, shop generation, ownership, HUD, open/close | Done, verified in Studio (M0) |
| 2 | Customer FSM, queue, stations, haircut minigame, payments | Done, verified in Studio (M1) |
| 3 | Equipment catalog, build mode, persistent layout | Done, verified in Studio (M2); touch and gamepad not yet checked |
| 4 | Employees | Planned |
| 5 | Advertising | Planned |
| 6 | Reputation, reviews, pricing, cleanliness, retail, dashboards | Planned |
| 7 | Ranks, expansions, achievements, locations, franchise | Planned |
| 8 | Multiplayer, polish, audio, mobile/accessibility | Planned |
| 9 | Release preparation | Planned |

The full feature list (services, employee roles, ad types, rank names, UI screens, etc.) is the original master prompt;
data already encoded from it: services (`ServiceConfig`), ranks (`RankConfig`), starting loadout (`ShopConfig`).

## Assumptions
- Shops are plots on a shared street (up to `PlotCount` players per server).
- Shop open/closed state is not persisted; shops start closed each session.
- Whole-dollar currency only.
- No audio/animation assets exist yet; an asset registry will be added with Phase 2 and unavailable IDs listed there, never invented.
