class_name UIRouter
extends RefCounted
## 「暗金玄玉」模块化 UI 总控路由：
## 挂接 HUDLayer (Z=95) 与 OverlayLayer (Z=105，稳居超必杀立绘 Z=90..92 之上)，
## 统筹六大界面渲染、数据驱动角色花名册、Shader 参数同步、微动效插值与玉磬 UI 音效。

const T = preload("res://scripts/ui/ui_theme_tokens.gd")
const P = preload("res://scripts/ui/ui_primitives.gd")
const SfxSynthScript = preload("res://scripts/ui/ui_sfx_synth.gd")
const TitleViewScript = preload("res://scripts/ui/title_view.gd")
const SelectViewScript = preload("res://scripts/ui/select_view.gd")
const SettingsModalScript = preload("res://scripts/ui/settings_modal.gd")
const PauseMovelistScript = preload("res://scripts/ui/pause_movelist_view.gd")
const TrainingDrawerScript = preload("res://scripts/ui/training_drawer.gd")
const HUDViewScript = preload("res://scripts/ui/hud_view.gd")
const ResultViewScript = preload("res://scripts/ui/result_view.gd")
const FighterRegistryScript = preload("res://scripts/fighter_manifest/fighter_registry.gd")

const ROSTER_PATH := "res://data/config/character-roster.json"
const BAR_SHADER_PATH := "res://shaders/ui/gold_ink_bar.gdshader"
const BACKDROP_SHADER_PATH := "res://shaders/ui/jade_vignette_backdrop.gdshader"
const HUD_Z := 95
const OVERLAY_Z := 105

class _LayerCanvas extends Node2D:
	var _draw_cb: Callable
	var _process_cb: Callable

	func _process(delta: float) -> void:
		if _process_cb.is_valid():
			_process_cb.call(delta)
		queue_redraw()

	func _draw() -> void:
		if _draw_cb.is_valid():
			_draw_cb.call(self)

var arena
var mono_font: Font
var sfx_synth = SfxSynthScript.new()
var title_view = TitleViewScript.new()
var select_view = SelectViewScript.new()
var settings_modal = SettingsModalScript.new()
var pause_view = PauseMovelistScript.new()
var training_drawer = TrainingDrawerScript.new()
var hud_view = HUDViewScript.new()
var result_view = ResultViewScript.new()

var hud_root: Control
var hud_bg: _LayerCanvas
var hud_fg: _LayerCanvas
var hp_bar_rects: Array = []

var overlay_root: Control
var overlay_backdrop: ColorRect
var overlay_canvas: _LayerCanvas

var ui_clock_sec := 0.0
var view_enter_t := 1.0
var _hover_weights: Dictionary = {}
var _roster_config: Dictionary = {}
var _roster_override: Array = []
var _last_view := ""
var _last_selected := -1

