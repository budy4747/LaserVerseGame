extends Control

signal watch_ad_pressed
signal close_pressed

const WHITE := Color("f4f8ff")
const MUTED := Color("a8b5ca")
const GOLD := Color("ffd166")
const PURPLE := Color("6240b4")

const BULB_SVG := '<svg xmlns="http://www.w3.org/2000/svg" width="56" height="56" viewBox="0 0 24 24" fill="none" stroke="#ffd166" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><path d="M9 18h6"/><path d="M10 22h4"/><path d="M12 2a7 7 0 0 0-4 12.7c.7.6 1 1.3 1 2.3h6c0-1 .3-1.7 1-2.3A7 7 0 0 0 12 2z"/></svg>'
const PLAY_SVG := '<svg xmlns="http://www.w3.org/2000/svg" width="22" height="22" viewBox="0 0 24 24" fill="#f4f8ff"><circle cx="12" cy="12" r="10" fill="#f4f8ff" fill-opacity="0.18"/><polygon points="10,8 17,12 10,16" fill="#f4f8ff"/></svg>'
const SPINNER_SVG := '<svg xmlns="http://www.w3.org/2000/svg" width="22" height="22" viewBox="0 0 24 24" fill="none" stroke="#f4f8ff" stroke-width="2.4" stroke-linecap="round"><path d="M12 2a10 10 0 0 1 10 10"/></svg>'
const RETRY_SVG := '<svg xmlns="http://www.w3.org/2000/svg" width="22" height="22" viewBox="0 0 24 24" fill="none" stroke="#f4f8ff" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"><polyline points="23 4 23 10 17 10"/><path d="M20.49 15a9 9 0 1 1-2.12-9.36L23 10"/></svg>'

var _panel: PanelContainer
var _status: Label
var _watch: Button
var _watch_icon: TextureRect
var _watch_label: Label
var _busy := false
var _loading_tween: Tween


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.name = "Dim"
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.color = Color("070d1f", 0.88)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(dim)
	var center := CenterContainer.new()
	center.name = "Center"
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.add_theme_constant_override("margin_left", 20)
	center.add_theme_constant_override("margin_right", 20)
	center.add_theme_constant_override("margin_top", 24)
	center.add_theme_constant_override("margin_bottom", 24)
	add_child(center)
	_panel = PanelContainer.new()
	_panel.name = "DialogPanel"
	_panel.custom_minimum_size = Vector2(0, 320)
	_panel.add_theme_stylebox_override("panel", _panel_style())
	center.add_child(_panel)
	var margin := MarginContainer.new()
	for key in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
		margin.add_theme_constant_override(key, 24)
	_panel.add_child(margin)
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", 12)
	margin.add_child(stack)

	var close := Button.new()
	close.name = "CloseButton"
	close.text = "×"
	close.custom_minimum_size = Vector2(40, 40)
	close.size_flags_horizontal = Control.SIZE_SHRINK_END
	close.flat = true
	close.add_theme_color_override("font_color", MUTED)
	close.add_theme_font_size_override("font_size", 22)
	close.pressed.connect(func(): close_pressed.emit())
	stack.add_child(close)

	var bulb_badge := PanelContainer.new()
	bulb_badge.custom_minimum_size = Vector2(76, 76)
	bulb_badge.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var badge_style := StyleBoxFlat.new()
	badge_style.bg_color = Color(GOLD.r, GOLD.g, GOLD.b, 0.12)
	badge_style.border_color = Color(GOLD.r, GOLD.g, GOLD.b, 0.35)
	badge_style.set_border_width_all(1)
	badge_style.set_corner_radius_all(38)
	bulb_badge.add_theme_stylebox_override("panel", badge_style)
	var bulb_icon := TextureRect.new()
	bulb_icon.texture = _svg_texture(BULB_SVG)
	bulb_icon.custom_minimum_size = Vector2(46, 46)
	bulb_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	bulb_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bulb_icon.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	bulb_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bulb_badge.add_child(bulb_icon)
	stack.add_child(bulb_badge)

	stack.add_child(_label("Need a Hint?", 24, WHITE))
	stack.add_child(_label("Get a little help solving this puzzle.", 16, MUTED))
	stack.add_child(_label("+2 FREE HINTS", 22, GOLD))
	stack.add_child(_label("Watch a short rewarded video", 14, MUTED))

	_watch = Button.new()
	_watch.name = "WatchAdButton"
	_watch.text = "Watch Ad"
	_watch.custom_minimum_size = Vector2(0, 54)
	_watch.focus_mode = Control.FOCUS_NONE
	var hidden := Color(1, 1, 1, 0)
	_watch.add_theme_color_override("font_color", hidden)
	_watch.add_theme_color_override("font_hover_color", hidden)
	_watch.add_theme_color_override("font_pressed_color", hidden)
	_watch.add_theme_color_override("font_disabled_color", hidden)
	_watch.add_theme_stylebox_override("normal", _button_style(PURPLE, Color("9272ea")))
	_watch.add_theme_stylebox_override("hover", _button_style(Color("7652cc"), Color("ba9cff")))
	_watch.add_theme_stylebox_override("pressed", _button_style(Color("4c328f"), Color("a78bfa")))
	_watch.add_theme_stylebox_override("disabled", _button_style(Color("272d44"), Color("424b69")))
	_watch.pressed.connect(_on_watch_pressed)

	var watch_row := HBoxContainer.new()
	watch_row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	watch_row.alignment = BoxContainer.ALIGNMENT_CENTER
	watch_row.add_theme_constant_override("separation", 10)
	watch_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_watch_icon = TextureRect.new()
	_watch_icon.texture = _svg_texture(PLAY_SVG)
	_watch_icon.custom_minimum_size = Vector2(22, 22)
	_watch_icon.pivot_offset = Vector2(11, 11)
	_watch_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_watch_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_watch_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_watch_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	watch_row.add_child(_watch_icon)
	_watch_label = Label.new()
	_watch_label.text = "Watch Ad"
	_watch_label.add_theme_font_size_override("font_size", 17)
	_watch_label.add_theme_color_override("font_color", WHITE)
	_watch_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	watch_row.add_child(_watch_label)
	_watch.add_child(watch_row)
	stack.add_child(_watch)

	_status = _label("", 13, MUTED)
	_status.name = "Status"
	stack.add_child(_status)

	var later := Button.new()
	later.name = "MaybeLaterButton"
	later.text = "Maybe Later"
	later.custom_minimum_size = Vector2(0, 48)
	later.flat = true
	later.focus_mode = Control.FOCUS_NONE
	later.add_theme_color_override("font_color", MUTED)
	later.pressed.connect(func(): close_pressed.emit())
	stack.add_child(later)

	_layout()
	get_viewport().size_changed.connect(_layout)
	if not bool(get_meta("reduced_motion", false)):
		_panel.modulate.a = 0.0
		_panel.scale = Vector2(0.96, 0.96)
		var tween := create_tween().set_parallel(true)
		tween.tween_property(dim, "modulate:a", 1.0, 0.18)
		tween.tween_property(_panel, "modulate:a", 1.0, 0.24)
		tween.tween_property(_panel, "scale", Vector2.ONE, 0.24).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


