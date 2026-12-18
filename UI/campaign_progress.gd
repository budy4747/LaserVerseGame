extends PanelContainer
## Reusable campaign completion progress card with animated progress fill.

const CYAN := Color("00d9ff")
const TEXT := Color("f8fafc")
const MUTED := Color("94a3b8")
var _progress: ProgressBar


func configure(completed: int, total: int, reduced_motion: bool = false) -> void:
	_build(completed, total)
	if _progress == null:
		return
	var target := float(clampi(completed, 0, maxi(1, total)))
	if reduced_motion:
		_progress.value = target
	else:
		_progress.value = 0.0
		var tween := create_tween()
		tween.tween_property(_progress, "value", target, 0.42).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


func _ready() -> void:
	if _progress == null:
		_build(0, 1)


func _build(completed: int, total: int) -> void:
	for child in get_children():
		remove_child(child)
		child.free()
	total = maxi(1, total)
	var style := StyleBoxFlat.new()
	style.bg_color = Color("15243d")
	style.border_color = Color("273a57")
	style.set_border_width_all(1)
	style.set_corner_radius_all(14)
	add_theme_stylebox_override("panel", style)
	var inset := MarginContainer.new()
	for key in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
		inset.add_theme_constant_override(key, 14)
	add_child(inset)
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", 8)
	inset.add_child(stack)
	var header := HBoxContainer.new()
	var title := _label("CAMPAIGN PROGRESS", 12, MUTED)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	var count := _label("%d / %d" % [completed, total], 12, TEXT)
	count.name = "ProgressCount"
	header.add_child(title)
	header.add_child(count)
	stack.add_child(header)
	_progress = ProgressBar.new()
	_progress.name = "CampaignProgress"
	_progress.min_value = 0
	_progress.max_value = total
	_progress.value = completed
	_progress.show_percentage = false
	_progress.custom_minimum_size.y = 12
	_progress.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color("0b1425")
	bg.set_corner_radius_all(6)
	var fill := StyleBoxFlat.new()
	fill.bg_color = CYAN
	fill.set_corner_radius_all(6)
	_progress.add_theme_stylebox_override("background", bg)
	_progress.add_theme_stylebox_override("fill", fill)
	stack.add_child(_progress)


func _label(text_value: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text_value
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	return label
