class_name SettingsModal
extends RefCounted
## 「暗金玄玉」四标签精致设置中心：
## [01 操控与手柄]（含右侧常驻四轨快捷混音条，100% 兼容 qa-stage4.gd 的 Vector2(638,183)->mix[0]==62 契约）
## [02 画面与窗口] / [03 音律混音] / [04 对局与演武]
## 预留 Wave 2 SettingsStore 挂载接口，单分支内置轻量持久化兜底。

const T = preload("res://scripts/ui/ui_theme_tokens.gd")
const P = preload("res://scripts/ui/ui_primitives.gd")

const TAB_TITLES := [
	["01", "操控与手柄"],
	["02", "画面与窗口"],
	["03", "音律混音"],
	["04", "对局与演武"],
]

const RESOLUTIONS := [
	Vector2i(800, 600),
	Vector2i(1280, 720),
	Vector2i(1600, 900),
	Vector2i(1600, 1200),
	Vector2i(1920, 1080),
]

const WINDOW_MODE_NAMES := ["窗口", "无边框全屏", "独占全屏"]
const DIFFICULTY_NAMES := ["1 · 练手", "2 · 寻常", "3 · 精锐", "4 · 蛊师", "5 · 仙尊", "6 · 宗师"]

# 与 qa-stage4.gd 严格对齐的右侧快捷滑块几何（Vector2(638,183) -> channel 0, mix[0]=62）
const QUICK_SLIDER_ZONE := Rect2(553.0, 145.0, 138.0, 245.0)
const QUICK_MASTER_TRACK := Rect2(554.0, 424.0, 136.0, 8.0)

# Tab 2 独立音律混音滑块区（4 轨：Master + BGM + SFX + Voice）
const MIXER_TRACK_X := 240.0
const MIXER_TRACK_W := 340.0
const MIXER_ROW_Y0 := 172.0
const MIXER_ROW_STEP := 78.0

var active_tab := 0
var settings_store = null
var master_volume := 100
var resolution_index := 3 # 1600x1200 默认与 project.godot 一致
var window_mode_index := 0 # 0=窗口, 1=无边框, 2=全屏
var integer_scale := false
var vsync_enabled := true
var drag_mode := "" # "", "quick", "quick_master", "mixer"
var drag_channel := -1

func bind_settings_store(store) -> void:
	settings_store = store
	if settings_store != null and settings_store.has_method("get_value"):
		master_volume = clampi(int(settings_store.get_value("audio", "master", master_volume)), 0, 100)
		resolution_index = clampi(int(settings_store.get_value("video", "resolution_index", resolution_index)), 0, RESOLUTIONS.size() - 1)
		window_mode_index = clampi(int(settings_store.get_value("video", "window_mode", window_mode_index)), 0, 2)
		integer_scale = bool(settings_store.get_value("video", "integer_scale", integer_scale))
		vsync_enabled = bool(settings_store.get_value("video", "vsync", vsync_enabled))

func load_extra_settings(arena) -> void:
	if settings_store != null and settings_store.has_method("get_value"):
		bind_settings_store(settings_store)
		apply_master_bus()
		return
	var cfg := ConfigFile.new()
	if cfg.load("user://settings.cfg") == OK:
		master_volume = clampi(int(cfg.get_value("volume", "master", 100)), 0, 100)
		resolution_index = clampi(int(cfg.get_value("video", "resolution_index", 3)), 0, RESOLUTIONS.size() - 1)
		window_mode_index = clampi(int(cfg.get_value("video", "window_mode", 0)), 0, 2)
		integer_scale = bool(cfg.get_value("video", "integer_scale", false))
		vsync_enabled = bool(cfg.get_value("video", "vsync", true))
	apply_master_bus()
	if DisplayServer.get_name() != "headless":
		_apply_vsync()
		_apply_scale_mode(arena)

func save_extra_settings(arena) -> void:
	if settings_store != null and settings_store.has_method("set_value"):
		settings_store.set_value("audio", "master", master_volume)
		settings_store.set_value("video", "resolution_index", resolution_index)
		settings_store.set_value("video", "window_mode", window_mode_index)
		settings_store.set_value("video", "integer_scale", integer_scale)
		settings_store.set_value("video", "vsync", vsync_enabled)
		if settings_store.has_method("save"):
			settings_store.save()
		return
	arena.save_user_config("settings.cfg", {
		"volume": {"master": master_volume},
		"video": {
			"resolution_index": resolution_index,
			"window_mode": window_mode_index,
			"integer_scale": integer_scale,
			"vsync": vsync_enabled,
		}
	})

