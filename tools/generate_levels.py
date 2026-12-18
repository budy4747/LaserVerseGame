#!/usr/bin/env python3
"""Append deterministic, playable mirror-route levels to world_01.json."""

from __future__ import annotations

import argparse
import json
from pathlib import Path

ADJECTIVES = [
    "Astral", "Aurora", "Azure", "Binary", "Brilliant", "Celestial", "Cobalt", "Cosmic",
    "Crystal", "Distant", "Electric", "Emerald", "Frosted", "Glacial", "Golden", "Hidden",
    "Infinite", "Lunar", "Midnight", "Neon",
]
NOUNS = [
    "Beacon", "Bridge", "Cascade", "Circuit", "Comet", "Corridor", "Crossing", "Current",
    "Delta", "Echo", "Gateway", "Horizon", "Junction", "Lantern", "Meridian", "Passage",
    "Prism", "Relay", "Sequence", "Voyage",
]
COLORS = ["cyan", "blue", "purple", "green", "yellow", "red"]
WORLD_NAMES = [
    "First Light", "Mirror Valley", "Prism Coast", "Neon Frontier", "Crystal Labyrinth",
    "Aurora Circuit", "Quantum Reach", "Stellar Divide", "Infinity Gate", "Ultimate Logic",
]
TIERS = [
    (1, 25, "Tutorial", "Very Easy"),
    (26, 50, "Beginner", "Easy"),
    (51, 100, "Intermediate", "Medium"),
    (101, 150, "Advanced", "Medium-Hard"),
    (151, 200, "Expert", "Hard"),
    (201, 300, "Master", "Very Hard"),
    (301, 400, "Legendary", "Very Hard"),
    (401, 500, "Ultimate", "Expert"),
]


def progression(level_id: int) -> dict:
    world = (level_id - 1) // 50 + 1
    tier, difficulty = TIERS[-1][2:]
    for first, last, candidate_tier, candidate_difficulty in TIERS:
        if first <= level_id <= last:
            tier, difficulty = candidate_tier, candidate_difficulty
            break
    world_name = WORLD_NAMES[world - 1] if world <= len(WORLD_NAMES) else f"World {world}"
    return {
        "world": world,
        "world_name": world_name,
        "tier": tier,
        "difficulty": difficulty,
    }


def mirror_count_for_level(level_id: int) -> int:
    if level_id <= 50:
        return 2
    if level_id <= 100:
        return 3
    if level_id <= 150:
        return 4
    return 5


