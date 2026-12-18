extends RefCounted

const CYAN := Color("4beaff")

var host: Control
var safe_insets := Vector4.ZERO
var banner_reserved_height := 0.0


func gameplay_layout(viewport_size: Vector2) -> Dictionary:
	var safe_left := maxf(0.0, safe_insets.x)
	var safe_top := maxf(0.0, safe_insets.y)
	var safe_right := maxf(0.0, safe_insets.z)
	var safe_bottom := maxf(0.0, safe_insets.w)
	var width := maxf(1.0, viewport_size.x - safe_left - safe_right)
	var height := maxf(1.0, viewport_size.y - safe_top - safe_bottom)
	var horizontal_margin := clampf(width * 0.035, 14.0, 28.0)
	var top_margin := clampf(height * 0.018, 12.0, 26.0)
	var header_height := clampf(height * 0.105, 92.0, 132.0)
	var status_height := clampf(height * 0.044, 40.0, 56.0)
	var progress_height := clampf(height * 0.018, 16.0, 22.0)
	var header_rect := Rect2(safe_left + horizontal_margin, safe_top + top_margin, width - horizontal_margin * 2.0, header_height)
	var status_y := header_rect.end.y + 10.0
	var status_gap := clampf(width * 0.025, 12.0, 20.0)
	var world_width := width * 0.54
	var moves_width := width - horizontal_margin * 2.0 - status_gap - world_width
	var world_rect := Rect2(safe_left + horizontal_margin, status_y, world_width, status_height)
	var moves_rect := Rect2(world_rect.end.x + status_gap, status_y, moves_width, status_height)
	var progress_rect := Rect2(safe_left + horizontal_margin + 12.0, world_rect.end.y + 9.0, width - horizontal_margin * 2.0 - 24.0, progress_height)
	var board_top := progress_rect.end.y + 15.0
	var footer_height := clampf(height * 0.085, 78.0, 104.0)
	var footer_bottom := clampf(height * 0.02, 16.0, 28.0)
	var footer_y := safe_top + height - footer_height - footer_bottom
	var button_width := minf(190.0, width * 0.25)
	var button_gap := (width - horizontal_margin * 2.0 - button_width * 3.0) / 2.0
	var footer_rects: Array[Rect2] = []
	for slot in 3:
		footer_rects.append(Rect2(safe_left + horizontal_margin + slot * (button_width + button_gap), footer_y, button_width, footer_height))
	var board_bottom_reserve := viewport_size.y - (footer_y - 158.0)
	return {
		"header_rect": header_rect,
		"world_rect": world_rect,
		"moves_rect": moves_rect,
		"progress_rect": progress_rect,
		"board_top": board_top,
		"board_bottom_reserve": board_bottom_reserve,
		"footer_rects": footer_rects,
		"footer_top": footer_y,
		"horizontal_margin": horizontal_margin,
	}


func setup(root_control: Control) -> void:
	host = root_control


func add_button(label: String, y: float, callback: Callable, width: float = 440.0, height: float = 60.0) -> Button:
	var button := create_menu_button(label, callback)
	var margin := clampf(host.size.x * 0.035, 14.0, 28.0)
	var safe_width := maxf(1.0, host.size.x - safe_insets.x - safe_insets.z - margin * 2.0)
	width = minf(width, safe_width)
	button.name = "%sButton" % label.replace(" ", "")
	button.set_meta("responsive_menu_button", true)
	button.set_meta("layout_y_ratio", y / maxf(host.size.y, 1.0))
	button.set_meta("layout_width", width)
	button.set_meta("layout_height", height)
	var content_height := maxf(1.0, host.size.y - safe_insets.y - safe_insets.w)
	var button_y := clampf(safe_insets.y + float(button.get_meta("layout_y_ratio")) * content_height, safe_insets.y, host.size.y - safe_insets.w - height)
	button.position = Vector2(safe_insets.x + (host.size.x - safe_insets.x - safe_insets.z - width) * 0.5, button_y)
	button.size = Vector2(width, height)
	host.add_child(button)
	return button


