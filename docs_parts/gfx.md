## Graphics techniques (visual only)

Collision, spawn positions, wave heights, controls and saves are unchanged. No save keys were added. "High" below means High and Ultra (`GameSettings.profile_index() >= 3`).

Global shader values (`project.godot`): `visual_tier` (0 Battery Saver, .5 Balanced, 1 High; set in `mobile_performance.gd`), `rain_wet`, `sun_way`, `sun_tint` (set in `ocean.gd`). Shared functions are in `shaders/surface_kit.gdshaderinc`: `sea_film`, `parallax_walk`, `relief_share`, `caustic_light`.

1. **Rocks and corals**: `models/rocks/rocks.glb` (`scripts/sculpted_rocks.gd`, made by `tools/modelling/rocks.py`) and `models/reef/reef.glb` (`reef.py`). Own sculpts, not photoscans. Vertex colour: R openness, G worn edge, B crack.
2. **Wet surfaces**: `sea_film` in the rock, rowboat, raft, plank, debris and terrain shaders. Clearcoat on rock, rowboat and raft only, none on Battery Saver.
3. **Reflections**: `scripts/sea_mirror.gd`, High only. A 480 px mirrored view drawn every third frame; render layer 19 marks what it shows. Other settings use drawn silhouettes in `main.gdshader`. The Mobile renderer has no screen-space reflections.
4. **Parallax relief**: High only, within 8 to 12 m. Height maps `*_height.png` were computed from the existing normal maps.
5. **Translucency**: wave crests (`main.gdshader`), seaweed, kelp. Estimated thickness.
6. **Sun shadows**: `mobile_performance.gd`. High 4 cascades to 110 m with a 4096 map; Balanced 2 to 60 m; Battery Saver 2 to 34 m.
7. **Wakes**: `scripts/sea_wakes.gd` feeds up to 14 trail points to `main.gdshader`. One trail at a time: the fastest mover within 70 m of the camera.
8. **Spray and mist**: `spray_mist.gdshader`, `scripts/sea_mist.gd`. 30 puffs on High, 16 on Balanced and Auto, none on Battery Saver.
9. **Underwater light**: `caustic_light` everywhere; `underwater_lens.gdshader` sways the view on High only (one screen copy).
10. **Sun shafts**: `scripts/god_rays.gd`, three pools of ribbons. Trees do not cut them.
11. **Speed blur**: `scripts/speed_blur.gd`, High only, one screen copy while moving fast. The sharp area is an oval, not an object mask. `spray_streak.gdshader` stretches drops on all settings.

High adds a second scene and shadow pass, parallax and screen copies; it is not meant for a 4 GB phone. Phone frame rate has not been measured.
