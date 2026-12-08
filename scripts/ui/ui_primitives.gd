class_name UIPrimitives
extends RefCounted
## 「暗金玄玉」签名图形原语：45° 八角切角玄玉碑框、1px 暗金发丝内框、朱砂篆印角标、雕刻键帽

const T = preload("res://scripts/ui/ui_theme_tokens.gd")

static func oct_poly(rect: Rect2, chamfer: float) -> PackedVector2Array:
	var c := clampf(chamfer, 0.0, minf(rect.size.x, rect.size.y) * 0.44)
	var x0 := rect.position.x
	var y0 := rect.position.y
	var x1 := rect.end.x
	var y1 := rect.end.y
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

## 绘制 45° 八角切角玄玉碑框 + 1px 暗金发丝内框（深色界面以台阶与发丝分层，零灰雾阴影）
static func draw_jade_tablet(
	canvas: CanvasItem,
	rect: Rect2,
	fill_col: Color = T.BG_PANEL,
	border_col: Color = T.HAIRLINE_GOLD,
	inner_col: Color = T.HAIRLINE_DIM,
	chamfer: float = T.CHAMFER_MD,
	active: bool = false
) -> void:
	if not rect.has_area():
		return
	var outer := oct_poly(rect, chamfer)
	canvas.draw_colored_polygon(outer, fill_col)
	# 顶部 1px 玄玉高光脊线
	var c := clampf(chamfer, 0.0, minf(rect.size.x, rect.size.y) * 0.44)
	var top_glint := T.with_alpha(T.ACCENT_GOLD_BRIGHT if active else T.TEXT_PRIMARY, 0.24 if active else 0.09)
	canvas.draw_line(
		Vector2(rect.position.x + c + 1.0, rect.position.y + 1.0),
		Vector2(rect.end.x - c - 1.0, rect.position.y + 1.0),
		top_glint,
		1.0
	)
	# 1px 外切角发丝线
	canvas.draw_polyline(oct_outline(outer), border_col, 1.5 if active else 1.0, true)
	# 1px 内嵌暗金发丝框
	if rect.size.x > 18.0 and rect.size.y > 18.0 and inner_col.a > 0.005:
		var inner_rect := rect.grow(-3.0)
		var inner := oct_poly(inner_rect, maxf(2.0, chamfer - 2.0))
		canvas.draw_polyline(oct_outline(inner), inner_col, 1.0, true)
	# 激活态四角暗金折钩
	if active and rect.size.x >= 28.0 and rect.size.y >= 24.0:
		var tick := 6.0
		var col := T.ACCENT_GOLD
		canvas.draw_line(Vector2(rect.position.x + c, rect.position.y), Vector2(rect.position.x + c + tick, rect.position.y), col, 2.0)
		canvas.draw_line(Vector2(rect.end.x - c - tick, rect.position.y), Vector2(rect.end.x - c, rect.position.y), col, 2.0)
		canvas.draw_line(Vector2(rect.position.x + c, rect.end.y), Vector2(rect.position.x + c + tick, rect.end.y), col, 2.0)
		canvas.draw_line(Vector2(rect.end.x - c - tick, rect.end.y), Vector2(rect.end.x - c, rect.end.y), col, 2.0)

## 朱砂篆印角标（签名母题）
static func draw_cinnabar_seal(
	canvas: CanvasItem,
	font: Font,
	top_left: Vector2,
	glyph: String,
	size: float = 20.0,
	filled: bool = true,
	seal_color: Color = T.ACCENT_CINNABAR
) -> void:
	var rect := Rect2(top_left, Vector2(size, size))
	var poly := oct_poly(rect, 3.0)
	if filled:
		canvas.draw_colored_polygon(poly, seal_color)
		canvas.draw_polyline(oct_outline(oct_poly(rect.grow(-2.0), 2.0)), T.with_alpha(T.TEXT_PRIMARY, 0.36), 1.0, true)
	else:
		canvas.draw_colored_polygon(poly, T.with_alpha(seal_color, 0.14))
		canvas.draw_polyline(oct_outline(poly), seal_color, 1.2, true)
	var fsize := maxi(10, int(roundf(size * 0.56)))
	var text_col := T.TEXT_PRIMARY if filled else seal_color
	draw_centered_text(canvas, font, rect, glyph, fsize, text_col, -0.5)