func create_menu_button(label: String, callback: Callable) -> Button:
	var button := Button.new()
	button.text = label
	button.custom_minimum_size = Vector2(0, 60)
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.add_theme_font_size_override("font_size", 25)
	button.add_theme_color_override("font_color", Color.WHITE)
	button.add_theme_color_override("font_hover_color", CYAN)
	button.add_theme_stylebox_override("normal", _style(Color("09204b"), Color("147cff"), 9.0, Color("005cff")))
	button.add_theme_stylebox_override("hover", _style(Color("12366c"), CYAN, 9.0, Color("00aaff")))
	button.add_theme_stylebox_override("pressed", _style(Color("164b88"), Color("b8f8ff"), 9.0, Color("008cff")))
	button.add_theme_stylebox_override("disabled", _style(Color("111e39"), Color("344b68"), 9.0, Color("001d45")))
	button.pressed.connect(callback)
	return button


func add_game_back_button(callback: Callable, layout: Dictionary = {}) -> Button:
	var button := Button.new()
	button.text = "‹"
	var header: Rect2 = layout.get("header_rect", Rect2(12, 12, host.size.x - 24, 120))
	var button_size := minf(64.0, header.size.y * 0.52)
	button.position = Vector2(header.position.x + 12.0, header.position.y + (header.size.y - button_size) * 0.5)
	button.size = Vector2(button_size, button_size)
	button.name = "BackButton"
	button.add_theme_font_size_override("font_size", 40)
	button.add_theme_color_override("font_color", Color.WHITE)
	button.add_theme_color_override("font_hover_color", CYAN)
	button.add_theme_stylebox_override("normal", _style(Color("182643"), Color("354d74"), 18.0, Color("172b4b")))
	button.add_theme_stylebox_override("hover", _style(Color("223555"), Color("5d83b3"), 18.0, Color("1b365e")))
	button.add_theme_stylebox_override("pressed", _style(Color("101b30"), Color("72cfff"), 18.0, Color("102541")))
	button.focus_mode = Control.FOCUS_NONE
	button.pressed.connect(callback)
	host.add_child(button)
	return button


func add_top_button(label: String, callback: Callable, layout: Dictionary = {}) -> Button:
	var button := Button.new()
	button.text = label
	var header: Rect2 = layout.get("header_rect", Rect2(12, 12, host.size.x - 24, 120))
	var button_size := minf(64.0, header.size.y * 0.52)
	button.position = Vector2(header.end.x - button_size - 12.0, header.position.y + (header.size.y - button_size) * 0.5)
	button.size = Vector2(button_size, button_size)
	button.name = "PauseButton"
	button.add_theme_font_size_override("font_size", 26)
	button.add_theme_color_override("font_color", Color.WHITE)
	button.add_theme_stylebox_override("normal", _style(Color("182643"), Color("354d74"), 18.0, Color("172b4b")))
	button.add_theme_stylebox_override("hover", _style(Color("223555"), Color("5d83b3"), 18.0, Color("1b365e")))
	button.add_theme_stylebox_override("pressed", _style(Color("101b30"), Color("72cfff"), 18.0, Color("102541")))
	button.focus_mode = Control.FOCUS_NONE
	button.pressed.connect(callback)
	host.add_child(button)
	return button


func add_footer_button(label: String, slot: int, callback: Callable, layout: Dictionary = {}) -> Button:
	var button := Button.new()
	var footer_rect: Rect2
	if layout.has("footer_rects"):
		footer_rect = layout.footer_rects[clampi(slot, 0, layout.footer_rects.size() - 1)]
	else:
		var button_width := minf(190.0, host.size.x * 0.25)
		var gap := (host.size.x - button_width * 3.0) / 2.0
		footer_rect = Rect2(slot * (button_width + gap), host.size.y - 112.0, button_width, 88.0)
	var parts := label.split("\n", false)
	button.text = parts[1] if parts.size() > 1 else label
	button.name = button.text
	button.position = footer_rect.position
	button.size = footer_rect.size
	var hidden_button_text := Color(1.0, 1.0, 1.0, 0.0)
	button.add_theme_color_override("font_color", hidden_button_text)
	button.add_theme_color_override("font_hover_color", hidden_button_text)
	button.add_theme_color_override("font_pressed_color", hidden_button_text)
	button.add_theme_color_override("font_focus_color", hidden_button_text)
	button.add_theme_color_override("font_disabled_color", hidden_button_text)
	var is_hint_button := slot == 2
	var button_bg := Color("453375") if is_hint_button else Color("182643")
	var button_border := Color("8060bc") if is_hint_button else Color("354d74")
	button.add_theme_stylebox_override("normal", _style(button_bg, button_border, 18.0, Color("34265a") if is_hint_button else Color("172b4b")))
	button.add_theme_stylebox_override("hover", _style(button_bg.lightened(0.10), button_border.lightened(0.15), 18.0, Color("453375") if is_hint_button else Color("1b365e")))
	button.add_theme_stylebox_override("pressed", _style(button_bg.darkened(0.20), button_border, 18.0, Color("251d42") if is_hint_button else Color("102541")))
	button.focus_mode = Control.FOCUS_NONE
	var icon := Label.new()
	icon.text = parts[0] if not parts.is_empty() else "•"
	icon.position = Vector2(0, 2)
	icon.size = Vector2(footer_rect.size.x, footer_rect.size.y * 0.48)
	icon.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	icon.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	icon.add_theme_font_size_override("font_size", 27)
	icon.add_theme_color_override("font_color", Color("ffe2a0") if is_hint_button else Color("e1edff"))
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	button.add_child(icon)
	var caption := Label.new()
	caption.text = parts[1] if parts.size() > 1 else label
	caption.position = Vector2(0, footer_rect.size.y * 0.48)
	caption.size = Vector2(footer_rect.size.x, footer_rect.size.y * 0.42)
	caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	caption.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	caption.add_theme_font_size_override("font_size", 17)
	caption.add_theme_color_override("font_color", Color.WHITE)
	caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
	button.add_child(caption)
	button.pressed.connect(callback)
	host.add_child(button)
	return button


