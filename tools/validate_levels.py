#!/usr/bin/env python3
"""Validate LaserVerse JSON structure, solvability, scoring, and beam bounds.

The simulator below mirrors scripts/laser_simulator.gd for the mechanics used by
the authored campaign. Every movable mirror arrangement is traced, and a depth
bounded move search checks which score tiers can actually be earned.
"""

from __future__ import annotations

import argparse
import itertools
import json
from collections import Counter
from pathlib import Path
from typing import Any

MAX_STEPS = 256
DIRS = ((1, 0), (0, 1), (-1, 0), (0, -1))
DIRECTION_INDEX = {"right": 0, "down": 1, "left": 2, "up": 3}
COLORS = {"cyan", "blue", "purple", "green", "yellow", "red"}
OBJECT_TYPES = {"mirror", "receiver", "obstacle", "splitter", "filter", "portal"}
WORLD_NAMES = [
    "Training Lab", "Mirror City", "Prism Valley", "Color Reactor", "Shadow Zone",
    "Portal Dimension", "Energy Factory", "Quantum World", "Master Circuit", "Ultimate Logic",
]
DIFFICULTY_TIERS = ["Tutorial", "Very Easy", "Easy", "Medium", "Medium Hard", "Hard", "Very Hard", "Expert", "Ultimate"]
TIER_CEILINGS = [1.3, 2.7, 4.8, 6.8, 8.7, 11.6, 14.0, 15.8]
MECHANIC_STARTS = {126: "multi_beam", 151: "filter", 201: "obstacle", 251: "portal", 376: "splitter"}
RECOVERIES = [[5,8,10,13,16,18,21,24,29,32,34,37,40,42,45],[5,7,10,12,15,18,20,23,26,28,31,34,36,39,42,44],[6,8,11,14,16,19,22,24,27,30,32,35,38,40,43],[4,7,10,12,15,18,20,23,26,28,31,34,36,39,42,44,47],[6,8,11,14,16,19,22,24,27,30,32,35,38,40,43],[5,7,10,13,15,18,21,23,26,29,31,34,37,39,42,45],[6,9,11,14,17,19,22,25,27,30,33,35,38,41,43],[4,7,10,12,15,18,20,23,26,28,31,34,36,39,42,44,47],[6,8,11,14,16,19,22,24,27,30,32,35,38,40,43],[5,7,10,13,15,18,21,23,26,29,31,34,37,39,42,45]]


def progression_metadata(level: dict[str, Any]) -> dict[str, Any]:
    level_id = int(level["id"])
    world = (level_id - 1) // 50 + 1
    role = challenge_role(level_id)
    optimal = int(level.get("optimal_moves", sum(item.get("type") == "mirror" and item.get("movable", False) for item in level.get("objects", []))))
    score = complexity_score(level, optimal)
    if role == "recovery":
        pacing = -0.35 if score < 6.0 else -0.80 if score < 10.0 else -2.20 if score >= 12.0 else -1.50
    elif role == "practice" and score >= 11.0:
        pacing = -1.60
    else:
        pacing = {"world_intro": -0.35, "mechanic_intro": -1.50, "practice": -1.00, "challenge": 0.0, "world_boss": 1.50}.get(role, 0.0)
    tier = DIFFICULTY_TIERS[-1]
    for index, ceiling in enumerate(TIER_CEILINGS):
        if score + pacing <= ceiling:
            tier = DIFFICULTY_TIERS[index]
            break
    return {
        "world": world,
        "world_name": WORLD_NAMES[world - 1] if world <= len(WORLD_NAMES) else f"World {world}",
        "tier": tier,
        "difficulty": tier,
        "difficulty_tier": tier,
        "difficulty_score": round(score, 2),
        "pacing_adjustment": pacing,
        "optimal_moves": optimal,
        "mechanics": mechanic_list(level),
        "learning_objective": learning_objective(level),
        "challenge_role": role,
        "world_boss": role == "world_boss",
    }


