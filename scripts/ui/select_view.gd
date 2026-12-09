class_name SelectView
extends RefCounted
## 双游标选人盘，使用数据驱动的预留槽位。

const T = preload("res://scripts/ui/ui_theme_tokens.gd")
const P = preload("res://scripts/ui/ui_primitives.gd")

const GRID_AREA := Rect2(244, 99, 312, 220)
const ASSIST_AREA := Rect2(244, 340, 312, 48)
const STAGE_PREVIEW_RECT := Rect2(284, 410, 232, 92)
const MAIN := 0
const ASSIST := 1
const READY := 2
var cursors := [0, 1]
var aid_cursors := [0, 0]
var phases := [MAIN, MAIN]
var form_preview := [0, 0]
var opponent_uses_2p := false
var repeat_keys := [{}, {}]
var repeat_times := [{}, {}]
const P1_DIRECTIONS := {KEY_W: Vector2i.UP, KEY_A: Vector2i.LEFT, KEY_S: Vector2i.DOWN, KEY_D: Vector2i.RIGHT}
const P2_DIRECTIONS := {KEY_UP: Vector2i.UP, KEY_LEFT: Vector2i.LEFT, KEY_DOWN: Vector2i.DOWN, KEY_RIGHT: Vector2i.RIGHT}

func reset(arena, router) -> void:
	opponent_uses_2p = false
	for side in 2:
		cursors[side] = _slot_for_pick(router, clampi(int(arena.select_heroes[side]), 0, router.get_roster().size()))
		form_preview[side] = 0
		repeat_keys[side].clear()
		repeat_times[side].clear()
		aid_cursors[side] = int(arena.supports[side])
		phases[side] = MAIN

func grid_size(router, count: int) -> Vector2i:
	var grid: Vector2i = router.roster_grid_size()
	grid.y = maxi(grid.y, ceili(float(count + 1) / grid.x))
	return grid

func build_menu(arena, router) -> Array:
	var out: Array = []
	var roster: Array = router.get_roster()
	var grid := grid_size(router, roster.size())
	var cell := ((GRID_AREA.size + Vector2(4, 4)) / Vector2(grid) - Vector2(4, 4)).floor()
	var placements := _placements(router)
	for i in grid.x * grid.y:
		var offset := Vector2(i % grid.x, floori(float(i) / grid.x)) * (cell + Vector2(4, 4))
		var rect := Rect2(GRID_AREA.position + offset, cell)
		var pick := int(placements.get(i, -1))
		if pick >= 0 and pick < roster.size() and bool(roster[pick].get("unlocked", true)):
			out.append([str(roster[pick].get("name", "")), rect, "pick%d" % pick])
		elif pick == roster.size():
			out.append(["随机", rect, "pick%d" % pick])
		else:
			out.append(["", rect, "locked%d" % i])
	var assists: Array = router.get_assists()
	var w := floorf((ASSIST_AREA.size.x + 4) / assists.size() - 4)
	for i in assists.size():
		out.append([str(assists[i].get("name", "")), Rect2(ASSIST_AREA.position + Vector2(i * (w + 4), 0), Vector2(w, 48)), "assist%d" % i])
	out.append(["选择 1P", Rect2(548, 20, 108, 32), "slot0"])
	out.append(["选择 " + ("人机" if arena.mode == 0 else "2P"), Rect2(664, 20, 116, 32), "slot1"])
	out.append(["<", Rect2(244, 420, 32, 54), "stage_prev"])
	out.append([">", Rect2(524, 420, 32, 54), "stage_next"])
	out.append(["返回", Rect2(20, 528, 112, 44), "back"])
	out.append(["对局设置", Rect2(144, 528, 128, 44), "match"])
	out.append(["入场迎战", Rect2(604, 524, 176, 52), "start"])
	return out

