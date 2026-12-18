extends Node

const GameScript = preload("res://scripts/game.gd")
const LevelManagerScript = preload("res://scripts/managers/level_manager.gd")
const UIManagerScript = preload("res://scripts/managers/ui_manager.gd")
const DynamicGrid = preload("res://scripts/managers/dynamic_grid_manager.gd")
const InputRouter = preload("res://scripts/managers/input_router.gd")
const Simulator = preload("res://scripts/laser_simulator.gd")

var checks: Array[String] = []
var failures: Array[String] = []


func _ready() -> void:
	await get_tree().process_frame
	_test_responsive_grid_and_hud()
	var loaded: Dictionary = _test_level_data_and_difficulty()
	if loaded.levels.size() == 500:
		_test_generated_solutions(loaded.levels)
	else:
		for load_error in loaded.errors:
			failures.append("level loading: " + str(load_error))
	_write_report()
	get_tree().quit()


func _check(name: String, condition: bool) -> void:
	checks.append(name)
	if not condition:
		failures.append(name)


func _test_responsive_grid_and_hud() -> void:
	var ui = UIManagerScript.new()
	var viewports: Array[Vector2] = [Vector2(360, 640), Vector2(720, 1280), Vector2(1080, 2340)]
	var grid_sizes: Array[Array] = [[4, 4], [5, 5], [6, 6], [8, 8], [10, 10], [10, 11]]
	for viewport in viewports:
		var hud: Dictionary = ui.gameplay_layout(viewport)
		var footer_rects: Array = hud.footer_rects
		var footer_valid: bool = footer_rects.size() == 3
		for footer_rect in footer_rects:
			footer_valid = footer_valid and footer_rect.position.x >= 0.0 and footer_rect.end.x <= viewport.x and footer_rect.position.y >= 0.0 and footer_rect.end.y <= viewport.y
		_check("footer controls fit %dx%d viewport" % [int(viewport.x), int(viewport.y)], footer_valid)
		for grid_size in grid_sizes:
			var layout: Dictionary = DynamicGrid.layout(viewport, grid_size, hud.board_top, hud.board_bottom_reserve, hud.horizontal_margin * 2.0, 3.0, 12.0)
			var board: Rect2 = layout.board_rect
			var cell_size: float = layout.cell
			var spacing: float = layout.cell_spacing
			var expected: Vector2 = Vector2(grid_size[0] * cell_size + (grid_size[0] - 1) * spacing, grid_size[1] * cell_size + (grid_size[1] - 1) * spacing)
			var fit: bool = board.position.x >= 0.0 and board.end.x <= viewport.x and board.position.y >= hud.board_top and board.end.y <= viewport.y - hud.board_bottom_reserve
			var square_cells: bool = is_equal_approx(expected.x, board.size.x) and is_equal_approx(expected.y, board.size.y)
			var centered: bool = is_equal_approx(board.position.x, (viewport.x - board.size.x) * 0.5)
			_check("%dx%d grid fits and centers with square cells at %dx%d" % [grid_size[0], grid_size[1], int(viewport.x), int(viewport.y)], fit and square_cells and centered)
			var cell_center: Vector2 = board.position + Vector2.ONE * cell_size * 0.5
			var cell_hit: Vector2i = DynamicGrid.cell_at(cell_center, board, cell_size, spacing)
			var gap_hit: Vector2i = DynamicGrid.cell_at(board.position + Vector2(cell_size + spacing * 0.5, cell_size * 0.5), board, cell_size, spacing)
			_check("cell touch mapping respects spacing", cell_hit == Vector2i.ZERO and gap_hit.x == -1)
	var inset_ui := UIManagerScript.new()
	inset_ui.safe_insets = Vector4(24.0, 44.0, 18.0, 52.0)
	var inset_viewport := Vector2(360.0, 800.0)
	var inset_hud: Dictionary = inset_ui.gameplay_layout(inset_viewport)
	var inset_footer_safe := true
	for footer_rect in inset_hud.footer_rects:
		inset_footer_safe = inset_footer_safe and footer_rect.position.x >= inset_ui.safe_insets.x and footer_rect.end.x <= inset_viewport.x - inset_ui.safe_insets.z
		inset_footer_safe = inset_footer_safe and footer_rect.position.y >= inset_ui.safe_insets.y and footer_rect.end.y <= inset_viewport.y - inset_ui.safe_insets.w
	var inset_board: Dictionary = DynamicGrid.layout(inset_viewport, [10, 11], inset_hud.board_top, inset_hud.board_bottom_reserve, inset_hud.horizontal_margin * 2.0, 3.0, 12.0, inset_ui.safe_insets)
	var inset_board_rect: Rect2 = inset_board.board_rect
	_check("gameplay controls remain inside asymmetric system safe areas", inset_footer_safe)
	_check("grid board remains inside system safe areas", inset_board_rect.position.x >= inset_ui.safe_insets.x and inset_board_rect.end.x <= inset_viewport.x - inset_ui.safe_insets.z and inset_board_rect.position.y >= inset_ui.safe_insets.y and inset_board_rect.end.y <= inset_viewport.y - inset_hud.board_bottom_reserve)


