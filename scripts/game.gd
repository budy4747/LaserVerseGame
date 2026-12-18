extends Control

const Simulator = preload("res://scripts/laser_simulator.gd")
const LevelManagerScript = preload("res://scripts/managers/level_manager.gd")
const UIManagerScript = preload("res://scripts/managers/ui_manager.gd")
const GridManager = preload("res://scripts/managers/dynamic_grid_manager.gd")
const InputRouter = preload("res://scripts/managers/input_router.gd")
const ScoringManager = preload("res://scripts/managers/scoring_manager.gd")
const SaveManagerScript = preload("res://scripts/managers/save_manager.gd")
const HintManagerScript = preload("res://scripts/managers/hint_manager.gd")
const TipManagerScript = preload("res://scripts/managers/tip_manager.gd")
const RewardManagerScript = preload("res://scripts/managers/reward_manager.gd")
const DifficultyManagerScript = preload("res://scripts/managers/difficulty_manager.gd")
const AudioManagerScript = preload("res://scripts/managers/audio_manager.gd")
const AdManagerScript = preload("res://scripts/managers/ad_manager.gd")
const LevelCompleteDialogScene = preload("res://UI/LevelCompleteDialog.tscn")
const RewardedHintDialogScene = preload("res://UI/RewardedAdDialog.tscn")
const MENU_LOGO: Texture2D = preload("res://assets/icons/laserverse_icon.png")
const BG := Color("10172a")
const CYAN := Color("00d9ff")
const MAX_HINT_STATES := 4096
const STATE_MENU := 0
const STATE_LEVEL_SELECT := 1
const STATE_TUTORIAL := 2
const STATE_PLAYING := 3
const STATE_PAUSED := 4
const STATE_LEVEL_COMPLETED := 5
const STATE_GAME_OVER := 6
var premium_icon_cache: Dictionary = {}

var levels: Array = []
var level_index := 0
var level: Dictionary = {}
var sim: Dictionary = {}
var moves := 0
var undo_stack: Array = []
var screen := "menu"
var board_rect := Rect2()
var cell := 0.0
var cell_spacing := 3.0
var board_padding := 12.0
var progression_metadata: Dictionary = {}
var message := ""
var hint_focus := Vector2i(-1, -1)
var hint_instruction := ""
var hint_pulse := 0.0
var hint_manager = HintManagerScript.new()
var tip_manager = TipManagerScript.new()
var reward_manager = RewardManagerScript.new()
var hint_request_pending := false
var hint_reward_pending := false
var hint_reward_granted := false
var _reward_session_token := 0
var _rewarded_user_loading := false
var _hint_loading_tween: Tween
var rewarded_hint_dialog: Control
var _tip_banner: Control
var _settings_dialog: Control
var _advancing_after_completion := false
var _ad_paused_game := false
var _pre_ad_game_state := STATE_PLAYING
var pause_overlay := false
var game_state := STATE_MENU
var level_manager
var ui_manager
var level_load_errors: Array[String] = []
var save_manager
var audio_manager
var ad_manager
var save_load_status := ""
var save_path := "user://laser_logic_save.json"
var level_started_at_msec := 0
var level_hints_used := 0
var level_restarts := 0
var bonus_replay_offer := false
var bonus_continue_used := false
var rewarded_continue_pending := false
var completion_dialog: Control
var completion_dialog_pending := false
var completion_dialog_delay_seconds := 0.3
var completion_dialog_request_id := 0
var last_completion_result: Dictionary = {}

func _ready() -> void:
	anchors_preset = Control.PRESET_FULL_RECT
	level_manager = LevelManagerScript.new()
	ui_manager = UIManagerScript.new()
	ui_manager.setup(self)
	_update_safe_area()
	save_manager = SaveManagerScript.new()
	var save_result: Dictionary = save_manager.load_save(save_path)
	save_load_status = save_result.message
	if reward_manager.claim_daily_reward(save_manager, save_path) > 0:
		pass
	audio_manager = AudioManagerScript.new()
	audio_manager.sound_enabled = bool(save_manager.data.get("settings", {}).get("sound_enabled", true))
	add_child(audio_manager)
	ad_manager = AdManagerScript.new()
	ad_manager.restore_interstitial_state(save_manager.data, save_manager, save_path)
	ad_manager.rewarded_ad_ready_changed.connect(_on_rewarded_ad_ready_changed)
	ad_manager.rewarded_ad_state_changed.connect(_on_rewarded_ad_state_changed)
	ad_manager.rewarded_ad_finished.connect(_on_rewarded_ad_finished)
	ad_manager.ad_fullscreen_started.connect(_on_ad_fullscreen_started)
	ad_manager.ad_fullscreen_ended.connect(_on_ad_fullscreen_ended)
	ad_manager.privacy_options_changed.connect(_on_privacy_options_changed)
	ad_manager.banner_visibility_changed.connect(_on_banner_visibility_changed)
	add_child(ad_manager)
	_load_levels()
	show_menu()


func _process(delta: float) -> void:
	if screen == "game" and game_state == STATE_PLAYING and not pause_overlay and not _ad_paused_game:
		if hint_focus != Vector2i(-1, -1):
			hint_pulse += delta * 4.2
			queue_redraw()
		var assist: Dictionary = tip_manager.evaluate_assistance(delta, save_manager)
		if bool(assist.get("offer", false)):
			_show_tip_banner(str(assist.get("title", "Need a Hint?")), str(assist.get("body", "")), true)

func _load_levels() -> void:
	var result: Dictionary = level_manager.load_all_levels()
	levels = result.levels
	level_load_errors = result.errors

func _clear() -> void:
	completion_dialog_request_id += 1
	completion_dialog_pending = false
	for child in get_children():
		if child != audio_manager and child != ad_manager:
			# Detach immediately so same-named controls added by the next screen
			# keep their expected node names instead of being auto-renamed.
			remove_child(child)
			child.queue_free()
	completion_dialog = null
	if rewarded_hint_dialog != null and is_instance_valid(rewarded_hint_dialog):
		rewarded_hint_dialog.queue_free()
	rewarded_hint_dialog = null
	if _tip_banner != null and is_instance_valid(_tip_banner):
		_tip_banner.queue_free()
	_tip_banner = null
	if _settings_dialog != null and is_instance_valid(_settings_dialog):
		_settings_dialog.queue_free()
	_settings_dialog = null
	_clear_hint_visual()

func show_menu() -> void:
	pause_overlay = false
	_advancing_after_completion = false
	game_state = STATE_MENU
	screen = "menu"
	_clear()
	if ad_manager != null:
		ad_manager.set_banner_screen_allowed(true)
		ui_manager.banner_reserved_height = ad_manager.reserved_banner_height()
	ui_manager.add_button("PLAY", size.y * 0.50, start_level)
	ui_manager.add_button("LEVELS", size.y * 0.59, show_levels)
	ui_manager.add_button("HOW TO PLAY", size.y * 0.68, show_tutorial)
	ui_manager.add_button("SETTINGS", size.y * 0.77, _show_settings_dialog)
	var privacy_button: Button = ui_manager.add_button("PRIVACY OPTIONS", size.y * 0.86, _show_privacy_options)
	privacy_button.name = "PrivacyOptionsButton"
	privacy_button.visible = ad_manager != null and ad_manager.privacy_options_required
	ui_manager.relayout_non_game_controls()
	queue_redraw()