func _placements(router) -> Dictionary:
	var roster: Array = router.get_roster()
	var grid := grid_size(router, roster.size())
	var slots: Dictionary = {}
	for pick in roster.size() + 1:
		var preferred: int = int(roster[pick].get("slot", pick)) if pick < roster.size() else router.random_grid_slot()
		if preferred < 0 or preferred >= grid.x * grid.y or slots.has(preferred):
			preferred = 0
			while slots.has(preferred):
				preferred += 1
		slots[preferred] = pick
	return slots

func _slot_for_pick(router, pick: int) -> int:
	var slots := _placements(router)
	var slot = slots.find_key(pick)
	return int(slot) if slot != null else 0

func _pick_at(router, slot: int) -> int:
	return int(_placements(router).get(slot, -1))

func _nearest(arena, router, current: int, delta: Vector2i) -> int:
	var grid := grid_size(router, router.get_roster().size())
	var origin: Rect2 = arena.menu[clampi(current, 0, grid.x * grid.y - 1)][1]
	var nearest := current
	var distance := INF
	for i in grid.x * grid.y:
		if i == current or not str(arena.menu[i][2]).begins_with("pick"):
			continue
		var rect: Rect2 = arena.menu[i][1]
		var offset := rect.get_center() - origin.get_center()
		var ahead := offset.dot(Vector2(delta))
		var across := absf(offset.cross(Vector2(delta)))
		if ahead > 0.0 and across <= ahead * 1.12 and offset.length_squared() < distance:
			distance = offset.length_squared()
			nearest = i
	return nearest

func clear_repeat() -> void:
	for side in 2:
		repeat_keys[side].clear()
		repeat_times[side].clear()

func step(arena, router, dt: float) -> void:
	for side in 2:
		for key in repeat_keys[side]:
			repeat_times[side][key] = float(repeat_times[side][key]) - dt
			if float(repeat_times[side][key]) <= 0.0:
				repeat_times[side][key] += 0.11
				act(arena, router, side, repeat_keys[side][key])

func handle_direction_event(arena, router, event: InputEventKey) -> bool:
	var code := int(event.keycode)
	var side := 0 if P1_DIRECTIONS.has(code) else 1
	var dir: Dictionary = P1_DIRECTIONS if side == 0 else P2_DIRECTIONS
	if not dir.has(code):
		return false
	if event.echo:
		return true
	if not event.pressed:
		repeat_keys[side].erase(code)
		repeat_times[side].erase(code)
		return true
	if event.shift_pressed and dir[code].x != 0 and phases[side] == MAIN:
		_cycle_form(arena, router, side, dir[code].x)
	else:
		repeat_keys[side][code] = dir[code]
		repeat_times[side][code] = 0.35
		act(arena, router, side, dir[code])
	return true

func _cycle_form(arena, router, side: int, delta: int) -> void:
	var roster: Array = router.get_roster()
	var pick := _pick_at(router, cursors[side])
	if pick < 0 or pick >= roster.size():
		return
	var forms: Array = roster[pick].get("forms", [])
	if forms.size() <= 1:
		return
	form_preview[side] = posmod(int(form_preview[side]) + delta, forms.size())
	router.queue_redraw()

func both_ready() -> bool:
	return phases[0] == READY and phases[1] == READY

func _back(arena, router) -> void:
	clear_repeat()
	arena.go("title")

func handle_command(arena, router, cmd: String) -> bool:
	if cmd == "back":
		_back(arena, router)
		return true
	if cmd == "start" and not both_ready():
		router.play_sfx("error", arena.mix[1])
		return true
	if cmd.begins_with("locked"):
		return true
	var side: int = arena.selected_slot
	if cmd.begins_with("pick"):
		cursors[side] = _slot_for_pick(router, int(cmd.trim_prefix("pick")))
		form_preview[side] = 0
		_confirm(arena, router, side, MAIN)
		return true
	if cmd.begins_with("assist"):
		aid_cursors[side] = int(cmd.trim_prefix("assist"))
		_confirm(arena, router, side, ASSIST)
		return true
	return false

