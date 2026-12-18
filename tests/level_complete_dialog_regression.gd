extends Node

const DialogScene = preload("res://UI/LevelCompleteDialog.tscn")
const DialogScript = preload("res://UI/level_complete_dialog.gd")

var _passed := 0
var _failed := 0
var _results: Array[String] = []


func _ready() -> void:
	await _test_dialog_data_and_actions()
	print("[Level completion dialog regression]\nPASSED: %d\nFAILED: %d\n%s" % [_passed, _failed, "\n".join(_results)])
	get_tree().quit(0 if _failed == 0 else 1)


func _check(label: String, condition: bool) -> void:
	if condition:
		_passed += 1
		_results.append("PASS  " + label)
	else:
		_failed += 1
		_results.append("FAIL  " + label)


func _make_dialog(stars: int, final_level: bool = false) -> Control:
	var dialog := DialogScene.instantiate() as Control
	dialog.call("configure", {
		"level_id": 401,
		"world_id": 9,
		"world_name": "Master Circuit",
		"stars": stars,
		"moves": 5,
		"best_moves": 4,
		"new_record": true,
		"achievement": "SHARED CIRCUIT",
		"replay_message": "Replay to improve your star rating" if stars < 3 else "",
		"completed_count": 401,
		"total_levels": 500,
		"total_stars": 1203,
		"has_next": not final_level,
		"next_level_id": 402,
		"campaign_complete": final_level,
		"reduced_motion": true,
	})
	add_child(dialog)
	return dialog


func _test_dialog_data_and_actions() -> void:
	for viewport_size in [Vector2(1080, 1920), Vector2(720, 1280), Vector2(360, 640)]:
		var safe := Vector4(12, 28, 12, 36)
		var responsive_rect: Rect2 = DialogScript.calculate_dialog_rect(viewport_size, safe, 720.0)
		var safe_bounds := Rect2(Vector2(safe.x, safe.y), viewport_size - Vector2(safe.x + safe.z, safe.y + safe.w))
		_check("responsive card fits %s portrait viewport" % str(viewport_size), responsive_rect.position.x >= safe_bounds.position.x and responsive_rect.position.y >= safe_bounds.position.y and responsive_rect.end.x <= safe_bounds.end.x and responsive_rect.end.y <= safe_bounds.end.y)
		_check("responsive card stays inside the available width", responsive_rect.size.x <= viewport_size.x - safe.x - safe.z and responsive_rect.size.y <= viewport_size.y - safe.y - safe.w)
	for star_count in [1, 2, 3]:
		var dialog := _make_dialog(star_count)
		await get_tree().process_frame
		var popup_rect := (dialog.get_node("VictoryPanel") as Control).get_global_rect()
		var viewport_rect := dialog.get_viewport_rect()
		_check("victory panel is centered, contained, and not full-screen", popup_rect.position.x >= viewport_rect.position.x and popup_rect.position.y >= viewport_rect.position.y and popup_rect.end.x <= viewport_rect.end.x and popup_rect.end.y <= viewport_rect.end.y and popup_rect.size.y < viewport_rect.size.y * 0.90)
		var viewport_center := viewport_rect.position + viewport_rect.size * 0.5
		var popup_center := popup_rect.position + popup_rect.size * 0.5
		_check("victory card is centered in the screen", popup_center.distance_to(viewport_center) < 2.0)
		var data: Dictionary = dialog.get("result")
		_check("completion screen uses the actual %d-star result" % star_count, int(data.get("stars", 0)) == star_count)
		_check("completion screen receives level, world, progress, and achievement data", int(data.get("level_id", 0)) == 401 and str(data.get("world_name", "")) == "Master Circuit" and int(data.get("completed_count", 0)) == 401 and str(data.get("achievement", "")) == "SHARED CIRCUIT")
		var replay_button := dialog.find_child("ReplayButton", true, false) as Button
		var next_button := dialog.find_child("NextButton", true, false) as Button
		var home_button := dialog.find_child("HomeButton", true, false) as Button
		_check("completion actions have touch-sized replay, next, and home buttons", replay_button != null and replay_button.size.y >= 48.0 and next_button != null and next_button.size.y >= 48.0 and home_button != null and home_button.size.y >= 48.0)
		_check("three-star completion never shows replay improvement text", star_count != 3 or str(data.get("replay_message", "")).is_empty())
		dialog.queue_free()
		await get_tree().process_frame

	var actions_dialog := _make_dialog(2)
	await get_tree().process_frame
	var emitted := {"next": 0, "replay": 0, "home": 0}
	actions_dialog.connect("next_pressed", func(): emitted["next"] += 1)
	actions_dialog.connect("replay_pressed", func(): emitted["replay"] += 1)
	actions_dialog.connect("home_pressed", func(): emitted["home"] += 1)
	(actions_dialog.find_child("ReplayButton", true, false) as Button).pressed.emit()
	actions_dialog.call("_on_action", "replay_pressed")
	_check("replay action fires only once after repeat taps", emitted["replay"] == 1)
	actions_dialog.queue_free()
	await get_tree().process_frame

	var next_dialog := _make_dialog(1)
	await get_tree().process_frame
	var next_count := {"count": 0}
	next_dialog.connect("next_pressed", func(): next_count["count"] += 1)
	(next_dialog.find_child("NextButton", true, false) as Button).pressed.emit()
	_check("Next Level action is available and emits once", next_count["count"] == 1)
	next_dialog.queue_free()
	await get_tree().process_frame

	var home_dialog := _make_dialog(1)
	await get_tree().process_frame
	var home_count := {"count": 0}
	home_dialog.connect("home_pressed", func(): home_count["count"] += 1)
	(home_dialog.find_child("HomeButton", true, false) as Button).pressed.emit()
	_check("Home action emits once", home_count["count"] == 1)
	home_dialog.queue_free()
	await get_tree().process_frame

	var final_dialog := _make_dialog(3, true)
	await get_tree().process_frame
	_check("final level shows campaign completion and hides Next Level", bool(final_dialog.get("_campaign_complete")) and not (final_dialog.find_child("NextButton", true, false) as Button).visible and (final_dialog.find_child("ReplayButton", true, false) as Button).visible)
	final_dialog.queue_free()