func setup(owner) -> void:
	arena = owner
	# 全局注入开源双字体体系（Fusion Pixel 12px 锐利像素正文/等宽 + MaShanZheng 仙侠书法标题，0 改动 arena.gd）
	arena.font = T.get_body_font()
	arena.titlefont = T.get_title_font()
	mono_font = T.get_mono_font()
	P.ensure_pixel_atlas()
	_load_roster_config()
	sfx_synth.setup(arena)

	# === HUDLayer (Z = 95) ===
	hud_root = Control.new()
	hud_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud_root.name = "HUDLayer"
	hud_root.z_index = HUD_Z
	hud_root.z_as_relative = false
	hud_root.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	arena.add_child(hud_root)

	hud_bg = _LayerCanvas.new()
	hud_bg.name = "HUDBackdrop"
	hud_bg.z_index = 0
	hud_bg.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	hud_bg.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	hud_bg._draw_cb = Callable(self, "_draw_hud_bg")
	hud_bg._process_cb = Callable(self, "_on_process_tick")
	hud_root.add_child(hud_bg)

	var bar_shader: Shader = load(BAR_SHADER_PATH) as Shader if ResourceLoader.exists(BAR_SHADER_PATH) else null
	for side in 2:
		var bar := ColorRect.new()
		bar.name = "HPBarP%d" % (side + 1)
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bar.z_index = 1
		bar.color = Color.WHITE
		if bar_shader != null:
			var mat := ShaderMaterial.new()
			mat.shader = bar_shader
			bar.material = mat
		else:
			bar.color = T.HP_P1 if side == 0 else T.HP_P2
		bar.visible = false
		hud_root.add_child(bar)
		hp_bar_rects.append(bar)

	hud_fg = _LayerCanvas.new()
	hud_fg.name = "HUDForeground"
	hud_fg.z_index = 2
	hud_fg.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	hud_fg.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	hud_fg._draw_cb = Callable(self, "_draw_hud_fg")
	hud_root.add_child(hud_fg)

	# === OverlayLayer (Z = 105，稳居超必杀立绘 Z=90..92 与 HUD Z=95 之上) ===
	overlay_root = Control.new()
	overlay_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay_root.name = "OverlayLayer"
	overlay_root.z_index = OVERLAY_Z
	overlay_root.z_as_relative = false
	overlay_root.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	arena.add_child(overlay_root)

	overlay_backdrop = ColorRect.new()
	overlay_backdrop.name = "JadeVignetteBackdrop"
	overlay_backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay_backdrop.position = Vector2.ZERO
	overlay_backdrop.size = T.VIEWPORT
	overlay_backdrop.z_index = 0
	overlay_backdrop.color = Color.WHITE
	var vig_shader: Shader = load(BACKDROP_SHADER_PATH) as Shader if ResourceLoader.exists(BACKDROP_SHADER_PATH) else null
	if vig_shader != null:
		var vmat := ShaderMaterial.new()
		vmat.shader = vig_shader
		overlay_backdrop.material = vmat
	else:
		overlay_backdrop.color = T.with_alpha(T.BG_VOID, 0.85)
	overlay_root.add_child(overlay_backdrop)

	overlay_canvas = _LayerCanvas.new()
	overlay_canvas.name = "OverlayCanvas"
	overlay_canvas.z_index = 1
	overlay_canvas.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	overlay_canvas.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	overlay_canvas._draw_cb = Callable(self, "_draw_overlay")
	overlay_root.add_child(overlay_canvas)

	arena.get_viewport().size_changed.connect(_on_viewport_size_changed)
	_on_viewport_size_changed()
	settings_modal.load_extra_settings(arena)

func bind_settings_store(store) -> void:
	settings_modal.bind_settings_store(store, arena)

func _load_roster_config() -> void:
	if FileAccess.file_exists(ROSTER_PATH):
		var parsed = JSON.parse_string(FileAccess.get_file_as_string(ROSTER_PATH))
		if parsed is Dictionary:
			_roster_config = parsed
			return
	_roster_config = {}

func set_roster_override(entries: Array) -> void:
	_roster_override = entries.duplicate(true)
	if arena != null and arena.view == "select":
		arena.build_menu()
		queue_redraw()

func _enrich_roster_entry(raw_entry: Dictionary) -> Dictionary:
	var entry: Dictionary = raw_entry.duplicate(true)
	var cid := str(entry.get("id", entry.get("base_id", "")))
	if cid.is_empty():
		return entry
	var reg = FighterRegistryScript.shared()
	var manifest = reg.get_manifest(cid)
	if manifest != null and manifest.is_valid():
		if not entry.has("name") or str(entry["name"]).is_empty():
			entry["name"] = manifest.name
		if not entry.has("forms") or not (entry["forms"] is Array) or entry["forms"].is_empty():
			var form_list: Array = []
			for fdict in manifest.forms:
				form_list.append({"id": str(fdict.get("id", cid)), "label": str(fdict.get("title", manifest.name))})
			entry["forms"] = form_list
	return entry

func get_roster() -> Array:
	if not _roster_override.is_empty():
		return _roster_override
	var chars = _roster_config.get("characters", [])
	var out: Array = []
	var occupied := {random_grid_slot(): true}
	var listed := {}
	if chars is Array:
		for item in chars:
			if not item is Dictionary:
				continue
			var entry := _enrich_roster_entry(item)
			listed[str(entry.get("base_id", entry.get("id", "")))] = true
			occupied[int(entry.get("slot", out.size()))] = true
			out.append(entry)
	var grid := roster_grid_size()
	for index in arena.ids.size():
		var id: String = arena.ids[index]
		if listed.has(id):
			continue
		for slot in grid.x * grid.y:
			if occupied.has(slot):
				continue
			out.append(_enrich_roster_entry({"id": id, "base_id": id, "fighter_index": index, "slot": slot, "unlocked": true}))
			occupied[slot] = true
			break
	return out

