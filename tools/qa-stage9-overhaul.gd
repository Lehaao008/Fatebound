extends SceneTree
## 《宿命决战 · 王庭之役》Stage 9 七大痛点专项反敷衍自动化硬门禁
## 用法：
##   单分支自测（W5 强制全过，跨分支未合包模块输出实测基线与 pending 状态）：
##     godot --headless --path . --script tools/qa-stage9-overhaul.gd
##   合包全量硬门禁（任一模块未达标直接 FAIL，全绿输出 STAGE9_OVERHAUL_PASS）：
##     godot --headless --path . --script tools/qa-stage9-overhaul.gd -- --strict-all

const MAIN := preload("res://main.tscn")
const CombatSfxSynth := preload("res://scripts/battle/combat_sfx_synth.gd")
const HitFeedback := preload("res://scripts/battle/hit_feedback.gd")
const UI_TOKENS_PATH := "res://scripts/ui/ui_theme_tokens.gd"
const PIXEL_FONT_PATH := "res://assets/fonts/fusion-pixel-12px-proportional-zh_hans.ttf"
const CALLIGRAPHY_FONT_PATH := "res://assets/fonts/MaShanZheng-Regular.ttf"
const FONT_TEST_TEXT := "宿命决战·王庭之役【杀招】万我大手印气盖山河龙门镇岳三气归来剑浪三叠方源龙公破防格挡能量连击胜利训练设置音效分辨率"

var arena
var strict_all := false
var failures: Array[String] = []
var pending_modules: Array[String] = []
var modules_ready := {"W1": false, "W2": false, "W3": false, "W4": false, "W5": true}


func _initialize() -> void:
	call_deferred("run")


func expect(ok: bool, message: String, module_tag: String = "W5") -> void:
	if ok:
		return
	if strict_all or bool(modules_ready.get(module_tag, true)):
		failures.append("[%s] %s" % [module_tag, message])
	else:
		print("STAGE9_MODULE_PENDING [%s] %s" % [module_tag, message])


func press(taps_p1: Dictionary, held_p1: Dictionary = {}, taps_p2: Dictionary = {}, held_p2: Dictionary = {}) -> void:
	arena.taps = [taps_p1, taps_p2]
	arena.held = [held_p1, held_p2]
	arena.core_step(1)


func run() -> void:
	var args := OS.get_cmdline_user_args()
	strict_all = ("--strict-all" in args) or ("--merged" in args)

	arena = MAIN.instantiate()
	root.add_child(arena)
	arena.set_physics_process(false)
	arena.mode = 1
	arena.diagnostic_mode = true
	arena.stage_motion = false

	detect_merged_modules()
	print("STAGE9_MODULES strict_all=%s ready=%s" % [str(strict_all), str(modules_ready)])

	# 1. W5 打击感核心引擎（始终强制硬门禁）
	check_w5_hitfeel_pipeline()
	check_w5_camera_rig_impact()
	check_w5_battle_shaders()
	check_w5_audio_synth()
	check_w5_theater_font()

	# 2. 跨分支 Stage 9 痛点全量验收（已合包或 --strict-all 强制断言，未合包输出实测基线）
	check_p1_ui_fonts()
	check_p2_s_guard_and_crush()
	check_p3_lg_transform_reach_and_damage()
	check_p4_qi_economy()
	await check_p5_live_arena_hitfeel()

	for player in arena.impact_audio.voices + arena.impact_audio.speech + [arena.impact_audio.bgm_player]:
		player.stop()
	arena.queue_free()
	await process_frame

	for msg in failures:
		push_error(msg)

	if not failures.is_empty():
		print("STAGE9_OVERHAUL_FAIL failures=%d" % failures.size())
		quit(1)
		return

	if strict_all or pending_modules.is_empty():
		print("STAGE9_OVERHAUL_PASS")
	else:
		print("STAGE9_W5_STANDALONE_PASS pending_modules=%s" % ",".join(pending_modules))
	quit(0)