## 切角玄玉令按钮（含平滑悬停金边滑入微动效）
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
		fill_col = T.ACCENT_GOLD.lerp(T.ACCENT_GOLD_BRIGHT, t * 0.38)
		border_col = T.ACCENT_GOLD_BRIGHT
		inner_col = T.with_alpha(T.TEXT_ON_GOLD, 0.25)
		label_col = T.TEXT_ON_GOLD
	else:
		fill_col = T.BG_PANEL.lerp(T.BG_ELEVATED, t)
		border_col = T.HAIRLINE_GOLD.lerp(T.HAIRLINE_GOLD_ACTIVE, t)
		inner_col = T.HAIRLINE_DIM.lerp(T.with_alpha(T.ACCENT_GOLD, 0.30), t)
		label_col = T.TEXT_PRIMARY if t < 0.45 else T.ACCENT_GOLD_BRIGHT

	draw_jade_tablet(canvas, rect, fill_col, border_col, inner_col, T.CHAMFER_SM, active and not primary and not disabled)

	# 左侧暗金滑入条微动效（非主按钮时显示，细腻指示焦点）
	if not primary and not disabled and t > 0.02:
		var bar_h := (rect.size.y - 12.0) * t
		var bar_y := rect.get_center().y - bar_h * 0.5
		canvas.draw_rect(Rect2(rect.position.x + 3.0, bar_y, 3.0, bar_h), T.ACCENT_GOLD)

	var left_pad := 12.0
	if not seal_glyph.is_empty():
		var seal_sz := minf(24.0, rect.size.y - 14.0)
		var seal_y := rect.get_center().y - seal_sz * 0.5
		draw_cinnabar_seal(canvas, title_font, Vector2(rect.position.x + 12.0, seal_y), seal_glyph, seal_sz, active or primary)
		left_pad = 12.0 + seal_sz + 10.0

	if not sublabel.is_empty():
		var avail_w := rect.size.x - left_pad - 12.0
		var main_sz := fit_font_size(font, label, 16, avail_w, 12)
		var sub_sz := fit_font_size(font, sublabel, 11, avail_w, 10)
		var main_y := rect.position.y + rect.size.y * 0.46
		var sub_y := rect.position.y + rect.size.y * 0.80
		canvas.draw_string(font, Vector2(rect.position.x + left_pad, main_y), label, HORIZONTAL_ALIGNMENT_LEFT, avail_w, main_sz, label_col)
		var sub_col := T.with_alpha(T.TEXT_ON_GOLD, 0.78) if primary else T.TEXT_SECONDARY
		canvas.draw_string(font, Vector2(rect.position.x + left_pad, sub_y), sublabel, HORIZONTAL_ALIGNMENT_LEFT, avail_w, sub_sz, sub_col)
	else:
		var avail_w := rect.size.x - (left_pad if not seal_glyph.is_empty() else 12.0) - 10.0
		var main_sz := fit_font_size(font, label, 15, avail_w, 11)
		if seal_glyph.is_empty():
			draw_centered_text(canvas, font, rect, label, main_sz, label_col)
		else:
			var baseline_y := rect.get_center().y + font.get_ascent(main_sz) * 0.36
			canvas.draw_string(font, Vector2(rect.position.x + left_pad, baseline_y), label, HORIZONTAL_ALIGNMENT_LEFT, avail_w, main_sz, label_col)

## 雕刻键帽（等宽数字与按键名）
static func draw_keycap(
	canvas: CanvasItem,
	mono_font: Font,
	rect: Rect2,
	key_text: String,
	active: bool = false,
	conflict: bool = false,
	capturing: bool = false
) -> void:
	var fill_col := T.BG_SLOT
	var border_col := T.HAIRLINE_GOLD
	var text_col := T.TEXT_PRIMARY
	if conflict:
		fill_col = T.with_alpha(T.ACCENT_CINNABAR_DARK, 0.92)
		border_col = T.ACCENT_CINNABAR
		text_col = T.TEXT_PRIMARY
	elif capturing:
		fill_col = T.BG_ELEVATED
		border_col = T.ACCENT_GOLD_BRIGHT
		text_col = T.ACCENT_GOLD_BRIGHT
	elif active:
		fill_col = T.BG_ELEVATED
		border_col = T.ACCENT_GOLD
		text_col = T.ACCENT_GOLD_BRIGHT
	var poly := oct_poly(rect, T.CHAMFER_XS)
	canvas.draw_colored_polygon(poly, fill_col)
	# 底部 2px 物理键帽厚度刻线
	canvas.draw_line(
		Vector2(rect.position.x + T.CHAMFER_XS, rect.end.y - 1.5),
		Vector2(rect.end.x - T.CHAMFER_XS, rect.end.y - 1.5),
		T.with_alpha(T.BG_VOID, 0.85),
		2.0
	)
	canvas.draw_polyline(oct_outline(poly), border_col, 1.4 if (active or capturing or conflict) else 1.0, true)
	var fsize := fit_font_size(mono_font, key_text, 12, rect.size.x - 8.0, 9)
	draw_centered_text(canvas, mono_font, rect, key_text, fsize, text_col, -0.5)

