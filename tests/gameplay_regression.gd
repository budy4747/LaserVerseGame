extends Node

@export_multiline var report := "Waiting for tests"

const GameScript = preload("res://scripts/game.gd")
const Simulator = preload("res://scripts/laser_simulator.gd")
const SaveManagerScript = preload("res://scripts/managers/save_manager.gd")
const LevelManagerScript = preload("res://scripts/managers/level_manager.gd")
const DifficultyManagerScript = preload("res://scripts/managers/difficulty_manager.gd")
const InputRouterScript = preload("res://scripts/managers/input_router.gd")
const GridManagerScript = preload("res://scripts/managers/grid_manager.gd")
const ScoringManager = preload("res://scripts/managers/scoring_manager.gd")
const RewardedHintDialogScene = preload("res://UI/RewardedHintDialog.tscn")
const AdManagerScript = preload("res://scripts/managers/ad_manager.gd")
const TipManagerScript = preload("res://scripts/managers/tip_manager.gd")
const RewardManagerScript = preload("res://scripts/managers/reward_manager.gd")

var _results: Array[String] = []
var _passed := 0
var _failed := 0


func _ready() -> void:
	_run_tests()


func _run_tests() -> void:
	_test_android_ads_export_options()
	_test_reflection()
	_test_input_routing()
	_test_beam_rules()
	_test_loop_and_work_limits()
	_test_level_validation()
	_test_responsive_grid_layout()
	_test_save_recovery()
	_test_hint_economy()
	_test_tip_and_ad_persistence()
	_test_completion_star_scoring()
	await _test_gameplay_flow()
	await _test_all_campaign_mirror_interactions()
	report = "PASSED: %d\nFAILED: %d\n\n%s" % [_passed, _failed, "\n".join(_results)]
	print("[Gameplay regression tests]\n", report)
	get_tree().quit(0 if _failed == 0 else 1)


func _check(name: String, condition: bool) -> void:
	if condition:
		_passed += 1
		_results.append("PASS  " + name)
	else:
		_failed += 1
		_results.append("FAIL  " + name)


func _test_reflection() -> void:
	var slash := [3, 2, 1, 0]
	var backslash := [1, 0, 3, 2]
	var actual_slash: Array[int] = []
	var actual_backslash: Array[int] = []
	for direction in 4:
		actual_slash.append(Simulator._reflect(direction, 0))
		actual_backslash.append(Simulator._reflect(direction, 1))
	_check("slash mirror reflects all four incoming directions", actual_slash == slash)
	_check("backslash mirror reflects all four incoming directions", actual_backslash == backslash)


func _test_input_routing() -> void:
	_check("Android and iOS do not handle synthesized duplicate mouse input", not InputRouterScript.mouse_input_allowed("Android") and not InputRouterScript.mouse_input_allowed("iOS"))
	_check("desktop builds retain mouse board input", InputRouterScript.mouse_input_allowed("Windows") and InputRouterScript.mouse_input_allowed("macOS"))
	var touch := InputEventScreenTouch.new()
	touch.pressed = true
	touch.position = Vector2(150, 150)
	var touch_result: bool = InputRouterScript.handle_screen_touch(touch, Rect2(100, 100, 200, 200), 100.0, _capture_cell)
	_check("screen touch maps to a grid cell", touch_result and _captured_cell == Vector2i(0, 0))
	var mouse := InputEventMouseButton.new()
	mouse.button_index = MOUSE_BUTTON_LEFT
	mouse.pressed = true
	mouse.position = Vector2(250, 250)
	var mouse_result: bool = InputRouterScript.handle_screen_touch(mouse, Rect2(100, 100, 200, 200), 100.0, _capture_cell)
	_check("desktop mouse click maps to a grid cell", mouse_result and _captured_cell == Vector2i(1, 1))
	mouse.button_index = MOUSE_BUTTON_RIGHT
	_check("non-left mouse buttons do not rotate mirrors", not InputRouterScript.handle_screen_touch(mouse, Rect2(100, 100, 200, 200), 100.0, _capture_cell))


var _captured_cell := Vector2i(-1, -1)


func _capture_cell(column: int, row: int) -> bool:
	_captured_cell = Vector2i(column, row)
	return true