func apply_master_bus() -> void:
	var bus := AudioServer.get_bus_index("Master")
	if bus < 0:
		return
	var v := clampf(float(master_volume) / 100.0, 0.0, 1.0)
	AudioServer.set_bus_mute(bus, v <= 0.0001)
	AudioServer.set_bus_volume_db(bus, -80.0 if v <= 0.0001 else linear_to_db(v))

func set_master_volume(arena, val: int, persist: bool = true) -> void:
	master_volume = clampi(val, 0, 100)
	apply_master_bus()
	if persist:
		save_extra_settings(arena)
	arena.queue_redraw()

func tab_rect(index: int) -> Rect2:
	return Rect2(28.0 + float(index) * 188.0, 62.0, 180.0, 34.0)

func set_tab(arena, tab_index: int) -> void:
	active_tab = clampi(tab_index, 0, TAB_TITLES.size() - 1)
	arena.rebinding = -1
	arena.selected = 0
	arena.build_menu()
	arena.queue_redraw()

func build_menu(arena) -> Array:
	var out: Array = []
	match active_tab:
		0:
			# 重要契约：menu[0] 必须为 "side"，menu[1..10] 为 "bind0..bind9"，确保 qa-stage4.gd 的 KEY_DOWN -> KEY_ENTER 激活改键！
			out.append([["1P 键位", "2P 键位"][arena.bind_side], Rect2(28.0, 112.0, 200.0, 36.0), "side"])
			for i in 10:
				var cap: String = "按下新键 / 手柄…" if arena.rebinding == i else arena.key_label_for(arena.bind_side, i)
				out.append([arena.KEY_NAMES[i] + "  " + cap, Rect2(28.0 + float(i % 2) * 208.0, 160.0 + floorf(float(i) / 2.0) * 56.0, 200.0, 46.0), "bind" + str(i)])
			for i in arena.mix.size():
				out.append(["−", Rect2(487.0, 162.0 + float(i) * 81.0, 54.0, 46.0), "lower" + str(i)])
				out.append(["+", Rect2(702.0, 162.0 + float(i) * 81.0, 54.0, 46.0), "raise" + str(i)])
			out.append(["−", Rect2(487.0, 412.0, 54.0, 34.0), "master_lower"])
			out.append(["+", Rect2(702.0, 412.0, 54.0, 34.0), "master_raise"])
			out.append(["返回", Rect2(28.0, 534.0, 118.0, 44.0), "back"])
			out.append(["撤销", Rect2(158.0, 534.0, 100.0, 44.0), "undo_keys"])
			out.append(["恢复默认", Rect2(270.0, 534.0, 130.0, 44.0), "default_keys"])
			if not arena.settings_pending.is_empty():
				out.append(["重试保存", Rect2(468.0, 534.0, 148.0, 44.0), "retry_settings"])
		1:
			out.append(["‹", Rect2(456.0, 144.0, 44.0, 42.0), "res_prev"])
			out.append(["›", Rect2(688.0, 144.0, 44.0, 42.0), "res_next"])
			out.append([WINDOW_MODE_NAMES[window_mode_index], Rect2(456.0, 214.0, 276.0, 42.0), "win_mode"])
			out.append(["2x 整数锐利  " + arena.on_off(integer_scale), Rect2(456.0, 284.0, 276.0, 42.0), "int_scale"])
			out.append(["垂直同步 VSync  " + arena.on_off(vsync_enabled), Rect2(456.0, 354.0, 276.0, 42.0), "vsync"])
			out.append(["场景动态粒子  " + arena.on_off(arena.stage_motion), Rect2(456.0, 424.0, 276.0, 42.0), "motion"])
			out.append(["返回", Rect2(28.0, 534.0, 118.0, 44.0), "back"])
		2:
			out.append(["−", Rect2(180.0, MIXER_ROW_Y0 - 16.0, 44.0, 38.0), "master_lower"])
			out.append(["+", Rect2(596.0, MIXER_ROW_Y0 - 16.0, 44.0, 38.0), "master_raise"])
			for i in 3:
				var y := MIXER_ROW_Y0 + float(i + 1) * MIXER_ROW_STEP
				out.append(["−", Rect2(180.0, y - 16.0, 44.0, 38.0), "lower" + str(i)])
				out.append(["+", Rect2(596.0, y - 16.0, 44.0, 38.0), "raise" + str(i)])
				out.append(["试听", Rect2(656.0, y - 16.0, 96.0, 38.0), "audition" + str(i)])
			out.append(["返回", Rect2(28.0, 534.0, 118.0, 44.0), "back"])
		3:
			var rules := [
				["血量倍率  %d%%" % arena.round_config.hp, "rule0"],
				["AI 难度  " + DIFFICULTY_NAMES[clampi(arena.difficulty, 0, 5)], "rule1"],
				["每局时长  %d 秒" % arena.round_config.time, "rule2"],
				["局制  " + ("三局两胜" if arena.round_config.get("wins", 2) == 2 else "一局定胜"), "rule6"],
				["判定框显示  " + arena.on_off(arena.round_config.boxes), "rule4"],
				["F2 单帧步进  " + arena.on_off(arena.round_config.step), "rule5"],
			]
			for i in rules.size():
				var col := i % 2
				var row := i / 2
				out.append([rules[i][0], Rect2(44.0 + float(col) * 364.0, 152.0 + float(row) * 92.0, 348.0, 62.0), rules[i][1]])
			out.append(["返回", Rect2(28.0, 534.0, 118.0, 44.0), "back"])
	return out

