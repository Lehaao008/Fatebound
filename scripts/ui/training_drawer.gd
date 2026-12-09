class_name TrainingDrawer
extends RefCounted
## 「暗金玄玉 × 像素石刻」演武场可折叠工具抽屉（HUDLayer Z=95）
## 根治旧 Rect2(12,96) 折叠热区错位 Bug：绘制与命中检测严格共用同一份按钮矩形。

const T = preload("res://scripts/ui/ui_theme_tokens.gd")
const P = preload("res://scripts/ui/ui_primitives.gd")

const TOGGLE_RECT := Rect2(656.0, 100.0, 132.0, 24.0)
const PANEL_RECT := Rect2(12.0, 102.0, 304.0, 206.0)
const DISTANCES := [92.0, 160.0, 320.0, 650.0]
const DISTANCE_LABELS := ["92 贴身", "160 中距", "320 远距", "650 全屏"]
const DUMMY_NAMES := ["静止", "防御", "低波", "反击", "自防", "实战AI"]

func _action_buttons() -> Array:
	var x0 := PANEL_RECT.position.x + 10.0
	var y1 := PANEL_RECT.position.y + 82.0
	var y2 := PANEL_RECT.position.y + 110.0
	var y3 := PANEL_RECT.position.y + 138.0
	return [
		{"id": "refill", "rect": Rect2(x0, y1, 68.0, 22.0)},
		{"id": "dummy", "rect": Rect2(x0 + 72.0, y1, 92.0, 22.0)},
		{"id": "boxes", "rect": Rect2(x0 + 168.0, y1, 64.0, 22.0)},
		{"id": "step", "rect": Rect2(x0 + 236.0, y1, 48.0, 22.0)},
		{"id": "dist0", "rect": Rect2(x0, y2, 68.0, 22.0)},
		{"id": "dist1", "rect": Rect2(x0 + 72.0, y2, 68.0, 22.0)},
		{"id": "dist2", "rect": Rect2(x0 + 144.0, y2, 68.0, 22.0)},
		{"id": "dist3", "rect": Rect2(x0 + 216.0, y2, 68.0, 22.0)},
		{"id": "profile", "rect": Rect2(x0, y3, 68.0, 22.0)},
		{"id": "qi", "rect": Rect2(x0 + 72.0, y3, 68.0, 22.0)},
		{"id": "reset", "rect": Rect2(x0 + 144.0, y3, 68.0, 22.0)},
		{"id": "side", "rect": Rect2(x0 + 216.0, y3, 68.0, 22.0)},
	]

func handle_click(arena, router, pos: Vector2) -> bool:
	if not arena.training or arena.view != "fight":
		return false
	if TOGGLE_RECT.has_point(pos):
		arena.training_panel_open = not arena.training_panel_open
		router.play_sfx("tab", arena.mix[1])
		arena.queue_redraw()
		return true
	if not arena.training_panel_open or not PANEL_RECT.has_point(pos):
		return false
	for btn in _action_buttons():
		if (btn.rect as Rect2).has_point(pos):
			_trigger_action(arena, router, str(btn.id))
			return true
	return true

func _trigger_action(arena, router, action_id: String) -> void:
	router.play_sfx("confirm", arena.mix[1])
	match action_id:
		"refill":
			for f in arena.fighters:
				f.hp = f.hp_max
				f.qi = 300.0
				f.stamina = 100.0
				var g_max_raw = f.get("guard_meter_max")
				f.guard_meter = float(g_max_raw) if g_max_raw != null else 100.0
				f.river_water = f.RIVER_MAX
				f.river_sealed = false
		"dummy":
			arena.training_key(KEY_F7)
		"boxes":
			arena.training_key(KEY_F9)
		"step":
			arena.training_key(KEY_F2)
		"profile":
			arena.training_key(KEY_F3)
		"qi":
			arena.training_key(KEY_F6)
		"reset":
			arena.training_key(KEY_F4)
		"side":
			arena.training_key(KEY_F12)
		"dist0", "dist1", "dist2", "dist3":
			var idx := int(action_id.trim_prefix("dist"))
			arena.set_training_distance_tier(idx)
	arena.queue_redraw()

