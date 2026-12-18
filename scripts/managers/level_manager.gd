extends RefCounted

const LEVEL_DIRECTORY := "res://data/levels"
const VALID_COLORS := ["cyan", "blue", "purple", "green", "yellow", "red"]
const VALID_DIRECTIONS := ["right", "down", "left", "up"]
const VALID_TYPES := ["mirror", "receiver", "obstacle", "splitter", "filter", "portal"]

var _difficulty_manager_script: Script


func load_all_levels(directory: String = LEVEL_DIRECTORY) -> Dictionary:
	var levels: Array[Dictionary] = []
	var errors: Array[String] = []
	var files := PackedStringArray()
	for world_number in range(1, 1000):
		var candidate := "world_%02d.json" % world_number
		if FileAccess.file_exists(directory.path_join(candidate)):
			files.append(candidate)
	if files.is_empty():
		return {"levels": levels, "errors": ["No world_XX.json level files found in %s" % directory]}
	var seen_ids := {}
	for file_name in files:
		if not file_name.begins_with("world_") or not file_name.ends_with(".json"):
			continue
		var path := directory.path_join(file_name)
		var file := FileAccess.open(path, FileAccess.READ)
		if file == null:
			errors.append("%s: could not be opened" % path)
			continue
		var parsed = JSON.parse_string(file.get_as_text())
		if not parsed is Array:
			errors.append("%s: root must be an array of levels" % path)
			continue
		for index in parsed.size():
			var level = parsed[index]
			if not level is Dictionary:
				errors.append("%s[%d]: level must be an object" % [path, index])
				continue
			_normalize_grid(level)
			var level_errors := validate_level(level)
			for level_error in level_errors:
				errors.append("%s level %s: %s" % [path, level.get("id", index + 1), level_error])
			if not level_errors.is_empty():
				continue
			var level_id := int(level.id)
			if seen_ids.has(level_id):
				errors.append("%s: duplicate level id %d" % [path, level_id])
				continue
			seen_ids[level_id] = true
			var metadata: Dictionary = _metadata_for_level(level_id, level)
			for key in metadata:
				level[key] = metadata[key]
			levels.append(level)
	levels.sort_custom(_sort_levels_by_id)
	return {"levels": levels, "errors": errors}


func _sort_levels_by_id(a: Dictionary, b: Dictionary) -> bool:
	return int(a.id) < int(b.id)


func metadata_for_level(level_id: int, level: Dictionary = {}) -> Dictionary:
	return _metadata_for_level(level_id, level)


func _metadata_for_level(level_id: int, level: Dictionary) -> Dictionary:
	if _difficulty_manager_script == null:
		_difficulty_manager_script = load("res://scripts/managers/difficulty_manager.gd") as Script
	return _difficulty_manager_script.call("metadata_for_level", level_id, level)