func detect_merged_modules() -> void:
	# W1: 开源像素/书法字体接入
	var w1 := FileAccess.file_exists(PIXEL_FONT_PATH) and FileAccess.file_exists(CALLIGRAPHY_FONT_PATH)
	if not w1 and ResourceLoader.exists(UI_TOKENS_PATH):
		var s = ResourceLoader.load(UI_TOKENS_PATH)
		if s is Script:
			for m in (s as Script).get_script_method_list():
				if str(m.get("name", "")) == "get_title_font":
					w1 = true
					break
	modules_ready["W1"] = w1

	# W2: 战斗核心（guard_meter_max / 投射物阻截 / 变身射程倍率 / arena 打击感接线）
	var pair: Array = arena.core_setup(300)
	var f0 = pair[0]
	var w2: bool = ("guard_meter_max" in f0)
	modules_ready["W2"] = w2

	# W3: 数值平衡表（guard_config + qi_economy 升级 + lg3 变身倍率）
	var w3 := false
	var v5_cfg = arena.read_data("res://data/v5-combat.json")
	var patch_cfg = arena.read_data("res://data/config/frame-balance-patch.json")
	var lg_manifest = arena.read_data("res://data/fighters/lg/manifest.json")
	if v5_cfg is Dictionary and patch_cfg is Dictionary and lg_manifest is Dictionary:
		var has_guard_cfg: bool = (v5_cfg as Dictionary).has("guard_config") or ((patch_cfg as Dictionary).get("combat_constants", {}) is Dictionary and ((patch_cfg as Dictionary)["combat_constants"] as Dictionary).has("guard_config"))
		var has_reach_scale := false
		var raw_forms = (lg_manifest as Dictionary).get("forms", [])
		var form_list: Array = raw_forms.values() if raw_forms is Dictionary else (raw_forms if raw_forms is Array else [])
		for form in form_list:
			if form is Dictionary:
				var tr = (form as Dictionary).get("transform_rule", (form as Dictionary).get("transform", null))
				if tr is Dictionary and (tr as Dictionary).has("normal_reach_scale"):
					has_reach_scale = true
					break
		w3 = has_guard_cfg and has_reach_scale
	modules_ready["W3"] = w3

	# W4: 30Hz 投射物与普攻刀光解封（检查 vfx_renderer.gd 是否含 Stage 9 特征）
	var w4 := false
	if FileAccess.file_exists("res://scripts/battle/vfx_renderer.gd"):
		var src := FileAccess.get_file_as_string("res://scripts/battle/vfx_renderer.gd")
		w4 = src.contains("on_projectile_blocked") or src.contains("draw_guard_shield")
	modules_ready["W4"] = w4

	pending_modules.clear()
	for tag in ["W1", "W2", "W3", "W4"]:
		if not bool(modules_ready[tag]):
			pending_modules.append(tag)


# ───────────────────────────── W5 核心硬门禁（永远严格） ─────────────────────────────