func roster_grid_size() -> Vector2i:
	var grid: Dictionary = _roster_config.get("grid", {})
	return Vector2i(clampi(int(grid.get("columns", 6)), 4, 8), maxi(4, int(grid.get("rows", 4))))

func random_grid_slot() -> int:
	var grid: Dictionary = _roster_config.get("grid", {})
	return int(grid.get("random_slot", 2))

func get_assists() -> Array:
	var list = _roster_config.get("assists", [])
	if list is Array and not list.is_empty():
		return list
	return [
		{"id": "bai", "name": "白凝冰", "tag": "冰封", "desc": "寒霜封路"},
		{"id": "hei", "name": "黑楼兰", "tag": "真武", "desc": "力道破阵"},
		{"id": "qin", "name": "秦百胜", "tag": "拳心剑", "desc": "五剑齐发"},
	]

func get_stages_meta() -> Array:
	var configured: Array = _roster_config.get("stages", [])
	var by_id := {}
	for entry in configured:
		by_id[entry.id] = entry
	var result: Array = []
	for stage in arena.stages:
		result.append(by_id.get(stage.id, stage))
	result.append(by_id.get("random", {"id": "random", "name": "随机战场", "subtitle": "宿命择地 · 未知战场"}))
	return result

func resolve_fighter_index(roster_index: int) -> int:
	var roster := get_roster()
	if roster_index >= 0 and roster_index < roster.size():
		var entry: Dictionary = roster[roster_index]
		var eid := str(entry.get("id", ""))
		if not eid.is_empty():
			var by_id: int = arena.ids.find(eid)
			if by_id >= 0:
				return by_id
		var bid := str(entry.get("base_id", eid))
		if not bid.is_empty():
			var by_base: int = arena.ids.find(bid)
			if by_base >= 0:
				return by_base
		if entry.has("fighter_index"):
			return clampi(int(entry.fighter_index), 0, maxi(0, arena.ids.size() - 1))
	return clampi(roster_index % maxi(1, arena.ids.size()), 0, maxi(0, arena.ids.size() - 1))

func on_view_changed(dest: String) -> void:
	if dest != _last_view:
		select_view.clear_repeat()
		_last_view = dest
		view_enter_t = 0.0 if DisplayServer.get_name() != "headless" else 1.0
		_hover_weights.clear()
		_last_selected = -1
		if dest == "settings":
			settings_modal.active_tab = 0
			settings_modal.drag_mode = ""
			settings_modal.drag_channel = -1
	sync_layers()
	queue_redraw()

func play_sfx(cue: String, sfx_mix_pct: int = 100) -> void:
	sfx_synth.play(cue, sfx_mix_pct)

func step_ui(dt: float) -> void:
	if arena.view == "select":
		select_view.step(arena, self, dt)
	ui_clock_sec += dt
	view_enter_t = minf(1.0, view_enter_t + dt / T.VIEW_ENTER_DURATION)
	if arena == null:
		return
	for i in arena.menu.size():
		var target := 1.0 if i == arena.selected else 0.0
		var cur := float(_hover_weights.get(i, 0.0))
		_hover_weights[i] = move_toward(cur, target, dt * T.HOVER_LERP_SPEED)
	if arena.view != "fight" and arena.selected != _last_selected and _last_selected >= 0:
		play_sfx("hover", arena.mix[1])
	_last_selected = arena.selected
	hud_view.step(arena, dt)
	sync_layers()

func _on_process_tick(dt: float) -> void:
	step_ui(dt)

func get_hover_t(index: int, active: bool) -> float:
	if DisplayServer.get_name() == "headless":
		return 1.0 if active else 0.0
	return float(_hover_weights.get(index, 1.0 if active else 0.0))

func build_menu() -> Array:
	match arena.view:
		"title":
			return title_view.build_menu(arena)
		"select":
			return select_view.build_menu(arena, self)
		"settings":
			return settings_modal.build_menu(arena)
		"pause":
			return pause_view.build_menu(arena)
		"result":
			return result_view.build_menu(arena)
		"match":
			return _build_match_menu()
	return []

