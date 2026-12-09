class_name PauseMovelistView
extends RefCounted
## 「暗金玄玉 × 像素石刻」暂停菜单与分类出招表（OverlayLayer Z=105，稳居超必杀立绘 Z=90..92 之上）

const T = preload("res://scripts/ui/ui_theme_tokens.gd")
const P = preload("res://scripts/ui/ui_primitives.gd")

const CATEGORIES := [
	{"id": "normals", "label": "基础连斩", "slots": ["砍1", "砍2", "砍3", "砍4", "砍5", "砍6", "瞬步", "摔1"]},
	{"id": "directional", "label": "方向派生", "slots": ["砍技1", "砍技2", "背身", "跳砍"]},
	{"id": "skills", "label": "蛊术常招", "slots": ["招1", "招2", "招3", "跳招"]},
	{"id": "supers", "label": "百气必杀", "slots": ["必杀", "上必杀", "空中必杀"]},
	{"id": "ultimates", "label": "三百气超必杀", "slots": ["超必杀", "万解"]},
]

const PANEL_RECT := Rect2(256.0, 24.0, 520.0, 552.0)

func category_tab_rect(index: int) -> Rect2:
	var x0 := PANEL_RECT.position.x + 16.0
	var total_w := PANEL_RECT.size.x - 32.0
	var gap := 4.0
	var w := floorf((total_w - gap * float(CATEGORIES.size() - 1)) / float(CATEGORIES.size()))
	return Rect2(x0 + float(index) * (w + gap), PANEL_RECT.position.y + 56.0, w, 30.0)

func build_menu(arena) -> Array:
	var cat_idx := clampi(arena.move_list_page, 0, CATEGORIES.size() - 1)
	return [
		["继续对战", Rect2(28.0, 176.0, 208.0, 48.0), "resume"],
		["对局设置", Rect2(28.0, 234.0, 208.0, 46.0), "match"],
		["天工设置", Rect2(28.0, 290.0, 208.0, 46.0), "settings"],
		["再战一局", Rect2(28.0, 346.0, 208.0, 46.0), "start"],
		["返回选人", Rect2(28.0, 402.0, 208.0, 46.0), "select"],
		["查看 %dP" % ((1 - arena.move_list_side) + 1), Rect2(28.0, 472.0, 100.0, 38.0), "move_side"],
		["分类 %d/5" % (cat_idx + 1), Rect2(136.0, 472.0, 100.0, 38.0), "move_page"],
	]

func handle_click(arena, router, pos: Vector2) -> bool:
	for i in CATEGORIES.size():
		if category_tab_rect(i).has_point(pos):
			arena.move_list_page = i
			arena.build_menu()
			router.play_sfx("tab", arena.mix[1])
			arena.queue_redraw()
			return true
	return false

func is_over_interactive(pos: Vector2) -> bool:
	for i in CATEGORIES.size():
		if category_tab_rect(i).has_point(pos):
			return true
	return false

