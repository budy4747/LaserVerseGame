extends Control
## Reference-inspired, resolution-independent victory dialog for Godot 4.
signal next_pressed
signal replay_pressed
signal home_pressed

const CYAN = Color("42eaff")
const PURPLE = Color("a56aff")
const GOLD = Color("ffd43b")
const WHITE = Color("f4f8ff")
const MUTED = Color("b8c9e3")
const DESIGN = Vector2(400, 500)
var result: Dictionary = {}
var reduced_motion := false
var _campaign_complete := false
var _action_locked := false
var _panel: Control
var _dim: ColorRect
var _buttons: Array[Button] = []
var _reveal := 1.0
var _font: Font

func configure(data: Dictionary) -> void:
	result = data.duplicate(true)
	reduced_motion = bool(result.get("reduced_motion", false))
	_campaign_complete = bool(result.get("campaign_complete", false))
	if is_node_ready():
		_refresh_buttons()
		_panel.queue_redraw()
		_layout()

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_font = ThemeDB.fallback_font
	_dim = ColorRect.new()
	_dim.name = "Dim"
	_dim.color = Color(0.015, 0.035, 0.10, 0.91)
	add_child(_dim)
	_dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_dim.mouse_filter = Control.MOUSE_FILTER_STOP
	_panel = Control.new()
	_panel.name = "VictoryPanel"
	_panel.size = DESIGN
	_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_panel)
	_panel.draw.connect(_draw_panel)
	_make_button("Replay", Rect2(20, 414, 100, 48), "replay_pressed", false)
	_make_button("Next Level  »", Rect2(130, 410, 140, 56), "next_pressed", true)
	_make_button("Home", Rect2(280, 414, 100, 48), "home_pressed", false)
	_refresh_buttons()
	_layout()
	resized.connect(_layout)
	get_viewport().size_changed.connect(_layout)
	if not reduced_motion:
		_panel.modulate.a = 0.0
		_reveal = 0.0
		var tween := create_tween().set_parallel(true)
		tween.tween_property(_panel, "modulate:a", 1.0, 0.25)
		tween.tween_method(_animate_stars, 0.0, 1.0, 0.65)

func _animate_stars(value: float) -> void:
	_reveal = value
	_panel.queue_redraw()

func _refresh_buttons() -> void:
	if _buttons.size() != 3:
		return
	var has_next := not _campaign_complete and bool(result.get("has_next", false))
	_buttons[1].visible = has_next
	_buttons[0].position = Vector2(20, 414) if has_next else Vector2(45, 414)
	_buttons[2].position = Vector2(280, 414) if has_next else Vector2(215, 414)
	_buttons[0].size.x = 100 if has_next else 140
	_buttons[2].size.x = 100 if has_next else 140

func _layout() -> void:
	if not is_instance_valid(_panel):
		return
	var safe: Vector4 = result.get("safe_insets", Vector4.ZERO)
	var rect := calculate_dialog_rect(size, safe, DESIGN.y)
	var factor := minf(rect.size.x / DESIGN.x, rect.size.y / DESIGN.y)
	_panel.scale = Vector2.ONE * factor
	_panel.position = rect.position + (rect.size - DESIGN * factor) * 0.5

static func calculate_dialog_rect(viewport: Vector2, safe: Vector4, _content_height: float) -> Rect2:
	var origin := Vector2(maxf(0.0, safe.x), maxf(0.0, safe.y))
	var usable := viewport - origin - Vector2(maxf(0.0, safe.z), maxf(0.0, safe.w))
	var available := Vector2(maxf(1.0, usable.x - 16.0), maxf(1.0, usable.y - 24.0))
	var factor := minf(minf(available.x / DESIGN.x, available.y / DESIGN.y), 1.6)
	var extent := DESIGN * factor
	return Rect2(origin + (usable - extent) * 0.5, extent)

func _style(fill: Color, border: Color, radius: int, width: int = 1) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = fill
	s.border_color = border
	s.set_corner_radius_all(radius)
	s.set_border_width_all(width)
	s.anti_aliasing = true
	return s

func _rounded(rect: Rect2, fill: Color, border: Color, radius: int, width: int = 1) -> void:
	_panel.draw_style_box(_style(fill, border, radius, width), rect)

func _neon(rect: Rect2, fill: Color, radius: int) -> void:
	for i in range(7, 0, -1):
		var glow := _style(Color.TRANSPARENT, Color(0.15, 0.55, 1.0, 0.025), radius + i, 2)
		_panel.draw_style_box(glow, rect.grow(float(i)))
	_rounded(rect, fill, Color("6379ed"), radius, 2)
	_panel.draw_line(rect.position + Vector2(radius, 1), rect.position + Vector2(rect.size.x - radius, 1), CYAN, 2, true)
	_panel.draw_line(rect.end - Vector2(rect.size.x - radius, 1), rect.end - Vector2(radius, 1), PURPLE, 2, true)

func _text(value: String, center: Vector2, font_size: int, color: Color = WHITE, max_width: float = 370.0) -> void:
	var fs := font_size
	while fs > 10 and _font.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > max_width:
		fs -= 1
	var w := _font.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	_panel.draw_string(_font, Vector2(center.x - w * 0.5, center.y + (_font.get_ascent(fs) - _font.get_descent(fs)) * 0.5), value, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, color)

