extends RefCounted
## Screen-space pixel silhouettes for defensive qi and reflected force.
const HEAD := preload("res://assets/sprites/enhanced/S10-dragon-qi-head.png")
const PALETTE_DRAGON := [Color("#271936"), Color("#624275"), Color("#BA814B"), Color("#FFE09A")]
const BLOOD_INK := preload("res://assets/sprites/enhanced/E-vfx-fy-blood-ink-guard.png")
const PALETTE_BLOOD := [Color("#1A1216"), Color("#7E2A33"), Color("#B0403F"), Color("#E8E2D6")]
const BLOOD_ACCENT := Color("#C8A24B")
static var _stamps: Dictionary = {}
const PALETTE_INK := [Color("#292529"), Color("#5A4842"), Color("#A87952"), Color("#E9C993")]

static func colors(config: Dictionary, dragon: bool) -> Array[Color]:
	var fallback: Array = PALETTE_DRAGON if dragon else (PALETTE_BLOOD if config.get("guard_style") == "blood_ink_veil" else PALETTE_INK)
	var palette: Dictionary = config.get("defense_palette", {})
	var out: Array[Color] = []
	for i in 4:
		out.append(Color.from_string(str(palette.get(["shadow", "body", "edge", "light"][i], "")), fallback[i]))
	return out

static func guard(canvas: CanvasItem, center: Vector2, scale: float, face: int, tick: int, front: bool, style: String, cols: Array[Color], strength: float, meter: float) -> void:
	var unit := maxf(1.0, 2.0 * scale)
	var dragon := style == "dragon_qi_barrier"
	if style in ["frost", "baixiang"]:
		_ice_wall(canvas, center, unit, face, front, cols, strength, meter, style == "baixiang")
		return
	if not front:
		var back := Vector2(-30, 22) * Vector2(face, 1)
		_stroke(canvas, center + back * scale, unit, face, [Vector2(-7, -22), Vector2(-19, -12), Vector2(-21, 3), Vector2(-12, 19), Vector2(4, 24), Vector2(20, 19)], cols[0], 4.0, strength * 0.7)
		return
	if dragon:
		for row in 9:
			var y := float(row * 7 - 28)
			var x := 12.0 + sin(float(row) * PI / 8) * 13.0
			for band in 3:
				if meter < 0.35 and (row + band * 3) % 5 == 0:
					continue
				var scale_pos := Vector2(x + float(band * 5 - 8), y + (float(band % 2) - 0.5) * 4.0)
				_scale(canvas, center, unit, face, scale_pos, cols, strength * (0.92 - band * 0.12), row in [0, 4, 8] and band == 2)
		var spine: Array[Vector2] = [Vector2(-18, 24), Vector2(-8, 26), Vector2(8, 22), Vector2(21, 13), Vector2(25, 1), Vector2(22, -11), Vector2(14, -20), Vector2(13, -25), Vector2(20, -33)]
		_stroke(canvas, center, unit, face, spine, cols[0], 4.0, strength)
		_stroke(canvas, center, unit, face, spine, cols[2], 1.5, strength)
		_head(canvas, center + Vector2(20.0 * face, -32.0) * unit, unit * 0.62, face, strength * 0.92)
	elif style == "blood_ink_veil":
		_draw_blood_atlas(canvas, center, unit, face, 3, strength)
		for i in 7:
			var u := fposmod(float(i) / 7.0 + float(tick) / 112.0, 1.0)
			var p := center + Vector2(face * (18 + i % 4 * 6), 31.0 - u * 66.0) * unit
			var tint := BLOOD_ACCENT if i == 0 else cols[2]
			canvas.draw_rect(Rect2(p.round(), Vector2(2, 1) * unit), Color(tint, sin(u * PI) * strength * 0.48))
	else:
		_ink_edge(canvas, center, unit, face, cols, strength)

static func parry(canvas: CanvasItem, center: Vector2, scale: float, face: int, t: float, config: Dictionary) -> void:
	var dragon := str(config.get("parry_style", "")) == "dragon_scale_qi_wall"
	var cols := colors(config, dragon)
	var e := 1.0 - pow(1.0 - t, 2.0)
	var opacity := 1.0 - smoothstep(0.38, 1.0, t)
	var unit := maxf(1.0, 2.0 * scale)
	if config.get("parry_style", "") == "frost_mirror":
		_ice_wall(canvas, center + Vector2(24.0 * e * face, 0.0) * unit, unit * (1.0 + e * 0.44), face, true, cols, opacity, 1.0 - t, str(config.get("guard_style")) == "baixiang")
	elif dragon:
		var p := center + Vector2((3.0 + 45.0 * e) * face, -9.0 - 7.0 * e) * unit
		for n in 8:
			var offset := Vector2(-7.0 * n, sin(n * 0.67 + e * 3.0) * (5.0 + n * 1.6))
			_scale(canvas, p, unit * 1.4, face, offset, cols, opacity * (1.0 - n * 0.09), n % 2 == 0)
		_head(canvas, p, unit * (1.12 + 0.25 * e), face, opacity)
	elif config.get("parry_style", "") == "reversal_ward":
		var point := center + Vector2((8.0 + 17.0 * e) * face, 0) * unit
		_draw_blood_atlas(canvas, point, unit * (1.0 + e * 0.46), face, 6 + mini(5, int(t * 6.0)), opacity)
		var cross := [Vector2(9, 6), Vector2(28, 0), Vector2(45, 3) + e * Vector2(15, 0)]
		_stroke(canvas, point, unit, face, cross, cols[2], 5.0, opacity)
		_stroke(canvas, point, unit, face, cross, cols[3], 1.0, opacity)
	else:
		_ink_edge(canvas, center, unit * (1.0 + e * 0.55), face, cols, opacity)
	splinters(canvas, center, scale, face, t, cols, true)