func check_w5_hitfeel_pipeline() -> void:
	var fb: Dictionary = arena.stage3b.feedback
	var contact_seg0 := {
		"slot": "超必杀",
		"move_id": "lg3.si",
		"hit_index": 0,
		"combo_peak": true,
		"knockback": [12.0, 0.0],
		"face": 1,
	}
	var contact_seg8 := {
		"slot": "超必杀",
		"move_id": "lg3.si",
		"hit_index": 8,
		"combo_peak": true,
		"knockback": [28.0, -14.0],
		"face": 1,
	}
	var r0: Dictionary = arena.plugins.hit_response([18, 12, 8, 0.34, 6], false, false, contact_seg0, fb)
	var r8: Dictionary = arena.plugins.hit_response([18, 12, 8, 0.34, 6], false, false, contact_seg8, fb)

	var required_keys := [
		"freeze_ticks", "defender_freeze_ticks", "attacker_freeze_ticks",
		"shake", "shake_y", "shake_mode", "impulse_ticks", "shake_ticks", "seismic",
		"hit_shake_axis", "flash_uniforms", "sfx_tier",
		"camera_kick_x", "camera_kick_y", "camera_kick_ticks",
	]
	for k in required_keys:
		expect(r8.has(k), "battle_plugins.hit_response missing advanced field: %s" % k, "W5")

	expect(str(r8.get("shake_mode", "")) == HitFeedback.SHAKE_MODE_SEISMIC and bool(r8.get("seismic", false)),
		"lg3.si final segment must trigger seismic shake_mode, got %s" % str(r8.get("shake_mode", "")), "W5")
	expect(float(r8.get("shake_y", 0.0)) >= float(r8.get("shake", 0.0)) and float(r8.get("shake_y", 0.0)) >= 8.0,
		"seismic shake_y must dominate horizontal shake (got shake=%.2f shake_y=%.2f)" % [float(r8.get("shake", 0.0)), float(r8.get("shake_y", 0.0))], "W5")
	expect(int(r8.get("impulse_ticks", 0)) >= 2 and int(r8.get("shake_ticks", 0)) >= 12,
		"seismic impulse_ticks/shake_ticks invalid: %d / %d" % [int(r8.get("impulse_ticks", 0)), int(r8.get("shake_ticks", 0))], "W5")
	expect(int(r8.get("attacker_freeze_ticks", 99)) < int(r8.get("defender_freeze_ticks", 0)),
		"asymmetric hitstop broken: atk=%d def=%d" % [int(r8.get("attacker_freeze_ticks", 0)), int(r8.get("defender_freeze_ticks", 0))], "W5")
	expect(float(r8.get("shake", 0.0)) > float(r0.get("shake", 0.0)) and int(r8.get("freeze_ticks", 0)) > int(r0.get("freeze_ticks", 0)),
		"multihit progression broken: seg0=(f=%d,s=%.1f) seg8=(f=%d,s=%.1f)" % [int(r0.get("freeze_ticks", 0)), float(r0.get("shake", 0.0)), int(r8.get("freeze_ticks", 0)), float(r8.get("shake", 0.0))], "W5")
	expect(absf(float(r8.get("camera_kick_x", 0.0))) >= 2.0 and float(r8.get("camera_kick_y", 0.0)) < 0.0,
		"seismic camera kick missing: kick=(%.1f, %.1f)" % [float(r8.get("camera_kick_x", 0.0)), float(r8.get("camera_kick_y", 0.0))], "W5")
	expect(r8.get("hit_shake_axis", Vector2.ZERO) is Vector2 and (r8["hit_shake_axis"] as Vector2).x > 0.5,
		"directional hit_shake_axis not derived from knockback: %s" % str(r8.get("hit_shake_axis", null)), "W5")

	var fu8 = r8.get("flash_uniforms", {})
	expect(fu8 is Dictionary and float(fu8.get("peak", 0.0)) >= 0.9 and int(fu8.get("hold_ticks", 0)) >= 2,
		"heavy/super flash_uniforms missing or weak: %s" % str(fu8), "W5")

	# Guard response check
	var rg: Dictionary = arena.plugins.hit_response([5, 4, 3, 0.14, 2], true, false, {"slot": "砍4", "knockback": [-14.0, 0.0]}, fb)
	var fug = rg.get("flash_uniforms", {})
	var guard_col: Color = fug.get("color", Color.BLACK) if fug is Dictionary else Color.BLACK
	expect(fug is Dictionary and float(fug.get("peak", 0.0)) > 0.0 and guard_col.b > guard_col.r,
		"guard flash_uniforms must be ice-blue non-zero: %s" % str(fug), "W5")
	expect(str(rg.get("sfx_tier", "")) == "guard", "guard response sfx_tier must be 'guard', got %s" % str(rg.get("sfx_tier", "")), "W5")
	print("STAGE9_W5_HIT_PLUGINS_PASS seg0_shake=%.1f seg8_seismic=(%.1f,%.1f) kick=(%.1f,%.1f)" % [
		float(r0.get("shake", 0.0)), float(r8.get("shake", 0.0)), float(r8.get("shake_y", 0.0)),
		float(r8.get("camera_kick_x", 0.0)), float(r8.get("camera_kick_y", 0.0))
	])