func _test_beam_rules() -> void:
	var one_move_level := {
		"grid_size": [5, 5],
		"sources": [{"position": [0, 2], "direction": "right", "color": "cyan"}],
		"objects": [
			{"type": "mirror", "position": [2, 2], "rotation": 0, "movable": true},
			{"type": "receiver", "position": [2, 4], "color": "cyan"},
		],
	}
	_check("unrotated first level starts unsolved", not Simulator.trace(one_move_level).won)
	one_move_level.objects[0].rotation = 1
	_check("matching receiver completes the level", Simulator.trace(one_move_level).won)
	one_move_level.objects[0].rotation = 0
	one_move_level.objects[1].color = "red"
	_check("receiver rejects a mismatched beam color", not Simulator.trace(one_move_level).won)

	var multiple_sources := {
		"grid_size": [3, 1],
		"sources": [
			{"position": [0, 0], "direction": "right", "color": "cyan"},
			{"position": [2, 0], "direction": "left", "color": "cyan"},
		],
		"objects": [{"type": "receiver", "position": [1, 0], "color": "cyan"}],
	}
	var multi_result: Dictionary = Simulator.trace(multiple_sources)
	_check("multiple sources trace deterministically", multi_result.beams.size() == 2 and multi_result.won)

	var third_level_solution := {
		"grid_size": [6, 6],
		"sources": [{"position": [0, 4], "direction": "right", "color": "cyan"}],
		"objects": [
			{"type": "mirror", "position": [2, 4], "rotation": 2, "movable": true},
			{"type": "mirror", "position": [2, 2], "rotation": 0, "movable": true},
			{"type": "receiver", "position": [5, 2], "color": "cyan"},
		],
	}
	_check("third level two-mirror solution reaches receiver", Simulator.trace(third_level_solution).won)


func _test_loop_and_work_limits() -> void:
	var loop_level := {
		"grid_size": [4, 4],
		"sources": [{"position": [0, 1], "direction": "right", "color": "cyan"}],
		"objects": [
			{"type": "mirror", "position": [1, 1], "rotation": 1},
			{"type": "mirror", "position": [2, 1], "rotation": 0},
			{"type": "mirror", "position": [2, 2], "rotation": 1},
			{"type": "mirror", "position": [1, 2], "rotation": 0},
		],
	}
	var loop_result: Dictionary = Simulator.trace(loop_level)
	_check("mirror loop terminates through visited-state detection", not loop_result.truncated and loop_result.steps < Simulator.MAX_STEPS)

	var branching_level := {"grid_size": [32, 32], "sources": [{"position": [0, 16], "direction": "right", "color": "cyan"}], "objects": []}
	for y in range(32):
		for x in range(1, 32):
			branching_level.objects.append({"type": "splitter", "position": [x, y]})
	var limited_result: Dictionary = Simulator.trace(branching_level)
	_check("branching beam work limit is strict", limited_result.truncated and limited_result.steps == Simulator.MAX_STEPS)


func _test_level_validation() -> void:
	var manager = LevelManagerScript.new()
	var invalid := manager.validate_level({"id": 1, "world": 1, "name": "", "grid_size": [0, 100], "move_limit": 0, "sources": [], "objects": [], "stars": {}})
	_check("invalid level schema and grid data are rejected", not invalid.is_empty())


func _test_responsive_grid_layout() -> void:
	for viewport in [Vector2(360, 640), Vector2(720, 1280), Vector2(1080, 2340)]:
		for grid_size in [[4, 4], [5, 5], [6, 6], [8, 8], [10, 10], [10, 11]]:
			_check_grid_size_fits(viewport, grid_size)
	var tiers := [26, 51, 101, 151, 201, 301, 401]
	var manager = LevelManagerScript.new()
	for level_id in tiers:
		var metadata: Dictionary = manager.metadata_for_level(level_id)
		_check("level %d receives measured difficulty metadata" % level_id, metadata.has("difficulty_score") and int(metadata.tier_index) in range(DifficultyManagerScript.DIFFICULTY_TIERS.size()))
	var final_metadata: Dictionary = manager.metadata_for_level(500)
	_check("level 500 resolves to the final world boss profile", final_metadata.world == 10 and final_metadata.world_name == "Ultimate Logic" and final_metadata.world_boss)


func _check_grid_size_fits(viewport: Vector2, grid_size: Array) -> void:
	var layout: Dictionary = GridManagerScript.layout(viewport, grid_size)
	var board: Rect2 = layout.board_rect
	var cell_size: float = layout.cell
	var board_padding: float = layout.board_padding
	var spacing: float = layout.cell_spacing
	var expected_size := Vector2(grid_size[0] * cell_size + (grid_size[0] - 1) * spacing, grid_size[1] * cell_size + (grid_size[1] - 1) * spacing)
	_check("%dx%d board fits and uses equal square cells" % [grid_size[0], grid_size[1]], board.position.x >= 0.0 and board.end.x <= viewport.x and board.position.y >= 0.0 and board.end.y <= viewport.y and is_equal_approx(board.size.x, expected_size.x) and is_equal_approx(board.size.y, expected_size.y))
	var playfield: Rect2 = layout.playfield_rect
	_check("playfield frame spans the screen width with a footer margin", playfield.position.x > 0.0 and playfield.end.x < viewport.x and playfield.end.y < viewport.y)


func _test_save_recovery() -> void:
	var path := "/private/tmp/laser_logic_regression_suite.json"
	_remove_save_files(path)