static func crack(canvas: CanvasItem, center: Vector2, scale: float, face: int, t: float, config: Dictionary) -> void:
	var unit := maxf(1.0, scale * 2.0)
	var cols := colors(config, config.get("guard_style") == "dragon_qi_barrier")
	var opacity := 1.0 - smoothstep(0.25, 0.92, t)
	var fissure := [Vector2(-15, 3), Vector2(-5, 1), Vector2(2, 2), Vector2(10, -4), Vector2(18, -3), Vector2(28, -7)]
	_stroke(canvas, center, unit, face, fissure, cols[0], 3.0, opacity)
	_stroke(canvas, center, unit, face, fissure, cols[2], 1.0, opacity)
	_stroke(canvas, center, unit, face, [Vector2(2, 2), Vector2(10, 6), Vector2(18, 5), Vector2(22, 9)], cols[1], 2.0, opacity)

static func splinters(canvas: CanvasItem, center: Vector2, scale: float, face: int, t: float, cols: Array[Color], heavy: bool) -> void:
	var unit := maxf(1.0, scale * 2.0)
	var opacity := 1.0 - t
	for i in (11 if heavy else 6):
		var spread := float(i) - (5.0 if heavy else 2.5)
		var p := Vector2((7.0 + float(i % 4) * 4.0) * t * 3.0, spread * (2.6 + t * 5.0))
		var len := maxf(3.0, (5.0 + float(i % 3) * 2.0) * opacity)
		_poly(canvas, center, unit, face, [p, p + Vector2(len, -2), p + Vector2(len * 0.6, 1), p + Vector2(0, 2)], cols[2 + i % 2], opacity)

static func _ice_wall(canvas: CanvasItem, center: Vector2, unit: float, face: int, front: bool, cols: Array[Color], opacity: float, meter: float, serpent: bool) -> void:
	var side := 1.0 if front else -1.0
	for i in 11:
		if meter < 0.32 and i % 4 == 0:
			continue
		var y := float(i * 6 - 30)
		var x := side * (12.0 + 13.0 * sin(float(i) * PI / 10))
		var crest := Vector2(x, y - 8.0 - float(i % 3) * 2.0)
		var edge := Vector2(x + side * (7.0 + float(i % 2) * 3.0), y + 2.0)
		var foot := Vector2(x, y + 9.0)
		var inner := Vector2(x - side * 7.0, y + 3.0)
		_poly(canvas, center, unit, face, [crest, edge, foot, inner], cols[0], opacity * 0.9)
		_poly(canvas, center, unit, face, [crest, edge, foot, Vector2(x + side * 2.0, y)], cols[2], opacity * 0.78)
		_stroke(canvas, center, unit, face, [crest, Vector2(x, y + 1.0), foot], cols[3], 1.0, opacity * (0.94 if i % 4 == 0 else 0.62))
	if serpent and front:
		var trail: Array = []
		for i in 16:
			var u := float(i) / 15.0
			trail.append(Vector2(16.0 + sin(u * TAU * 1.4) * (10.0 + 6.0 * u), 32.0 - u * 66.0))
		_stroke(canvas, center, unit, face, trail, cols[3], 2.0, opacity)
		_stroke(canvas, center, unit, face, trail.slice(11), Color("#db525c"), 1.0, opacity)

static func _draw_blood_atlas(canvas: CanvasItem, center: Vector2, unit: float, face: int, cell: int, opacity: float) -> void:
	var crop := Rect2(Vector2(cell % 4, floori(cell / 4.0)) * 512.0, Vector2(512, 512))
	var size := Vector2(126, 126) * unit
	canvas.draw_set_transform(center.round(), 0.0, Vector2(face, 1))
	canvas.draw_texture_rect_region(BLOOD_INK, Rect2(-size * 0.5, size), crop, Color(1, 1, 1, opacity))
	canvas.draw_set_transform(Vector2.ZERO)

