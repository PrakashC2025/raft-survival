# Controls and End-to-End Gameplay Flow

This is the fast orientation map for controls and common logic paths. It is a safe starting point, not a replacement for tracing the live code. The current detailed contract is in `GAME_GUIDE.md` under “Controls and input ownership,” “Movement, interaction, and held items,” “Construction, foundations, and editing,” “Save format and restoration,” and “How future AIs should make changes.” `project.godot`, `scripts/mobile_controls.gd`, `scripts/survival_hud.gd`, `scripts/player.gd`, and the relevant system script are authoritative for exact implementation.

## The short mental model

The input is not the gameplay state. A key or touch is first routed/claimed or blocked by the HUD, mobile-control overlay, settings, pause, or another modal. If allowed, the player coordinator interprets the action against the current mode and target; a subsystem performs the domain operation; inventory/stats/world state is changed safely; signals update the UI; and player metadata is saved through the existing debounced save path.

```text
Desktop InputMap ─┐
                  ├─> HUD/mobile/modal ownership gate ─> player action/state ─> gameplay subsystem
Touch ownership ─┘                                                           ├─> capacity-safe inventory/stats
                                                                              ├─> feedback/signals/UI
                                                                              └─> save metadata + autosave
```

Before a change, write down: triggering input, valid starting states, target selection, resources read/spent, state changed, cancellation conditions, player-visible feedback, and save behavior. If any answer is unknown, trace it first rather than adding a second route.

## Desktop controls

These are the documented bindings. Do not substitute WASD. `project.godot` InputMap and the called script remain the final authority, especially when rebinding.

| Action | Binding | Important semantics |
| --- | --- | --- |
| Move | Arrow keys | Up/down/left/right; movement is analog on the phone. |
| Look | Mouse | Captured mouse look; respect menu, pause, modal, and settings mouse state. |
| Jump / swim upward | Space | Context changes with grounded/swimming state. |
| Sprint | Hold Shift | Hold-style action; release must be guaranteed. |
| Dive | Ctrl | Only meaningful when swimming / when the action is available. |
| Context interaction | E | The player checks current aim, selected item, range, and state; the key does not imply one fixed action. |
| Rope cast | Hold Q, release | Short press uses quick cast; held charge changes cast distance. Trace `RopeSystem` for cancellation/return semantics. |
| Pull rope | F | Requests the rope-system pull/reel behavior when available. |
| Cancel/return rope | Right mouse button | Can cancel charging or request return/reel; preserve caught salvage. |
| Toggle build mode | B | Build state has separate preview, placement, and edit rules. |
| Next build piece | Tab | Cycles the active build registry. |
| Place / confirm edit | P | Must validate the current position synchronously before any cost or commit. |
| Rotate build piece | R or Y | Normal rotation step is 90 degrees. |
| Pitch build piece | X | Only applies where the piece/build state supports it. |
| Fine build rotation | Shift+R | 15-degree step for applicable pieces. |
| Remove / edit removal | Delete | Context-sensitive; refunds/removal must remain capacity-safe. |
| Select hotbar | 1–6 | Selects the corresponding hotbar slot; build selection is separate. |
| Quick save | F5 | Uses the quick-save slot; check that failure is reported as failure. |
| Map / course | M | Map behavior also owns route/cancel/skip-trip state; inspect HUD and raft. |
| Craft | C | Opens crafting UI; ingredient consumption and output capacity are transactional. |
| Mobile-control preview | F10 | Developer preview helper, not a player control. |
| Build debug overlay | F3 | Developer helper, not a shipping gameplay action. |

`Escape`/`ui_cancel` and Android Back are overlay-state controls rather than ordinary gameplay actions. Follow `GameSettings`/HUD coordination; do not add a second independent pause toggle or process the same Back event twice.

## Mobile touch controls

The touch overlay is not a mouse emulation layer. `scripts/mobile_controls.gd` tracks movement, camera-look, and action fingers independently. A joystick finger, look finger, and held action finger may be active at once.

