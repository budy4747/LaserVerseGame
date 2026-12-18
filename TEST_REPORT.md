# Test Report

Date: 2026-12-14

## Verified through Godot MCP before the latest save integration

- Godot 4.8 editor loaded the project; the editor error and warning panel reported zero entries.
- Runtime expression checks covered all eight incoming-direction/mirror-orientation reflection combinations, receiver color mismatch, multiple sources, and solved/unsolved traces for all three existing levels.
- Direct game-context checks covered mirror touch gating, undo, move-limit game-over and undo recovery, and hint output.
- UI interaction checks covered pause/resume, restart from pause, pause-to-level selection, and selecting another level.
- Before the campaign expansion, Level Manager loaded the original 3 levels with no schema errors.

These were targeted MCP checks, not an automated test-suite run. They preceded the newest SaveManager, locked-level UI, and completion-action wiring.

## Current checks

- Godot MCP gameplay smoke checks: **passed** for active restart, hint output, pause, paused-input rejection, resume, undo through the visible button, pause-to-level selection, Level 2 solution, completion saving/unlock, Next Level, and a two-mirror Level 3 solution.
- Hint auto-connect check: **passed** on Level 1. One press rotated the solution mirror, activated the receiver, and entered `LEVEL_COMPLETED` with the completion action available.
- Follow-up progression check: **passed**; activating the completion screen's Next Level button opened Level 2 in `PLAYING` with 0 moves.
- Next Level completion handoff after the latest fix: **passed** end to end. Solved Level 2, confirmed the `NextLevelButton` appeared below the result area and above the footer controls, activated it through the visible button, and confirmed Level 3 opened in PLAYING with zero moves.
- Scrollable level list: **passed** in the live scene; the scroll container held all 25 buttons, scrolled to its maximum offset, and launched Level 25 after temporary in-memory unlock state. The saved progression was reloaded afterward.
- Footer button labels are restored on the actual Button controls (with visually transparent built-in text), so Godot can identify and invoke Undo/Restart/Hint.
- `python3 tools/validate_levels.py --expect-total 425`: **passed**. Checked all 425 schemas/IDs, exhaustive mirror states (16 to 1,024 configurations per level), bounded traces, solvability within move limit, and reachable 1/2/3-star score bands.
- `python3 -m py_compile tools/validate_levels.py`: **passed** (cache redirected to `/private/tmp` because the default Python cache location is outside the writable workspace).
- Godot MCP project reload succeeded; `game.gd`, `UIManager`, and `LevelManager` validators passed; editor reported 0 errors and 0 warnings after the compact-button and hint changes.
- Live Godot LevelManager load: **passed**; the main scene reported 425 levels and 0 load errors.
- `validate_script`: LevelManager, SaveManager, UIManager, GridManager, InputRouter, and ScoringManager passed.
- `validate_script`: main game and test runner returned generic syntax code 43. This MCP validator also returned code 43 for the previously runtime-verified simulator, so the result is inconclusive; it is not recorded as a confirmed parser failure.
- Main scene opened and `play_scene` returned `playing: true`.
- Editor errors/warnings after project reload: 0 / 0.
- Runtime inspection and scene-tree calls then timed out. The newest save/progression integration could not be confirmed in the running game.
- Automated regression test scene: not executed. The Godot CLI is not available in the shell, and the MCP runtime bridge did not respond to runtime inspection.
- Desktop mouse board routing is implemented; simulated MCP mouse clicks were queued but did not produce a confirmed mirror rotation. The regression runner now includes screen-touch, mouse-button, and right-button input-routing cases, but that runner has not been executed.
- Android build/device tests: not executed; see `ANDROID_BUILD_GUIDE.md`.

## Not yet verified

- Save write/load, backup recovery, corrupt-save recovery, persistence after application restart, and progression unlock behavior.
- Physical touchscreen input on Android and desktop mouse event delivery.
- Responsive UI on multiple aspect ratios and Android safe areas.
- Android export, physical safe-area behavior, and device performance.

## Responsive gameplay update (2026-12-15)

- Campaign expanded and validated at 500 levels; see `LEVEL_VALIDATION_REPORT.md`.
- Godot responsive regression scene: **64 checks passed, 0 failures** across 360×640, 720×1280, and 1080×2340 viewports and six grid sizes; see `RESPONSIVE_UI_TEST_REPORT.md`.
- Follow-up layout fix: removed the oversized empty playfield border; the visible neon frame now hugs the grid. Regression coverage now checks all 500 grids against that frame on a 360×640 viewport (**65 checks passed, 0 failures**).
- Live game loaded all 500 records with zero load errors. The level selector contained 500 buttons in a 3-column scroll list.
- Live Level 1 → 86 transition changed the grid from 5×5 to 6×6 while showing accurate World 2 / Mirror Valley / Intermediate / Medium metadata.
- Live tap, undo, and reload checks passed: one move, undo to zero, and reload with an empty undo stack.
- Physical Android safe-area/device testing remains outstanding.

Do not interpret zero editor errors as proof of gameplay correctness.
