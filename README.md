# LaserVerse

A portrait, touch-first Godot 4 laser puzzle foundation. The first playable screen is a small training campaign with grid-based deterministic beam simulation, rotatable mirrors, receivers, move counting, undo, restart, and a contextual hint.

## Open and run

Open this folder in Godot 4.x Standard and run `scenes/main.tscn`. Tap **PLAY**, then tap the mirror in the board to rotate it. The project targets the Godot GL Compatibility renderer for broad mobile support and uses a 720×1280 logical portrait canvas.

## Project map

- `scripts/laser_simulator.gd`: deterministic grid beam rules and visited-state loop protection.
- `scripts/game.gd`: touch UI, board rendering, level interactions, undo/restart.
- `data/levels/world_01.json`: initial hand-authored training boards.
- `ENVIRONMENT_REPORT.md`: detected build environment and setup instructions.
- `DEVELOPMENT_LOG.md`: implementation milestones and known gaps.
- `ANDROID_BUILD_GUIDE.md`: Android setup and export steps.
- `LEVEL_CREATION_GUIDE.md`: level JSON format and validation notes.

Android export is not yet available in the inspected environment. See the environment report.
# LaserVerse
