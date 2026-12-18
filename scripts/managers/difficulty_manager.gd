extends RefCounted

const DIFFICULTY_TIERS := [
	"Tutorial", "Very Easy", "Easy", "Medium", "Medium Hard",
	"Hard", "Very Hard", "Expert", "Ultimate",
]
const WORLD_NAMES := [
	"Training Lab", "Mirror City", "Prism Valley", "Color Reactor", "Shadow Zone",
	"Portal Dimension", "Energy Factory", "Quantum World", "Master Circuit", "Ultimate Logic",
]
const TIER_CEILINGS := [1.3, 2.7, 4.8, 6.8, 8.7, 11.6, 14.0, 15.8]
const DEFAULT_TRANSITION_CONFIG := {
	"max_rise": 1,
	"max_recovery": 2,
	"max_very_hard_streak": 2,
	"boss_level_offset": 49,
}


static func metadata_for_level(level_id: int, level: Dictionary = {}) -> Dictionary:
	var source: Dictionary = level.duplicate(false)
	source["id"] = level_id
	if not source.has("world"):
		source["world"] = int((level_id - 1) / 50) + 1
	return get_level_difficulty(source, int(source.get("optimal_moves", -1)))


static func get_level_difficulty(level: Dictionary, optimal_moves: int = -1) -> Dictionary:
	var world_id: int = clampi(int(level.get("world", (int(level.get("id", 1)) - 1) / 50 + 1)), 1, WORLD_NAMES.size())
	var metrics: Dictionary = calculate_puzzle_complexity(level, optimal_moves)
	var role: String = str(level.get("challenge_role", _role_for_level(int(level.get("id", 1)))))
	var pacing: float = _pacing_adjustment(role, float(metrics.score))
	var tier_index: int = _tier_for_score(float(metrics.score) + pacing)
	return {
		"world": world_id,
		"world_name": str(WORLD_NAMES[world_id - 1]),
		"tier": DIFFICULTY_TIERS[tier_index],
		"difficulty": DIFFICULTY_TIERS[tier_index],
		"difficulty_tier": DIFFICULTY_TIERS[tier_index],
		"tier_index": tier_index,
		"difficulty_score": snappedf(float(metrics.score), 0.01),
		"pacing_adjustment": pacing,
		"optimal_moves": int(metrics.optimal_moves),
		"mechanics": mechanics_for_level(level),
		"learning_objective": learning_objective_for_level(level),
		"challenge_role": role,
		"world_boss": role == "world_boss",
	}


static func calculate_puzzle_complexity(level: Dictionary, optimal_moves: int = -1) -> Dictionary:
	var grid: Array = level.get("grid_size", [5, 5])
	var width: int = maxi(1, int(grid[0])) if grid.size() > 0 else 5
	var height: int = maxi(1, int(grid[1])) if grid.size() > 1 else 5
	var objects: Array = level.get("objects", [])
	var sources: Array = level.get("sources", [])
	var source_count: int = sources.size()
	var mirrors: int = 0
	var receivers: int = 0
	var filters: int = 0
	var portals: int = 0
	var splitters: int = 0
	var obstacles: int = 0
	var colors: Dictionary = {}
	for source in sources:
		colors[str(source.get("color", "cyan"))] = true
	for item in objects:
		match str(item.get("type", "")):
			"mirror":
				if bool(item.get("movable", false)):
					mirrors += 1
			"receiver":
				receivers += 1
				colors[str(item.get("color", "cyan"))] = true
			"filter": filters += 1
			"portal": portals += 1
			"splitter": splitters += 1
			"obstacle": obstacles += 1
	var moves: int = optimal_moves
	if moves < 0:
		moves = int(level.get("optimal_moves", mirrors))
	var area: int = width * height
	var grid_score: float = clampf(float(area - 25) / 150.0, 0.0, 0.9) + clampf(absf(float(width - height)) / 20.0, 0.0, 0.25)
	var route_score: float = float(mirrors) * 0.70 + float(maxi(0, moves - 1)) * 0.70
	var beam_score: float = float(maxi(0, source_count - 1)) * 0.50 + float(maxi(0, receivers - 1)) * 0.40
	var color_score: float = float(maxi(0, colors.size() - 1)) * 0.35
	var mechanic_score: float = float(filters) * 0.80 + float(portals) * 1.10 + float(splitters) * 1.60 + float(obstacles) * 0.15
	var dependent_score: float = float(level.get("dependent_reflections", 0)) * 0.35
	var score: float = grid_score + route_score + beam_score + color_score + mechanic_score + dependent_score
	return {
		"score": score,
		"optimal_moves": moves,
		"grid_score": grid_score,
		"mirror_score": route_score,
		"laser_score": beam_score,
		"color_score": color_score,
		"mechanic_score": mechanic_score,
		"dependent_score": dependent_score,
	}