func _build_match_menu() -> Array:
	var labels := [
		["血量倍率  %d%%" % arena.round_config.hp, "rule0"],
		["AI 难度  " + SettingsModalScript.DIFFICULTY_NAMES[clampi(arena.difficulty, 0, 5)], "rule1"],
		["每局时间  %d 秒" % arena.round_config.time, "rule2"],
		["局制  " + ("三局两胜" if arena.round_config.get("wins", 2) == 2 else "一局定胜"), "rule6"],
		["判定框显示  " + arena.on_off(arena.round_config.boxes), "rule4"],
		["F2 单帧步进  " + arena.on_off(arena.round_config.step), "rule5"],
	]
	var out: Array = []
	for i in labels.size():
		out.append([labels[i][0], Rect2(76.0 + float(i % 2) * 332.0, 148.0 + floorf(float(i) / 2.0) * 84.0, 316.0, 58.0), labels[i][1]])
	out.append(["返回", Rect2(76.0, 492.0, 148.0, 46.0), "back"])
	return out

func handle_command(cmd: String) -> bool:
	if arena.view == "select" and select_view.handle_command(arena, self, cmd):
		return true
	if arena.view == "settings" and settings_modal.handle_command(arena, self, cmd):
		return true
	return false

func handle_mouse_motion(pos: Vector2) -> bool:
	if arena.view == "settings" and settings_modal.handle_mouse_motion(arena, pos):
		queue_redraw()
		return true
	return false

func handle_mouse_release() -> bool:
	if arena.view == "settings" and settings_modal.handle_mouse_release(arena):
		queue_redraw()
		return true
	return false

func is_over_interactive(pos: Vector2) -> bool:
	if arena.view == "settings":
		return settings_modal.is_over_interactive(pos)
	if arena.view == "pause":
		return pause_view.is_over_interactive(pos)
	if arena.view == "fight" and arena.training:
		return TrainingDrawerScript.TOGGLE_RECT.has_point(pos) or (arena.training_panel_open and TrainingDrawerScript.PANEL_RECT.has_point(pos))
	return false

func handle_click(pos: Vector2) -> bool:
	if arena.view == "fight":
		if HUDViewScript.PAUSE_HIT_RECT.has_point(pos):
			play_sfx("tab", arena.mix[1])
			arena.go("pause")
			return true
		if arena.training and training_drawer.handle_click(arena, self, pos):
			return true
		return false
	if arena.view == "settings" and settings_modal.handle_click(arena, self, pos):
		queue_redraw()
		return true
	if arena.view == "pause" and pause_view.handle_click(arena, self, pos):
		queue_redraw()
		return true
	return false

func handle_tab_step(delta: int) -> bool:
	if arena.view == "settings" and arena.rebinding < 0:
		var next_tab := posmod(settings_modal.active_tab + delta, SettingsModalScript.TAB_TITLES.size())
		settings_modal.set_tab(arena, next_tab)
		play_sfx("tab", arena.mix[1])
		return true
	if arena.view == "pause":
		arena.move_list_page = posmod(arena.move_list_page + delta, PauseMovelistScript.CATEGORIES.size())
		arena.build_menu()
		play_sfx("tab", arena.mix[1])
		queue_redraw()
		return true
	return false

func panel_offset() -> Vector2:
	return ((arena.get_viewport_rect().size - T.VIEWPORT) * 0.5).floor()

func _on_viewport_size_changed() -> void:
	var viewport_size: Vector2 = arena.get_viewport_rect().size
	hud_root.size = viewport_size
	overlay_root.size = viewport_size
	overlay_backdrop.size = viewport_size
	hud_fg.position = Vector2(panel_offset().x, 0.0)
	overlay_canvas.position = panel_offset()
	arena.queue_redraw()
	queue_redraw()