func handle_key(arena, router, code: int) -> bool:
	match code:
		KEY_J: act(arena, router, 0, Vector2i.ZERO, 1)
		KEY_K: act(arena, router, 0, Vector2i.ZERO, -1)
		KEY_1, KEY_KP_1: act(arena, router, 1, Vector2i.ZERO, 1)
		KEY_2, KEY_KP_2: act(arena, router, 1, Vector2i.ZERO, -1)
		_: return false
	return true

func act(arena, router, side: int, delta: Vector2i, confirm: int = 0) -> void:
	var delegated: bool = arena.training or arena.mode == 0
	if delegated and side == 1:
		opponent_uses_2p = true
	if delegated and side == 0 and not opponent_uses_2p and phases[0] == READY and phases[1] != READY and (confirm >= 0 or arena.selected_slot == 1):
		side = 1
	arena.selected_slot = side
	if confirm < 0:
		phases[side] = maxi(MAIN, int(phases[side]) - 1)
		router.play_sfx("back", arena.mix[1])
	elif confirm > 0:
		_confirm(arena, router, side, int(phases[side]))
	elif phases[side] == MAIN:
		var next := _nearest(arena, router, int(cursors[side]), delta)
		if next != int(cursors[side]):
			cursors[side] = next
			form_preview[side] = 0
	elif phases[side] == ASSIST:
		aid_cursors[side] = posmod(int(aid_cursors[side]) + delta.x + delta.y, router.get_assists().size())
	elif phases[0] == READY and phases[1] == READY and delta.x != 0:
		arena.dispatch("stage_next" if delta.x > 0 else "stage_prev")
	arena.queue_redraw()
	router.queue_redraw()

func _confirm(arena, router, side: int, phase: int) -> void:
	if phase == MAIN:
		var roster: Array = router.get_roster()
		var pick := _pick_at(router, int(cursors[side]))
		if pick < 0 or pick > roster.size() or (pick < roster.size() and not bool(roster[pick].get("unlocked", true))):
			router.play_sfx("error", arena.mix[1])
			return
		arena.select_heroes[side] = pick
		phases[side] = ASSIST
	elif phase == ASSIST:
		arena.supports[side] = aid_cursors[side]
		phases[side] = READY
	elif phases[0] == READY and phases[1] == READY:
		arena.dispatch("start")
		return
	router.play_sfx("confirm", arena.mix[1])