static func evaluate_player_performance(history: Array) -> Dictionary:
	var recent: Array = history.slice(maxi(0, history.size() - 5), history.size())
	var struggle: float = 0.0
	var speed: float = 0.0
	for record in recent:
		var optimal: int = maxi(1, int(record.get("optimal_moves", 1)))
		var moves: int = maxi(0, int(record.get("moves", optimal)))
		var hints: int = maxi(0, int(record.get("hints", 0)))
		var restarts: int = maxi(0, int(record.get("restarts", 0)))
		var seconds: float = maxf(0.0, float(record.get("seconds", 0.0)))
		struggle += clampf(float(moves - optimal) / float(optimal), 0.0, 1.5) * 0.45
		struggle += minf(0.35, float(hints) * 0.12) + minf(0.30, float(restarts) * 0.15)
		struggle += 0.15 if seconds > 180.0 else 0.0
		speed += 1.0 if moves <= optimal and hints == 0 and restarts == 0 and seconds < 90.0 else 0.0
	var divisor: float = maxf(1.0, float(recent.size()))
	var struggle_ratio: float = struggle / divisor
	var speed_ratio: float = speed / divisor
	return {
		"sample_size": recent.size(),
		"struggle_score": snappedf(struggle_ratio, 0.01),
		"easy_completion_ratio": snappedf(speed_ratio, 0.01),
		"needs_support": struggle_ratio >= 0.65,
		"bonus_ready": recent.size() >= 3 and speed_ratio >= 0.67,
	}


static func get_recommended_hint_level(history: Array) -> int:
	var performance: Dictionary = evaluate_player_performance(history)
	if bool(performance.needs_support):
		return 3
	if float(performance.easy_completion_ratio) >= 0.67:
		return 1
	return 2


static func calculate_star_thresholds(optimal_moves: int, move_limit: int, overrides: Dictionary = {}) -> Dictionary:
	var optimal: int = maxi(1, optimal_moves)
	var limit: int = maxi(optimal, move_limit)
	var three: int = clampi(int(overrides.get("three", optimal)), optimal, limit)
	var two: int = clampi(int(overrides.get("two", mini(limit, three + 2))), three, limit)
	var one: int = clampi(int(overrides.get("one", limit)), two, limit)
	return {"three": three, "two": two, "one": one}


static func validate_difficulty_transition(previous: Dictionary, current: Dictionary, config: Dictionary = {}) -> Array[String]:
	var settings: Dictionary = DEFAULT_TRANSITION_CONFIG.duplicate()
	for key in config:
		settings[key] = config[key]
	var errors: Array[String] = []
	var before: int = _tier_index(str(previous.get("difficulty_tier", previous.get("tier", "Tutorial"))))
	var after: int = _tier_index(str(current.get("difficulty_tier", current.get("tier", "Tutorial"))))
	if after - before > int(settings.max_rise):
		errors.append("difficulty rises by more than the configured step")
	var recovery_limit: int = int(settings.max_recovery) + (2 if bool(previous.get("world_boss", false)) or str(previous.get("challenge_role", "")) == "challenge" else 0)
	if before - after > recovery_limit:
		errors.append("recovery drop exceeds the configured limit")
	if (str(current.get("challenge_role", "")) == "world_intro" or str(previous.get("challenge_role", "")) == "challenge") and before - after > 1:
		errors.append("difficulty resets too far after a boss or challenge")
	if before >= _tier_index("Hard") and before - after > 1:
		errors.append("difficulty drops too far after a hard level")
	return errors