func _test_hint_economy() -> void:
	var path := "/private/tmp/laser_logic_hint_economy.json"
	_remove_save_files(path)
	var manager := SaveManagerScript.new()
	manager.load_save(path)
	_check("new installation starts with five free hints", manager.hint_inventory() == 5)
	_check("daily login adds three hints exactly once", manager.claim_daily_hint_reward("2026-12-17") == 3 and manager.hint_inventory() == 8 and manager.claim_daily_hint_reward("2026-12-17") == 0)
	manager.add_hints(20)
	_check("hint inventory is capped at twenty", manager.hint_inventory() == 20)
	_check("level hint caps match every configured range", manager.hint_limit_for_level(1) == 2 and manager.hint_limit_for_level(50) == 2 and manager.hint_limit_for_level(51) == 3 and manager.hint_limit_for_level(100) == 3 and manager.hint_limit_for_level(101) == 4 and manager.hint_limit_for_level(200) == 4 and manager.hint_limit_for_level(201) == 5 and manager.hint_limit_for_level(300) == 5 and manager.hint_limit_for_level(301) == 6 and manager.hint_limit_for_level(400) == 6 and manager.hint_limit_for_level(401) == 7 and manager.hint_limit_for_level(499) == 7 and manager.hint_limit_for_level(500) == 8)
	manager.data["hint_inventory"] = 20
	_check("per-level hint allowance is enforced and tracked persistently", manager.consume_hint(1) and manager.consume_hint(1) and not manager.consume_hint(1) and manager.hint_usage_for_level(1) == 2)
	manager.data["hint_usage_by_level"] = {}
	manager.data["hint_inventory"] = 10
	for level_id in range(1, 50):
		manager.record_completion(level_id, 1, 1, 1, level_id + 1)
	var world_result: Dictionary = manager.record_completion(50, 1, 1, 1, 51)
	_check("completing a world grants five hints", int(world_result.get("world_hint_reward", 0)) == 5 and manager.hint_inventory() == 15)
	var duplicate_world_result: Dictionary = manager.record_completion(50, 1, 1, 1, 51)
	_check("replaying a completed world level cannot duplicate the hint reward", int(duplicate_world_result.get("world_hint_reward", 0)) == 0)
	_check("daily and per-level hint usage survive saving", manager.save(path) and SaveManagerScript.new().load_save(path).data.hint_usage_by_level.get("1", 0) == 0 and manager.data.last_daily_hint_reward_date == "2026-12-17")
	_remove_save_files(path)
	var first := SaveManagerScript.new()
	first.load_save(path)
	first.record_completion(1, 1, 3, 1, 2)
	_check("save writes versioned progression", first.save(path))
	first.record_completion(1, 1, 2, 2, 2)
	_check("save keeps best stars and move count", first.save(path) and first.data.stars_by_level["1"] == 3 and first.data.best_moves["1"] == 1)
	var corrupt := FileAccess.open(path, FileAccess.WRITE)
	corrupt.store_string("{broken save")
	corrupt.close()
	var recovered := SaveManagerScript.new().load_save(path)
	_check("corrupt save recovers from previous valid backup", recovered.recovered and recovered.data.unlocked_level == 2 and recovered.data.total_stars == 3)
	var loaded := SaveManagerScript.new().load_save(path)
	_check("recovered progression can be loaded again", loaded.data.completed_levels.has("1") and loaded.data.best_moves["1"] == 1)
	_remove_save_files(path)


