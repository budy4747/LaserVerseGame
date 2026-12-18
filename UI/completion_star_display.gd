extends HBoxContainer
## Reusable, font-independent three-star result display.

const GOLD := Color("ffd166")
const MUTED := Color("52617a")

var earned_stars := 0
var _stars: Array[Control] = []


class StarMark extends Control:
	var earned := false
	var star_color := Color("ffd166")
	var muted_color := Color("52617a")

	func _draw() -> void:
		var center := size * 0.5
		var radius := minf(size.x, size.y) * 0.43
		var points := PackedVector2Array()
		for i in 10:
			var angle := -PI * 0.5 + float(i) * PI / 5.0
			var r := radius if i % 2 == 0 else radius * 0.44
			points.append(center + Vector2(cos(angle), sin(angle)) * r)
		var line := PackedVector2Array(points)
		line.append(points[0])
		if earned:
			draw_polyline(line, Color(star_color, 0.14), 8.0, true)
			draw_colored_polygon(points, star_color)
			draw_polyline(line, Color("fff0b8"), 2.0, true)
		else:
			draw_polyline(line, muted_color, 2.0, true)


func configure(stars: int, animate: bool = false) -> void:
	earned_stars = clampi(stars, 0, 3)
	_build(animate)


func _ready() -> void:
	if _stars.is_empty():
		_build(false)


func _build(animate: bool) -> void:
	for child in get_children():
		remove_child(child)
		child.free()
	_stars.clear()
	alignment = BoxContainer.ALIGNMENT_CENTER
	add_theme_constant_override("separation", 18)
	for index in 3:
		var star := StarMark.new()
		star.name = "Star%d" % (index + 1)
		star.custom_minimum_size = Vector2(54, 54)
		star.earned = index < earned_stars
		star.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(star)
		_stars.append(star)
		if animate and star.earned:
			star.modulate.a = 0.0
			star.scale = Vector2(0.8, 0.8)
			var tween := create_tween()
			tween.tween_interval(0.12 * index)
			tween.set_parallel(true)
			tween.tween_property(star, "modulate:a", 1.0, 0.18)
			tween.tween_property(star, "scale", Vector2.ONE, 0.2).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
