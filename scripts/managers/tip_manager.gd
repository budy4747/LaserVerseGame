extends RefCounted
## Manages mechanic introduction tips and non-intrusive idle/restart assistance offers.

const IDLE_ASSIST_SECONDS := 60.0
const RESTART_ASSIST_THRESHOLD := 3

const MECHANIC_ORDER := ["splitter", "filter", "portal", "obstacle", "mirror"]
const MECHANIC_TIPS := {
	"mirror": {
		"title": "Mirrors",
		"body": "Tap any glowing mirror to rotate it 90° and redirect the laser beam.",
	},
	"obstacle": {
		"title": "Solid Blocks",
		"body": "Blocks stop laser beams completely. Route your beam around them.",
	},
	"splitter": {
		"title": "Beam Splitters",
		"body": "Splitters divide one incoming beam into two perpendicular beams.",
	},
	"filter": {
		"title": "Color Filters",
		"body": "Color filters only allow matching-color laser beams to pass through.",
	},
	"portal": {
		"title": "Portals",
		"body": "Portals teleport laser beams across the board to their paired exit.",
	},
}

var _current_level_id := -1
var _idle_seconds := 0.0
var _restarts := 0
var _paused := false
var _assist_offered_this_session := false


func begin_level(level_id: int, is_restart: bool, restarts_count: int) -> void:
	if not is_restart or level_id != _current_level_id:
		_current_level_id = level_id
		_assist_offered_this_session = false
	_idle_seconds = 0.0
	_restarts = restarts_count
	_paused = false


func record_progress() -> void:
	_idle_seconds = 0.0


func set_paused(paused: bool) -> void:
	_paused = paused


func get_idle_seconds() -> float:
	return _idle_seconds


func check_mechanic_tip(level_data: Dictionary, save_manager, save_path: String = "") -> Dictionary:
	if save_manager == null or not save_manager.is_auto_tips_enabled():
		return {"show": false}
	var present_types: Dictionary = {}
	for obj in level_data.get("objects", []):
		var obj_type := str(obj.get("type", ""))
		if not obj_type.is_empty():
			present_types[obj_type] = true
	for mechanic in MECHANIC_ORDER:
		if present_types.has(mechanic) and not save_manager.has_seen_mechanic_tip(mechanic):
			save_manager.mark_mechanic_tip_seen(mechanic)
			if not save_path.is_empty():
				save_manager.save(save_path)
			var info: Dictionary = MECHANIC_TIPS[mechanic]
			return {
				"show": true,
				"mechanic": mechanic,
				"title": str(info.title),
				"body": str(info.body),
			}
	return {"show": false}


func evaluate_assistance(delta: float, save_manager) -> Dictionary:
	if _paused or _assist_offered_this_session:
		return {"offer": false}
	if save_manager != null and not save_manager.is_auto_tips_enabled():
		return {"offer": false}
	_idle_seconds += maxf(0.0, delta)
	var reason := ""
	if _restarts >= RESTART_ASSIST_THRESHOLD:
		reason = "restarts"
	elif _idle_seconds >= IDLE_ASSIST_SECONDS:
		reason = "idle"
	if reason.is_empty():
		return {"offer": false}
	_assist_offered_this_session = true
	return {
		"offer": true,
		"reason": reason,
		"title": "Need a Hint?",
		"body": "Stuck on this puzzle? Tap Hint anytime for a step-by-step nudge.",
	}
