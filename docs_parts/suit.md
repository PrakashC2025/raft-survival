# Suit look and fight effects

## Effects (one pooled system, `scripts/combat_effects.gd`)
- `budget()` holds the cost per graphics setting: Low has 55 % of the particles and no lamp on burning patches, Balanced 75 % and one lamp, High and Ultra 100 % and two. It is read when the pools are built, so a changed setting applies after the next load. One more shared lamp (`flare_light`) flashes for shots and blasts.
- `paint(shader, values)` shares one material per look; `fire_paint(fire, smoke, warm)` is the puff that burns white, gold and orange and then becomes smoke in the same particle (`fx_fire.gdshader`). The smoke is lit by the scene, so it is dark at night and warm near a fire.
- `sparks()` and `explosion()` throw embers (`fx_ember.gdshader`) that fall, cool and flicker out. Pools have fixed sizes (12 and 30); `count` only picks the pool, so nothing is allocated in a fight.
- `slash()`, `cross_slash()` (gold cuts, `fx_slash.gdshader`), `shield()` (turned blow, `fx_shield.gdshader`), `ground_glow()` (warm light on the ground without a lamp), `flash_at()` (shot from a hand). `ring()` keeps its call but is now a line of fire with a low wall of flame (`fx_ring.gdshader`).
- The Power Sword's edge leaves a line that hangs .30 s, so two quick cuts cross.
- Palm blasts, bolts, missiles and the shockwave are orange-gold with a white heart. The keel beam (`fx_beam.gdshader`) and the wrist guns stay pale blue.
- The boot and palm jets are fire: blue root, white heart, gold, orange. Length, speed and shock beads follow `push` as before. Boots shed embers and, below about half speed, a little smoke.

## Feel
- `RobotDirector.hit_stop(seconds)` calls `Cinematics.hold()`: at most .10 s, not chained, off during slow motion, scenes or when the fight camera setting is off. Damage numbers of the rules did not change.
- Machines rock back for an instant when hit (picture only, the body and its hit box stay).
- `RobotDirector.show_damage(at, amount)` shows the small number for animals too. For animals it is the blow's own strength before the species' armour.
- The screen edge reddens on every loss of 3 health or more, also from bites, falls and fire.

## Files and saves
No new saved keys and no new pictures; all new looks are shaders `shaders/fx_*.gdshader`. They are drawn once in the loading tour because their pools hang in the scene.
