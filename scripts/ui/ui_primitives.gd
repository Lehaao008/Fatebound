class_name UIPrimitives
extends RefCounted
## 「暗金玄玉 × 像素石刻」程序化像素雕刻原语库（零抗锯齿斜线）：
## 1) 启动烘焙 TEXTURE_FILTER_NEAREST 像素纹理图集（暗金回纹/云雷纹角花、玄玉石碑微粒底纹、古铜铆钉、朱砂篆印斑驳底、金石菱花扣）；
## 2) 全面采用 2px 整像素阶梯切角（Pixel-Stepped Bevel）+ #0A0B12 像素墨线描边；
## 3) 统一提供像素深墨硬投影与仙侠书法描边排版原语。

const T = preload("res://scripts/ui/ui_theme_tokens.gd")

static var _atlas_ready := false
static var _tex_jade_grain: ImageTexture
static var _tex_corner: Array[ImageTexture] = []      # [TL, TR, BL, BR] 暗金回纹
static var _tex_corner_lit: Array[ImageTexture] = []  # [TL, TR, BL, BR] 鎏金激活回纹
static var _tex_rivet: ImageTexture
static var _tex_rivet_lit: ImageTexture
static var _tex_seal_speckle: ImageTexture
static var _tex_rule_jewel: ImageTexture

const _CORNER_PATTERN := [
	"....OOOOOOOOOO",
	"....OLLLLLLLLG",
	"..OOOGGGGGGGGM",
	"..OLLMOOOOOOOO",
	"OOGMMO........",
	"OLGMO.OOOOOO..",
	"OLGMO.OGGGGO..",
	"OLGMO.OG..GO..",
	"OLGMO.OG.OGO..",
	"OLGMO.OGOO.O..",
	"OLGMO.OG......",
	"OLGMO.OO......",
	"OLGMO.........",
	"OGGMO.........",
]

const _RIVET_PATTERN := [
	".OOOO.",
	"OLGGMO",
	"OGGMDO",
	"OGMDDO",
	"OMDDDO",
	".OOOO.",
]

const _JEWEL_PATTERN := [
	".....OO.....",
	"....OLLO....",
	"...OLGGLO...",
	"..OLGLLGLO..",
	".OOGGLLGGOO.",
	".OOGGGGGGOO.",
	"..OOGGGGOO..",
	"...OOGGOO...",
	"....OOOO....",
	".....OO.....",
]

## 预烘焙像素雕刻图集（幂等，零磁盘资产依赖）
static func ensure_pixel_atlas() -> void:
	if _atlas_ready:
		return
	_atlas_ready = true
	_tex_jade_grain = _bake_jade_grain_texture()
	_tex_corner = _bake_corner_variants(false)
	_tex_corner_lit = _bake_corner_variants(true)
	_tex_rivet = _bake_pattern_texture(_RIVET_PATTERN, {
		"O": T.PIXEL_OUTLINE,
		"D": T.BRONZE_DARK,
		"M": T.BRONZE_MID,
		"G": T.BRONZE_LIGHT,
		"L": T.BRONZE_SPEC,
	})
	_tex_rivet_lit = _bake_pattern_texture(_RIVET_PATTERN, {
		"O": T.PIXEL_OUTLINE,
		"D": T.BRONZE_MID,
		"M": T.ACCENT_GOLD,
		"G": T.ACCENT_GOLD_BRIGHT,
		"L": Color("#FFF4CC"),
	})
	_tex_seal_speckle = _bake_seal_speckle_texture()
	_tex_rule_jewel = _bake_pattern_texture(_JEWEL_PATTERN, {
		"O": T.PIXEL_OUTLINE,
		"G": T.ACCENT_GOLD,
		"L": T.ACCENT_GOLD_BRIGHT,
	})

static func _bake_pattern_texture(rows: Array, palette: Dictionary, flip_x: bool = false, flip_y: bool = false) -> ImageTexture:
	var h := rows.size()
	var w := str(rows[0]).length()
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.0, 0.0, 0.0, 0.0))
	for y in h:
		var row_str: String = str(rows[y])
		for x in w:
			var ch := row_str.substr(x, 1)
			if palette.has(ch):
				var dx := (w - 1 - x) if flip_x else x
				var dy := (h - 1 - y) if flip_y else y
				img.set_pixel(dx, dy, palette[ch])
	return ImageTexture.create_from_image(img)

static func _bake_corner_variants(lit: bool) -> Array[ImageTexture]:
	var pal := {
		"O": T.PIXEL_OUTLINE,
		"M": T.BRONZE_MID if not lit else T.ACCENT_GOLD,
		"G": T.ACCENT_GOLD if not lit else T.ACCENT_GOLD_BRIGHT,
		"L": T.ACCENT_GOLD_BRIGHT if not lit else Color("#FFF3C8"),
	}
	return [
		_bake_pattern_texture(_CORNER_PATTERN, pal, false, false), # TL
		_bake_pattern_texture(_CORNER_PATTERN, pal, true, false),  # TR
		_bake_pattern_texture(_CORNER_PATTERN, pal, false, true),  # BL
		_bake_pattern_texture(_CORNER_PATTERN, pal, true, true),   # BR
	]