func handle_command(arena, router, cmd: String) -> bool:
	if cmd.begins_with("tab"):
		set_tab(arena, int(cmd.trim_prefix("tab")))
		router.play_sfx("tab", arena.mix[1])
		return true
	match cmd:
		"master_lower":
			set_master_volume(arena, master_volume - 10, true)
			return true
		"master_raise":
			set_master_volume(arena, master_volume + 10, true)
			return true
		"res_prev", "res_next":
			resolution_index = posmod(resolution_index + (1 if cmd == "res_next" else -1), RESOLUTIONS.size())
			_apply_resolution(arena)
			save_extra_settings(arena)
			arena.build_menu()
			return true
		"win_mode":
			window_mode_index = (window_mode_index + 1) % 3
			_apply_window_mode(arena)
			save_extra_settings(arena)
			arena.build_menu()
			return true
		"int_scale":
			integer_scale = not integer_scale
			_apply_scale_mode(arena)
			save_extra_settings(arena)
			arena.build_menu()
			return true
		"vsync":
			vsync_enabled = not vsync_enabled
			_apply_vsync()
			save_extra_settings(arena)
			arena.build_menu()
			return true
	if cmd.begins_with("audition"):
		var ch := int(cmd.trim_prefix("audition"))
		_audition_channel(arena, router, ch)
		return true
	return false

func _audition_channel(arena, router, channel: int) -> void:
	match channel:
		0:
			arena.impact_audio.play_bgm("title", true)
			arena.settings_feedback = "正在试听：战斗音乐 BGM"
		1:
			router.play_sfx("confirm", arena.mix[1])
			arena.impact_audio.play_effect("blade_swing")
			arena.settings_feedback = "正在试听：金石与刃鸣音效"
		2:
			arena.impact_audio.play_voice("fy_phase2", 90)
			arena.settings_feedback = "正在试听：角色配音"

func _apply_resolution(arena) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var res: Vector2i = RESOLUTIONS[resolution_index]
	var w: Window = arena.get_window()
	if w != null and w.mode == Window.MODE_WINDOWED:
		w.size = res

func _apply_window_mode(arena) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var w: Window = arena.get_window()
	if w == null:
		return
	match window_mode_index:
		0:
			w.borderless = false
			w.mode = Window.MODE_WINDOWED
			w.size = RESOLUTIONS[resolution_index]
		1:
			w.mode = Window.MODE_WINDOWED
			w.borderless = true
			var scr_id := DisplayServer.window_get_current_screen()
			w.position = DisplayServer.screen_get_position(scr_id)
			w.size = DisplayServer.screen_get_size(scr_id)
		2:
			w.borderless = false
			w.mode = Window.MODE_FULLSCREEN

func _apply_scale_mode(arena) -> void:
	var w: Window = arena.get_window()
	if w == null:
		return
	w.content_scale_stretch = Window.CONTENT_SCALE_STRETCH_INTEGER if integer_scale else Window.CONTENT_SCALE_STRETCH_FRACTIONAL