func show_levels() -> void:
	pause_overlay = false
	_advancing_after_completion = false
	game_state = STATE_LEVEL_SELECT
	screen = "levels"
	_clear()
	if ad_manager != null:
		ad_manager.set_banner_screen_allowed(true)
		ui_manager.banner_reserved_height = ad_manager.reserved_banner_height()
	var bottom_reserve: float = ui_manager.safe_insets.w + ui_manager.banner_reserved_height
	var scroll := ScrollContainer.new()
	scroll.name = "LevelListScroll"
	scroll.position = Vector2(28.0 + ui_manager.safe_insets.x, size.y * 0.152 + ui_manager.safe_insets.y)
	scroll.size = Vector2(size.x - 56.0 - ui_manager.safe_insets.x - ui_manager.safe_insets.z, maxf(120.0, size.y * 0.82 - ui_manager.safe_insets.y - bottom_reserve))
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	scroll.follow_focus = false
	scroll.scroll_deadzone = maxi(8, int(size.x * 0.025))
	scroll.mouse_filter = Control.MOUSE_FILTER_STOP
	scroll.set_meta("responsive_scroll", true)
	var campaign_list := VBoxContainer.new()
	campaign_list.name = "CampaignWorlds"
	campaign_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	campaign_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	campaign_list.add_theme_constant_override("separation", 18)
	var stars_by_level: Dictionary = save_manager.data.get("stars_by_level", {})
	for world_id in range(1, DifficultyManagerScript.WORLD_NAMES.size() + 1):
		var world_levels: Array[Dictionary] = []
		for level_data in levels:
			if int(level_data.get("world", 1)) == world_id:
				world_levels.append(level_data)
		if world_levels.is_empty():
			continue
		var world_section := VBoxContainer.new()
		world_section.name = "World%02d" % world_id
		world_section.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		world_section.add_theme_constant_override("separation", 8)
		var world_heading := Label.new()
		world_heading.text = "WORLD %02d  •  %s" % [world_id, str(world_levels[0].get("world_name", "WORLD %02d" % world_id)).to_upper()]
		world_heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		world_heading.add_theme_font_size_override("font_size", 22)
		world_heading.add_theme_color_override("font_color", CYAN)
		world_section.add_child(world_heading)
		var level_grid := GridContainer.new()
		level_grid.name = "World%02dLevels" % world_id
		level_grid.columns = 3 if size.x >= 540.0 else 2
		level_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		level_grid.add_theme_constant_override("h_separation", 12)
		level_grid.add_theme_constant_override("v_separation", 12)
		for level_data in world_levels:
			var level_id: int = int(level_data.id)
			var level_index_for_button: int = levels.find(level_data)
			var earned_stars := clampi(int(stars_by_level.get(str(level_id), 0)), 0, 3)
			var star_text := "★".repeat(earned_stars) + "☆".repeat(3 - earned_stars)
			var button: Button = ui_manager.create_menu_button("", func(): _start(level_index_for_button))
			button.custom_minimum_size = Vector2(0, 124)
			button.add_theme_color_override("font_disabled_color", Color("526783"))
			var tile_content := VBoxContainer.new()
			tile_content.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			tile_content.add_theme_constant_override("separation", 2)
			tile_content.alignment = BoxContainer.ALIGNMENT_CENTER
			tile_content.mouse_filter = Control.MOUSE_FILTER_IGNORE
			for line in ["%03d" % level_id, str(level_data.name).to_upper(), star_text]:
				var label := Label.new()
				label.text = line
				label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
				label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
				label.clip_text = true
				label.mouse_filter = Control.MOUSE_FILTER_IGNORE
				label.add_theme_font_size_override("font_size", 17 if line == str(level_data.name).to_upper() else 20)
				label.add_theme_color_override("font_color", Color("83a6cc") if line == star_text else Color.WHITE)
				tile_content.add_child(label)
			button.add_child(tile_content)
			button.disabled = not save_manager.is_level_unlocked(level_id)
			level_grid.add_child(button)
		world_section.add_child(level_grid)
		campaign_list.add_child(world_section)
	scroll.add_child(campaign_list)
	add_child(scroll)
	var back_button: Button = ui_manager.add_button("BACK", 12.0, show_menu, 180)
	back_button.z_index = 10
	queue_redraw()

func show_tutorial() -> void:
	pause_overlay = false
	game_state = STATE_TUTORIAL
	screen = "tutorial"
	if ad_manager != null:
		ad_manager.set_banner_screen_allowed(false)
		ui_manager.banner_reserved_height = 0.0
	_clear()
	ui_manager.add_button("BACK", 56, show_menu, 180)
	queue_redraw()

func start_level() -> void:
	if save_manager == null:
		_start(0)
		return
	var next_index: int = save_manager.next_uncompleted_level_index(levels)
	_start(maxi(0, next_index))

func _start(index: int) -> void:
	# A level can be started from the pause overlay. Always leave the paused
	# state before rebuilding gameplay UI so board input is enabled again.
	pause_overlay = false
	_advancing_after_completion = false
	if ad_manager != null:
		ad_manager.set_banner_screen_allowed(false)
		ui_manager.banner_reserved_height = 0.0
	if levels.is_empty():
		screen = "menu"
		game_state = STATE_MENU
		message = "No levels are available."
		queue_redraw()
		return
	var previous_level_id := int(level.get("id", -1))
	var started_from_menu: bool = screen in ["menu", "levels"]
	var next_index := clampi(index, 0, levels.size() - 1)
	var same_level_restart := screen == "game" and previous_level_id == int(levels[next_index].id)
	if same_level_restart:
		level_restarts += 1
	else:
		level_restarts = 0
		level_started_at_msec = Time.get_ticks_msec()
		bonus_replay_offer = false
	bonus_continue_used = false
	rewarded_continue_pending = false
	level_index = next_index
	if not save_manager.is_level_unlocked(int(levels[level_index].id)):
		show_levels()
		return
	level = levels[level_index].duplicate(true)
	level_hints_used = save_manager.hint_usage_for_level(int(level.id))
	if started_from_menu and audio_manager != null:
		audio_manager.play_game_start()
	progression_metadata = level_manager.metadata_for_level(int(level.id), level)
	for metadata_key in progression_metadata:
		level[metadata_key] = progression_metadata[metadata_key]
	cell_spacing = float(level.get("cell_spacing", 3.0))
	board_padding = float(level.get("board_padding", 12.0))
	moves = 0
	undo_stack.clear()
	message = ""
	_clear_hint_visual()
	hint_manager.clear_session_state()
	hint_request_pending = false
	tip_manager.begin_level(int(level.id), same_level_restart, level_restarts)
	screen = "game"
	game_state = STATE_PLAYING
	_simulate()
	_clear()
	var gameplay_layout: Dictionary = ui_manager.gameplay_layout(size)
	ui_manager.add_game_back_button(show_levels, gameplay_layout)
	ui_manager.add_top_button("Ⅱ", _toggle_pause, gameplay_layout)
	ui_manager.add_footer_button("↶\nUndo", 0, _undo, gameplay_layout)
	ui_manager.add_footer_button("⟳\nRestart", 1, func(): _start(level_index), gameplay_layout)
	ui_manager.add_footer_button("✦\nHint", 2, _hint, gameplay_layout)
	_update_game_over_footer_action()
	_update_hint_button_ui()
	_apply_gameplay_button_ui()
	if not same_level_restart and game_state == STATE_PLAYING:
		var tip_info: Dictionary = tip_manager.check_mechanic_tip(level, save_manager, save_path)
		if bool(tip_info.get("show", false)):
			_show_tip_banner(str(tip_info.get("title", "Tip")), str(tip_info.get("body", "")), false)
	queue_redraw()
	if game_state == STATE_LEVEL_COMPLETED:
		_show_completion_dialog()

func _simulate() -> void:
	sim = Simulator.trace(level)
	if sim.won:
		_clear_hint_visual()
		message = ""
		if game_state != STATE_LEVEL_COMPLETED and audio_manager != null:
			audio_manager.play_level_complete()
		if game_state != STATE_LEVEL_COMPLETED and save_manager != null:
			var stars := ScoringManager.stars_for_result(true, moves, level.get("stars", {}))
			var elapsed_seconds := maxf(0.0, float(Time.get_ticks_msec() - level_started_at_msec) / 1000.0)
			save_manager.record_level_performance({
				"level_id": int(level.id),
				"optimal_moves": int(level.get("optimal_moves", level.get("stars", {}).get("three", 1))),
				"moves": moves,
				"hints": level_hints_used,
				"restarts": level_restarts,
				"seconds": elapsed_seconds,
			})
			var adaptive_history: Array = save_manager.recent_performance()
			var adaptive_result: Dictionary = DifficultyManagerScript.evaluate_player_performance(adaptive_history)
			bonus_replay_offer = bool(adaptive_result.bonus_ready) and bool(save_manager.data.get("settings", {}).get("adaptive_assistance", true))
			var next_id := int(level.id)
			if level_index + 1 < levels.size():
				next_id = int(levels[level_index + 1].id)
			var completion_record: Dictionary = save_manager.record_completion(int(level.id), int(level.get("world", 1)), stars, moves, next_id)
			if ad_manager != null:
				ad_manager.note_level_completed(int(level.id), bool(completion_record.get("newly_completed", false)), save_manager, save_path)
			var achievement := ""
			if bool(completion_record.get("newly_completed", false)):
				if save_manager.completed_level_count() == 1 and save_manager.unlock_achievement("first_light"):
					achievement = "FIRST LIGHT"
				else:
					var world_level_count := 0
					var world_complete := true
					for campaign_level in levels:
						if int(campaign_level.get("world", 1)) == int(level.get("world", 1)):
							world_level_count += 1
							if not bool(save_manager.data.get("completed_levels", {}).get(str(campaign_level.id), false)):
								world_complete = false
					if world_level_count > 0 and world_complete and save_manager.unlock_achievement("world_%d_complete" % int(level.get("world", 1))):
						achievement = "WORLD %d COMPLETE" % int(level.get("world", 1))
			save_manager.save(save_path)
			var completed_count: int = save_manager.completed_level_count()
			var total_levels := levels.size()
			var campaign_complete := level_index >= levels.size() - 1
			var next_unlocked_id := int(levels[level_index + 1].id) if not campaign_complete else 0
			var best_moves := int(save_manager.data.get("best_moves", {}).get(str(level.id), moves))
			var earned_before := int(save_manager.data.get("stars_by_level", {}).get(str(level.id), stars))
			var achievement_records: Dictionary = save_manager.data.get("achievements", {})
			last_completion_result = {
				"level_id": int(level.id),
				"world_id": int(level.get("world", 1)),
				"world_name": str(level.get("world_name", "")),
				"stars": stars,
				"moves": moves,
				"best_moves": best_moves,
				"new_record": bool(completion_record.get("new_best", false)),
				"total_stars": int(save_manager.data.get("total_stars", 0)),
				"achievement_count": achievement_records.size(),
				"completed_count": completed_count,
				"total_levels": total_levels,
				"has_next": not campaign_complete,
				"next_level_id": next_unlocked_id,
				"campaign_complete": campaign_complete,
				"achievement": achievement,
				"world_hint_reward": int(completion_record.get("world_hint_reward", 0)),
				"replay_message": "Replay to improve your star rating" if stars < 3 and earned_before < 3 and bonus_replay_offer else "",
				"reduced_motion": bool(save_manager.data.get("settings", {}).get("reduced_motion", false)),
				"safe_insets": ui_manager.safe_insets,
			}
		game_state = STATE_LEVEL_COMPLETED
	elif int(level.get("move_limit", 0)) > 0 and moves >= int(level.move_limit):
		message = "OUT OF MOVES — RESTART OR UNDO"
		game_state = STATE_GAME_OVER
		_update_game_over_footer_action()
	else:
		if completion_dialog != null and is_instance_valid(completion_dialog):
			completion_dialog.queue_free()
			completion_dialog = null
		message = ""
		game_state = STATE_PLAYING