func validate_level(level: Dictionary) -> Array[String]:
	_normalize_grid(level)
	var errors: Array[String] = []
	for key in ["id", "world", "world_name", "name", "grid_size", "move_limit", "sources", "objects", "stars", "tier", "difficulty", "difficulty_tier", "difficulty_score", "optimal_moves", "pacing_adjustment", "mechanics", "learning_objective", "challenge_role", "world_boss"]:
		if not level.has(key):
			errors.append("missing required field '%s'" % key)
	if not errors.is_empty():
		return errors
	if int(level.id) <= 0 or int(level.world) <= 0:
		errors.append("id and world must be positive integers")
	var progression: Dictionary = _metadata_for_level(int(level.id), level)
	if int(level.world) != int(progression.world):
		errors.append("world must match progression world %d" % int(progression.world))
	for key in ["world_name", "tier", "difficulty", "difficulty_tier", "mechanics", "learning_objective", "challenge_role", "world_boss"]:
		if level.has(key) and str(level[key]) != str(progression[key]):
			errors.append("%s metadata does not match progression configuration" % key)
	if level.has("optimal_moves") and int(level.optimal_moves) != int(progression.optimal_moves):
		errors.append("optimal_moves metadata does not match progression configuration")
	for key in ["difficulty_score", "pacing_adjustment"]:
		if level.has(key) and not is_equal_approx(float(level[key]), float(progression[key])):
			errors.append("%s metadata does not match progression configuration" % key)
	if str(level.name).strip_edges().is_empty():
		errors.append("name cannot be empty")
	if not level.grid_size is Array or level.grid_size.size() != 2:
		errors.append("grid_size must contain columns and rows")
		return errors
	var width := int(level.grid_size[0])
	var height := int(level.grid_size[1])
	if width <= 0 or height <= 0 or width > 64 or height > 64:
		errors.append("grid dimensions must be between 1 and 64")
	if int(level.move_limit) <= 0:
		errors.append("move_limit must be positive")
	if float(level.get("cell_spacing", 3.0)) < 0.0 or float(level.get("board_padding", 12.0)) < 0.0:
		errors.append("cell_spacing and board_padding cannot be negative")
	if not level.sources is Array or level.sources.is_empty():
		errors.append("at least one source is required")
	if not level.objects is Array:
		errors.append("objects must be an array")
	if not level.stars is Dictionary:
		errors.append("stars must be an object")
		return errors
	for key in ["three", "two", "one"]:
		if not level.stars.has(key):
			errors.append("stars is missing '%s' threshold" % key)
	if not errors.is_empty():
		return errors
	if not (int(level.stars.three) <= int(level.stars.two) and int(level.stars.two) <= int(level.stars.one)):
		errors.append("star thresholds must be ordered three <= two <= one")
	var optimal_moves: int = int(level.optimal_moves)
	var move_limit: int = int(level.move_limit)
	if optimal_moves <= 0 or move_limit < optimal_moves:
		errors.append("move_limit must allow the optimal solution")
	if int(level.stars.three) != optimal_moves or int(level.stars.two) != mini(move_limit, optimal_moves + 2) or int(level.stars.one) != move_limit:
		errors.append("star thresholds must match the configured optimal-move bands")

	var occupied := {}
	for source_index in level.sources.size():
		var source = level.sources[source_index]
		if not source is Dictionary or not source.has("position") or not source.has("direction") or not source.has("color"):
			errors.append("source %d requires position, direction, and color" % source_index)
			continue
		if not _valid_position(source.position, width, height):
			errors.append("source %d is outside the grid" % source_index)
		if str(source.direction) not in VALID_DIRECTIONS:
			errors.append("source %d has invalid direction" % source_index)
		if str(source.color) not in VALID_COLORS:
			errors.append("source %d has invalid color" % source_index)
		var key := _position_key(source.position)
		if occupied.has(key):
			errors.append("source %d overlaps another source or object" % source_index)
		occupied[key] = true

	var receiver_count := 0
	for object_index in level.objects.size():
		var object_data = level.objects[object_index]
		if not object_data is Dictionary or not object_data.has("type") or not object_data.has("position"):
			errors.append("object %d requires type and position" % object_index)
			continue
		var kind := str(object_data.type)
		if kind not in VALID_TYPES:
			errors.append("object %d has unknown type '%s'" % [object_index, kind])
		if not _valid_position(object_data.position, width, height):
			errors.append("object %d is outside the grid" % object_index)
		var key := _position_key(object_data.position)
		if occupied.has(key):
			errors.append("object %d overlaps another source or object" % object_index)
		occupied[key] = true
		if kind == "receiver":
			receiver_count += 1
			if not object_data.has("color") or str(object_data.color) not in VALID_COLORS:
				errors.append("receiver %d requires a valid color" % object_index)
		elif kind == "mirror":
			if int(object_data.get("rotation", -1)) not in range(4):
				errors.append("mirror %d rotation must be 0 through 3" % object_index)
			if not object_data.has("movable"):
				errors.append("mirror %d must define movable" % object_index)
		elif kind == "filter" and str(object_data.get("color", "")) not in VALID_COLORS:
			errors.append("filter %d requires a valid output color" % object_index)
		elif kind == "portal":
			if not _valid_position(object_data.get("pair_position", []), width, height):
				errors.append("portal %d requires an in-grid pair_position" % object_index)
	if receiver_count == 0:
		errors.append("at least one receiver is required")
	errors.append_array(_validate_progression_content(level))
	return errors


func _normalize_grid(level: Dictionary) -> void:
	if level.get("grid") is Dictionary:
		var grid: Dictionary = level.grid
		if grid.has("columns") and grid.has("rows"):
			level["grid_size"] = [int(grid.columns), int(grid.rows)]
		level["cell_spacing"] = float(grid.get("cell_spacing", level.get("cell_spacing", 3.0)))
		level["board_padding"] = float(grid.get("board_padding", level.get("board_padding", 12.0)))
	else:
		level["cell_spacing"] = float(level.get("cell_spacing", 3.0))
		level["board_padding"] = float(level.get("board_padding", 12.0))


func _validate_progression_content(level: Dictionary) -> Array[String]:
	var errors: Array[String] = []
	var level_id := int(level.id)
	var introductions: Dictionary = {126: "multi_beam", 151: "filter", 201: "obstacle", 251: "portal", 376: "splitter"}
	if introductions.has(level_id):
		var mechanic: String = str(introductions[level_id])
		if str(level.challenge_role) != "mechanic_intro" or not level.mechanics.has(mechanic):
			errors.append("level %d must introduce %s as a new mechanic" % [level_id, mechanic])
	for start_variant in introductions.keys():
		var start: int = int(start_variant)
		if level_id > start and level_id <= start + 2:
			var practice_mechanic: String = str(introductions[start])
			if str(level.challenge_role) != "practice" or not level.mechanics.has(practice_mechanic):
				errors.append("level %d must practice the %s mechanic" % [level_id, practice_mechanic])
	var expected_boss: bool = posmod(level_id, 50) == 0
	if bool(level.world_boss) != expected_boss or (expected_boss and str(level.challenge_role) != "world_boss"):
		errors.append("world-ending levels must be marked as boss-style puzzles")
	return errors


func _valid_position(position: Variant, width: int, height: int) -> bool:
	return position is Array and position.size() == 2 and int(position[0]) >= 0 and int(position[1]) >= 0 and int(position[0]) < width and int(position[1]) < height


func _position_key(position: Array) -> String:
	return "%d,%d" % [int(position[0]), int(position[1])]
