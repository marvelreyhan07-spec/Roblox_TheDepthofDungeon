# The Depth of Dungeon

An endless dungeon-crawler Roblox game built with Luau.

Players descend through procedurally built and streamed caves, fight monsters scaled by depth, challenge boss arenas, and collect 3D treasure to display, store in their warehouse, or sell. Features include backpack inventory, a Sharpening Station (levels 1–50), gear upgrades (Weapon, Sharpness, Armor, Backpack, Lantern), daily quests, depth/gold leaderboards, and monetization through gamepasses and products. Player progress is saved with DataStore (session lock, autosave, retries) so nothing is lost between sessions.

**Tech:** Roblox Studio · Luau · DataStoreService · OrderedDataStore · MarketplaceService

## Repository layout

Scripts are exported from the Roblox place as plain Luau files:

- `src/ServerScriptService/` — server scripts and modules (DataManager, DungeonManager, PlotManager, ShopAndPlotServer, ...)
- `src/ReplicatedStorage/` — shared modules (GameConfig, ...)
- `src/StarterPlayer/` — client scripts (AbyssalClient HUD/UI)
- `src/StarterGui/`, `src/ServerStorage/`, ... — other services, if present

Class name is encoded in the file extension:

| Extension | Roblox class |
|---|---|
| `.server.luau` | Script |
| `.client.luau` | LocalScript |
| `.luau` | ModuleScript |

The instance hierarchy is mirrored by folders (e.g. `src/ReplicatedStorage/Modules/GameConfig.luau` is `ReplicatedStorage.Modules.GameConfig`).

## Notes

- The place itself (3D models, UI instances, place settings) is not stored in this repository yet. To keep a full copy, add a `.rbxlx` file saved from Studio (**File → Save to File**) at the root.
- To work on the game: open the place in Roblox Studio, or use [Rojo](https://rojo.space/) to sync `src/` back into Studio.
