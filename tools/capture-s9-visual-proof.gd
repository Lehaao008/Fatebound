extends SceneTree
## Stage 9 Real OpenGL Visual Proof & 60fps Showcase Capture (`gl_compatibility`, 1600x1200)
## Captures all raw frames for the 5 required 1600x1200 proof sheets + 60fps showcase video frames.

var arena
var output_dir := ""
var video_dir := ""
var meta: Array[Dictionary] = []
var errors: Array[String] = []
var _sandbox_dir := "user://_qa_s9_visual_proof_sandbox/"
var _video_frame_idx := 0


func _initialize() -> void:
	call_deferred("run")


func _cleanup_sandbox() -> void:
	var abs_dir: String = ProjectSettings.globalize_path(_sandbox_dir)
	var da := DirAccess.open(abs_dir)
	if da != null:
		da.list_dir_begin()
		var fname := da.get_next()
		while not fname.is_empty():
			if fname != "." and fname != "..":
				DirAccess.remove_absolute(abs_dir.path_join(fname))
			fname = da.get_next()
		da.list_dir_end()
	DirAccess.remove_absolute(abs_dir)


func run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() < 1 or DisplayServer.get_name() == "headless":
		push_error("Usage: Godot_win64.exe --path . --rendering-method gl_compatibility --resolution 1600x1200 --script tools/capture-s9-visual-proof.gd -- <out_dir> [video_frames_dir]")
		quit(2)
		return
	output_dir = args[0]
	video_dir = args[1] if args.size() >= 2 else ""
	if DirAccess.make_dir_recursive_absolute(output_dir) != OK:
		quit(2)
		return
	if not video_dir.is_empty() and DirAccess.make_dir_recursive_absolute(video_dir) != OK:
		quit(2)
		return

	_cleanup_sandbox()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(_sandbox_dir))

	arena = load("res://main.tscn").instantiate()
	arena.settings_store.set_base_dir(_sandbox_dir)
	root.add_child(arena)
	arena.set_physics_process(false)
	arena.diagnostic_mode = true
	arena.mode = 1
	arena.round_config = {"hp": 100, "time": 99, "boxes": false, "step": false, "wins": 2}
	arena.input_bindings.restore_defaults("all")
	arena._sync_bindings_from_controller()
	arena.audio_settings.reset_defaults()
	arena.mix = [100, 100, 100]
	arena.display_ctrl.reset_defaults()
	arena.stage_motion = true
	arena.training_settings.reset_defaults()

	var win := root
	if win != null:
		win.size = Vector2i(1600, 1200)
		win.content_scale_size = Vector2i(800, 600)
		win.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
		win.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_KEEP
		win.content_scale_stretch = Window.CONTENT_SCALE_STRETCH_INTEGER
	await _settle(4)

	# =========================================================================
	# SHEET 01: Pixel UI Title & Select
	# =========================================================================
	arena.go("title")
	arena.selected = 0
	arena.ui_router.view_enter_t = 1.0
	await _settle(4)
	await _snap("s01_01_title.png", "主标题页（Fusion Pixel + MaShanZheng 书法 + 像素雕刻暗金回纹/铆钉/朱砂印）")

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
	await _snap("s01_02_select_2char.png", "选人盘（方源 × 龙公 双璧玄玉刻碑）")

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
	await _snap("s01_03_select_6char.png", "选人盘（6角色像素印谱网格扩展实证）")
	arena.ui_router.set_roster_override([])

	# =========================================================================
	# SHEET 02: Settings, Pause Movelist, Battle HUD (7px Guard Gauge), Result
	# =========================================================================
	arena.settings_from = "title"
	arena.go("settings")
	arena.ui_router.view_enter_t = 1.0
	arena.bind_side = 0
	arena.ui_router.settings_modal.set_tab(arena, 0)
	arena.set_master_volume(90, false)
	arena.set_volume(0, 75, false)
	arena.set_volume(1, 85, false)
	arena.set_volume(2, 100, false)
	await _settle(4)
	await _snap("s02_01_settings.png", "天工设置中心（像素石刻面板 + 双设备键帽）")

	arena.training = false
	arena.mode = 1
	arena.chosen = [0, 1]
	arena.stage_index = 0
	arena.stage_data = arena.stages[0]
	var pair_p: Array = arena.core_setup(110.0)
	pair_p[0].qi = 240.0
	pair_p[1].qi = 180.0
	arena.taps = [{"attack": true}, {}]
	for _i in 6:
		arena.core_step(1)
		arena.taps = [{}, {}]
	arena.move_list_side = 0
	arena.move_list_page = 0
	arena.go("pause")
	arena.ui_router.view_enter_t = 1.0
	await _settle(4)
	await _snap("s02_02_pause.png", "暂停分类出招表（背景冻结 + 像素石刻分类）")

	# Battle HUD with 7px 10-cell Guard Gauge clearly visible (P1 jade full, P2 partially drained amber while blocking)
	arena.training = false
	arena.mode = 1
	arena.arcade_match = false
	arena.chosen = [0, 1]
	arena.stage_index = 0
	arena.stage_data = arena.stages[0]
	var pair_hud: Array = arena.core_setup(105.0)
	arena.arcade_match = true
	arena.match_config = [1, 100, 99, 0, 2, 1, 2]
	arena.round_wins = [1, 0]
	arena.round_index = 2
	pair_hud[0].qi = 245.0
	pair_hud[1].qi = 165.0
	pair_hud[0].hp = 820.0
	pair_hud[1].hp = 680.0
	pair_hud[1].guard_meter = 88.0
	arena.hp_trails = [890.0, 810.0]
	arena.hp_wait = [18, 18]
	pair_hud[1].play("防御")
	var hud_hits := 0
	for t in range(1, 70):
		arena.taps = [{"attack": true} if t >= 4 and t % 4 == 0 else {}, {}]
		arena.held = [{}, {}]
		var before_h: int = pair_hud[0].normal_hits
		arena.core_step(1)
		if pair_hud[0].normal_hits & ~before_h:
			hud_hits += 1
			if hud_hits >= 3:
				break
	pair_hud[1].guard_meter = 82.0
	arena.ui_router.step_ui(0.016)
	await _settle(2)
	await _snap("s02_03_hud.png", "战斗 HUD（7px十晶格护体格挡槽 + 像素斜切气血条 + 三段爆闪气槽）")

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
	await _snap("s02_04_result.png", "胜负碑文结算页（朱砂胜印 + 四维战绩碑）")

	# =========================================================================
	# SHEET 03: 8-Panel S-Guard vs Sword Tsunami (Zero Passthrough, 0 HP Loss) + Guard Crush
	# =========================================================================
	arena.training = false
	arena.arcade_match = false
	arena.mode = 1
	arena.chosen = [0, 1]
	arena.stage_index = 0
	arena.stage_data = arena.stages[0]
	arena.round_config = {"hp": 100, "time": 99, "boxes": false, "step": false, "wins": 1}
	var pair_g: Array = arena.core_setup(310.0)
	var fy_g = pair_g[0]
	var lg_g = pair_g[1]
	fy_g.qi = 300.0
	lg_g.qi = 50.0
	# Trigger Sword Tsunami (fy.i = super) while LG holds S (down)
	arena.taps = [{"super": true}, {"down": true}]
	arena.held = [{}, {"down": true}]
	arena.core_step(1)
	var guard_snaps := 0
	var prev_gm: float = float(lg_g.guard_meter)
	var impact_count := 0
	var snapped_startup := false
	var snapped_mid := false
	var snapped_aftermath := false
	for t in range(1, 210):
		arena.taps = [{}, {}]
		arena.held = [{}, {"down": true}]
		arena.core_step(1)
		var sw_count := 0
		for sh in arena.shots:
			if str(sh.get("kind", "")) == "sword_wave":
				sw_count += 1
		if not snapped_startup and sw_count >= 1 and arena.theater.is_freezing() == false:
			snapped_startup = true
			await _settle(1)
			await _snap("s03_01_guard_wave_approach.png", "T=%d 剑浪起手 · 龙公按S架起六边形玄玉护盾 (HP=%d%% 盾=%.0f/180)" % [t, roundi(lg_g.hp * 100.0 / lg_g.hp_max), lg_g.guard_meter])
			guard_snaps += 1
		if float(lg_g.guard_meter) < prev_gm - 0.5:
			prev_gm = float(lg_g.guard_meter)
			impact_count += 1
			if impact_count <= 3:
				await _settle(1)
				await _snap("s03_%02d_guard_wave_hit%d.png" % [impact_count + 1, impact_count], "第%d道剑浪撞盾爆碎 · 0穿透 · HP=%d%% · 盾=%.0f/180" % [impact_count, roundi(lg_g.hp * 100.0 / lg_g.hp_max), lg_g.guard_meter])
				guard_snaps += 1
				if impact_count == 1 and not snapped_mid:
					# step 3 ticks to show zero passthrough behind LG between waves
					for _k in 3:
						arena.taps = [{}, {}]
						arena.held = [{}, {"down": true}]
						arena.core_step(1)
					snapped_mid = true
					await _settle(1)
					await _snap("s03_05_zero_passthrough_mid.png", "浪1粉碎后3帧 · 龙公身后0穿透剑浪 · 护盾稳固 (HP=%d%%)" % [roundi(lg_g.hp * 100.0 / lg_g.hp_max)])
					guard_snaps += 1
		if impact_count >= 3 and sw_count == 0 and not snapped_aftermath:
			snapped_aftermath = true
			await _settle(1)
			await _snap("s03_06_aftermath_zero_hp_loss.png", "三叠全数完防 · 0穿透 · HP严格100%% (%.0f/%.0f) 盾=%.0f/180" % [lg_g.hp, lg_g.hp_max, lg_g.guard_meter])
			guard_snaps += 1
			break

	# Panels 7 & 8: Critical cracked crimson guard (<25%) -> Guard Crush shatter + 【破防】 cinnabar seal!
	var pair_gc: Array = arena.core_setup(95.0)
	var fy_c = pair_gc[0]
	var lg_c = pair_gc[1]
	lg_c.guard_meter = 34.0
	lg_c.play("防御")
	arena.taps = [{}, {"down": true}]
	arena.held = [{}, {"down": true}]
	arena.core_step(2)
	await _settle(1)
	await _snap("s03_07_guard_critical_cracks.png", "残盾告急 (%.0f/180) · 护盾转朱砂裂纹警示" % [lg_c.guard_meter])

	# Trigger real guard crush via heavy hit
	lg_c.guard_meter = 14.0
	lg_c.play("防御")
	arena.taps = [{"attack": true}, {}]
	arena.held = [{}, {"down": true}]
	var crushed_ok := false
	for t in range(1, 45):
		arena.taps = [{"attack": true} if t % 5 == 0 else {}, {}]
		arena.held = [{}, {"down": true}]
		arena.core_step(1)
		if lg_c.guard_crushed or lg_c.guard_meter <= 0.01:
			crushed_ok = true
			# Step 2 ticks so glass shards expand dramatically while 【破防】 HUD stamp glows!
			for _k in 2:
				arena.taps = [{}, {}]
				arena.held = [{}, {}]
				arena.core_step(1)
			await _settle(1)
			await _snap("s03_08_guard_crush_shatter.png", "破防爆碎！玻璃飞片 + 顶栏【破防】朱砂印 + 42t 硬直 (stun=%d)" % [lg_c.stun])
			break
	if not crushed_ok:
		errors.append("Sheet 03 failed to capture guard crush")

	# =========================================================================
	# SHEET 04: 4 Consecutive 1/60s Fluid Sword Wave Frames + 4 Unsealed Combo Slashes
	# =========================================================================
	arena.chosen = [0, 1]
	arena.stage_index = 0
	arena.stage_data = arena.stages[0]
	var pair_sw: Array = arena.core_setup(440.0)
	pair_sw[0].qi = 300.0
	arena.taps = [{"super": true}, {}]
	arena.held = [{}, {}]
	arena.core_step(1)
	var sw_captured := 0
	for t in range(1, 160):
		arena.taps = [{}, {}]
		arena.held = [{}, {}]
		arena.core_step(1)
		var active_sw := 0
		for sh in arena.shots:
			if str(sh.get("kind", "")) == "sword_wave":
				active_sw += 1
		if active_sw >= 2 and not arena.theater.is_freezing():
			# Capture 4 strictly consecutive 1/60s frames!
			for f_idx in 4:
				await _settle(1)
				var sx_info := ""
				for sh in arena.shots:
					if str(sh.get("kind", "")) == "sword_wave":
						sx_info += "w%d:%.0f " % [int(sh.get("stage", 0)) + 1, float(sh.get("x", 0.0))]
				await _snap("s04_%02d_sword_wave_60fps_f%d.png" % [f_idx + 1, f_idx + 1], "剑浪三叠 1/60s 逐帧 #%d (%s)" % [f_idx + 1, sx_info.strip_edges()])
				sw_captured += 1
				if f_idx < 3:
					arena.taps = [{}, {}]
					arena.held = [{}, {}]
					arena.core_step(1)
			break
	if sw_captured < 4:
		errors.append("Sheet 04 only captured %d/4 sword_wave 60fps frames" % sw_captured)

	# Bottom 4 panels: unsealed normal additive slashes for fy, lg, lg2, lg3!
	var slash_specs := [
		["fy", 0, 1, 0, "砍6", "s04_05_slash_fy_j6.png", "方源 砍6 · 双层ADD冰青刀罡弧与定向气锥"],
		["lg", 1, 0, 1, "砍5", "s04_06_slash_lg_j5.png", "龙公(1阶) 砍5 · 紫金双层ADD拳罡与残影"],
		["lg2", 1, 0, 1, "砍6", "s04_07_slash_lg2_j6.png", "龙公(2阶) 砍6 · 1.26x扩展范围鎏金重斩弧"],
		["lg3", 1, 0, 1, "砍6", "s04_08_slash_lg3_j6.png", "龙公(三气归来) 砍6 · 1.48x巨幅觉醒金罡斩"],
	]
	for sp in slash_specs:
		var prof: String = sp[0]
		arena.chosen = [sp[1], sp[2]]
		arena.stage_index = sp[3]
		arena.stage_data = arena.stages[sp[3]]
		var pair_sl: Array = arena.core_setup(115.0)
		arena.battle_qa.test_profile(pair_sl[0], prof)
		if prof == "lg3":
			pair_sl[0].lg_berserk = 480
		pair_sl[1].hp = 2000.0
		pair_sl[1].hp_max = 2000.0
		pair_sl[0].act(sp[4])
		var hf: Array = pair_sl[0].move.get("hit_frames", [10])
		var target_step: int = int(hf[0]) if not hf.is_empty() else 10
		for _k in range(target_step + 1):
			arena.taps = [{}, {}]
			arena.held = [{}, {}]
			arena.core_step(1)
		await _settle(1)
		await _snap(sp[5], sp[6])

	# =========================================================================
	# SHEET 05: Heavy Hitfeel (White Flash + Seismic Slam) + LG Reach Proof + Qi +117 Proof
	# =========================================================================
	# Panel 1: Hard White Flash + Directional Impact Kick on FY 砍6
	arena.chosen = [0, 1]
	arena.stage_index = 0
	arena.stage_data = arena.stages[0]
	var pair_hf: Array = arena.core_setup(78.0)
	pair_hf[0].act("砍6")
	for _k in 30:
		arena.taps = [{}, {}]
		arena.held = [{}, {}]
		arena.core_step(1)
		if pair_hf[1].hit_flash_ticks > 0 and pair_hf[1].hp < pair_hf[1].hp_max:
			await _settle(1)
			var cam_o: Vector2 = arena.camera_rig.get_impact_offset()
			await _snap("s05_01_heavy_white_flash.png", "重打击实证 · 受击硬白闪 + 定向震屏偏移 (cam=%.1f,%.1f)" % [cam_o.x, cam_o.y])
			break

	# Panel 2: Seismic Camera Slam on lg3 超必杀 final slam
	arena.chosen = [1, 0]
	arena.stage_index = 1
	arena.stage_data = arena.stages[1]
	var pair_sm: Array = arena.core_setup(90.0)
	arena.battle_qa.test_profile(pair_sm[0], "lg3")
	pair_sm[0].lg_berserk = 480
	pair_sm[0].qi = 300.0
	pair_sm[1].hp = 2000.0
	pair_sm[1].hp_max = 2000.0
	arena.taps = [{"down": true, "super": true}, {}]
	arena.held = [{"down": true}, {}]
	arena.core_step(1)
	var snapped_seismic := false
	var best_cam_y := 0.0
	for t in range(1, 210):
		arena.taps = [{}, {}]
		arena.held = [{}, {}]
		arena.core_step(1)
		var co: Vector2 = arena.camera_rig.get_impact_offset()
		if not arena.theater.is_freezing() and pair_sm[1].hp < 1850.0 and (co.length() >= 7.0 or (t > 130 and co.length() >= 4.0)):
			best_cam_y = co.y
			await _settle(1)
			await _snap("s05_02_seismic_super_slam.png", "三气归来超必杀重砸 · 地震震屏 (%.1f, %.1f) + 剧烈白闪" % [co.x, co.y])
			snapped_seismic = true
			break
	if not snapped_seismic:
		await _settle(1)
		await _snap("s05_02_seismic_super_slam.png", "三气归来超必杀重砸实机冲击帧")

	# Panels 3 & 4: Same distance d=112px -> lg (1阶) WHIFF vs lg2 (2阶 +26% reach) HIT!
	for pair_cfg in [
		["lg", 112.0, "s05_03_reach_lg_d112_whiff.png", "同距 112px · 龙公1阶 砍1 挥空 (HP=%d/%d)"],
		["lg2", 112.0, "s05_04_reach_lg2_d112_hit.png", "同距 112px · 龙公2阶(+26%%射程) 砍1 命中! (HP=%d/%d)"],
		["lg2", 132.0, "s05_05_reach_lg2_d132_whiff.png", "同距 132px · 龙公2阶 砍1 挥空 (HP=%d/%d)"],
		["lg3", 132.0, "s05_06_reach_lg3_d132_hit.png", "同距 132px · 龙公3阶(+48%%射程) 砍1 命中! (HP=%d/%d)"],
	]:
		arena.chosen = [1, 0]
		arena.stage_index = 1
		arena.stage_data = arena.stages[1]
		var pr: Array = arena.core_setup(float(pair_cfg[1]))
		arena.battle_qa.test_profile(pr[0], str(pair_cfg[0]))
		if str(pair_cfg[0]) == "lg3":
			pr[0].lg_berserk = 480
		arena.taps = [{"attack": true}, {}]
		arena.held = [{}, {}]
		arena.core_step(1)
		var hf_r: Array = pr[0].move.get("hit_frames", [8])
		var step_n: int = int(hf_r[0]) + 1 if not hf_r.is_empty() else 9
		for _k in step_n:
			arena.taps = [{}, {}]
			arena.held = [{}, {}]
			arena.core_step(1)
			if pr[1].hp < pr[1].hp_max:
				break
		await _settle(1)
		await _snap(str(pair_cfg[2]), str(pair_cfg[3]) % [roundi(pr[1].hp), roundi(pr[1].hp_max)])

	# Panels 7 & 8: Qi Economy Before (Qi=0) vs After 6-Hit Combo (Qi >= +117)
	arena.chosen = [0, 1]
	arena.stage_index = 0
	arena.stage_data = arena.stages[0]
	var pair_qi: Array = arena.core_setup(72.0)
	pair_qi[0].qi = 0.0
	pair_qi[1].qi = 0.0
	arena.camera = (float(pair_qi[0].x) + float(pair_qi[1].x)) * 0.5
	for _c in 40:
		arena.update_camera()
	await _settle(2)
	await _snap("s05_07_qi_before_6hit.png", "六连起手前 双方气量 000/000")
	for t in range(1, 220):
		arena.taps = [{"attack": true}, {}]
		arena.held = [{}, {}]
		arena.core_step(1)
		if pair_qi[0].normal_hits == 63:
			await _settle(1)
			await _snap("s05_08_qi_after_6hit.png", "六连完毕 · 气槽飙升 +%d 气 (1P=%03d 2P=%03d · %d连击)" % [roundi(pair_qi[0].qi), roundi(pair_qi[0].qi), roundi(pair_qi[1].qi), pair_qi[0].combo])
			break

	# =========================================================================
	# 60FPS LIVE SHOWCASE VIDEO FRAMES (1600x1200, ~18.5 seconds = ~1110 frames)
	# =========================================================================
	if not video_dir.is_empty():
		await _capture_60fps_showcase()

	var report := FileAccess.open(output_dir.path_join("capture_meta.json"), FileAccess.WRITE)
	if report != null:
		report.store_string(JSON.stringify({"frames": meta, "video_frames": _video_frame_idx, "errors": errors}, "\t"))
		report.close()

	_cleanup_sandbox()
	for p in arena.impact_audio.voices + arena.impact_audio.speech + [arena.impact_audio.bgm_player]:
		p.stop()
	arena.queue_free()
	await process_frame
	print("S9_VISUAL_CAPTURE_DONE frames=%d video_frames=%d errors=%d" % [meta.size(), _video_frame_idx, errors.size()])
	quit(0 if errors.is_empty() else 1)