func relayout_gameplay_controls(layout: Dictionary) -> void:
	var header: Rect2 = layout.header_rect
	var button_size := minf(64.0, header.size.y * 0.52)
	for child in host.get_children():
		if not child is Button:
			continue
		match child.name:
			"BackButton":
				child.position = Vector2(header.position.x + 12.0, header.position.y + (header.size.y - button_size) * 0.5)
				child.size = Vector2(button_size, button_size)
			"PauseButton":
				child.position = Vector2(header.end.x - button_size - 12.0, header.position.y + (header.size.y - button_size) * 0.5)
				child.size = Vector2(button_size, button_size)
			"Undo", "Restart", "Hint":
				var slot := 0
				if child.name == "Restart":
					slot = 1
				elif child.name == "Hint":
					slot = 2
				var footer_rect: Rect2 = layout.footer_rects[slot]
				child.position = footer_rect.position
				child.size = footer_rect.size
				child.get_child(0).size = Vector2(footer_rect.size.x, footer_rect.size.y * 0.48)
				child.get_child(1).position.y = footer_rect.size.y * 0.48
				child.get_child(1).size = Vector2(footer_rect.size.x, footer_rect.size.y * 0.42)


func relayout_non_game_controls() -> void:
	var margin := clampf(host.size.x * 0.035, 14.0, 28.0)
	var bottom_reserve := safe_insets.w + maxf(0.0, banner_reserved_height)
	var content_height := maxf(1.0, host.size.y - safe_insets.y - bottom_reserve)
	for child in host.get_children():
		if child.has_meta("responsive_menu_button"):
			var width := minf(float(child.get_meta("layout_width")), host.size.x - safe_insets.x - safe_insets.z - margin * 2.0)
			var height := minf(float(child.get_meta("layout_height")), maxf(48.0, content_height * 0.085))
			child.size = Vector2(width, height)
			var button_y := clampf(safe_insets.y + float(child.get_meta("layout_y_ratio")) * content_height, safe_insets.y, host.size.y - bottom_reserve - height)
			child.position = Vector2(safe_insets.x + (host.size.x - safe_insets.x - safe_insets.z - width) * 0.5, button_y)
		elif child.has_meta("responsive_scroll"):
			child.position = Vector2(margin + safe_insets.x, host.size.y * 0.152 + safe_insets.y)
			child.size = Vector2(host.size.x - margin * 2.0 - safe_insets.x - safe_insets.z, maxf(120.0, host.size.y * 0.82 - safe_insets.y - bottom_reserve))


func _style(color: Color, outline: Color = Color("315377"), radius: float = 20.0, glow: Color = Color("005cff")) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.corner_radius_top_left = int(radius)
	style.corner_radius_top_right = int(radius)
	style.corner_radius_bottom_left = int(radius)
	style.corner_radius_bottom_right = int(radius)
	style.border_color = outline
	style.set_border_width_all(2)
	style.shadow_color = Color(glow, 0.58)
	style.shadow_size = 7
	style.shadow_offset = Vector2.ZERO
	style.anti_aliasing = true
	return style
