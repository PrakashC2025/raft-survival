# Save Compatibility and Verification

## Save paths and compatibility

The main save is `user://raft_save.json`; quick save is `user://raft_quicksave.json`. Inventory also uses `user://raft_save.key` and backup/recovery files (`.bak`). Settings are stored separately in `user://settings.cfg`. The platform-specific `user://` directory belongs to the player and is never a resettable test directory.

The current logical payload version is 1. New writes use an authenticated AES-256-CBC envelope with HMAC-SHA256; older plaintext saves remain readable. Confirm exact implementation in `scripts/inventory.gd` and related save/restore code before modifying it. Preserve authentication, backups, recovery and legacy loading rather than weakening them to simplify a test.

Built-object records use a type identifier (`t`) and a 12-float raft-local transform (`x`), with optional per-object state such as cost, plant/moisture, sand, survival, or station job. Do not substitute a world transform. Add new fields as optional with a backwards-compatible default; reject malformed, non-finite, out-of-range, unknown, or structurally invalid values safely. For renames or changed semantics, write and test an explicit migration. Do not bump a format version without defining detection, migration, failure, and backup behavior.

Test the actual lifecycle affected: new save, old/missing optional fields, Continue, quick save/load, backup recovery, New Game reset, interrupted actions, structures, and any platform-specific path. Do not claim every transient world object persists; check the guide and source for what is intentionally serialized.

## Safe source verification

Use the project's `tools/verify_source.ps1` harness. Example (adjust the Godot executable path to the installed version):

```powershell
$godot = 'C:\Program Files\Godot\Godot_v4.7.1-stable_mono_win64\Godot_v4.7.1-stable_mono_win64_console.exe'
.\tools/verify_source.ps1 -GodotPath $godot
```

To run a focused fixture, pass its filename from `tests/`, for example:

```powershell
.\tools/verify_source.ps1 -GodotPath $godot -Tests @('rope_smoke.gd')
```

The harness stages a source-check project under `build/`, uses junctions to live source/assets, and sets a unique custom Godot user-data directory. Never recursively delete the staging directory through its junctions. Do not alter the harness to point at, clear, or overwrite the owner's normal `user://` data. Choose the smallest relevant suites first, then the broader suite when the change crosses systems. Inspect logs and the actual exit/result rather than relying only on a printed summary.

Tests may create project-local build/log artifacts. Preserve unrelated existing build artifacts and do not delete data whose ownership is unclear. `git diff --check` can catch whitespace errors but is not behavioral validation.

## Match evidence to claims

- Headless source tests validate only their tested code paths; they do not prove rendered behavior, phone FPS, thermals, or Android touch behavior.
- Desktop Mobile-renderer previews can assess selected visuals and renderer errors, not Android device performance or all quality profiles.
- An APK must be freshly exported and package-inspected to claim it includes a source change. The owner currently handles exports; do not export unless asked.
- Real-device claims require actual testing on the relevant device and scenario.

If owner requests an Android export, follow `BUILD_ANDROID.md` and the manual export/package-check instructions in `GAME_GUIDE.md`. Reload editor export settings after external preset edits, retain required imported island textures, and inspect the actual package if an APK export was authorized.