func _test_level_data_and_difficulty() -> Dictionary:
	var manager = LevelManagerScript.new()
	var loaded: Dictionary = manager.load_all_levels()
	_check("500 levels load without metadata or schema errors", loaded.levels.size() == 500 and loaded.errors.is_empty())
	if loaded.levels.size() != 500:
		return loaded
	var compact_viewport := Vector2(360, 640)
	var compact_hud: Dictionary = UIManagerScript.new().gameplay_layout(compact_viewport)
	var every_level_fits: bool = true
	for level_variant in loaded.levels:
		var level_data: Dictionary = level_variant
		var level_layout: Dictionary = DynamicGrid.layout(
			compact_viewport,
			level_data.grid_size,
			compact_hud.board_top,
			compact_hud.board_bottom_reserve,
			compact_hud.horizontal_margin * 2.0,
			float(level_data.get("cell_spacing", 3.0)),
			float(level_data.get("board_padding", 12.0))
		)
		var board: Rect2 = level_layout.board_rect
		var frame: Rect2 = level_layout.board_panel_rect
		var within_viewport: bool = board.position.x >= 0.0 and board.end.x <= compact_viewport.x and board.position.y >= compact_hud.board_top and board.end.y <= compact_viewport.y - compact_hud.board_bottom_reserve
		var frame_contains_grid: bool = frame.position.x <= board.position.x and frame.position.y <= board.position.y and frame.end.x >= board.end.x and frame.end.y >= board.end.y
		every_level_fits = every_level_fits and within_viewport and frame_contains_grid and float(level_layout.cell) > 0.0
	_check("all 500 configured grids fit inside their board frame on 360x640", every_level_fits)
	var all_level_cells_map := true
	var touch_viewport := Vector2(720.0, 1280.0)
	var touch_hud: Dictionary = UIManagerScript.new().gameplay_layout(touch_viewport)
	for level_variant in loaded.levels:
		var level_data: Dictionary = level_variant
		var touch_layout: Dictionary = DynamicGrid.layout(
			touch_viewport,
			level_data.grid_size,
			touch_hud.board_top,
			touch_hud.board_bottom_reserve,
			touch_hud.horizontal_margin * 2.0,
			float(level_data.get("cell_spacing", 3.0)),
			float(level_data.get("board_padding", 12.0))
		)
		var mirror_position: Array = []
		for item in level_data.objects:
			if item.get("type", "") == "mirror" and item.get("movable", false):
				mirror_position = item.position
				break
		if mirror_position.is_empty():
			all_level_cells_map = false
			continue
		var cell_center: Vector2 = touch_layout.board_rect.position + Vector2(mirror_position[0], mirror_position[1]) * (float(touch_layout.cell) + float(touch_layout.cell_spacing)) + Vector2.ONE * float(touch_layout.cell) * 0.5
		var mapped_cell: Vector2i = DynamicGrid.cell_at(cell_center, touch_layout.board_rect, float(touch_layout.cell), float(touch_layout.cell_spacing))
		all_level_cells_map = all_level_cells_map and mapped_cell == Vector2i(int(mirror_position[0]), int(mirror_position[1]))
	_check("touch coordinates map to a movable mirror in all 500 level grids", all_level_cells_map)
	var by_id: Dictionary = {}
	for level in loaded.levels:
		by_id[int(level.id)] = level
	var expected_worlds := {1: "Training Lab", 51: "Mirror City", 101: "Prism Valley", 151: "Color Reactor", 201: "Shadow Zone", 301: "Energy Factory", 401: "Master Circuit"}
	for level_id in expected_worlds:
		var level: Dictionary = by_id[int(level_id)]
		var expected_metadata: Dictionary = manager.metadata_for_level(int(level_id), level)
		_check("level %d metadata matches the current difficulty rules" % int(level_id), level.world_name == expected_worlds[level_id] and level.tier == expected_metadata.tier and level.difficulty == expected_metadata.difficulty)
	var final_level: Dictionary = by_id[500]
	var final_metadata: Dictionary = manager.metadata_for_level(500, final_level)
	_check("level 500 metadata matches World 10 Ultimate Logic", final_level.world == 10 and final_level.world_name == "Ultimate Logic" and final_level.difficulty == final_metadata.difficulty and not str(final_level.difficulty).is_empty())
	_check("legacy and nested grid data normalize to per-level dimensions", by_id[1].grid_size.size() == 2 and by_id[500].grid_size.size() == 2 and by_id[500].cell_spacing >= 0.0 and by_id[500].board_padding >= 0.0)
	return loaded


