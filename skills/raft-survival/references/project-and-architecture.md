# Project Goals and Architecture

## Product intent

Ocean Survival is a first-/third-person survival game centered on life from a small raft: gather drifting resources, build and support a larger raft, maintain food and water, establish a camp, and explore islands, ocean, and underwater areas. Current source and `GAME_GUIDE.md` also describe crafting, farming, fishing, hunting, weather, machinery, navigation, wildlife, and story/progression. Treat these as current systems to inspect, not a guarantee that every older documented feature is still enabled.

Changes should make the game clearer, more dependable, and comfortable on touch devices without silently changing its identity, controls, difficulty, save data, testing defaults, or delivery process. The owner wants source changes and manually builds Android packages unless they explicitly request otherwise. Preserve existing visual language and inspect the current game before replacing art or UI wholesale.

## Project shape

- Engine: Godot 4.7.1 stable Mono; gameplay scripts are GDScript.
- Project name: `RaftSurvival`; Android display name: `Ocean Survival`; Android package: `com.praka.oceansurvival`.
- Rendering uses the Mobile renderer; physics uses Jolt. The design canvas is landscape 1280×720 with responsive scaling.
- Entry scenes: `scenes/main_menu.tscn` and `scenes/main.tscn`.
- Autoload singletons: `Inventory` (`scripts/inventory.gd`), `Stats` (`scripts/stats.gd`), `PlantDB` (`scripts/plant_data.gd`), and `GameSettings` (`scripts/game_settings.gd`). They are shared state, not disposable scene-local copies.

Check `project.godot`, `export_presets.cfg`, and the current guide rather than assuming version metadata is synchronized. Export presets can be stale in the editor and do not prove what a built APK contains.

## Runtime ownership and useful entry points

`scenes/main.tscn` composes the ocean, raft, player, debris, islands, wildlife, sky/time, and ambient systems. The player scene owns movement/collision, character model, camera and first-person hand, rope system, rain effects, and gameplay UI.

| Concern | Start here |
| --- | --- |
| Menu, New Game/Continue, scene entry | `scripts/main_menu.gd`, `scenes/main_menu.tscn` |
| Player movement, interactions, building, crafting, navigation, restoration | `scripts/player.gd` |
| Touch controls and action release | `scripts/mobile_controls.gd` |
| HUD, hotbar, bag, touch inventory | `scripts/survival_hud.gd` |
| Inventory, recipes, storage, save entry points | `scripts/inventory.gd` |
| Health, hunger, thirst, death | `scripts/stats.gd` |
| Settings, pause, Android Back coordination | `scripts/game_settings.gd` |
| Mobile quality and render scaling | `scripts/mobile_performance.gd` |
| Rope launcher state/trajectory/catches | `scripts/rope_system.gd`, `scripts/rope_launcher_visual.gd` |
| Raft physics and construction grid/support | `scripts/raft.gd`, `scripts/build_system.gd`, `scripts/build_socket.gd`, plus orchestration in `scripts/player.gd` |
| Ocean sampling and GPU waves | `scripts/ocean.gd`, `shaders/main.gdshader` |
| Plant definitions and crop state | `scripts/plant_data.gd`, `scripts/plant_instance.gd`, plus player save/restore paths |

This is a starting map, not an exhaustive dependency graph. Search signals, call sites, resource identifiers, and restoration code before editing. The large player and HUD scripts often have multiple branches for the same action (desktop/touch, first-/third-person, normal/restored state).

## Design and maintenance priorities

1. Protect player progress and make failures recoverable; do not trade saved items or structures for convenience.
2. Keep interactions legible on a phone: clear state feedback, usable hit areas, and no stuck controls or hidden UI-under-world actions.
3. Prefer bounded, cached, batched visuals and predictable populations over unbounded runtime work.
4. Keep local/world transforms, physics timing, animation ownership, and CPU/GPU world representations consistent.
5. Keep `GAME_GUIDE.md` aligned when behavior, defaults, architecture, controls, or serialized data changes. Keep asset credits and build notes aligned when affected.

