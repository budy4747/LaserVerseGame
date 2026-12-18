extends RefCounted

const GridManager = preload("res://scripts/managers/dynamic_grid_manager.gd")


static func mouse_input_allowed(platform_name: String) -> bool:
	# Mobile builds receive native touch events and, by default, an emulated
	# mouse event for the same finger action.
	return platform_name not in ["Android", "iOS"]


static func handle_screen_touch(event: InputEvent, board_rect: Rect2, cell_size: float, on_cell: Callable, cell_spacing: float = 0.0) -> bool:
	var point: Vector2
	if event is InputEventScreenTouch:
		if not event.pressed:
			return false
		point = event.position
	elif event is InputEventMouseButton:
		if event.button_index != MOUSE_BUTTON_LEFT or not event.pressed:
			return false
		point = event.position
	else:
		return false
	var cell := GridManager.cell_at(point, board_rect, cell_size, cell_spacing)
	if cell.x < 0 or cell.y < 0:
		return false
	return bool(on_cell.call(cell.x, cell.y))
