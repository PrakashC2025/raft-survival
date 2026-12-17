# Gameplay and GDScript Contracts

Use these rules when changing gameplay. `GAME_GUIDE.md` and live code define exact current values and full feature behavior.

## Input and player actions

`project.godot` InputMap is authoritative for desktop bindings; do not invent WASD as the movement default (movement is arrows). Current guide controls include arrow movement, mouse look, Space jump/swim up, Shift sprint, Ctrl dive, E interact, B build, P place, and menu/inventory actions; verify exact bindings and UI before documenting or changing them.

On mobile, joystick, look, and action controls can have separate simultaneous finger owners. Reuse `mobile_controls.gd` routing and release helpers. Release held input on touch-up/cancel, modal opening, pause, focus loss, Android Back where relevant, and scene teardown. Do not use a single global finger flag, synthesize a duplicate mouse action, normalize away partial joystick movement, or allow UI taps to trigger world actions underneath a panel.

When an action can be interrupted (rope draw, bow draw, fishing, rowing, crafting, placement, or a timed interaction), trace every interruption path: movement, target/range/line of sight, equipment change, damage, boat change, UI/modal, pause/background, scene change, and save/load as applicable. A cancelled action must not consume resources or complete a stale reward unless the documented contract says it does.

Preserve first-/third-person parity where an action is available in both modes. Check camera ray origins, launcher/tool muzzle points, hands/held item visibility, animation, collision, and UI hints as one behavior. Do not fix a first-person visual by breaking third-person state or vice versa.

## Inventory and reward safety

`Inventory` owns the authoritative 30-slot array: slots 0–5 are hotbar and 6–29 are bag. Aggregate totals are derived; do not mutate totals separately from slot storage. `Inventory.add(item, amount)` returns the amount that did not fit. Callers must handle that remainder.

- Do capacity checks before irreversible exchanges. For crafting, account for ingredients being removed before output is added; use the existing simulation/atomic helpers.
- Failed crafting must not spend ingredients. Failed pickup/collection must not delete a world reward. Failed refund must not remove the construction piece.
- For all-or-nothing rewards, preflight the complete transfer or preserve a recoverable remainder. Never silently truncate, overwrite slots, or destroy an item on overflow.
- Keep item identifiers, stack limits, hotbar behavior, crafting UI, held visuals, and legacy item restoration in sync.

The temporary test grant is intentional and finite: once per save, 2,000 each of Wood, Rope, Plastic, Barrel, Stone, and Metal. Its persisted completion flag and New Game/Continue behavior are documented in `GAME_GUIDE.md`; do not change these defaults without a direct owner request.

## Building and raft structure

Foundation identity is a canonical raft-local grid cell (nominally 2×2 m), distinct from its world transform. The original raft anchor is reserved. Reuse the same coordinate conversion for preview, placement, support, occupancy, removal, and restoration. Support is connectivity back to the raft; roofs, walls, foundations, and attachments have different overlap/socket rules.

Preserve the placement order: refresh exact preview, validate support/overlap/position, check affordability, spend only after a valid placement, instantiate and register, then refresh. Avoid enabling a new collision body at the origin; follow the existing deferred/physics-safe setup. Keep registrations synchronized on edit confirm/cancel/removal and preserve refunds on capacity failure.

Build type/name/scene registries and any parallel recipes, icons, selectors, sockets, and save identifiers must stay aligned. Inspect the active registry in `scripts/player.gd`; do not append to just one array or trust a historical count. Socket metadata is optional for valid foundation-grid placement where the current implementation permits it; do not reinstate a blanket null-socket rejection.

## Progression, plants, and world systems

Trace missions/events from the actual action and build identifiers through progression and save restoration. Display labels are not necessarily internal identifiers; preserve historical identifiers unless a deliberate migration is implemented. Testing grants must not accidentally complete missions.

Plant state includes growth/moisture and possibly species-specific values. Keep seed/produce identifiers, harvest capacity, offline/active-time behavior, rain exposure, and older saved defaults consistent. Keep food effects in the authoritative rules module and inspect secondary healing/damage in the interaction caller before changing nutrition.

If modifying wave geometry, update the CPU ocean height/slope sampler and every dependent buoyancy, foam, floating-item, contact, and visual behavior together. Avoid frame-rate-dependent smoothing. If changing active-time systems, ensure pause, modal, menu, restore, and death states do not advance timers unless designed to.

## GDScript implementation hygiene

- Follow neighboring Godot 4 style and APIs. Use explicit types where inference is ambiguous, especially values from Dictionaries, JSON, Variant-returning methods, and arrays crossing subsystem boundaries.
- Validate external/persisted values before assigning them to typed state; check type, range, finiteness, resource existence, and node lifetime where appropriate.
- Do not retain freed nodes, assume scene children exist without a valid contract, mutate collections while iterating without a safe strategy, or access physics state at an unsafe time. Use existing deferred patterns for scene-tree/physics-sensitive work.
- Keep signal connections and disconnections consistent with node lifetime. Avoid duplicate input handling through both GUI and world paths.
- Keep per-frame work bounded: avoid repeated allocations, expensive scene searches, uncached material/mesh construction, and unbounded effects/populations in hot loops.
- Do not add broad rewrites or speculative defensive layers unrelated to the requested behavior. Fix the actual failure mode and test its boundary cases.