## 页签胶囊（两位补零编号 + 标题 + 底部暗金指示线）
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
	var t := 1.0 if active else clampf(hover_t, 0.0, 1.0)
	var fill_col := T.BG_PANEL.lerp(T.BG_ELEVATED, t)
	var border_col := T.HAIRLINE.lerp(T.HAIRLINE_GOLD_ACTIVE if active else T.HAIRLINE_GOLD, t)
	draw_jade_tablet(canvas, rect, fill_col, border_col, Color(0, 0, 0, 0), T.CHAMFER_XS, false)
	if active:
		canvas.draw_rect(Rect2(rect.position.x + 8.0, rect.end.y - 2.0, rect.size.x - 16.0, 2.0), T.ACCENT_GOLD)
	var idx_col := T.ACCENT_GOLD if active else T.TEXT_MUTED
	var title_col := T.TEXT_PRIMARY if active else T.TEXT_SECONDARY
	if index_str.is_empty():
		var fsz := fit_font_size(font, title, 13, rect.size.x - 10.0, 10)
		draw_centered_text(canvas, font, rect, title, fsz, title_col)
	else:
		var pad := 10.0
		var baseline := rect.get_center().y + font.get_ascent(13) * 0.36
		canvas.draw_string(mono_font, Vector2(rect.position.x + pad, baseline), index_str, HORIZONTAL_ALIGNMENT_LEFT, 24.0, 11, idx_col)
		var avail := rect.size.x - pad - 24.0 - 8.0
		var fsz := fit_font_size(font, title, 13, avail, 10)
		canvas.draw_string(font, Vector2(rect.position.x + pad + 22.0, baseline), title, HORIZONTAL_ALIGNMENT_LEFT, avail, fsz, title_col)

## 分段/单段发丝进度条
static func draw_meter_bar(
	canvas: CanvasItem,
	rect: Rect2,
	ratio: float,
	fill_col: Color,
	bg_col: Color,
	border_col: Color,
	mirror: bool = false
) -> void:
	canvas.draw_rect(rect, bg_col)
	var w := rect.size.x * clampf(ratio, 0.0, 1.0)
	if w > 0.5:
		var x := rect.end.x - w if mirror else rect.position.x
		canvas.draw_rect(Rect2(x, rect.position.y, w, rect.size.y), fill_col)
	if border_col.a > 0.01:
		canvas.draw_rect(rect, border_col, false, 1.0)

## 精致金石滑块轨
static func draw_slider_track(
	canvas: CanvasItem,
	track: Rect2,
	ratio: float,
	accent_col: Color = T.ACCENT_GOLD,
	active: bool = false
) -> void:
	var r := clampf(ratio, 0.0, 1.0)
	canvas.draw_rect(track, T.BG_SLOT)
	canvas.draw_rect(Rect2(track.position, Vector2(track.size.x * r, track.size.y)), accent_col)
	canvas.draw_rect(track, T.HAIRLINE_GOLD if active else T.HAIRLINE, false, 1.0)
	var thumb_x := track.position.x + track.size.x * r
	var thumb_rect := Rect2(thumb_x - 5.0, track.get_center().y - 7.0, 10.0, 14.0)
	var thumb_poly := oct_poly(thumb_rect, 2.5)
	canvas.draw_colored_polygon(thumb_poly, T.ACCENT_GOLD_BRIGHT if active else T.TEXT_PRIMARY)
	canvas.draw_polyline(oct_outline(thumb_poly), T.BG_VOID, 1.2, true)

## 微徽标（流派 / 形态链 / 耗气角标）
static func draw_badge_chip(
	canvas: CanvasItem,
	font: Font,
	rect: Rect2,
	text: String,
	bg_col: Color,
	border_col: Color,
	text_col: Color,
	font_size: int = 11
) -> void:
	var poly := oct_poly(rect, 3.0)
	canvas.draw_colored_polygon(poly, bg_col)
	if border_col.a > 0.01:
		canvas.draw_polyline(oct_outline(poly), border_col, 1.0, true)
	var fsz := fit_font_size(font, text, font_size, rect.size.x - 6.0, 9)
	draw_centered_text(canvas, font, rect, text, fsz, text_col, -0.5)

static func fit_font_size(font: Font, text: String, max_size: int, max_width: float, min_size: int = 10) -> int:
	if font == null or text.is_empty():
		return max_size
	var sz := max_size
	var limit := maxf(16.0, max_width)
	while sz > min_size and font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, sz).x > limit:
		sz -= 1
	return sz

static func draw_centered_text(
	canvas: CanvasItem,
	font: Font,
	rect: Rect2,
	text: String,
	size: int,
	color: Color,
	y_offset: float = 0.0
) -> void:
	if font == null or text.is_empty():
		return
	var ascent := font.get_ascent(size)
	var descent := font.get_descent(size)
	var baseline_y := rect.get_center().y + (ascent - descent) * 0.5 + y_offset
	canvas.draw_string(font, Vector2(rect.position.x, baseline_y), text, HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, size, color)

static func draw_gold_rule(canvas: CanvasItem, from: Vector2, to: Vector2, color: Color = T.HAIRLINE_GOLD, diamond: bool = true) -> void:
	canvas.draw_line(from, to, color, 1.0)
	if diamond:
		var mid := (from + to) * 0.5
		var d := 3.0
		var pts := PackedVector2Array([
			mid + Vector2(0.0, -d),
			mid + Vector2(d, 0.0),
			mid + Vector2(0.0, d),
			mid + Vector2(-d, 0.0),
		])
		canvas.draw_colored_polygon(pts, T.ACCENT_GOLD)
