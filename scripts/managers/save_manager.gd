extends RefCounted

const HintConfig = preload("res://scripts/managers/hint_config.gd")
const SCHEMA_VERSION := 3
const DEFAULT_PATH := "user://laser_logic_save.json"
const STARTER_HINTS := HintConfig.STARTER_HINTS
const MAX_HINT_INVENTORY := HintConfig.MAX_HINT_INVENTORY
const DAILY_HINT_REWARD := HintConfig.DAILY_HINT_REWARD
const WORLD_HINT_REWARD := HintConfig.WORLD_HINT_REWARD

var data: Dictionary = {}


func load_save(path: String = DEFAULT_PATH) -> Dictionary:
	var defaults := _default_data()
	if not FileAccess.file_exists(path):
		var missing_main_backup := _read_valid_save(path + ".bak")
		if not missing_main_backup.is_empty():
			data = missing_main_backup
			save(path, true)
			return {"data": data, "recovered": true, "message": "restored backup save"}
		data = defaults
		return {"data": data, "recovered": false, "message": "new save"}
	var loaded := _read_valid_save(path)
	if loaded.is_empty():
		var backup := _read_valid_save(path + ".bak")
		if not backup.is_empty():
			data = backup
			save(path, true)
			return {"data": data, "recovered": true, "message": "restored backup save"}
		data = defaults
		return {"data": data, "recovered": true, "message": "invalid save; started fresh"}
	data = loaded
	return {"data": data, "recovered": false, "message": "save loaded"}