static func _ink_edge(canvas: CanvasItem, center: Vector2, unit: float, face: int, cols: Array[Color], opacity: float) -> void:
	var edge := [Vector2(9, 32), Vector2(25, 17), Vector2(30, -12), Vector2(15, -33)]
	_stroke(canvas, center, unit, face, edge, cols[0], 5.0, opacity)
	_stroke(canvas, center, unit, face, edge, cols[2], 2.0, opacity)

static func _scale(canvas: CanvasItem, center: Vector2, unit: float, face: int, at: Vector2, cols: Array[Color], opacity: float, glint: bool) -> void:
	_poly(canvas, center, unit, face, [at + Vector2(-5, -3), at + Vector2(3, -5), at + Vector2(7, -1), at + Vector2(3, 2), at + Vector2(-4, 3), at + Vector2(-6, 1)], cols[0], opacity)
	_poly(canvas, center, unit, face, [at + Vector2(-4, -2), at + Vector2(3, -4), at + Vector2(6, -1), at + Vector2(3, 1), at + Vector2(-3, 2)], cols[1], opacity)
	_stroke(canvas, center, unit, face, [at + Vector2(-4, -2), at + Vector2(3, -4), at + Vector2(6, -1)], cols[3 if glint else 2], 1.0, opacity)

static func _head(canvas: CanvasItem, center: Vector2, unit: float, face: int, opacity: float) -> void:
	var size := HEAD.get_size() * unit
	canvas.draw_set_transform(center.round(), 0.0, Vector2(face, 1))
	canvas.draw_texture_rect(HEAD, Rect2(-size * 0.5, size), false, Color(1.0, 1.0, 1.0, opacity))
	canvas.draw_set_transform(Vector2.ZERO)

static func _poly(canvas: CanvasItem, center: Vector2, unit: float, face: int, points: Array, color: Color, opacity: float) -> void:
	_draw_stamp(canvas, center, unit, face, points, 0, Color(color, color.a * opacity))

static func _stroke(canvas: CanvasItem, center: Vector2, unit: float, face: int, points: Array, color: Color, width: float, opacity: float) -> void:
	_draw_stamp(canvas, center, unit, face, points, maxi(1, roundi(width)), Color(color, color.a * opacity))

static func _draw_stamp(canvas: CanvasItem, center: Vector2, unit: float, face: int, points: Array, width: int, tint: Color) -> void:
	var pixels: Array[Vector2i] = []
	var low := Vector2i(4096, 4096)
	var high := -low
	for p: Vector2 in points:
		var v := Vector2i(p.round())
		pixels.append(v)
		low = low.min(v)
		high = high.max(v)
	var pad := Vector2i(width, width)
	low -= pad
	high += pad
	for i in pixels.size():
		pixels[i] -= low
	var key := str(width) + str(pixels)
	var stamp: Texture2D = _stamps.get(key)
	if stamp == null:
		var size := high - low + Vector2i.ONE
		var img := Image.create_empty(size.x, size.y, false, Image.FORMAT_RGBA8)
		if width == 0:
			_raster_fill(img, pixels)
		else:
			for i in pixels.size() - 1:
				_raster_line(img, pixels[i], pixels[i + 1], width)
		stamp = ImageTexture.create_from_image(img)
		if _stamps.size() >= 384:
			_stamps.erase(_stamps.keys()[0])
		_stamps[key] = stamp
	var size := stamp.get_size() * unit
	var origin := center.snapped(Vector2(unit, unit)) + Vector2(low.x * face, low.y) * unit
	var rect := Rect2(origin if face > 0 else origin - Vector2(size.x, 0), size)
	if face > 0:
		canvas.draw_texture_rect(stamp, rect, false, tint)
	else:
		canvas.draw_set_transform(origin, 0.0, Vector2(-1, 1))
		canvas.draw_texture_rect(stamp, Rect2(Vector2.ZERO, size), false, tint)
		canvas.draw_set_transform(Vector2.ZERO)

static func _raster_fill(img: Image, polygon: Array[Vector2i]) -> void:
	for y in img.get_height():
		var hooks: Array[float] = []
		for i in polygon.size():
			var a := polygon[i]
			var b := polygon[(i + 1) % polygon.size()]
			if (a.y > y) != (b.y > y):
				hooks.append(a.x + float(y - a.y) * (b.x - a.x) / (b.y - a.y))
		hooks.sort()
		for i in range(0, hooks.size() - 1, 2):
			for x in range(ceili(hooks[i]), floori(hooks[i + 1]) + 1):
				img.set_pixel(x, y, Color.WHITE)

static func _raster_line(img: Image, start: Vector2i, end: Vector2i, width: int) -> void:
	var delta := end - start
	var n := maxi(absi(delta.x), absi(delta.y))
	for j in n + 1:
		var t := float(j) / maxi(1, n)
		var p := Vector2i(Vector2(start).lerp(Vector2(end), t).round())
		for dy in width:
			for dx in width:
				img.set_pixelv(p + Vector2i(dx - width / 2, dy - width / 2), Color.WHITE)
