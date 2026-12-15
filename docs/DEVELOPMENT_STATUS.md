# Development Status

**Current milestone:** M2 (Phase 3) done: equipment store, build mode with a saved layout and movable fixtures, verified in Studio 2026-12-14 (touch and gamepad not yet checked). Next: Phase 4 (employees).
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
- Hair: superseded by strand hair (see "Strand hair" above; styles live in `src/shared/Hair/HairStyles.luau`).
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

## M2 build mode and saved layout (verified in Studio, 2026-12-14)
- Furniture = barber stations, waiting chairs and three fixtures (welcome desk, grooming products shelf, floor lamp).
  One Model per placement (`Furniture_<Id>`, attributes `FurnitureId` / `Item`) under the shop's `Furniture` folder,
  built by `ShopBuilder.BuildItem` from the saved layout. `ShopConfig.Stations` / `WaitingSeatX/Z` are gone; the side
  tables between the old fixed chairs were dropped.
- `FurnitureConfig`: 2-stud grid over the inner floor (19 x 14 cells), catalog (Barber Station $600, max 4; Waiting
  Chair $90, max 8; at least 1 of each). Fixtures (min = max = 1, price 0) can be moved and turned, not bought or
  sold. No-build areas: entrance walkway, shop control, staff door, wash station, coat rack, plants. Selling refunds
  50%. Default layout = the old fixed positions.
- The desk's check-in spot is inside its footprint and `Markers.ReceptionSpot` follows the desk, so customers check in
  wherever it stands.
- `FurnitureMath` (shared, pure): footprint with quarter turns, snapping, `CanPlace` (grid, blocked areas, overlaps,
  NaN / fractions / bad rotation), `At` (the item covering a floor point), `Sanitize` for saves (drops bad entries; an
  item below its minimum gets its default placement back, e.g. fixtures in saves from before they could move; only
  if that spot is taken does the layout fall back to the default).
- Saved in the existing `FurniturePlacements` list ({ Id, Item, X, Z, R }): no schema change. `ShopService` cleans the
  layout before building the shop.
- `FurnitureService` (server, single writer of the layout): remotes `GetFurniture`, `EditFurniture(action, args)`
  with Buy / Move / Sell, rate limited. Edits need a closed, empty shop (`FurnitureShopBusy`). Buys charge category
  `Furniture`, sales earn new revenue category `FurnitureSale`. After an edit it rebuilds that one item and calls
  `StationService.Refresh` / `QueueService.Refresh` (re-read tags).
- Customer cap now follows the furniture: stations + waiting chairs + `ExtraCustomersPerShop` (2), at most
  `MaxCustomersPerShop` (14). Starter shop: still 6.
- Client `BuildController`: BUILD square on the left rail (hammer) or B. Folk Stud bottom panel with the catalog,
  PLACE / TURN [R] / CANCEL [Q] while placing, MOVE / SELL / BACK for a clicked item (MOVE / BACK only for fixtures),
  DONE [B]. Client-only grid lines, red no-build areas and a lime / red ghost box (with a strip on the side the sitter
  faces) snapped under the mouse, the last tap, or the screen centre on a gamepad. Gamepad: A places or selects, Y
  turns, B backs out. Clicking the floor inside an item's footprint also selects it (the lamp is too thin to hit).
- Build camera: entering switches to a fixed overhead view (75 degrees) that fits the floor between the top of the
  screen and the build panel; the roof, ceiling lights, fan and pendants are hidden locally. Leaving gives back the
  player's camera and view and shows the roof again. No zoom or pan.
- The panel stays clear of the shop card in the bottom-left corner (shrinks if there is not enough room); on short
  screens `EquipmentController` lifts the GEAR / BUILD rail above the shop card.
- Checked in Studio: unit tests 21/21; via the test bridge (same code path as the remote) buy, move with a turn, sell,
  refusals (blocked spot, last station, editing while open), cash matched every step; layout kept after restarting
  Play; customers sat in a moved chair and the cap let in exactly 7 (1 + 4 + 2).