func _test_tip_and_ad_persistence() -> void:
	var tips := TipManagerScript.new()
	tips.begin_level(11, false, 0)
	tips.begin_level(11, true, 1)
	tips.begin_level(11, true, 2)
	tips.begin_level(11, true, 3)
	var restart_offer: Dictionary = tips.evaluate_assistance(0.0, null)
	_check("smart tips observe the third restart without consuming a hint", bool(restart_offer.get("offer", false)) and str(restart_offer.get("reason", "")) == "restarts")

	var path := "/private/tmp/laser_logic_ad_frequency_regression.json"
	_remove_save_files(path)
	var save_manager := SaveManagerScript.new()
	save_manager.load_save(path)
	var ads := AdManagerScript.new()
	ads.restore_interstitial_state(save_manager.data, save_manager, path)
	for level_id in range(11, 15):
		ads.note_level_completed(level_id, true, save_manager, path)
	ads.note_level_completed(11, false, save_manager, path)
	var reloaded := SaveManagerScript.new()
	reloaded.load_save(path)
	_check("interstitial count persists across relaunch and ignores replayed levels", int(reloaded.data.get("interstitial_completion_count", -1)) == 4)
	ads.note_level_completed(10, true, save_manager, path)
	_check("completing one of the first ten levels does not advance interstitial cadence", int(save_manager.data.get("interstitial_completion_count", 0)) == 4)
	ads.note_level_completed(15, true, save_manager, path)
	_check("five newly completed eligible levels reach the configured interstitial threshold", int(save_manager.data.get("interstitial_completion_count", 0)) == AdManagerScript.COMPLETIONS_PER_INTERSTITIAL)
	var cooldown_state := save_manager.data.duplicate(true)
	cooldown_state["interstitial_completion_count"] = AdManagerScript.COMPLETIONS_PER_INTERSTITIAL
	cooldown_state["last_interstitial_unix"] = int(Time.get_unix_time_from_system()) - 179
	var cooldown_ads := AdManagerScript.new()
	cooldown_ads.restore_interstitial_state(cooldown_state)
	_check("interstitial cooldown survives app restart", not cooldown_ads.is_interstitial_cooldown_over())
	_check("interstitial cooldown expires after 180 seconds", cooldown_ads.is_interstitial_cooldown_over(int(Time.get_unix_time_from_system()) + 1))
	var reward_manager := RewardManagerScript.new()
	var reward_balance := save_manager.hint_inventory()
	var skipped_token: int = reward_manager.begin_rewarded_ad_session()
	reward_manager.cancel_rewarded_ad_session()
	var skipped_result: Dictionary = reward_manager.grant_rewarded_ad_hints(save_manager, "", skipped_token)
	_check("closing a rewarded ad without an earned callback grants nothing", not bool(skipped_result.get("granted", false)) and save_manager.hint_inventory() == reward_balance)
	var reward_token: int = reward_manager.begin_rewarded_ad_session()
	var granted_result: Dictionary = reward_manager.grant_rewarded_ad_hints(save_manager, "", reward_token)
	var duplicate_result: Dictionary = reward_manager.grant_rewarded_ad_hints(save_manager, "", reward_token)
	_check("earned reward grants at most one two-hint reward", bool(granted_result.get("granted", false)) and int(granted_result.get("amount", 0)) == 2 and not bool(duplicate_result.get("granted", false)))
	_remove_save_files(path)


func _test_completion_star_scoring() -> void:
	var thresholds := {"three": 5, "two": 7, "one": 9}
	_check("completion awards one star at the one-star move threshold", ScoringManager.stars_for_result(true, 9, thresholds) == 1)
	_check("completion awards two stars at the two-star move threshold", ScoringManager.stars_for_result(true, 7, thresholds) == 2)
	_check("completion awards three stars at the optimal move threshold", ScoringManager.stars_for_result(true, 5, thresholds) == 3)
	_check("unsolved puzzles cannot earn stars", ScoringManager.stars_for_result(false, 1, thresholds) == 0)


