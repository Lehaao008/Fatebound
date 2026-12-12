class_name TitleView
extends RefCounted
## 「暗金玄玉 × 像素石刻」主标题页：左 40% 仙侠书法主标与四枚像素雕刻玄玉令，右 60% 王庭意境视觉与底部像素键位栏

const T = preload("res://scripts/ui/ui_theme_tokens.gd")
const P = preload("res://scripts/ui/ui_primitives.gd")

const COMMAND_SPECS := [
	{"cmd": "cpu", "label": "人机宿命对决", "sub": "单人演武 · 迎战天庭龙公", "seal": "战"},
	{"cmd": "pvp", "label": "同屏双人死斗", "sub": "本地切磋 · 1P 与 2P 对弈", "seal": "双"},
	{"cmd": "training", "label": "王庭演武练功", "sub": "无限回气 · 判定与单帧步进", "seal": "练"},
	{"cmd": "settings", "label": "天工设置改键", "sub": "键位手柄 · 画面与音律混音", "seal": "工"},
]

func build_menu(_arena) -> Array:
	var out: Array = []
	for i in COMMAND_SPECS.size():
		var spec: Dictionary = COMMAND_SPECS[i]
		out.append([spec.label, Rect2(44.0, 212.0 + float(i) * 68.0, 268.0, 56.0), spec.cmd])
	return out

func draw(canvas: CanvasItem, arena, router) -> void:
	var font: Font = arena.font
	var titlefont: Font = arena.titlefont
	var mono: Font = router.mono_font
	var enter_t := T.ease_out_cubic(router.view_enter_t)
	var slide_x := roundf((1.0 - enter_t) * -14.0)

	# 顶部眉标：朱砂像素石印 + 静雅副题
	P.draw_cinnabar_seal(canvas, titlefont, Vector2(44.0 + slide_x, 50.0), "蛊", 24.0, true)
	P.draw_pixel_text(canvas, font, Vector2(76.0 + slide_x, 67.0), "蛊 真 人 · 宿 命 篇", HORIZONTAL_ALIGNMENT_LEFT, 260.0, T.FONT_BODY, T.ACCENT_GOLD_BRIGHT)

	# 仙侠书法主标（MaShanZheng 52px + 深墨硬投影与像素墨边）
	var title_pos := Vector2(40.0 + slide_x, 134.0)
	P.draw_calligraphy_text(canvas, titlefont, title_pos, "宿命决战", HORIZONTAL_ALIGNMENT_LEFT, -1, T.FONT_DISPLAY, T.TEXT_PRIMARY, 5)

	var sub_pos := Vector2(44.0 + slide_x, 170.0)
	P.draw_calligraphy_text(canvas, titlefont, sub_pos, "王 庭 之 役", HORIZONTAL_ALIGNMENT_LEFT, -1, T.FONT_H2, T.ACCENT_GOLD, 3)

	P.draw_gold_rule(canvas, Vector2(44.0 + slide_x, 190.0), Vector2(312.0 + slide_x, 190.0), T.HAIRLINE_GOLD, true)

	# 四枚像素雕刻切角玄玉令（悬停暗金条滑入 + 4px 轻位移）
	for i in arena.menu.size():
		var m: Array = arena.menu[i]
		var spec: Dictionary = COMMAND_SPECS[mini(i, COMMAND_SPECS.size() - 1)]
		var active: bool = i == arena.selected
		var h_t: float = router.get_hover_t(i, active)
		var base_rect: Rect2 = m[1]
		var draw_rect := Rect2(base_rect.position + Vector2(slide_x + roundf(h_t * 4.0), 0.0), base_rect.size)
		P.draw_jade_button(canvas, font, titlefont, draw_rect, spec.label, active, h_t, spec.sub, spec.seal, false)

	# 右侧远景静雅竖碑角印（不遮挡右侧 60% 王庭意境图）
	var crest_rect := Rect2(738.0, 34.0, 38.0, 116.0)
	P.draw_jade_tablet(canvas, crest_rect, T.with_alpha(T.BG_PANEL, 0.84), T.HAIRLINE_GOLD, Color(0, 0, 0, 0), T.CHAMFER_XS, false, false)
	var vertical_chars := ["宿", "命", "王", "庭"]
	for idx in vertical_chars.size():
		var char_rect := Rect2(crest_rect.position.x, crest_rect.position.y + 8.0 + float(idx) * 25.0, crest_rect.size.x, 24.0)
		P.draw_centered_text(canvas, titlefont, char_rect, vertical_chars[idx], T.FONT_H3, T.ACCENT_GOLD_BRIGHT if idx < 2 else T.TEXT_SECONDARY, 0.0, true)

	# 底部像素键位提示条
	var size: Vector2 = arena.get_viewport_rect().size
	var offset: Vector2 = router.panel_offset()
	var footer := Rect2(-offset.x, size.y - offset.y - 44.0, size.x, 44.0)
	canvas.draw_rect(footer, T.with_alpha(T.BG_VOID, 0.90))
	canvas.draw_rect(Rect2(footer.position, Vector2(footer.size.x, 2.0)), T.PIXEL_OUTLINE)
	canvas.draw_rect(Rect2(footer.position + Vector2(0.0, 2.0), Vector2(footer.size.x, 1.0)), T.HAIRLINE_GOLD)

	canvas.draw_set_transform(Vector2(0.0, footer.position.y - 556.0))
	var hx := 28.0
	var hints := [
		["↑↓", "选择"],
		["Enter", "确认"],
		["Alt+Enter", "全屏"],
		["手柄 A/B", "操控"],
	]
	for pair in hints:
		var cap_w := maxf(36.0, ceilf(mono.get_string_size(pair[0], HORIZONTAL_ALIGNMENT_LEFT, -1, T.FONT_SMALL).x + 14.0))
		P.draw_keycap(canvas, mono, Rect2(hx, 567.0, cap_w, 22.0), pair[0], false)
		hx += cap_w + 6.0
		P.draw_pixel_text(canvas, font, Vector2(hx, 583.0), pair[1], HORIZONTAL_ALIGNMENT_LEFT, 80.0, T.FONT_SMALL, T.TEXT_SECONDARY)
		hx += ceilf(font.get_string_size(pair[1], HORIZONTAL_ALIGNMENT_LEFT, -1, T.FONT_SMALL).x) + 18.0

	# 底部右侧暗金玄玉像素版本徽标（Fatebound Alpha0.2）
	var version_badge := Rect2(604.0, 567.0, 168.0, 22.0)
	P.draw_badge_chip(canvas, mono, version_badge, "Fatebound Alpha0.2", T.with_alpha(T.BG_ELEVATED, 0.92), T.HAIRLINE_GOLD, T.ACCENT_GOLD_BRIGHT, T.FONT_SMALL)
	canvas.draw_set_transform(Vector2.ZERO)