- Checked by eye with real mouse clicks (2026-12-14): grid, red no-build areas, lime / red ghost box, yellow
  highlight; a click on a blocked cell does nothing, a free cell buys there, MOVE + click moves, SELL refunds, R / Q
  keys work. Desk moved to cell (1, 6): its check-in spot moved and a customer checked in there, then went to a
  station. Shelf and lamp moved with clicks (hint: "you can move it but not sell it", no SELL button); fixture moves
  kept after restarting Play; camera, roof and grid gone after leaving build mode.
- Phone (Device Simulator, Galaxy A06 800 x 360): before the fixes the build panel covered the shop card and the rail
  overlapped the shop card; now the panel sits right of the card with the room above it, and the rail clears the card.
- Not checked: touch and gamepad input, a haircut at a mid-room station. Wall decor (clock, poster, price board) is
  fixed, so the shelf can stand in front of the price board.
- Test leftovers in the saved layout: an extra waiting chair (F5, cell (12, 4), turned), a second barber station (F6,
  cell (5, 0)), the desk at (1, 6), the shelf at (0, 9) and the lamp at (15, 10). Sell F5 / F6 in build mode ($45 and
  $300) and move the fixtures back if you don't want them.

## M2 equipment store (verified in Studio playtest, 2026-12-14)
- Equipment = the 7 haircut tools (`EquipmentConfig`), each level 1-3: Starter (free) -> Pro -> Elite, bought in order.
  A tool's level only scales the minigame stages that use it: success zone x1 / x1.3 / x1.6, sweep period x1 / x1.2 /
  x1.4 (slower), equipment quality 0.85 / 0.93 / 1.0 (averaged over the cut's tools, feeds satisfaction).
- Saved as item ids `<tool>_<level>` in the existing `OwnedEquipment` list: no schema change.
- `EquipmentService` (server) owns purchases: remotes `GetEquipment` / `BuyEquipment` (rate limited), price from config,
  `EconomyService.Spend` category `Equipment`, idempotency key per item. `HaircutService` sends each stage its own
  `ZoneWidth` / `SweepPeriod`; the client applies them per stage.
- UI: Folk Stud UI kit vendored at `src/client/UI/FolkStudUI.luau` (`--!nocheck`), plus `M.equipment` / `M.setEquip`.
  `EquipmentController` builds a GEAR square on the left rail and the store (Cutting / Styling tabs, a row per tool).
  Toasts moved to their own `ToastUI` (DisplayOrder 60) so they show above the store.
- Checked: unit tests 19/19; store opens from the rail; buy Clippers Pro ($350) via the remote; row shows Pro, LV 2/3,
  next ELITE $1,400; unaffordable buy refused with a toast on top; affordable rows glint; Basic Haircut zone 0.364 on the
  clippers stage (Pro) and 0.28 on the scissors stage (level 1); cut paid. Test purchase reverted afterwards.
- Elite (2026-12-14): Clippers Elite bought with a real click ($1,400), the row shows MAXED! and clicking it does
  nothing; in a Buzz Cut the clippers stage got zone 0.448 and sweep 2.38 s (0.28 x 1.6, 1.7 x 1.4) and the cut paid;
  levels kept after restarting Play.
- Not checked: Styling tab scroll and tab jump, the store on a phone, gamepad/keyboard navigation of the store. Tool
  icons are emoji (no art yet) and get no black outline. Prices are placeholders.

## Folk Stud top bar (verified in Studio playtest, 2026-12-14)
- The cash / reputation / rank bar is the kit's white sheet as a bar (white, 4 px black outline, 14 corners, faint
  studs, hard shadow): lime gradient money (40 px), the kit's star icon with a gold reputation number, and the rank in
  a purple gradient, in one row. Built in `UIController` with kit additions `M.sheet` (the bar), `M.label` (Heavy
  font, 3.7 bevel stroke, gradient, hard drop at 30 px+) and `M.icon` (outlined art).
- Checked: screenshot in Play; drop shadow follows the cash text. Not checked: phone sizes (still the old UIScale),
  very large amounts (no K/M abbreviation yet).
- Toasts (purchase and other notifications) are the same white sheet under the top bar: lime text with the star for
  success, red for errors, white for info; they pop in (Back ease) and shrink away after 3.2 s. Checked by screenshot
  with the real Notify remote (success and error) and that the toast hides itself.
