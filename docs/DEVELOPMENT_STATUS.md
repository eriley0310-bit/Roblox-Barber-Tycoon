# Development Status

**Current milestone:** M1 (Phase 2 - Customers & Haircuts): done and playtested in Studio; next is M2 (Phase 3 - equipment store, build mode)
**Data schema version:** 1 (unchanged; M1 adds no saved fields)

## Verified in Studio (M0 playtest, Phase 1 code)
- Server boots; 9/9 unit tests passed.
- Player gets Plot_1 and spawns in front of it; HUD shows $500, 2.0 stars, rank, SHOP CLOSED.
- O key opens the shop (toast + HUD switch to SHOP OPEN). Shop exterior and interior render.
- DataStore unavailable (place unpublished): in-memory fallback used. **Persistence not verified.**

## Written for M1 (now verified, see the edge-case playtest below)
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

## M1 edge-case playtest (verified in Studio, 2026-12-14)
Run through `BarberTestBridge` (new Studio-only command `SetPatience`). Details in `docs/TESTING.md`.
- Pass: full loop, customer cap, one chair / two customers, FIFO queue, queue full, patience walkouts,
  closing mid-flow, respawn mid-haircut, leaving mid-haircut, double payment and bad amounts.
- Also run by three fake-player agents (speedrunner, button masher, bored new player): no exploit, crash or stuck state.
- Not run: second player cannot greet/start (needs a 2-player local server, see TESTING.md).
- Open UX notes from those runs: no hint to press Start Haircut again after Q cancels; nothing points a new
  player at the first customer; no goal after the tutorial until the equipment store (M2) exists.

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

## Strand hair (verified in Studio playtest, 2026-12-14)
- Replaces the tile hair below. Hair is individual strands, built on each player's client, not the server.
- `src/shared/Hair/HairStyles.luau` (pure): roots are Fibonacci points on a superellipsoid head
  (~360 top, ~250 sides/back, ~150 beard + moustache). A strand walks over the head in the style's comb
  direction and becomes a 2-3 point polyline; spiky styles (Lift >= 0.5) stand straight out. Same `HairSeed`,
  same strands on every client. Fade maths (`Effective`) also lives here.
- Server (`Npc/CustomerRig`) only publishes per-section attributes (`HairLen_S`, `HairFades_S`, `HairFadeTop_S`,
  `HairFadeFloor_S`, `HairTint_S`, `HairMat_S`, `HairShine_S`) plus `HairStyle`/`HairSeed`/`SkinColor`, and tags
  the model `CustomerHair`.
- Client (`Controllers/HairController`) builds one welded Part per strand piece within 90 studs of the camera
  (drops at 110), plus a head-mesh cap under the top. Cuts trim strands from the tip; short strands widen and
  fade toward skin colour.
- Checked: TexturedFringe/Spiky/Long looks, Basic Haircut and Low Taper Fade cuts by screenshot; unit tests 17/17;
  no console errors. Not checked: performance with many customers or on mobile (1-2 parts per strand, so several hundred to ~1500 parts per customer
  in view).
- Curly, Crop and Quiff checked by screenshot, uncut and after a Basic Haircut (2026-12-14). Curly strands are
  short hooks (`Look.Curl`); Quiff's front rises off the head (`Look.LiftAt`); Crop's fringe stops mid-forehead.
  Known: clipped Curly sides look a little patchy. Changing `HairStyle` or `HairSeed` on a built customer now
  rebuilds the strands (it used to keep the old geometry).

## Hair v3 + fade haircuts (superseded by strand hair; fade services and arrival fades still apply)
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

## Circular town layout (verified in Studio playtest, 2026-12-14)
- The 8 plots sit evenly on a circle (`WorldConfig.Ring.PlotRadius` = 140), each facing the centre: a plot's local
  +Z (shop front) points inward. `PlotService.GetPlotCFrame(i)` gives the base CFrame; `PlotService.Layout` holds
  the shared radii (plot front/back, ring road, plaza). Shops, NPC markers and the owner spawn are all
  plot-local, so they rotate with the plot unchanged.
