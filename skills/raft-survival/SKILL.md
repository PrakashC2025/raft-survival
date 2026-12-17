---
name: raft-survival
description: Understand and safely improve this Ocean Survival Godot project, including gameplay and GDScript, mobile input and performance, save compatibility, and 3D assets. Use for work in this repository, not unrelated Godot projects.
---

# Raft Survival Project Skill

Use this skill when working in this repository. It is a project handover and decision guide, not a promise that any change can be made bug-free. The authoritative details are the current owner instructions, live source, and `GAME_GUIDE.md`; this skill summarizes durable contracts and points to deeper references.

## Before changing anything

1. Follow the latest owner request and repository `AGENTS.md` instructions. Read `GAME_GUIDE.md` before gameplay, architecture, save, control, build, or asset changes.
2. Check `git status` and inspect relevant diffs before editing. Preserve unrelated source edits, assets, tests, and player saves. Treat `DOCUMENTATION.md` as historical unless the owner says otherwise.
3. Trace the actual path through scenes, signals, input, inventory, and save/restore code. `scripts/player.gd` coordinates many systems; do not assume a similarly named helper owns the complete behavior.
4. Make the smallest coherent change, then verify the affected behavior using isolated test data. Update the guide and asset/build notes when the change affects them.

## Non-negotiable project contracts

- Do not export or build an APK unless the owner asks. The owner currently builds it manually.
- Preserve the temporary, once-per-save testing grant: 2,000 each of Wood, Rope, Plastic, Barrel, Stone, and Metal. Do not silently disable, refill, or rebalance it.
- Never reset or use the owner's normal `user://` save directory as a test fixture. Use `tools/verify_source.ps1` and its isolated storage. Its staging project uses junctions to live project folders; never recursively delete through those junctions.
- Preserve per-finger touch ownership and release held actions on cancellation, modal opening, pause, focus loss, and teardown. Maintain first- and third-person visuals and correct action origins.
- Inventory rewards, crafting, refunds, and exchanges must be capacity-safe. If an inventory transfer fails, keep the source reward/item; do not destroy it or charge ingredients.
- Preserve raft-local foundation identity, support/overlap rules, and saved transforms. Do not replace the actual grid/support model with center-distance guesses.
- If changing ocean vertex waves, keep `scripts/ocean.gd` CPU height/slope sampling consistent with `shaders/main.gdshader` and dependent buoyancy/contact effects.
- Keep existing saves readable. New fields need safe defaults and malformed data handling; renamed identifiers need an explicit migration.
- Do not claim zero bugs, Android performance, touch correctness, or APK contents without evidence that actually tests those things.

## Reference guides

Read only the supporting material relevant to the current task, alongside the live files:

- [Project goals and architecture](references/project-and-architecture.md)
- [Controls and end-to-end gameplay flows](references/controls-and-gameplay-flow.md)
- [Gameplay and GDScript contracts](references/gameplay-contracts.md)
- [Save compatibility and verification](references/saves-and-verification.md)
- [3D assets, art pipeline, and mobile constraints](references/art-and-assets.md)

For detailed current feature behavior, controls, constants, remaining issues, or manual export steps, use the appropriate section of `GAME_GUIDE.md`. For third-party provenance and licensing, use `ASSET_CREDITS.md`. If a reference and live source disagree, investigate and report the discrepancy; do not blindly copy stale values.

For a control change, new feature, or cross-system bug, read the controls/flow reference first. Use its quick trace and regression checklists, then confirm every binding and state branch against current code before editing.

## Task completion

Report the files changed and the checks actually run. Distinguish headless/source tests from rendered desktop checks, Android package inspection, and real-device testing. Do not imply a stronger level of verification than was performed.