func check_w5_camera_rig_impact() -> void:
	arena.core_setup(300)
	var rig = arena.camera_rig
	expect(rig.has_method("trigger_impact"), "camera_rig missing trigger_impact(response)", "W5")

	# 1. alternate_2f 2-frame hard alternating shake + kick
	rig.reset_state()
	arena.shake = 0.0
	rig.trigger_impact({
		"shake": 6.0, "shake_y": 2.0, "shake_mode": "alternate_2f", "shake_ticks": 8,
		"camera_kick_x": 5.0, "camera_kick_y": 0.0, "camera_kick_ticks": 4,
	})
	var samples_alt: Array[Vector2] = []
	for _t in 14:
		samples_alt.append(rig.get_impact_offset())
		rig.decay_impact()
	expect(samples_alt[0].length() >= 5.0 and is_equal_approx(samples_alt[0].x, roundf(samples_alt[0].x)),
		"alternate_2f first frame must be crisp integer pixel impact: %s" % str(samples_alt[0]), "W5")
	var saw_pos := false
	var saw_neg := false
	for s in samples_alt:
		if s.x > 0.5: saw_pos = true
		if s.x < -0.5: saw_neg = true
	expect(saw_pos and saw_neg, "alternate_2f shake must reverse sign cleanly: %s" % str(samples_alt), "W5")
	for _t in 20:
		rig.decay_impact()
	expect(rig.get_impact_offset() == Vector2.ZERO, "camera_rig impact offset did not settle to zero: %s" % str(rig.get_impact_offset()), "W5")

	# 2. seismic slam mode
	rig.reset_state()
	arena.shake = 0.0
	rig.trigger_impact({
		"shake": 7.0, "shake_y": 10.0, "shake_mode": "seismic", "seismic": true,
		"impulse_ticks": 3, "shake_ticks": 16,
		"camera_kick_x": 4.0, "camera_kick_y": -6.0, "camera_kick_ticks": 5,
	})
	var slam_t0: Vector2 = rig.get_impact_offset()
	rig.decay_impact()
	var slam_t1: Vector2 = rig.get_impact_offset()
	expect(slam_t0.y <= -6.0 and slam_t1.y <= -6.0,
		"seismic impulse frames must slam downward (camera y < 0): t0=%s t1=%s" % [str(slam_t0), str(slam_t1)], "W5")
	for _t in 40:
		rig.decay_impact()
	expect(rig.get_impact_offset() == Vector2.ZERO, "seismic impact did not settle to zero", "W5")

	# 3. Verify sep900 / sep1202 screen edge containment remains rock-solid
	var pair: Array = arena.core_setup(300)
	var a = pair[0]
	var b = pair[1]
	a.x = 1200.0
	b.x = a.x + 900.0
	for _i in 180:
		arena.update_camera()
	var lx: float = rig.scr(a.x, a.y).x
	var rx: float = rig.scr(b.x, b.y).x
	expect(lx >= -1.0 and lx <= 801.0 and rx >= -1.0 and rx <= 801.0,
		"camera edge lock regressed at sep900: %.1f / %.1f" % [lx, rx], "W5")
	a.x = 400.0
	b.x = a.x + 1202.0
	for _i in 180:
		arena.update_camera()
	var mid: float = (float(a.x) + float(b.x)) * 0.5
	expect(absf(float(arena.camera) - mid) <= 2.0,
		"camera edge symmetry regressed at sep1202: cam=%.1f mid=%.1f" % [arena.camera, mid], "W5")
	print("STAGE9_W5_CAMERA_IMPACT_PASS alt0=%s slam0=%s sep900=(%.1f,%.1f)" % [str(samples_alt[0]), str(slam_t0), lx, rx])


func check_w5_battle_shaders() -> void:
	var bs = arena.battle_shaders
	expect(bs.fighter_shader != null and bs.glow_shader != null, "battle_shaders failed to load shaders", "W5")
	if bs.fighter_shader == null:
		return
	var uniform_names: Array[String] = []
	for u in bs.fighter_shader.get_shader_uniform_list():
		uniform_names.append(str(u.get("name", "")))
	for req in ["aura_strength", "flash_amount", "aura_color", "flash_color", "time_sec"]:
		expect(req in uniform_names, "bvn_fighter_aura.gdshader missing uniform '%s'" % req, "W5")

	var img := Image.create(16, 16, false, Image.FORMAT_RGBA8)
	img.fill(Color.WHITE)
	var tex := ImageTexture.create_from_image(img)
	bs.begin_frame()
	bs.fighter(tex, Vector2(400, 300), Vector2(64, 64), 1, Color("#D8A94B"), 0.85, 0.90, Color("#9FD8FF"), 2.5)
	var mat: ShaderMaterial = bs.get_fighter_material()
	expect(mat != null, "battle_shaders.fighter did not allocate ShaderMaterial", "W5")
	if mat != null:
		var u_aura := float(mat.get_shader_parameter("aura_strength"))
		var u_flash := float(mat.get_shader_parameter("flash_amount"))
		var u_acol: Color = mat.get_shader_parameter("aura_color")
		var u_fcol: Color = mat.get_shader_parameter("flash_color")
		var u_time := float(mat.get_shader_parameter("time_sec"))
		expect(is_equal_approx(u_aura, 0.85), "battle_shaders aura_strength mismatch: %.3f" % u_aura, "W5")
		expect(is_equal_approx(u_flash, 0.90), "battle_shaders flash_amount mismatch: %.3f" % u_flash, "W5")
		expect(u_acol.is_equal_approx(Color("#D8A94B")), "battle_shaders aura_color mismatch", "W5")
		expect(u_fcol.is_equal_approx(Color("#9FD8FF")), "battle_shaders flash_color mismatch", "W5")
		expect(is_equal_approx(u_time, 2.5), "battle_shaders time_sec mismatch: %.3f" % u_time, "W5")
	bs.begin_frame()
	print("STAGE9_W5_SHADERS_PASS uniforms=%s" % str(uniform_names))