func _apply_vsync() -> void:
	if DisplayServer.get_name() == "headless":
		return
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if vsync_enabled else DisplayServer.VSYNC_DISABLED)

func handle_mouse_motion(arena, pos: Vector2) -> bool:
	if drag_mode == "quick" and drag_channel in range(3):
		arena.set_volume(drag_channel, arena.slider_value(pos.x), false)
		return true
	if drag_mode == "quick_master":
		set_master_volume(arena, arena.slider_value(pos.x), false)
		return true
	if drag_mode == "mixer":
		var pct := roundi((pos.x - MIXER_TRACK_X) * 100.0 / MIXER_TRACK_W)
		if drag_channel == -1:
			set_master_volume(arena, pct, false)
		else:
			arena.set_volume(drag_channel, pct, false)
		return true
	return false

func handle_mouse_release(arena) -> bool:
	if drag_mode.is_empty():
		return false
	var mode_was := drag_mode
	drag_mode = ""
	drag_channel = -1
	if mode_was == "quick_master" or (mode_was == "mixer" and drag_channel == -1):
		save_extra_settings(arena)
	else:
		arena.save_round_config()
	return true

func is_over_interactive(pos: Vector2) -> bool:
	for i in TAB_TITLES.size():
		if tab_rect(i).has_point(pos):
			return true
	if active_tab == 0:
		if QUICK_SLIDER_ZONE.has_point(pos) or QUICK_MASTER_TRACK.grow(6.0).has_point(pos):
			return true
	elif active_tab == 2:
		for r in 4:
			var y := MIXER_ROW_Y0 + float(r) * MIXER_ROW_STEP
			if Rect2(MIXER_TRACK_X - 4.0, y - 14.0, MIXER_TRACK_W + 8.0, 28.0).has_point(pos):
				return true
	return false

func handle_click(arena, router, pos: Vector2) -> bool:
	# 页签点击
	for i in TAB_TITLES.size():
		if tab_rect(i).has_point(pos):
			set_tab(arena, i)
			router.play_sfx("tab", arena.mix[1])
			return true
	# Tab 0 右侧快捷混音条（精确命中 qa-stage4.gd 的 Vector2(638, 183)）
	if active_tab == 0:
		if QUICK_SLIDER_ZONE.has_point(pos):
			var idx := floori((pos.y - QUICK_SLIDER_ZONE.position.y) / 81.0)
			if idx in range(3):
				drag_mode = "quick"
				drag_channel = idx
				arena.settings_drag_channel = idx
				arena.set_volume(idx, arena.slider_value(pos.x), false)
				return true
		if QUICK_MASTER_TRACK.grow(8.0).has_point(pos):
			drag_mode = "quick_master"
			drag_channel = -1
			set_master_volume(arena, arena.slider_value(pos.x), false)
			return true
	# Tab 2 四轨精细混音滑块
	elif active_tab == 2:
		for r in 4:
			var y := MIXER_ROW_Y0 + float(r) * MIXER_ROW_STEP
			if Rect2(MIXER_TRACK_X - 4.0, y - 14.0, MIXER_TRACK_W + 8.0, 28.0).has_point(pos):
				drag_mode = "mixer"
				drag_channel = -1 if r == 0 else (r - 1)
				var pct := roundi((pos.x - MIXER_TRACK_X) * 100.0 / MIXER_TRACK_W)
				if drag_channel == -1:
					set_master_volume(arena, pct, false)
				else:
					arena.set_volume(drag_channel, pct, false)
				return true
	return false