func save(path: String = DEFAULT_PATH, preserve_backup: bool = false) -> bool:
	if data.is_empty():
		data = _default_data()
	data["schema_version"] = SCHEMA_VERSION
	var temporary := path + ".tmp"
	var backup := path + ".bak"
	var file := FileAccess.open(temporary, FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(JSON.stringify(data, "\t"))
	file.flush()
	var write_error := file.get_error()
	file.close()
	if write_error != OK:
		return false

	var target_absolute := ProjectSettings.globalize_path(path)
	var temporary_absolute := ProjectSettings.globalize_path(temporary)
	var backup_absolute := ProjectSettings.globalize_path(backup)
	var backup_created := false
	if preserve_backup:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(target_absolute)
		return DirAccess.rename_absolute(temporary_absolute, target_absolute) == OK
	if FileAccess.file_exists(path):
		if FileAccess.file_exists(backup):
			DirAccess.remove_absolute(backup_absolute)
		var backup_error := DirAccess.rename_absolute(target_absolute, backup_absolute)
		if backup_error != OK:
			return false
		backup_created = true
	var rename_error := DirAccess.rename_absolute(temporary_absolute, target_absolute)
	if rename_error != OK:
		if backup_created:
			DirAccess.rename_absolute(backup_absolute, target_absolute)
		return false
	return true


func record_completion(level_id: int, world_id: int, stars: int, moves: int, next_level_id: int) -> Dictionary:
	var completed: Dictionary = data.get("completed_levels", {})
	var star_records: Dictionary = data.get("stars_by_level", {})
	var best_moves: Dictionary = data.get("best_moves", {})
	var key := str(level_id)
	var newly_completed := not bool(completed.get(key, false))
	var previous_best := int(best_moves.get(key, 2147483647))
	completed[key] = true
	star_records[key] = maxi(int(star_records.get(key, 0)), clampi(stars, 0, 3))
	if not best_moves.has(key) or moves < int(best_moves[key]):
		best_moves[key] = moves
	data["completed_levels"] = completed
	data["stars_by_level"] = star_records
	data["best_moves"] = best_moves
	data["unlocked_level"] = maxi(int(data.get("unlocked_level", 1)), next_level_id)
	data["unlocked_world"] = maxi(int(data.get("unlocked_world", 1)), world_id)
	data["current_world"] = world_id
	data["total_stars"] = _sum_stars(star_records)
	var world_reward := 0
	if newly_completed and _completed_count_for_world(completed, world_id) >= 50:
		var rewarded_worlds: Dictionary = data.get("world_hint_rewards", {})
		var world_key := str(world_id)
		if not bool(rewarded_worlds.get(world_key, false)):
			rewarded_worlds[world_key] = true
			data["world_hint_rewards"] = rewarded_worlds
			var balance_before := hint_inventory()
			add_hints(WORLD_HINT_REWARD)
			world_reward = hint_inventory() - balance_before
	return {
		"newly_completed": newly_completed,
		"new_best": moves < previous_best,
		"previous_best": previous_best if previous_best != 2147483647 else -1,
		"world_hint_reward": world_reward,
	}


func _completed_count_for_world(completed: Dictionary, world_id: int) -> int:
	var count := 0
	var first_level_id := (world_id - 1) * 50 + 1
	var last_level_id := world_id * 50
	for level_id in range(first_level_id, last_level_id + 1):
		if bool(completed.get(str(level_id), false)):
			count += 1
	return count


func completed_level_count() -> int:
	var completed: Dictionary = data.get("completed_levels", {})
	var count := 0
	for key in completed:
		if bool(completed[key]):
			count += 1
	return count


func unlock_achievement(achievement_id: String) -> bool:
	var achievements: Dictionary = data.get("achievements", {})
	if bool(achievements.get(achievement_id, false)):
		return false
	achievements[achievement_id] = true
	data["achievements"] = achievements
	return true


func record_level_performance(record: Dictionary) -> void:
	var history: Array = data.get("performance_history", [])
	history.append(record.duplicate(true))
	while history.size() > 30:
		history.pop_front()
	data["performance_history"] = history


func recent_performance() -> Array:
	return data.get("performance_history", []).duplicate(true)


func hint_inventory() -> int:
	return clampi(int(data.get("hint_inventory", STARTER_HINTS)), 0, MAX_HINT_INVENTORY)


func hint_usage_for_level(level_id: int) -> int:
	var usage: Dictionary = data.get("hint_usage_by_level", {})
	return maxi(0, int(usage.get(str(level_id), 0)))


func last_hint_state_for_level(level_id: int) -> String:
	var states: Dictionary = data.get("last_hint_state_by_level", {})
	return str(states.get(str(level_id), ""))


func hint_limit_for_level(level_id: int) -> int:
	return HintConfig.limit_for_level(level_id)


func consume_hint(level_id: int = -1, state_key: String = "") -> bool:
	var remaining := hint_inventory()
	if remaining <= 0:
		return false
	if level_id > 0 and hint_usage_for_level(level_id) >= hint_limit_for_level(level_id):
		return false
	if level_id > 0 and not state_key.is_empty() and last_hint_state_for_level(level_id) == state_key:
		return false
	data["hint_inventory"] = remaining - 1
	if level_id > 0:
		var usage: Dictionary = data.get("hint_usage_by_level", {})
		var level_key := str(level_id)
		usage[level_key] = hint_usage_for_level(level_id) + 1
		data["hint_usage_by_level"] = usage
		if not state_key.is_empty():
			var states: Dictionary = data.get("last_hint_state_by_level", {})
			states[level_key] = state_key
			data["last_hint_state_by_level"] = states
	return true


func add_hints(amount: int) -> int:
	var remaining := mini(MAX_HINT_INVENTORY, hint_inventory() + maxi(0, amount))
	data["hint_inventory"] = remaining
	return remaining


func claim_daily_hint_reward(date_key: String = "") -> int:
	var today := date_key if not date_key.is_empty() else Time.get_date_string_from_system()
	if str(data.get("last_daily_hint_reward_date", "")) == today:
		return 0
	data["last_daily_hint_reward_date"] = today
	var before := hint_inventory()
	add_hints(DAILY_HINT_REWARD)
	return hint_inventory() - before


func is_level_unlocked(level_id: int) -> bool:
	return level_id <= int(data.get("unlocked_level", 1))


func next_uncompleted_level_index(levels: Array) -> int:
	if levels.is_empty():
		return -1
	var unlocked_level_id := int(data.get("unlocked_level", 1))
	var completed: Dictionary = data.get("completed_levels", {})
	for index in levels.size():
		var level_data: Dictionary = levels[index]
		var level_id := int(level_data.get("id", index + 1))
		if level_id > unlocked_level_id:
			break
		if not bool(completed.get(str(level_id), false)):
			return index
	return clampi(unlocked_level_id - 1, 0, levels.size() - 1)


func update_settings(settings: Dictionary) -> void:
	var current: Dictionary = data.get("settings", {})
	for key in settings:
		current[key] = settings[key]
	data["settings"] = current


func is_auto_tips_enabled() -> bool:
	var settings: Dictionary = data.get("settings", {})
	return bool(settings.get("auto_tips_enabled", true))


func has_seen_mechanic_tip(mechanic_id: String) -> bool:
	var seen: Dictionary = data.get("seen_mechanic_tips", {})
	return bool(seen.get(mechanic_id, false))


func mark_mechanic_tip_seen(mechanic_id: String) -> void:
	var seen: Dictionary = data.get("seen_mechanic_tips", {})
	seen[mechanic_id] = true
	data["seen_mechanic_tips"] = seen


func _read_valid_save(path: String) -> Dictionary:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return {}
	var parsed = JSON.parse_string(file.get_as_text())
	if not parsed is Dictionary or int(parsed.get("schema_version", -1)) not in [1, 2, SCHEMA_VERSION]:
		return {}
	for key in ["unlocked_level", "unlocked_world", "current_world", "total_stars", "completed_levels", "stars_by_level", "best_moves", "settings"]:
		if not parsed.has(key):
			return {}
	if not parsed.completed_levels is Dictionary or not parsed.stars_by_level is Dictionary or not parsed.best_moves is Dictionary or not parsed.settings is Dictionary:
		return {}
	if not parsed.get("performance_history", []) is Array:
		return {}
	var settings: Dictionary = parsed.settings
	settings["adaptive_assistance"] = bool(settings.get("adaptive_assistance", true))
	settings["auto_tips_enabled"] = bool(settings.get("auto_tips_enabled", true))
	settings["haptics_enabled"] = bool(settings.get("haptics_enabled", true))
	settings["reduced_motion"] = bool(settings.get("reduced_motion", false))
	var seen_tips: Variant = parsed.get("seen_mechanic_tips", {})
	parsed["seen_mechanic_tips"] = seen_tips if seen_tips is Dictionary else {}
	var achievements: Variant = parsed.get("achievements", {})
	parsed["achievements"] = achievements if achievements is Dictionary else {}
	parsed["performance_history"] = parsed.get("performance_history", [])
	parsed["hint_inventory"] = clampi(int(parsed.get("hint_inventory", STARTER_HINTS)), 0, MAX_HINT_INVENTORY)
	var hint_usage: Variant = parsed.get("hint_usage_by_level", {})
	parsed["hint_usage_by_level"] = hint_usage if hint_usage is Dictionary else {}
	var world_rewards: Variant = parsed.get("world_hint_rewards", {})
	parsed["world_hint_rewards"] = world_rewards if world_rewards is Dictionary else {}
	var last_hint_states: Variant = parsed.get("last_hint_state_by_level", {})
	parsed["last_hint_state_by_level"] = last_hint_states if last_hint_states is Dictionary else {}
	parsed["last_daily_hint_reward_date"] = str(parsed.get("last_daily_hint_reward_date", ""))
	parsed["schema_version"] = SCHEMA_VERSION
	return parsed


func _default_data() -> Dictionary:
	return {
		"schema_version": SCHEMA_VERSION,
		"unlocked_level": 1,
		"unlocked_world": 1,
		"current_world": 1,
		"completed_levels": {},
		"stars_by_level": {},
		"best_moves": {},
		"achievements": {},
		"total_stars": 0,
		"hint_inventory": STARTER_HINTS,
		"hint_usage_by_level": {},
		"last_hint_state_by_level": {},
		"world_hint_rewards": {},
		"last_daily_hint_reward_date": "",
		"interstitial_completion_count": 0,
		"last_interstitial_unix": 0,
		"seen_mechanic_tips": {},
		"settings": {"sound_enabled": true, "haptics_enabled": true, "reduced_motion": false, "adaptive_assistance": true, "auto_tips_enabled": true},
		"performance_history": [],
	}


func _sum_stars(star_records: Dictionary) -> int:
	var total := 0
	for key in star_records:
		total += clampi(int(star_records[key]), 0, 3)
	return total