func check_w5_audio_synth() -> void:
	var synth := CombatSfxSynth.new()
	var bank: Dictionary = synth.synthesize_bank(true)
	var vbank: Dictionary = synth.synthesize_variant_bank(3, true)

	for cue in ["light_hit", "mid_hit", "heavy_hit", "guard_clang", "guard_crush_shatter", "blade_swing"]:
		expect(bank.has(cue) and bank[cue] is AudioStreamWAV and (bank[cue] as AudioStreamWAV).data.size() > 4000,
			"synth_bank missing or empty cue: %s" % cue, "W5")

	var w_light: AudioStreamWAV = vbank["hit_light"][0]
	var w_mid: AudioStreamWAV = vbank["hit_mid"][0]
	var w_heavy: AudioStreamWAV = vbank["hit_heavy"][0]
	var w_swing: AudioStreamWAV = vbank["blade_swing"][0]
	var w_guard: AudioStreamWAV = vbank["guard"][0]
	var w_clash: AudioStreamWAV = vbank["clash_clang"][0]

	expect(w_light.data != w_swing.data, "hit_light still aliased to blade_swing!", "W5")
	expect(w_mid.data != w_heavy.data, "hit_mid must have dedicated waveform distinct from heavy_hit", "W5")
	expect(w_guard.data != w_clash.data, "guard must have dedicated guard_clang waveform distinct from clash_clang", "W5")

	var low_light := _pcm_low_rms(w_light)
	var low_mid := _pcm_low_rms(w_mid)
	var low_heavy := _pcm_low_rms(w_heavy)
	var low_guard := _pcm_low_rms(w_guard)
	expect(low_light > 0.05, "light_hit lacks low-end chest punch (low_rms=%.4f)" % low_light, "W5")
	expect(low_mid > 0.08, "mid_hit lacks low-end impact weight (low_rms=%.4f)" % low_mid, "W5")
	expect(low_heavy > 0.10 and low_heavy >= low_light, "heavy_hit lacks seismic bass weight (low_rms=%.4f)" % low_heavy, "W5")
	expect(low_guard > 0.04, "guard_clang lacks braced low-end thump (low_rms=%.4f)" % low_guard, "W5")

	var accents: Dictionary = arena.impact_audio.PUNCH_ACCENT_LAYERS
	for cue in ["hit_light", "hit_mid", "hit_heavy", "guard", "guard_crush"]:
		expect(accents.has(cue), "combat_audio.PUNCH_ACCENT_LAYERS missing '%s'" % cue, "W5")

	print("STAGE9_W5_AUDIO_PASS low_rms light=%.3f mid=%.3f heavy=%.3f guard=%.3f" % [low_light, low_mid, low_heavy, low_guard])


func _pcm_low_rms(wav: AudioStreamWAV) -> float:
	var raw: PackedByteArray = wav.data
	var n := raw.size() / 2
	if n <= 0:
		return 0.0
	# 1-pole lowpass (~220Hz @ 48kHz) to measure real low-frequency punch energy
	var alpha := 0.028
	var lp := 0.0
	var acc := 0.0
	for i in n:
		var lo := raw[i * 2]
		var hi := raw[i * 2 + 1]
		var s := lo | (hi << 8)
		if s >= 32768:
			s -= 65536
		var f := float(s) / 32768.0
		lp += alpha * (f - lp)
		acc += lp * lp
	return sqrt(acc / float(n))


