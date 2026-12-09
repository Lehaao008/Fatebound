class_name HUDView
extends RefCounted
## 「暗金玄玉 × 像素石刻」战斗 HUD（HUDLayer Z=95）：
## 严守顶栏 y=0..94 与底栏 y=550..600，保护中央 456px 战场净空；
## 搭载 2px 像素量化斜切金属气血条、7px 高清像素晶格护体格挡槽（青玉/琥珀/脉冲朱砂裂纹+【破防】小印）、
## 三段像素晶格爆闪气槽与仙侠书法连击跳字。

const T = preload("res://scripts/ui/ui_theme_tokens.gd")
const P = preload("res://scripts/ui/ui_primitives.gd")

const PAUSE_HIT_RECT := Rect2(360.0, 56.0, 80.0, 32.0)
const HP_RECT_P1 := Rect2(64.0, 24.0, 278.0, 18.0)
const HP_RECT_P2 := Rect2(458.0, 24.0, 278.0, 18.0)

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
		rect_node.position = target_rect.position + Vector2(floorf((arena.get_viewport_rect().size.x - T.VIEWPORT.x) * 0.5), 0.0)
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
	var viewport_size: Vector2 = arena.get_viewport_rect().size
	# 顶栏 y=0..94 与底栏 y=550..600（绝对不侵入中央 y=94..550 战场净空）
	canvas.draw_rect(Rect2(0.0, 0.0, viewport_size.x, T.HUD_TOP_H), T.BG_HUD_BAR)
	canvas.draw_rect(Rect2(0.0, T.HUD_TOP_H - 3.0, viewport_size.x, 1.0), T.HAIRLINE_GOLD)
	canvas.draw_rect(Rect2(0.0, T.HUD_TOP_H - 2.0, viewport_size.x, 2.0), T.PIXEL_OUTLINE)

	canvas.draw_rect(Rect2(0.0, viewport_size.y - T.HUD_BOTTOM_H, viewport_size.x, T.HUD_BOTTOM_H), T.BG_HUD_BAR)
	canvas.draw_rect(Rect2(0.0, viewport_size.y - T.HUD_BOTTOM_H, viewport_size.x, 2.0), T.PIXEL_OUTLINE)
	canvas.draw_rect(Rect2(0.0, viewport_size.y - T.HUD_BOTTOM_H + 2.0, viewport_size.x, 1.0), T.HAIRLINE_GOLD)