func _input(event: InputEvent) -> void:
	if screen != "game" or game_state != STATE_PLAYING or pause_overlay or _ad_paused_game:
		return
	# Route board taps at the viewport level. GUI hit testing can vary between
	# editor and exported Android builds, while make_input_local keeps touch
	# coordinates aligned with the board after canvas stretching.
	var local_event := make_input_local(event)
	var point: Vector2
	if local_event is InputEventScreenTouch:
		if not local_event.pressed:
			return
		point = local_event.position
	elif local_event is InputEventMouseButton:
		# Android synthesizes a mouse event for every touch by default. Since the
		# native screen-touch event is handled above, consuming the synthesized
		# mouse event here would rotate a mirror and spend a move a second time.
		if not InputRouter.mouse_input_allowed(OS.get_name()):
			return
		if local_event.button_index != MOUSE_BUTTON_LEFT or not local_event.pressed:
			return
		point = local_event.position
	else:
		return
	if not board_rect.has_point(point):
		return
	if InputRouter.handle_screen_touch(local_event, board_rect, cell, _tap_cell, cell_spacing):
		get_viewport().set_input_as_handled()


func _tap_cell(col: int, row: int) -> bool:
	if screen != "game" or game_state != STATE_PLAYING or pause_overlay or _ad_paused_game:
		return false
	for i in range(level.objects.size()):
		var obj: Dictionary = level.objects[i]
		if obj.type == "mirror" and obj.movable and int(obj.position[0]) == col and int(obj.position[1]) == row:
			if audio_manager != null:
				audio_manager.play_mirror_move()
			undo_stack.append(level.duplicate(true))
			obj.rotation = (int(obj.rotation) + 1) % 4
			level.objects[i] = obj
			moves += 1
			tip_manager.record_progress()
			_dismiss_tip_banner()
			_clear_hint_visual()
			_simulate()
			_update_game_over_footer_action()
			_update_hint_button_ui()
			if game_state == STATE_LEVEL_COMPLETED:
				_show_completion_dialog()
			queue_redraw()
			return true
	if audio_manager != null:
		audio_manager.play_blocked_tap()
	return false

func _toggle_pause() -> void:
	if game_state == STATE_PLAYING:
		pause_overlay = true
		game_state = STATE_PAUSED
		tip_manager.set_paused(true)
	elif game_state == STATE_PAUSED:
		_resume_game()
		return
	else:
		return
	if pause_overlay:
		var shade := ColorRect.new()
		shade.name = "PauseShade"
		shade.color = Color(0.01, 0.03, 0.10, 0.78)
		shade.size = size
		shade.mouse_filter = Control.MOUSE_FILTER_STOP
		add_child(shade)
		move_child(shade, get_child_count() - 4)
		var actions: Array = [["RESUME", _resume_game], ["RESTART", func(): _start(level_index)], ["SETTINGS", _show_settings_dialog], ["LEVELS", show_levels]]
		for i in range(actions.size()):
			ui_manager.add_button(actions[i][0], size.y * (0.36 + i * 0.10), actions[i][1])
			get_child(get_child_count() - 1).set_meta("pause_ui", true)
	else:
		for child in get_children():
			if child.name == "PauseShade" or child.has_meta("pause_ui"):
				child.queue_free()
	queue_redraw()

func _resume_game() -> void:
	pause_overlay = false
	game_state = STATE_PLAYING
	tip_manager.set_paused(false)
	for child in get_children():
		if child.name == "PauseShade" or child.has_meta("pause_ui"):
			child.queue_free()
	queue_redraw()


func _show_completion_dialog() -> void:
	if completion_dialog_pending or (completion_dialog != null and is_instance_valid(completion_dialog)):
		return
	if last_completion_result.is_empty() or game_state != STATE_LEVEL_COMPLETED:
		return
	completion_dialog_pending = true
	var request_id := completion_dialog_request_id
	var completed_level_id := int(last_completion_result.get("level_id", -1))
	_set_gameplay_buttons_disabled(true)
	await get_tree().create_timer(maxf(0.0, completion_dialog_delay_seconds)).timeout
	if request_id != completion_dialog_request_id:
		return
	completion_dialog_pending = false
	if game_state != STATE_LEVEL_COMPLETED or screen != "game" or int(level.get("id", -2)) != completed_level_id:
		return
	completion_dialog = LevelCompleteDialogScene.instantiate() as Control
	completion_dialog.call("configure", last_completion_result)
	completion_dialog.connect("next_pressed", _advance_after_completion)
	completion_dialog.connect("replay_pressed", _replay_completed_level)
	completion_dialog.connect("home_pressed", show_menu)
	add_child(completion_dialog)
	if save_manager != null and bool(save_manager.data.get("settings", {}).get("haptics_enabled", true)) and OS.has_feature("mobile"):
		Input.vibrate_handheld(35)


func _set_gameplay_buttons_disabled(disabled: bool) -> void:
	for node in get_children():
		if node is Button and node.name in ["BackButton", "PauseButton", "Undo", "Restart", "Hint"]:
			node.disabled = disabled


func _premium_style(
	bg: Color,
	border: Color,
	radius: int,
	depth: int
) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = bg
	style.border_color = border
	style.set_corner_radius_all(radius)
	style.set_border_width_all(1)
	style.border_width_bottom = 3
	style.shadow_color = Color(0.0, 0.0, 0.0, 0.35)
	style.shadow_size = depth
	style.shadow_offset = Vector2(0, 3)
	style.anti_aliasing = true
	style.anti_aliasing_size = 1.0
	style.corner_detail = 16
	style.content_margin_left = 10
	style.content_margin_right = 10
	style.content_margin_top = 8
	style.content_margin_bottom = 8
	return style


func _create_premium_icon(icon_name: String, color: Color) -> Texture2D:
	var key := icon_name + color.to_html()
	if premium_icon_cache.has(key):
		return premium_icon_cache[key] as Texture2D
	var path := ""
	match icon_name:
		"BackButton":
			path = "<path d=\"M15 5L8 12L15 19\"/>"
		"PauseButton":
			path = "<path d=\"M9 5V19M15 5V19\"/>"
		"Undo":
			path = "<path d=\"M9 5L4 10L9 15M4 10H14A6 6 0 0 1 14 22\"/>"
		"Restart":
			path = "<path d=\"M3 12A9 9 0 1 0 6 5M3 4V12H11\"/>"
		"Hint":
			path = "<path d=\"M9 18H15M10 22H14M8 14A6 6 0 1 1 16 14L15 17H9Z\"/>"
		"Video":
			path = "<circle cx=\"12\" cy=\"12\" r=\"9\"/><path d=\"M10 8L16 12L10 16Z\"/>"
		"Spinner":
			path = "<path d=\"M12 3A9 9 0 0 1 21 12\"/>"
		"Retry":
			path = "<polyline points=\"23 4 23 10 17 10\"/><path d=\"M20.49 15A9 9 0 1 1 18.37 5.64L23 10\"/>"
	var svg := """
	<svg xmlns="http://www.w3.org/2000/svg" width="96" height="96" viewBox="0 0 24 24" fill="none" stroke="#%s" stroke-width="2" stroke-linecap="round" stroke-linejoin="round">%s</svg>
	""" % [color.to_html(false), path]
	var image := Image.new()
	if image.load_svg_from_string(svg) != OK:
		return null
	var texture := ImageTexture.create_from_image(image)
	premium_icon_cache[key] = texture
	return texture


func _apply_gameplay_button_ui() -> void:
	for node in get_children():
		if node is Button and node.name in ["BackButton", "PauseButton", "Undo", "Restart", "Hint"]:
			_style_premium_button(node)


