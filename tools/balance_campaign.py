#!/usr/bin/env python3
"""Balance supported mechanics in the existing campaign and regenerate metadata."""

from __future__ import annotations

import argparse
import importlib.util
import json
import math
import random
from collections import Counter
from pathlib import Path
from typing import Any

ROOT = Path(__file__).resolve().parents[1]
LEVELS_PATH = ROOT / "data/levels/world_01.json"
VALIDATOR_PATH = ROOT / "tools/validate_levels.py"
TIERS = ["Tutorial", "Very Easy", "Easy", "Medium", "Medium Hard", "Hard", "Very Hard", "Expert", "Ultimate"]
CEILINGS = [1.3, 2.7, 4.8, 6.8, 8.7, 11.6, 14.0, 15.8]
WORLD_NAMES = [
    "Training Lab", "Mirror City", "Prism Valley", "Color Reactor", "Shadow Zone",
    "Portal Dimension", "Energy Factory", "Quantum World", "Master Circuit", "Ultimate Logic",
]
COLORS = ["cyan", "blue", "purple", "green", "yellow", "red"]
RECOVERIES = [[5,8,10,13,16,18,21,24,29,32,34,37,40,42,45],[5,7,10,12,15,18,20,23,26,28,31,34,36,39,42,44],[6,8,11,14,16,19,22,24,27,30,32,35,38,40,43],[4,7,10,12,15,18,20,23,26,28,31,34,36,39,42,44,47],[6,8,11,14,16,19,22,24,27,30,32,35,38,40,43],[5,7,10,13,15,18,21,23,26,29,31,34,37,39,42,45],[6,9,11,14,17,19,22,25,27,30,33,35,38,41,43],[4,7,10,12,15,18,20,23,26,28,31,34,36,39,42,44,47],[6,8,11,14,16,19,22,24,27,30,32,35,38,40,43],[5,7,10,13,15,18,21,23,26,29,31,34,37,39,42,45]]


def load_validator():
    spec = importlib.util.spec_from_file_location("level_validator", VALIDATOR_PATH)
    module = importlib.util.module_from_spec(spec)
    assert spec and spec.loader
    spec.loader.exec_module(module)
    return module


def world_for(level_id: int) -> int:
    return (level_id - 1) // 50 + 1


def role_for(level_id: int) -> str:
    if level_id == 26:
        return "recovery"
    if level_id == 25:
        return "challenge"
    mechanic_starts = {126, 151, 201, 251, 376}
    if level_id in mechanic_starts:
        return "mechanic_intro"
    if any(start < level_id <= start + 2 for start in mechanic_starts):
        return "practice"
    offset = (level_id - 1) % 50
    world = world_for(level_id) - 1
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


def pacing_for(role: str, score: float) -> float:
    if role == "recovery":
        return -0.35 if score < 6.0 else -0.80 if score < 10.0 else -2.20 if score >= 12.0 else -1.50
    if role == "practice" and score >= 11.0:
        return -1.60
    return {"world_intro": -0.35, "mechanic_intro": -1.50, "combo_intro": -1.80, "practice": -1.00, "challenge": 0.0, "world_boss": 1.50}.get(role, 0.0)


def tier_for(score: float) -> str:
    for index, ceiling in enumerate(CEILINGS):
        if score <= ceiling:
            return TIERS[index]
    return TIERS[-1]


def mechanics(level: dict[str, Any]) -> list[str]:
    result = []
    if len(level["sources"]) > 1:
        result.append("multi_beam")
    for item in level["objects"]:
        kind = item.get("type")
        if kind in ("filter", "portal", "splitter", "obstacle") and kind not in result:
            result.append(kind)
    return result or ["mirror_routing"]


def objective(level: dict[str, Any]) -> str:
    current = mechanics(level)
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


def complexity(level: dict[str, Any], optimal_moves: int) -> float:
    width, height = level["grid_size"]
    objects = Counter(item["type"] for item in level["objects"])
    movable_mirrors = sum(item.get("type") == "mirror" and item.get("movable", False) for item in level["objects"])
    colors = {source.get("color", "cyan") for source in level["sources"]}
    colors.update(item.get("color", "cyan") for item in level["objects"] if item.get("type") == "receiver")
    area = width * height
    grid_score = min(0.9, max(0.0, (area - 25) / 150.0)) + min(0.25, abs(width - height) / 20.0)
    route_score = movable_mirrors * 0.70 + max(0, optimal_moves - 1) * 0.70
    beam_score = max(0, len(level["sources"]) - 1) * 0.50 + max(0, objects["receiver"] - 1) * 0.40
    color_score = max(0, len(colors) - 1) * 0.35
    mechanic_score = objects["filter"] * 0.80 + objects["portal"] * 1.10 + objects["splitter"] * 1.60 + objects["obstacle"] * 0.15
    return round(grid_score + route_score + beam_score + color_score + mechanic_score, 2)


