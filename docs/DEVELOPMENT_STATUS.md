# Development Status

**Current milestone:** M1 (Phase 2 - Customers & Haircuts): code written, **not yet synced or run in Studio**
**Data schema version:** 1 (unchanged; M1 adds no saved fields)

## Verified in Studio (M0 playtest, Phase 1 code)
- Server boots; 9/9 unit tests passed.
- Player gets Plot_1 and spawns in front of it; HUD shows $500, 2.0 stars, rank, SHOP CLOSED.
- O key opens the shop (toast + HUD switch to SHOP OPEN). Shop exterior and interior render.
- DataStore unavailable (place unpublished): in-memory fallback used. **Persistence not verified.**

## Written for M1, not yet run
- Spawn now faces the shop (PlotService fix for M0 finding).
- ShopService: markers (entrance, desk, sidewalk), ShopReady/ShopRemoving signals, owner-only prompt tagging.
- StationService (atomic chair reservation, barber claim, owner-only Start Haircut prompt).
- QueueService (FIFO over waiting seats).
- CustomerRig (pooled R15 rigs from HumanoidDescription, hair sections, overhead UI, animations read from Animate).
- NpcMover (pathfinding with retries, stuck detection, direct-walk and snap fallbacks).
- CustomerService (12-state validated FSM, demand-driven arrivals, population caps, greeting, queue dispatch,
  patience/walkouts, tutorial customer, collision groups).
- HaircutService (server-owned sessions, tool/timing validation, exactly-once payment + tip via idempotency keys,
  satisfaction/stars/review, reputation, cancel on leave/respawn/timeout/customer gone).
- ReputationService (single writer of Reputation).
- TutorialService (steps 1-4: open shop, greet, first haircut, get paid) + GetTutorial remote.
- Client: HaircutController (tool tray, timing bar, keyboard/gamepad/touch), TutorialController (card + highlight),
  PromptController (hides other owners' prompts), HUD toggle migrated to the Input Action System.
- Studio-only TestBridge (`ServerStorage.BarberTestBridge`) and 6 new unit tests (15 total).

## Detailed shop building (verified in Studio playtest)
- `src/server/Builders/`: `BuildKit` (part/text/light helpers), `ShopProps` (reusable furniture and fixtures),
  `ShopBuilder` (full building layout). Style palette and fonts: `src/shared/Config/ShopStyleConfig.luau`.
- Exterior: brick facade with stone cornice, parapet and pediment; framed shop windows with gold lettering; open
  glass double doors and canopy; striped awnings; lit sign board with owner name; neon blade sign; spinning barber
  poles; lanterns, planters, bench, A-frame; rooftop AC/vents/hatch; back door, gutter, dumpster.
- Interior: checkered floor, wainscoting, navy accent wall, crown moulding, neon sign, posters, clock, price board
  (owner's real services and prices), product shelf, coat rack, barber chair, vanity with bulb lights, tool cart,
  pendant, ceiling fan, recessed lights, armchairs, side tables, TV, rug, wash station, staff door, reception desk.
- Client `AmbientController` spins barber poles and fans locally (within 160 studs).
- Measured: 716 parts, 11 lights per shop. Customer loop and 3-seat queue re-tested: all paths found on the first
  try, no teleport fallbacks.
- Known: the price board is drawn when the shop is built; it won't change until price editing exists (M6) and calls a refresh.

## Hair v3 + fade haircuts (verified in Studio playtest)
- The top is a copy of the head's own mesh (cloned at runtime, face texture cleared), lifted and enlarged a
  little. Sides, back and beard are ~0.1-head-unit "pixel" tiles wrapped round the head's rounded-square outline
  (corner radius 0.22, measured visually), so hair hugs the head instead of boxing it. Side tiles thin toward
  the face. Styles: TexturedFringe, Curly, Crop, Quiff, Spiky, Long (tops modelled on textured low-taper looks).
- Runtime CSG on the head mesh does not work ("Non-manifold mesh part"), hence tiles.
- ~150–200 hair parts per customer. Not yet profiled on mobile.
- Fades: `HaircutConfig.Fades` shapes (by height and/or distance from the ear) set each tile between the
  section's longest cut (first pass) and its shortest cut. Short tiles turn see-through so the skin shows.
  `HaircutConfig.ServiceFades` maps services to fades.
- New starting services: Low Taper Fade ($20) and Burst Fade ($24). Their stages end with a razor pass to skin.
- About half of customers arrive with an existing fade (`CustomerConfig.Appearance.ArrivalFades`).
- Checked in playtest: fades by screenshot for every fade service; full visit loop served and paid correctly
  for customers with arrival fades; unit tests 15/15.

## Customer look (verified in Studio playtest)
- `src/server/Npc/HairStyles.luau`: hair made of rounded pieces (Sphere SpecialMeshes, no asset ids) that
  fit the R15 head. Five styles (Classic, Swoop, Spiky, Curly, Long) plus a shared beard. Each piece belongs to a
  haircut section. Cutting blends pieces toward a short shape or hides loose tufts below `DefaultMinLength`,
  and a fixed stubble layer stays, so clipper/trimmer cuts read as a buzz.
- `src/server/Npc/CustomerDetails.luau`: shoes with soles, belt and buckle, collar, chest pocket, eyebrows, and
  optional glasses (20%) and watch (30%) (`CustomerConfig.Appearance`). The model's `HairStyle` attribute names its style.
- Haircut minigame: each step names its tool, and the tray shows "STEP n" badges plus an outline on the needed tool.
- Customer loop and 15/15 unit tests re-run after the change.

## Blocked on user (Studio)
1. Plugins > Manage Plugins > Rojo: allow script injection, then connect Rojo to `localhost:34872`.
2. Workspace > `PlayerScriptsUseInputActionSystem` = Enabled (scripts cannot set it).
3. Publish the place + Game Settings > Security > Enable Studio Access to API Services (for persistence tests).

## Known limitations / risks
- None of the M1 code has executed yet: expect first-run fixes (sit heights, hair placement, path quality).
- Barber is frozen during a cut via WalkSpeed/JumpHeight = 0; revisit if the Character Controller Library is adopted.
- Client reports hit accuracy (0..1); server caps timing and too-fast sessions, so a cheat only improves tips/rating, never price.
- Tutorial greet window is 180 s; tutorial customer never walks out.
- Shop visuals are primitive placeholders. Scenery only exists at runtime.
- `Players.MaxPlayers` must be set manually (<= `PlotCount`).

## Important paths
- Server entry: `src/server/Bootstrap.server.luau` (service order there)
- Services: `src/server/Services/`, NPC helpers: `src/server/Npc/`, dev tools: `src/server/Dev/`
- Client entry: `src/client/Bootstrap.client.luau`
- Config: `src/shared/Config/`

## Next tasks
1. Sync via Rojo, playtest M1 with TestBridge + screenshots: full customer loop, queue, walkout, double-pay attempt,
   two customers one chair, leaving mid-haircut, closing mid-flow, second player cannot greet/start.
2. Fix first-run issues, then M2 (equipment store, build mode).