func _style_premium_button(button: Button) -> void:
	var is_hint := button.name == "Hint"
	var is_top := button.name in ["BackButton", "PauseButton"]
	var bg := Color("182643")
	var border := Color("354d74")
	var foreground := Color("e1edff")
	if is_hint:
		bg = Color("453375")
		border = Color("8060bc")
		foreground = Color("ffe2a0")
	button.flat = false
	button.add_theme_stylebox_override("normal", _premium_style(bg, border, 18, 5))
	button.add_theme_stylebox_override("hover", _premium_style(bg.lightened(0.10), border.lightened(0.15), 18, 5))
	button.add_theme_stylebox_override("pressed", _premium_style(bg.darkened(0.20), border, 18, 1))
	button.add_theme_stylebox_override("disabled", _premium_style(Color("111b30"), Color("25334b"), 18, 0))
	var focus := StyleBoxFlat.new()
	focus.draw_center = false
	focus.border_color = Color("72cfff")
	focus.set_border_width_all(2)
	focus.set_corner_radius_all(18)
	button.add_theme_stylebox_override("focus", focus)
	button.add_theme_color_override("font_color", foreground)
	button.add_theme_color_override("font_disabled_color", Color("64748b"))
	button.text = ""
	if is_top:
		button.icon = _create_premium_icon(str(button.name), foreground)
		button.expand_icon = true
		button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		button.add_theme_constant_override("icon_max_width", 28)
		return
	# The original labels remain in the tree for hint and rewarded-ad updates.
	if button.get_child_count() >= 2:
		var icon_label := button.get_child(0) as Label
		var caption := button.get_child(1) as Label
		if icon_label != null and caption != null:
			icon_label.self_modulate.a = 0.0
			caption.add_theme_font_size_override("font_size", 18)
			caption.add_theme_color_override("font_color", foreground)
			caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
			var image := TextureRect.new()
			image.name = "PremiumVectorIcon"
			image.texture = _create_premium_icon(str(button.name), foreground)
			image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			image.mouse_filter = Control.MOUSE_FILTER_IGNORE
			icon_label.add_child(image)
			image.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			if is_hint:
				var count_label := Label.new()
				count_label.name = "HintCountLabel"
				count_label.position = Vector2(4, button.size.y * 0.72)
				count_label.size = Vector2(button.size.x - 8, button.size.y * 0.24)
				count_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
				count_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
				count_label.add_theme_font_size_override("font_size", 11)
				count_label.add_theme_color_override("font_color", Color("a8b5ca"))
				count_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
				button.add_child(count_label)
				icon_label.draw.connect(func():
					var icon_name := "Hint"
					var icon_color := Color("ffe2a0")
					if icon_label.text == "▶":
						icon_name = "Video"
						icon_color = Color("d8b4fe")
					elif icon_label.text == "⟳":
						icon_name = "Spinner"
						icon_color = Color("94a3b8")
					elif icon_label.text == "↻":
						icon_name = "Retry"
						icon_color = Color("94a3b8")
					image.texture = _create_premium_icon(icon_name, icon_color)
				)


func _replay_completed_level() -> void:
	if game_state != STATE_LEVEL_COMPLETED:
		return
	_start(level_index)


func _advance_after_completion() -> void:
	if game_state != STATE_LEVEL_COMPLETED or _advancing_after_completion:
		return
	_advancing_after_completion = true
	var completed_level_id := int(level.get("id", 1))
	if ad_manager != null and ad_manager.should_offer_interstitial(completed_level_id):
		if ad_manager.show_interstitial(_continue_after_interstitial, completed_level_id):
			return
	_continue_after_interstitial()


func _continue_after_interstitial() -> void:
	if game_state != STATE_LEVEL_COMPLETED:
		return
	if level_index + 1 >= levels.size():
		show_levels()
		return
	var next_index := level_index + 1
	var next_level_id := int(levels[next_index].id)
	if not save_manager.is_level_unlocked(next_level_id):
		show_levels()
		return
	_start(next_index)


func _undo() -> void:
	if game_state not in [STATE_PLAYING, STATE_LEVEL_COMPLETED, STATE_GAME_OVER]: return
	_clear_hint_visual()
	if undo_stack.is_empty():
		return
	level = undo_stack.pop_back()
	moves = maxi(0, moves - 1)
	tip_manager.record_progress()
	_dismiss_tip_banner()
	message = ""
	_simulate()
	_update_game_over_footer_action()
	_update_hint_button_ui()
	queue_redraw()

func _hint() -> void:
	if game_state != STATE_PLAYING or hint_request_pending:
		return
	var level_id := int(level.get("id", 1))
	var state_key_before: String = hint_manager.solver.state_key(level)
	if hint_manager.last_delivered_state_key == state_key_before or (save_manager != null and save_manager.last_hint_state_for_level(level_id) == state_key_before):
		return
	if save_manager != null and save_manager.hint_usage_for_level(level_id) >= save_manager.hint_limit_for_level(level_id):
		_update_hint_button_ui()
		message = "Hint limit reached for this level."
		queue_redraw()
		return
	if save_manager == null or save_manager.hint_inventory() <= 0:
		_show_rewarded_hint_dialog()
		return
	var moves_left := maxi(0, int(level.get("move_limit", 0)) - moves)
	var board_snapshot: Dictionary = level.duplicate(true)
	var action: Dictionary = hint_manager.request_hint(board_snapshot, moves_left)
	if not bool(action.get("ok", false)):
		message = _hint_failure_message(str(action.get("reason", "no_solution")))
		queue_redraw()
		return

	hint_request_pending = true
	var requested_state_key := str(action.get("state_key", ""))
	var target_position: Array = action.get("position", []).duplicate(true)
	var target_cell := Vector2i(int(target_position[0]), int(target_position[1]))
	hint_focus = target_cell
	hint_instruction = str(action.get("instruction", "Rotate the highlighted mirror clockwise."))
	hint_pulse = 0.0
	message = hint_instruction
	queue_redraw()
	await get_tree().process_frame
	if game_state != STATE_PLAYING or hint_manager.solver.state_key(level) != requested_state_key or hint_focus != target_cell:
		hint_request_pending = false
		return
	if not bool(action.get("repeat_state", false)):
		if save_manager.hint_usage_for_level(level_id) >= save_manager.hint_limit_for_level(level_id) or not save_manager.consume_hint(level_id, requested_state_key):
			hint_request_pending = false
			_clear_hint_visual()
			if save_manager.hint_usage_for_level(level_id) >= save_manager.hint_limit_for_level(level_id):
				_update_hint_button_ui()
			else:
				_show_rewarded_hint_dialog()
			return
		level_hints_used = save_manager.hint_usage_for_level(level_id)
		save_manager.save(save_path)
	hint_manager.mark_delivered(requested_state_key)
	hint_request_pending = false
	_update_hint_button_ui()
	queue_redraw()


func _hint_failure_message(reason: String) -> String:
	match reason:
		"already_solved": return "This puzzle is already solved."
		"no_movable_mirrors": return "No movable mirrors are available for a hint."
		"no_moves_remaining": return "No moves remain. Undo or restart to continue."
		"search_limit": return "This puzzle needs more search. Try changing a mirror."
	return "No solution was found from this board. Undo or restart."


func _clear_hint_visual() -> void:
	hint_focus = Vector2i(-1, -1)
	hint_instruction = ""
	hint_pulse = 0.0
	if is_inside_tree():
		queue_redraw()


func _update_hint_button_ui() -> void:
	if game_state != STATE_PLAYING:
		return
	var button := get_node_or_null("Hint") as Button
	if button == null or button.get_child_count() < 2:
		return
	var icon := button.get_child(0) as Label
	var caption := button.get_child(1) as Label
	var count_label := button.get_node_or_null("HintCountLabel") as Label
	var available: int = save_manager.hint_inventory() if save_manager != null else 0
	var level_id := int(level.get("id", 1))
	var used: int = save_manager.hint_usage_for_level(level_id) if save_manager != null else 0
	var limit: int = save_manager.hint_limit_for_level(level_id) if save_manager != null else 0
	var capped: bool = limit > 0 and used >= limit
	var reward_offer: bool = available <= 0 or (capped and available < SaveManagerScript.MAX_HINT_INVENTORY)
	var current_state_key: String = hint_manager.solver.state_key(level)
	var already_assisted: bool = hint_manager.last_delivered_state_key == current_state_key or (save_manager != null and save_manager.last_hint_state_for_level(level_id) == current_state_key)

	var ad_state := AdManagerScript.RewardedState.READY
	if ad_manager != null:
		ad_state = ad_manager.rewarded_state

	var is_loading_state := reward_offer and _rewarded_user_loading and ad_state == AdManagerScript.RewardedState.LOADING
	var is_unavailable_state := reward_offer and not _rewarded_user_loading and ad_manager != null and ad_state == AdManagerScript.RewardedState.UNAVAILABLE and not OS.has_feature("editor")

	_stop_hint_button_spinner(icon)
	if is_loading_state:
		icon.text = "⟳"
		caption.text = "Loading\nPlease wait"
		caption.add_theme_font_size_override("font_size", 13)
		if count_label != null:
			count_label.visible = false
		button.disabled = true
		_start_hint_button_spinner(icon)
	elif is_unavailable_state:
		icon.text = "↻"
		caption.text = "Unavailable\nTap to retry"
		caption.add_theme_font_size_override("font_size", 12)
		if count_label != null:
			count_label.visible = false
		button.disabled = false
		button.add_theme_stylebox_override("normal", _premium_style(Color("1c2438"), Color("3c4863"), 18, 2))
	elif reward_offer:
		icon.text = "▶"
		caption.text = "Free Hint\nWatch ad"
		caption.add_theme_font_size_override("font_size", 13)
		if count_label != null:
			count_label.visible = false
		button.disabled = false
		button.add_theme_stylebox_override("normal", _premium_style(Color("453375"), Color("8060bc"), 18, 5))
	else:
		icon.text = "✦"
		caption.text = "Max %d/%d" % [used, limit] if capped else ("Move first" if already_assisted else "Hint")
		caption.add_theme_font_size_override("font_size", 15 if not capped and not already_assisted else 13)
		if count_label != null:
			count_label.visible = not capped and not already_assisted
			count_label.text = "%d available" % available
		button.disabled = already_assisted
		button.add_theme_stylebox_override("normal", _premium_style(Color("222f4d"), Color("4d5f88"), 18, 5))

	button.tooltip_text = "Watch an ad for hints. This level's hint limit is reached; rewards are saved for later levels." if capped else "Hints: %d available · %d of %d used on this level" % [available, used, limit]
	if reward_offer:
		if button.pressed.is_connected(_hint):
			button.pressed.disconnect(_hint)
		if not button.pressed.is_connected(_show_rewarded_hint_dialog):
			button.pressed.connect(_show_rewarded_hint_dialog)
		button.set_meta("rewarded_hint_card", true)
	else:
		if button.pressed.is_connected(_show_rewarded_hint_dialog):
			button.pressed.disconnect(_show_rewarded_hint_dialog)
		if not button.pressed.is_connected(_hint):
			button.pressed.connect(_hint)
		button.set_meta("rewarded_hint_card", false)
	var premium_icon := icon.get_node_or_null("PremiumVectorIcon") as TextureRect
	if premium_icon != null:
		var icon_name := "Hint"
		var icon_color := Color("ffe2a0")
		if icon.text == "▶":
			icon_name = "Video"
			icon_color = Color("d8b4fe")
		elif icon.text == "⟳":
			icon_name = "Spinner"
			icon_color = Color("94a3b8")
		elif icon.text == "↻":
			icon_name = "Retry"
			icon_color = Color("94a3b8")
		premium_icon.texture = _create_premium_icon(icon_name, icon_color)