func draw_foreground(canvas: CanvasItem, arena, router) -> void:
	if arena.stage4_mask or arena.suppress_hud or arena.stage_only or arena.fighters.size() < 2:
		return
	var font: Font = arena.font
	var titlefont: Font = arena.titlefont
	var mono: Font = router.mono_font
	var ui_time: float = router.ui_clock_sec
	var bottom_offset: float = arena.get_viewport_rect().size.y - T.VIEWPORT.y

	for side in 2:
		canvas.draw_set_transform(Vector2.ZERO)
		var f = arena.fighters[side]
		var mirror: bool = side == 1
		var align := HORIZONTAL_ALIGNMENT_RIGHT if mirror else HORIZONTAL_ALIGNMENT_LEFT
		var side_col := T.HP_P1 if side == 0 else T.HP_P2

		# 头像玄玉框（左右外侧，像素硬边阶梯切角）
		var p_rect := Rect2(742.0 if mirror else 14.0, 12.0, 44.0, 44.0)
		P.draw_jade_tablet(canvas, p_rect, T.BG_SLOT, T.HAIRLINE_GOLD, Color(0, 0, 0, 0), T.CHAMFER_XS, false)
		var portrait_key: String = arena.mugshot(arena.ids[f.hero])
		if arena.pics.has(f.profile.hud_theme.portrait):
			portrait_key = f.profile.hud_theme.portrait
		var p_tex: Texture2D = arena.pics.get(portrait_key)
		if p_tex != null:
			canvas.draw_texture_rect(p_tex, p_rect.grow(-3.0), false)

		# 形态 / 状态微标（头像正下方，保留在 y<90 顶栏内）
		var marker := "" if arena.status_frames[side][0] == 0 else "parry"
		if arena.status_frames[side][1] > 0:
			marker = "break"
		elif f.lg_exhausted or f.lg_berserk in range(1, 61):
			marker = "expiry"
		if not marker.is_empty():
			var m_glyph: String = {"parry": "反", "break": "破", "expiry": "寿"}.get(marker, "")
			var m_col: Color = T.ACCENT_JADE if marker == "parry" else T.ACCENT_CINNABAR
			P.draw_cinnabar_seal(canvas, titlefont, Vector2(753.0 if mirror else 25.0, 62.0), m_glyph, 22.0, true, m_col)
		else:
			var f_tag := str(f.get_art_config().get("short_form_label", f.profile.title))
			P.draw_badge_chip(canvas, font, Rect2(738.0 if mirror else 10.0, 64.0, 52.0, 20.0), f_tag, T.BG_PANEL, T.HAIRLINE_GOLD, T.ACCENT_GOLD, T.FONT_SMALL)

		# 角色名与形态副标（仙侠书法体 + 像素深墨描边）
		var title_x := 462.0 if mirror else 68.0
		var char_name := str(f.profile.hud_theme.title)
		P.draw_calligraphy_text(canvas, titlefont, Vector2(title_x, 20.0), char_name, align, 270.0, 18, T.TEXT_PRIMARY, 2)

		# 气血百分比等宽像素读数（靠内侧，绝不与名字重叠）
		var hp_pct := "%d%%" % clampi(roundi(float(f.hp) * 100.0 / maxf(1.0, float(f.hp_max))), 0, 100)
		var pct_x := 462.0 if mirror else 290.0
		var pct_align := HORIZONTAL_ALIGNMENT_LEFT if mirror else HORIZONTAL_ALIGNMENT_RIGHT
		P.draw_pixel_text(canvas, mono, Vector2(pct_x, 19.0), hp_pct, pct_align, 48.0, T.FONT_SMALL, T.TEXT_SECONDARY)

		# === 7px 高清像素晶格「护体格挡槽（Guard Gauge）」 ===
		var guard_raw = f.get("guard_meter")
		if f.movement.get("stage5c", false) or guard_raw != null:
			var guard_val: float = float(guard_raw) if guard_raw != null else 100.0
			var guard_max_raw = f.get("guard_meter_max")
			var guard_max: float = maxf(1.0, float(guard_max_raw) if guard_max_raw != null else 100.0)
			var guard_ratio: float = clampf(guard_val / guard_max, 0.0, 1.0)
			var guard_broken_raw = f.get("guard_broken")
			var guard_crushed_raw = f.get("guard_crushed")
			var guard_broken: bool = guard_ratio <= 0.005 or int(arena.status_frames[side][1]) > 0 or (guard_broken_raw != null and bool(guard_broken_raw)) or (guard_crushed_raw != null and bool(guard_crushed_raw)) or str(f.action) in ["破防", "晕眩"]
			var guard_rect := Rect2(462.0 if mirror else 68.0, 45.0, 270.0, 7.0)
			P.draw_guard_gauge(canvas, font, guard_rect, guard_ratio, guard_broken, ui_time, mirror)

		# 耐力金条（位于护体格挡槽下方，留 5px 呼吸间距避开【破防】印）
		var stamina_rect := Rect2(462.0 if mirror else 68.0, 57.0, 270.0, 4.0)
		P.draw_meter_bar(canvas, stamina_rect, float(f.stamina) / 100.0, T.ACCENT_GOLD, T.STAMINA_BG, T.PIXEL_OUTLINE, mirror)

		# 角色专属机制槽（逆流河水 / 龙公三气）
		if f.profile.hud_theme.gauge_type == "river":
			var river_bar := Rect2(604.0 if mirror else 68.0, 68.0, 128.0, 9.0)
			var r_col := T.ACCENT_CINNABAR if f.river_sealed else T.ACCENT_JADE
			P.draw_meter_bar(canvas, river_bar, float(f.river_water) / float(f.RIVER_MAX), r_col, T.BG_SLOT, T.HAIRLINE_GOLD, mirror)
			var st: String = f.river_parry_state()
			var r_lbl := "逆流河水" if st.is_empty() else "逆流·" + st
			if f.river_sealed:
				r_lbl += "/封" if not st.is_empty() else "·封"
			var lbl_col := T.ACCENT_JADE_BRIGHT if st == "可弹反" else (T.ACCENT_CINNABAR_BRIGHT if f.river_sealed else T.TEXT_SECONDARY)
			P.draw_pixel_text(canvas, font, Vector2(462.0 if mirror else 204.0, 78.0), r_lbl, align, 134.0, T.FONT_SMALL, lbl_col)
		elif f.lg_phase >= 2:
			var lg_lbl := "寿尽" if f.lg_exhausted else ("三气归来 %.1fs" % (float(f.lg_berserk) / 60.0) if f.lg_phase == 3 else str(f.get_art_config().get("form_label", f.profile.title)))
			var lg_col := T.ACCENT_CINNABAR_BRIGHT if (f.lg_exhausted or f.lg_berserk in range(1, 61)) else T.ACCENT_GOLD_BRIGHT
			P.draw_pixel_text(canvas, font, Vector2(462.0 if mirror else 68.0, 78.0), lg_lbl, align, 270.0, T.FONT_SMALL, lg_col)

		# 回合胜点像素朱砂菱印（贴近中央计时碑左右）
		for w_i in 2:
			var ex := (458.0 + float(w_i) * 18.0) if mirror else (342.0 - float(w_i) * 18.0)
			_draw_win_seal(canvas, Vector2(ex, 76.0), arena.arcade_match and arena.round_wins[side] > w_i)

		var frost: int = int(f.ext.get("frost_stacks", 0))
		if frost > 0:
			P.draw_badge_chip(canvas, font, Rect2(466.0 if mirror else 232.0, 85.0, 102.0, 19.0), "极寒冰封" if int(f.ext.get("frozen_ticks", 0)) > 0 else ("寒霜 %d / 3" % frost), T.BG_SLOT, Color("#6EC7F0"), Color("#CAFCFF"), T.FONT_SMALL)
		canvas.draw_set_transform(Vector2(0.0, bottom_offset))
		if f.can_awaken():
			var hint: String = arena.awakening_key_label(side) + " 觉醒"
			P.draw_badge_chip(canvas, font, Rect2(482.0 if mirror else 52.0, 530.0, 104.0, 20.0), hint, T.BG_SLOT, T.HAIRLINE_GOLD, T.ACCENT_GOLD_BRIGHT, T.FONT_SMALL)
		# === 底栏 y=550..600：三段像素晶格爆闪气槽 + 援护玉牌 ===
		var assist_rect := Rect2(748.0 if mirror else 14.0, 556.0, 38.0, 38.0)
		var assist_ready: bool = float(f.support) >= 100.0
		P.draw_jade_tablet(canvas, assist_rect, T.BG_SLOT, T.ACCENT_JADE_BRIGHT if assist_ready else T.HAIRLINE, Color(0, 0, 0, 0), T.CHAMFER_XS, assist_ready)
		var a_tex: Texture2D = arena.pics.get(arena.mugshot(arena.ASSIST_IDS[clampi(int(f.assist), 0, arena.ASSIST_IDS.size() - 1)]))
		if a_tex != null:
			canvas.draw_texture_rect(a_tex, assist_rect.grow(-4.0), false)

		# 三段像素晶格气槽（每段 100 气，共 300 气；满格呈现像素晶格爆闪）
		var qi_x := 544.0 if mirror else 62.0
		var cell_w := 60.0
		var cell_gap := 6.0
		for j in 3:
			var slot_idx := (2 - j) if mirror else j
			var cx := qi_x + float(slot_idx) * (cell_w + cell_gap)
			var c_rect := Rect2(cx, 558.0, cell_w, 18.0)
			var seg_ratio := clampf((float(f.qi) - float(j) * 100.0) / 100.0, 0.0, 1.0)
			var is_full := seg_ratio >= 0.999
			P.draw_pixel_oct_fill(canvas, c_rect, 2.0, T.PIXEL_OUTLINE)
			var inner_c := c_rect.grow(-1.0)
			P.draw_pixel_oct_fill(canvas, inner_c, 2.0, T.QI_BG)
			if seg_ratio > 0.01:
				var fill_max_w := inner_c.size.x - 4.0
				var fill_w := maxf(2.0, floorf(fill_max_w * seg_ratio))
				var fx := inner_c.end.x - 2.0 - fill_w if mirror else inner_c.position.x + 2.0
				var fy := inner_c.position.y + 2.0
				var fh := inner_c.size.y - 4.0
				var fill_col := T.QI_CELL_FULL if is_full else T.QI_CELL_ACTIVE
				canvas.draw_rect(Rect2(fx, fy, fill_w, fh), fill_col)
				# 顶部 2px 晶面亮棱 & 底部 2px 古铜阴影
				canvas.draw_rect(Rect2(fx, fy, fill_w, 2.0), Color("#FFF4CC") if is_full else T.ACCENT_GOLD_BRIGHT)
				canvas.draw_rect(Rect2(fx, fy + fh - 2.0, fill_w, 2.0), T.BRONZE_MID if is_full else T.BRONZE_DARK)
				# 晶格内部像素分段竖缝
				for k in range(1, 4):
					var kx := floorf(inner_c.position.x + 2.0 + fill_max_w * (float(k) * 0.25))
					if kx > fx and kx < fx + fill_w - 1.0:
						canvas.draw_rect(Rect2(kx, fy, 1.0, fh), T.with_alpha(T.PIXEL_OUTLINE, 0.38))
				# 满气晶格像素爆闪（2px 量化流光格 + 晶星闪烁）
				if is_full:
					var flash_step := int(floorf(ui_time * 12.0)) + j * 5
					var sweep_x := fx + float((flash_step * 4) % maxi(4, int(fill_w)))
					var sweep_w := minf(6.0, fx + fill_w - sweep_x)
					if sweep_w >= 2.0:
						canvas.draw_rect(Rect2(sweep_x, fy, sweep_w, fh), Color(1.0, 0.97, 0.85, 0.58))
					if flash_step % 3 == 0:
						var sp_x := fx + floorf(fill_w * 0.5) - 2.0
						var sp_y := fy + floorf(fh * 0.5) - 2.0
						canvas.draw_rect(Rect2(sp_x, sp_y, 4.0, 4.0), Color("#FFFFFF"))
			P.draw_pixel_oct_border(canvas, inner_c, 2.0, T.ACCENT_GOLD_BRIGHT if is_full else T.HAIRLINE_GOLD, 1.0)

		# 援护充能细条（气槽正下方）
		var sup_bar := Rect2(qi_x, 581.0, cell_w * 3.0 + cell_gap * 2.0, 5.0)
		P.draw_meter_bar(canvas, sup_bar, float(f.support) / 100.0, T.ACCENT_JADE_BRIGHT if assist_ready else T.ACCENT_JADE, T.BG_SLOT, T.PIXEL_OUTLINE, mirror)

		# 气量等宽像素数字读数
		var qi_num_x := 458.0 if mirror else 264.0
		var qi_align := HORIZONTAL_ALIGNMENT_RIGHT if mirror else HORIZONTAL_ALIGNMENT_LEFT
		var qi_val := roundi(f.qi)
		var qi_col := T.ACCENT_GOLD_BRIGHT if qi_val >= 300 else (T.ACCENT_GOLD if qi_val >= 100 else T.TEXT_PRIMARY)
		P.draw_pixel_text(canvas, mono, Vector2(qi_num_x, 574.0), "气 %03d" % qi_val, qi_align, 78.0, T.FONT_H3, qi_col)
		var sup_lbl := "援护就绪" if assist_ready else "援护 %d%%" % roundi(f.support)
		P.draw_pixel_text(canvas, font, Vector2(qi_num_x, 591.0), sup_lbl, qi_align, 78.0, T.FONT_SMALL, T.ACCENT_JADE_BRIGHT if assist_ready else T.TEXT_MUTED)

		canvas.draw_set_transform(Vector2.ZERO)
		# === 瞬态战场提示（严禁在中央放常驻框体） ===
		var note_offset := 28.0 if arena.training and mirror else 0.0
		if f.notice_ticks > 0:
			var nx := 440.0 if mirror else 20.0
			P.draw_pixel_text(canvas, font, Vector2(nx, 118.0 + note_offset), str(f.notice), align, 340.0, T.FONT_BODY, T.ACCENT_GOLD_BRIGHT)

		# 连击弹性跳字（仙侠书法 + 像素墨边 + 鎏金底杠）
		if f.combo >= 2:
			var pop: float = 1.0 + 0.24 * float(_combo_pop[side])
			var num_sz := clampi(roundi(30.0 * pop), 24, 38)
			var cx := 444.0 if mirror else 20.0
			var cy := 152.0 + note_offset
			var combo_txt := "%d 连击" % f.combo
			P.draw_calligraphy_text(canvas, titlefont, Vector2(cx, cy), combo_txt, align, 336.0, num_sz, side_col.lightened(0.24), 4)
			var ul_x := 688.0 if mirror else 20.0
			canvas.draw_rect(Rect2(ul_x, cy + 4.0, 92.0, 4.0), T.PIXEL_OUTLINE)
			canvas.draw_rect(Rect2(ul_x + 1.0, cy + 5.0, 90.0, 2.0), T.ACCENT_GOLD_BRIGHT)

		var has_cinematic: bool = int(arena.theater_state.get("tier", 0)) > 0 or arena.cut > 0 or arena.active_casts.any(func(c): return not c.is_empty() and c.age < 25 and c.move.slot in ["必杀", "上必杀", "超必杀", "空中必杀", "万解"])
		if f.banner > 0 and f.notice_ticks == 0 and not has_cinematic and f.river_parry_state().is_empty():
			var bx := 444.0 if mirror else 20.0
			P.draw_calligraphy_text(canvas, titlefont, Vector2(bx, 118.0 + note_offset), str(f.display_name), align, 336.0, 18, T.TEXT_PRIMARY, 2)

	# === 中央计时玄玉碑与静默暂停像素牌 ===
	var timer_rect := Rect2(352.0, 8.0, 96.0, 48.0)
	canvas.draw_set_transform(Vector2.ZERO)
	var low_time: bool = arena.time_left <= 600
	P.draw_jade_tablet(canvas, timer_rect, T.BG_PANEL, T.ACCENT_CINNABAR_BRIGHT if low_time else T.HAIRLINE_GOLD, T.HAIRLINE_DIM, T.CHAMFER_SM, low_time, false)
	var time_str := "%02d" % maxi(0, ceili(float(arena.time_left) / 60.0))
	P.draw_centered_text(canvas, mono, timer_rect, time_str, T.FONT_H2, T.ACCENT_CINNABAR_BRIGHT if low_time else T.ACCENT_GOLD_BRIGHT, 0.0, true)

	var pause_pill := Rect2(364.0, 62.0, 72.0, 22.0)
	P.draw_badge_chip(canvas, font, pause_pill, "暂停 ||", T.BG_PANEL, T.HAIRLINE_GOLD, T.TEXT_SECONDARY, T.FONT_SMALL)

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