func draw(canvas: CanvasItem, arena, router) -> void:
	var font: Font = arena.font
	var titlefont: Font = arena.titlefont
	var mono: Font = router.mono_font

	# 顶部标题与返回提示
	P.draw_cinnabar_seal(canvas, titlefont, Vector2(28.0, 16.0), "工", 28.0, true)
	canvas.draw_string(titlefont, Vector2(66.0, 39.0), "天工设置中心", HORIZONTAL_ALIGNMENT_LEFT, 240.0, 26, T.TEXT_PRIMARY)
	canvas.draw_string(font, Vector2(460.0, 36.0), "Q / E 或手柄 LB/RB 切换分页 · Esc 返回", HORIZONTAL_ALIGNMENT_RIGHT, 312.0, 12, T.TEXT_MUTED)

	# 四页签胶囊
	for i in TAB_TITLES.size():
		var tr := tab_rect(i)
		var is_cur := i == active_tab
		P.draw_tab_pill(canvas, font, mono, tr, TAB_TITLES[i][0], TAB_TITLES[i][1], is_cur, 0.0)

	canvas.draw_line(Vector2(28.0, 102.0), Vector2(772.0, 102.0), T.HAIRLINE, 1.0)

	# 按分页绘制内容底板
	match active_tab:
		0: _draw_tab_controls(canvas, arena, router)
		1: _draw_tab_display(canvas, arena, router)
		2: _draw_tab_audio(canvas, arena, router)
		3: _draw_tab_match(canvas, arena, router)

	# 绘制菜单按钮
	for i in arena.menu.size():
		_draw_menu_item(canvas, arena, router, i, arena.menu[i])

	# 状态反馈条
	var fb_rect := Rect2(28.0, 488.0, 744.0, 34.0)
	var is_conflict: bool = arena.settings_feedback.contains("冲突") or arena.settings_feedback.contains("固定") or arena.settings_feedback.contains("失败")
	P.draw_jade_tablet(
		canvas,
		fb_rect,
		T.with_alpha(T.ACCENT_CINNABAR_DARK if is_conflict else T.BG_PANEL, 0.90),
		T.ACCENT_CINNABAR if is_conflict else T.HAIRLINE,
		Color(0, 0, 0, 0),
		T.CHAMFER_XS,
		false
	)
	if is_conflict:
		P.draw_cinnabar_seal(canvas, titlefont, Vector2(fb_rect.position.x + 8.0, fb_rect.position.y + 7.0), "警", 20.0, true)
	var default_hints := [
		"↑↓ 选择 · Enter 捕获新键或手柄按键 · 保留键 F2–F12 / .",
		"窗口分辨率与显示模式即时生效 · Alt+Enter / F11 随时切换全屏",
		"拖动滑块或点击试听实时校准各轨音量 · 0% 自动静音",
		"局制、血量倍率与 AI 难度将于下局生效 · 判定框与步进即时生效",
	]
	var fb_text: String = default_hints[clampi(active_tab, 0, default_hints.size() - 1)] if arena.settings_feedback.is_empty() else arena.settings_feedback
	canvas.draw_string(font, Vector2(fb_rect.position.x + (36.0 if is_conflict else 14.0), fb_rect.position.y + 22.0), fb_text, HORIZONTAL_ALIGNMENT_LEFT, fb_rect.size.x - 48.0, 13, T.TEXT_PRIMARY if is_conflict else T.ACCENT_GOLD)

func _draw_tab_controls(canvas: CanvasItem, arena, router) -> void:
	var font: Font = arena.font
	var mono: Font = router.mono_font
	canvas.draw_string(font, Vector2(240.0, 134.0), "支持键盘与手柄捕获 · 同玩家自动互换", HORIZONTAL_ALIGNMENT_LEFT, 212.0, 11, T.TEXT_SECONDARY)

	# 右侧常驻四轨快捷混音碑面（保持精确坐标契约）
	var panel := Rect2(464.0, 108.0, 310.0, 368.0)
	P.draw_jade_tablet(canvas, panel, T.BG_PANEL, T.HAIRLINE_GOLD, T.HAIRLINE_DIM, T.CHAMFER_MD, false)
	canvas.draw_string(font, Vector2(484.0, 134.0), "快捷音律混音", HORIZONTAL_ALIGNMENT_LEFT, 160.0, 15, T.ACCENT_GOLD)
	canvas.draw_string(mono, Vector2(640.0, 134.0), "BGM/SFX/VO", HORIZONTAL_ALIGNMENT_RIGHT, 114.0, 10, T.TEXT_MUTED)
	canvas.draw_line(Vector2(484.0, 142.0), Vector2(754.0, 142.0), T.HAIRLINE, 1.0)

	var names := ["战斗音乐 BGM", "战斗音效 SFX", "角色配音 VO"]
	for i in 3:
		var center_y := 181.0 + float(i) * 81.0
		canvas.draw_string(font, Vector2(554.0, center_y - 6.0), names[i], HORIZONTAL_ALIGNMENT_LEFT, 136.0, 12, T.TEXT_PRIMARY)
		var track := Rect2(554.0, center_y + 6.0, 136.0, 8.0)
		var active_drag: bool = (drag_mode == "quick" and drag_channel == i) or arena.settings_drag_channel == i
		P.draw_slider_track(canvas, track, float(arena.mix[i]) / 100.0, T.ACCENT_GOLD if arena.mix[i] > 0 else T.TEXT_MUTED, active_drag)
		canvas.draw_string(mono, Vector2(554.0, center_y + 32.0), "%d%%" % arena.mix[i], HORIZONTAL_ALIGNMENT_CENTER, 136.0, 12, T.ACCENT_GOLD if arena.mix[i] > 0 else T.TEXT_MUTED)

	# 第四轨：主音量 Master
	canvas.draw_line(Vector2(484.0, 396.0), Vector2(754.0, 396.0), T.HAIRLINE, 1.0)
	canvas.draw_string(font, Vector2(554.0, 416.0), "主音量 Master", HORIZONTAL_ALIGNMENT_LEFT, 100.0, 11, T.TEXT_SECONDARY)
	canvas.draw_string(mono, Vector2(654.0, 416.0), "%d%%" % master_volume, HORIZONTAL_ALIGNMENT_RIGHT, 36.0, 11, T.ACCENT_JADE)
	P.draw_slider_track(canvas, QUICK_MASTER_TRACK, float(master_volume) / 100.0, T.ACCENT_JADE, drag_mode == "quick_master")