func _start_hint_button_spinner(icon: Label) -> void:
	if bool(save_manager.data.get("settings", {}).get("reduced_motion", false)):
		return
	var premium_icon := icon.get_node_or_null("PremiumVectorIcon") as TextureRect
	if premium_icon == null:
		return
	premium_icon.pivot_offset = premium_icon.size * 0.5
	premium_icon.rotation = 0.0
	_hint_loading_tween = create_tween().set_loops()
	_hint_loading_tween.tween_property(premium_icon, "rotation", TAU, 0.9)


func _stop_hint_button_spinner(icon: Label) -> void:
	if _hint_loading_tween != null and is_instance_valid(_hint_loading_tween):
		_hint_loading_tween.kill()
	_hint_loading_tween = null
	var premium_icon := icon.get_node_or_null("PremiumVectorIcon") as TextureRect
	if premium_icon != null:
		premium_icon.rotation = 0.0


func _show_rewarded_hint_dialog() -> void:
	if rewarded_hint_dialog != null and is_instance_valid(rewarded_hint_dialog):
		return
	rewarded_hint_dialog = RewardedHintDialogScene.instantiate() as Control
	rewarded_hint_dialog.set_meta("reduced_motion", bool(save_manager.data.get("settings", {}).get("reduced_motion", false)) if save_manager != null else false)
	rewarded_hint_dialog.connect("watch_ad_pressed", _watch_rewarded_hints)
	rewarded_hint_dialog.connect("close_pressed", _close_rewarded_hint_dialog)
	add_child(rewarded_hint_dialog)
	var ad_ready: bool = ad_manager != null and ad_manager.rewarded_ad_ready
	rewarded_hint_dialog.call("set_ad_ready", ad_ready)
	if not ad_ready:
		var unavailable_message := "Ad loading. Tap to retry."
		if ad_manager != null and not ad_manager.rewarded_load_message.is_empty():
			unavailable_message = "Ad error: " + ad_manager.rewarded_load_message
		rewarded_hint_dialog.call("set_unavailable", unavailable_message)


func _close_rewarded_hint_dialog() -> void:
	if hint_reward_pending:
		return
	if rewarded_hint_dialog != null and is_instance_valid(rewarded_hint_dialog):
		rewarded_hint_dialog.queue_free()
	rewarded_hint_dialog = null


func _watch_rewarded_hints() -> void:
	if hint_reward_pending or game_state != STATE_PLAYING:
		return
	if ad_manager == null:
		if rewarded_hint_dialog != null:
			rewarded_hint_dialog.call("set_unavailable", "Rewarded videos are unavailable right now.")
		return
	if not ad_manager.rewarded_ad_ready:
		_rewarded_user_loading = true
		ad_manager.retry_rewarded_ad_load()
		_update_hint_button_ui()
		if rewarded_hint_dialog != null and is_instance_valid(rewarded_hint_dialog):
			rewarded_hint_dialog.call("set_waiting", "Loading rewarded video…")
		return
	hint_reward_granted = false
	hint_reward_pending = true
	_reward_session_token = reward_manager.begin_rewarded_ad_session()
	if not ad_manager.show_rewarded_ad(_grant_two_hints_for_session.bind(_reward_session_token)):
		hint_reward_pending = false
		reward_manager.cancel_rewarded_ad_session()
		ad_manager.retry_rewarded_ad_load()
		if rewarded_hint_dialog != null:
			rewarded_hint_dialog.call("set_unavailable", "The video could not start. Tap to retry.")
		return
	if rewarded_hint_dialog != null:
		rewarded_hint_dialog.call("set_waiting")


func _grant_two_hints_for_session(session_token: int) -> void:
	if session_token != _reward_session_token or not hint_reward_pending:
		return
	_grant_two_hints(session_token)


func _grant_two_hints(session_token: int = -1) -> void:
	if not hint_reward_pending or hint_reward_granted or save_manager == null:
		return
	# Support both direct test calls (without begin_rewarded_ad_session) and live ad sessions.
	if not reward_manager.is_reward_pending():
		_reward_session_token = reward_manager.begin_rewarded_ad_session()
	if session_token > 0 and session_token != _reward_session_token:
		return
	var active_token := _reward_session_token if session_token <= 0 else session_token
	var result: Dictionary = reward_manager.grant_rewarded_ad_hints(save_manager, save_path, active_token)
	if not bool(result.get("granted", false)):
		return
	hint_reward_granted = true
	hint_reward_pending = false
	_rewarded_user_loading = false
	_update_hint_button_ui()
	message = "Two hints added. Tap Hint when you want assistance."
	_close_rewarded_hint_dialog()
	queue_redraw()


func _update_game_over_footer_action() -> void:
	var button := get_node_or_null("Hint") as Button
	if button == null:
		return
	var icon := button.get_child(0) as Label
	var caption := button.get_child(1) as Label
	if game_state == STATE_GAME_OVER:
		if button.pressed.is_connected(_hint):
			button.pressed.disconnect(_hint)
		if not button.pressed.is_connected(_watch_bonus_moves):
			button.pressed.connect(_watch_bonus_moves)
		icon.text = "▶"
		caption.text = "Watch +3" if ad_manager != null and ad_manager.rewarded_ad_ready else "Ad loading"
		button.disabled = bonus_continue_used or rewarded_continue_pending or ad_manager == null or not ad_manager.rewarded_ad_ready
	else:
		if button.pressed.is_connected(_watch_bonus_moves):
			button.pressed.disconnect(_watch_bonus_moves)
		if not button.pressed.is_connected(_hint):
			button.pressed.connect(_hint)
		_update_hint_button_ui()


func _watch_bonus_moves() -> void:
	if game_state != STATE_GAME_OVER or bonus_continue_used or rewarded_continue_pending:
		return
	if ad_manager == null or not ad_manager.show_rewarded_ad(_grant_bonus_moves):
		message = "Rewarded video is not ready yet."
		queue_redraw()
		return
	rewarded_continue_pending = true
	_update_game_over_footer_action()


func _grant_bonus_moves() -> void:
	if game_state != STATE_GAME_OVER or not rewarded_continue_pending:
		return
	rewarded_continue_pending = false
	bonus_continue_used = true
	var old_limit := int(level.get("move_limit", 0))
	level["move_limit"] = old_limit + 3
	var thresholds: Dictionary = level.get("stars", {}).duplicate(true)
	thresholds["one"] = int(thresholds.get("one", old_limit)) + 3
	level["stars"] = thresholds
	game_state = STATE_PLAYING
	message = "THREE EXTRA MOVES — keep routing the beam!"
	_update_game_over_footer_action()
	queue_redraw()


func _on_rewarded_ad_state_changed(state: int, load_msg: String) -> void:
	if state != AdManagerScript.RewardedState.LOADING:
		_rewarded_user_loading = false
	if game_state == STATE_GAME_OVER:
		_update_game_over_footer_action()
	elif game_state == STATE_PLAYING:
		_update_hint_button_ui()
	if rewarded_hint_dialog != null and is_instance_valid(rewarded_hint_dialog) and not hint_reward_pending:
		if state == AdManagerScript.RewardedState.READY:
			rewarded_hint_dialog.call("set_ad_ready", true)
		elif state == AdManagerScript.RewardedState.LOADING and _rewarded_user_loading:
			rewarded_hint_dialog.call("set_waiting", "Loading rewarded video…")
		elif state == AdManagerScript.RewardedState.UNAVAILABLE:
			var error_message := "Ad unavailable. Tap to retry loading."
			if not load_msg.is_empty():
				error_message = "Ad error: " + load_msg
			rewarded_hint_dialog.call("set_unavailable", error_message)


