extends Node

const LevelManagerScript = preload("res://scripts/managers/level_manager.gd")
const DifficultyManagerScript = preload("res://scripts/managers/difficulty_manager.gd")
const ScoringManager = preload("res://scripts/managers/scoring_manager.gd")

var checks: Array[String] = []
var failures: Array[String] = []
var level_count: int = 0
var load_errors: Array = []


func _ready() -> void:
	var loaded: Dictionary = LevelManagerScript.new().load_all_levels()
	var levels: Array = loaded.levels
	level_count = levels.size()
	load_errors = loaded.errors
	_check("all 500 levels load with metadata", levels.size() == 500 and loaded.errors.is_empty())
	if levels.size() == 500:
		_check("all ten worlds have a final boss level", DifficultyManagerScript.validate_world_progression(levels).is_empty())
		_check("level 26 is the post-challenge recovery", str(levels[25].challenge_role) == "recovery")
		var ramp_moves: Dictionary = {}
		var ramp_peak: int = 0
		for index in range(26, 50):
			var route_moves: int = int(levels[index].optimal_moves)
			ramp_moves[route_moves] = true
			ramp_peak = maxi(ramp_peak, route_moves)
		_check("levels 27-50 resume a varied difficulty ramp", ramp_moves.size() >= 4 and ramp_peak >= 7)
		_check_mechanic_introductions(levels)
		_check_level_metadata_and_transitions(levels)
		_check_star_scoring(levels)
	_check_adaptive_assistance()
	_write_report()
	get_tree().quit()


func _check(name: String, passed: bool) -> void:
	checks.append(name)
	if not passed:
		failures.append(name)


func _check_level_metadata_and_transitions(levels: Array) -> void:
	for index in range(levels.size()):
		var level: Dictionary = levels[index]
		var evaluated: Dictionary = DifficultyManagerScript.get_level_difficulty(level, int(level.optimal_moves))
		_check("level %d stores calculated difficulty metadata" % int(level.id),
			str(level.difficulty_tier) == str(evaluated.difficulty_tier)
			and is_equal_approx(float(level.difficulty_score), float(evaluated.difficulty_score))
			and level.mechanics == evaluated.mechanics
			and int(level.optimal_moves) > 0)
		if index > 0:
			var previous: Dictionary = levels[index - 1]
			var tier_before: int = DifficultyManagerScript.DIFFICULTY_TIERS.find(str(previous.difficulty_tier))
			var tier_after: int = DifficultyManagerScript.DIFFICULTY_TIERS.find(str(level.difficulty_tier))
			if str(level.challenge_role) == "world_intro" or str(previous.challenge_role) == "challenge":
				_check("level %d keeps difficulty after a boss/challenge" % int(level.id), tier_before - tier_after <= 1)
			_check("level %d follows the configured difficulty transition" % int(level.id),
				DifficultyManagerScript.validate_difficulty_transition(previous, level).is_empty())


func _check_mechanic_introductions(levels: Array) -> void:
	var introductions := {126: "multi_beam", 151: "filter", 201: "obstacle", 251: "portal", 376: "splitter"}
	for level_id in introductions:
		var mechanic := str(introductions[level_id])
		var introduction: Dictionary = levels[level_id - 1]
		_check("level %d marks the %s introduction" % [level_id, mechanic],
			introduction.challenge_role == "mechanic_intro" and introduction.mechanics.has(mechanic))
		for practice_id in range(level_id + 1, level_id + 3):
			var practice: Dictionary = levels[practice_id - 1]
			_check("level %d practices %s" % [practice_id, mechanic],
				practice.challenge_role == "practice" and practice.mechanics.has(mechanic))


func _check_star_scoring(levels: Array) -> void:
	for level_variant in levels:
		var level: Dictionary = level_variant
		var optimal := int(level.optimal_moves)
		var move_limit := int(level.move_limit)
		var thresholds: Dictionary = level.stars
		_check("level %d has optimal, reachable star bands" % int(level.id),
			int(thresholds.three) == optimal
			and int(thresholds.two) == mini(move_limit, optimal + 2)
			and int(thresholds.one) == move_limit
			and ScoringManager.stars_for_result(true, int(thresholds.three), thresholds) == 3
			and ScoringManager.stars_for_result(true, int(thresholds.two), thresholds) == 2
			and ScoringManager.stars_for_result(true, int(thresholds.one), thresholds) == 1
			and ScoringManager.stars_for_result(false, 0, thresholds) == 0)


func _check_adaptive_assistance() -> void:
	var struggling: Array = [
		{"optimal_moves": 3, "moves": 7, "hints": 2, "restarts": 2, "seconds": 240.0},
		{"optimal_moves": 4, "moves": 8, "hints": 1, "restarts": 1, "seconds": 210.0},
		{"optimal_moves": 3, "moves": 6, "hints": 2, "restarts": 2, "seconds": 300.0},
	]
	var easy: Array = [
		{"optimal_moves": 3, "moves": 3, "hints": 0, "restarts": 0, "seconds": 40.0},
		{"optimal_moves": 4, "moves": 4, "hints": 0, "restarts": 0, "seconds": 55.0},
		{"optimal_moves": 2, "moves": 2, "hints": 0, "restarts": 0, "seconds": 65.0},
	]
	_check("struggling players get stronger hints", DifficultyManagerScript.get_recommended_hint_level(struggling) == 3)
	_check("easy clears unlock an optional bonus replay", DifficultyManagerScript.evaluate_player_performance(easy).bonus_ready and DifficultyManagerScript.get_recommended_hint_level(easy) == 1)
	_check("new players get neutral hint guidance", DifficultyManagerScript.get_recommended_hint_level([]) == 2)
	_check("star thresholds are generated from optimal moves", DifficultyManagerScript.calculate_star_thresholds(4, 8) == {"three": 4, "two": 6, "one": 8})


func _write_report() -> void:
	var file := FileAccess.open("user://difficulty_regression_report.json", FileAccess.WRITE)
	if file != null:
		file.store_string(JSON.stringify({"checks": checks.size(), "failures": failures, "level_count": level_count, "load_errors": load_errors}, "\t"))
	file.close()
	print("DIFFICULTY_REGRESSION: %d checks, %d failures" % [checks.size(), failures.size()])
	for failure in failures:
		push_error(failure)