func _draw_tab_display(canvas: CanvasItem, arena, router) -> void:
	var font: Font = arena.font
	var mono: Font = router.mono_font
	var card := Rect2(28.0, 116.0, 744.0, 360.0)
	P.draw_jade_tablet(canvas, card, T.BG_PANEL, T.HAIRLINE_GOLD, T.HAIRLINE_DIM, T.CHAMFER_MD, false)

	var rows := [
		["窗口分辨率", "预设范围 800×600 至 1920×1080（窗口模式即时生效）", 164.0],
		["显示模式", "切换窗口、无边框全屏与独占全屏（快捷键 Alt+Enter / F11）", 234.0],
		["整数锐利缩放", "开启 2x 整数缩放，防止像素精灵在高分屏插值发虚", 304.0],
		["垂直同步 VSync", "开启以消除画面撕裂，竞技低延迟可按需关闭", 374.0],
		["场景动态粒子", "王庭飞雪与灵气微尘粒子效果", 444.0],
	]
	for idx in rows.size():
		var r: Array = rows[idx]
		var y: float = r[2]
		if idx % 2 == 0:
			canvas.draw_rect(Rect2(44.0, y - 26.0, 712.0, 56.0), T.BG_ROW_ALT)
		canvas.draw_string(font, Vector2(60.0, y - 2.0), r[0], HORIZONTAL_ALIGNMENT_LEFT, 360.0, 15, T.TEXT_PRIMARY)
		canvas.draw_string(font, Vector2(60.0, y + 18.0), r[1], HORIZONTAL_ALIGNMENT_LEFT, 380.0, 11, T.TEXT_SECONDARY)

	# 分辨率中心读数
	var res: Vector2i = RESOLUTIONS[resolution_index]
	var res_box := Rect2(506.0, 144.0, 176.0, 42.0)
	P.draw_jade_tablet(canvas, res_box, T.BG_SLOT, T.HAIRLINE_GOLD, Color(0, 0, 0, 0), T.CHAMFER_XS, false)
	P.draw_centered_text(canvas, mono, res_box, "%d × %d" % [res.x, res.y], 15, T.ACCENT_GOLD_BRIGHT)