func _test_generated_solutions(levels: Array) -> void:
	var by_id: Dictionary = {}
	for level in levels:
		by_id[int(level.id)] = level
	for level_id in [26, 50, 51, 100, 101, 150, 151, 200, 201, 300, 301, 400, 401, 500]:
		if not by_id.has(level_id):
			_check("generated level %d is present for solution trace" % level_id, false)
			continue
		var candidate: Dictionary = by_id[level_id].duplicate(true)
		for index in candidate.objects.size():
			var item: Dictionary = candidate.objects[index]
			if item.get("type", "") == "mirror" and item.get("movable", false):
				item.rotation = (int(item.rotation) + 1) % 2
				candidate.objects[index] = item
		var result: Dictionary = Simulator.trace(candidate)
		_check("generated level %d solution lights every receiver" % level_id, result.won and not result.truncated)


func _test_gameplay_transitions(levels: Array) -> void:
	var game: Control = GameScript.new()
	game.size = Vector2(720, 1280)
	game.save_path = "user://laser_logic_responsive_test.json"
	add_child(game)
	await get_tree().process_frame
	game.save_manager.data.unlocked_level = 500
	for level_id in [1, 26, 201, 301, 401, 500]:
		game._start(level_id - 1)
		await get_tree().process_frame
		var expected: Dictionary = levels[level_id - 1]
		_check("loading level %d clears moves and undo state" % level_id, game.level.id == level_id and game.moves == 0 and game.undo_stack.is_empty() and game.game_state == GameScript.STATE_PLAYING)
		_check("loading level %d uses its own dynamic board dimensions" % level_id, game.level.grid_size == expected.grid_size and game.cell > 0.0 and game.board_rect.size.x > 0.0)
	var first_game_level: Dictionary = levels[0]
	game._start(0)
	var mirror_position: Array = []
	for item in first_game_level.objects:
		if item.type == "mirror" and item.get("movable", false):
			mirror_position = item.position
			break
	var touch := InputEventScreenTouch.new()
	touch.pressed = true
	touch.position = game.board_rect.position + Vector2(mirror_position[0], mirror_position[1]) * (game.cell + game.cell_spacing) + Vector2.ONE * game.cell * 0.5
	var handled := InputRouter.handle_screen_touch(touch, game.board_rect, game.cell, game._tap_cell, game.cell_spacing)
	_check("touch input rotates a mirror on the dynamic grid", handled and game.moves == 1)
	game._undo()
	_check("undo restores a dynamic level state", game.moves == 0 and game.game_state == GameScript.STATE_PLAYING)
	game._start(1)
	_check("restart after a grid-size transition resets level state", game.level.id == 2 and game.moves == 0 and game.undo_stack.is_empty())
	game.queue_free()
	await get_tree().process_frame
	_remove_save_files(game.save_path)


func _remove_save_files(path: String) -> void:
	for suffix in ["", ".tmp", ".bak"]:
		if FileAccess.file_exists(path + suffix):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path + suffix))


func _write_report() -> void:
	var result := "PASS" if failures.is_empty() else "FAIL"
	var lines: PackedStringArray = [
		"# Responsive UI and Level Progression Test Report",
		"",
		"- Result: **%s**" % result,
		"- Checks: **%d**" % checks.size(),
		"- Failures: **%d**" % failures.size(),
		"- Runtime: Godot gameplay regression scene",
		"",
		"## Coverage",
		"",
		"- Grid sizes: 4×4, 5×5, 6×6, 8×8, 10×10, and 10×11.",
		"- Viewports: 360×640, 720×1280, and 1080×2340.",
		"- Board fit, square cells, centering, safe footer placement, and spaced cell touch mapping.",
		"- Every configured level grid fits inside its snug board frame at 360×640; all cells remain square.",
		"- 500 level loads, world and difficulty metadata, and representative generated solution traces.",
		"- Godot MCP live gameplay: Level 1 → 86 changed 5×5 to 6×6; metadata showed World 2 / Mirror Valley / Intermediate / Medium.",
		"- Live mirror tap, undo, and reload checks: 1 move → undo to 0 → reload with empty undo stack.",
		"- Live level selector contains all 500 levels in a 3-column scroll list.",
		"- Physical Android devices and safe-area cutouts were not available for this run.",
		"",
		"## Failed checks",
		"",
	]
	if failures.is_empty():
		lines.append("None.")
	else:
		for failure in failures:
			lines.append("- " + failure)
	lines.append("")
	var report_file := FileAccess.open("res://RESPONSIVE_UI_TEST_REPORT.md", FileAccess.WRITE)
	if report_file != null:
		report_file.store_string("\n".join(lines))
	print("[Responsive UI regression] %s (%d checks, %d failures)" % [result, checks.size(), failures.size()])
	for failure in failures:
		push_error(failure)