func sync_layers() -> void:
	if arena == null or hud_root == null or overlay_root == null:
		return
	var show_hud: bool = not arena.stage_only and not arena.stage4_mask and not arena.suppress_hud and arena.view in ["fight", "pause"] and arena.fighters.size() >= 2
	hud_root.visible = show_hud
	hud_view.sync_hp_shaders(arena, hp_bar_rects, ui_clock_sec)

	var show_overlay: bool = not arena.stage_only and arena.view != "fight"
	overlay_root.visible = show_overlay
	if show_overlay and overlay_backdrop != null:
		overlay_backdrop.visible = arena.view in ["title", "select", "settings", "pause", "result", "match", "loading"]
		var mat := overlay_backdrop.material as ShaderMaterial
		if mat != null:
			mat.set_shader_parameter("rect_size", overlay_backdrop.size)
			mat.set_shader_parameter("time_sec", ui_clock_sec)
			match arena.view:
				"title":
					mat.set_shader_parameter("left_scrim", 0.92)
					mat.set_shader_parameter("dim_alpha", 0.35)
					mat.set_shader_parameter("vignette_strength", 0.45)
				"pause":
					mat.set_shader_parameter("left_scrim", 0.0)
					mat.set_shader_parameter("dim_alpha", 0.80)
					mat.set_shader_parameter("vignette_strength", 0.65)
				"loading":
					mat.set_shader_parameter("left_scrim", 0.0)
					mat.set_shader_parameter("dim_alpha", 0.56)
					mat.set_shader_parameter("vignette_strength", 0.55)
				_:
					mat.set_shader_parameter("left_scrim", 0.0)
					mat.set_shader_parameter("dim_alpha", 0.88)
					mat.set_shader_parameter("vignette_strength", 0.60)

func queue_redraw() -> void:
	sync_layers()
	if hud_bg != null:
		hud_bg.queue_redraw()
	if hud_fg != null:
		hud_fg.queue_redraw()
	if overlay_canvas != null:
		overlay_canvas.queue_redraw()

func _draw_hud_bg(canvas: CanvasItem) -> void:
	if arena == null or not hud_root.visible:
		return
	hud_view.draw_backdrop_strips(canvas, arena)

func _draw_hud_fg(canvas: CanvasItem) -> void:
	if arena == null or not hud_root.visible:
		return
	hud_view.draw_foreground(canvas, arena, self)

func _draw_overlay(canvas: CanvasItem) -> void:
	if arena == null or not overlay_root.visible:
		return
	match arena.view:
		"title":
			title_view.draw(canvas, arena, self)
		"select":
			select_view.draw(canvas, arena, self)
		"settings":
			settings_modal.draw(canvas, arena, self)
		"pause":
			pause_view.draw(canvas, arena, self)
		"result":
			result_view.draw(canvas, arena, self)
		"match":
			_draw_match_modal(canvas)
		"loading":
			HUDViewScript.draw_round_banner(canvas, arena, "入场中", str(arena.stage_data.get("name", "")), panel_offset())

func _draw_match_modal(canvas: CanvasItem) -> void:
	var font: Font = arena.font
	var titlefont: Font = arena.titlefont
	var modal := Rect2(44.0, 44.0, 712.0, 512.0)
	P.draw_jade_tablet(canvas, modal, T.BG_PANEL, T.HAIRLINE_GOLD, T.HAIRLINE_DIM, T.CHAMFER_LG, false, true)
	P.draw_cinnabar_seal(canvas, titlefont, Vector2(76.0, 72.0), "局", 28.0, true)
	P.draw_calligraphy_text(canvas, titlefont, Vector2(114.0, 96.0), "对局规则设置", HORIZONTAL_ALIGNMENT_LEFT, 280.0, T.FONT_H2, T.TEXT_PRIMARY, 3)
	P.draw_gold_rule(canvas, Vector2(76.0, 118.0), Vector2(724.0, 118.0), T.HAIRLINE_GOLD, true)
	P.draw_pixel_text(canvas, font, Vector2(76.0, 464.0), "局制、血量倍率与每局时长将于下一场对局生效 · Esc 返回", HORIZONTAL_ALIGNMENT_LEFT, 640.0, T.FONT_SMALL, T.ACCENT_GOLD)
	for i in arena.menu.size():
		var m: Array = arena.menu[i]
		var active: bool = i == arena.selected
		var h_t := get_hover_t(i, active)
		P.draw_jade_button(canvas, font, titlefont, m[1], str(m[0]), active, h_t)