func set_ad_ready(is_ready: bool) -> void:
	if _watch == null:
		return
	_stop_loading_animation()
	_busy = false
	_watch.disabled = false
	_watch.text = "Watch Ad" if is_ready else "Retry Ad"
	_watch_label.text = _watch.text
	_watch_icon.texture = _svg_texture(PLAY_SVG if is_ready else RETRY_SVG)
	_status.text = "" if is_ready else "Ad unavailable. Tap to retry loading."


func set_waiting(status_text: String = "Your puzzle will be waiting here.") -> void:
	if _watch == null:
		return
	_busy = true
	_watch.disabled = true
	_watch.text = "Loading…"
	_watch_label.text = "Loading rewarded video…"
	_watch_icon.texture = _svg_texture(SPINNER_SVG)
	_status.text = status_text
	_start_loading_animation()


func set_unavailable(message: String = "No reward was received. You can retry.") -> void:
	if _watch == null:
		return
	_stop_loading_animation()
	_busy = false
	_watch.disabled = false
	_watch.text = "Retry Ad"
	_watch_label.text = "Retry Ad"
	_watch_icon.texture = _svg_texture(RETRY_SVG)
	_status.text = message


func _start_loading_animation() -> void:
	_stop_loading_animation()
	if bool(get_meta("reduced_motion", false)) or _watch_icon == null:
		return
	_watch_icon.rotation = 0.0
	_loading_tween = create_tween().set_loops()
	_loading_tween.tween_property(_watch_icon, "rotation", TAU, 0.9)


func _stop_loading_animation() -> void:
	if _loading_tween != null and is_instance_valid(_loading_tween):
		_loading_tween.kill()
	_loading_tween = null
	if _watch_icon != null:
		_watch_icon.rotation = 0.0


func _on_watch_pressed() -> void:
	if _busy:
		return
	watch_ad_pressed.emit()


func _layout() -> void:
	if not is_instance_valid(_panel):
		return
	var viewport := get_viewport_rect().size
	_panel.custom_minimum_size.x = minf(480.0, viewport.x - 40.0)


func _label(value: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = value
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	return label


func _svg_texture(svg: String) -> Texture2D:
	var image := Image.new()
	if image.load_svg_from_buffer(svg.to_utf8_buffer(), 2.0) == OK:
		return ImageTexture.create_from_image(image)
	return null


func _panel_style() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color("101b32")
	style.border_color = Color("344766")
	style.set_border_width_all(1)
	style.set_corner_radius_all(24)
	style.shadow_color = Color(0.0, 0.0, 0.0, 0.35)
	style.shadow_size = 12
	style.anti_aliasing = true
	return style


func _button_style(fill: Color, border: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = border
	style.set_border_width_all(1)
	style.set_corner_radius_all(14)
	return style