static func validate_world_progression(levels: Array) -> Array[String]:
	var errors: Array[String] = []
	var by_world: Dictionary = {}
	for level in levels:
		var world_id: int = int(level.get("world", 0))
		if world_id < 1 or world_id > WORLD_NAMES.size():
			errors.append("level %s has invalid world %d" % [level.get("id", "?"), world_id])
			continue
		if not by_world.has(world_id):
			by_world[world_id] = []
		by_world[world_id].append(level)
	for world_id in range(1, WORLD_NAMES.size() + 1):
		if not by_world.has(world_id) or by_world[world_id].is_empty():
			errors.append("world %d has no levels" % world_id)
			continue
		var world_levels: Array = by_world[world_id]
		if not bool(world_levels.back().get("world_boss", false)):
			errors.append("world %d is missing a boss-style final level" % world_id)
	return errors


static func mechanics_for_level(level: Dictionary) -> Array[String]:
	var mechanics: Array[String] = []
	var source_list: Array = level.get("sources", [])
	var source_count: int = source_list.size()
	if source_count > 1:
		mechanics.append("multi_beam")
	for item in level.get("objects", []):
		var kind: String = str(item.get("type", ""))
		if kind in ["filter", "portal", "splitter", "obstacle"] and kind not in mechanics:
			mechanics.append(kind)
	if mechanics.is_empty():
		mechanics.append("mirror_routing")
	return mechanics


static func learning_objective_for_level(level: Dictionary) -> String:
	var mechanics: Array[String] = mechanics_for_level(level)
	if mechanics.has("splitter"):
		return "Plan a split beam so both branches activate their receivers."
	if mechanics.has("portal"):
		return "Use a portal pair to route a beam across the board."
	if mechanics.has("filter"):
		return "Route beams through filters and match receiver colors."
	if mechanics.has("obstacle"):
		return "Read blocked lanes before choosing a reflection route."
	if mechanics.has("multi_beam"):
		return "Coordinate independent beam routes with shared mirror planning."
	return "Rotate mirrors to connect the source to its receiver."


static func _role_for_level(level_id: int) -> String:
	if level_id == 26:
		return "recovery"
	if level_id == 25:
		return "challenge"
	var mechanic_starts: Array[int] = [126, 151, 201, 251, 376]
	if level_id in mechanic_starts:
		return "mechanic_intro"
	for start in mechanic_starts:
		if level_id > start and level_id <= start + 2:
			return "practice"
	var offset: int = posmod(level_id - 1, 50)
	if offset == 49:
		return "world_boss"
	var recoveries: Array = [[5,8,10,13,16,18,21,24,29,32,34,37,40,42,45],[5,7,10,12,15,18,20,23,26,28,31,34,36,39,42,44],[6,8,11,14,16,19,22,24,27,30,32,35,38,40,43],[4,7,10,12,15,18,20,23,26,28,31,34,36,39,42,44,47],[6,8,11,14,16,19,22,24,27,30,32,35,38,40,43],[5,7,10,13,15,18,21,23,26,29,31,34,37,39,42,45],[6,9,11,14,17,19,22,25,27,30,33,35,38,41,43],[4,7,10,12,15,18,20,23,26,28,31,34,36,39,42,44,47],[6,8,11,14,16,19,22,24,27,30,32,35,38,40,43],[5,7,10,13,15,18,21,23,26,29,31,34,37,39,42,45]]
	var world_id: int = clampi(int((level_id - 1) / 50), 0, 9)
	if offset == 0:
		return "world_intro"
	if offset in [1, 2]:
		return "practice"
	if offset in recoveries[world_id]:
		return "recovery"
	if offset in [7, 19, 34, 46]:
		return "challenge"
	return "campaign"


static func _pacing_adjustment(role: String, complexity_score: float = 0.0) -> float:
	match role:
		"world_intro": return -0.35
		"mechanic_intro": return -1.50
		"combo_intro": return -1.80
		"practice": return -1.60 if complexity_score >= 11.0 else -1.00
		"recovery":
			if complexity_score < 6.0: return -0.35
			if complexity_score < 10.0: return -0.80
			if complexity_score >= 12.0: return -2.20
			return -1.50
		"challenge": return 0.0
		"world_boss": return 1.50
	return 0.0


static func _tier_for_score(score: float) -> int:
	for index in range(TIER_CEILINGS.size()):
		if score <= float(TIER_CEILINGS[index]):
			return index
	return DIFFICULTY_TIERS.size() - 1


static func _tier_index(tier: String) -> int:
	var index: int = DIFFICULTY_TIERS.find(tier)
	return maxi(0, index)