func draw(canvas: CanvasItem, arena, router) -> void:
	var font: Font = arena.font
	var titlefont: Font = arena.titlefont
	var mono: Font = router.mono_font
	var roster: Array = router.get_roster()
	var assists: Array = router.get_assists()
	var stages_meta: Array = router.get_stages_meta()

	# 顶部栏
	P.draw_cinnabar_seal(canvas, titlefont, Vector2(20.0, 18.0), "选", 28.0, true)
	P.draw_calligraphy_text(canvas, titlefont, Vector2(58.0, 42.0), "选择出战蛊仙", HORIZONTAL_ALIGNMENT_LEFT, 280.0, T.FONT_H2, T.TEXT_PRIMARY, 3)
	var mode_label := "王庭演武练功" if arena.training else ("人机宿命对决" if arena.mode == 0 else "同屏双人死斗")
	P.draw_badge_chip(canvas, font, Rect2(236.0, 22.0, 118.0, 24.0), mode_label, T.BG_ELEVATED, T.HAIRLINE_GOLD, T.ACCENT_GOLD_BRIGHT, T.FONT_SMALL)
	P.draw_gold_rule(canvas, Vector2(20.0, 62.0), Vector2(780.0, 62.0), T.HAIRLINE_GOLD, false)

	# 左右 1P / 2P 像素石刻立绘碑面
	_draw_portrait_tablet(canvas, arena, router, 0, roster, assists)
	_draw_portrait_tablet(canvas, arena, router, 1, roster, assists)

	# 中栏区块标题（清晰分组层级）
	var roster_title := "出战印谱 · %02d 位可选" % roster.size()
	P.draw_pixel_text(canvas, font, Vector2(244.0, 88.0), roster_title, HORIZONTAL_ALIGNMENT_LEFT, 200.0, T.FONT_SMALL, T.ACCENT_GOLD_BRIGHT)
	P.draw_pixel_text(canvas, mono, Vector2(436.0, 88.0), "当前配置 %s" % ("1P" if arena.selected_slot == 0 else ("CPU" if arena.mode == 0 else "2P")), HORIZONTAL_ALIGNMENT_RIGHT, 120.0, T.FONT_SMALL, T.TEXT_SECONDARY)
	canvas.draw_rect(Rect2(244.0, 94.0, 312.0, 1.0), T.HAIRLINE_GOLD)

	P.draw_pixel_text(canvas, font, Vector2(244.0, 333.0), "援护蛊仙 · 三选一", HORIZONTAL_ALIGNMENT_LEFT, 200.0, T.FONT_SMALL, T.ACCENT_GOLD_BRIGHT)
	canvas.draw_rect(Rect2(244.0, 336.0, 312.0, 1.0), T.HAIRLINE_GOLD)

	P.draw_pixel_text(canvas, font, Vector2(244.0, 403.0), "决战舞台", HORIZONTAL_ALIGNMENT_LEFT, 160.0, T.FONT_SMALL, T.ACCENT_GOLD_BRIGHT)
	canvas.draw_rect(Rect2(244.0, 406.0, 312.0, 1.0), T.HAIRLINE_GOLD)

	# 宽幅舞台缩略预览
	P.draw_jade_tablet(canvas, STAGE_PREVIEW_RECT, T.BG_PANEL, T.HAIRLINE_GOLD, T.HAIRLINE_DIM, T.CHAMFER_SM, false, false)
	var thumb_rect := Rect2(STAGE_PREVIEW_RECT.position + Vector2(6.0, 6.0), Vector2(STAGE_PREVIEW_RECT.size.x - 12.0, 50.0))
	if arena.selected_stage < arena.stages.size():
		_draw_stage_thumb(canvas, arena, arena.selected_stage, thumb_rect)
		canvas.draw_rect(thumb_rect, Color(0.04, 0.05, 0.06, 0.16))
	else:
		canvas.draw_rect(thumb_rect, T.BG_SLOT)
		P.draw_centered_text(canvas, titlefont, thumb_rect, "宿 命 随 机", 20, T.ACCENT_GOLD_BRIGHT)
	canvas.draw_rect(thumb_rect, T.PIXEL_OUTLINE, false, 2.0)
	canvas.draw_rect(thumb_rect.grow(-1.0), T.HAIRLINE_GOLD, false, 1.0)

	var st_idx := clampi(arena.selected_stage, 0, stages_meta.size() - 1)
	var st_meta: Dictionary = stages_meta[st_idx]
	var st_name := str(st_meta.get("name", arena.STAGE_NAMES[st_idx]))
	var st_sub := str(st_meta.get("subtitle", ""))
	var st_name_sz := P.fit_font_size(font, st_name, T.FONT_SMALL, STAGE_PREVIEW_RECT.size.x - 16.0, 10)
	var st_sub_sz := P.fit_font_size(font, st_sub, T.FONT_SMALL, STAGE_PREVIEW_RECT.size.x - 16.0, 10)
	P.draw_pixel_text(canvas, font, Vector2(STAGE_PREVIEW_RECT.position.x + 8.0, STAGE_PREVIEW_RECT.end.y - 21.0), st_name, HORIZONTAL_ALIGNMENT_CENTER, STAGE_PREVIEW_RECT.size.x - 16.0, st_name_sz, T.TEXT_PRIMARY)
	P.draw_pixel_text(canvas, font, Vector2(STAGE_PREVIEW_RECT.position.x + 8.0, STAGE_PREVIEW_RECT.end.y - 7.0), st_sub, HORIZONTAL_ALIGNMENT_CENTER, STAGE_PREVIEW_RECT.size.x - 16.0, st_sub_sz, T.TEXT_SECONDARY)

	# 绘制交互菜单项
	for i in arena.menu.size():
		_draw_menu_item(canvas, arena, router, i, arena.menu[i], roster, assists)

	# 底栏操作说明
	P.draw_gold_rule(canvas, Vector2(20.0, 514.0), Vector2(780.0, 514.0), T.HAIRLINE_GOLD, false)
	P.draw_pixel_text(canvas, font, Vector2(284, 546), "1P  WASD · J / K     2P  方向键 · 1 / 2", HORIZONTAL_ALIGNMENT_CENTER, 308, T.FONT_SMALL, T.TEXT_SECONDARY)
	P.draw_pixel_text(canvas, font, Vector2(284, 564), "Shift + 左右 预览形态    Esc 返回", HORIZONTAL_ALIGNMENT_CENTER, 308, T.FONT_SMALL, T.TEXT_MUTED)