func check_w5_theater_font() -> void:
	var f: Font = arena.theater._canvas_font(arena)
	expect(f != null, "combat_theater._canvas_font returned null", "W5")
	if bool(modules_ready["W1"]):
		expect(f is FontFile, "combat_theater must resolve FontFile from UIThemeTokens when W1 is present", "W1")
	print("STAGE9_W5_THEATER_FONT_PASS class=%s" % (f.get_class() if f != null else "null"))


# ───────────────────────────── 痛点 1：开源字体零缺字（W1） ─────────────────────────────

func check_p1_ui_fonts() -> void:
	var body_font = arena.font
	var title_font = arena.titlefont
	expect(body_font is FontFile and not (body_font is SystemFont),
		"arena.font must be FontFile (got %s)" % (body_font.get_class() if body_font != null else "null"), "W1")
	expect(title_font is FontFile and not (title_font is SystemFont),
		"arena.titlefont must be FontFile (got %s)" % (title_font.get_class() if title_font != null else "null"), "W1")

	var missing_body := _missing_glyphs(body_font, FONT_TEST_TEXT)
	var missing_title := _missing_glyphs(title_font, FONT_TEST_TEXT)
	expect(missing_body.is_empty(), "body font missing glyphs: %s" % missing_body, "W1")
	expect(missing_title.is_empty(), "title font missing glyphs (including fallbacks): %s" % missing_title, "W1")
	print("STAGE9_P1_FONTS body=%s title=%s missing_body=%d missing_title=%d" % [
		body_font.get_class() if body_font != null else "null",
		title_font.get_class() if title_font != null else "null",
		missing_body.length(), missing_title.length()
	])


func _missing_glyphs(font: Font, text: String) -> String:
	if font == null:
		return text
	var missing := ""
	for i in text.length():
		var code := text.unicode_at(i)
		if not _font_supports_char(font, code):
			missing += text.substr(i, 1)
	return missing


func _font_supports_char(font: Font, code: int) -> bool:
	if font.has_char(code):
		return true
	if "fallbacks" in font:
		for fb in font.get("fallbacks"):
			if fb is Font and (fb as Font).has_char(code):
				return true
	return false


# ───────────────────────────── 痛点 2：S 格挡完防剑浪三叠 + 42t 破防回满盾（W2+W3） ─────────────────────────────

