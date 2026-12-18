extends PanelContainer
## Reusable three-column completion statistics card.

const CARD := Color("15243d")
const TEXT := Color("f8fafc")
const MUTED := Color("94a3b8")


func configure(data: Dictionary) -> void:
	_build(data)


func _ready() -> void:
	add_theme_stylebox_override("panel", _style(CARD, Color("273a57"), 14, 1))


func _build(data: Dictionary) -> void:
	for child in get_children():
		remove_child(child)
		child.free()
	add_theme_stylebox_override("panel", _style(CARD, Color("273a57"), 14, 1))
	var inset := MarginContainer.new()
	for key in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
		inset.add_theme_constant_override(key, 12)
	add_child(inset)
	var row := HBoxContainer.new()
	row.name = "Columns"
	row.add_theme_constant_override("separation", 0)
	inset.add_child(row)
	var best := int(data.get("best_moves", -1))
	var values := [
		["MOVES", str(int(data.get("moves", 0)))],
		["BEST", str(best if best >= 0 else int(data.get("moves", 0)))],
		["STARS", "%d / 3" % int(data.get("stars", 0))],
	]
	for index in values.size():
		if index > 0:
			var divider := ColorRect.new()
			divider.custom_minimum_size = Vector2(1, 40)
			divider.color = Color("344761")
			divider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			row.add_child(divider)
		var column := VBoxContainer.new()
		column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		column.add_theme_constant_override("separation", 4)
		var title := _label(str(values[index][0]), 11, MUTED)
		var value := _label(str(values[index][1]), 22, TEXT)
		value.name = "Value%d" % index
		column.add_child(title)
		column.add_child(value)
		row.add_child(column)


func _label(text_value: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text_value
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	return label


func _style(fill: Color, border: Color, radius: int, border_width: int) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = border
	style.set_border_width_all(border_width)
	style.set_corner_radius_all(radius)
	return style
