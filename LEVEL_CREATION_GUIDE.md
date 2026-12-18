# Level Creation Guide

Levels are JSON arrays in `data/levels/world_XX.json`. Each level has a unique numeric `id`, `world`, `name`, `[columns, rows]` grid size, `move_limit`, sources, objects, and star thresholds.

Sources use an in-grid `[x,y]` position, direction (`right`, `down`, `left`, `up`), and color. Existing object types are `mirror`, `receiver`, `obstacle`, `splitter`, `filter`, and `portal`; portal pairing uses `pair_position`.

Generate another deterministic 400-level campaign block with:

```sh
python3 tools/generate_levels.py --count 400
```

Run the structural, exhaustive mirror-configuration, move-count, star-tier, and beam-bound validator with:

```sh
python3 tools/validate_levels.py --expect-total 425
```

The validator mirrors the current simulator's beam stepping and visited-state loop handling. It verifies that every generated solution and score band is reachable within the configured move limit and that no enumerated orientation is cut off by the maximum-step bound. It is a development-time simulator check; Godot touch playtesting and device verification are still required.