func check_p2_s_guard_and_crush() -> void:
	var tag := "W2" if not bool(modules_ready["W2"]) else "W3"
	arena.chosen = [0, 1]
	var pair: Array = arena.core_setup(340)
	var a = pair[0]
	var b = pair[1]
	a.qi = 300.0
	var hp_before: float = float(b.hp)
	var guard_max: float = float(b.get("guard_meter_max")) if "guard_meter_max" in b else 100.0
	var guard_before: float = float(b.guard_meter)

	# 1P 放「剑浪三叠」（必杀 fy.i），2P 全程死按 S（down）格挡
	press({"super": true}, {}, {"down": true}, {"down": true})
	var seen_waves := {}
	var penetrated_waves := 0
	var guard_drops := 0
	var guard_drain_events := 0
	var prev_guard := guard_before
	var saw_guard_color := false
	for _t in 200:
		press({}, {}, {}, {"down": true})
		var active_sword_waves := 0
		for shot in arena.shots:
			if str(shot.get("kind", "")) == "sword_wave":
				active_sword_waves += 1
				var sid := str(shot.get("serial", shot.get("wave_index", active_sword_waves)))
				seen_waves[sid] = true
				# 投射物穿过 2P 身体背后即为穿透 Bug
				if float(shot.get("x", 0.0)) > float(b.x) + 32.0 and float(shot.get("v", 0.0)) > 0.0:
					penetrated_waves += 1
		if active_sword_waves > 0 and b.action == "站立":
			guard_drops += 1
		if float(b.guard_meter) < prev_guard - 0.01:
			guard_drain_events += 1
			prev_guard = float(b.guard_meter)
		if b.hit_color == Color("#92c7ff"):
			saw_guard_color = true
		if _t > 90 and arena.shots.is_empty() and a.action == "站立":
			break

	var hp_lost: float = hp_before - float(b.hp)
	var guard_drained: float = guard_before - float(b.guard_meter)
	expect(seen_waves.size() >= 3, "Sword Wave did not spawn 3 waves (saw %d)" % seen_waves.size(), tag)
	expect(penetrated_waves == 0, "Sword Wave penetrated guarding defender (%d ticks behind defender)" % penetrated_waves, tag)
	expect(is_zero_approx(hp_lost), "Guarding Sword Wave must deal 0 HP chip (lost %.2f)" % hp_lost, tag)
	expect(guard_drained > 10.0 and float(b.guard_meter) > 0.0,
		"Sword Wave guard drain unreasonable: drained=%.1f remaining=%.1f/%.1f" % [guard_drained, float(b.guard_meter), guard_max], tag)
	expect(guard_drops == 0, "Defender dropped out of guard between Sword Wave hits (%d ticks)" % guard_drops, tag)
	expect(saw_guard_color or guard_drain_events >= 1, "No guard feedback observed during Sword Wave", tag)

	# 额外核验：格挡 300气超必杀 (slot="超必杀") 在未破防时也严格 0 削血（零掉血铁律）
	pair = arena.core_setup(120)
	a = pair[0]
	b = pair[1]
	var hp_super_before: float = float(b.hp)
	b.play("防御")
	b.invul = 0
	b.take_hit(a, {"power": 180, "hitType": 3, "slot": "超必杀"})
	var hp_super_lost: float = hp_super_before - float(b.hp)
	expect(is_zero_approx(hp_super_lost) and b.guard_meter > 0.0,
		"Guarding 300-qi Super while guard_meter > 0 must deal 0 HP chip (lost %.2f, guard=%.1f)" % [hp_super_lost, float(b.guard_meter)], tag)

	# 连续过量受压触发 42t 破防 + 恢复后回满盾
	pair = arena.core_setup(120)
	a = pair[0]
	b = pair[1]
	guard_max = float(b.get("guard_meter_max")) if "guard_meter_max" in b else 100.0
	var crushed := false
	var crush_stun := 0
	for _i in 30:
		b.play("防御")
		b.invul = 0
		b.take_hit(a, {"power": 60, "hitType": 2, "slot": "招1"})
		if b.guard_meter <= 0.0:
			crushed = true
			crush_stun = int(b.stun)
			break
	expect(crushed and crush_stun == 42 and b.clean_hit,
		"Guard crush failed: crushed=%s stun=%d clean=%s" % [str(crushed), crush_stun, str(b.clean_hit)], tag)

	# 推进 42t 硬直结束 + 恢复观察
	for _t in 260:
		press({}, {}, {}, {})
		if float(b.guard_meter) >= guard_max - 0.1 and int(b.stun) == 0:
			break
	expect(float(b.guard_meter) >= guard_max - 0.1,
		"Guard meter did not recover to full after Guard Crush: %.1f/%.1f" % [float(b.guard_meter), guard_max], tag)

	print("STAGE9_P2_GUARD waves=%d penetrated=%d hp_lost=%.2f drained=%.1f/%.1f crush_stun=%d recovered=%.1f" % [
		seen_waves.size(), penetrated_waves, hp_lost, guard_drained, guard_max, crush_stun, float(b.guard_meter)
	])


# ───────────────────────────── 痛点 6：龙公 lg -> lg2 -> lg3 普攻射程与六连伤害阶梯递增（W2+W3） ─────────────────────────────