def add_route(level: dict[str, Any], validator) -> bool:
    width, height = level["grid_size"]
    occupied = {tuple(item["position"]) for item in level["objects"]}
    occupied.update(tuple(source["position"]) for source in level["sources"])
    rows = sorted(range(height), key=lambda y: (abs(y - height / 2), y))
    colors = set(COLORS)
    colors.discard(level["sources"][0]["color"])
    lane_color = sorted(colors)[level["id"] % len(colors)]
    for row in rows:
        cells = [(0, row), (width - 1, row)]
        if any(cell in occupied for cell in cells):
            continue
        candidate = json.loads(json.dumps(level))
        candidate["sources"].append({"position": [0, row], "direction": "right", "color": lane_color})
        candidate["objects"].append({"type": "receiver", "position": [width - 1, row], "color": lane_color})
        if solution_wins(candidate, validator):
            level.update(candidate)
            return True
    return False


def solution_rotations(level: dict[str, Any]) -> tuple[int, ...]:
    return tuple((item["rotation"] + 1) % 2 for item in level["objects"] if item["type"] == "mirror" and item.get("movable", False))


def solution_wins(level: dict[str, Any], validator) -> bool:
    indices = [i for i, item in enumerate(level["objects"]) if item["type"] == "mirror" and item.get("movable", False)]
    return validator.trace(level, solution_rotations(level), indices)["won"]


def has_shorter_solution(level: dict[str, Any], turns: int, validator) -> bool:
    indices = [i for i, item in enumerate(level["objects"]) if item["type"] == "mirror" and item.get("movable", False)]
    start = tuple(level["objects"][index]["rotation"] for index in indices)
    states = {start}
    for _depth in range(turns):
        next_states = set()
        for state in states:
            if validator.trace(level, state, indices)["won"]:
                return True
            for slot in range(len(state)):
                updated = list(state)
                updated[slot] = (updated[slot] + 1) % 4
                next_states.add(tuple(updated))
        states = next_states
    return False


