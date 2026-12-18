extends RefCounted
class_name DynamicGridManager


static func layout(
	viewport_size: Vector2,
	grid_size: Array,
	top: float = -1.0,
	bottom_reserve: float = -1.0,
	side_padding: float = -1.0,
	cell_spacing: float = 3.0,
	board_padding: float = 12.0,
	safe_insets: Vector4 = Vector4.ZERO
) -> Dictionary:
	var columns := maxi(1, int(grid_size[0]))
	var rows := maxi(1, int(grid_size[1]))
	var horizontal_margin := clampf(viewport_size.x * 0.035, 12.0, 30.0)
	var hud_top := clampf(viewport_size.y * 0.19, 190.0, 260.0) if top < 0.0 else top
	var hud_bottom := clampf(viewport_size.y * 0.22, 190.0, 300.0) if bottom_reserve < 0.0 else bottom_reserve
	var reserved_side := horizontal_margin * 2.0 if side_padding < 0.0 else side_padding
	var spacing := maxf(0.0, cell_spacing)
	var padding := maxf(0.0, board_padding)
	# Keep the board frame the same size for every level. Individual grids scale
	# into its padded play area and stay centered inside the shared frame.
	var panel_left := maxf(0.0, safe_insets.x) + reserved_side * 0.5
	var panel_right := maxf(0.0, safe_insets.z) + reserved_side * 0.5
	var panel_top := maxf(hud_top, safe_insets.y)
	var panel_bottom := maxf(hud_bottom, safe_insets.w)
	var panel := Rect2(
		Vector2(panel_left, panel_top),
		Vector2(maxf(1.0, viewport_size.x - panel_left - panel_right), maxf(1.0, viewport_size.y - panel_top - panel_bottom))
	)
	var available_width := maxf(1.0, panel.size.x - padding * 2.0 - spacing * (columns - 1))
	var available_height := maxf(1.0, panel.size.y - padding * 2.0 - spacing * (rows - 1))
	var cell_size := maxf(1.0, minf(available_width / columns, available_height / rows))
	var board_size := Vector2(
		columns * cell_size + (columns - 1) * spacing,
		rows * cell_size + (rows - 1) * spacing
	)
	var board_position := panel.position + (panel.size - board_size) * 0.5
	var board := Rect2(board_position, board_size)
	return {
		"cell": cell_size,
		"cell_spacing": spacing,
		"board_padding": padding,
		"board_rect": board,
		"board_panel_rect": panel,
		"playfield_rect": panel,
		"safe_rect": panel.grow(-padding),
	}


static func cell_at(point: Vector2, board: Rect2, cell_size: float, cell_spacing: float = 0.0) -> Vector2i:
	if cell_size <= 0.0 or not board.has_point(point):
		return Vector2i(-1, -1)
	var stride := cell_size + maxf(0.0, cell_spacing)
	var local := point - board.position
	var column := int(floor(local.x / stride))
	var row := int(floor(local.y / stride))
	if local.x - column * stride >= cell_size or local.y - row * stride >= cell_size:
		return Vector2i(-1, -1)
	return Vector2i(column, row)