static func draw_round_banner(canvas: CanvasItem, arena, label: String, detail: String = "", offset := Vector2.ZERO) -> void:
	var viewport_size: Vector2 = arena.get_viewport_rect().size
	var canvas_offset: Vector2 = offset if offset != Vector2.ZERO else (canvas.position if canvas is Node2D else Vector2.ZERO)
	var band := Rect2(-canvas_offset.x, (viewport_size.y - 600.0) * 0.5 + 212.0 - canvas_offset.y, viewport_size.x, 120.0)
	canvas.draw_rect(band, T.with_alpha(T.BG_VOID, 0.88))
	canvas.draw_rect(Rect2(band.position.x, band.position.y, band.size.x, 2.0), T.PIXEL_OUTLINE)
	canvas.draw_rect(Rect2(band.position.x, band.position.y + 2.0, band.size.x, 2.0), T.ACCENT_GOLD)
	canvas.draw_rect(Rect2(band.position.x, band.end.y - 4.0, band.size.x, 2.0), T.ACCENT_GOLD)
	canvas.draw_rect(Rect2(band.position.x, band.end.y - 2.0, band.size.x, 2.0), T.PIXEL_OUTLINE)
	P.draw_calligraphy_text(canvas, arena.titlefont, band.position + Vector2(0.0, 70.0), label, HORIZONTAL_ALIGNMENT_CENTER, band.size.x, T.FONT_DISPLAY, T.ACCENT_GOLD_BRIGHT, 5)
	if not detail.is_empty():
		P.draw_pixel_text(canvas, arena.font, band.position + Vector2(0.0, 100.0), detail, HORIZONTAL_ALIGNMENT_CENTER, band.size.x, T.FONT_BODY, T.TEXT_PRIMARY)

