extends RefCounted

const DynamicGrid = preload("res://scripts/managers/dynamic_grid_manager.gd")


static func layout(viewport_size: Vector2, grid_size: Array, top: float = -1.0, bottom_reserve: float = -1.0, side_padding: float = -1.0, cell_spacing: float = 3.0, board_padding: float = 12.0) -> Dictionary:
	return DynamicGrid.layout(viewport_size, grid_size, top, bottom_reserve, side_padding, cell_spacing, board_padding)


static func cell_at(point: Vector2, board: Rect2, cell_size: float, cell_spacing: float = 0.0) -> Vector2i:
	return DynamicGrid.cell_at(point, board, cell_size, cell_spacing)
