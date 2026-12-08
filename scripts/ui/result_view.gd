class_name ResultView
extends RefCounted
## 「暗金玄玉」结算碑文页（OverlayLayer Z=105）

const T = preload("res://scripts/ui/ui_theme_tokens.gd")
const P = preload("res://scripts/ui/ui_primitives.gd")

func build_menu(_arena) -> Array:
	return [
		["再战一局", Rect2(420.0, 428.0, 332.0, 48.0), "start"],
		["返回选人", Rect2(420.0, 488.0, 160.0, 44.0), "select"],
		["返回主菜单", Rect2(592.0, 488.0, 160.0, 44.0), "back"],
	]

func draw(canvas: CanvasItem, arena, router) -> void:
	var font: Font = arena.font
	var titlefont: Font = arena.titlefont
	var mono: Font = router.mono_font

	var left_stele := Rect2(24.0, 36.0, 356.0, 528.0)
	var right_stele := Rect2(396.0, 36.0, 380.0, 528.0)
	P.draw_jade_tablet(canvas, left_stele, T.BG_PANEL, T.HAIRLINE_GOLD, T.HAIRLINE_DIM, T.CHAMFER_LG, false)
	P.draw_jade_tablet(canvas, right_stele, T.BG_PANEL, T.HAIRLINE_GOLD, T.HAIRLINE_DIM, T.CHAMFER_LG, false)

	var summary: Array = arena.match_stats if arena.match_stats.size() == 2 else [
		{"combo": 0, "damage": 0.0, "parries": 0, "ticks": 0},
		{"combo": 0, "damage": 0.0, "parries": 0, "ticks": 0},
	]

	# === 左碑：胜者立绘、篆印与名言 ===
	var seal_glyph := "平" if arena.match_winner < 0 else "胜"
	P.draw_cinnabar_seal(canvas, titlefont, Vector2(left_stele.position.x + 16.0, left_stele.position.y + 16.0), seal_glyph, 28.0, true)
	titlefont.draw_string_outline(canvas.get_canvas_item(), Vector2(left_stele.position.x, left_stele.position.y + 70.0), arena.finish, HORIZONTAL_ALIGNMENT_CENTER, left_stele.size.x, 38, 4, T.BG_VOID)
	canvas.draw_string(titlefont, Vector2(left_stele.position.x, left_stele.position.y + 70.0), arena.finish, HORIZONTAL_ALIGNMENT_CENTER, left_stele.size.x, 38, T.TEXT_PRIMARY)

	var stage_sub := str(arena.stage_data.get("name", ""))
	canvas.draw_string(font, Vector2(left_stele.position.x, left_stele.position.y + 94.0), stage_sub, HORIZONTAL_ALIGNMENT_CENTER, left_stele.size.x, 12, T.TEXT_SECONDARY)

	var art_frame := Rect2(left_stele.position.x + 20.0, left_stele.position.y + 108.0, 316.0, 286.0)
	canvas.draw_rect(art_frame, T.with_alpha(T.BG_VOID, 0.56))
	canvas.draw_rect(art_frame, T.HAIRLINE, false, 1.0)

	if arena.match_winner >= 0 and arena.match_winner < arena.fighters.size():
		var f = arena.fighters[arena.match_winner]
		var id: String = arena.ids[f.hero]
		var profile: String = arena.result_profiles[arena.match_winner] if arena.result_profiles.size() == 2 else f.profile_id
		var portrait_key: String = arena.result_portrait(profile)
		var tex: Texture2D = arena.pics.get(portrait_key)
		if tex == null:
			var winner_pose: Dictionary = arena.stage3c_pose(f, true, profile)
			if not winner_pose.is_empty():
				tex = winner_pose.texture
			elif f.profile.animation.use_legacy_variant and arena.pixel_motion.has("lg-combat"):
				tex = arena.pixel_motion["lg-combat"][11]
			else:
				tex = arena.pixel_pose(f, true)
		if tex == null:
			tex = arena.pics.get("stand_" + id)
		if tex != null:
			var tsz := tex.get_size()
			var sc := minf((art_frame.size.x - 16.0) / maxf(1.0, tsz.x), (art_frame.size.y - 12.0) / maxf(1.0, tsz.y))
			var dsz := tsz * sc
			canvas.draw_texture_rect(tex, Rect2(Vector2(art_frame.get_center().x - dsz.x * 0.5, art_frame.end.y - dsz.y - 4.0), dsz), false)

		var quote: String = str(f.profile.hud_theme.quote)
		var q_sz := P.fit_font_size(titlefont, quote, 17, left_stele.size.x - 32.0, 12)
		canvas.draw_string(titlefont, Vector2(left_stele.position.x + 16.0, left_stele.end.y - 84.0), quote, HORIZONTAL_ALIGNMENT_CENTER, left_stele.size.x - 32.0, q_sz, T.ACCENT_GOLD)
	else:
		P.draw_centered_text(canvas, titlefont, art_frame, "旗鼓相当", 28, T.TEXT_SECONDARY)

	# 比分碑座
	var score_box := Rect2(left_stele.position.x + 76.0, left_stele.end.y - 58.0, 204.0, 40.0)
	P.draw_jade_tablet(canvas, score_box, T.BG_SLOT, T.HAIRLINE_GOLD, Color(0, 0, 0, 0), T.CHAMFER_XS, false)
	P.draw_centered_text(canvas, mono, score_box, "%d  :  %d" % [arena.round_wins[0], arena.round_wins[1]], 22, T.ACCENT_GOLD_BRIGHT)

	# === 右碑：对局战绩碑文 ===
	canvas.draw_string(titlefont, Vector2(right_stele.position.x + 24.0, right_stele.position.y + 48.0), "对局战绩碑文", HORIZONTAL_ALIGNMENT_LEFT, 260.0, 26, T.TEXT_PRIMARY)
	P.draw_gold_rule(canvas, Vector2(right_stele.position.x + 24.0, right_stele.position.y + 64.0), Vector2(right_stele.end.x - 24.0, right_stele.position.y + 64.0), T.HAIRLINE_GOLD, true)

	# 表头 1P / 2P
	var col_p1_x := right_stele.position.x + 188.0
	var col_p2_x := right_stele.position.x + 276.0
	P.draw_badge_chip(canvas, mono, Rect2(col_p1_x + 14.0, right_stele.position.y + 78.0, 48.0, 20.0), "1P", T.BG_SLOT, T.ACCENT_JADE, T.ACCENT_JADE, 11)
	var p2_tag := "CPU" if arena.mode == 0 else "2P"
	P.draw_badge_chip(canvas, mono, Rect2(col_p2_x + 14.0, right_stele.position.y + 78.0, 48.0, 20.0), p2_tag, T.BG_SLOT, T.ACCENT_AMETHYST, T.ACCENT_AMETHYST, 11)

	var stat_defs := [
		["最大连击", float(summary[0].combo), float(summary[1].combo), str(summary[0].combo), str(summary[1].combo)],
		["总伤害", float(summary[0].damage), float(summary[1].damage), str(roundi(summary[0].damage)), str(roundi(summary[1].damage))],
		["成功弹反 / 护印", float(summary[0].parries), float(summary[1].parries), str(summary[0].parries), str(summary[1].parries)],
		["实际战斗用时", float(summary[0].ticks), float(summary[1].ticks), "%.1fs" % (float(summary[0].ticks) / 60.0), "%.1fs" % (float(summary[1].ticks) / 60.0)],
	]

	for i in stat_defs.size():
		var row: Array = stat_defs[i]
		var y := right_stele.position.y + 114.0 + float(i) * 64.0
		var row_rect := Rect2(right_stele.position.x + 24.0, y, 332.0, 52.0)
		canvas.draw_rect(row_rect, T.BG_ROW_ALT if i % 2 == 0 else T.BG_SLOT)
		canvas.draw_rect(row_rect, T.HAIRLINE_DIM, false, 1.0)
		canvas.draw_string(font, Vector2(row_rect.position.x + 12.0, y + 26.0), row[0], HORIZONTAL_ALIGNMENT_LEFT, 148.0, 13, T.TEXT_PRIMARY)

		var p1_better: bool = row[1] > row[2] and i < 3
		var p2_better: bool = row[2] > row[1] and i < 3
		canvas.draw_string(mono, Vector2(col_p1_x, y + 26.0), row[3], HORIZONTAL_ALIGNMENT_CENTER, 76.0, 15, T.ACCENT_GOLD_BRIGHT if p1_better else T.TEXT_PRIMARY)
		canvas.draw_string(mono, Vector2(col_p2_x, y + 26.0), row[4], HORIZONTAL_ALIGNMENT_CENTER, 76.0, 15, T.ACCENT_GOLD_BRIGHT if p2_better else T.TEXT_PRIMARY)

		# 底部静默对比细条（克制呈现数据比例）
		var max_v := maxf(1.0, maxf(float(row[1]), float(row[2])))
		var bar_y := y + 40.0
		P.draw_meter_bar(canvas, Rect2(col_p1_x + 8.0, bar_y, 60.0, 3.0), float(row[1]) / max_v, T.ACCENT_JADE, T.BG_VOID, Color(0, 0, 0, 0))
		P.draw_meter_bar(canvas, Rect2(col_p2_x + 8.0, bar_y, 60.0, 3.0), float(row[2]) / max_v, T.ACCENT_AMETHYST, T.BG_VOID, Color(0, 0, 0, 0))

	# 操作按钮
	for i in arena.menu.size():
		var m: Array = arena.menu[i]
		var active: bool = i == arena.selected
		var h_t: float = router.get_hover_t(i, active)
		var is_primary := str(m[2]) == "start"
		P.draw_jade_button(canvas, font, titlefont, m[1], str(m[0]), active, h_t, "", "战" if is_primary else "", is_primary)
