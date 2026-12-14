# Barber Shop Tycoon

A Roblox barber shop ownership and business simulator. Each player owns a physical shop and grows it
from a one-chair neighbourhood barber into an empire. Written in Luau with a Rojo project layout.

**Status:** Phase 1 (playable foundation) implemented, not yet run in Roblox Studio.
See `docs/DEVELOPMENT_STATUS.md` for exact status and `docs/TESTING.md` for what has and has not been verified.

## Quick start

1. Install [Rojo](https://rojo.space) and the Rojo Studio plugin.
2. From this folder run `rojo serve`, then connect from the plugin in an empty Baseplate place.
3. In Studio set **Game Settings > Security > Enable Studio Access to API Services** (needed to test saving;
   without it the game uses in-memory data and warns in the Output).
4. Set `Players.MaxPlayers` to 8 or less (one shop plot per player; see `ShopConfig.PlotCount`).
5. Press Play. You spawn in front of your own shop. Use the podium prompt (E) or the HUD button / `O` / controller `Y` to open and close.
6. Optional: run the pure-logic unit tests from the command bar in server context while playing:
   `require(game.ServerScriptService.Server.Tests.UnitTests).Run()`

## Layout

| Folder | Roblox location |
| --- | --- |
| `src/shared` | `ReplicatedStorage.Shared` |
| `src/server` | `ServerScriptService.Server` |
| `src/client` | `StarterPlayer.StarterPlayerScripts.Client` |

Documentation lives in `docs/`.