func _draw_tab_audio(canvas: CanvasItem, arena, router) -> void:
	var font: Font = arena.font
	var mono: Font = router.mono_font
	var card := Rect2(28.0, 116.0, 744.0, 360.0)
	P.draw_jade_tablet(canvas, card, T.BG_PANEL, T.HAIRLINE_GOLD, T.HAIRLINE_DIM, T.CHAMFER_MD, false)

	var channels := [
		["主音量 Master", master_volume, T.ACCENT_JADE, "全局总控"],
		["战斗音乐 BGM", arena.mix[0], T.ACCENT_GOLD, "标题与战场配乐"],
		["战斗音效 SFX", arena.mix[1], T.ACCENT_GOLD, "招式打击与玉磬 UI"],
		["角色配音 Voice", arena.mix[2], T.ACCENT_GOLD, "觉醒与宿命台词"],
	]
	for i in channels.size():
		var y := MIXER_ROW_Y0 + float(i) * MIXER_ROW_STEP
		var info: Array = channels[i]
		if i % 2 == 0:
			canvas.draw_rect(Rect2(44.0, y - 32.0, 712.0, 66.0), T.BG_ROW_ALT)
		canvas.draw_string(font, Vector2(56.0, y - 2.0), info[0], HORIZONTAL_ALIGNMENT_LEFT, 120.0, 14, T.TEXT_PRIMARY)
		canvas.draw_string(font, Vector2(56.0, y + 16.0), info[3], HORIZONTAL_ALIGNMENT_LEFT, 120.0, 10, T.TEXT_MUTED)
		var track := Rect2(MIXER_TRACK_X, y - 2.0, MIXER_TRACK_W, 10.0)
		var is_active := drag_mode == "mixer" and ((i == 0 and drag_channel == -1) or (i > 0 and drag_channel == i - 1))
		P.draw_slider_track(canvas, track, float(info[1]) / 100.0, info[2] if info[1] > 0 else T.TEXT_MUTED, is_active)
		canvas.draw_string(mono, Vector2(MIXER_TRACK_X, y + 24.0), "%d%%" % info[1] + ("  静音" if info[1] == 0 else ""), HORIZONTAL_ALIGNMENT_CENTER, MIXER_TRACK_W, 12, info[2] if info[1] > 0 else T.ACCENT_CINNABAR)

func _draw_tab_match(canvas: CanvasItem, arena, router) -> void:
	var font: Font = arena.font
	var card := Rect2(28.0, 116.0, 744.0, 360.0)
	P.draw_jade_tablet(canvas, card, T.BG_PANEL, T.HAIRLINE_GOLD, T.HAIRLINE_DIM, T.CHAMFER_MD, false)
	canvas.draw_string(font, Vector2(44.0, 140.0), "局制、血量倍率与 AI 难度将于下一场对局生效；判定框与单帧步进即时生效", HORIZONTAL_ALIGNMENT_LEFT, 700.0, 12, T.TEXT_SECONDARY)

func _draw_menu_item(canvas: CanvasItem, arena, router, index: int, m: Array) -> void:
	var font: Font = arena.font
	var titlefont: Font = arena.titlefont
	var mono: Font = router.mono_font
	var rect: Rect2 = m[1]
	var cmd: String = str(m[2])
	var active: bool = index == arena.selected
	var h_t: float = router.get_hover_t(index, active)

	if cmd.begins_with("bind"):
		var slot := int(cmd.trim_prefix("bind"))
		var capturing: bool = arena.rebinding == slot
		var fill_col := T.BG_PANEL.lerp(T.BG_ELEVATED, maxf(h_t, 1.0 if capturing else 0.0))
		var border_col := T.ACCENT_GOLD_BRIGHT if capturing else (T.HAIRLINE_GOLD_ACTIVE if active else T.HAIRLINE)
		P.draw_jade_tablet(canvas, rect, fill_col, border_col, Color(0, 0, 0, 0), T.CHAMFER_XS, active or capturing)
		# 左侧动作名
		canvas.draw_string(font, Vector2(rect.position.x + 12.0, rect.get_center().y + 5.0), arena.KEY_NAMES[slot], HORIZONTAL_ALIGNMENT_LEFT, 60.0, 13, T.TEXT_PRIMARY)
		# 右侧键帽 + 手柄微标
		var cap_text: String = "按键…" if capturing else OS.get_keycode_string(arena.bindings[arena.bind_side][slot])
		var joy_text: String = arena.joy_label_for(arena.bind_side, slot)
		P.draw_keycap(canvas, mono, Rect2(rect.end.x - 122.0, rect.position.y + 8.0, 74.0, 30.0), cap_text, active, false, capturing)
		P.draw_badge_chip(canvas, mono, Rect2(rect.end.x - 42.0, rect.position.y + 11.0, 34.0, 24.0), joy_text, T.BG_SLOT, T.HAIRLINE, T.TEXT_SECONDARY, 9)
		return

	if cmd == "side":
		P.draw_jade_button(canvas, font, titlefont, rect, str(m[0]) + "  ⇄", active, h_t, "", "键", false)
		return

	P.draw_jade_button(canvas, font, titlefont, rect, str(m[0]), active, h_t)