static func _bake_jade_grain_texture() -> ImageTexture:
	var sz := 32
	var img := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.0, 0.0, 0.0, 0.0))
	# 确定性 2px 像素玄玉石刻微粒与水平石脉（叠加在碑面之上，克制不抢字）
	for by in range(0, sz, 2):
		for bx in range(0, sz, 2):
			var h: int = int((bx * 73856093) ^ (by * 19349663) ^ 0x5A3C19) & 0xFF
			var col := Color(0.0, 0.0, 0.0, 0.0)
			if by % 8 == 0 and (h & 3) == 0:
				col = Color(0.22, 0.31, 0.35, 0.16) # 淡玄玉石脉
			elif h < 28:
				col = Color(0.02, 0.03, 0.04, 0.24) # 细石刻凹点
			elif h > 236:
				col = Color(0.32, 0.42, 0.45, 0.13) # 玉石微光点
			elif (bx + by) % 16 == 0 and (h & 7) == 1:
				col = Color(0.84, 0.66, 0.29, 0.07) # 极微金砂星点
			if col.a > 0.0:
				for oy in 2:
					for ox in 2:
						img.set_pixel(bx + ox, by + oy, col)
	return ImageTexture.create_from_image(img)

static func _bake_seal_speckle_texture() -> ImageTexture:
	var sz := 24
	var img := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.0, 0.0, 0.0, 0.0))
	# 朱砂篆印斑驳金石印泥质感（叠加于红印之上：轻微缺口与印泥明暗）
	for y in sz:
		for x in sz:
			var h: int = int((x * 1664525 + y * 1013904223) ^ (x * y * 37)) & 0xFF
			var edge := (x <= 2 or x >= sz - 3 or y <= 2 or y >= sz - 3)
			if edge and h < 42:
				img.set_pixel(x, y, Color(0.05, 0.02, 0.02, 0.34)) # 石印崩边斑驳
			elif h > 230:
				img.set_pixel(x, y, Color(1.0, 0.85, 0.72, 0.16))  # 印泥浅斑
			elif h < 18:
				img.set_pixel(x, y, Color(0.18, 0.03, 0.02, 0.24)) # 深朱砂颗粒
	return ImageTexture.create_from_image(img)

static func _snap_rect(rect: Rect2) -> Rect2:
	var x0 := floorf(rect.position.x)
	var y0 := floorf(rect.position.y)
	var x1 := ceilf(rect.end.x)
	var y1 := ceilf(rect.end.y)
	return Rect2(x0, y0, maxf(0.0, x1 - x0), maxf(0.0, y1 - y0))

static func _snap_chamfer(rect: Rect2, chamfer: float) -> float:
	var max_c := floorf(minf(rect.size.x, rect.size.y) * 0.36)
	var c := clampf(chamfer, 0.0, max_c)
	return floorf(c * 0.5) * 2.0

## 兼容保留：整数像素阶梯切角多边形（供旧引用方查询）
static func oct_poly(rect: Rect2, chamfer: float) -> PackedVector2Array:
	var r := _snap_rect(rect)
	var c := _snap_chamfer(r, chamfer)
	var x0 := r.position.x
	var y0 := r.position.y
	var x1 := r.end.x
	var y1 := r.end.y
	return PackedVector2Array([
		Vector2(x0 + c, y0),
		Vector2(x1 - c, y0),
		Vector2(x1, y0 + c),
		Vector2(x1, y1 - c),
		Vector2(x1 - c, y1),
		Vector2(x0 + c, y1),
		Vector2(x0, y1 - c),
		Vector2(x0, y0 + c),
	])