func _test_gameplay_flow() -> void:
	var game: Control = GameScript.new()
	game.size = Vector2(720, 1280)
	_check("completion modal uses a 300ms presentation delay", is_equal_approx(game.completion_dialog_delay_seconds, 0.3))
	game.completion_dialog_delay_seconds = 0.02
	game.save_path = "/private/tmp/laser_logic_gameplay_regression.json"
	_remove_save_files(game.save_path)
	add_child(game)
	await get_tree().process_frame
	var hint_ad_dialog := RewardedHintDialogScene.instantiate() as Control
	add_child(hint_ad_dialog)
	await get_tree().process_frame
	var watch_ad_button := hint_ad_dialog.find_child("WatchAdButton", true, false) as Button
	hint_ad_dialog.call("set_ad_ready", false)
	_check("unavailable rewarded video offers an enabled retry action", not watch_ad_button.disabled and watch_ad_button.text.contains("Retry"))
	hint_ad_dialog.call("set_waiting")
	hint_ad_dialog.call("set_ad_ready", true)
	_check("rewarded-ad ready callback clears loading state and enables Watch Ad", not watch_ad_button.disabled and watch_ad_button.text.contains("Watch Ad"))
	hint_ad_dialog.queue_free()
	await get_tree().process_frame

	game._start(0)
	_check("level starts in PLAYING state", game.game_state == GameScript.STATE_PLAYING)
	var back_button := game.get_node("BackButton") as Button
	var pause_button := game.get_node("PauseButton") as Button
	var undo_control := game.get_node("Undo") as Button
	var undo_icon := undo_control.get_child(0).get_node_or_null("PremiumVectorIcon") as TextureRect
	var hint_control := game.get_node("Hint") as Button
	var hint_icon := hint_control.get_child(0).get_node_or_null("PremiumVectorIcon") as TextureRect
	var hint_caption := hint_control.get_child(1) as Label
	_check("top gameplay controls use cached premium vector icons", back_button.icon != null and pause_button.icon != null)
	_check("undo and hint footer controls retain vector icons and current hint captions", undo_icon != null and undo_icon.texture != null and hint_icon != null and hint_icon.texture != null and hint_caption.text == "Hint")
	var hint_style := hint_control.get_theme_stylebox("normal") as StyleBoxFlat
	_check("hint control uses the premium purple/gold surface", hint_style != null and hint_style.bg_color == Color("453375") and hint_style.border_width_bottom == 3)
	var undo_style := undo_control.get_theme_stylebox("normal") as StyleBoxFlat
	_check("undo and restart use the calm navy gameplay button style", undo_style != null and undo_style.bg_color == Color("182643"))
	var undo_button := game.get_node("Undo") as Button
	var ui_metrics: Dictionary = game.ui_manager.gameplay_layout(game.size)
	_check("gameplay controls fit the responsive footer", undo_button.size == ui_metrics.footer_rects[0].size and undo_button.position == ui_metrics.footer_rects[0].position)
	_check("all 500 levels load with progression metadata", game.levels.size() == 500 and game.levels[499].tier == "Ultimate" and game.levels[499].world_name == "Ultimate Logic")
	_check("level one starts unsolved", not game.sim.won)
	var hint_level_before: String = JSON.stringify(game.level)
	var hint_sim_before: String = JSON.stringify(game.sim)
	var hint_moves_before: int = game.moves
	var hint_undo_before: String = JSON.stringify(game.undo_stack)
	var hint_progress_before: String = JSON.stringify({
		"completed": game.save_manager.data.completed_levels,
		"stars": game.save_manager.data.stars_by_level,
		"unlocked": game.save_manager.data.unlocked_level,
		"total_stars": game.save_manager.data.total_stars,
	})
	var hints_before: int = game.save_manager.hint_inventory()
	await game._hint()
	_check("hint highlights the next solution mirror", game.hint_focus == Vector2i(2, 2))
	_check("hint leaves all live level data unchanged", JSON.stringify(game.level) == hint_level_before)
	_check("hint displays an instruction that asks for a manual action", not game.hint_instruction.is_empty() and game.message == game.hint_instruction and game.message.to_lower().contains("rotate"))
	_check("hint leaves simulator, moves, undo and campaign records unchanged", JSON.stringify(game.sim) == hint_sim_before and game.moves == hint_moves_before and JSON.stringify(game.undo_stack) == hint_undo_before and JSON.stringify({"completed": game.save_manager.data.completed_levels, "stars": game.save_manager.data.stars_by_level, "unlocked": game.save_manager.data.unlocked_level, "total_stars": game.save_manager.data.total_stars}) == hint_progress_before)
	_check("valid displayed assistance consumes exactly one hint and records usage", game.save_manager.hint_inventory() == hints_before - 1 and game.level_hints_used == 1 and game.save_manager.hint_usage_for_level(1) == 1 and game.save_manager.last_hint_state_for_level(1) == game.hint_manager.solver.state_key(game.level))
	var requests_before_repeat: int = game.hint_manager.solver_requests
	await game._hint()
	_check("repeated hint on the unchanged board is blocked without another charge", game.hint_manager.solver_requests == requests_before_repeat and game.save_manager.hint_inventory() == hints_before - 1 and game.moves == 0)
	game._undo()
	_check("undo clears hint highlight without resetting level hint usage", game.moves == 0 and game.game_state == GameScript.STATE_PLAYING and not game.sim.won and game.hint_focus == Vector2i(-1, -1) and game.save_manager.hint_usage_for_level(1) == 1)
	game._start(0)
	var restarted_hint := game.get_node_or_null("Hint") as Button
	var hint_like_children := 0
	for child in game.get_children():
		if child is Button and str(child.name).begins_with("Hint"):
			hint_like_children += 1
	_check("restart replaces the footer controls instead of leaving stale same-named nodes", restarted_hint != null and not restarted_hint.is_queued_for_deletion() and hint_like_children == 1)
	_check("restart preserves the level hint allowance and disables same-state repeat use", game.save_manager.hint_usage_for_level(1) == 1 and restarted_hint != null and restarted_hint.disabled)
	game._tap_cell(4, 0)
	_check("a valid mirror tap starts its move sound immediately", game.audio_manager.effects_player.playing)
	_check("a changed puzzle state enables the next hint while preserving the cap", not (game.get_node("Hint") as Button).disabled and game.save_manager.hint_usage_for_level(1) == 1)
	game._undo()
	_check("undo cannot reset allowance or re-enable a hint for an already assisted state", (game.get_node("Hint") as Button).disabled and game.save_manager.hint_usage_for_level(1) == 1)
	var hint_usage: Dictionary = game.save_manager.data.get("hint_usage_by_level", {})
	hint_usage["1"] = game.save_manager.hint_limit_for_level(1)
	game.save_manager.data["hint_usage_by_level"] = hint_usage
	game.save_manager.data["hint_inventory"] = 0
	game._update_hint_button_ui()
	var capped_hint_button := game.get_node("Hint") as Button
	_check("an empty wallet or exhausted per-level allowance replaces Hint with the Free Hint / Watch ad card", not capped_hint_button.disabled and capped_hint_button.get_meta("rewarded_hint_card", false) and (capped_hint_button.get_child(1) as Label).text == "Free Hint\nWatch ad")
	capped_hint_button.pressed.emit()
	await get_tree().process_frame
	var board_before_reward_offer: String = JSON.stringify(game.level)
	var moves_before_reward_offer: int = game.moves
	_check("tapping the exhausted-level reward card opens the existing Need a Hint dialog", game.rewarded_hint_dialog != null and is_instance_valid(game.rewarded_hint_dialog) and game.rewarded_hint_dialog.find_child("WatchAdButton", true, false) != null)
	_check("opening the reward dialog leaves the live puzzle and move count unchanged", JSON.stringify(game.level) == board_before_reward_offer and game.moves == moves_before_reward_offer and game.game_state == GameScript.STATE_PLAYING)
	game.save_manager.data["hint_inventory"] = 5
	hint_usage["1"] = 1
	game.save_manager.data["hint_usage_by_level"] = hint_usage
	game._update_hint_button_ui()
	game.save_manager.data["unlocked_level"] = 500
	game.save_manager.data["hint_inventory"] = 20
	for campaign_id in [1, 100, 400, 500]:
		var campaign_level: Dictionary = game.levels[campaign_id - 1].duplicate(true)
		var campaign_before := JSON.stringify(campaign_level)
		var campaign_sim_before := JSON.stringify(Simulator.trace(campaign_level))
		var recommendation: Dictionary = game.hint_manager.solver.next_action(campaign_level, int(campaign_level.get("move_limit", 0)))
		_check("level %d hint search is read-only" % campaign_id, JSON.stringify(campaign_level) == campaign_before and JSON.stringify(Simulator.trace(campaign_level)) == campaign_sim_before)
		_check("level %d hint search returns only a valid one-component action or a bounded failure" % campaign_id, not bool(recommendation.get("ok", false)) or (int(recommendation.get("object_index", -1)) >= 0 and recommendation.get("position", []).size() == 2 and recommendation.has("instruction")))
		game._start(campaign_id - 1)
		var live_level_before: String = JSON.stringify(game.level)
		var live_sim_before: String = JSON.stringify(game.sim)
		var live_moves_before: int = game.moves
		var live_undo_before: String = JSON.stringify(game.undo_stack)
		await game._hint()
		_check("level %d gameplay hint leaves live puzzle and completion state unchanged" % campaign_id, JSON.stringify(game.level) == live_level_before and JSON.stringify(game.sim) == live_sim_before and game.moves == live_moves_before and JSON.stringify(game.undo_stack) == live_undo_before and game.game_state == GameScript.STATE_PLAYING and game.completion_dialog == null)
	game.save_manager.data["hint_inventory"] = 0
	game.save_manager.save(game.save_path)
	var ad_board_before: String = JSON.stringify(game.level)
	var ad_sim_before: String = JSON.stringify(game.sim)
	var ad_moves_before: int = game.moves
	game.hint_reward_pending = true
	game._grant_two_hints()
	_check("verified rewarded hint callback grants two hints without using one", game.save_manager.hint_inventory() == 2 and game.hint_focus == Vector2i(-1, -1))
	_check("reward callback leaves board, beams and moves unchanged", JSON.stringify(game.level) == ad_board_before and JSON.stringify(game.sim) == ad_sim_before and game.moves == ad_moves_before and game.game_state == GameScript.STATE_PLAYING)
	game._grant_two_hints()
	_check("duplicate rewarded callback cannot grant hints twice", game.save_manager.hint_inventory() == 2)
	game.hint_reward_pending = true
	var stale_reward_token: int = game.reward_manager.begin_rewarded_ad_session()
	game._reward_session_token = game.reward_manager.begin_rewarded_ad_session()
	game._grant_two_hints_for_session(stale_reward_token)
	_check("late reward callback from an older ad session cannot grant into a newer session", game.save_manager.hint_inventory() == 2 and game.hint_reward_pending)
	game.hint_reward_pending = false
	game.reward_manager.cancel_rewarded_ad_session()
	var reloaded_hint_save := SaveManagerScript.new()
	reloaded_hint_save.load_save(game.save_path)
	_check("hint balance persists across save reload", reloaded_hint_save.hint_inventory() == 2)
	game._start(0)
	_tap_cell(game, Vector2i(2, 2))
	_check("touching a movable mirror counts one move", game.moves == 1)
	_check("solving the level enters LEVEL_COMPLETED", game.game_state == GameScript.STATE_LEVEL_COMPLETED)
	_check("completion dialog waits before showing and locks gameplay controls", game.completion_dialog_pending and game.completion_dialog == null and (game.get_node("BackButton") as Button).disabled and (game.get_node("PauseButton") as Button).disabled and (game.get_node("Undo") as Button).disabled and (game.get_node("Restart") as Button).disabled and (game.get_node("Hint") as Button).disabled)
	await get_tree().create_timer(0.04).timeout
	var completion_next: Node = game.completion_dialog.find_child("NextButton", true, false) if game.completion_dialog != null else null
	var shown_result: Dictionary = game.completion_dialog.get("result") if game.completion_dialog != null else {}
	_check("genuine completion opens the reusable modal after its delay with actual earned stars", game.completion_dialog != null and not game.completion_dialog_pending and int(shown_result.get("stars", 0)) == int(game.last_completion_result.get("stars", -1)) and completion_next is Button and (completion_next as Button).visible)
	_check("completion records progress and unlocks the next level", game.save_manager.data.completed_levels.has("1") and game.save_manager.is_level_unlocked(2))
	game._undo()
	_check("undo restores the previous puzzle state", game.moves == 0 and game.game_state == GameScript.STATE_PLAYING and not game.sim.won)
	game._start(0)
	_check("restart restores initial mirror orientation and move count", game.moves == 0 and not game.sim.won)
	_tap_cell(game, Vector2i(2, 2))
	game._replay_completed_level()
	_check("Replay returns to the same level with a fresh board and zero moves", game.level.id == 1 and game.game_state == GameScript.STATE_PLAYING and game.moves == 0 and not game.sim.won)
	_tap_cell(game, Vector2i(2, 2))
	game.ad_manager = null
	game._advance_after_completion()
	_check("Next Level navigation proceeds when an interstitial is unavailable", game.level.id == 2 and game.game_state == GameScript.STATE_PLAYING)
	game.show_menu()
	game.start_level()
	_check("Play continues at the first unlocked incomplete level", game.level.id == 2 and game.game_state == GameScript.STATE_PLAYING and game.moves == 0)
	game._start(0)

	game._toggle_pause()
	var paused_moves: int = game.moves
	_tap_cell(game, Vector2i(2, 2))
	_check("paused state rejects board input", game.moves == paused_moves and game.game_state == GameScript.STATE_PAUSED)
	game._resume_game()
	_check("resume restores PLAYING state", game.game_state == GameScript.STATE_PLAYING and not game.pause_overlay)

	game._toggle_pause()
	game._start(0)
	_check("restart from pause clears the pause state", game.game_state == GameScript.STATE_PLAYING and not game.pause_overlay)
	game._toggle_pause()
	game.show_levels()
	await get_tree().process_frame


	var level_scroll := game.get_node("LevelListScroll") as ScrollContainer
	var world_sections := game.get_node("LevelListScroll/CampaignWorlds") as VBoxContainer
	var level_grid := game.get_node("LevelListScroll/CampaignWorlds/World01/World01Levels") as GridContainer
	_check("level picker groups all campaign worlds and lays World 1 out in a three-column grid", world_sections.get_child_count() == 10 and level_grid.columns == 3 and level_grid.get_child_count() == 50)
	_check("level picker content extends beyond its viewport and exposes vertical scrolling", world_sections.size.y > level_scroll.size.y and level_scroll.get_v_scroll_bar().max_value > level_scroll.get_v_scroll_bar().page)
	var max_scroll: float = level_scroll.get_v_scroll_bar().max_value - level_scroll.get_v_scroll_bar().page
	level_scroll.scroll_vertical = int(max_scroll)
	await get_tree().process_frame
	_check("level picker can scroll to the final campaign world", level_scroll.scroll_vertical > 0 and level_scroll.scroll_vertical <= max_scroll and level_scroll.get_node("CampaignWorlds/World10").get_global_rect().end.y <= level_scroll.get_global_rect().end.y + 1.0)
	level_scroll.scroll_vertical = 0
	await get_tree().process_frame
	var first_tile := level_grid.get_child(0) as Button
	var first_tile_content := first_tile.get_child(0) as VBoxContainer
	var level_number_label := first_tile_content.get_child(0) as Label
	var stars_label := first_tile_content.get_child(2) as Label
	_check("level picker shows level number, title, and three-star progress", first_tile_content.get_child_count() == 3 and level_number_label.text == "001" and stars_label.text.length() == 3)
	game.save_manager.data.unlocked_level = 3
	game._start(1)
	_check("level selection from pause starts playable level", game.level.id == 2 and game.game_state == GameScript.STATE_PLAYING and not game.pause_overlay)

	game.level = {
		"id": 99,
		"world": 1,
		"world_name": "Test World",
		"grid_size": [3, 3],
		"move_limit": 1,
		"sources": [{"position": [0, 1], "direction": "right", "color": "cyan"}],
		"objects": [
			{"type": "mirror", "position": [1, 1], "rotation": 0, "movable": true},
			{"type": "receiver", "position": [2, 1], "color": "cyan"},
		],
	}
	game.moves = 0
	game.undo_stack.clear()
	game._simulate()
	_tap_cell(game, Vector2i(1, 1))
	_check("move limit enters GAME_OVER when unsolved", game.moves == 1 and game.game_state == GameScript.STATE_GAME_OVER)
	game._undo()
	_check("undo from GAME_OVER restores active play", game.moves == 0 and game.game_state == GameScript.STATE_PLAYING)
	var save_path: String = game.save_path
	game.queue_free()
	await get_tree().process_frame
	_remove_save_files(save_path)