def add_filter(level: dict[str, Any], validator) -> bool:
    if any(item["type"] == "filter" for item in level["objects"]):
        return True
    if len(level["sources"]) < 2:
        return False
    width = level["grid_size"][0]
    source = level["sources"][1]
    row = source["position"][1]
    position = [max(1, width // 2), row]
    occupied = {tuple(item["position"]) for item in level["objects"]}
    if tuple(position) in occupied:
        return False
    color_index = COLORS.index(source["color"])
    output_color = COLORS[(color_index + 1) % len(COLORS)]
    candidate = json.loads(json.dumps(level))
    candidate["objects"].append({"type": "filter", "position": position, "color": output_color})
    for receiver in candidate["objects"]:
        if receiver["type"] == "receiver" and receiver["position"] == [width - 1, row]:
            receiver["color"] = output_color
    if solution_wins(candidate, validator):
        level.update(candidate)
        return True
    return False


def add_portal(level: dict[str, Any], validator) -> bool:
    if any(item["type"] == "portal" for item in level["objects"]):
        return True
    if len(level["sources"]) < 2:
        return False
    width = level["grid_size"][0]
    row = level["sources"][1]["position"][1]
    occupied = {tuple(item["position"]) for item in level["objects"]}
    b = [width - 2, row]
    for entry_x in range(1, width - 2):
        a = [entry_x, row]
        if tuple(a) in occupied or tuple(b) in occupied:
            continue
        candidate = json.loads(json.dumps(level))
        candidate["objects"].extend([
            {"type": "portal", "position": a, "pair_position": b},
            {"type": "portal", "position": b, "pair_position": a},
        ])
        if solution_wins(candidate, validator):
            level.update(candidate)
            return True
    return False


def add_splitter_lane(level: dict[str, Any], validator) -> bool:
    if any(item["type"] == "splitter" for item in level["objects"]):
        return True
    width, height = level["grid_size"]
    center_x = width // 2
    occupied = {tuple(item["position"]) for item in level["objects"]}
    occupied.update(tuple(source["position"]) for source in level["sources"])
    rows = [row for row in range(1, height - 1) if all(pos not in occupied for pos in [(0, row), (center_x, row), (center_x, row - 1), (center_x, row + 1)])]
    for row in rows:
        color = COLORS[(level["id"] + 2) % len(COLORS)]
        candidate = json.loads(json.dumps(level))
        candidate["sources"].append({"position": [0, row], "direction": "right", "color": color})
        candidate["objects"].extend([
            {"type": "splitter", "position": [center_x, row]},
            {"type": "receiver", "position": [center_x, row - 1], "color": color},
            {"type": "receiver", "position": [center_x, row + 1], "color": color},
        ])
        if solution_wins(candidate, validator):
            level.update(candidate)
            return True
    return False


def add_obstacles(level: dict[str, Any], validator) -> bool:
    if any(item["type"] == "obstacle" for item in level["objects"]):
        return True
    width, height = level["grid_size"]
    occupied = {tuple(item["position"]) for item in level["objects"]}
    occupied.update(tuple(source["position"]) for source in level["sources"])
    candidate_cells = [(x, y) for y in range(height) for x in range(1, width - 1) if (x, y) not in occupied]
    for x, y in candidate_cells:
        candidate = json.loads(json.dumps(level))
        candidate["objects"].append({"type": "obstacle", "position": [x, y]})
        if solution_wins(candidate, validator):
            level.update(candidate)
            return True
    return False


def target_mirror_moves(level_id: int) -> int | None:
    """Create a deliberate, varied route-planning ramp after the level-25 boss."""
    if 26 <= level_id <= 50:
        schedule = [5,4,4,3,4,5,4,5,4,6,5,6,5,6,5,7,6,7,6,7,6,7,7,8,8]
        return schedule[level_id - 26]
    if 51 <= level_id <= 100:
        schedule = [3,3,4,4,3,4,5,4,5,6,5,6,5,6,7,5,6,7,6,7,6,7,7,6,7,
                    6,7,6,7,7,6,7,6,7,7,6,7,7,6,7,7,6,7,7,6,7,7,6,7,8]
        for index, current_id in enumerate(range(51, 101)):
            schedule[index] = 5 if role_for(current_id) == "recovery" else 6
        schedule[0] = 7
        schedule[-2] = 7
        schedule[-1] = 8
        return schedule[level_id - 51]
    if 101 <= level_id <= 125:
        schedule = [8,8,8,9,8,9,10,9,10,9,10,9,10,9,9,9,9,9,10,9,8,8,7,6,5]
        return schedule[level_id - 101]
    return None


def author_route(level: dict[str, Any], turns: int, validator) -> bool:
    """Build and simulate a distinct, single-beam route with exactly `turns` required mirrors."""
    width, height = level["grid_size"]
    reflection = {0: (3, 2, 1, 0), 1: (1, 0, 3, 2)}
    vectors = ((1, 0), (0, 1), (-1, 0), (0, -1))
    rng = random.Random(int(level["id"]) * 7919 + turns)

    for _attempt in range(5000):
        source_y = rng.randrange(height)
        source_pos = (0, source_y)
        current = source_pos
        direction = 0
        visited = {source_pos}
        mirrors: list[dict[str, Any]] = []
        failed = False

        for _turn in range(turns):
            dx, dy = vectors[direction]
            max_run = 0
            x, y = current
            while 0 <= x + dx < width and 0 <= y + dy < height:
                x, y = x + dx, y + dy
                max_run += 1
            distances = list(range(1, max_run + 1))
            rng.shuffle(distances)
            turn_options = [((direction + 1) % 4), ((direction + 3) % 4)]
            rng.shuffle(turn_options)
            selected = None
            for distance in distances:
                cells = [(current[0] + dx * step, current[1] + dy * step) for step in range(1, distance + 1)]
                if any(cell in visited for cell in cells):
                    continue
                endpoint = cells[-1]
                for next_direction in turn_options:
                    parity = next((p for p in (0, 1) if reflection[p][direction] == next_direction), None)
                    if parity is not None:
                        selected = (cells, endpoint, next_direction, parity)
                        break
                if selected is not None:
                    break
            if selected is None:
                failed = True
                break
            cells, endpoint, direction, parity = selected
            visited.update(cells)
            mirrors.append({"type": "mirror", "position": list(endpoint), "rotation": (parity + 1) % 2, "movable": True})
            current = endpoint

        if failed:
            continue
        dx, dy = vectors[direction]
        finish_cells = []
        x, y = current
        while 0 <= x + dx < width and 0 <= y + dy < height:
            x, y = x + dx, y + dy
            if (x, y) in visited:
                break
            finish_cells.append((x, y))
        if not finish_cells:
            continue
        rng.shuffle(finish_cells)
        for endpoint in finish_cells:
            candidate = dict(level)
            candidate["sources"] = [{"position": list(source_pos), "direction": "right", "color": "cyan"}]
            candidate["objects"] = mirrors + [{"type": "receiver", "position": list(endpoint), "color": "cyan"}]
            candidate["optimal_moves"] = turns
            candidate["move_limit"] = turns + 4
            candidate["stars"] = {"three": turns, "two": turns + 2, "one": turns + 4}
            if solution_wins(candidate, validator) and not has_shorter_solution(candidate, turns, validator):
                level.update(candidate)
                return True
    return False


def obstacle_candidate(level: dict[str, Any]) -> bool:
    level_id = int(level["id"])
    role = role_for(level_id)
    return (
        251 <= level_id <= 400
        and role not in ("mechanic_intro", "practice", "recovery")
        and complexity(level, int(level.get("optimal_moves", 5))) >= 8.7
        and (role in ("challenge", "world_boss") or (level_id % 17 == 0 and role == "campaign"))
    )


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--write", action="store_true", help="write balanced mechanics and metadata to the campaign JSON")
    parser.add_argument("--file", type=Path, default=LEVELS_PATH)
    args = parser.parse_args()
    validator = load_validator()
    levels = json.loads(args.file.read_text())
    errors = []
    if args.write:
        for level in levels:
            level_id = level["id"]
            target_moves = target_mirror_moves(level_id)
            if target_moves is not None and not author_route(level, target_moves, validator):
                errors.append(f"level {level_id}: could not author a verified {target_moves}-reflection route")
            if 126 <= level_id <= 200 and len(level["sources"]) == 1:
                if not add_route(level, validator): errors.append(f"level {level_id}: could not introduce second route")
            if 151 <= level_id <= 300 and not add_filter(level, validator):
                errors.append(f"level {level_id}: could not introduce a verified filter route")
            if 201 <= level_id <= 250 and not add_obstacles(level, validator):
                errors.append(f"level {level_id}: could not place a safe practice obstacle")
            if 251 <= level_id <= 350 and not add_portal(level, validator):
                errors.append(f"level {level_id}: could not place a verified portal pair")
            if 351 <= level_id <= 400 and len(level["sources"]) < 3:
                if not add_route(level, validator): errors.append(f"level {level_id}: could not add third beam lane")
            if level_id >= 376 and not add_splitter_lane(level, validator):
                errors.append(f"level {level_id}: could not add a verified splitter route")
            if level_id >= 401:
                add_obstacles(level, validator)
            elif obstacle_candidate(level) and not add_obstacles(level, validator):
                errors.append(f"level {level_id}: could not place an optional, solution-safe obstacle")
        if errors:
            for error in errors: print("FAIL:", error)
            return 1

    for level in levels:
        level_id = int(level["id"])
        world_id = world_for(level_id)
        world_index = world_id - 1
        world_levels = [entry for entry in levels if world_for(int(entry["id"])) == world_id]
        role = role_for(level_id)
        optimal_moves = validator.analyze(level)["minimum_moves"]
        if optimal_moves is None:
            errors.append(f"level {level_id}: no verified winning move count")
            continue
        score = complexity(level, optimal_moves)
        pacing = pacing_for(role, score)
        tier = tier_for(score + pacing)
        level.update({
            "world": world_id,
            "world_name": WORLD_NAMES[world_index],
            "tier": tier,
            "difficulty": tier,
            "difficulty_tier": tier,
            "difficulty_score": score,
            "pacing_adjustment": pacing,
            "optimal_moves": optimal_moves,
            "mechanics": mechanics(level),
            "learning_objective": objective(level),
            "challenge_role": role,
            "world_boss": role == "world_boss",
        })
        if role == "world_boss" and level != world_levels[-1]:
            errors.append(f"level {level_id}: boss role is not at world end")
    if errors:
        for error in errors: print("FAIL:", error)
        return 1
    if args.write:
        args.file.write_text(json.dumps(levels, indent=2) + "\n")
        print(f"Updated {len(levels)} levels in {args.file}")
    else:
        print(f"Analyzed {len(levels)} levels; pass --write to store metadata")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