- The fixed bottom-left dock is the only movement control. Its partial displacement is analog; preserve deadzone and length limiting.
- A touch outside the joystick dock, action buttons, or HUD-owned region begins camera look. A touch claimed by bag/hotbar/panel UI must never become look or a world action.
- Action-button hit targets are invisible Button nodes; their vector artwork is drawn separately. Check both drawing and hit rectangles if changing positions, icons, scaling, or safe-area behavior.
- Button sets and meanings change with normal, build, edit, swimming, interaction, rope, bow, and boat state. Do not assume every button is always present or reuse one icon without checking its visible caption/semantics.
- The HUD, help panel, pause tree, settings, and blocking modal suspend gameplay touch input. Opening or losing focus must reset movement/look/action ownership and release every action the overlay pressed.
- Android may replay touch as mouse input. Keep the existing touch routing/consumption behavior; do not dispatch the same action again through synthetic mouse events.

| Touch control | When it is available / what it does |
| --- | --- |
| Left joystick | Always the movement dock; drag for analog direction and strength. |
| Screen drag | Camera look when the touch is not owned by UI, joystick, or a button. |
| Jump | Normal on-foot mode, hidden while driving/boating. |
| Run | Hold sprint; availability depends on player movement/state and is hidden while boating. |
| Down | Dive while swimming. |
| Hand / USE | Context interaction only when the crosshair has an actionable target; not merely because a visual is nearby. |
| Aim | Toggles equipment aiming when the equipped item supports it. |
| Hold Hand with Bow/Spear | Starts the equipment draw/aim path. A drag of that same held touch can steer aim; cancellation/release must not accidentally fire. Confirm exact behavior in `survival_equipment.gd`. |
| Hook | Hold to charge/cast when the permanent rope launcher and support conditions allow it; hidden when rope is busy. |
| Recall | Requests rope return/reel when the rope can be recalled; it is separate from a new cast. |
| Climb | Appears only when swimming by raft/foundation; moves the player out of water onto a nearby deck edge. |
| Edit pencil | Appears for an editable aimed piece; invokes the existing double-pickup/edit path. |
| Build hammer | Appears when building is allowed; its behavior depends on normal/build/edit state. |
| Check / PLACE | Visible in build/edit mode; places or confirms an edit after exact revalidation. |
| Rotate | Visible in build/edit mode; follows current rotation axis/step rules. |
| Next | Visible in build mode to cycle the build registry. |
| Trash / REMOVE | Visible in edit mode; removal and refund must preserve the object on failure. |
| Camera / Help | Available across modes; camera cycles the supported first-/third-person modes. Help owns/block touches while open. |
| Leave boat | State-dependent while seated; must not leak movement/build actions through the boat UI. |

On a canceled touch, touch moving off a held button, a button disappearing because its condition changed, focus loss, pause, or modal opening: release the action. For Bow, Spear, Rope, and timed interactions, inspect the corresponding equipment/rope/action state machine before changing whether a release means complete versus cancel.

## State-dependent camera and interaction logic

The player has four camera modes: first person, close over-shoulder, medium third person, and far third person. Keep camera collision/spring-arm, aim ray, held hand/tool, launcher muzzle, survivor visibility, and third-person held visuals synchronized. The first-person hand lives below `CamPivot/SpringArm3D/Camera3D/HandPivot`; the rope launcher origin is selected from the visible launcher marker, not guessed from screen center.

Normal interactions are contextual. The HUD/mobile overlay reflects whether the player can interact, climb, edit, use Bow/aim, cast/recall rope, or build; the authoritative action still re-checks current item, target, range/line of sight, player mode, and requirements when triggered. A visible prompt is not permission to skip validation, and a visual animation is not proof that a cost/reward should be applied.

Treat these as distinct state dimensions instead of one broad `busy` boolean:

