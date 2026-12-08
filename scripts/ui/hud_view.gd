class_name HUDView
extends RefCounted
## 「暗金玄玉」战斗 HUD（HUDLayer Z=95）：
## 严守顶栏 y=0..94 与底栏 y=550..600，保护中央 456px 战场净空；
## 搭载 gold_ink_bar.gdshader 斜切金属气血条、朱砂残血消融尾迹、青玉破防条、三段流光晶格气槽与连击弹性跳字。

const T = preload("res://scripts/ui/ui_theme_tokens.gd")
const P = preload("res://scripts/ui/ui_primitives.gd")

const PAUSE_HIT_RECT := Rect2(360.0, 56.0, 80.0, 32.0)
const HP_RECT_P1 := Rect2(64.0, 26.0, 278.0, 17.0)
const HP_RECT_P2 := Rect2(458.0, 26.0, 278.0, 17.0)

var _last_combos := [0, 0]
var _combo_pop := [0.0, 0.0]

func step(arena, dt: float) -> void:
	for s in 2:
		if s < arena.fighters.size():
			var c: int = int(arena.fighters[s].combo)
			if c > _last_combos[s] and c >= 2:
				_combo_pop[s] = 1.0
			_last_combos[s] = c
		_combo_pop[s] = maxf(0.0, _combo_pop[s] - dt * 5.2)

func sync_hp_shaders(arena, hp_nodes: Array, ui_time: float) -> void:
	var active_hud: bool = not arena.stage4_mask and not arena.suppress_hud and not arena.stage_only and arena.view in ["fight", "pause"] and arena.fighters.size() >= 2
	for side in 2:
		if side >= hp_nodes.size():
			continue
		var rect_node: ColorRect = hp_nodes[side]
		rect_node.visible = active_hud
		if not active_hud:
			continue
		var f = arena.fighters[side]
		var target_rect := HP_RECT_P1 if side == 0 else HP_RECT_P2
		rect_node.position = target_rect.position
		rect_node.size = target_rect.size
		var mat := rect_node.material as ShaderMaterial
		if mat == null:
			continue
		var ratio := clampf(float(f.hp) / maxf(1.0, float(f.hp_max)), 0.0, 1.0)
		var trail := clampf(float(arena.hp_trails[side]) / maxf(1.0, float(f.hp_max)), 0.0, 1.0)
		mat.set_shader_parameter("rect_size", target_rect.size)
		mat.set_shader_parameter("fill_ratio", ratio)
		mat.set_shader_parameter("trail_ratio", trail)
		mat.set_shader_parameter("mirror", 1.0 if side == 1 else 0.0)
		mat.set_shader_parameter("time_sec", ui_time)
		mat.set_shader_parameter("low_hp", 1.0 if ratio <= 0.25 else 0.0)
		mat.set_shader_parameter("fill_color", T.HP_P1 if side == 0 else T.HP_P2)
		mat.set_shader_parameter("fill_dark_color", T.HP_P1_DARK if side == 0 else T.HP_P2_DARK)
		mat.set_shader_parameter("trail_color", T.HP_TRAIL)

func draw_backdrop_strips(canvas: CanvasItem, arena) -> void:
	if arena.stage4_mask or arena.suppress_hud or arena.stage_only or arena.fighters.size() < 2:
		return
	# 顶栏 y=0..94 与底栏 y=550..600（绝对不侵入中央 y=94..550）
	canvas.draw_rect(Rect2(0.0, 0.0, 800.0, T.HUD_TOP_H), T.BG_HUD_BAR)
	canvas.draw_line(Vector2(0.0, T.HUD_TOP_H - 1.0), Vector2(800.0, T.HUD_TOP_H - 1.0), T.HAIRLINE_GOLD, 1.0)

	canvas.draw_rect(Rect2(0.0, T.HUD_BOTTOM_Y, 800.0, T.HUD_BOTTOM_H), T.BG_HUD_BAR)
	canvas.draw_line(Vector2(0.0, T.HUD_BOTTOM_Y), Vector2(800.0, T.HUD_BOTTOM_Y), T.HAIRLINE_GOLD, 1.0)