func _draw_stage_thumb(canvas: CanvasItem, arena, index: int, rect: Rect2) -> void:
	var key: String = arena.stage_picture(index)
	var tex: Texture2D = arena.pics.get(key)
	if tex == null:
		var stage_obj: Dictionary = arena.stages[index]
		var layers_keys: Array = stage_obj.get("layers", {}).get("keys", [])
		if not layers_keys.is_empty():
			tex = arena.pics.get(layers_keys[0])
	if tex != null:
		var size := tex.get_size()
		var scale := maxf(rect.size.x / size.x, rect.size.y / size.y)
		var crop := rect.size / scale
		canvas.draw_texture_rect_region(tex, rect, Rect2((size - crop) * 0.5, crop))
	else:
		canvas.draw_rect(rect, T.BG_ELEVATED)

func _draw_portrait_tablet(canvas: CanvasItem, arena, router, side: int, roster: Array, assists: Array) -> void:
	var font: Font = arena.font
	var titlefont: Font = arena.titlefont
	var mono: Font = router.mono_font
	var rect := Rect2(20.0 if side == 0 else 568.0, 76.0, 212.0, 424.0)
	var is_active_slot: bool = side == arena.selected_slot
	var side_accent := T.ACCENT_JADE if side == 0 else T.ACCENT_AMETHYST
	P.draw_jade_tablet(canvas, rect, T.BG_PANEL, T.HAIRLINE_GOLD_ACTIVE if is_active_slot else T.HAIRLINE_GOLD, T.HAIRLINE_DIM, T.CHAMFER_MD, is_active_slot, true)

	# 顶部玩家标识栏
	var side_tag := "1P" if side == 0 else ("CPU" if arena.mode == 0 else "2P")
	P.draw_badge_chip(canvas, mono, Rect2(rect.position.x + 14.0, rect.position.y + 12.0, 44.0, 20.0), side_tag, side_accent if is_active_slot else T.BG_ELEVATED, side_accent, T.TEXT_ON_GOLD if is_active_slot else T.TEXT_PRIMARY, T.FONT_SMALL)
	var phase_label: String = ["选主将", "选援护", "已就绪"][phases[side]]
	P.draw_pixel_text(canvas, font, Vector2(rect.position.x + 62, rect.position.y + 26), phase_label, HORIZONTAL_ALIGNMENT_RIGHT, 134, T.FONT_SMALL, side_accent)
	canvas.draw_rect(Rect2(rect.position.x + 12.0, rect.position.y + 38.0, rect.size.x - 24.0, 1.0), T.HAIRLINE)

	var sel_idx: int = int(arena.select_heroes[side])
	var hover := _pick_at(router, int(cursors[side]))
	if phases[side] == MAIN and hover >= 0 and hover <= roster.size() and (hover == roster.size() or bool(roster[hover].get("unlocked", true))):
		sel_idx = hover
	var is_random: bool = sel_idx < 0 or sel_idx >= roster.size()

	# 立绘展示区
	var art_rect := Rect2(rect.position.x + 10.0, rect.position.y + 44.0, 192.0, 208.0)
	canvas.draw_rect(art_rect, T.with_alpha(T.BG_VOID, 0.56))
	canvas.draw_rect(art_rect, T.PIXEL_OUTLINE, false, 1.0)
	if is_random:
		P.draw_centered_text(canvas, titlefont, Rect2(art_rect.position, Vector2(art_rect.size.x, 146.0)), "?", 76, T.ACCENT_GOLD_BRIGHT)
		P.draw_centered_text(canvas, titlefont, Rect2(art_rect.position + Vector2(0.0, 144.0), Vector2(art_rect.size.x, 40.0)), "宿命随机", T.FONT_H2, T.TEXT_PRIMARY)
	else:
		var entry: Dictionary = roster[sel_idx]
		var entry_id := str(entry.get("id", ""))
		var base_id := str(entry.get("base_id", entry_id))
		var forms: Array = entry.get("forms", [])
		var form: Dictionary = forms[clampi(int(form_preview[side]), 0, forms.size() - 1)] if not forms.is_empty() else {}
		var form_id := str(form.get("id", entry_id))
		var tex: Texture2D = arena.pics.get(arena.profile_select(form_id))
		if tex == null:
			tex = arena.pics.get("stage4/" + entry_id + "-select")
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
			var draw_sz := (tsz * sc).round()
			var origin := Vector2(floorf(art_rect.get_center().x - draw_sz.x * 0.5), floorf(art_rect.end.y - draw_sz.y - 2.0))
			if side == 1:
				canvas.draw_set_transform(Vector2(origin.x + draw_sz.x, origin.y), 0.0, Vector2(-1.0, 1.0))
				canvas.draw_texture_rect(tex, Rect2(Vector2.ZERO, draw_sz), false)
				canvas.draw_set_transform(Vector2.ZERO)
			else:
				canvas.draw_texture_rect(tex, Rect2(origin, draw_sz), false)
		else:
			P.draw_cinnabar_seal(canvas, titlefont, art_rect.get_center() - Vector2(36.0, 36.0), str(entry.get("seal", "仙")), 72.0, false, T.accent_for_hex(str(entry.get("accent", ""))))

		# 下半角色档案碑文（动态留白：姓名与流派徽标严格保证 >= 8px 净空，零重叠、零截断）
		var info_y := rect.position.y + 258.0
		var accent_col := T.accent_for_hex(str(entry.get("accent", "")), T.ACCENT_GOLD)
		var seal_glyph := str(entry.get("seal", "蛊"))
		var name_txt := str(form.get("label", entry.get("title", entry.get("name", "")))) if form_preview[side] != 0 else str(entry.get("title", entry.get("name", "")))
		var school_txt := str(entry.get("school", ""))
		P.draw_cinnabar_seal(canvas, titlefont, Vector2(rect.position.x + 12.0, info_y + 2.0), seal_glyph, 22.0, true, T.ACCENT_CINNABAR if side == 0 else T.ACCENT_AMETHYST_DARK)
		var school_w := clampf(ceilf(font.get_string_size(school_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, T.FONT_SMALL).x) + 12.0, 56.0, 74.0)
		var badge_x := floorf(rect.end.x - 12.0 - school_w)
		var name_x := rect.position.x + 39.0
		var max_name_w := maxf(48.0, badge_x - name_x - 10.0)
		var name_sz := P.fit_font_size(titlefont, name_txt, T.FONT_H2, max_name_w - 4.0, 12)
		var name_base_y := info_y + 21.0 - roundf(float(T.FONT_H2 - name_sz) * 0.25)
		P.draw_calligraphy_text(canvas, titlefont, Vector2(name_x, name_base_y), name_txt, HORIZONTAL_ALIGNMENT_LEFT, max_name_w, name_sz, T.TEXT_PRIMARY, 2)
		P.draw_badge_chip(canvas, font, Rect2(badge_x, info_y + 3.0, school_w, 20.0), school_txt, T.BG_ELEVATED, accent_col, accent_col, T.FONT_SMALL)

		# 形态觉醒链徽标
		P.draw_pixel_text(canvas, font, Vector2(rect.position.x + 12.0, info_y + 42.0), "形态觉醒链", HORIZONTAL_ALIGNMENT_LEFT, 120.0, T.FONT_SMALL, T.TEXT_MUTED)
		_draw_form_chain(canvas, font, Rect2(rect.position.x + 12.0, info_y + 48.0, 188.0, 24.0), forms, accent_col)

		# 角色流派核心机制简述
		var summary := str(entry.get("summary", entry.get("archetype", "")))
		var sum_sz := P.fit_font_size(font, summary, T.FONT_SMALL, 188.0, 10)
		P.draw_pixel_text(canvas, font, Vector2(rect.position.x + 12.0, info_y + 92.0), summary, HORIZONTAL_ALIGNMENT_LEFT, 188.0, sum_sz, T.TEXT_SECONDARY)

	var chosen_a := int(aid_cursors[side]) if phases[side] == ASSIST else int(arena.supports[side])
	for i in mini(3, assists.size()):
		var cell := Rect2(rect.position.x + 12 + i * 64, rect.end.y - 58, 60, 46)
		var entry: Dictionary = assists[i]
		P.draw_jade_tablet(canvas, cell, T.BG_SLOT, side_accent if i == chosen_a else T.HAIRLINE_GOLD, Color.TRANSPARENT, T.CHAMFER_XS, false)
		var tex: Texture2D = arena.pics.get(arena.profile_face(str(entry.get("id", ""))))
		if tex != null:
			canvas.draw_texture_rect(tex, Rect2(cell.position + Vector2(17, 3), Vector2(26, 26)), false)
		P.draw_centered_text(canvas, font, Rect2(cell.position + Vector2(0, 29), Vector2(60, 15)), str(entry.get("name", "")), 10, T.TEXT_PRIMARY)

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
		var bg := T.with_alpha(accent_col, 0.24) if is_peak else T.BG_SLOT
		var border := accent_col if is_peak else T.HAIRLINE_GOLD
		var txt_col := T.TEXT_PRIMARY if is_peak else T.TEXT_SECONDARY
		P.draw_badge_chip(canvas, font, Rect2(x, rect.position.y, chip_w, rect.size.y), label, bg, border, txt_col, T.FONT_SMALL)
		x += chip_w
		if i < count - 1:
			P.draw_centered_text(canvas, font, Rect2(x, rect.position.y, arrow_w, rect.size.y), ">", T.FONT_SMALL, T.ACCENT_GOLD_BRIGHT)
			x += arrow_w