## 像素阶梯菱形胜点朱砂印（零抗锯齿）
func _draw_win_seal(canvas: CanvasItem, center: Vector2, lit: bool) -> void:
	var cx := floorf(center.x)
	var cy := floorf(center.y)
	# 外层 #0A0B12 像素菱形轮廓 (12x12)
	for dy in range(-6, 7, 2):
		var span := 12 - absi(dy) * 2
		if span >= 2:
			canvas.draw_rect(Rect2(cx - float(span) * 0.5, cy + float(dy) - 1.0, float(span), 2.0), T.PIXEL_OUTLINE)
	# 中层暗金/鎏金菱框 (8x8)
	var rim_col := T.ACCENT_GOLD_BRIGHT if lit else T.HAIRLINE_GOLD
	for dy in range(-4, 5, 2):
		var span := 8 - absi(dy) * 2
		if span >= 2:
			canvas.draw_rect(Rect2(cx - float(span) * 0.5, cy + float(dy) - 1.0, float(span), 2.0), rim_col)
	# 内核朱砂点亮或玄渊空槽 (4x4)
	canvas.draw_rect(Rect2(cx - 2.0, cy - 2.0, 4.0, 4.0), T.ACCENT_CINNABAR if lit else T.BG_SLOT)
	if lit:
		canvas.draw_rect(Rect2(cx - 1.0, cy - 2.0, 2.0, 1.0), Color("#FF9988"))
