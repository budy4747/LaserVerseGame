extends RefCounted
## Read-only next-action search. Solver states are always private deep copies.

const Simulator = preload("res://scripts/laser_simulator.gd")
const MAX_SEARCH_STATES := 4096


func next_action(source_level: Dictionary, move_budget: int) -> Dictionary:
	var board: Dictionary = source_level.duplicate(true)
	if Simulator.trace(board).won:
		return {"ok": false, "reason": "already_solved"}
	var movable_indices: Array[int] = []
	var starting_rotations: Array[int] = []
	var objects: Array = board.get("objects", [])
	for index in objects.size():
		var object: Dictionary = objects[index]
		if object.get("type", "") == "mirror" and bool(object.get("movable", false)):
			movable_indices.append(index)
			starting_rotations.append(posmod(int(object.get("rotation", 0)), 4))
	if movable_indices.is_empty():
		return {"ok": false, "reason": "no_movable_mirrors"}
	if move_budget <= 0:
		return {"ok": false, "reason": "no_moves_remaining"}

	var queue: Array[Dictionary] = [{"rotations": starting_rotations, "first_mirror": -1, "depth": 0}]
	var visited: Dictionary = {_rotation_key(starting_rotations): true}
	var cursor := 0
	while cursor < queue.size() and queue.size() <= MAX_SEARCH_STATES:
		var state: Dictionary = queue[cursor]
		cursor += 1
		var candidate: Dictionary = board.duplicate(true)
		var candidate_objects: Array = candidate.objects
		var rotations: Array = state.rotations
		for mirror_index in movable_indices.size():
			var object_index: int = movable_indices[mirror_index]
			var mirror: Dictionary = candidate_objects[object_index].duplicate(true)
			mirror["rotation"] = rotations[mirror_index]
			candidate_objects[object_index] = mirror
		candidate["objects"] = candidate_objects
		if Simulator.trace(candidate).won:
			var first_mirror := int(state.first_mirror)
			if first_mirror < 0:
				return {"ok": false, "reason": "already_solved"}
			var target_index: int = movable_indices[first_mirror]
			var target: Dictionary = board.objects[target_index]
			var current_rotation := int(starting_rotations[first_mirror])
			return {
				"ok": true,
				"object_index": target_index,
				"position": target.position.duplicate(true),
				"from_rotation": current_rotation,
				"to_rotation": posmod(current_rotation + 1, 4),
				"direction": "clockwise",
				"instruction": "Rotate the highlighted mirror clockwise.",
				"state_key": state_key(board),
				"solution_depth": int(state.depth),
			}
		if int(state.depth) >= move_budget:
			continue
		for mirror_index in movable_indices.size():
			var state_rotations: Array = state.rotations
			var next_rotations: Array[int] = []
			for r in state_rotations:
				next_rotations.append(int(r))
			next_rotations[mirror_index] = (int(state_rotations[mirror_index]) + 1) % 4
			var key := _rotation_key(next_rotations)
			if visited.has(key):
				continue
			visited[key] = true
			queue.append({
				"rotations": next_rotations,
				"first_mirror": int(state.first_mirror) if int(state.first_mirror) >= 0 else mirror_index,
				"depth": int(state.depth) + 1,
			})
	if queue.size() > MAX_SEARCH_STATES:
		return {"ok": false, "reason": "search_limit"}
	return {"ok": false, "reason": "no_solution_within_budget"}


func state_key(level_snapshot: Dictionary) -> String:
	var board_state := {
		"id": int(level_snapshot.get("id", -1)),
		"grid_size": level_snapshot.get("grid_size", []).duplicate(true),
		"sources": level_snapshot.get("sources", []).duplicate(true),
		"objects": level_snapshot.get("objects", []).duplicate(true),
	}
	return JSON.stringify(board_state)


func _rotation_key(rotations: Array) -> String:
	var parts := PackedStringArray()
	for rotation in rotations:
		parts.append(str(rotation))
	return ",".join(parts)
