extends RefCounted
class_name LaserSimulator

const DIRS: Array[Vector2i] = [Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT, Vector2i.UP]
const MAX_STEPS := 256

static func trace(level: Dictionary) -> Dictionary:
	var objects: Dictionary = {}
	for item in level.get("objects", []):
		objects[_key(Vector2i(item.position[0], item.position[1]))] = item
	var active: Array = []
	for source in level.get("sources", []):
		active.append({"pos": Vector2i(source.position[0], source.position[1]), "dir": _direction(source.direction), "color": source.color})
	var seen := {}
	var beams: Array = []
	var lit := {}
	var step_count := 0
	var truncated := false
	while not active.is_empty():
		var next: Array = []
		for beam in active:
			if step_count >= MAX_STEPS:
				truncated = true
				break
			step_count += 1
			var pos: Vector2i = beam.pos + DIRS[beam.dir]
			if pos.x < 0 or pos.y < 0 or pos.x >= int(level.grid_size[0]) or pos.y >= int(level.grid_size[1]):
				continue
			var state := "%s:%d:%s" % [_key(pos), beam.dir, beam.color]
			if seen.has(state):
				continue
			seen[state] = true
			beams.append({"from": beam.pos, "to": pos, "color": beam.color})
			var obj: Dictionary = objects.get(_key(pos), {})
			var kind := str(obj.get("type", ""))
			if kind == "receiver":
				if beam.color == obj.get("color", "cyan"):
					lit[_key(pos)] = true
			elif kind == "obstacle":
				pass
			elif kind == "mirror":
				var reflected := _reflect(beam.dir, int(obj.get("rotation", 0)))
				if reflected >= 0:
					next.append({"pos": pos, "dir": reflected, "color": beam.color})
			elif kind == "splitter":
				next.append({"pos": pos, "dir": (beam.dir + 1) % 4, "color": beam.color})
				next.append({"pos": pos, "dir": (beam.dir + 3) % 4, "color": beam.color})
			elif kind == "filter":
				next.append({"pos": pos, "dir": beam.dir, "color": obj.get("color", beam.color)})
			elif kind == "portal":
				var pair: Vector2i = Vector2i(obj.get("pair_position", [pos.x, pos.y])[0], obj.get("pair_position", [pos.x, pos.y])[1])
				next.append({"pos": pair, "dir": beam.dir, "color": beam.color})
			else:
				next.append({"pos": pos, "dir": beam.dir, "color": beam.color})
		if truncated:
			break
		active = next
	var required := 0
	for obj in level.get("objects", []):
		if obj.type == "receiver": required += 1
	return {"beams": beams, "lit": lit, "won": required > 0 and lit.size() == required, "steps": step_count, "truncated": truncated}

static func _reflect(direction: int, rotation: int) -> int:
	# Even rotations are /, odd rotations are \\. Directions are right, down, left, up.
	if posmod(rotation, 2) == 0:
		return [3, 2, 1, 0][direction]
	return [1, 0, 3, 2][direction]

static func _direction(name: String) -> int:
	match name:
		"right": return 0
		"down": return 1
		"left": return 2
		"up": return 3
	return 0

static func _key(p: Vector2i) -> String:
	return "%d,%d" % [p.x, p.y]