func _on_rewarded_ad_ready_changed(_is_ready: bool) -> void:
	if game_state == STATE_GAME_OVER:
		_update_game_over_footer_action()
	else:
		_update_hint_button_ui()


func _on_rewarded_ad_finished() -> void:
	if hint_reward_pending:
		hint_reward_pending = false
		reward_manager.cancel_rewarded_ad_session()
		if rewarded_hint_dialog != null and is_instance_valid(rewarded_hint_dialog):
			rewarded_hint_dialog.call("set_unavailable", "No hint reward was received. Try again when ready.")
	if rewarded_continue_pending:
		rewarded_continue_pending = false
		_update_game_over_footer_action()


func _on_ad_fullscreen_started() -> void:
	_ad_paused_game = true
	_pre_ad_game_state = game_state
	tip_manager.set_paused(true)
	if audio_manager != null:
		audio_manager.set_ad_paused(true)


func _on_ad_fullscreen_ended() -> void:
	_ad_paused_game = false
	if game_state == STATE_PLAYING and not pause_overlay:
		tip_manager.set_paused(false)
	if audio_manager != null:
		audio_manager.set_ad_paused(false)
	_update_hint_button_ui()
	queue_redraw()


func _on_banner_visibility_changed(_visible: bool, reserved_height: float) -> void:
	ui_manager.banner_reserved_height = reserved_height
	if screen in ["menu", "levels"]:
		ui_manager.relayout_non_game_controls()


func _show_tip_banner(title: String, body: String, offer_hint: bool) -> void:
	_dismiss_tip_banner()
	if screen != "game" or game_state != STATE_PLAYING:
		return
	var panel := PanelContainer.new()
	panel.name = "SmartTipBanner"
	var style := StyleBoxFlat.new()
	style.bg_color = Color("0d1c3a", 0.96)
	style.border_color = Color("4beaff")
	style.set_border_width_all(1)
	style.set_corner_radius_all(14)
	panel.add_theme_stylebox_override("panel", style)
	var margin := MarginContainer.new()
	for side in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
		margin.add_theme_constant_override(side, 12)
	panel.add_child(margin)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	margin.add_child(row)
	var text_col := VBoxContainer.new()
	text_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var title_lbl := Label.new()
	title_lbl.text = title
	title_lbl.add_theme_font_size_override("font_size", 15)
	title_lbl.add_theme_color_override("font_color", Color("ffd166"))
	text_col.add_child(title_lbl)
	var body_lbl := Label.new()
	body_lbl.text = body
	body_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body_lbl.add_theme_font_size_override("font_size", 13)
	body_lbl.add_theme_color_override("font_color", Color("e1edff"))
	text_col.add_child(body_lbl)
	row.add_child(text_col)
	if offer_hint:
		var use_btn := Button.new()
		use_btn.text = "Hint"
		use_btn.custom_minimum_size = Vector2(68, 36)
		use_btn.focus_mode = Control.FOCUS_NONE
		use_btn.pressed.connect(func():
			_dismiss_tip_banner()
			_hint()
		)
		row.add_child(use_btn)
	var close_btn := Button.new()
	close_btn.text = "×"
	close_btn.custom_minimum_size = Vector2(36, 36)
	close_btn.flat = true
	close_btn.focus_mode = Control.FOCUS_NONE
	close_btn.pressed.connect(_dismiss_tip_banner)
	row.add_child(close_btn)
	var banner_width := minf(size.x - 36.0, 560.0)
	panel.position = Vector2((size.x - banner_width) * 0.5, maxf(12.0, ui_manager.safe_insets.y + 12.0))
	panel.size = Vector2(banner_width, 84.0)
	panel.z_index = 20
	add_child(panel)
	_tip_banner = panel


func _dismiss_tip_banner() -> void:
	if _tip_banner != null and is_instance_valid(_tip_banner):
		_tip_banner.queue_free()
	_tip_banner = null


func _show_settings_dialog() -> void:
	if _settings_dialog != null and is_instance_valid(_settings_dialog):
		return
	var overlay := Control.new()
	overlay.name = "SettingsDialog"
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	overlay.z_index = 30
	var dim := ColorRect.new()
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.color = Color("070d1f", 0.86)
	overlay.add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.add_child(center)
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(minf(460.0, size.x - 40.0), 300.0)
	panel.add_theme_stylebox_override("panel", _premium_style(Color("101b32"), Color("344766"), 22, 10))
	center.add_child(panel)
	var margin := MarginContainer.new()
	for side in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
		margin.add_theme_constant_override(side, 22)
	panel.add_child(margin)
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", 14)
	margin.add_child(stack)
	var heading := Label.new()
	heading.text = "SETTINGS"
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	heading.add_theme_font_size_override("font_size", 22)
	heading.add_theme_color_override("font_color", Color("4beaff"))
	stack.add_child(heading)

	var settings_dict: Dictionary = save_manager.data.get("settings", {}) if save_manager != null else {}
	var items := [
		["sound_enabled", "Sound & Music", true],
		["haptics_enabled", "Haptic Feedback", true],
		["auto_tips_enabled", "Automatic Smart Tips", true],
		["reduced_motion", "Reduced Motion", false],
	]
	for item in items:
		var key := str(item[0])
		var toggle := CheckButton.new()
		toggle.name = "Setting_" + key
		toggle.text = str(item[1])
		toggle.button_pressed = bool(settings_dict.get(key, item[2]))
		toggle.focus_mode = Control.FOCUS_NONE
		toggle.toggled.connect(func(pressed: bool):
			if save_manager != null:
				save_manager.update_settings({key: pressed})
				save_manager.save(save_path)
			if key == "sound_enabled" and audio_manager != null:
				audio_manager.set_sound_enabled(pressed)
		)
		stack.add_child(toggle)

	var close_btn := Button.new()
	close_btn.name = "CloseSettingsButton"
	close_btn.text = "DONE"
	close_btn.custom_minimum_size = Vector2(0, 48)
	close_btn.focus_mode = Control.FOCUS_NONE
	close_btn.pressed.connect(func():
		if _settings_dialog != null and is_instance_valid(_settings_dialog):
			_settings_dialog.queue_free()
		_settings_dialog = null
	)
	stack.add_child(close_btn)
	add_child(overlay)
	_settings_dialog = overlay


func _on_privacy_options_changed(is_required: bool) -> void:
	var button := get_node_or_null("PrivacyOptionsButton") as Button
	if button != null:
		button.visible = is_required


func _show_privacy_options() -> void:
	if ad_manager != null:
		ad_manager.show_privacy_options()

func _draw() -> void:
	_draw_background()
	if screen == "menu":
		var logo_size := minf(size.x * 0.66, size.y * 0.32)
		draw_texture_rect(MENU_LOGO, Rect2((size.x - logo_size) * 0.5, size.y * 0.05, logo_size, logo_size), false)
		draw_string(ThemeDB.fallback_font, Vector2(0, size.y * 0.44), "THINK SMART. AIM PERFECT.", HORIZONTAL_ALIGNMENT_CENTER, size.x, 19, CYAN)
	elif screen == "tutorial":
		draw_string(ThemeDB.fallback_font, Vector2(35, size.y * .32), "Rotate the mirror to direct the laser.\nTap a movable mirror to turn it.\nLight every receiver with the matching color.", HORIZONTAL_ALIGNMENT_CENTER, size.x - 70, 24, Color.WHITE)
	elif screen == "levels":
		draw_string(ThemeDB.fallback_font, Vector2(0, size.y * 0.135), "CAMPAIGN  •  10 WORLDS  •  %d LEVELS" % levels.size(), HORIZONTAL_ALIGNMENT_CENTER, size.x, 28, CYAN)
	elif screen == "game":
		_draw_game()


func _draw_background() -> void:
	var sky_top := Color("050a25")
	var sky_bottom := Color("111944")
	draw_rect(Rect2(Vector2.ZERO, size), sky_top)
	for band in range(20):
		var y := size.y * float(band) / 20.0
		var band_height := size.y / 20.0 + 1.0
		draw_rect(Rect2(0, y, size.x, band_height), sky_top.lerp(sky_bottom, float(band) / 20.0))
	# Soft violet and blue nebulae behind the puzzle area.
	draw_circle(Vector2(size.x * .08, size.y * .62), size.x * .56, Color(0.10, 0.12, 0.72, .10))
	draw_circle(Vector2(size.x * .94, size.y * .67), size.x * .52, Color(0.02, 0.55, 0.95, .09))
	draw_circle(Vector2(size.x * .50, size.y * .88), size.x * .72, Color(0.38, 0.08, 0.72, .12))
	for i in range(54):
		var x := fposmod(float(i * 137 + 31), size.x)
		var y := fposmod(float(i * 211 + 47), size.y * .88)
		var radius := 1.1 if i % 4 else 2.0
		draw_circle(Vector2(x, y), radius * 2.6, Color(0.10, 0.56, 1.0, .08))
		draw_circle(Vector2(x, y), radius, Color(0.60, 0.88, 1.0, .62))
		if i % 13 == 0:
			draw_line(Vector2(x - 4, y), Vector2(x + 4, y), Color(0.48, 0.84, 1.0, .48), 1.0)
	# Layered distant ridges echo the illustrated landscape in the reference.
	var horizon := size.y * .82
	var far_ridge := PackedVector2Array([
		Vector2(0, horizon + 44), Vector2(0, horizon + 8), Vector2(size.x * .12, horizon - 20),
		Vector2(size.x * .25, horizon + 20), Vector2(size.x * .39, horizon - 38),
		Vector2(size.x * .53, horizon + 5), Vector2(size.x * .69, horizon - 26),
		Vector2(size.x * .82, horizon + 13), Vector2(size.x, horizon - 18),
		Vector2(size.x, size.y), Vector2(0, size.y)
	])
	draw_colored_polygon(far_ridge, Color("101b55"))
	var near_ridge := PackedVector2Array([
		Vector2(0, horizon + 104), Vector2(0, horizon + 62), Vector2(size.x * .16, horizon + 34),
		Vector2(size.x * .31, horizon + 76), Vector2(size.x * .48, horizon + 42),
		Vector2(size.x * .65, horizon + 86), Vector2(size.x * .83, horizon + 38),
		Vector2(size.x, horizon + 70), Vector2(size.x, size.y), Vector2(0, size.y)
	])
	draw_colored_polygon(near_ridge, Color("0a2854"))
	draw_line(Vector2(0, horizon + 62), Vector2(size.x * .16, horizon + 34), Color(0.10, 0.68, 1.0, .46), 2.0, true)
	draw_line(Vector2(size.x * .48, horizon + 42), Vector2(size.x * .65, horizon + 86), Color(0.43, 0.25, 1.0, .38), 2.0, true)