- Player locomotion: supported/grounded, raft deck, swimming/depth, climbing, or driving a boat.
- Action ownership: ordinary use, rope charge/flight/return, equipment draw/aim, fishing/timed action, cargo carry/recovery, or none.
- Construction: normal, build preview, or edit snapshot.
- UI: gameplay, bag/hotbar, map, craft, help, settings, pause, death, or loading/transition.
- Persistence: fresh New Game, Continue metadata load, partial restoration, restoration complete, save pending, save committed/failed.

An action is valid only when all relevant dimensions allow it. When one dimension changes, explicitly cancel/release incompatible actions and do not leave stale UI prompts or saved half-state.

## End-to-end gameplay paths

### New Game and Continue

1. The menu prepares resources on a single owned background worker and validates the gameplay PackedScene before entering it. Loading can exceed a fixed short timeout; a progress message is not a load failure.
2. Cancel Loading returns to the menu without touching inventory/disk saves; a warming resource may finish later but must not enter gameplay unexpectedly.
3. New Game resets live inventory/state only after validated entry; it does not clear prior disk saves up front. Continue loads the chosen save and exposes remaining metadata for world restoration.
4. If scene transition fails, restore the captured live inventory/meta/pickup snapshot and unlock retry. Do not leave a half-reset session.
5. The player initializes Stats and selection from loaded metadata, prepares build scenes, applies starter setup only for a genuinely fresh game, and restores saved world systems. Do not grant starter items or test resources again on Continue.
6. Do not allow an autosave to replace a valid Continue save until required restoration is complete.

Trace `scripts/main_menu.gd` → `Inventory` load/reset → scene change/handoff → `scripts/player.gd` initialization → subsystem restores. Keep slow resource work off the main thread and avoid a second competing loader.

### Runtime input to result

1. Desktop input comes from InputMap; mobile input comes from the owned finger routing.
2. HUD/modal/settings/pause checks either consume/block it or pass it through. UI must consume its own touch so the world does not react underneath.
3. Player state and aimed target choose the valid contextual action. `scripts/player.gd` coordinates many action paths; targeted components perform rope, equipment, planting, boat, or other specialized behavior.
4. Validate range/support/recipe/target again at commit time, not just when showing a button or preview.
5. Apply the world/inventory/stats mutation atomically where possible, update feedback/signals, release action ownership, and queue the normal save path.

### Build and edit

```text
Build toggle → select registry entry → spawn non-colliding ghost
→ update preview/support/overlap/affordability → PLACE press
→ synchronous final validation → spend cost → instantiate/register safely
→ save local transform/state
```

Edit starts from a snapshot of transform and registrations. Cancel returns to that snapshot; confirm revalidates before committing. Remove checks whether a refund can be stored before destroying the piece. Foundation identity uses raft-local grid cells and support connectivity; attachments use their own socket/overlap rules. Keep type/name/scene/recipe/icon/save mappings aligned. Never trust a stale green preview for the actual placement decision.

### Rope cast and caught salvage

```text
IDLE (+ optional charge) → THROWING → EXTENDED/HOOKED
→ REELING or RETURNING → IDLE
```

The throw start/direction/endpoint are locked at release; later camera movement cannot steer the flying hook. Preserve valid launch support, visible muzzle origin, collision/salvage sweeps, moving water endpoint, catch ownership, return overshoot clamp, and caught-body freeze/restoration. A normal return keeps a catch. Capacity failure, build/edit interruption, or forced cancellation must release recoverable salvage without deleting it or paying twice. Exact timings and distances are in `GAME_GUIDE.md` and `scripts/rope_system.gd`.

### Inventory transaction and pickup

```text
Check exact cost/output and final capacity → mutate slots atomically
→ emit inventory feedback/signals → remove/mark world source only after credit succeeds
```

`Inventory.add()` returns a remainder. Use capacity simulation/exchange helpers for crafts, services, harvests, cargo, refunds, or trades. Test full and nearly-full bag cases. The temporary six-item test grant is an inventory top-up, finite and persisted once per save; it is not infinite mode and must not award progression.