static func oct_outline(poly: PackedVector2Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	out.resize(poly.size() + 1)
	for i in poly.size():
		out[i] = poly[i]
	out[poly.size()] = poly[0]
	return out

## 核心：纯整数 2px 阶梯像素八角填充（零抗锯齿斜边！）
static func draw_pixel_oct_fill(canvas: CanvasItem, rect: Rect2, chamfer: float, color: Color) -> void:
	if not rect.has_area() or color.a <= 0.002:
		return
	var r := _snap_rect(rect)
	var c := _snap_chamfer(r, chamfer)
	var steps := int(c / 2.0)
	if steps <= 0:
		canvas.draw_rect(r, color)
		return
	# 顶部阶梯
	for i in steps:
		var inset := float(steps - i) * 2.0
		var w := r.size.x - inset * 2.0
		if w > 0.0:
			canvas.draw_rect(Rect2(r.position.x + inset, r.position.y + float(i) * 2.0, w, 2.0), color)
	# 中央主矩形
	var mid_h := r.size.y - c * 2.0
	if mid_h > 0.0:
		canvas.draw_rect(Rect2(r.position.x, r.position.y + c, r.size.x, mid_h), color)
	# 底部阶梯
	for i in steps:
		var inset := float(i + 1) * 2.0
		var w := r.size.x - inset * 2.0
		if w > 0.0:
			canvas.draw_rect(Rect2(r.position.x + inset, r.end.y - c + float(i) * 2.0, w, 2.0), color)

## 纯整数像素硬边阶梯边框（外层像素环 + 可选厚度）
static func draw_pixel_oct_border(canvas: CanvasItem, rect: Rect2, chamfer: float, color: Color, thickness: float = 1.0) -> void:
	if not rect.has_area() or color.a <= 0.002:
		return
	var r := _snap_rect(rect)
	var c := _snap_chamfer(r, chamfer)
	var t := maxf(1.0, floorf(thickness))
	var steps := int(c / 2.0)
	# 顶边与底边水平像素段
	var top_w := r.size.x - c * 2.0
	if top_w > 0.0:
		canvas.draw_rect(Rect2(r.position.x + c, r.position.y, top_w, t), color)
		canvas.draw_rect(Rect2(r.position.x + c, r.end.y - t, top_w, t), color)
	# 左边与右边竖直像素段
	var side_h := r.size.y - c * 2.0
	if side_h > 0.0:
		canvas.draw_rect(Rect2(r.position.x, r.position.y + c, t, side_h), color)
		canvas.draw_rect(Rect2(r.end.x - t, r.position.y + c, t, side_h), color)
	# 四角 2px 像素阶梯拐角块
	for i in steps:
		var inset := float(steps - 1 - i) * 2.0
		var seg_w := 2.0 + (t - 1.0)
		var ty := r.position.y + float(i) * 2.0
		var by := r.end.y - 2.0 - float(i) * 2.0
		# 左上 & 右上
		canvas.draw_rect(Rect2(r.position.x + inset, ty, seg_w, 2.0), color)
		canvas.draw_rect(Rect2(r.end.x - inset - seg_w, ty, seg_w, 2.0), color)
		# 左下 & 右下
		canvas.draw_rect(Rect2(r.position.x + inset, by, seg_w, 2.0), color)
		canvas.draw_rect(Rect2(r.end.x - inset - seg_w, by, seg_w, 2.0), color)

## 绘制像素雕刻暗金玄玉碑框：
## 2px #0A0B12 硬边外墨线 + 2px 像素阶梯切角 + 顶左玉棱高光/底右暗槽 + 玄玉石刻底纹 + 暗金回纹角花 & 古铜铆钉
static func draw_jade_tablet(
	canvas: CanvasItem,
	rect: Rect2,
	fill_col: Color = T.BG_PANEL,
	border_col: Color = T.HAIRLINE_GOLD,
	inner_col: Color = T.HAIRLINE_DIM,
	chamfer: float = T.CHAMFER_MD,
	active: bool = false,
	ornate: bool = false
) -> void:
	ensure_pixel_atlas()
	if not rect.has_area():
		return
	var r := _snap_rect(rect)
	var compact := r.size.x < 84.0 or r.size.y < 36.0
	var c := _snap_chamfer(r, chamfer)
	var ink_t := 1.0 if compact else 2.0

	# 1. 最外层像素硬墨轮廓（#0A0B12，与像素角色 2px 描边统一）
	draw_pixel_oct_fill(canvas, r, c, T.with_alpha(T.PIXEL_OUTLINE, clampf(fill_col.a + 0.08, 0.88, 1.0)))

	# 2. 内缩玄玉石碑主体填充
	var body_rect := r.grow(-ink_t)
	var body_c := _snap_chamfer(body_rect, maxf(0.0, c - ink_t))
	draw_pixel_oct_fill(canvas, body_rect, body_c, fill_col)

	# 3. 玄玉石碑微粒底纹（深色玄玉碑面平铺石刻底纹；亮金色主按钮改用锤纹金属光泽，保证黑字极致清晰）
	var grain_rect := Rect2(
		body_rect.position.x + body_c,
		body_rect.position.y + 2.0,
		body_rect.size.x - body_c * 2.0,
		body_rect.size.y - 4.0
	)
	var is_bright_gold := fill_col.get_luminance() > 0.42
	if not is_bright_gold and grain_rect.size.x >= 8.0 and grain_rect.size.y >= 8.0 and _tex_jade_grain != null:
		canvas.draw_texture_rect(_tex_jade_grain, grain_rect, true, Color(1.0, 1.0, 1.0, clampf(fill_col.a, 0.5, 1.0)))
	elif is_bright_gold and grain_rect.size.x >= 8.0 and grain_rect.size.y >= 8.0:
		# 亮金主令：顶部 2px 鎏金高光带 + 底部 3px 沉金阴影带（质感厚重且零噪点干扰文字）
		canvas.draw_rect(Rect2(grain_rect.position.x, grain_rect.position.y, grain_rect.size.x, 2.0), Color("#FFF1BE"))
		canvas.draw_rect(Rect2(grain_rect.position.x, grain_rect.end.y - 3.0, grain_rect.size.x, 3.0), T.with_alpha(T.BRONZE_MID, 0.55))

	# 4. 雕刻玉阶立体倒角（顶左亮棱 + 底右暗槽）
	var top_span := body_rect.size.x - body_c * 2.0
	var side_span := body_rect.size.y - body_c * 2.0
	var bevel_light := T.with_alpha(T.ACCENT_GOLD_BRIGHT if active else T.JADE_EDGE_LIGHT, 0.52 if active else 0.72)
	var bevel_dark := T.with_alpha(T.JADE_EDGE_DARK, 0.82)
	if top_span > 4.0:
		canvas.draw_rect(Rect2(body_rect.position.x + body_c, body_rect.position.y + 1.0, top_span, 2.0 if not compact else 1.0), bevel_light)
		canvas.draw_rect(Rect2(body_rect.position.x + body_c, body_rect.end.y - (2.0 if not compact else 1.0), top_span, 2.0 if not compact else 1.0), bevel_dark)
	if side_span > 4.0:
		canvas.draw_rect(Rect2(body_rect.position.x + 1.0, body_rect.position.y + body_c, 1.0, side_span), T.with_alpha(bevel_light, bevel_light.a * 0.75))
		canvas.draw_rect(Rect2(body_rect.end.x - 2.0, body_rect.position.y + body_c, 1.0, side_span), bevel_dark)

	# 5. 暗金/鎏金像素阶梯金属边框（零抗锯齿）
	draw_pixel_oct_border(canvas, body_rect, body_c, border_col, 1.0)

	# 6. 内嵌刻线细框（中大型碑面）
	if r.size.x >= 48.0 and r.size.y >= 36.0 and inner_col.a > 0.005:
		var inner_rect := body_rect.grow(-3.0)
		var inner_c := _snap_chamfer(inner_rect, maxf(0.0, body_c - 2.0))
		draw_pixel_oct_border(canvas, inner_rect, inner_c, inner_col, 1.0)

	# 7. 暗金回纹/云雷纹像素角花 & 古铜铆钉（中大型碑面 / ornate / active 卡片）
	var show_filigree := ornate or (r.size.x >= 160.0 and r.size.y >= 110.0)
	if show_filigree and _tex_corner.size() == 4:
		var corners: Array[ImageTexture] = _tex_corner_lit if active else _tex_corner
		var cw := 14.0
		canvas.draw_texture_rect(corners[0], Rect2(r.position.x, r.position.y, cw, cw), false)
		canvas.draw_texture_rect(corners[1], Rect2(r.end.x - cw, r.position.y, cw, cw), false)
		canvas.draw_texture_rect(corners[2], Rect2(r.position.x, r.end.y - cw, cw, cw), false)
		canvas.draw_texture_rect(corners[3], Rect2(r.end.x - cw, r.end.y - cw, cw, cw), false)
		# 宽幅石碑上下缘古铜铆钉
		if r.size.x >= 240.0 and _tex_rivet != null:
			var rv: ImageTexture = _tex_rivet_lit if active else _tex_rivet
			var mid_x := floorf(r.get_center().x) - 3.0
			canvas.draw_texture_rect(rv, Rect2(mid_x, r.position.y + 1.0, 6.0, 6.0), false)
			canvas.draw_texture_rect(rv, Rect2(mid_x, r.end.y - 7.0, 6.0, 6.0), false)
			if r.size.x >= 460.0:
				canvas.draw_texture_rect(rv, Rect2(r.position.x + 22.0, r.position.y + 1.0, 6.0, 6.0), false)
				canvas.draw_texture_rect(rv, Rect2(r.end.x - 28.0, r.position.y + 1.0, 6.0, 6.0), false)
				canvas.draw_texture_rect(rv, Rect2(r.position.x + 22.0, r.end.y - 7.0, 6.0, 6.0), false)
				canvas.draw_texture_rect(rv, Rect2(r.end.x - 28.0, r.end.y - 7.0, 6.0, 6.0), false)
	elif active and r.size.x >= 36.0 and r.size.y >= 24.0:
		# 激活态四角 2px 鎏金硬边折钩
		var tick := minf(8.0, floorf((r.size.x - c * 2.0) * 0.25))
		var col := T.ACCENT_GOLD_BRIGHT
		canvas.draw_rect(Rect2(body_rect.position.x + body_c, body_rect.position.y, tick, 2.0), col)
		canvas.draw_rect(Rect2(body_rect.end.x - body_c - tick, body_rect.position.y, tick, 2.0), col)
		canvas.draw_rect(Rect2(body_rect.position.x + body_c, body_rect.end.y - 2.0, tick, 2.0), col)
		canvas.draw_rect(Rect2(body_rect.end.x - body_c - tick, body_rect.end.y - 2.0, tick, 2.0), col)

## 朱砂篆印角标（带斑驳像素印泥纹理与硬边石刻框）
static func draw_cinnabar_seal(
	canvas: CanvasItem,
	font: Font,
	top_left: Vector2,
	glyph: String,
	size: float = 22.0,
	filled: bool = true,
	seal_color: Color = T.ACCENT_CINNABAR
) -> void:
	ensure_pixel_atlas()
	var s := floorf(size)
	var rect := Rect2(floorf(top_left.x), floorf(top_left.y), s, s)
	var c := 2.0 if s < 28.0 else 4.0
	draw_pixel_oct_fill(canvas, rect, c, T.PIXEL_OUTLINE)
	var inner := rect.grow(-1.0)
	if filled:
		draw_pixel_oct_fill(canvas, inner, maxf(0.0, c - 1.0), seal_color)
		if _tex_seal_speckle != null:
			canvas.draw_texture_rect(_tex_seal_speckle, inner.grow(-1.0), false)
		# 朱砂印内白文刻框
		draw_pixel_oct_border(canvas, inner.grow(-1.0), 0.0, T.with_alpha(T.TEXT_PRIMARY, 0.42), 1.0)
	else:
		draw_pixel_oct_fill(canvas, inner, maxf(0.0, c - 1.0), T.with_alpha(seal_color, 0.18))
		draw_pixel_oct_border(canvas, inner, maxf(0.0, c - 1.0), seal_color, 1.0)
	var fsize := clampi(int(roundf(s * 0.58)), 12, 36)
	var text_col := T.TEXT_PRIMARY if filled else seal_color
	draw_centered_text(canvas, font, rect, glyph, fsize, text_col, -0.5, true)

## 像素雕刻玄玉令按钮（含左侧鎏金指示柱 + 像素篆印 + 像素硬投影文字）
static func draw_jade_button(
	canvas: CanvasItem,
	font: Font,
	title_font: Font,
	rect: Rect2,
	label: String,
	active: bool,
	hover_t: float = 0.0,
	sublabel: String = "",
	seal_glyph: String = "",
	primary: bool = false,
	disabled: bool = false
) -> void:
	var r := _snap_rect(rect)
	var t := clampf(hover_t, 0.0, 1.0)
	if active and t < 0.85:
		t = maxf(t, 0.85)
	var fill_col: Color
	var border_col: Color
	var inner_col: Color
	var label_col: Color
	if disabled:
		fill_col = T.BG_SLOT
		border_col = T.HAIRLINE_DIM
		inner_col = Color(0, 0, 0, 0)
		label_col = T.TEXT_MUTED
	elif primary:
		fill_col = T.ACCENT_GOLD.lerp(T.ACCENT_GOLD_BRIGHT, t * 0.35)
		border_col = T.BRONZE_SPEC
		inner_col = T.with_alpha(T.BRONZE_DARK, 0.42)
		label_col = T.TEXT_ON_GOLD
	else:
		fill_col = T.BG_PANEL.lerp(T.BG_ELEVATED, t)
		border_col = T.HAIRLINE_GOLD.lerp(T.HAIRLINE_GOLD_ACTIVE, t)
		inner_col = T.HAIRLINE_DIM.lerp(T.with_alpha(T.ACCENT_GOLD, 0.34), t)
		label_col = T.TEXT_PRIMARY if t < 0.45 else T.ACCENT_GOLD_BRIGHT

	draw_jade_tablet(canvas, r, fill_col, border_col, inner_col, T.CHAMFER_SM, active and not primary and not disabled, false)

	# 左侧像素鎏金滑入指示柱（带上下端铆点）
	if not primary and not disabled and t > 0.05:
		var bar_h := maxf(6.0, floorf((r.size.y - 12.0) * t))
		var bar_y := floorf(r.get_center().y - bar_h * 0.5)
		canvas.draw_rect(Rect2(r.position.x + 4.0, bar_y, 3.0, bar_h), T.ACCENT_GOLD)
		canvas.draw_rect(Rect2(r.position.x + 4.0, bar_y, 3.0, 2.0), T.ACCENT_GOLD_BRIGHT)
		canvas.draw_rect(Rect2(r.position.x + 4.0, bar_y + bar_h - 2.0, 3.0, 2.0), T.BRONZE_DARK)

	var left_pad := 12.0
	if not seal_glyph.is_empty():
		var seal_sz := floorf(minf(24.0, r.size.y - 14.0))
		var seal_y := floorf(r.get_center().y - seal_sz * 0.5)
		draw_cinnabar_seal(canvas, title_font, Vector2(r.position.x + 12.0, seal_y), seal_glyph, seal_sz, active or primary)
		left_pad = 12.0 + seal_sz + 10.0

	var use_shadow := not primary
	if not sublabel.is_empty():
		var avail_w := r.size.x - left_pad - 12.0
		var main_sz := fit_font_size(font, label, T.FONT_H3, avail_w, T.FONT_SMALL)
		var sub_sz := fit_font_size(font, sublabel, T.FONT_SMALL, avail_w, 10)
		var main_y := floorf(r.position.y + r.size.y * 0.44)
		var sub_y := floorf(r.position.y + r.size.y * 0.78)
		draw_pixel_text(canvas, font, Vector2(r.position.x + left_pad, main_y), label, HORIZONTAL_ALIGNMENT_LEFT, avail_w, main_sz, label_col, T.TEXT_SHADOW if use_shadow else Color(0, 0, 0, 0))
		var sub_col := T.with_alpha(T.TEXT_ON_GOLD, 0.80) if primary else T.TEXT_SECONDARY
		draw_pixel_text(canvas, font, Vector2(r.position.x + left_pad, sub_y), sublabel, HORIZONTAL_ALIGNMENT_LEFT, avail_w, sub_sz, sub_col, T.TEXT_SHADOW if use_shadow else Color(0, 0, 0, 0))
	else:
		var avail_w := r.size.x - (left_pad if not seal_glyph.is_empty() else 12.0) - 10.0
		var main_sz := fit_font_size(font, label, T.FONT_BODY, avail_w, T.FONT_SMALL)
		if seal_glyph.is_empty():
			draw_centered_text(canvas, font, r, label, main_sz, label_col, 0.0, use_shadow)
		else:
			var baseline_y := floorf(r.get_center().y + font.get_ascent(main_sz) * 0.36)
			draw_pixel_text(canvas, font, Vector2(r.position.x + left_pad, baseline_y), label, HORIZONTAL_ALIGNMENT_LEFT, avail_w, main_sz, label_col, T.TEXT_SHADOW if use_shadow else Color(0, 0, 0, 0))

## 像素雕刻实体键帽（#0A0B12 墨边 + 顶棱高光 + 3px 实体键裙阴影）
static func draw_keycap(
	canvas: CanvasItem,
	mono_font: Font,
	rect: Rect2,
	key_text: String,
	active: bool = false,
	conflict: bool = false,
	capturing: bool = false
) -> void:
	var r := _snap_rect(rect)
	var fill_col := T.BG_SLOT
	var border_col := T.HAIRLINE_GOLD
	var text_col := T.TEXT_PRIMARY
	if conflict:
		fill_col = T.with_alpha(T.ACCENT_CINNABAR_DARK, 0.96)
		border_col = T.ACCENT_CINNABAR_BRIGHT
		text_col = T.TEXT_PRIMARY
	elif capturing:
		fill_col = T.BG_ELEVATED
		border_col = T.ACCENT_GOLD_BRIGHT
		text_col = T.ACCENT_GOLD_BRIGHT
	elif active:
		fill_col = T.BG_ELEVATED
		border_col = T.ACCENT_GOLD
		text_col = T.ACCENT_GOLD_BRIGHT

	draw_pixel_oct_fill(canvas, r, 2.0, T.PIXEL_OUTLINE)
	var inner := r.grow(-1.0)
	draw_pixel_oct_fill(canvas, inner, 2.0, fill_col)
	# 顶部 1px 键面高光 & 底部 2px 实体键帽厚度刻影
	if inner.size.x > 6.0 and inner.size.y > 6.0:
		canvas.draw_rect(Rect2(inner.position.x + 2.0, inner.position.y + 1.0, inner.size.x - 4.0, 1.0), T.with_alpha(T.TEXT_PRIMARY, 0.22))
		canvas.draw_rect(Rect2(inner.position.x + 2.0, inner.end.y - 2.0, inner.size.x - 4.0, 2.0), T.with_alpha(T.PIXEL_OUTLINE, 0.85))
	draw_pixel_oct_border(canvas, inner, 2.0, border_col, 1.0)
	var fsize := fit_font_size(mono_font, key_text, T.FONT_SMALL, r.size.x - 8.0, 10)
	draw_centered_text(canvas, mono_font, Rect2(r.position, Vector2(r.size.x, r.size.y - 1.0)), key_text, fsize, text_col, -0.5, true)

## 像素雕刻页签牌（两位补零编号 + 标题 + 底部 3px 鎏金指示横条）
static func draw_tab_pill(
	canvas: CanvasItem,
	font: Font,
	mono_font: Font,
	rect: Rect2,
	index_str: String,
	title: String,
	active: bool,
	hover_t: float = 0.0
) -> void:
	var r := _snap_rect(rect)
	var t := 1.0 if active else clampf(hover_t, 0.0, 1.0)
	var fill_col := T.BG_PANEL.lerp(T.BG_ELEVATED, t)
	var border_col := T.HAIRLINE.lerp(T.HAIRLINE_GOLD_ACTIVE if active else T.HAIRLINE_GOLD, t)
	draw_jade_tablet(canvas, r, fill_col, border_col, Color(0, 0, 0, 0), T.CHAMFER_XS, false, false)
	if active:
		canvas.draw_rect(Rect2(r.position.x + 6.0, r.end.y - 4.0, r.size.x - 12.0, 2.0), T.ACCENT_GOLD_BRIGHT)
		canvas.draw_rect(Rect2(r.position.x + 4.0, r.end.y - 4.0, 2.0, 2.0), T.ACCENT_GOLD)
		canvas.draw_rect(Rect2(r.end.x - 6.0, r.end.y - 4.0, 2.0, 2.0), T.ACCENT_GOLD)
	var idx_col := T.ACCENT_GOLD_BRIGHT if active else T.TEXT_MUTED
	var title_col := T.TEXT_PRIMARY if active else T.TEXT_SECONDARY
	if index_str.is_empty():
		var fsz := fit_font_size(font, title, T.FONT_SMALL, r.size.x - 8.0, 10)
		draw_centered_text(canvas, font, r, title, fsz, title_col, -0.5, true)
	else:
		var pad := 10.0
		var baseline := floorf(r.get_center().y + font.get_ascent(T.FONT_SMALL) * 0.36)
		draw_pixel_text(canvas, mono_font, Vector2(r.position.x + pad, baseline), index_str, HORIZONTAL_ALIGNMENT_LEFT, 24.0, T.FONT_SMALL, idx_col)
		var avail := r.size.x - pad - 26.0 - 8.0
		var fsz := fit_font_size(font, title, T.FONT_BODY, avail, T.FONT_SMALL)
		draw_pixel_text(canvas, font, Vector2(r.position.x + pad + 24.0, baseline), title, HORIZONTAL_ALIGNMENT_LEFT, avail, fsz, title_col)

## 像素倒角进度条（带 #0A0B12 像素框与 1px 顶部高光棱）
static func draw_meter_bar(
	canvas: CanvasItem,
	rect: Rect2,
	ratio: float,
	fill_col: Color,
	bg_col: Color,
	border_col: Color,
	mirror: bool = false
) -> void:
	var r := _snap_rect(rect)
	canvas.draw_rect(r, bg_col)
	var inner := r.grow(-1.0) if r.size.y >= 5.0 else r
	var w := floorf(inner.size.x * clampf(ratio, 0.0, 1.0))
	if w >= 1.0:
		var x := inner.end.x - w if mirror else inner.position.x
		canvas.draw_rect(Rect2(x, inner.position.y, w, inner.size.y), fill_col)
		if inner.size.y >= 3.0:
			canvas.draw_rect(Rect2(x, inner.position.y, w, 1.0), fill_col.lightened(0.28))
			canvas.draw_rect(Rect2(x, inner.end.y - 1.0, w, 1.0), fill_col.darkened(0.32))
	var outline := border_col if border_col.a > 0.01 else T.PIXEL_OUTLINE
	canvas.draw_rect(r, outline, false, 1.0)

## 7px 高清像素晶格「护体格挡槽（Guard Gauge）」：
## 满盾清玉(#3CA385) -> 半盾琥珀金(#D8A94B) -> 残盾<28%高频脉冲朱砂红(#C93B2B)+像素裂纹 -> 破防期闪现【破防】朱砂小印
static func draw_guard_gauge(
	canvas: CanvasItem,
	font: Font,
	rect: Rect2,
	ratio: float,
	broken: bool,
	ui_time: float,
	mirror: bool = false
) -> void:
	var r := _snap_rect(rect)
	var clamped := clampf(ratio, 0.0, 1.0)
	var is_danger := (not broken) and clamped < 0.28
	var is_mid := (not broken) and (not is_danger) and clamped < 0.55
	# 量化高频方波脉冲（约 7Hz 像素闪烁）
	var pulse_on := int(floorf(ui_time * 14.0)) % 2 == 0

	# 外框（破防/残盾高频朱砂闪烁，否则 #0A0B12 硬墨底+暗金微边）
	var frame_col := T.PIXEL_OUTLINE
	if broken or is_danger:
		frame_col = T.GUARD_DANGER_BRIGHT if pulse_on else T.ACCENT_CINNABAR_DARK
	canvas.draw_rect(r, T.PIXEL_OUTLINE)
	var inner := r.grow(-1.0)
	var bg_col := Color("#1E0C0B") if (broken or is_danger) else T.GUARD_BG
	canvas.draw_rect(inner, bg_col)

	# 10 格像素晶格刻度凹槽底纹
	var seg_count := 10
	var seg_step := inner.size.x / float(seg_count)
	for s in range(1, seg_count):
		var sx := floorf(inner.position.x + float(s) * seg_step)
		canvas.draw_rect(Rect2(sx, inner.position.y, 1.0, inner.size.y), T.with_alpha(T.PIXEL_OUTLINE, 0.65))

	# 填充护体晶格条
	var fill_w := floorf(inner.size.x * clamped)
	if not broken and fill_w >= 2.0:
		var main_col: Color
		var hi_col: Color
		var lo_col: Color
		if is_danger:
			main_col = T.GUARD_DANGER_BRIGHT if pulse_on else T.GUARD_DANGER
			hi_col = Color("#FFB0A3") if pulse_on else T.GUARD_DANGER_BRIGHT
			lo_col = T.ACCENT_CINNABAR_DARK
		elif is_mid:
			main_col = T.GUARD_AMBER
			hi_col = T.GUARD_AMBER_BRIGHT
			lo_col = T.BRONZE_DARK
		else:
			main_col = T.GUARD_JADE
			hi_col = T.GUARD_JADE_BRIGHT
			lo_col = T.ACCENT_JADE_DEEP

		var fx := inner.end.x - fill_w if mirror else inner.position.x
		# 主体 + 1px 顶部晶格高光 + 1px 底部玉影
		canvas.draw_rect(Rect2(fx, inner.position.y, fill_w, inner.size.y), main_col)
		canvas.draw_rect(Rect2(fx, inner.position.y, fill_w, 1.0), hi_col)
		canvas.draw_rect(Rect2(fx, inner.end.y - 1.0, fill_w, 1.0), lo_col)
		# 前端 2px 晶面亮锋
		var tip_x := fx if mirror else (fx + fill_w - 2.0)
		canvas.draw_rect(Rect2(tip_x, inner.position.y, 2.0, inner.size.y), hi_col)

		# 晶格分段硬切缝（每 10% 切开 1px 深墨缝，打造像素镶玉晶块质感）
		for s in range(1, seg_count):
			var sx := floorf(inner.position.x + float(s) * seg_step)
			if sx > fx and sx < fx + fill_w:
				canvas.draw_rect(Rect2(sx, inner.position.y, 1.0, inner.size.y), T.with_alpha(T.PIXEL_OUTLINE, 0.78))
				if sx + 1.0 < fx + fill_w:
					canvas.draw_rect(Rect2(sx + 1.0, inner.position.y, 1.0, 1.0), hi_col)

		# 残盾 (<28%) 像素裂纹刻度（锯齿像素裂痕）
		if is_danger:
			var crack_spacing := 14.0
			var cx := fx + 6.0
			while cx < fx + fill_w - 4.0:
				var ix := floorf(cx)
				canvas.draw_rect(Rect2(ix, inner.position.y, 1.0, 2.0), T.PIXEL_OUTLINE)
				canvas.draw_rect(Rect2(ix + 1.0, inner.position.y + 2.0, 1.0, 2.0), T.PIXEL_OUTLINE)
				canvas.draw_rect(Rect2(ix, inner.position.y + 4.0, 1.0, 1.0), T.PIXEL_OUTLINE)
				cx += crack_spacing
	elif broken:
		# 破防空槽内部斜向朱砂像素碎裂纹
		var crack_col := T.ACCENT_CINNABAR if pulse_on else T.ACCENT_CINNABAR_DARK
		var cx := inner.position.x + 8.0
		while cx < inner.end.x - 8.0:
			var ix := floorf(cx)
			canvas.draw_rect(Rect2(ix, inner.position.y + 1.0, 2.0, 1.0), crack_col)
			canvas.draw_rect(Rect2(ix + 2.0, inner.position.y + 2.0, 2.0, 1.0), crack_col)
			canvas.draw_rect(Rect2(ix + 4.0, inner.position.y + 3.0, 2.0, 1.0), crack_col)
			cx += 18.0

	# 外缘清晰像素边框（高光危险态用红边，健康态用沉金/青玉边）
	if broken or is_danger:
		canvas.draw_rect(r, frame_col, false, 1.0)
	else:
		canvas.draw_rect(r, T.HAIRLINE_GOLD if is_mid else T.with_alpha(T.ACCENT_JADE, 0.52), false, 1.0)

	# 破防期醒目【破防】朱砂像素小印（严控 y=42..56，与上方血条和下方耐力条零重叠）
	if broken:
		var badge_w := 60.0
		var badge_h := 14.0
		var bx := r.position.x if mirror else (r.end.x - badge_w)
		var by := r.position.y - 3.0
		var b_rect := Rect2(bx, by, badge_w, badge_h)
		var b_fill := T.ACCENT_CINNABAR if pulse_on else T.ACCENT_CINNABAR_DARK
		var b_border := T.ACCENT_GOLD_BRIGHT if pulse_on else T.GUARD_DANGER_BRIGHT
		draw_badge_chip(canvas, font, b_rect, "【破防】", b_fill, b_border, T.TEXT_PRIMARY, T.FONT_SMALL)

## 像素雕刻金石滑块轨（零抗锯齿多边形）
static func draw_slider_track(
	canvas: CanvasItem,
	track: Rect2,
	ratio: float,
	accent_col: Color = T.ACCENT_GOLD,
	active: bool = false
) -> void:
	var r := _snap_rect(track)
	var ratio_c := clampf(ratio, 0.0, 1.0)
	canvas.draw_rect(r, T.PIXEL_OUTLINE)
	var inner := r.grow(-1.0)
	canvas.draw_rect(inner, T.BG_SLOT)
	var fill_w := floorf(inner.size.x * ratio_c)
	if fill_w >= 1.0:
		canvas.draw_rect(Rect2(inner.position.x, inner.position.y, fill_w, inner.size.y), accent_col)
		if inner.size.y >= 4.0:
			canvas.draw_rect(Rect2(inner.position.x, inner.position.y, fill_w, 1.0), accent_col.lightened(0.28))
			canvas.draw_rect(Rect2(inner.position.x, inner.end.y - 1.0, fill_w, 1.0), accent_col.darkened(0.32))
	# 25% / 50% / 75% 像素刻度点
	for q in [0.25, 0.50, 0.75]:
		var qx := floorf(inner.position.x + inner.size.x * q)
		canvas.draw_rect(Rect2(qx, inner.position.y, 1.0, inner.size.y), T.with_alpha(T.PIXEL_OUTLINE, 0.55))
	canvas.draw_rect(r, T.ACCENT_GOLD_BRIGHT if active else T.HAIRLINE_GOLD, false, 1.0)
	# 像素雕刻古铜/鎏金八角滑钮
	var thumb_x := floorf(r.position.x + r.size.x * ratio_c)
	var thumb_rect := Rect2(thumb_x - 5.0, floorf(r.get_center().y) - 7.0, 10.0, 14.0)
	draw_pixel_oct_fill(canvas, thumb_rect, 2.0, T.PIXEL_OUTLINE)
	var t_in := thumb_rect.grow(-1.0)
	draw_pixel_oct_fill(canvas, t_in, 2.0, T.ACCENT_GOLD_BRIGHT if active else T.TEXT_PRIMARY)
	canvas.draw_rect(Rect2(t_in.position.x + 2.0, t_in.position.y + 1.0, t_in.size.x - 4.0, 2.0), Color("#FFF8DC"))
	canvas.draw_rect(Rect2(t_in.position.x + 2.0, t_in.end.y - 2.0, t_in.size.x - 4.0, 2.0), T.BRONZE_MID)

## 像素雕刻微徽标（流派 / 形态链 / 耗气角标）
static func draw_badge_chip(
	canvas: CanvasItem,
	font: Font,
	rect: Rect2,
	text: String,
	bg_col: Color,
	border_col: Color,
	text_col: Color,
	font_size: int = T.FONT_SMALL
) -> void:
	var r := _snap_rect(rect)
	draw_pixel_oct_fill(canvas, r, 2.0, T.PIXEL_OUTLINE)
	var inner := r.grow(-1.0)
	draw_pixel_oct_fill(canvas, inner, 2.0, bg_col)
	if border_col.a > 0.01:
		draw_pixel_oct_border(canvas, inner, 2.0, border_col, 1.0)
	var fsz := fit_font_size(font, text, font_size, r.size.x - 6.0, 10)
	var dark_text := (text_col.r + text_col.g + text_col.b) < 0.45
	draw_centered_text(canvas, font, r, text, fsz, text_col, -0.5, not dark_text)

static func fit_font_size(font: Font, text: String, max_size: int, max_width: float, min_size: int = 10) -> int:
	if font == null or text.is_empty():
		return max_size
	var sz := max_size
	var limit := maxf(16.0, max_width)
	while sz > min_size and font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, sz).x > limit:
		sz -= 1
	return sz