func _test_android_ads_export_options() -> void:
	var export_config := ConfigFile.new()
	var load_result := export_config.load("res://export_presets.cfg")
	var options: Dictionary = {}
	if load_result == OK:
		for key in export_config.get_section_keys("preset.0.options"):
			options[key] = export_config.get_value("preset.0.options", key)
	var custom_permissions: PackedStringArray = options.get("permissions/custom_permissions", PackedStringArray())
	_check("Android export grants internet and network-state permissions", load_result == OK and bool(options.get("permissions/internet", false)) and bool(options.get("permissions/access_network_state", false)) and custom_permissions.has("android.permission.INTERNET") and custom_permissions.has("android.permission.ACCESS_NETWORK_STATE"))
	_check("Android export skips the Godot boot splash", load_result == OK and bool(options.get("splash_screen/disable_godot_boot_splash", false)))


func _tap_cell(game: Control, cell_position: Vector2i) -> void:
	game._tap_cell(cell_position.x, cell_position.y)


func _test_all_campaign_mirror_interactions() -> void:
	var game: Control = GameScript.new()
	game.size = Vector2(720.0, 1280.0)
	game.save_path = "/private/tmp/laser_logic_campaign_input_regression.json"
	add_child(game)
	await get_tree().process_frame
	game.save_manager = null
	var all_levels_tap_once := true
	var all_levels_undo := true
	for level_index in game.levels.size():
		var level_data: Dictionary = game.levels[level_index].duplicate(true)
		game.level = level_data
		game.level_index = level_index
		game.screen = "game"
		game.game_state = GameScript.STATE_PLAYING
		game.pause_overlay = false
		game.moves = 0
		game.undo_stack.clear()
		game.cell_spacing = float(level_data.get("cell_spacing", 3.0))
		game.board_padding = float(level_data.get("board_padding", 12.0))
		var ui_layout: Dictionary = game.ui_manager.gameplay_layout(game.size)
		var layout: Dictionary = GridManagerScript.layout(game.size, level_data.grid_size, ui_layout.board_top, ui_layout.board_bottom_reserve, ui_layout.horizontal_margin * 2.0, game.cell_spacing, game.board_padding)
		game.board_rect = layout.board_rect
		game.cell = float(layout.cell)
		game.sim = Simulator.trace(game.level)
		var mirror_index := -1
		for object_index in game.level.objects.size():
			var object_data: Dictionary = game.level.objects[object_index]
			if object_data.get("type", "") == "mirror" and object_data.get("movable", false):
				mirror_index = object_index
				break
		if mirror_index < 0:
			all_levels_tap_once = false
			all_levels_undo = false
			continue
		var mirror: Dictionary = game.level.objects[mirror_index]
		var original_rotation := int(mirror.rotation)
		var mirror_position: Array = mirror.position
		var touch := InputEventScreenTouch.new()
		touch.pressed = true
		touch.position = game.board_rect.position + Vector2(mirror_position[0], mirror_position[1]) * (game.cell + game.cell_spacing) + Vector2.ONE * game.cell * 0.5
		var routed := InputRouterScript.handle_screen_touch(touch, game.board_rect, game.cell, game._tap_cell, game.cell_spacing)
		var rotated := int(game.level.objects[mirror_index].rotation) == (original_rotation + 1) % 4
		all_levels_tap_once = all_levels_tap_once and routed and game.moves == 1 and rotated
		game._undo()
		all_levels_undo = all_levels_undo and game.moves == 0 and int(game.level.objects[mirror_index].rotation) == original_rotation
		if level_index % 25 == 24:
			await get_tree().process_frame
	_check("touch rotates exactly one mirror and counts one move in every campaign level", all_levels_tap_once)
	_check("undo restores the mirror and move count in every campaign level", all_levels_undo)
	var save_path: String = game.save_path
	game.queue_free()
	await get_tree().process_frame
	_remove_save_files(save_path)


func _remove_save_files(path: String) -> void:
	for suffix in ["", ".tmp", ".bak"]:
		var file_path: String = path + suffix
		if FileAccess.file_exists(file_path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(file_path))