func _draw_game() -> void:
	var ui_layout: Dictionary = ui_manager.gameplay_layout(size)
	var header: Rect2 = ui_layout.header_rect
	_draw_neon_panel(header, Color("071b49"), Color("168cff"), 22.0, Color("006bff"))
	var title := "Level %d" % level.id
	var subtitle := "%s  •  %s" % [str(level.get("difficulty_tier", level.get("tier", _difficulty_name()))).to_upper(), str(level.get("challenge_role", "campaign")).replace("_", " ").to_upper()]
	var scale_factor := clampf(size.x / 720.0, 0.68, 1.2)
	var text_left := header.position.x + 86.0 * scale_factor
	var title_baseline := header.position.y + header.size.y * 0.43
	var subtitle_baseline := header.position.y + header.size.y * 0.76
	draw_string(ThemeDB.fallback_font, Vector2(text_left, title_baseline), title, HORIZONTAL_ALIGNMENT_LEFT, header.size.x * .48, int(35.0 * scale_factor), Color.WHITE)
	draw_string(ThemeDB.fallback_font, Vector2(text_left, subtitle_baseline), subtitle, HORIZONTAL_ALIGNMENT_LEFT, header.size.x * .48, int(18.0 * scale_factor), Color("ffe35c"))
	var stars := _star_count()
	for i in range(3):
		var sx := header.end.x - 208.0 * scale_factor + i * 48.0 * scale_factor
		var star_color := Color("ffbd36") if i < stars else Color("7186ae")
		draw_string(ThemeDB.fallback_font, Vector2(sx - 22.0, header.position.y + header.size.y * .67), "★" if i < stars else "☆", HORIZONTAL_ALIGNMENT_CENTER, 44.0 * scale_factor, 40.0 * scale_factor, star_color)
	var world_rect: Rect2 = ui_layout.world_rect
	var moves_rect: Rect2 = ui_layout.moves_rect
	_draw_neon_panel(world_rect, Color("101b5a"), Color("9254ff"), 20.0, Color("8f36ff"))
	var world_label := "WORLD %d  •  %s" % [int(level.world), str(level.get("world_name", "" )).to_upper()]
	draw_string(ThemeDB.fallback_font, Vector2(world_rect.position.x + 16.0, world_rect.position.y + world_rect.size.y * .66), world_label, HORIZONTAL_ALIGNMENT_LEFT, world_rect.size.x - 32.0, int(19.0 * scale_factor), Color.WHITE)
	var move_color := Color("eef8ff")
	if moves >= int(level.move_limit) - 1:
		move_color = Color("ff5d72")
	elif moves >= int(level.move_limit) - 2:
		move_color = Color("ffce54")
	_draw_neon_panel(moves_rect, Color("061638"), Color("00c8ff"), 20.0, Color("003d9a"))
	draw_string(ThemeDB.fallback_font, Vector2(moves_rect.position.x, moves_rect.position.y + moves_rect.size.y * .66), "MOVES  %d / %d" % [moves, level.move_limit], HORIZONTAL_ALIGNMENT_CENTER, moves_rect.size.x, int(20.0 * scale_factor), move_color)
	var progress_rect: Rect2 = ui_layout.progress_rect
	_draw_neon_panel(progress_rect, Color("071638"), Color("1661ae"), 12.0, Color("004daa"))
	var progress_style := StyleBoxFlat.new()
	progress_style.bg_color = Color("8a37ff")
	progress_style.corner_radius_top_left = 9
	progress_style.corner_radius_bottom_left = 9
	progress_style.corner_radius_top_right = 9
	progress_style.corner_radius_bottom_right = 9
	var progress_width := maxf(0.0, progress_rect.size.x * float(level.id) / maxf(1.0, float(levels.size())) - 6.0)
	if progress_width > 0.0:
		draw_style_box(progress_style, Rect2(progress_rect.position + Vector2(3, 3), Vector2(progress_width, progress_rect.size.y - 6.0)))
	draw_string(ThemeDB.fallback_font, Vector2(progress_rect.position.x, progress_rect.position.y + progress_rect.size.y * .78), "%d / %d" % [level.id, levels.size()], HORIZONTAL_ALIGNMENT_CENTER, progress_rect.size.x, int(16.0 * scale_factor), Color.WHITE)
	var gw := float(level.grid_size[0])
	var gh := float(level.grid_size[1])
	var layout: Dictionary = GridManager.layout(size, level.grid_size, ui_layout.board_top, ui_layout.board_bottom_reserve, ui_layout.horizontal_margin * 2.0, cell_spacing, board_padding, ui_manager.safe_insets)
	cell = layout.cell
	cell_spacing = layout.cell_spacing
	board_rect = layout.board_rect
	# Keep one snug frame around the grid so unused playfield space cannot read as part of the board.
	_draw_neon_panel(layout.board_panel_rect, Color("07152e"), Color("35bdff"), 15.0, Color("007bff"))
	var stride := cell + cell_spacing
	for y in range(int(gh)):
		for x in range(int(gw)):
			var r := Rect2(board_rect.position + Vector2(x, y) * stride + Vector2.ONE * 1.0, Vector2.ONE * (cell - 2.0))
			var tile := StyleBoxFlat.new()
			tile.bg_color = Color("0a2041") if (x + y) % 2 == 0 else Color("081a37")
			tile.border_color = Color("1478b7")
			tile.set_border_width_all(1)
			tile.corner_radius_top_left = 5; tile.corner_radius_top_right = 5
			tile.corner_radius_bottom_left = 5; tile.corner_radius_bottom_right = 5
			draw_style_box(tile, r)
	# Layered bloom keeps the beam bright while preserving a crisp centerline.
	for beam in sim.get("beams", []):
		var a := _cell_center(Vector2(beam.from))
		var b := _cell_center(Vector2(beam.to))
		var beam_color: Color = _beam_color(beam.color)
		draw_line(a, b, Color(beam_color, .09), cell * .22, true)
		draw_line(a, b, Color(beam_color, .24), cell * .12, true)
		draw_line(a, b, beam_color, maxf(2.0, cell * .05), true)
		draw_line(a, b, Color(0.92, 1.0, 1.0, .95), maxf(1.0, cell * .017), true)
	# Sources and interactive puzzle pieces.
	for src in level.sources:
		var p := Vector2(src.position[0], src.position[1])
		var c := _cell_center(p)
		_draw_orb(c, cell * .24, _beam_color(src.color), "●")
	for obj in level.objects:
		var p := Vector2(obj.position[0], obj.position[1])
		var c := _cell_center(p)
		match obj.type:
			"mirror":
				_draw_mirror(c, cell, int(obj.rotation), Vector2i(int(p.x), int(p.y)) == hint_focus)
			"receiver":
				var receiver_color: Color = Color("36e58b") if sim.lit.has("%d,%d" % [int(p.x), int(p.y)]) else _beam_color(obj.color)
				_draw_receiver(c, cell, receiver_color, sim.lit.has("%d,%d" % [int(p.x), int(p.y)]))
			"obstacle":
				_draw_obstacle(c, cell)
			"splitter": _draw_splitter(c, cell)
			"filter": _draw_filter(c, cell, _beam_color(obj.color))
			"portal": _draw_portal(c, cell)
	if not message.is_empty():
		var toast_height := 64.0 if game_state == STATE_LEVEL_COMPLETED and bonus_replay_offer else 44.0
		var toast := Rect2(22, board_rect.end.y + 17, size.x - 44, toast_height)
		_draw_neon_panel(toast, Color("071b3b"), Color("197ac1"), 14.0, Color("005bba"))
		var toast_text := message
		var toast_baseline := toast.position.y + (25.0 if bonus_replay_offer else 29.0)
		draw_string(ThemeDB.fallback_font, Vector2(30, toast_baseline), toast_text, HORIZONTAL_ALIGNMENT_CENTER, size.x - 60, int(17.0 * scale_factor), Color("54f5b0") if sim.won else Color.WHITE)


