class_name SelectView
extends RefCounted
## 「暗金玄玉」动态 N 角色选人盘（数据驱动 character-roster.json，支持 2..16 名角色自适应网格）

const T = preload("res://scripts/ui/ui_theme_tokens.gd")
const P = preload("res://scripts/ui/ui_primitives.gd")

const GRID_AREA := Rect2(244.0, 100.0, 312.0, 156.0)
const ASSIST_AREA := Rect2(244.0, 282.0, 312.0, 74.0)
const STAGE_PREVIEW_RECT := Rect2(284.0, 386.0, 232.0, 106.0)

func _grid_rects(total_tiles: int) -> Array:
	var rects: Array = []
	if total_tiles <= 3:
		# N=2 双璧玄玉牌 + 随机令：大气单排三碑
		var w := 96.0
		var h := 132.0
		var gap := 12.0
		var total_w := float(total_tiles) * w + float(maxi(0, total_tiles - 1)) * gap
		var start_x := GRID_AREA.position.x + (GRID_AREA.size.x - total_w) * 0.5
		var start_y := GRID_AREA.position.y + 10.0
		for i in total_tiles:
			rects.append(Rect2(start_x + float(i) * (w + gap), start_y, w, h))
		return rects

	# N>=3 自动流式排布为多列玄玉印谱网格（3..16 名角色零改代码）
	var cols := 3 if total_tiles <= 6 else (4 if total_tiles <= 12 else 5)
	var rows := ceili(float(total_tiles) / float(cols))
	var gap_x := 8.0 if cols <= 4 else 6.0
	var gap_y := 8.0 if rows <= 3 else 4.0
	var cell_w := floorf((GRID_AREA.size.x - gap_x * float(cols - 1)) / float(cols))
	var cell_h := floorf(minf(72.0, (GRID_AREA.size.y - gap_y * float(rows - 1)) / float(rows)))
	var used_h := float(rows) * cell_h + float(rows - 1) * gap_y
	var top_y := GRID_AREA.position.y + maxf(0.0, (GRID_AREA.size.y - used_h) * 0.5)
	for i in total_tiles:
		var r := i / cols
		var c := i % cols
		var row_count := mini(cols, total_tiles - r * cols)
		var row_w := float(row_count) * cell_w + float(maxi(0, row_count - 1)) * gap_x
		var row_x := GRID_AREA.position.x + (GRID_AREA.size.x - row_w) * 0.5
		rects.append(Rect2(row_x + float(c) * (cell_w + gap_x), top_y + float(r) * (cell_h + gap_y), cell_w, cell_h))
	return rects

func build_menu(arena, router) -> Array:
	var out: Array = []
	var roster: Array = router.get_roster()
	var total := roster.size() + 1 # +1 随机令
	var rects := _grid_rects(total)
	for i in roster.size():
		var entry: Dictionary = roster[i]
		out.append([str(entry.get("name", "角色%d" % (i + 1))), rects[i], "pick" + str(i)])
	out.append(["随机", rects[roster.size()], "pick" + str(roster.size())])

	var assists: Array = router.get_assists()
	var a_w := 98.0
	var a_gap := 9.0
	for i in assists.size():
		var a: Dictionary = assists[i]
		out.append([str(a.get("name", arena.ASSIST_NAMES[i])), Rect2(ASSIST_AREA.position.x + float(i) * (a_w + a_gap), ASSIST_AREA.position.y, a_w, ASSIST_AREA.size.y), "assist" + str(i)])

	out.append(["选择 1P", Rect2(548.0, 20.0, 108.0, 32.0), "slot0"])
	out.append(["选择 " + ("人机" if arena.mode == 0 else "2P"), Rect2(664.0, 20.0, 116.0, 32.0), "slot1"])
	out.append(["‹", Rect2(244.0, 416.0, 32.0, 46.0), "stage_prev"])
	out.append(["›", Rect2(524.0, 416.0, 32.0, 46.0), "stage_next"])
	out.append(["返回", Rect2(20.0, 528.0, 112.0, 44.0), "back"])
	out.append(["对局设置", Rect2(144.0, 528.0, 128.0, 44.0), "match"])
	out.append(["入场迎战", Rect2(604.0, 524.0, 176.0, 52.0), "start"])
	return out