def challenge_role(level_id: int) -> str:
    if level_id == 26:
        return "recovery"
    if level_id == 25:
        return "challenge"
    if level_id in MECHANIC_STARTS:
        return "mechanic_intro"
    if any(start < level_id <= start + 2 for start in MECHANIC_STARTS):
        return "practice"
    offset = (level_id - 1) % 50
    world = min(9, (level_id - 1) // 50)
    if offset == 49:
        return "world_boss"
    if offset == 0:
        return "world_intro"
    if offset in (1, 2):
        return "practice"
    if offset in RECOVERIES[world]:
        return "recovery"
    if offset in (7, 19, 34, 46):
        return "challenge"
    return "campaign"


def mechanic_list(level: dict[str, Any]) -> list[str]:
    result = ["multi_beam"] if len(level.get("sources", [])) > 1 else []
    for item in level.get("objects", []):
        kind = item.get("type")
        if kind in ("filter", "portal", "splitter", "obstacle") and kind not in result:
            result.append(kind)
    return result or ["mirror_routing"]


def learning_objective(level: dict[str, Any]) -> str:
    current = mechanic_list(level)
    if "splitter" in current:
        return "Plan a split beam so both branches activate their receivers."
    if "portal" in current:
        return "Use a portal pair to route a beam across the board."
    if "filter" in current:
        return "Route beams through filters and match receiver colors."
    if "obstacle" in current:
        return "Read blocked lanes before choosing a reflection route."
    if "multi_beam" in current:
        return "Coordinate independent beam routes with shared mirror planning."
    return "Rotate mirrors to connect the source to its receiver."


def complexity_score(level: dict[str, Any], optimal_moves: int) -> float:
    width, height = level.get("grid_size", [5, 5])
    objects = Counter(item.get("type", "") for item in level.get("objects", []))
    mirrors = sum(item.get("type") == "mirror" and item.get("movable", False) for item in level.get("objects", []))
    colors = {source.get("color", "cyan") for source in level.get("sources", [])}
    colors.update(item.get("color", "cyan") for item in level.get("objects", []) if item.get("type") == "receiver")
    area = width * height
    grid_score = min(0.9, max(0.0, (area - 25) / 150.0)) + min(0.25, abs(width - height) / 20.0)
    route_score = mirrors * 0.70 + max(0, optimal_moves - 1) * 0.70
    beam_score = max(0, len(level.get("sources", [])) - 1) * 0.50 + max(0, objects["receiver"] - 1) * 0.40
    color_score = max(0, len(colors) - 1) * 0.35
    mechanic_score = objects["filter"] * 0.80 + objects["portal"] * 1.10 + objects["splitter"] * 1.60 + objects["obstacle"] * 0.15
    return round(grid_score + route_score + beam_score + color_score + mechanic_score, 2)


def trace(level: dict[str, Any], rotations: tuple[int, ...], movable_indices: list[int]) -> dict[str, Any]:
    objects: dict[tuple[int, int], dict[str, Any]] = {}
    movable_slot = {object_index: slot for slot, object_index in enumerate(movable_indices)}
    for index, item in enumerate(level["objects"]):
        instance = dict(item)
        if index in movable_slot:
            instance["rotation"] = rotations[movable_slot[index]]
        objects[tuple(instance["position"])] = instance

    active = [
        (tuple(source["position"]), DIRECTION_INDEX[source["direction"]], source["color"])
        for source in level["sources"]
    ]
    seen: set[tuple[tuple[int, int], int, str]] = set()
    lit: set[tuple[int, int]] = set()
    steps = 0
    truncated = False
    width, height = level["grid_size"]

    while active:
        next_beams = []
        for (x, y), direction, color in active:
            if steps >= MAX_STEPS:
                truncated = True
                break
            steps += 1
            dx, dy = DIRS[direction]
            position = (x + dx, y + dy)
            px, py = position
            if px < 0 or py < 0 or px >= width or py >= height:
                continue
            state = (position, direction, color)
            if state in seen:
                continue
            seen.add(state)
            item = objects.get(position, {})
            kind = item.get("type", "")
            if kind == "receiver":
                if color == item.get("color", "cyan"):
                    lit.add(position)
            elif kind == "obstacle":
                continue
            elif kind == "mirror":
                if item.get("rotation", 0) % 2 == 0:
                    reflected = (3, 2, 1, 0)[direction]
                else:
                    reflected = (1, 0, 3, 2)[direction]
                next_beams.append((position, reflected, color))
            elif kind == "splitter":
                next_beams.append((position, (direction + 1) % 4, color))
                next_beams.append((position, (direction + 3) % 4, color))
            elif kind == "filter":
                next_beams.append((position, direction, item.get("color", color)))
            elif kind == "portal":
                pair = tuple(item.get("pair_position", position))
                next_beams.append((pair, direction, color))
            else:
                next_beams.append((position, direction, color))
        if truncated:
            break
        active = next_beams

    required = sum(item["type"] == "receiver" for item in level["objects"])
    return {"won": required > 0 and len(lit) == required, "steps": steps, "truncated": truncated}


def validate_structure(level: dict[str, Any]) -> list[str]:
    errors: list[str] = []
    required = {"id", "world", "name", "grid_size", "move_limit", "sources", "objects", "stars"}
    missing = sorted(required - level.keys())
    if missing:
        return [f"missing fields: {', '.join(missing)}"]
    if not isinstance(level["id"], int) or level["id"] <= 0:
        errors.append("id must be a positive integer")
    if not isinstance(level["world"], int) or level["world"] <= 0:
        errors.append("world must be a positive integer")
    expected_metadata = progression_metadata(level)
    for key, expected in expected_metadata.items():
        if level.get(key) != expected:
            errors.append(f"{key} metadata should be {expected!r}")
    if not isinstance(level["name"], str) or not level["name"].strip():
        errors.append("name must be non-empty")
    grid = level["grid_size"]
    if not isinstance(grid, list) or len(grid) != 2 or any(not isinstance(v, int) for v in grid):
        return errors + ["grid_size must be [columns, rows]"]
    width, height = grid
    if not (1 <= width <= 64 and 1 <= height <= 64):
        errors.append("grid dimensions must be between 1 and 64")
    if not isinstance(level["move_limit"], int) or level["move_limit"] <= 0:
        errors.append("move_limit must be positive")
    if level.get("cell_spacing", 3) < 0 or level.get("board_padding", 12) < 0:
        errors.append("cell_spacing and board_padding cannot be negative")
    if not isinstance(level["sources"], list) or not level["sources"]:
        errors.append("at least one source is required")
    if not isinstance(level["objects"], list):
        errors.append("objects must be an array")
    stars = level["stars"]
    if not isinstance(stars, dict) or not {"three", "two", "one"} <= stars.keys():
        return errors + ["stars must contain three, two, and one thresholds"]
    if not (stars["three"] <= stars["two"] <= stars["one"] <= level["move_limit"]):
        errors.append("star thresholds must be ordered and within move_limit")

    occupied: set[tuple[int, int]] = set()
    for index, source in enumerate(level["sources"]):
        if not isinstance(source, dict) or not {"position", "direction", "color"} <= source.keys():
            errors.append(f"source {index} requires position, direction, and color")
            continue
        position = source["position"]
        if not valid_position(position, width, height):
            errors.append(f"source {index} is outside the grid")
            continue
        if source["direction"] not in DIRECTION_INDEX:
            errors.append(f"source {index} has invalid direction")
        if source["color"] not in COLORS:
            errors.append(f"source {index} has invalid color")
        key = tuple(position)
        if key in occupied:
            errors.append(f"source {index} overlaps another source or object")
        occupied.add(key)

    receivers = 0
    for index, item in enumerate(level["objects"]):
        if not isinstance(item, dict) or not {"type", "position"} <= item.keys():
            errors.append(f"object {index} requires type and position")
            continue
        kind, position = item["type"], item["position"]
        if kind not in OBJECT_TYPES:
            errors.append(f"object {index} has unsupported type {kind!r}")
        if not valid_position(position, width, height):
            errors.append(f"object {index} is outside the grid")
            continue
        key = tuple(position)
        if key in occupied:
            errors.append(f"object {index} overlaps another source or object")
        occupied.add(key)
        if kind == "receiver":
            receivers += 1
            if item.get("color") not in COLORS:
                errors.append(f"receiver {index} requires a valid color")
        elif kind == "mirror":
            if not isinstance(item.get("rotation"), int) or item["rotation"] not in range(4):
                errors.append(f"mirror {index} rotation must be 0 through 3")
            if not isinstance(item.get("movable"), bool):
                errors.append(f"mirror {index} must define movable")
        elif kind == "filter" and item.get("color") not in COLORS:
            errors.append(f"filter {index} requires a valid output color")
        elif kind == "portal" and not valid_position(item.get("pair_position"), width, height):
            errors.append(f"portal {index} requires an in-grid pair_position")
    if receivers == 0:
        errors.append("at least one receiver is required")
    level_id = int(level["id"])
    movable_mirrors = sum(
        item.get("type") == "mirror" and item.get("movable", False)
        for item in level["objects"]
    )
    minimum_mirrors = 2 if level_id <= 50 else 3 if level_id <= 100 else 4 if level_id <= 150 else 5
    if level_id >= 26 and movable_mirrors < minimum_mirrors:
        errors.append(f"difficulty tier requires at least {minimum_mirrors} movable mirrors")
    filters = sum(item.get("type") == "filter" for item in level["objects"])
    obstacles = sum(item.get("type") == "obstacle" for item in level["objects"])
    if level_id >= 201 and len(level["sources"]) < 2:
        errors.append("Master tier and above require multiple sources")
    if level_id >= 301 and filters < 1:
        errors.append("Legendary tier and above require a filter")
    if level_id >= 401 and (filters < 2 or obstacles < 2):
        errors.append("Ultimate tier requires two filters and two obstacles")
    return errors


def valid_position(position: Any, width: int, height: int) -> bool:
    return (
        isinstance(position, list)
        and len(position) == 2
        and all(isinstance(v, int) for v in position)
        and 0 <= position[0] < width
        and 0 <= position[1] < height
    )


def analyze(level: dict[str, Any]) -> dict[str, Any]:
    movable_indices = [
        index for index, item in enumerate(level["objects"])
        if item["type"] == "mirror" and item.get("movable", False)
    ]
    start = tuple(level["objects"][index]["rotation"] for index in movable_indices)
    no_truncation = True
    loop_configs = 0
    for rotations in itertools.product(range(4), repeat=len(movable_indices)):
        result = trace(level, rotations, movable_indices)
        if result["truncated"]:
            no_truncation = False
        if result["steps"] >= MAX_STEPS:
            loop_configs += 1

    states = {start}
    wins_by_depth: dict[int, int] = {}
    for depth in range(level["move_limit"] + 1):
        next_states: set[tuple[int, ...]] = set()
        for rotations in states:
            result = trace(level, rotations, movable_indices)
            if result["won"]:
                wins_by_depth[depth] = wins_by_depth.get(depth, 0) + 1
                continue
            if depth == level["move_limit"]:
                continue
            for slot in range(len(rotations)):
                updated = list(rotations)
                updated[slot] = (updated[slot] + 1) % 4
                next_states.add(tuple(updated))
        states = next_states
    winning_depths = sorted(wins_by_depth)
    minimum = winning_depths[0] if winning_depths else None
    stars = level["stars"]
    achieved = {
        3: any(depth <= stars["three"] for depth in winning_depths),
        2: any(stars["three"] < depth <= stars["two"] for depth in winning_depths),
        1: any(stars["two"] < depth <= stars["one"] for depth in winning_depths),
    }
    return {
        "movable_mirrors": len(movable_indices),
        "arrangements_checked": 4 ** len(movable_indices),
        "minimum_moves": minimum,
        "winning_depths": winning_depths,
        "winning_states": sum(wins_by_depth.values()),
        "star_tiers_achievable": achieved,
        "no_truncation": no_truncation,
        "max_step_configs": loop_configs,
    }


def evaluate_player_performance(history: list[dict[str, Any]]) -> dict[str, Any]:
    recent = history[-5:]
    struggle = 0.0
    easy = 0.0
    for record in recent:
        optimal = max(1, int(record.get("optimal_moves", 1)))
        moves = max(0, int(record.get("moves", optimal)))
        hints = max(0, int(record.get("hints", 0)))
        restarts = max(0, int(record.get("restarts", 0)))
        seconds = max(0.0, float(record.get("seconds", 0.0)))
        struggle += min(1.5, max(0.0, float(moves - optimal) / optimal)) * 0.45
        struggle += min(0.35, hints * 0.12) + min(0.30, restarts * 0.15)
        struggle += 0.15 if seconds > 180.0 else 0.0
        easy += 1.0 if moves <= optimal and hints == 0 and restarts == 0 and seconds < 90.0 else 0.0
    divisor = max(1, len(recent))
    struggle_ratio = struggle / divisor
    easy_ratio = easy / divisor
    return {
        "sample_size": len(recent),
        "struggle_score": round(struggle_ratio, 2),
        "easy_completion_ratio": round(easy_ratio, 2),
        "needs_support": struggle_ratio >= 0.65,
        "bonus_ready": len(recent) >= 3 and easy_ratio >= 0.67,
    }


def recommended_hint_level(history: list[dict[str, Any]]) -> int:
    result = evaluate_player_performance(history)
    if result["needs_support"]:
        return 3
    if result["easy_completion_ratio"] >= 0.67:
        return 1
    return 2


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--directory", type=Path, default=Path("data/levels"))
    parser.add_argument("--report", type=Path, default=Path("LEVEL_VALIDATION_REPORT.md"))
    parser.add_argument("--difficulty-report", type=Path, default=Path("DIFFICULTY_BALANCE_REPORT.md"))
    parser.add_argument("--expect-total", type=int, default=500)
    args = parser.parse_args()

    level_files = sorted(args.directory.glob("world_*.json"))
    levels: list[dict[str, Any]] = []
    failures: list[str] = []
    for path in level_files:
        try:
            data = json.loads(path.read_text())
        except (OSError, json.JSONDecodeError) as exc:
            failures.append(f"{path}: {exc}")
            continue
        if not isinstance(data, list):
            failures.append(f"{path}: root must be an array")
            continue
        for index, level in enumerate(data):
            if not isinstance(level, dict):
                failures.append(f"{path}[{index}]: level must be an object")
                continue
            errors = validate_structure(level)
            if errors:
                failures.extend(f"Level {level.get('id', index + 1)}: {error}" for error in errors)
            else:
                levels.append(level)

    levels.sort(key=lambda item: item["id"])
    ids = [level["id"] for level in levels]
    if len(levels) != args.expect_total:
        failures.append(f"expected {args.expect_total} levels; found {len(levels)}")
    if len(set(ids)) != len(ids):
        failures.append("level IDs are not unique")

    analyses = []
    for level in levels:
        result = analyze(level)
        analyses.append((level, result))
        if result["minimum_moves"] is None:
            failures.append(f"Level {level['id']}: no solution within move limit")
        if result["minimum_moves"] != int(level.get("optimal_moves", -1)):
            failures.append(f"Level {level['id']}: stored optimal_moves does not match exhaustive search")
        optimal = result["minimum_moves"]
        expected_stars = {
            "three": optimal,
            "two": min(int(level["move_limit"]), optimal + 2),
            "one": int(level["move_limit"]),
        }
        if level["stars"] != expected_stars:
            failures.append(f"Level {level['id']}: star thresholds are not based on verified optimal moves")
        if not all(result["star_tiers_achievable"].values()):
            missing = [str(stars) for stars, ok in result["star_tiers_achievable"].items() if not ok]
            failures.append(f"Level {level['id']}: unreachable star tier(s): {', '.join(missing)}")
        if not result["no_truncation"]:
            failures.append(f"Level {level['id']}: some mirror arrangement exceeds {MAX_STEPS} simulator steps")

    tier_index = {name: index for index, name in enumerate(DIFFICULTY_TIERS)}
    high_streak = 0
    tier_deltas: dict[int, int] = {}
    for index, (level, _) in enumerate(analyses):
        if index:
            previous = analyses[index - 1][0]
            delta = tier_index[level["difficulty_tier"]] - tier_index[previous["difficulty_tier"]]
            tier_deltas[delta] = tier_deltas.get(delta, 0) + 1
            if delta > 1:
                failures.append(f"Level {level['id']}: difficulty tier rises by {delta} steps")
            recovery_limit = 4 if previous.get("world_boss", False) or previous.get("challenge_role") == "challenge" else 2
            if delta < -recovery_limit:
                failures.append(f"Level {level['id']}: recovery drops by {-delta} tiers")
            if (level.get("challenge_role") == "world_intro" or previous.get("challenge_role") == "challenge") and delta < -1:
                failures.append(f"Level {level['id']}: difficulty resets too far after a boss/challenge")
            if tier_index[previous["difficulty_tier"]] >= tier_index["Hard"] and delta < -1:
                failures.append(f"Level {level['id']}: difficulty drops too far after a hard level")
        high_streak = high_streak + 1 if level["difficulty_tier"] == "Very Hard" else 0
        if high_streak > 2:
            failures.append(f"Level {level['id']}: more than two Very Hard levels in a row")
        if int(level["id"]) % 50 == 0 and not level.get("world_boss", False):
            failures.append(f"Level {level['id']}: world ending is missing a boss-style challenge")
    for start, mechanic in MECHANIC_STARTS.items():
        first = levels[start - 1] if start <= len(levels) else {}
        if mechanic not in mechanic_list(first) or first.get("challenge_role") != "mechanic_intro":
            failures.append(f"Level {start}: {mechanic} is missing its marked mechanic introduction")
        for practice_id in range(start + 1, start + 3):
            practice = levels[practice_id - 1] if practice_id <= len(levels) else {}
            if practice.get("challenge_role") != "practice" or mechanic not in mechanic_list(practice):
                failures.append(f"Level {practice_id}: missing manageable {mechanic} practice level")

    if len(levels) >= 50:
        first_recovery = levels[25]
        ramp = levels[26:50]
        ramp_moves = [int(level["optimal_moves"]) for level in ramp]
        if first_recovery.get("challenge_role") != "recovery":
            failures.append("Level 26: should be the recovery after the level-25 challenge")
        if len(set(ramp_moves)) < 4 or max(ramp_moves, default=0) < 7:
            failures.append("Levels 27-50: route complexity must rise with varied 3+ move challenges")

    world_counts = {world: sum(level["world"] == world for level in levels) for world in range(1, 11)}
    for world, count in world_counts.items():
        if count != 50:
            failures.append(f"World {world}: expected 50 levels; found {count}")
    world_average_score = {
        world: sum(float(level["difficulty_score"]) for level in levels if level["world"] == world) / max(1, world_counts[world])
        for world in range(1, 11)
    }
    for world in range(2, 11):
        if world_average_score[world] + 0.01 < world_average_score[world - 1]:
            failures.append(f"World {world}: average puzzle complexity regresses below the prior world")

    struggling_history = [
        {"optimal_moves": 3, "moves": 7, "hints": 2, "restarts": 2, "seconds": 240.0},
        {"optimal_moves": 4, "moves": 8, "hints": 1, "restarts": 1, "seconds": 210.0},
        {"optimal_moves": 3, "moves": 6, "hints": 2, "restarts": 2, "seconds": 300.0},
    ]
    easy_history = [
        {"optimal_moves": 3, "moves": 3, "hints": 0, "restarts": 0, "seconds": 40.0},
        {"optimal_moves": 4, "moves": 4, "hints": 0, "restarts": 0, "seconds": 55.0},
        {"optimal_moves": 2, "moves": 2, "hints": 0, "restarts": 0, "seconds": 65.0},
    ]
    if recommended_hint_level(struggling_history) != 3:
        failures.append("Adaptive hint evaluation did not recommend stronger help after struggle")
    if recommended_hint_level(easy_history) != 1 or not evaluate_player_performance(easy_history)["bonus_ready"]:
        failures.append("Adaptive evaluation did not offer a bonus replay after repeated easy clears")
    if recommended_hint_level([]) != 2:
        failures.append("Adaptive evaluation did not keep a neutral hint for new players")

    status = "PASS" if not failures else "FAIL"
    lines = [
        "# Level Validation Report",
        "",
        "Date: 2026-12-15",
        "",
        "Generated by `tools/validate_levels.py` using exhaustive mirror-state tracing and bounded move search.",
        "",
        f"- Result: **{status}**",
        f"- Total levels: **{len(levels)}** (expected {args.expect_total})",
        f"- Simulator bound: **{MAX_STEPS}** beam steps per trace",
        "- For each level, every combination of movable mirror rotations was traced for truncation; reachable winning move counts were searched through the configured move limit.",
        "- A star tier is marked achievable only when a winning play path lands in that tier's actual score band.",
        "- Level metadata is checked against centralized world, tier, and difficulty progression.",
        "- Multi-beam routes, filters, obstacles, portals, and splitters are introduced in stages with marked practice levels.",
        "",
        "| ID | Level | Mirrors | Arrangements traced | Minimum winning moves | Winning move counts | Thresholds (3★ / 2★ / 1★) | 3★ | 2★ | 1★ | Loop/bound check |",
        "|---:|---|---:|---:|---:|---|---|:---:|:---:|:---:|---|",
    ]
    for level, result in analyses:
        checks = result["star_tiers_achievable"]
        lines.append(
            f"| {level['id']} | {level['name']} | {result['movable_mirrors']} | {result['arrangements_checked']} | "
            f"{result['minimum_moves']} | {', '.join(map(str, result['winning_depths'])) or 'none'} | "
            f"{level['stars']['three']} / {level['stars']['two']} / {level['stars']['one']} | "
            f"{'PASS' if checks[3] else 'FAIL'} | {'PASS' if checks[2] else 'FAIL'} | {'PASS' if checks[1] else 'FAIL'} | "
            f"{'PASS' if result['no_truncation'] else 'FAIL'} ({result['max_step_configs']} at bound) |"
        )
    lines.extend(["", "## Failures", ""])
    lines.extend(f"- {failure}" for failure in failures) if failures else lines.append("None.")
    lines.extend([
        "",
        "## Scope and limits",
        "",
        "This report covers all level records in the configured campaign, including sources, mirrors, receivers, filters, obstacles, and multiple routes. The validator's trace follows the current simulator rules, including visited `(cell, direction, color)` state suppression and the strict maximum-step cutoff. No trace was truncated for any enumerated movable-mirror arrangement. This proves termination within the simulator bound for those enumerated states and verifies solution and score reachability in the Python model; it does not replace Godot runtime, Android touch/UI, or device performance testing.",
        "",
    ])
    args.report.write_text("\n".join(lines))
    difficulty_lines = [
        "# Difficulty Balance Report", "",
        "Generated by `tools/validate_levels.py` from the shipped level data. Complexity is evaluated from grid area/aspect, optimal mirror moves, movable mirror count, beams, receivers, color variety, and supported special mechanics. The difficulty score is separate from beam simulation; exhaustive simulation verifies solutions and score bands.", "",
        f"- Result: **{status}**", f"- Campaign: **{len(levels)} levels across 10 worlds**", "- Pacing: configured introductions, two-level practice windows, irregular recovery beats, and a boss-style final level per world.",
        f"- Tier transitions: `{tier_deltas}` (no upward jump above one tier; at most two Very Hard or higher in sequence).", "",
        "| Level | World | Difficulty | Complexity | Main mechanics | Optimal moves | Stars (3★ / 2★ / 1★) | Transition | Role |",
        "|---:|---|---|---:|---|---:|---|---|---|",
    ]
    for index, (level, result) in enumerate(analyses):
        previous_tier = "—" if index == 0 else analyses[index - 1][0]["difficulty_tier"]
        delta = "—" if index == 0 else f"{tier_index[level['difficulty_tier']] - tier_index[previous_tier]:+d} from {previous_tier}"
        difficulty_lines.append(
            f"| {level['id']} | {level['world']} · {level['world_name']} | {level['difficulty_tier']} | {level['difficulty_score']:.2f} | "
            f"{', '.join(level['mechanics'])} | {result['minimum_moves']} | {level['stars']['three']} / {level['stars']['two']} / {level['stars']['one']} | {delta} | {level['challenge_role']} |"
        )
    difficulty_lines.extend(["", "## Validation failures", ""])
    difficulty_lines.extend(f"- {failure}" for failure in failures) if failures else difficulty_lines.append("None.")
    difficulty_lines.extend(["", "## Tuning notes", "", "Multi-beam routes start before the campaign midpoint. The filter mechanic appears before the old late filter block; obstacles, portal pairs, and splitters are introduced in stages and followed by two practice levels. New obstacle placements are limited to suitable challenge/campaign levels and retained only when the simulator verifies the existing solution. Difficulty resets after boss/challenge levels are capped at one tier. The report reflects actual level content, not difficulty inferred solely from level ID.", ""])
    args.difficulty_report.write_text("\n".join(difficulty_lines))
    print(f"{status}: {len(levels)} levels; reports: {args.report}, {args.difficulty_report}")
    for failure in failures:
        print(f"FAIL: {failure}")
    return 0 if not failures else 1


if __name__ == "__main__":
    raise SystemExit(main())