func _cell_center(position: Vector2) -> Vector2:
	return board_rect.position + position * (cell + cell_spacing) + Vector2.ONE * cell * 0.5


func _difficulty_name() -> String:
	return str(progression_metadata.get("tier", level.get("tier", "Tutorial"))).to_upper()


func _draw_neon_panel(rect: Rect2, fill: Color, outline: Color, radius: float, glow_color: Color) -> void:
	var panel := StyleBoxFlat.new()
	panel.bg_color = fill
	panel.border_color = outline
	panel.set_border_width_all(3)
	panel.corner_radius_top_left = int(radius)
	panel.corner_radius_top_right = int(radius)
	panel.corner_radius_bottom_left = int(radius)
	panel.corner_radius_bottom_right = int(radius)
	panel.shadow_color = Color(glow_color, .56)
	panel.shadow_size = 13
	panel.shadow_offset = Vector2.ZERO
	panel.anti_aliasing = true
	draw_style_box(panel, rect)


func _draw_mirror(center: Vector2, cell_size: float, rotation: int, highlighted: bool = false) -> void:
	var half := cell_size * .36
	var tile_rect := Rect2(center - Vector2.ONE * half, Vector2.ONE * half * 2.0)
	if highlighted:
		var pulse := 0.5 + 0.5 * sin(hint_pulse)
		draw_circle(center, cell_size * .48, Color(1.0, .72, .20, .10 + pulse * .10))
	_draw_neon_panel(tile_rect, Color("183b72"), Color("ffd166") if highlighted else Color("68dfff"), 7.0, Color("ffb82e") if highlighted else Color("008cff"))
	var facet := PackedVector2Array([
		tile_rect.position + Vector2(5, 5),
		tile_rect.position + Vector2(tile_rect.size.x - 5, 5),
		tile_rect.position + Vector2(5, tile_rect.size.y - 5)
	])
	draw_colored_polygon(facet, Color(0.55, 0.86, 1.0, .12))
	var diag := -1.0 if posmod(rotation, 2) == 0 else 1.0
	var a := center - Vector2(cell_size * .28, cell_size * .28 * diag)
	var b := center + Vector2(cell_size * .28, cell_size * .28 * diag)
	draw_line(a, b, Color(0.12, .66, 1.0, .65), 13, true)
	draw_line(a, b, Color("a4f3ff"), 7, true)
	draw_line(a + Vector2(-2, -2), b + Vector2(-2, -2), Color.WHITE, 1.5, true)
	if highlighted:
		var arrow_center := center + Vector2(cell_size * .22, -cell_size * .22)
		draw_arc(arrow_center, cell_size * .17, -2.6, 1.55, 24, Color("ffd166"), maxf(2.0, cell_size * .035), true)
		draw_string(ThemeDB.fallback_font, arrow_center + Vector2(cell_size * .11, cell_size * .04), "↻", HORIZONTAL_ALIGNMENT_CENTER, cell_size * .3, int(maxf(14.0, cell_size * .22)), Color("ffd166"))


func _draw_receiver(center: Vector2, cell_size: float, tint: Color, lit: bool) -> void:
	var radius := cell_size * .27
	draw_circle(center, radius * 1.65, Color(tint, .12))
	draw_circle(center, radius * 1.34, Color(tint, .16))
	draw_arc(center, radius * 1.16, 0.0, TAU, 48, tint, 3.5, true)
	draw_arc(center, radius * .88, 0.0, TAU, 48, Color.WHITE, 1.4, true)
	draw_circle(center, radius * .68, Color(tint, .58))
	draw_circle(center, radius * .35, Color.WHITE if lit else Color("d9faff"))
	if lit:
		draw_string(ThemeDB.fallback_font, center + Vector2(-radius * .46, radius * .22), "✓", HORIZONTAL_ALIGNMENT_CENTER, radius * .92, int(radius), Color.WHITE)


func _draw_obstacle(center: Vector2, cell_size: float) -> void:
	var rect := Rect2(center - Vector2.ONE * cell_size * .34, Vector2.ONE * cell_size * .68)
	_draw_neon_panel(rect, Color("485b83"), Color("b3dcff"), 6.0, Color("397dff"))
	draw_line(rect.position + Vector2(7, 9), rect.end - Vector2(7, 9), Color(0.82, .91, 1.0, .25), 2.0)


func _draw_splitter(center: Vector2, cell_size: float) -> void:
	var radius := cell_size * .31
	var diamond := PackedVector2Array([center + Vector2.UP * radius, center + Vector2.RIGHT * radius, center + Vector2.DOWN * radius, center + Vector2.LEFT * radius])
	draw_colored_polygon(diamond, Color("133d7e"))
	draw_polyline(PackedVector2Array([diamond[0], diamond[1], diamond[2], diamond[3], diamond[0]]), Color("63e8ff"), 3.0, true)
	draw_line(center - Vector2.ONE * radius * .52, center + Vector2.ONE * radius * .52, Color("f2fcff"), 2.0, true)
	draw_line(center + Vector2(-radius * .52, radius * .52), center + Vector2(radius * .52, -radius * .52), Color("a9f5ff"), 2.0, true)
	draw_circle(center, radius * .18, Color.WHITE)


func _draw_filter(center: Vector2, cell_size: float, tint: Color) -> void:
	var rect := Rect2(center - Vector2.ONE * cell_size * .31, Vector2.ONE * cell_size * .62)
	_draw_neon_panel(rect, Color(tint, .26), tint, 8.0, tint)
	draw_string(ThemeDB.fallback_font, center + Vector2(-cell_size * .18, cell_size * .11), "F", HORIZONTAL_ALIGNMENT_CENTER, cell_size * .36, int(cell_size * .35), Color.WHITE)


func _draw_portal(center: Vector2, cell_size: float) -> void:
	var radius := cell_size * .31
	draw_circle(center, radius * 1.5, Color(0.62, .15, 1.0, .12))
	draw_circle(center, radius * 1.12, Color("100c36"))
	for ring in range(3):
		var previous := center + Vector2(radius * .08, 0)
		for segment in range(1, 29):
			var t := float(segment) / 28.0
			var angle := t * TAU * 1.35 + float(ring) * TAU / 3.0
			var distance := radius * (.08 + .82 * t)
			var point := center + Vector2(cos(angle), sin(angle)) * distance
			draw_line(previous, point, Color("df68ff") if ring % 2 == 0 else Color("8e63ff"), 2.2, true)
			previous = point
	draw_circle(center, radius * .12, Color("f4d7ff"))

func _draw_orb(center: Vector2, radius: float, tint: Color, glyph: String) -> void:
	draw_circle(center, radius * 1.42, Color(tint, .15))
	draw_circle(center, radius * 1.13, Color("09152b"))
	draw_arc(center, radius * 1.10, 0.0, TAU, 36, tint, 3.5, true)
	draw_circle(center, radius * .73, Color(tint, .32))
	draw_string(ThemeDB.fallback_font, center + Vector2(-radius, radius * .42), glyph, HORIZONTAL_ALIGNMENT_CENTER, radius * 2.0, int(radius * 1.4), Color.WHITE)

func _star_count() -> int:
	if game_state == STATE_LEVEL_COMPLETED and int(last_completion_result.get("level_id", -1)) == int(level.get("id", -2)):
		return int(last_completion_result.get("stars", 0))
	return ScoringManager.stars_for_result(sim.get("won", false), moves, level.get("stars", {}))

func _beam_color(name: String) -> Color:
	match name:
		"cyan": return CYAN
		"blue": return Color("4287ff")
		"purple": return Color("9b5cff")
		"green": return Color("36e58b")
		"yellow": return Color("ffe45c")
		"red": return Color("ff526b")
	return Color.WHITE


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED and ui_manager != null:
		_update_safe_area()
		if screen == "game":
			var layout: Dictionary = ui_manager.gameplay_layout(size)
			ui_manager.relayout_gameplay_controls(layout)
			if completion_dialog != null and is_instance_valid(completion_dialog):
				completion_dialog.call_deferred("_layout")
		else:
			ui_manager.relayout_non_game_controls()
		queue_redraw()
	elif what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_WM_CLOSE_REQUEST:
		if save_manager != null:
			save_manager.save(save_path)


func _exit_tree() -> void:
	if save_manager != null:
		save_manager.save(save_path)


func _update_safe_area() -> void:
	if ui_manager == null:
		return
	ui_manager.safe_insets = Vector4.ZERO
	if OS.get_name() not in ["Android", "iOS"]:
		return
	var screen := DisplayServer.get_primary_screen()
	var screen_size := DisplayServer.screen_get_size(screen)
	if screen_size.x <= 0 or screen_size.y <= 0:
		return
	var safe_area := DisplayServer.get_display_safe_area(screen)
	var scale_x := size.x / float(screen_size.x)
	var scale_y := size.y / float(screen_size.y)
	ui_manager.safe_insets = Vector4(
		maxf(0.0, float(safe_area.position.x)) * scale_x,
		maxf(0.0, float(safe_area.position.y)) * scale_y,
		maxf(0.0, float(screen_size.x - safe_area.end.x)) * scale_x,
		maxf(0.0, float(screen_size.y - safe_area.end.y)) * scale_y
	)