func _star(center: Vector2, radius: float, earned: bool) -> void:
	var points := PackedVector2Array()
	for i in range(10):
		var a := -PI / 2.0 + i * PI / 5.0
		points.append(center + Vector2(cos(a), sin(a)) * radius * (1.0 if i % 2 == 0 else 0.48))
	if earned:
		for i in range(10):
			var triangle := PackedVector2Array([center, points[i], points[(i + 1) % 10]])
			_panel.draw_colored_polygon(triangle, Color("fff09a") if i % 2 == 0 else Color("ffb900"))
	else:
		_panel.draw_colored_polygon(points, Color("182c49"))
	points.append(points[0])
	_panel.draw_polyline(points, Color("ffe66b") if earned else Color("52617e"), 2.0, true)

func _draw_panel() -> void:
	_text("LaserVerse", Vector2(200, 24), 28, CYAN)
	_neon(Rect2(5, 51, 390, 440), Color("081831"), 28)
	_text("Campaign Complete!" if _campaign_complete else "Level Complete!", Vector2(200, 84), 30)
	_neon(Rect2(120, 108, 160, 34), Color("11264a"), 17)
	_text("Level %d" % int(result.get("level_id", 1)), Vector2(200, 125), 21)
	_text("World %d  •  %s" % [int(result.get("world_id", 1)), str(result.get("world_name", ""))], Vector2(200, 158), 15, MUTED)
	var stars := clampi(int(result.get("stars", 0)), 0, 3)
	for i in range(3):
		_star(Vector2(124 + i * 76, 208), 29, i < stars and _reveal >= float(i + 1) / 3.0)
	_neon(Rect2(20, 252, 360, 66), Color("102344"), 13)
	for x in [140, 260]:
		_panel.draw_line(Vector2(x, 264), Vector2(x, 306), Color("304d79"), 1.0, true)
	var moves := int(result.get("moves_used", result.get("moves", result.get("move_count", 0))))
	var limit := int(result.get("move_limit", 0))
	_text("Moves", Vector2(80, 270), 13, MUTED)
	_text("%d / %d" % [moves, limit] if limit > 0 else str(moves), Vector2(80, 296), 22, WHITE, 112)
	_text("Best", Vector2(200, 270), 13, MUTED)
	_text(str(result.get("best_moves", moves)), Vector2(200, 296), 22)
	_text("Stars", Vector2(320, 270), 13, GOLD)
	_text("%d/3" % stars, Vector2(320, 296), 22)
	_rounded(Rect2(20, 328, 360, 64), Color("0d203e"), Color("29456e"), 12)
	var completed := maxi(0, int(result.get("completed_count", 0)))
	var total := maxi(1, int(result.get("total_levels", 500)))
	_text("Campaign Progress", Vector2(109, 343), 13, WHITE, 170)
	_text("%d / %d" % [completed, total], Vector2(321, 343), 13, WHITE, 100)
	_rounded(Rect2(33, 360, 334, 12), Color("07152c"), Color("2876ac"), 6)
	var fill := 332.0 * clampf(float(completed) / float(total), 0.0, 1.0)
	if fill > 0.0:
		_rounded(Rect2(34, 361, fill, 10), Color("a347f5"), Color.TRANSPARENT, 5, 0)
	var note := str(result.get("achievement", ""))
	if note.is_empty() and bool(result.get("new_record", false)):
		note = "New personal best!"
	if not note.is_empty():
		_text(note, Vector2(200, 400), 11, GOLD)
	elif stars < 3:
		_text(str(result.get("replay_message", "")), Vector2(200, 400), 11, MUTED)
	if _campaign_complete:
		_text("%d total stars" % int(result.get("total_stars", 0)), Vector2(200, 477), 12, GOLD)

func _make_button(caption: String, rect: Rect2, action: String, primary: bool) -> void:
	var b := Button.new()
	b.name = "ReplayButton" if action == "replay_pressed" else "NextButton" if action == "next_pressed" else "HomeButton"
	b.text = caption
	b.position = rect.position
	b.size = rect.size
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", 17 if primary else 15)
	b.add_theme_color_override("font_color", WHITE)
	b.add_theme_stylebox_override("normal", _style(Color("1558b8") if primary else Color("102344"), CYAN if primary else PURPLE, 13, 2))
	b.add_theme_stylebox_override("hover", _style(Color("236ee0"), CYAN, 13, 2))
	b.add_theme_stylebox_override("pressed", _style(Color("392c91"), PURPLE, 13, 2))
	if primary:
		var shader := Shader.new()
		shader.code = "shader_type canvas_item; void fragment(){ vec4 c = COLOR; vec3 g = mix(vec3(0.0,0.85,1.0),vec3(0.48,0.15,0.94),UV.x); COLOR = vec4(mix(c.rgb,g,0.28*(1.0-c.r)),c.a); }"
		var mat := ShaderMaterial.new()
		mat.shader = shader
		b.material = mat
	b.pressed.connect(_on_action.bind(action))
	_panel.add_child(b)
	_buttons.append(b)

func _on_action(action: String) -> void:
	if _action_locked:
		return
	_action_locked = true
	for b in _buttons:
		b.disabled = true
	if not reduced_motion:
		var tween := create_tween().set_parallel(true)
		tween.tween_property(_panel, "modulate:a", 0.0, 0.16)
		tween.tween_property(_dim, "modulate:a", 0.0, 0.16)
		await tween.finished
	match action:
		"next_pressed": next_pressed.emit()
		"replay_pressed": replay_pressed.emit()
		"home_pressed": home_pressed.emit()