- Inward from the plots: outer sidewalk, ring road (asphalt disc, dashed centre line, edge lines, zebra crossings
  at the plaza paths), inner sidewalk, then the central plaza (`WorldConfig.Plaza`): 4 cobble paths, a ring path,
  benches, trees, flower beds, a fountain with the "Welcome to Barber's Circle!" sign, and 4 equipment shop
  buildings (`WorldConfig.EquipmentShops`) facing the road. The buildings are scenery only; each Model has an
  `EquipmentShop` attribute for the future store code. The old storefront row across the street is gone.
- Forest rings and hills (`Hills.MinRadius/MaxRadius`) now sit outside the ring, all the way round. Between plots:
  radial hedge, street tree and lamp; inner-sidewalk lamps face each shop.
- `ShopConfig.PlotGap` removed (unused). `ShopConfig.PlotCount` stays 8.
- Checked in playtest: plots at 45° steps facing the centre; owner spawns in front of plot 1; customer spawned on the
  ring road, walked in, sat, was cut, paid $15 and left; queue refilled; screenshots of the ring and plaza;
  unit tests 16/16 (new: ring layout test).
- Not checked: multiple players on other plots (only plot 1 was occupied), framerate on mobile
  (Forest is ~1400 descendants; lower `Forest.Rows` if needed).
- `Players.MaxPlayers` is still 60: scripts cannot set it and the MCP token lacks `universe.place:write`. Set Server
  Size to 8 in Game Settings > Places (or the Creator Dashboard). `PlotService.Start` warns while it is higher.

## Haircut minigame UI pass (verified in Studio playtest, 2026-12-14)
- Tool buttons show an emoji icon (`HaircutConfig` tool `Icon`, replaces `Short`), the tool's accent `Color`
  (icon disc + bottom strip, highlight), a key badge and a name that shrinks to fit. No image assets.
- All panel text auto-fits (`TextScaled` + max size). Header band, gradients, coloured progress bar.
- Timing bar draws the real scoring bands: green zone, gold "Perfect" strip (`Timing.PerfectFraction`).
- Camera: three-quarter front-side view of the customer's head (chair back no longer blocks it), side picked by
  raycast for room, tilted so the head sits above the panel.
- Checked: screenshots before/after tool pick, full cut paid $15, camera restored, unit tests 16/16.
- Not checked: mobile/small screens (panel scales via UIScale), emoji look on other platforms.

## Blocked on user (Studio)
1. Plugins > Manage Plugins > Rojo: allow script injection, then connect Rojo to `localhost:34872`.
2. Workspace > `PlayerScriptsUseInputActionSystem` = Enabled (scripts cannot set it).
3. Publish the place + Game Settings > Security > Enable Studio Access to API Services (for persistence tests).
4. Game Settings > Places: set Server Size (Players.MaxPlayers) to 8.

## Known limitations / risks
- Barber is frozen during a cut via WalkSpeed/JumpHeight = 0; revisit if the Character Controller Library is adopted.
- Client reports hit accuracy (0..1); server caps timing and too-fast sessions, so a cheat only improves tips/rating, never price.
- Tutorial greet window is 180 s; tutorial customer never walks out.
- Shop visuals are primitive placeholders. Scenery only exists at runtime.
- `Players.MaxPlayers` must be set manually (<= `PlotCount`); the published place is 8, but Studio playtests still report 60.
- Studio playtests with API access read and write the live DataStore: test cash and tutorial changes land in the real save.

## Important paths
- Server entry: `src/server/Bootstrap.server.luau` (service order there)
- Services: `src/server/Services/`, NPC helpers: `src/server/Npc/`, dev tools: `src/server/Dev/`
- Client entry: `src/client/Bootstrap.client.luau`
- Config: `src/shared/Config/`

## Next tasks
1. Run the 2-player ownership test (TESTING.md M1 #10).
2. Fixes from the 2026-12-14 audit: final save lost when the last player leaves (DataService), separate Studio
   DataStore, nearest-only hair building (HairController), Skip should advance one stage.
3. M2 (equipment store, build mode).
