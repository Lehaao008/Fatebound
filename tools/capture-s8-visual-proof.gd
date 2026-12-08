extends SceneTree
## Stage 8 Real OpenGL Visual Proof Capture (`gl_compatibility`, 1600x1200)
## Captures all raw frames for the 6 required Stage 8 visual proof sheets and exits cleanly.

var arena
var output_dir := ""
var meta: Array[Dictionary] = []
var errors: Array[String] = []
var saved_user_settings := ""
var saved_user_keys := ""
var had_user_settings := false
var had_user_keys := false


func _initialize() -> void:
	call_deferred("run")


func _backup_user_configs() -> void:
	if FileAccess.file_exists("user://settings.cfg"):
		had_user_settings = true
		saved_user_settings = FileAccess.get_file_as_string("user://settings.cfg")
	if FileAccess.file_exists("user://keys.cfg"):
		had_user_keys = true
		saved_user_keys = FileAccess.get_file_as_string("user://keys.cfg")


func _restore_user_configs() -> void:
	if had_user_settings:
		var f := FileAccess.open("user://settings.cfg", FileAccess.WRITE)
		if f != null:
			f.store_string(saved_user_settings)
			f.close()
	if had_user_keys:
		var f := FileAccess.open("user://keys.cfg", FileAccess.WRITE)
		if f != null:
			f.store_string(saved_user_keys)
			f.close()