func draw_foreground(canvas: CanvasItem, arena, router) -> void:
	if arena.stage4_mask or arena.suppress_hud or arena.stage_only or arena.fighters.size() < 2:
		return
	var font: Font = arena.font
	var titlefont: Font = arena.titlefont
	var mono: Font = router.mono_font

	for side in 2:
		var f = arena.fighters[side]
		var mirror: bool = side == 1
		var align := HORIZONTAL_ALIGNMENT_RIGHT if mirror else HORIZONTAL_ALIGNMENT_LEFT
		var side_col := T.HP_P1 if side == 0 else T.HP_P2

		# 头像玄玉框（左右外侧）
		var p_rect := Rect2(742.0 if mirror else 14.0, 14.0, 44.0, 44.0)
		P.draw_jade_tablet(canvas, p_rect, T.BG_SLOT, T.HAIRLINE_GOLD, Color(0, 0, 0, 0), T.CHAMFER_XS, false)
		var portrait_key: String = arena.mugshot(arena.ids[f.hero])
		if arena.pics.has(f.profile.hud_theme.portrait):
			portrait_key = f.profile.hud_theme.portrait
		var p_tex: Texture2D = arena.pics.get(portrait_key)
		if p_tex != null:
			canvas.draw_texture_rect(p_tex, p_rect.grow(-3.0), false)

		# 形态 / 状态微标（头像正下方，保留在 y<92 顶栏内）
		var marker := "" if arena.status_frames[side][0] == 0 else "parry"
		if arena.status_frames[side][1] > 0:
			marker = "break"
		elif f.lg_exhausted or f.lg_berserk in range(1, 61):
			marker = "expiry"
		if not marker.is_empty():
			var m_glyph: String = {"parry": "反", "break": "破", "expiry": "寿"}.get(marker, "")
			var m_col: Color = T.ACCENT_JADE if marker == "parry" else T.ACCENT_CINNABAR
			P.draw_cinnabar_seal(canvas, titlefont, Vector2(753.0 if mirror else 25.0, 64.0), m_glyph, 22.0, true, m_col)
		else:
			var f_tag := _short_form_tag(f.profile_id)
			P.draw_badge_chip(canvas, font, Rect2(740.0 if mirror else 12.0, 66.0, 48.0, 18.0), f_tag, T.BG_PANEL, T.HAIRLINE_GOLD, T.ACCENT_GOLD, 9)

		# 角色名与形态副标
		var title_x := 462.0 if mirror else 68.0
		var char_name := str(f.profile.hud_theme.title)
		canvas.draw_string(titlefont, Vector2(title_x, 21.0), char_name, align, 270.0, 16, T.TEXT_PRIMARY)

		# 气血百分比等宽小字（靠内侧，不与名字重叠）
		var hp_pct := "%d%%" % clampi(roundi(float(f.hp) * 100.0 / maxf(1.0, float(f.hp_max))), 0, 100)
		var pct_x := 462.0 if mirror else 290.0
		var pct_align := HORIZONTAL_ALIGNMENT_LEFT if mirror else HORIZONTAL_ALIGNMENT_RIGHT
		canvas.draw_string(mono, Vector2(pct_x, 20.0), hp_pct, pct_align, 48.0, 11, T.TEXT_SECONDARY)

		# 破防玉条（青玉，紧贴气血条下沿）
		if f.movement.get("stage5c", false):
			var guard_rect := Rect2(462.0 if mirror else 68.0, 48.0, 270.0, 3.0)
			P.draw_meter_bar(canvas, guard_rect, float(f.guard_meter) / 100.0, T.ACCENT_JADE, T.GUARD_BG, Color(0, 0, 0, 0), mirror)

		# 耐力金条
		var stamina_rect := Rect2(462.0 if mirror else 68.0, 55.0, 270.0, 4.0)
		P.draw_meter_bar(canvas, stamina_rect, float(f.stamina) / 100.0, T.ACCENT_GOLD, T.STAMINA_BG, Color(0, 0, 0, 0), mirror)

		# 角色专属机制槽（逆流河水 / 龙公三气）
		if f.profile.hud_theme.gauge_type == "river":
			var river_bar := Rect2(604.0 if mirror else 68.0, 69.0, 128.0, 8.0)
			var r_col := T.ACCENT_CINNABAR if f.river_sealed else T.ACCENT_JADE
			P.draw_meter_bar(canvas, river_bar, float(f.river_water) / float(f.RIVER_MAX), r_col, T.BG_SLOT, T.HAIRLINE_GOLD, mirror)
			var st: String = f.river_parry_state()
			var r_lbl := "逆流河水" if st.is_empty() else "逆流·" + st
			if f.river_sealed:
				r_lbl += " / 封" if not st.is_empty() else "·封"
			var lbl_col := T.ACCENT_JADE_BRIGHT if st == "可弹反" else (T.ACCENT_CINNABAR if f.river_sealed else T.TEXT_SECONDARY)
			canvas.draw_string(font, Vector2(462.0 if mirror else 204.0, 78.0), r_lbl, align, 134.0, 11, lbl_col)
		elif f.lg_phase >= 2:
			var lg_lbl := "寿尽" if f.lg_exhausted else ("三气归来 %.1fs" % (float(f.lg_berserk) / 60.0) if f.lg_phase == 3 else "龙御上宾")
			var lg_col := T.ACCENT_CINNABAR if (f.lg_exhausted or f.lg_berserk in range(1, 61)) else T.ACCENT_GOLD
			canvas.draw_string(font, Vector2(462.0 if mirror else 68.0, 78.0), lg_lbl, align, 270.0, 12, lg_col)

		# 回合胜点朱砂菱印（贴近中央计时碑左右）
		for w_i in 2:
			var ex := (458.0 + float(w_i) * 18.0) if mirror else (342.0 - float(w_i) * 18.0)
			_draw_win_seal(canvas, Vector2(ex, 76.0), arena.arcade_match and arena.round_wins[side] > w_i)

		# === 底栏 y=550..600：三段流光晶格气槽 + 援护玉牌 ===
		var assist_rect := Rect2(748.0 if mirror else 14.0, 556.0, 38.0, 38.0)
		var assist_ready: bool = float(f.support) >= 100.0
		P.draw_jade_tablet(canvas, assist_rect, T.BG_SLOT, T.ACCENT_JADE if assist_ready else T.HAIRLINE, Color(0, 0, 0, 0), T.CHAMFER_XS, assist_ready)
		var a_tex: Texture2D = arena.pics.get(arena.mugshot(arena.ASSIST_IDS[clampi(int(f.assist), 0, arena.ASSIST_IDS.size() - 1)]))
		if a_tex != null:
			canvas.draw_texture_rect(a_tex, assist_rect.grow(-4.0), false)

		# 三段流光晶格气槽（每段 100 气，共 300 气）
		var qi_x := 544.0 if mirror else 62.0
		var cell_w := 60.0
		var cell_gap := 6.0
		for j in 3:
			var slot_idx := (2 - j) if mirror else j
			var cx := qi_x + float(slot_idx) * (cell_w + cell_gap)
			var c_rect := Rect2(cx, 560.0, cell_w, 16.0)
			var seg_ratio := clampf((float(f.qi) - float(j) * 100.0) / 100.0, 0.0, 1.0)
			var is_full := seg_ratio >= 0.999
			var poly := P.oct_poly(c_rect, 3.0)
			canvas.draw_colored_polygon(poly, T.QI_BG)
			if seg_ratio > 0.01:
				var fill_w := (c_rect.size.x - 4.0) * seg_ratio
				var fx := c_rect.end.x - 2.0 - fill_w if mirror else c_rect.position.x + 2.0
				var fill_col := T.QI_CELL_FULL if is_full else T.QI_CELL_ACTIVE
				canvas.draw_rect(Rect2(fx, c_rect.position.y + 2.0, fill_w, c_rect.size.y - 4.0), fill_col)
				# 顶部流光细线
				canvas.draw_rect(Rect2(fx, c_rect.position.y + 2.0, fill_w, 2.0), T.with_alpha(T.TEXT_PRIMARY, 0.45 if is_full else 0.18))
			canvas.draw_polyline(P.oct_outline(poly), T.ACCENT_GOLD_BRIGHT if is_full else T.HAIRLINE_GOLD, 1.2 if is_full else 1.0, true)

		# 援护充能细条（气槽正下方）
		var sup_bar := Rect2(qi_x, 583.0, cell_w * 3.0 + cell_gap * 2.0, 4.0)
		P.draw_meter_bar(canvas, sup_bar, float(f.support) / 100.0, T.ACCENT_JADE_BRIGHT if assist_ready else T.ACCENT_JADE, T.BG_SLOT, Color(0, 0, 0, 0), mirror)

		# 气量等宽数字读数
		var qi_num_x := 464.0 if mirror else 264.0
		var qi_align := HORIZONTAL_ALIGNMENT_RIGHT if mirror else HORIZONTAL_ALIGNMENT_LEFT
		var qi_val := roundi(f.qi)
		var qi_col := T.ACCENT_GOLD_BRIGHT if qi_val >= 300 else (T.ACCENT_GOLD if qi_val >= 100 else T.TEXT_PRIMARY)
		canvas.draw_string(mono, Vector2(qi_num_x, 574.0), "气 %03d" % qi_val, qi_align, 72.0, 15, qi_col)
		var sup_lbl := "援护就绪" if assist_ready else "援护 %d%%" % roundi(f.support)
		canvas.draw_string(font, Vector2(qi_num_x, 591.0), sup_lbl, qi_align, 72.0, 10, T.ACCENT_JADE_BRIGHT if assist_ready else T.TEXT_MUTED)

		# === 瞬态战场提示（严禁在中央放常驻框体） ===
		var note_offset := 26.0 if arena.training and mirror else 0.0
		if f.notice_ticks > 0:
			var nx := 440.0 if mirror else 20.0
			canvas.draw_string(font, Vector2(nx, 118.0 + note_offset), str(f.notice), align, 340.0, 14, T.ACCENT_GOLD)

		# 连击弹性跳字
		if f.combo >= 2:
			var pop: float = 1.0 + 0.24 * float(_combo_pop[side])
			var num_sz := clampi(roundi(28.0 * pop), 24, 38)
			var cx := 444.0 if mirror else 20.0
			var cy := 152.0 + note_offset
			var combo_txt := "%d 连击" % f.combo
			titlefont.draw_string_outline(canvas.get_canvas_item(), Vector2(cx, cy), combo_txt, align, 336.0, num_sz, 4, T.BG_VOID)
			canvas.draw_string(titlefont, Vector2(cx, cy), combo_txt, align, 336.0, num_sz, side_col.lightened(0.22))
			var ul_x := 688.0 if mirror else 20.0
			canvas.draw_rect(Rect2(ul_x, cy + 5.0, 92.0, 2.0), T.ACCENT_GOLD)

		var has_cinematic: bool = int(arena.theater_state.get("tier", 0)) > 0 or arena.cut > 0 or arena.active_casts.any(func(c): return not c.is_empty() and c.age < 25 and c.move.slot in ["必杀", "上必杀", "超必杀", "空中必杀", "万解"])
		if f.banner > 0 and f.notice_ticks == 0 and not has_cinematic and f.river_parry_state().is_empty():
			var bx := 444.0 if mirror else 20.0
			canvas.draw_string(titlefont, Vector2(bx, 116.0 + note_offset), str(f.display_name), align, 336.0, 14, T.TEXT_PRIMARY)

	# === 中央计时玄玉碑与静默暂停胶囊 ===
	var timer_rect := Rect2(352.0, 8.0, 96.0, 48.0)
	var low_time: bool = arena.time_left <= 600
	P.draw_jade_tablet(canvas, timer_rect, T.BG_PANEL, T.ACCENT_CINNABAR if low_time else T.HAIRLINE_GOLD, T.HAIRLINE_DIM, T.CHAMFER_SM, false)
	var time_str := "%02d" % maxi(0, ceili(float(arena.time_left) / 60.0))
	P.draw_centered_text(canvas, mono, timer_rect, time_str, 28, T.ACCENT_CINNABAR if low_time else T.ACCENT_GOLD_BRIGHT, 1.0)

	var pause_pill := Rect2(364.0, 62.0, 72.0, 22.0)
	P.draw_badge_chip(canvas, font, pause_pill, "暂停 Ⅱ", T.BG_PANEL, T.HAIRLINE_GOLD, T.TEXT_SECONDARY, 11)

	# 训练抽屉
	if arena.training and arena.view == "fight":
		router.training_drawer.draw(canvas, arena, router)

	# 回合开场 / KO 书法横碑
	if arena.view == "fight" and arena.round_intro_ticks > 0:
		var lbl: String = ["第 一 局", "第 二 局", "决 胜 局"][mini(2, arena.round_index - 1)]
		if arena.round_intro_ticks <= 30:
			lbl = "开 战"
		draw_round_banner(canvas, arena, lbl, str(arena.stage_data.name) if arena.round_intro_ticks > 30 else "")
	elif arena.view == "fight" and arena.round_over_ticks > 0:
		var lbl := "时间到" if arena.round_timeout else "KO"
		var detail := "平局" if arena.round_winner < 0 else str(arena.fighters[arena.round_winner].profile.hud_theme.title) + " 取得胜点"
		draw_round_banner(canvas, arena, lbl, detail)