func draw(canvas: CanvasItem, arena, router) -> void:
	var font: Font = arena.font
	var titlefont: Font = arena.titlefont
	var mono: Font = router.mono_font
	var roster: Array = router.get_roster()
	var assists: Array = router.get_assists()
	var stages_meta: Array = router.get_stages_meta()

	# 顶部栏
	P.draw_cinnabar_seal(canvas, titlefont, Vector2(20.0, 20.0), "选", 28.0, true)
	canvas.draw_string(titlefont, Vector2(58.0, 43.0), "选择出战蛊仙", HORIZONTAL_ALIGNMENT_LEFT, 280.0, 26, T.TEXT_PRIMARY)
	var mode_label := "王庭演武练功" if arena.training else ("人机宿命对决" if arena.mode == 0 else "同屏双人死斗")
	P.draw_badge_chip(canvas, font, Rect2(236.0, 22.0, 112.0, 24.0), mode_label, T.BG_ELEVATED, T.HAIRLINE_GOLD, T.ACCENT_GOLD, 11)
	canvas.draw_line(Vector2(20.0, 62.0), Vector2(780.0, 62.0), T.HAIRLINE, 1.0)

	# 左右 1P / 2P 立绘碑面
	_draw_portrait_tablet(canvas, arena, router, 0, roster, assists)
	_draw_portrait_tablet(canvas, arena, router, 1, roster, assists)

	# 中栏区块标题（清晰分组层级）
	var roster_title := "出战印谱 · %02d 席" % roster.size()
	canvas.draw_string(font, Vector2(244.0, 88.0), roster_title, HORIZONTAL_ALIGNMENT_LEFT, 200.0, 12, T.ACCENT_GOLD)
	canvas.draw_string(mono, Vector2(440.0, 88.0), "当前配置 %s" % ("1P" if arena.selected_slot == 0 else ("CPU" if arena.mode == 0 else "2P")), HORIZONTAL_ALIGNMENT_RIGHT, 116.0, 11, T.TEXT_SECONDARY)
	canvas.draw_line(Vector2(244.0, 94.0), Vector2(556.0, 94.0), T.HAIRLINE, 1.0)

	canvas.draw_string(font, Vector2(244.0, 272.0), "援护蛊仙 · 三选一", HORIZONTAL_ALIGNMENT_LEFT, 200.0, 12, T.ACCENT_GOLD)
	canvas.draw_line(Vector2(244.0, 277.0), Vector2(556.0, 277.0), T.HAIRLINE, 1.0)

	canvas.draw_string(font, Vector2(244.0, 376.0), "决战舞台", HORIZONTAL_ALIGNMENT_LEFT, 160.0, 12, T.ACCENT_GOLD)
	canvas.draw_line(Vector2(244.0, 381.0), Vector2(556.0, 381.0), T.HAIRLINE, 1.0)

	# 宽幅舞台缩略预览
	P.draw_jade_tablet(canvas, STAGE_PREVIEW_RECT, T.BG_PANEL, T.HAIRLINE_GOLD, T.HAIRLINE_DIM, T.CHAMFER_SM, false)
	var thumb_rect := Rect2(STAGE_PREVIEW_RECT.position + Vector2(6.0, 6.0), Vector2(STAGE_PREVIEW_RECT.size.x - 12.0, 64.0))
	if arena.selected_stage < 2:
		_draw_stage_thumb(canvas, arena, arena.selected_stage, thumb_rect)
		canvas.draw_rect(thumb_rect, Color(0.04, 0.05, 0.06, 0.18))
	else:
		canvas.draw_rect(thumb_rect, T.BG_SLOT)
		P.draw_centered_text(canvas, titlefont, thumb_rect, "宿 命 随 机", 18, T.ACCENT_GOLD)
	canvas.draw_rect(thumb_rect, T.HAIRLINE_GOLD, false, 1.0)

	var st_idx := clampi(arena.selected_stage, 0, stages_meta.size() - 1)
	var st_meta: Dictionary = stages_meta[st_idx]
	var st_name := str(st_meta.get("name", arena.STAGE_NAMES[st_idx]))
	var st_sub := str(st_meta.get("subtitle", ""))
	canvas.draw_string(font, Vector2(STAGE_PREVIEW_RECT.position.x + 8.0, STAGE_PREVIEW_RECT.end.y - 20.0), st_name, HORIZONTAL_ALIGNMENT_CENTER, STAGE_PREVIEW_RECT.size.x - 16.0, 13, T.TEXT_PRIMARY)
	canvas.draw_string(font, Vector2(STAGE_PREVIEW_RECT.position.x + 8.0, STAGE_PREVIEW_RECT.end.y - 6.0), st_sub, HORIZONTAL_ALIGNMENT_CENTER, STAGE_PREVIEW_RECT.size.x - 16.0, 10, T.TEXT_SECONDARY)

	# 绘制交互菜单项
	for i in arena.menu.size():
		_draw_menu_item(canvas, arena, router, i, arena.menu[i], roster, assists)

	# 底栏操作说明
	canvas.draw_line(Vector2(20.0, 514.0), Vector2(780.0, 514.0), T.HAIRLINE, 1.0)
	canvas.draw_string(font, Vector2(284.0, 554.0), "方向键切换 · Enter 选定 · Esc 返回主菜单", HORIZONTAL_ALIGNMENT_CENTER, 308.0, 12, T.TEXT_MUTED)