func run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 1 or DisplayServer.get_name() == "headless":
		push_error("Usage: Godot_win64.exe --path . --rendering-method gl_compatibility --resolution 1600x1200 --script tools/capture-s8-visual-proof.gd -- <out_dir>")
		quit(2)
		return
	output_dir = args[0]
	if DirAccess.make_dir_recursive_absolute(output_dir) != OK:
		quit(2)
		return

	_backup_user_configs()

	arena = load("res://main.tscn").instantiate()
	root.add_child(arena)
	arena.set_physics_process(false)
	arena.diagnostic_mode = true
	arena.mode = 1
	arena.round_config = {"hp": 100, "time": 99, "boxes": false, "step": false, "wins": 2}
	# Clean default bindings & volumes for crisp UI screenshots
	arena.input_bindings.restore_defaults("all")
	arena._sync_bindings_from_controller()
	arena.audio_settings.reset_defaults()
	arena.mix = [100, 100, 100]
	arena.display_ctrl.reset_defaults()
	arena.stage_motion = true
	arena.training_settings.reset_defaults()

	# Force crisp 1600x1200 window viewport
	var win := root
	if win != null:
		win.size = Vector2i(1600, 1200)
		win.content_scale_size = Vector2i(800, 600)
		win.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
		win.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_KEEP
		win.content_scale_stretch = Window.CONTENT_SCALE_STRETCH_INTEGER
	await _settle(4)

	# === 1. Title Screen ===
	arena.go("title")
	arena.selected = 0
	arena.ui_router.view_enter_t = 1.0
	await _settle(4)
	await _snap("01_title.png", "暗金玄玉主标题界面")

	# === 2A. Select Screen (Official 2-Char Dual Jade) ===
	arena.ui_router.set_roster_override([])
	arena.mode = 0
	arena.training = false
	arena.selected_slot = 0
	arena.select_heroes = [0, 1]
	arena.supports = [0, 2]
	arena.selected_stage = 0
	arena.go("select")
	arena.ui_router.view_enter_t = 1.0
	await _settle(4)
	await _snap("02a_select_2char.png", "正式 2 角色双璧选人盘")

	# === 2B. Select Screen (6-Char Dynamic Grid Proof) ===
	var six_roster := [
		{"id": "fy", "base_id": "fy", "fighter_index": 0, "name": "方源", "school": "万我 · 魔道", "summary": "春秋蝉复生 · 逆流河攒水", "seal": "魔", "accent": "#3CA385", "forms": [{"id": "fy", "label": "玄袍本尊"}, {"id": "fy2", "label": "春秋蝉"}]},
		{"id": "lg", "base_id": "lg", "fighter_index": 1, "name": "龙公", "school": "气道 · 天庭", "summary": "四眼免控 · 三气归来", "seal": "天", "accent": "#D8A94B", "forms": [{"id": "lg", "label": "紫鬃龙威"}, {"id": "lg2", "label": "龙御上宾"}, {"id": "lg3", "label": "三气归来"}]},
		{"id": "_archetype_test", "base_id": "_archetype_test", "fighter_index": 0, "name": "太白剑仙", "school": "剑道 · 试炼", "summary": "四连定拍 · 镜反三阶", "seal": "剑", "accent": "#70B5D8", "forms": [{"id": "_archetype_test", "label": "剑意初成"}, {"id": "_archetype_test_2", "label": "星河剑躯"}, {"id": "_archetype_test_3", "label": "太白真仙"}]},
		{"id": "bai", "base_id": "fy", "fighter_index": 0, "name": "白凝冰", "school": "冰雪 · 北原", "summary": "十绝体霜封 · 寒刃突进", "seal": "冰", "accent": "#76D0E8", "forms": [{"id": "bai", "label": "北冥冰魄"}, {"id": "bai2", "label": "玄冰绝体"}]},
		{"id": "hei", "base_id": "lg", "fighter_index": 1, "name": "黑楼兰", "school": "力道 · 真武", "summary": "大力真武 · 破阵狂涛", "seal": "力", "accent": "#C97F52", "forms": [{"id": "hei", "label": "暗甲霸主"}, {"id": "hei2", "label": "大力真武"}]},
		{"id": "qin", "base_id": "fy", "fighter_index": 0, "name": "秦百胜", "school": "魂道 · 五指", "summary": "百胜威压 · 魂焰贯天", "seal": "魂", "accent": "#B38CE0", "forms": [{"id": "qin", "label": "百胜魔尊"}]},
	]
	arena.ui_router.set_roster_override(six_roster)
	arena.select_heroes = [2, 1]
	arena.selected_slot = 0
	arena.selected_stage = 1
	arena.go("select")
	arena.ui_router.view_enter_t = 1.0
	await _settle(4)
	await _snap("02b_select_6char.png", "临时注入 6 角色多列印谱网格")
	arena.ui_router.set_roster_override([])

	# === 3. Settings 4 Tabs ===
	arena.settings_from = "title"
	arena.go("settings")
	arena.ui_router.view_enter_t = 1.0
	arena.bind_side = 0
	# Tab 0: Controls + live cross-player conflict warning seal
	arena.ui_router.settings_modal.set_tab(arena, 0)
	arena.set_master_volume(90, false)
	arena.set_volume(0, 75, false)
	arena.set_volume(1, 85, false)
	arena.set_volume(2, 100, false)
	arena.dispatch("bind4")
	var conflict_ev := InputEventKey.new()
	conflict_ev.keycode = arena.bindings[1][4]
	conflict_ev.pressed = true
	arena._input(conflict_ev)
	await _settle(4)
	await _snap("03a_settings_tab0_controls.png", "设置 01 操控与手柄（含双设备键帽与朱砂冲突印）")

	# Cancel rebind cleanly before switching tabs
	arena.input_bindings.cancel_rebind()
	arena.rebinding = -1
	arena.settings_feedback = ""

	# Tab 1: Display
	arena.ui_router.settings_modal.set_tab(arena, 1)
	await _settle(4)
	await _snap("03b_settings_tab1_display.png", "设置 02 画面与窗口（1600x1200 2x 整数缩放）")

	# Tab 2: Audio 4-track Mixer
	arena.ui_router.settings_modal.set_tab(arena, 2)
	await _settle(4)
	await _snap("03c_settings_tab2_audio.png", "设置 03 音律混音（四轨滑块与试听）")

	# Tab 3: Match & Training
	arena.ui_router.settings_modal.set_tab(arena, 3)
	await _settle(4)
	await _snap("03d_settings_tab3_match.png", "设置 04 对局与演武")

	# === 4A. Pause Movelist over frozen battle ===
	arena.training = false
	arena.mode = 1
	arena.chosen = [0, 1]
	arena.stage_index = 0
	arena.stage_data = arena.stages[0]
	var pair_pause: Array = arena.core_setup(110.0)
	pair_pause[0].qi = 240.0
	pair_pause[1].qi = 160.0
	arena.taps = [{"attack": true}, {}]
	for _i in 6:
		arena.core_step(1)
		arena.taps = [{}, {}]
	arena.move_list_side = 0
	arena.move_list_page = 0
	arena.go("pause")
	arena.ui_router.view_enter_t = 1.0
	await _settle(4)
	await _snap("04a_pause_movelist.png", "战斗冻结背景 + 分类出招表")

	# === 4B. Training Mode with Expanded Training Drawer ===
	arena.training = true
	arena.training_panel_open = true
	arena.training_diagnostics = false
	arena.training_dummy = 0
	arena.chosen = [0, 1]
	arena.stage_index = 0
	arena.stage_data = arena.stages[0]
	arena.new_round()
	arena.round_intro_ticks = 0
	arena.fighters[0].x = 1520.0
	arena.fighters[1].x = 1612.0
	arena.camera = 1566.0
	for _i in 20:
		arena.update_camera()
	# Execute a real attack so trace + frame advantage badge populate live
	arena.taps = [{"attack": true}, {}]
	for _i in 10:
		arena.core_step(1)
		arena.taps = [{}, {}]
	await _settle(4)
	await _snap("04b_training_drawer.png", "演武练功场 + 展开快捷抽屉与帧差徽标")

	# === 5A. Live Battle HUD (gold_ink_bar + trail dissolve + combo pop + clean center) ===
	arena.training = false
	arena.mode = 1
	arena.arcade_match = false
	arena.chosen = [0, 1]
	arena.stage_index = 0
	arena.stage_data = arena.stages[0]
	var pair_hud: Array = arena.core_setup(94.0)
	arena.arcade_match = true
	arena.match_config = [1, 100, 99, 0, 2, 1, 2]
	arena.round_wins = [1, 0]
	arena.round_index = 2
	pair_hud[0].qi = 265.0
	pair_hud[1].qi = 185.0
	pair_hud[0].hp = 780.0
	pair_hud[1].hp = 640.0
	arena.hp_trails = [840.0, 810.0]
	arena.hp_wait = [18, 18]
	# Execute real 4-hit combo so combo jump text and hitsparks show cleanly
	var hud_hits := 0
	for t in range(1, 95):
		arena.taps = [{"attack": true} if t >= 6 and t % 4 == 0 else {}, {}]
		arena.held = [{}, {}]
		var before_h: int = pair_hud[0].normal_hits
		arena.core_step(1)
		if pair_hud[0].normal_hits & ~before_h:
			hud_hits += 1
			if hud_hits >= 4:
				break
	arena.ui_router.step_ui(0.016)
	await _settle(2)
	await _snap("05a_battle_hud.png", "激战 HUD（斜切金属气血条、残血尾迹、三段气槽与连击跳字）")

	# === 5B. Result Plaque ===
	arena.match_winner = 0
	arena.round_wins = [2, 1]
	arena.result_profiles = ["fy2", "lg3"]
	arena.result_portrait_key = "stage4/fy2-win"
	arena.finish = "春秋蝉 · 方源 胜"
	arena.match_stats = [
		{"combo": 11, "damage": 1842.0, "parries": 4, "ticks": 3480},
		{"combo": 8, "damage": 1590.0, "parries": 2, "ticks": 3480},
	]
	arena.go("result")
	arena.ui_router.view_enter_t = 1.0
	await _settle(4)
	await _snap("05b_result_plaque.png", "战后朱砂胜印与四维战绩结算碑文页")

	# === 6. LG3 Upright Spine & Tri-Qi 6-Hit Combo Strip (8 panels) ===
	arena.training = false
	arena.arcade_match = false
	arena.mode = 1
	arena.chosen = [1, 0] # P1 = lg, P2 = fy
	arena.stage_index = 1 # Tianting battlefield for dramatic contrast
	arena.stage_data = arena.stages[1]
	arena.round_config = {"hp": 200, "time": 99, "boxes": false, "step": false, "wins": 1}

	# Panel 1: lg3 Idle (upright dragon spine)
	var pair_lg3: Array = arena.core_setup(180.0)
	arena.battle_qa.test_profile(pair_lg3[0], "lg3")
	pair_lg3[0].lg_berserk = 480
	pair_lg3[0].qi = 300.0
	pair_lg3[1].hp = 2000.0
	pair_lg3[1].hp_max = 2000.0
	var center_x: float = (float(arena.stage_data.left) + float(arena.stage_data.right)) * 0.5
	pair_lg3[0].x = center_x - 90.0
	pair_lg3[1].x = center_x + 90.0
	arena.camera = center_x
	for _i in 60:
		arena.update_camera()
	for _i in 6:
		arena.core_step(1)
	await _settle(2)
	await _snap("06_01_lg3_idle.png", "LG3 待机 · 挺拔龙躯脊柱")

	# Panel 2: lg3 Sprint (upright run)
	pair_lg3[0].x = center_x - 240.0
	pair_lg3[1].x = center_x + 240.0
	arena.camera = center_x
	for _i in 40:
		arena.update_camera()
	for _i in 12:
		arena.held = [{"right": true}, {}]
		arena.taps = [{}, {}]
		arena.core_step(1)
	await _settle(2)
	await _snap("06_02_lg3_run.png", "LG3 疾奔 · 挺拔龙躯脊柱")

	# Panels 3..8: lg3 砍1..砍6 real 6-hit combo against fy!
	pair_lg3 = arena.core_setup(94.0)
	arena.battle_qa.test_profile(pair_lg3[0], "lg3")
	pair_lg3[0].lg_berserk = 480
	pair_lg3[0].qi = 300.0
	pair_lg3[1].hp = 2000.0
	pair_lg3[1].hp_max = 2000.0
	pair_lg3[0].x = center_x - 47.0
	pair_lg3[1].x = center_x + 47.0
	arena.camera = center_x
	for _i in 80:
		arena.update_camera()
	var lg3_hits := 0
	var fy_start_hp: float = pair_lg3[1].hp
	for t in range(1, 220):
		var before_bits: int = pair_lg3[0].normal_hits
		arena.taps = [{"attack": true} if t >= 8 and t < 170 else {}, {}]
		arena.held = [{}, {}]
		arena.core_step(1)
		if pair_lg3[0].normal_hits & ~before_bits:
			lg3_hits += 1
			# Step 1 extra visual frame if needed so swing VFX + damage flash peak cleanly
			arena.queue_redraw()
			await _settle(1)
			var dmg_total := roundi(fy_start_hp - pair_lg3[1].hp)
			await _snap("06_%02d_lg3_j%d.png" % [lg3_hits + 2, lg3_hits], "LG3 砍%d 命中 · %d连击 · 累计伤 %d" % [lg3_hits, pair_lg3[0].combo, dmg_total])
			if lg3_hits >= 6:
				break
	if lg3_hits < 6:
		errors.append("LG3 6-hit combo only captured %d/6 hits" % lg3_hits)

	var report := FileAccess.open(output_dir.path_join("capture_meta.json"), FileAccess.WRITE)
	if report != null:
		report.store_string(JSON.stringify({"frames": meta, "errors": errors}, "\t"))
		report.close()

	_restore_user_configs()
	for p in arena.impact_audio.voices + arena.impact_audio.speech + [arena.impact_audio.bgm_player]:
		p.stop()
	arena.queue_free()
	await process_frame
	print("S8_VISUAL_CAPTURE_DONE frames=%d errors=%d" % [meta.size(), errors.size()])
	quit(0 if errors.is_empty() else 1)


func _settle(frames_count: int) -> void:
	for _i in frames_count:
		arena.queue_redraw()
		if arena.ui_router != null:
			arena.ui_router.queue_redraw()
		await process_frame


func _snap(filename: String, label: String) -> void:
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	var full := output_dir.path_join(filename)
	if img == null or img.save_png(full) != OK:
		errors.append("Failed to save " + filename)
		return
	meta.append({
		"file": filename,
		"label": label,
		"width": img.get_width(),
		"height": img.get_height(),
	})
	print("CAPTURED ", filename, " ", img.get_width(), "x", img.get_height(), " ", label)