func draw(canvas: CanvasItem, arena, router) -> void:
	if not arena.training or arena.fighters.is_empty():
		return
	var font: Font = arena.font
	var mono: Font = router.mono_font

	# 右上角真实折叠热区按钮（与 TOGGLE_RECT 严格一致）
	P.draw_jade_tablet(canvas, TOGGLE_RECT, T.with_alpha(T.BG_PANEL, 0.94), T.HAIRLINE_GOLD, Color(0, 0, 0, 0), T.CHAMFER_XS, false)
	var toggle_label := "演武面板 %s · F8" % ("-" if arena.training_panel_open else "+")
	P.draw_centered_text(canvas, font, TOGGLE_RECT, toggle_label, T.FONT_SMALL, T.ACCENT_GOLD_BRIGHT)

	if not arena.training_panel_open:
		return

	var f = arena.fighters[arena.training_side]
	P.draw_jade_tablet(canvas, PANEL_RECT, T.with_alpha(T.BG_PANEL, 0.94), T.HAIRLINE_GOLD, T.HAIRLINE_DIM, T.CHAMFER_SM, false, true)

	# 顶部角色 + 招式 + 帧数读数
	var portrait_rect := Rect2(PANEL_RECT.position.x + 10.0, PANEL_RECT.position.y + 10.0, 34.0, 34.0)
	canvas.draw_rect(portrait_rect, T.BG_SLOT)
	var p_key: String = arena.profile_face(f.profile_id)
	var p_tex: Texture2D = arena.pics.get(p_key)
	if int(f.get_transform_config().get("awakening_form", -1)) >= 0:
		P.draw_pixel_text(canvas, font, Vector2(PANEL_RECT.position.x + 50.0, PANEL_RECT.position.y + 59.0), "满三格气 · 长按 %s" % arena.awakening_key_label(arena.training_side), HORIZONTAL_ALIGNMENT_LEFT, 240.0, T.FONT_SMALL, T.TEXT_SECONDARY)
	if p_tex == null:
		p_tex = arena.pics.get(arena.profile_select(f.profile_id))
	if p_tex != null:
		canvas.draw_texture_rect(p_tex, portrait_rect.grow(-1.0), false)
	canvas.draw_rect(portrait_rect, T.PIXEL_OUTLINE, false, 2.0)
	canvas.draw_rect(portrait_rect.grow(-1.0), T.HAIRLINE_GOLD, false, 1.0)

	var header_title := "%s · %s" % [str(f.profile.title), str(arena.stage4b_move_name(f, f.action))]
	var h_sz := P.fit_font_size(font, header_title, T.FONT_SMALL, 186.0, 10)
	P.draw_pixel_text(canvas, font, Vector2(PANEL_RECT.position.x + 52.0, PANEL_RECT.position.y + 24.0), header_title, HORIZONTAL_ALIGNMENT_LEFT, 186.0, h_sz, T.TEXT_PRIMARY)
	if arena.training_settings != null and arena.training_settings.show_frame_advantage:
		var fa_cat: String = arena.training_settings.last_frame_category
		var fa_col := T.ACCENT_JADE if fa_cat == "plus" else (T.ACCENT_CINNABAR if fa_cat == "minus" else T.ACCENT_GOLD)
		P.draw_badge_chip(canvas, mono, Rect2(PANEL_RECT.end.x - 58.0, PANEL_RECT.position.y + 10.0, 48.0, 20.0), arena.training_settings.last_frame_badge, T.with_alpha(fa_col, 0.26), fa_col, T.TEXT_PRIMARY, T.FONT_SMALL)
	P.draw_pixel_text(canvas, mono, Vector2(PANEL_RECT.position.x + 52.0, PANEL_RECT.position.y + 41.0), "F%d · 气 %d / 需 %d · %dP" % [f.elapsed + 1, roundi(f.qi), int(arena.training_trace.get("required", 0)), arena.training_side + 1], HORIZONTAL_ALIGNMENT_LEFT, 240.0, T.FONT_SMALL, T.ACCENT_GOLD_BRIGHT)

	# 输入追踪与命中状态条
	var status: String = str(arena.training_trace.get("status", "—"))
	var st_col := T.ACCENT_JADE if status == "接受" else (T.ACCENT_CINNABAR if status == "拒绝" else T.ACCENT_GOLD)
	P.draw_badge_chip(canvas, font, Rect2(PANEL_RECT.position.x + 10.0, PANEL_RECT.position.y + 52.0, 44.0, 20.0), status, T.with_alpha(st_col, 0.24), st_col, T.TEXT_PRIMARY, T.FONT_SMALL)
	var cmd_str := "%s %s" % [str(arena.training_trace.get("direction", "中立")), str(arena.training_trace.get("input", "—"))]
	var contact_str := str(arena.training_contact) if not str(arena.training_contact).is_empty() else "待命"
	var trace_line := "%s  |  %s" % [cmd_str, contact_str]
	var t_sz := P.fit_font_size(font, trace_line, T.FONT_SMALL, 232.0, 10)
	P.draw_pixel_text(canvas, font, Vector2(PANEL_RECT.position.x + 60.0, PANEL_RECT.position.y + 66.0), trace_line, HORIZONTAL_ALIGNMENT_LEFT, 232.0, t_sz, T.TEXT_SECONDARY)

	# 可点击交互控件（三行紧凑像素玄玉牌）
	var buttons := _action_buttons()
	for btn in buttons:
		var id: String = str(btn.id)
		var r: Rect2 = btn.rect
		var label := ""
		var lit := false
		var accent := T.ACCENT_GOLD
		match id:
			"refill":
				label = "回满血气"
				accent = T.ACCENT_JADE
			"dummy":
				label = "木桩:" + DUMMY_NAMES[clampi(arena.training_dummy, 0, DUMMY_NAMES.size() - 1)]
				lit = arena.training_dummy != 0
			"boxes":
				label = "判定:" + arena.on_off(arena.training_diagnostics)
				lit = arena.training_diagnostics
				accent = T.ACCENT_JADE
			"step":
				label = "步进"
				lit = arena.training_step_mode
				accent = T.ACCENT_CINNABAR
			"dist0", "dist1", "dist2", "dist3":
				var d_idx := int(id.trim_prefix("dist"))
				label = DISTANCE_LABELS[d_idx]
				lit = is_equal_approx(arena.training_distance, DISTANCES[d_idx])
			"profile":
				label = "形态 F3"
			"qi":
				label = "气档:%d" % arena.training_qi
			"reset":
				label = "重置 F4"
			"side":
				label = "切边 %dP" % (arena.training_side + 1)
		var bg := T.with_alpha(accent, 0.26) if lit else T.BG_SLOT
		var border := accent if lit else T.HAIRLINE_GOLD
		var txt := T.TEXT_PRIMARY if lit else T.TEXT_SECONDARY
		P.draw_badge_chip(canvas, font, r, label, bg, border, txt, 10)

	# 底部键位速查
	canvas.draw_rect(Rect2(PANEL_RECT.position.x + 10.0, PANEL_RECT.end.y - 36.0, PANEL_RECT.size.x - 20.0, 1.0), T.HAIRLINE_DIM)
	var foot1 := "F2 步进(.推帧) · F5 %d跳 · F10 镜头%s" % [arena.training_jumps, ["自动", "近", "中", "远"][clampi(arena.training_camera, 0, 3)]]
	var f1_sz := P.fit_font_size(font, foot1, T.FONT_SMALL, 284.0, 10)
	P.draw_pixel_text(canvas, font, Vector2(PANEL_RECT.position.x + 10.0, PANEL_RECT.end.y - 21.0), foot1, HORIZONTAL_ALIGNMENT_LEFT, 284.0, f1_sz, T.TEXT_MUTED)
	P.draw_pixel_text(canvas, font, Vector2(PANEL_RECT.position.x + 10.0, PANEL_RECT.end.y - 7.0), "自动极速回血回气 · 永不败亡 · 点击按钮即刻生效", HORIZONTAL_ALIGNMENT_LEFT, 284.0, 10, T.TEXT_MUTED)