func check_p3_lg_transform_reach_and_damage() -> void:
	var tag := "W2" if not bool(modules_ready["W2"]) else "W3"
	var reaches := {}
	var damages := {}
	for profile in ["lg", "lg2", "lg3"]:
		# 实测 砍1 最大命中距离
		var max_dist := 0.0
		for d in range(56, 222, 2):
			arena.chosen = [1, 0]
			var pair: Array = arena.core_setup(float(d))
			var a = pair[0]
			var b = pair[1]
			arena.battle_qa.test_profile(a, profile)
			press({"attack": true})
			var frames := maxi(12, int(a.move.get("frames", 18)))
			var hit := false
			for _t in frames:
				press({})
				if b.hp < b.hp_max:
					hit = true
					break
			if hit:
				max_dist = float(d)
		reaches[profile] = max_dist

		# 实测 6 连普攻总伤
		arena.chosen = [1, 0]
		var pair2: Array = arena.core_setup(70)
		var a2 = pair2[0]
		var b2 = pair2[1]
		arena.battle_qa.test_profile(a2, profile)
		for _t in 260:
			press({"attack": true})
			if a2.normal_hits == 63:
				break
		damages[profile] = float(b2.hp_max) - float(b2.hp)

	expect(float(reaches["lg"]) < float(reaches["lg2"]) and float(reaches["lg2"]) < float(reaches["lg3"]),
		"lg->lg2->lg3 max normal reach not strictly increasing: %s" % str(reaches), tag)
	expect(float(damages["lg"]) < float(damages["lg2"]) and float(damages["lg2"]) < float(damages["lg3"]),
		"lg->lg2->lg3 6-hit total damage not strictly increasing: %s" % str(damages), tag)
	print("STAGE9_P3_LG_SCALING reach=%s damage=%s" % [str(reaches), str(damages)])


# ───────────────────────────── 痛点 7：能量经济（6 连 32..95 & 打防双方均回气）（W2+W3） ─────────────────────────────

func check_p4_qi_economy() -> void:
	var tag := "W2" if not bool(modules_ready["W2"]) else "W3"
	arena.chosen = [0, 1]
	var pair: Array = arena.core_setup(72)
	var a = pair[0]
	var b = pair[1]
	a.qi = 0.0
	b.qi = 0.0
	for _t in 260:
		press({"attack": true})
		if a.normal_hits == 63:
			break
	var qi_6hit: float = float(a.qi)
	expect(a.normal_hits == 63 and qi_6hit >= 32.0 and qi_6hit <= 95.0, "6-hit clean chain Qi gain %.1f outside 32..95" % qi_6hit, tag)

	# 攻击被格挡时：攻击方与防御方双方均回气
	pair = arena.core_setup(74)
	a = pair[0]
	b = pair[1]
	a.qi = 0.0
	b.qi = 0.0
	press({"attack": true}, {}, {"down": true}, {"down": true})
	for _t in 24:
		press({}, {}, {}, {"down": true})
	var atk_block_qi: float = float(a.qi)
	var def_block_qi: float = float(b.qi)
	expect(atk_block_qi > 0.0 and def_block_qi > 0.0,
		"Blocked hit must grant Qi to BOTH sides: atk=%.2f def=%.2f" % [atk_block_qi, def_block_qi], tag)
	print("STAGE9_P4_QI_ECONOMY 6hit_qi=%.1f block_atk_qi=%.2f block_def_qi=%.2f" % [qi_6hit, atk_block_qi, def_block_qi])


# ───────────────────────────── 痛点 5 合包实机接线核验（W2+W5） ─────────────────────────────

func check_p5_live_arena_hitfeel() -> void:
	arena.chosen = [0, 1]
	var pair: Array = arena.core_setup(76)
	var a = pair[0]
	var b = pair[1]
	arena.camera_rig.reset_state()
	arena.shake = 0.0
	a.act("砍6")
	var peak_cam_ofs := 0.0
	var peak_flash := 0.0
	var drew_hit_frame := false
	for _t in 36:
		press({})
		var ofs_len: float = arena.camera_rig.get_impact_offset().length()
		if ofs_len > peak_cam_ofs:
			peak_cam_ofs = ofs_len
		if b.tint_frames > 0 and not drew_hit_frame:
			drew_hit_frame = true
			arena.queue_redraw()
			await process_frame
			for idx in arena.battle_shaders.fighter_count:
				var mat: ShaderMaterial = arena.battle_shaders.get_fighter_material(idx)
				if mat != null:
					peak_flash = maxf(peak_flash, float(mat.get_shader_parameter("flash_amount")))
	expect(peak_cam_ofs > 0.0, "Live arena hit produced zero camera_rig impact offset", "W2")
	expect(peak_flash > 0.0, "Live arena hit produced zero battle_shaders flash_amount (arena.gd:2716-2717 zero-out still present?)", "W2")
	print("STAGE9_P5_LIVE_HITFEEL peak_cam_ofs=%.2f peak_shader_flash=%.2f" % [peak_cam_ofs, peak_flash])
