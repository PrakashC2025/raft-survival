# 3D Art, Assets, and Mobile Constraints

## Visual direction and implementation choices

The project combines authored/imported assets with original procedural meshes, materials, shaders, and runtime assembly. Existing work includes low-poly/procedural raft and construction pieces, textured island and foliage assets, survival props, wildlife, equipment, and a modern touch-first UI. Inspect the current scene and visual scripts before deciding that a model or visual system needs replacement.

Choose the right implementation for the deliverable:

- Use project-native scenes, meshes, materials, shaders, or code for geometry/UI that belongs to the established runtime system.
- Use a reusable imported GLB when rigging, authored shape, animation, or detailed source materials justify it.
- Generate a raster image only when the visual truly needs a bitmap (for example a texture or icon); do not replace an existing vector/code-native visual system with a raster asset unnecessarily.
- Keep gameplay collision, material/visual appearance, interaction radius, animation, camera visibility, and saved state separate but coordinated.

## Existing asset workflow

Runtime visual helpers worth inspecting include `scripts/construction_visual.gd`, `scripts/object_materials.gd`, `scripts/machine_visual.gd`, `scripts/survival_item_visual.gd`, `scripts/garden_visual.gd`, and `scripts/produce_visual.gd`. Procedural/offline GLB generators include:

- `tools/generate_survival_models.gd`
- `tools/generate_advanced_models.gd`
- `tools/generate_wildlife_models.gd`

Preparation/conversion tools include `tools/prepare_island_models.py`, `tools/prepare_mixamo_survivor.gd`, `tools/prepare_sketchfab_models.py`, `tools/prepare_hunting_models.py`, `tools/merge_gltf_animations.py`, and `tools/bake_palette_glb.py`. Generated/runtime models live under `models/`; editable or downloaded sources may live under `3d models/`. Verify current files and scripts before running a pipeline; do not assume a preparation script is harmless or repeatable.

For a new or modified model, check metre scale, pivot/origin, forward/up axes, waterline/ground contact, silhouette, collision shape, material slots, texture paths, skeleton/animation names, import settings, and both first-/third-person framing. Test placement and restoration if it participates in saved gameplay. Keep mesh/material caches and repeated-geometry batching consistent with nearby implementations.

## Licensing and source provenance

Read `ASSET_CREDITS.md` before adding, redistributing, or deriving from any external model, texture, sound, or image. Do not infer a license from a download page, file format, or adjacent asset. Preserve attribution and license terms, record the source and modifications, and keep editable/source files where project conventions require them. Distinguish original procedural work from third-party-derived work. Do not download assets or use external services unless the owner request and environment permissions allow it.

## Mobile performance and packaging

The project targets Godot's Mobile renderer and Jolt. Profile the actual changed scene and existing quality profiles rather than assuming a desktop GPU budget. Prefer bounded population counts, cached materials/resources, MultiMesh or other existing batching for repeated visuals, modest texture/triangle costs, and limited transparent effects, particles, dynamic lights, and shadow casters. Do not introduce per-frame mesh/material creation or expensive global scene searches. Keep physics/collision as simple as the gameplay contract allows.

Consult `scripts/mobile_performance.gd`, `GAME_GUIDE.md`, and existing preview/test tools for current limits. Do not invent universal polygon, texture, light, or FPS limits; measure the target effect and compare quality modes. Imported island textures are required in Android exports: preserve them in export filters. If export presets change, reload Godot's editor export settings and inspect the final packaged data if an APK export was authorized.