## 像素锐利文字（整像素对齐 + 1px 深墨硬投影）
static func draw_pixel_text(
	canvas: CanvasItem,
	font: Font,
	pos: Vector2,
	text: String,
	align: HorizontalAlignment,
	width: float,
	size: int,
	color: Color,
	shadow_col: Color = T.TEXT_SHADOW,
	shadow_offset: Vector2 = Vector2(1.0, 1.0)
) -> void:
	if font == null or text.is_empty():
		return
	var p := pos.round()
	if shadow_col.a > 0.01:
		canvas.draw_string(font, p + shadow_offset, text, align, width, size, shadow_col)
	canvas.draw_string(font, p, text, align, width, size, color)

## 仙侠书法主标文字（深墨硬投影 + 墨边描边 + 高对比正文）
static func draw_calligraphy_text(
	canvas: CanvasItem,
	title_font: Font,
	pos: Vector2,
	text: String,
	align: HorizontalAlignment,
	width: float,
	size: int,
	color: Color,
	outline_px: int = 3,
	outline_col: Color = T.PIXEL_OUTLINE
) -> void:
	if title_font == null or text.is_empty():
		return
	var p := pos.round()
	var ci := canvas.get_canvas_item()
	canvas.draw_string(title_font, p + Vector2(2.0, 2.0), text, align, width, size, T.with_alpha(T.TEXT_SHADOW, 0.90))
	if outline_px > 0:
		title_font.draw_string_outline(ci, p, text, align, width, size, outline_px, outline_col)
	canvas.draw_string(title_font, p, text, align, width, size, color)