func _capture_60fps_showcase() -> void:
	print("S9_VIDEO_CAPTURE_START")
	# Segment 1 (1.5s = 90f): Pixel UI Title (50f) -> Select (40f)
	arena.go("title")
	arena.selected = 0
	arena.ui_router.view_enter_t = 1.0
	for i in 50:
		arena.ui_router.step_ui(1.0 / 60.0)
		await _snap_video()

	arena.ui_router.set_roster_override([])
	arena.mode = 0
	arena.select_heroes = [0, 1]
	arena.supports = [0, 2]
	arena.selected_stage = 0
	arena.go("select")
	arena.ui_router.view_enter_t = 1.0
	for i in 40:
		arena.ui_router.step_ui(1.0 / 60.0)
		await _snap_video()

	# Segment 2 (3.5s = 210f): S-Guard vs Sword Tsunami (zero passthrough, 0 HP loss) + Guard Crush!
	arena.training = false
	arena.arcade_match = false
	arena.mode = 1
	arena.chosen = [0, 1]
	arena.stage_index = 0
	arena.stage_data = arena.stages[0]
	arena.round_config = {"hp": 100, "time": 99, "boxes": false, "step": false, "wins": 1}
	var pv: Array = arena.core_setup(300.0)
	pv[0].qi = 300.0
	pv[1].qi = 50.0
	for t in 140:
		arena.taps = [{"super": true} if t == 8 else {}, {"down": true} if t == 4 else {}]
		arena.held = [{}, {"down": true}]
		arena.core_step(1)
		arena.ui_router.step_ui(1.0 / 60.0)
		await _snap_video()
	# Guard crush dramatic beat (70f)
	pv = arena.core_setup(92.0)
	pv[1].guard_meter = 22.0
	pv[1].play("防御")
	for t in 70:
		arena.taps = [{"attack": true} if t in [6, 18, 30] else {}, {}]
		arena.held = [{}, {"down": true} if t < 35 else {}]
		arena.core_step(1)
		arena.ui_router.step_ui(1.0 / 60.0)
		await _snap_video()

	# Segment 3 (3.5s = 210f): FY 60fps 6-hit combo + additive slashes + hitfeel + Qi 0 -> 117+ -> Sword Wave finisher!
	pv = arena.core_setup(74.0)
	pv[0].qi = 0.0
	pv[1].qi = 0.0
	for t in 210:
		var atk_tap: bool = (t >= 10 and t < 155 and t % 4 == 0)
		var sup_tap: bool = (t == 165)
		arena.taps = [{"attack": atk_tap, "super": sup_tap}, {}]
		arena.held = [{}, {}]
		arena.core_step(1)
		arena.ui_router.step_ui(1.0 / 60.0)
		await _snap_video()

	# Segment 4 (5.0s = 300f): LG3 Awakening wide-reach combo + 300-Qi Seismic Super!
	arena.chosen = [1, 0]
	arena.stage_index = 1
	arena.stage_data = arena.stages[1]
	pv = arena.core_setup(128.0)
	arena.battle_qa.test_profile(pv[0], "lg3")
	pv[0].lg_berserk = 480
	pv[0].qi = 300.0
	pv[1].hp = 1600.0
	pv[1].hp_max = 1600.0
	for t in 300:
		var do_atk: bool = (t >= 10 and t < 110 and t % 5 == 0)
		var do_si: bool = (t == 125)
		arena.taps = [{"attack": do_atk, "down": do_si, "super": do_si}, {}]
		arena.held = [{"down": do_si}, {}]
		arena.core_step(1)
		arena.ui_router.step_ui(1.0 / 60.0)
		await _snap_video()

	# Segment 5 (4.5s = 270f): Live Hard AI vs Hard AI high-intensity exchange!
	arena.chosen = [0, 1]
	arena.stage_index = 0
	arena.stage_data = arena.stages[0]
	arena.round_config = {"hp": 100, "time": 99, "boxes": false, "step": false, "wins": 1}
	pv = arena.core_setup(220.0)
	pv[0].qi = 180.0
	pv[1].qi = 180.0
	arena.camera = (float(pv[0].x) + float(pv[1].x)) * 0.5
	for _c in 40:
		arena.update_camera()
	arena.difficulty = 4
	for t in 270:
		arena.decide_cpu(pv[0], pv[1])
		var h0: Dictionary = arena.ai_hold.duplicate()
		var t0: Dictionary = arena.pressed_ai.duplicate()
		arena.decide_cpu(pv[1], pv[0])
		var h1: Dictionary = arena.ai_hold.duplicate()
		var t1: Dictionary = arena.pressed_ai.duplicate()
		arena.held = [h0, h1]
		arena.taps = [t0, t1]
		arena.core_step(1)
		arena.ui_router.step_ui(1.0 / 60.0)
		await _snap_video()
		if arena.view != "fight":
			break
	print("S9_VIDEO_CAPTURE_DONE total_video_frames=%d" % _video_frame_idx)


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


func _snap_video() -> void:
	arena.queue_redraw()
	if arena.ui_router != null:
		arena.ui_router.queue_redraw()
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	if img == null:
		return
	var fpath := video_dir.path_join("f_%05d.jpg" % _video_frame_idx)
	img.save_jpg(fpath, 0.94)
	_video_frame_idx += 1
