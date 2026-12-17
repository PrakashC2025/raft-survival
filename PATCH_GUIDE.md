# Raft Survival (`PrakashC2025/raft-survival`) — Verified Fix for `survival_progression.gd` (Lines 308, 324, 325)

## Why Those 4 Parse Errors (+ 21 Cascading Errors) Happened

1. **`survival_progression.gd:308, 324, 325` Parse Errors**:
   - Lines 308–348 at the bottom of the earlier `survival_progression.gd` called `TORCH_CYCLE.DURATION`, `wall_script.create(lit)`, and `wall_script.orient_to_surface(hit_normal)`, which do not exist in `res://scripts/torch_cycle.gd` or `res://scripts/wall_torch.gd`.
   - Because `survival_progression.gd` failed to compile at startup (`main_menu.gd:635`), the `SurvivalProgression` node on `Player` had no script attached, causing **21 cascading errors** when `player.gd`, `survival_hud.gd`, and `fire_actions.gd` tried to call `SurvivalProgression` methods!
2. **How It Is Fixed Now**:
   - Replaced the bottom section of `scripts/survival_progression.gd` with the **100% exact verbatim lines 230–330 from `PrakashC2025/raft-survival`** (`held_torch_caption()`, `use_torch()` delegating `"torch_light"`, `"torch_mount"`, and `"torch_off"` to `player.get_node("FireActions").start(...)`, `extinguish_torch()`, `_update_mount_preview()`, and `fire_source_ready()`).
   - Verified zero references to `DURATION`, `wall_script.create`, or `orient_to_surface`.

## How to Apply in 5 Seconds

1. Extract `raft_survival_repo_fixes.zip` into your `raft-survival` folder and double-click **`RESTORE_AND_FIX.bat`** (which automatically runs `git checkout -- scripts/` to restore any other modified scripts and copies the 5 verified scripts into `scripts/`), **or** copy `scripts/survival_progression.gd` from the zip (or via the **📋 Copy `survival_progression.gd`** button in Canvas) into `raft-survival/scripts/survival_progression.gd`.
2. In Godot 4.7, click **Project → Reload Current Project** and press **F5**.