static func draw_centered_text(
	canvas: CanvasItem,
	font: Font,
	rect: Rect2,
	text: String,
	size: int,
	color: Color,
	y_offset: float = 0.0,
	with_shadow: bool = true
) -> void:
	if font == null or text.is_empty():
		return
	var ascent := font.get_ascent(size)
	var descent := font.get_descent(size)
	var baseline_y := roundf(rect.get_center().y + (ascent - descent) * 0.5 + y_offset)
	var pos := Vector2(roundf(rect.position.x), baseline_y)
	if with_shadow:
		canvas.draw_string(font, pos + Vector2(1.0, 1.0), text, HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, size, T.TEXT_SHADOW)
	canvas.draw_string(font, pos, text, HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, size, color)

## 像素暗金分割线（2px 像素阶梯线 + 烘焙像素菱花金扣）
static func draw_gold_rule(canvas: CanvasItem, from: Vector2, to: Vector2, color: Color = T.HAIRLINE_GOLD, diamond: bool = true) -> void:
	ensure_pixel_atlas()
	var x0 := floorf(minf(from.x, to.x))
	var x1 := ceilf(maxf(from.x, to.x))
	var y := floorf(from.y)
	var w := x1 - x0
	if w <= 2.0:
		return
	canvas.draw_rect(Rect2(x0, y + 1.0, w, 1.0), T.with_alpha(T.PIXEL_OUTLINE, 0.85))
	canvas.draw_rect(Rect2(x0 + 4.0, y, maxf(0.0, w - 8.0), 1.0), color)
	canvas.draw_rect(Rect2(x0, y, 2.0, 1.0), T.BRONZE_MID)
	canvas.draw_rect(Rect2(x1 - 2.0, y, 2.0, 1.0), T.BRONZE_MID)
	if diamond and _tex_rule_jewel != null:
		var mid_x := floorf((x0 + x1) * 0.5) - 6.0
		canvas.draw_texture_rect(_tex_rule_jewel, Rect2(mid_x, y - 4.0, 12.0, 10.0), false)