### Save and restore

```text
game state → player builds extra metadata → Inventory.save_game(slot)
→ save_storage authenticates/writes temp and backup safely
→ Continue loads inventory/meta → player restores systems/structures
→ physics/collisions enabled after safe transform/registration
→ restoration_complete permits autosave
```

Built pieces store raft-local transforms and stable type identifiers. Restore parent/context and transform before enabling collision; rebuild foundation occupancy only for foundations and restore dependent sockets/plants only after their owners exist. Optional data must default safely for old saves. The save does not contain every transient hook/debris/enemy/player/route state; check the current guide before promising persistence.

### Survival time and progression

Survival drain, crop growth, weather, station jobs, wildlife cooldowns, and navigation can depend on active simulation time. Trace each timer's delta source and modal/pause/loading/restoration gates; pausing must not silently age food, crops, jobs, or hazards unless that system explicitly uses real time. Progression is event/state driven; mission display text can differ from internal identifiers. For build/action changes, trace the event name all the way into `scripts/survival_progression.gd` and its save state. Keep test grants out of progression events.

## Fast feature-change checklist

Use this before implementing a feature; mark each affected row explicitly:

| Feature type | Trace/update together |
| --- | --- |
| New control/action | InputMap, keyboard input consumer, touch mapping/visibility, hold-release/cancel, HUD/modal blocking, prompt, camera mode, focus/pause behavior, tests. |
| New inventory item/tool | Exact item ID, recipe, icons, hotbar/equipment selection, first-/third-person visual, context hint, use state machine, reward overflow, save compatibility, tests. |
| New construction piece | Scene/collision/socket, all active registries, recipe and UI selectors, preview/overlap/support, build/edit/remove/refund, restore/type mapping, save, tests. |
| New crop/harvestable | PlantDB, seed/produce IDs, supported container, growth and moisture clock, stages/yield, interaction, capacity, visuals, old-save defaults, tests. |
| New station/service | Build registry/scene, recipe/icon, supported operations, full-bag/atomic exchanges, active-time and cancellation rules, service state serialization, restore, tests. |
| New enemy/resource/world object | Spawn/population budget, collision/group/ray masks, target eligibility, drops/capacity, despawn/respawn, active time, saved identity/state, mobile rendering, tests. |
| New mission/progression step | Internal event IDs, existing labels, ordering/prerequisites, backward compatibility, save defaults, test-grant exclusion, UI objective text, tests. |
| New visual/model | Source/license, dimensions/pivot/import/animation, material/texture references, collision separate from appearance, camera framing, batching/performance, required export dependencies, preview. |

## Regression questions that catch common bugs

For every affected change, ask:

- Does it work with keyboard/mouse and touch, including simultaneous joystick + look + action fingers?
- What happens when the action begins but the target moves, range/support is lost, the item changes, the player takes damage, or a boat/modal/pause/scene transition interrupts it?
- Can a full bag duplicate, lose, or partially pay a reward? Does a failed transaction preserve both cost and source object?
- Does New Game behave differently from Continue? Do old saves with missing optional fields still load? Can a pending save overwrite valid data during restoration?
- Are first- and third-person aim origins, hands, held visuals, and collision still correct?
- Does the object remain correctly supported/registered after place, edit, cancel, remove, save, and restore?
- Does time stop in all inactive states? Does a world/GPU visual change remain consistent with CPU sampling and physics?
- Is work bounded on mobile and across all quality profiles? Did a UI-only update accidentally create world input, or a world update bypass accessibility feedback?
- Which focused source fixture asserts this path, and what evidence is still missing (render/device/APK)?

If an answer exposes an untested edge, add a focused test or explain clearly why it was not verified. No checklist or skill can guarantee zero bugs; this process is intended to reduce predictable regressions and make remaining uncertainty visible.