static func draw_round_banner(canvas: CanvasItem, arena, label: String, detail: String = "") -> void:
	var band := Rect2(0.0, 212.0, 800.0, 120.0)
	canvas.draw_rect(band, T.with_alpha(T.BG_VOID, 0.86))
	canvas.draw_line(Vector2(0.0, band.position.y + 2.0), Vector2(800.0, band.position.y + 2.0), T.ACCENT_GOLD, 1.5)
	canvas.draw_line(Vector2(0.0, band.end.y - 2.0), Vector2(800.0, band.end.y - 2.0), T.ACCENT_GOLD, 1.5)
	arena.titlefont.draw_string_outline(canvas.get_canvas_item(), Vector2(0.0, 282.0), label, HORIZONTAL_ALIGNMENT_CENTER, 800.0, 52, 5, T.BG_VOID)
	canvas.draw_string(arena.titlefont, Vector2(0.0, 282.0), label, HORIZONTAL_ALIGNMENT_CENTER, 800.0, 52, T.ACCENT_GOLD_BRIGHT)
	if not detail.is_empty():
		canvas.draw_string(arena.font, Vector2(0.0, 312.0), detail, HORIZONTAL_ALIGNMENT_CENTER, 800.0, 15, T.TEXT_PRIMARY)

func _draw_win_seal(canvas: CanvasItem, center: Vector2, lit: bool) -> void:
	var r := 6.0
	var pts := PackedVector2Array([
		center + Vector2(0.0, -r),
		center + Vector2(r, 0.0),
		center + Vector2(0.0, r),
		center + Vector2(-r, 0.0),
	])
	canvas.draw_colored_polygon(pts, T.ACCENT_CINNABAR if lit else T.BG_SLOT)
	canvas.draw_polyline(P.oct_outline(pts), T.ACCENT_GOLD_BRIGHT if lit else T.HAIRLINE_GOLD, 1.4 if lit else 1.0, true)

func _short_form_tag(profile_id: String) -> String:
	match profile_id:
		"fy": return "本尊"
		"fy2": return "春秋蝉"
		"lg": return "龙威"
		"lg2": return "上宾"
		"lg3": return "三气"
	return profile_id