func _draw_stage_thumb(canvas: CanvasItem, arena, index: int, rect: Rect2) -> void:
	var key: String = arena.stage_picture(index)
	var tex: Texture2D = arena.pics.get(key)
	if tex == null:
		var stage_obj: Dictionary = arena.stages[index]
		var layers_keys: Array = stage_obj.get("layers", {}).get("keys", [])
		if not layers_keys.is_empty():
			tex = arena.pics.get(layers_keys[0])
	if tex != null:
		canvas.draw_texture_rect(tex, rect, false)
	else:
		canvas.draw_rect(rect, T.BG_ELEVATED)

func _draw_portrait_tablet(canvas: CanvasItem, arena, router, side: int, roster: Array, assists: Array) -> void:
	var font: Font = arena.font
	var titlefont: Font = arena.titlefont
	var mono: Font = router.mono_font
	var rect := Rect2(20.0 if side == 0 else 568.0, 76.0, 212.0, 424.0)
	var is_active_slot: bool = side == arena.selected_slot
	var side_accent := T.ACCENT_JADE if side == 0 else T.ACCENT_AMETHYST
	P.draw_jade_tablet(canvas, rect, T.BG_PANEL, T.HAIRLINE_GOLD_ACTIVE if is_active_slot else T.HAIRLINE_GOLD, T.HAIRLINE_DIM, T.CHAMFER_MD, is_active_slot)

	# 顶部玩家标识栏
	var side_tag := "1P" if side == 0 else ("CPU" if arena.mode == 0 else "2P")
	P.draw_badge_chip(canvas, mono, Rect2(rect.position.x + 12.0, rect.position.y + 10.0, 44.0, 20.0), side_tag, side_accent if is_active_slot else T.BG_ELEVATED, side_accent, T.TEXT_ON_GOLD if is_active_slot else T.TEXT_PRIMARY, 11)
	if is_active_slot:
		canvas.draw_string(font, Vector2(rect.position.x + 64.0, rect.position.y + 24.0), "正在选定", HORIZONTAL_ALIGNMENT_RIGHT, 136.0, 11, T.ACCENT_GOLD)
	canvas.draw_line(Vector2(rect.position.x + 12.0, rect.position.y + 36.0), Vector2(rect.end.x - 12.0, rect.position.y + 36.0), T.HAIRLINE, 1.0)

	var sel_idx: int = int(arena.select_heroes[side])
	var is_random: bool = sel_idx < 0 or sel_idx >= roster.size()

	# 立绘展示区
	var art_rect := Rect2(rect.position.x + 10.0, rect.position.y + 42.0, 192.0, 212.0)
	canvas.draw_rect(art_rect, T.with_alpha(T.BG_VOID, 0.52))
	if is_random:
		P.draw_centered_text(canvas, titlefont, Rect2(art_rect.position, Vector2(art_rect.size.x, 150.0)), "?", 84, T.ACCENT_GOLD)
		P.draw_centered_text(canvas, titlefont, Rect2(art_rect.position + Vector2(0.0, 148.0), Vector2(art_rect.size.x, 40.0)), "宿命随机", 22, T.TEXT_PRIMARY)
	else:
		var entry: Dictionary = roster[sel_idx]
		var entry_id := str(entry.get("id", "fy"))
		var base_id := str(entry.get("base_id", entry_id))
		var tex: Texture2D = arena.pics.get("stage4/" + entry_id + "-select")
		if tex == null:
			tex = arena.pics.get("portraits/big_" + entry_id)
		if tex == null:
			tex = arena.pics.get("stand_" + entry_id)
		if tex == null and base_id != entry_id:
			tex = arena.pics.get(arena.profile_select(base_id))
		if tex == null:
			tex = arena.pics.get("stand_" + base_id)
		if tex != null:
			var tsz := tex.get_size()
			var sc := minf((art_rect.size.x - 12.0) / maxf(1.0, tsz.x), (art_rect.size.y - 8.0) / maxf(1.0, tsz.y))
			var draw_sz := tsz * sc
			var origin := Vector2(art_rect.get_center().x - draw_sz.x * 0.5, art_rect.end.y - draw_sz.y - 2.0)
			if side == 1:
				canvas.draw_set_transform(Vector2(origin.x + draw_sz.x, origin.y), 0.0, Vector2(-1.0, 1.0))
				canvas.draw_texture_rect(tex, Rect2(Vector2.ZERO, draw_sz), false)
				canvas.draw_set_transform(Vector2.ZERO)
			else:
				canvas.draw_texture_rect(tex, Rect2(origin, draw_sz), false)
		else:
			P.draw_cinnabar_seal(canvas, titlefont, art_rect.get_center() - Vector2(36.0, 36.0), str(entry.get("seal", "仙")), 72.0, false, T.accent_for_hex(str(entry.get("accent", ""))))

		# 下半角色档案碑文
		var info_y := rect.position.y + 260.0
		var accent_col := T.accent_for_hex(str(entry.get("accent", "")), T.ACCENT_GOLD)
		var seal_glyph := str(entry.get("seal", "蛊"))
		P.draw_cinnabar_seal(canvas, titlefont, Vector2(rect.position.x + 12.0, info_y + 2.0), seal_glyph, 22.0, true, T.ACCENT_CINNABAR if side == 0 else T.ACCENT_AMETHYST_DARK)
		canvas.draw_string(titlefont, Vector2(rect.position.x + 42.0, info_y + 20.0), str(entry.get("name", "")), HORIZONTAL_ALIGNMENT_LEFT, 96.0, 22, T.TEXT_PRIMARY)
		P.draw_badge_chip(canvas, font, Rect2(rect.end.x - 86.0, info_y + 3.0, 74.0, 20.0), str(entry.get("school", "")), T.BG_ELEVATED, accent_col, accent_col, 10)

		# 形态觉醒链徽标（如：玄袍本尊 ▸ 春秋蝉 / 紫鬃龙威 ▸ 龙御上宾 ▸ 三气归来）
		var forms: Array = entry.get("forms", [])
		canvas.draw_string(font, Vector2(rect.position.x + 12.0, info_y + 42.0), "形态觉醒链", HORIZONTAL_ALIGNMENT_LEFT, 120.0, 10, T.TEXT_MUTED)
		_draw_form_chain(canvas, font, Rect2(rect.position.x + 12.0, info_y + 48.0, 188.0, 24.0), forms, accent_col)

		# 角色流派核心机制简述
		var summary := str(entry.get("summary", entry.get("archetype", "")))
		var sum_sz := P.fit_font_size(font, summary, 11, 188.0, 10)
		canvas.draw_string(font, Vector2(rect.position.x + 12.0, info_y + 92.0), summary, HORIZONTAL_ALIGNMENT_LEFT, 188.0, sum_sz, T.TEXT_SECONDARY)

	# 底部援护摘要条
	var assist_box := Rect2(rect.position.x + 12.0, rect.end.y - 48.0, 188.0, 36.0)
	P.draw_jade_tablet(canvas, assist_box, T.BG_SLOT, T.HAIRLINE, Color(0, 0, 0, 0), T.CHAMFER_XS, false)
	var a_idx := clampi(int(arena.supports[side]), 0, assists.size() - 1)
	var a_entry: Dictionary = assists[a_idx]
	var a_face_key: String = arena.mugshot(str(a_entry.get("id", arena.ASSIST_IDS[a_idx])))
	var a_tex: Texture2D = arena.pics.get(a_face_key)
	if a_tex != null:
		canvas.draw_texture_rect(a_tex, Rect2(assist_box.position + Vector2(6.0, 4.0), Vector2(28.0, 28.0)), false)
	canvas.draw_string(font, Vector2(assist_box.position.x + 42.0, assist_box.position.y + 15.0), "援护 · " + str(a_entry.get("name", "")), HORIZONTAL_ALIGNMENT_LEFT, 140.0, 12, T.TEXT_PRIMARY)
	canvas.draw_string(font, Vector2(assist_box.position.x + 42.0, assist_box.position.y + 30.0), str(a_entry.get("tag", "")) + " · " + str(a_entry.get("desc", "")), HORIZONTAL_ALIGNMENT_LEFT, 140.0, 10, T.TEXT_SECONDARY)