func draw(canvas: CanvasItem, arena, router) -> void:
	var font: Font = arena.font
	var titlefont: Font = arena.titlefont
	var mono: Font = router.mono_font

	# === 左栏：暂停标题与操作令 ===
	var left_box := Rect2(28.0, 24.0, 208.0, 132.0)
	P.draw_jade_tablet(canvas, left_box, T.BG_PANEL, T.HAIRLINE_GOLD, T.HAIRLINE_DIM, T.CHAMFER_MD, false, true)
	P.draw_cinnabar_seal(canvas, titlefont, Vector2(left_box.position.x + 14.0, left_box.position.y + 18.0), "停", 28.0, true)
	P.draw_calligraphy_text(canvas, titlefont, Vector2(left_box.position.x + 50.0, left_box.position.y + 42.0), "对局暂停", HORIZONTAL_ALIGNMENT_LEFT, 148.0, T.FONT_H2, T.TEXT_PRIMARY, 3)
	P.draw_gold_rule(canvas, Vector2(left_box.position.x + 14.0, left_box.position.y + 62.0), Vector2(left_box.end.x - 14.0, left_box.position.y + 62.0), T.HAIRLINE_GOLD, true)
	var stage_name := str(arena.stage_data.get("name", ""))
	var st_sz := P.fit_font_size(font, stage_name, T.FONT_SMALL, left_box.size.x - 24.0, 10)
	P.draw_pixel_text(canvas, font, Vector2(left_box.position.x + 12.0, left_box.position.y + 88.0), stage_name, HORIZONTAL_ALIGNMENT_LEFT, left_box.size.x - 24.0, st_sz, T.ACCENT_GOLD_BRIGHT)
	P.draw_pixel_text(canvas, font, Vector2(left_box.position.x + 12.0, left_box.position.y + 114.0), "Esc 返回对战 · Q/E 切换分类", HORIZONTAL_ALIGNMENT_LEFT, left_box.size.x - 24.0, T.FONT_SMALL, T.TEXT_MUTED)

	# 左侧按钮
	for i in arena.menu.size():
		var m: Array = arena.menu[i]
		var active: bool = i == arena.selected
		var h_t: float = router.get_hover_t(i, active)
		var is_primary := str(m[2]) == "resume"
		P.draw_jade_button(canvas, font, titlefont, m[1], str(m[0]), active, h_t, "", "续" if is_primary else "", is_primary)

	var hint_box := Rect2(28.0, 524.0, 208.0, 52.0)
	P.draw_jade_tablet(canvas, hint_box, T.with_alpha(T.BG_PANEL, 0.92), T.HAIRLINE_GOLD, Color(0, 0, 0, 0), T.CHAMFER_XS, false)
	P.draw_pixel_text(canvas, font, Vector2(hint_box.position.x + 12.0, hint_box.position.y + 21.0), "按键随天工设置实时更新", HORIZONTAL_ALIGNMENT_LEFT, 184.0, T.FONT_SMALL, T.TEXT_SECONDARY)
	P.draw_pixel_text(canvas, font, Vector2(hint_box.position.x + 12.0, hint_box.position.y + 40.0), "暂停期间对局时钟完全冻结", HORIZONTAL_ALIGNMENT_LEFT, 184.0, T.FONT_SMALL, T.TEXT_MUTED)

	# === 右栏：分类出招碑谱 ===
	P.draw_jade_tablet(canvas, PANEL_RECT, T.BG_PANEL, T.HAIRLINE_GOLD, T.HAIRLINE_DIM, T.CHAMFER_LG, false, true)
	if arena.fighters.is_empty():
		return

	var side: int = clampi(arena.move_list_side, 0, arena.fighters.size() - 1)
	var fighter = arena.fighters[side]

	# 角色头部信息
	var portrait_rect := Rect2(PANEL_RECT.position.x + 16.0, PANEL_RECT.position.y + 12.0, 36.0, 36.0)
	canvas.draw_rect(portrait_rect, T.BG_SLOT)
	var p_key: String = arena.profile_face(fighter.profile_id)
	if not arena.pics.has(p_key):
		p_key = arena.profile_select(fighter.profile_id)
	var p_tex: Texture2D = arena.pics.get(p_key)
	if p_tex != null:
		canvas.draw_texture_rect(p_tex, portrait_rect.grow(-2.0), false)
	canvas.draw_rect(portrait_rect, T.PIXEL_OUTLINE, false, 2.0)
	canvas.draw_rect(portrait_rect.grow(-1.0), T.HAIRLINE_GOLD, false, 1.0)

	var side_col := T.ACCENT_JADE if side == 0 else T.ACCENT_AMETHYST
	P.draw_badge_chip(canvas, mono, Rect2(PANEL_RECT.position.x + 60.0, PANEL_RECT.position.y + 20.0, 34.0, 20.0), "%dP" % (side + 1), T.BG_SLOT, side_col, T.ACCENT_JADE_BRIGHT if side == 0 else T.ACCENT_AMETHYST, T.FONT_SMALL)
	P.draw_calligraphy_text(canvas, titlefont, Vector2(PANEL_RECT.position.x + 102.0, PANEL_RECT.position.y + 39.0), str(fighter.profile.title), HORIZONTAL_ALIGNMENT_LEFT, 210.0, T.FONT_H2, T.TEXT_PRIMARY, 2)

	# 形态标签与当前气量
	var form_name := str(fighter.get_art_config().get("form_label", fighter.profile.title))
	P.draw_badge_chip(canvas, font, Rect2(PANEL_RECT.end.x - 196.0, PANEL_RECT.position.y + 18.0, 88.0, 24.0), form_name, T.BG_ELEVATED, T.HAIRLINE_GOLD, T.ACCENT_GOLD_BRIGHT, T.FONT_SMALL)
	P.draw_badge_chip(canvas, mono, Rect2(PANEL_RECT.end.x - 100.0, PANEL_RECT.position.y + 18.0, 84.0, 24.0), "气 %d" % roundi(fighter.qi), T.BG_SLOT, T.ACCENT_JADE if fighter.qi >= 100.0 else T.HAIRLINE, T.ACCENT_GOLD_BRIGHT if fighter.qi >= 100.0 else T.TEXT_SECONDARY, T.FONT_SMALL)

	# 5 个出招分类页签
	var cat_idx := clampi(arena.move_list_page, 0, CATEGORIES.size() - 1)
	for i in CATEGORIES.size():
		P.draw_tab_pill(canvas, font, mono, category_tab_rect(i), "", CATEGORIES[i].label, i == cat_idx, 0.0)

	canvas.draw_rect(Rect2(PANEL_RECT.position.x + 16.0, PANEL_RECT.position.y + 94.0, PANEL_RECT.size.x - 32.0, 1.0), T.HAIRLINE_GOLD)

	# 招式列表区
	var all_rows: Array = arena.move_list_rows(fighter, side)
	var by_slot: Dictionary = {}
	for row in all_rows:
		by_slot[str(row[1])] = row

	var wanted_slots: Array = CATEGORIES[cat_idx].slots
	var visible_rows: Array = []
	if cat_idx in [3, 4]:
		var super_slots := ["必杀", "上必杀", "超必杀", "空中必杀", "万解", "专属觉醒"]
		for slot in super_slots:
			var cost := int(fighter.moves.get(slot, {}).get("qi", 0))
			if by_slot.has(slot) and (cost >= 300 or slot in ["万解", "专属觉醒"]) == (cat_idx == 4):
				visible_rows.append(by_slot[slot])
	else:
		for slot in wanted_slots:
			if by_slot.has(slot):
				visible_rows.append(by_slot[slot])

	var row_y := PANEL_RECT.position.y + 104.0
	var row_h := 44.0 if visible_rows.size() <= 7 else 40.0
	for i in visible_rows.size():
		var row: Array = visible_rows[i] # [key_str, slot, move_name, req_str]
		var slot: String = str(row[1])
		var move_dict: Dictionary = fighter.moves.get(slot, {})
		var r_rect := Rect2(PANEL_RECT.position.x + 16.0, row_y + float(i) * (row_h + 4.0), PANEL_RECT.size.x - 32.0, row_h)
		canvas.draw_rect(r_rect, T.BG_ROW_ALT if i % 2 == 0 else T.BG_SLOT)
		canvas.draw_rect(r_rect, T.PIXEL_OUTLINE, false, 1.0)

		# 左侧实时映射像素键帽
		var key_text := str(row[0])
		var cap_rect := Rect2(r_rect.position.x + 8.0, r_rect.position.y + 7.0, 128.0, r_rect.size.y - 14.0)
		P.draw_keycap(canvas, mono, cap_rect, key_text, false)

		# 中间招式名与图标
		var name_x := r_rect.position.x + 148.0
		var has_icon := _draw_move_icon(canvas, arena, fighter, slot, Vector2(name_x + 10.0, r_rect.get_center().y), 20.0)
		var text_x := name_x + (26.0 if has_icon else 0.0)
		var move_name := str(row[2])
		var req_str := str(row[3])
		var qi_cost := int(move_dict.get("qi", 0))
		if qi_cost > 0 and req_str == "%d 气" % qi_cost:
			req_str = ""
		var name_w := r_rect.end.x - text_x - 116.0
		var name_sz := P.fit_font_size(font, move_name, T.FONT_BODY, name_w, T.FONT_SMALL)
		if req_str.is_empty():
			P.draw_pixel_text(canvas, font, Vector2(text_x, r_rect.get_center().y + 5.0), move_name, HORIZONTAL_ALIGNMENT_LEFT, name_w, name_sz, T.TEXT_PRIMARY)
		else:
			P.draw_pixel_text(canvas, font, Vector2(text_x, r_rect.position.y + 18.0), move_name, HORIZONTAL_ALIGNMENT_LEFT, name_w, name_sz, T.TEXT_PRIMARY)
			var req_sz := P.fit_font_size(font, req_str, T.FONT_SMALL, name_w, 10)
			P.draw_pixel_text(canvas, font, Vector2(text_x, r_rect.position.y + 34.0), req_str, HORIZONTAL_ALIGNMENT_LEFT, name_w, req_sz, T.TEXT_SECONDARY)

		# 右侧耗气 / 类型角标
		var badge_rect := Rect2(r_rect.end.x - 98.0, r_rect.position.y + 8.0, 90.0, r_rect.size.y - 16.0)
		if qi_cost >= 300:
			var enough: bool = fighter.qi >= float(qi_cost)
			P.draw_badge_chip(canvas, mono, badge_rect, "%d 气" % qi_cost, T.ACCENT_CINNABAR_DARK if enough else T.BG_VOID, T.ACCENT_CINNABAR_BRIGHT if enough else T.HAIRLINE, T.TEXT_PRIMARY if enough else T.TEXT_MUTED, T.FONT_SMALL)
		elif qi_cost >= 100:
			var enough: bool = fighter.qi >= float(qi_cost)
			P.draw_badge_chip(canvas, mono, badge_rect, "%d 气" % qi_cost, T.with_alpha(T.ACCENT_GOLD, 0.24) if enough else T.BG_VOID, T.ACCENT_GOLD if enough else T.HAIRLINE, T.ACCENT_GOLD_BRIGHT if enough else T.TEXT_MUTED, T.FONT_SMALL)
		elif qi_cost > 0:
			P.draw_badge_chip(canvas, mono, badge_rect, "%d 气" % qi_cost, T.BG_ELEVATED, T.HAIRLINE_GOLD, T.ACCENT_GOLD_BRIGHT, T.FONT_SMALL)
		elif slot == "瞬步":
			P.draw_badge_chip(canvas, mono, badge_rect, "耐力", T.BG_ELEVATED, T.ACCENT_JADE, T.ACCENT_JADE_BRIGHT, T.FONT_SMALL)
		elif slot == "万解":
			P.draw_badge_chip(canvas, font, badge_rect, "形态觉醒", T.BG_ELEVATED, T.ACCENT_GOLD, T.ACCENT_GOLD_BRIGHT, T.FONT_SMALL)
		else:
			var tag := _slot_short_tag(slot)
			P.draw_badge_chip(canvas, mono, badge_rect, tag, T.BG_VOID, T.HAIRLINE, T.TEXT_MUTED, T.FONT_SMALL)

	# 底部命中派生连段路线碑区
	var footer_rect := Rect2(PANEL_RECT.position.x + 16.0, PANEL_RECT.end.y - 76.0, PANEL_RECT.size.x - 32.0, 62.0)
	P.draw_jade_tablet(canvas, footer_rect, T.BG_SLOT, T.HAIRLINE_GOLD, Color(0, 0, 0, 0), T.CHAMFER_XS, false)
	P.draw_pixel_text(canvas, font, Vector2(footer_rect.position.x + 12.0, footer_rect.position.y + 18.0), "核心命中派生连段", HORIZONTAL_ALIGNMENT_LEFT, 200.0, T.FONT_SMALL, T.ACCENT_GOLD_BRIGHT)
	var ry := footer_rect.position.y + 36.0
	for route in fighter.profile.routes:
		var names: Array = route.map(func(s): return str(fighter.moves.get(s, {}).get("name", s)))
		var line := "  >  ".join(names)
		var lsz := P.fit_font_size(font, line, T.FONT_SMALL, footer_rect.size.x - 24.0, 10)
		P.draw_pixel_text(canvas, font, Vector2(footer_rect.position.x + 12.0, ry), line, HORIZONTAL_ALIGNMENT_LEFT, footer_rect.size.x - 24.0, lsz, T.TEXT_PRIMARY)
		ry += 18.0

func _draw_move_icon(canvas: CanvasItem, arena, fighter, slot: String, center: Vector2, span: float) -> bool:
	if not arena.pixel_atlases.has("stage3c/C-icons"):
		return false
	var index := int(fighter.get_art_config().get("move_icons", {}).get(slot, -1))
	if index < 0:
		return false
	var frames: Array = arena.pixel_atlases["stage3c/C-icons"]
	if index >= frames.size():
		return false
	canvas.draw_texture_rect(frames[index], Rect2((center - Vector2(span * 0.5, span * 0.5)).round(), Vector2(span, span)), false)
	return true

func _slot_short_tag(slot: String) -> String:
	if slot.begins_with("砍") and slot.length() == 2:
		return "第 %s 段" % slot.right(1)
	match slot:
		"摔1": return "投技"
		"背身": return "逆向"
		"跳砍": return "空战"
		"砍技1": return "下段"
		"砍技2": return "挑空"
	return "常招"