- The bottom-left shop panel uses the same sheet, stacked (`M.sheet(..., vertical)`): SHOP OPEN / CLOSED in lime / red,
  customers, today's earned (lime) and spent (red), and a chunky kit button (`M.layoutButton`, hover/press pop and
  menu sounds) that reads OPEN SHOP (lime) or CLOSE SHOP (red) via `M.setButtonColor`. Checked by screenshot, both
  states, with a real click.
- The haircut minigame panel and result card are kit panels (`M.panel`): gold-gradient title, step and section lines
  (gold = current, lime = done), the kit track for overall progress, tool tiles as studded kit buttons in each tool's
  palette (`HaircutConfig` `Palette`, small icons that clear the key number and name). The tool the step needs gets a
  pulsing solid yellow halo outside its black outline, edged in black, so it stands out on every tile colour; the
  gamepad selection (white ring) starts on that tool at each step. Tiles dim while cutting; a white timing track with a lime zone, gold Perfect strip and outlined marker;
  STOP (red), CUT (lime) and SKIP (blue) kit buttons (`M.pressButton`, menu hover/press sounds). Checked in Play with
  real key presses: pick screen, cutting screen, hits, finish and the result card (stars, pay, review); console clean.
  Not checked: phone sizes, gamepad highlight by screenshot, Skip button on an optional stage by screenshot.

## UI sounds (verified in Studio playtest, 2026-12-14)
- One theme from one soft source note: "Cartoon Pop - Daily Sounds" (free Creator Store asset, looked up, not
  invented). `SoundConfig` defines each sound as notes at different pitches: hover (high, very quiet), press, open
  (rising pair), close (falling pair), success (rising major chord), error (low falling pair, replaces the buzz).
- `UISounds` plays them with the Audio API: AudioPlayer per note -> shared AudioFilter (Lowpass12dB, 2800 Hz) ->
  shared AudioReverb (0.35 s, quiet) -> AudioDeviceOutput, in `SoundService.UISounds`.
- Hooked up: Folk Stud menus and kit buttons, including the haircut panel (kit hook `M.sound`), HUD Open/Close Shop,
  toasts (success / error).
- Checked: all 11 note players load; real mouse clicks played every note of Hover, Open, Press, Error, Close and
  Success in order. Not checked: how it sounds by ear (pitch, volume and filter values are in `SoundConfig`),
  haircut panel buttons during a cut; `Settings.SfxVolume` is not read yet (fixed `MasterVolume`).

## Fixes from the Graphify PR reviews (PRs 1 and 2, 2026-12-15)
- `DataService.saveProfile`: an autosave queued before a player left no longer writes after the final save (it
  would have locked the record to this server again). Not run in Studio: Studio disconnected before the restart check.
- `EquipmentController`: only the newest GetEquipment / BuyEquipment reply is applied; a BUY the server never answers
  stops blocking new clicks after 10 s. Checked: Razor Pro bought with a real click ($250), row updated.
- `HaircutController`: a stage with no timing of its own uses the session's, not the previous stage's; the progress
  bar counts required stages only and stops at 100%. Checked: Basic Haircut with the optional comb step done, bar
  peaked at exactly 100%; clippers 0.448, scissors 0.364, comb 0.280.
- `BuildController`: PLACE switches off when the pointer leaves the floor (checked); a dragged finger moves the box
  (touch not run). `UISounds.Attach` (unused) removed; `SoundConfig` sound entries frozen all the way down.
- Not changed, with reasons: toast and hit-flash tweens (a new tween on the same property cancels the old one);
  `EquipmentMath.Levels` (Luau iterates plain tables without `pairs`); `os.clock` in `UISounds` (it tracks real time,
  the minigame marker uses it); touch inset (`InputObject.Position` leaves out the top bar inset, the ray needs it);
  `ResetEquipment` purchase keys (test command only; real purchases are meant to be exactly-once); toast gradient
  (the reviewer marked it "no change needed").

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
2. Fixes from the 2026-12-14 audit: separate Studio DataStore, nearest-only hair building (HairController), Skip
   should advance one stage. Done: the last player's final save is no longer lost at shutdown (BindToClose now waits
   for saves `PlayerRemoving` already started; checked in Studio 2026-12-14: +37 cash survived stopping and restarting
   Play against the live DataStore).
3. Phase 4 (employees). Leftover M2 checks: touch and gamepad in build mode and the store, a haircut at a
   mid-room station; decor items if wanted.