func _draw_form_chain(canvas: CanvasItem, font: Font, rect: Rect2, forms: Array, accent_col: Color) -> void:
	if forms.is_empty():
		return
	var count := forms.size()
	var arrow_w := 10.0
	var chip_w := floorf((rect.size.x - arrow_w * float(maxi(0, count - 1))) / float(count))
	var x := rect.position.x
	for i in count:
		var f_entry = forms[i]
		var label := str(f_entry.get("label", "")) if f_entry is Dictionary else str(f_entry)
		var is_peak := i == count - 1 and count > 1
		var bg := T.with_alpha(accent_col, 0.22) if is_peak else T.BG_SLOT
		var border := accent_col if is_peak else T.HAIRLINE_GOLD
		var txt_col := T.TEXT_PRIMARY if is_peak else T.TEXT_SECONDARY
		P.draw_badge_chip(canvas, font, Rect2(x, rect.position.y, chip_w, rect.size.y), label, bg, border, txt_col, 10)
		x += chip_w
		if i < count - 1:
			P.draw_centered_text(canvas, font, Rect2(x, rect.position.y, arrow_w, rect.size.y), "▸", 10, T.ACCENT_GOLD)
			x += arrow_w

func _draw_menu_item(canvas: CanvasItem, arena, router, index: int, m: Array, roster: Array, assists: Array) -> void:
	var font: Font = arena.font
	var titlefont: Font = arena.titlefont
	var mono: Font = router.mono_font
	var rect: Rect2 = m[1]
	var cmd: String = str(m[2])
	var active: bool = index == arena.selected
	var h_t: float = router.get_hover_t(index, active)

	if cmd.begins_with("pick"):
		var slot_idx := int(cmd.trim_prefix("pick"))
		var is_random := slot_idx >= roster.size()
		var p1_here: bool = int(arena.select_heroes[0]) == slot_idx
		var p2_here: bool = int(arena.select_heroes[1]) == slot_idx
		var chosen_here: bool = int(arena.select_heroes[arena.selected_slot]) == slot_idx
		var border_col := T.HAIRLINE_GOLD_ACTIVE if (active or chosen_here) else T.HAIRLINE_GOLD
		var fill_col := T.BG_PANEL.lerp(T.BG_ELEVATED, maxf(h_t, 0.55 if chosen_here else 0.0))
		P.draw_jade_tablet(canvas, rect, fill_col, border_col, T.HAIRLINE_DIM if rect.size.y >= 64.0 else Color(0, 0, 0, 0), T.CHAMFER_SM if rect.size.y >= 60.0 else T.CHAMFER_XS, active)

		var compact := rect.size.y < 76.0
		var top_pad := 18.0 if compact else 24.0
		var bottom_pad := 18.0 if compact else 28.0
		var face_size := minf(rect.size.x - 16.0, maxf(24.0, rect.size.y - top_pad - bottom_pad))
		var face_rect := Rect2(rect.get_center().x - face_size * 0.5, rect.position.y + top_pad, face_size, face_size)
		canvas.draw_rect(face_rect, T.BG_SLOT)
		if is_random:
			P.draw_centered_text(canvas, titlefont, face_rect, "?", int(clampf(face_size * 0.62, 16.0, 42.0)), T.ACCENT_GOLD)
		else:
			var entry: Dictionary = roster[slot_idx]
			var key: String = arena.mugshot(str(entry.get("id", "")))
			var tex: Texture2D = arena.pics.get(key)
			if tex == null:
				tex = arena.pics.get(arena.mugshot(str(entry.get("base_id", ""))))
			if tex != null:
				canvas.draw_texture_rect(tex, face_rect.grow(-2.0), false)
			else:
				P.draw_cinnabar_seal(canvas, titlefont, face_rect.get_center() - Vector2(face_size * 0.34, face_size * 0.34), str(entry.get("seal", "仙")), face_size * 0.68, false, T.accent_for_hex(str(entry.get("accent", ""))))
		canvas.draw_rect(face_rect, T.HAIRLINE, false, 1.0)

		# 右上角形态数微标（非紧凑格时显示）
		if not compact:
			var form_tag := "随机" if is_random else ("%d形态" % maxi(1, roster[slot_idx].get("forms", []).size()))
			P.draw_badge_chip(canvas, mono, Rect2(rect.end.x - 38.0, rect.position.y + 4.0, 34.0, 15.0), form_tag, T.BG_VOID, T.HAIRLINE_GOLD, T.ACCENT_GOLD, 9)

		# 1P / 2P 选定角标
		if p1_here or p2_here:
			var tag := ("1P" if p1_here else "") + ("·" if p1_here and p2_here else "") + (("CPU" if arena.mode == 0 else "2P") if p2_here else "")
			var tag_col := T.ACCENT_JADE if (p1_here and not p2_here) else (T.ACCENT_AMETHYST if (p2_here and not p1_here) else T.ACCENT_GOLD)
			P.draw_badge_chip(canvas, mono, Rect2(rect.position.x + 4.0, rect.position.y + 4.0, minf(rect.size.x - 8.0, 46.0), 15.0), tag, tag_col, Color(0, 0, 0, 0), T.TEXT_ON_GOLD, 9)

		var name_y := rect.end.y - (5.0 if compact else 9.0)
		var name_sz := P.fit_font_size(font, str(m[0]), 12 if compact else 14, rect.size.x - 8.0, 10)
		canvas.draw_string(font, Vector2(rect.position.x + 4.0, name_y), str(m[0]), HORIZONTAL_ALIGNMENT_CENTER, rect.size.x - 8.0, name_sz, T.ACCENT_GOLD_BRIGHT if (active or chosen_here) else T.TEXT_PRIMARY)
		return

	if cmd.begins_with("assist"):
		var a_idx := clampi(int(cmd.trim_prefix("assist")), 0, assists.size() - 1)
		var chosen_here: bool = int(arena.supports[arena.selected_slot]) == a_idx
		var a_entry: Dictionary = assists[a_idx]
		var fill_col := T.BG_PANEL.lerp(T.BG_ELEVATED, maxf(h_t, 0.65 if chosen_here else 0.0))
		P.draw_jade_tablet(canvas, rect, fill_col, T.HAIRLINE_GOLD_ACTIVE if (active or chosen_here) else T.HAIRLINE_GOLD, Color(0, 0, 0, 0), T.CHAMFER_SM, active)
		var icon_rect := Rect2(rect.position.x + 8.0, rect.position.y + 10.0, 32.0, 32.0)
		canvas.draw_rect(icon_rect, T.BG_SLOT)
		var a_tex: Texture2D = arena.pics.get(arena.mugshot(str(a_entry.get("id", arena.ASSIST_IDS[a_idx]))))
		if a_tex != null:
			canvas.draw_texture_rect(a_tex, icon_rect.grow(-2.0), false)
		canvas.draw_rect(icon_rect, T.ACCENT_GOLD if chosen_here else T.HAIRLINE, false, 1.0)
		canvas.draw_string(font, Vector2(rect.position.x + 44.0, rect.position.y + 24.0), str(a_entry.get("name", m[0])), HORIZONTAL_ALIGNMENT_LEFT, rect.size.x - 48.0, 12, T.ACCENT_GOLD_BRIGHT if chosen_here else T.TEXT_PRIMARY)
		canvas.draw_string(font, Vector2(rect.position.x + 44.0, rect.position.y + 40.0), str(a_entry.get("tag", "")), HORIZONTAL_ALIGNMENT_LEFT, rect.size.x - 48.0, 10, T.TEXT_SECONDARY)
		if chosen_here:
			canvas.draw_rect(Rect2(rect.position.x + 12.0, rect.end.y - 4.0, rect.size.x - 24.0, 2.0), T.ACCENT_GOLD)
		else:
			var short_desc := str(a_entry.get("desc", "")).split(" · ")[0]
			canvas.draw_string(font, Vector2(rect.position.x + 8.0, rect.end.y - 8.0), short_desc, HORIZONTAL_ALIGNMENT_CENTER, rect.size.x - 16.0, 10, T.TEXT_MUTED)
		return

	if cmd.begins_with("slot"):
		var s_idx := int(cmd.trim_prefix("slot"))
		var is_cur: bool = arena.selected_slot == s_idx
		P.draw_tab_pill(canvas, font, mono, rect, "0%d" % (s_idx + 1), str(m[0]), is_cur or active, h_t)
		return

	var is_primary := cmd == "start"
	var seal := "战" if is_primary else ""
	P.draw_jade_button(canvas, font, titlefont, rect, str(m[0]), active, h_t, "", seal, is_primary)