def make_level(level_id: int, generation_index: int) -> dict:
    # The generated campaign increases route turns at each configured tier.
    mirror_count = mirror_count_for_level(level_id)
    seed = level_id * 7919 + 104729
    vertical_sign = 1 if seed % 2 == 0 else -1
    color = COLORS[(seed // 7) % len(COLORS)]
    adjective = ADJECTIVES[(generation_index // len(NOUNS)) % len(ADJECTIVES)]
    noun = NOUNS[generation_index % len(NOUNS)]

    # Precompute vertical travel so northbound routes start far enough down.
    vertical_lengths = [1 + ((seed * 3 + turn * 11) % 2) for turn in range(mirror_count) if turn % 2 == 0]
    total_vertical = sum(vertical_lengths)
    start_y = (seed % 3) if vertical_sign > 0 else total_vertical + (seed % 3) + 1
    source_position = [0, start_y]
    x, y = source_position
    mirrors = []
    route_cells = {(x, y)}
    max_x, max_y = x, y

    for turn in range(mirror_count):
        if turn % 2 == 0:
            length = 1 + ((seed * 5 + turn * 13) % 2)
            for step in range(1, length + 1):
                route_cells.add((x + step, y))
            x += length
        else:
            length = 1 + ((seed * 3 + turn * 11) % 2)
            for step in range(1, length + 1):
                route_cells.add((x, y + vertical_sign * step))
            y += vertical_sign * length
        max_x, max_y = max(max_x, x), max(max_y, y)
        target_rotation = 1 if vertical_sign > 0 else 0
        mirrors.append({
            "type": "mirror",
            "position": [x, y],
            "rotation": (target_rotation + 1) % 2,
            "movable": True,
        })

    final_length = 1 + ((seed * 17) % 2)
    if (mirror_count - 1) % 2 == 0:
        for step in range(1, final_length + 1):
            route_cells.add((x, y + vertical_sign * step))
        y += vertical_sign * final_length
    else:
        for step in range(1, final_length + 1):
            route_cells.add((x + step, y))
        x += final_length
    receiver_position = [x, y]
    if min(x, y) < 0:
        raise ValueError(f"Generated out-of-bounds receiver for level {level_id}: {receiver_position}")
    max_x, max_y = max(max_x, x), max(max_y, y)

    grid_width = max_x + 1
    grid_height = max_y + 1
    tier = progression(level_id)["tier"]
    minimum_grid = (6, 6)
    if level_id >= 101:
        minimum_grid = (7, 7)
    if level_id >= 151:
        minimum_grid = (8, 8)
    if level_id >= 201:
        minimum_grid = (9, 9)
    if level_id >= 301:
        minimum_grid = (10, 10)
    if level_id >= 401:
        minimum_grid = (10, 11)
    grid_width = max(grid_width, minimum_grid[0])
    grid_height = max(grid_height, minimum_grid[1])
    sources = [{"position": source_position, "direction": "right", "color": color}]
    objects = mirrors + [{"type": "receiver", "position": receiver_position, "color": color}]

    # Master levels add a second, independent receiver route. Legendary and
    # Ultimate tiers teach and then require color filters on those extra routes.
    extra_lanes = 2 if level_id >= 401 else (1 if level_id >= 201 else 0)
    occupied_rows = {
        int(item["position"][1]) for item in objects
    } | {int(source["position"][1]) for source in sources}
    candidate_rows = [row for row in range(grid_height) if row not in occupied_rows]
    if len(candidate_rows) < extra_lanes:
        raise ValueError(f"Not enough clear route rows for level {level_id}")
    for lane_index, lane_y in enumerate(candidate_rows[:extra_lanes]):
        lane_color = COLORS[((seed // 7) + lane_index + 1) % len(COLORS)]
        target_color = lane_color
        if level_id >= 301 and lane_index == 0 or level_id >= 401 and lane_index == 1:
            target_color = COLORS[(COLORS.index(lane_color) + 1) % len(COLORS)]
            objects.append({
                "type": "filter",
                "position": [grid_width // 2, lane_y],
                "color": target_color,
            })
        sources.append({"position": [0, lane_y], "direction": "right", "color": lane_color})
        objects.append({"type": "receiver", "position": [grid_width - 1, lane_y], "color": target_color})

    # Ultimate routes use harmless off-lane blockers to add visual path reading.
    if level_id >= 401:
        obstacle_columns = sorted({1, max(2, grid_width // 2)})
        used_rows = set(candidate_rows[:extra_lanes])
        used_cells = set(route_cells) | {tuple(source["position"]) for source in sources}
        used_cells |= {tuple(item["position"]) for item in objects}
        decoy_y = -1
        for row in range(grid_height):
            if row in used_rows:
                continue
            if all((column, row) not in used_cells for column in obstacle_columns if column < grid_width - 1):
                decoy_y = row
                break
        if decoy_y < 0:
            raise ValueError(f"No clear decoy row for level {level_id}")
        for obstacle_x in obstacle_columns:
            if obstacle_x < grid_width - 1:
                objects.append({"type": "obstacle", "position": [obstacle_x, decoy_y]})

    return {
        "id": level_id,
        **progression(level_id),
        "name": f"{adjective} {noun}",
        "grid_size": [grid_width, grid_height],
        "cell_spacing": 3,
        "board_padding": 12,
        "move_limit": mirror_count + 4,
        "sources": sources,
        "objects": objects,
        "stars": {"three": mirror_count, "two": mirror_count + 2, "one": mirror_count + 4},
    }


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--count", type=int, default=75)
    parser.add_argument("--file", type=Path, default=Path("data/levels/world_01.json"))
    args = parser.parse_args()
    if args.count <= 0:
        raise SystemExit("--count must be positive")

    levels = json.loads(args.file.read_text())
    if not isinstance(levels, list):
        raise SystemExit("Level file root must be an array")
    ids = [int(item["id"]) for item in levels]
    names = {str(item["name"]) for item in levels}
    start_id = max(ids, default=0) + 1
    added = []
    for offset in range(args.count):
        level_id = start_id + offset
        level = make_level(level_id, level_id - 26)
        if level["name"] in names:
            level["name"] = f"{level['name']} {level_id:03d}"
        names.add(level["name"])
        added.append(level)
    levels.extend(added)
    args.file.write_text(json.dumps(levels, indent=2) + "\n")
    print(f"Added {len(added)} levels ({added[0]['id']}–{added[-1]['id']}); total {len(levels)}")


if __name__ == "__main__":
    main()