func _draw_menu_item(canvas: CanvasItem, arena, router, index: int, m: Array, roster: Array, assists: Array) -> void:
	var font: Font = arena.font
	var titlefont: Font = arena.titlefont
	var mono: Font = router.mono_font
	var rect: Rect2 = m[1]
	var cmd: String = str(m[2])
	var active: bool = index == arena.selected
	var h_t: float = router.get_hover_t(index, active)

	if cmd.begins_with("pick") or cmd.begins_with("locked"):
		var locked := cmd.begins_with("locked")
		P.draw_jade_tablet(canvas, rect, T.BG_SLOT if locked else T.BG_ELEVATED, T.HAIRLINE_GOLD_ACTIVE if active else T.HAIRLINE_GOLD, Color.TRANSPARENT, T.CHAMFER_XS, active)
		var face_rect := Rect2(rect.get_center().x - 16, rect.position.y + 3, 32, 32)
		if locked:
			var glyph_rect := Rect2(rect.get_center() - Vector2(11, 11), Vector2(22, 22))
			canvas.draw_rect(glyph_rect, T.HAIRLINE_DIM, false, 1)
			P.draw_centered_text(canvas, titlefont, glyph_rect, "封", 14, T.HAIRLINE_GOLD if active else T.HAIRLINE_DIM)
		elif int(cmd.trim_prefix("pick")) == roster.size():
			P.draw_centered_text(canvas, titlefont, face_rect, "?", 26, T.ACCENT_GOLD_BRIGHT)
		else:
			var entry: Dictionary = roster[int(cmd.trim_prefix("pick"))]
			var tex: Texture2D = arena.pics.get(arena.profile_face(str(entry.get("id", ""))))
			if tex == null:
				tex = arena.pics.get(arena.profile_face(str(entry.get("base_id", ""))))
			if tex != null:
				canvas.draw_texture_rect(tex, face_rect, false)
			else:
				P.draw_centered_text(canvas, titlefont, face_rect, str(entry.get("seal", "仙")), 20, T.ACCENT_GOLD)
		if not locked:
			P.draw_centered_text(canvas, font, Rect2(rect.position + Vector2(1, 34), Vector2(rect.size.x - 2, 15)), str(m[0]), 10, T.TEXT_PRIMARY)
		for side in 2:
			var focused := int(cursors[side]) == index if phases[side] == MAIN else _slot_for_pick(router, int(arena.select_heroes[side])) == index
			if focused:
				_draw_cursor(canvas, mono, rect, side, phases[side] == MAIN)
		return

	if cmd.begins_with("assist"):
		var a_idx := int(cmd.trim_prefix("assist"))
		var entry: Dictionary = assists[a_idx]
		P.draw_jade_tablet(canvas, rect, T.BG_PANEL, T.HAIRLINE_GOLD_ACTIVE if active else T.HAIRLINE_GOLD, Color.TRANSPARENT, T.CHAMFER_XS, active)
		var tex: Texture2D = arena.pics.get(arena.profile_face(str(entry.get("id", ""))))
		if tex != null:
			canvas.draw_texture_rect(tex, Rect2(rect.position + Vector2(7, 8), Vector2(30, 30)), false)
		P.draw_pixel_text(canvas, font, rect.position + Vector2(42, 21), str(m[0]), HORIZONTAL_ALIGNMENT_LEFT, rect.size.x - 45, 12, T.TEXT_PRIMARY)
		P.draw_pixel_text(canvas, font, rect.position + Vector2(42, 36), str(entry.get("tag", "")), HORIZONTAL_ALIGNMENT_LEFT, rect.size.x - 45, 10, T.TEXT_SECONDARY)
		for side in 2:
			if phases[side] == ASSIST and int(aid_cursors[side]) == a_idx:
				_draw_cursor(canvas, mono, rect, side, true)
		return

	if cmd.begins_with("slot"):
		var s_idx := int(cmd.trim_prefix("slot"))
		var is_cur: bool = arena.selected_slot == s_idx
		P.draw_tab_pill(canvas, font, mono, rect, "0%d" % (s_idx + 1), str(m[0]), is_cur or active, h_t)
		return

	var is_primary := cmd == "start" and both_ready()
	var seal := "战" if is_primary else ""
	P.draw_jade_button(canvas, font, titlefont, rect, str(m[0]), active, h_t, "", seal, is_primary)

func _draw_cursor(canvas: CanvasItem, font: Font, rect: Rect2, side: int, focused: bool) -> void:
	var col := T.ACCENT_JADE if side == 0 else T.ACCENT_AMETHYST
	var badge_x := rect.position.x if side == 0 else rect.end.x - 17
	if focused:
		var edge := rect if side == 0 else rect.grow(-2)
		canvas.draw_rect(edge, col, false, 2.0)
	P.draw_badge_chip(canvas, font, Rect2(badge_x, rect.position.y, 17, 12), "1P" if side == 0 else "2P", col, Color.TRANSPARENT, T.TEXT_ON_GOLD, 9)
