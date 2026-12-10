extends SceneTree
## Stage 8 W4a · 模块化设置/画面/混音/双设备改键/训练场设置 Headless 单元测试套件
## 运行方式：godot --headless --path . --script tools/qa-stage8-settings.gd

const SettingsStoreScript = preload("res://scripts/settings/settings_store.gd")
const DisplayControllerScript = preload("res://scripts/settings/display_controller.gd")
const AudioSettingsScript = preload("res://scripts/settings/audio_settings.gd")
const InputBindingsScript = preload("res://scripts/settings/input_bindings.gd")
const TrainingSettingsScript = preload("res://scripts/settings/training_settings.gd")


class MockCombatAudio extends RefCounted:
	var last_mix: Array = []

	func set_mix(percentages: Array) -> void:
		last_mix = percentages.duplicate()

var failures: int = 0
var passed: int = 0
var _tmp_dir: String = ""


func _initialize() -> void:
	call_deferred("run")


func expect(condition: bool, label: String) -> void:
	if condition:
		passed += 1
		return
	failures += 1
	push_error("FAIL: " + label)
	print("[FAIL] ", label)


func _make_tmp_dir() -> String:
	var dir_path := "user://_qa_stage8_settings_tmp_%d/" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir_path))
	return dir_path


func _cleanup_dir(dir_path: String) -> void:
	if dir_path.is_empty():
		return
	var abs_dir: String = ProjectSettings.globalize_path(dir_path)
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
	_tmp_dir = _make_tmp_dir()
	test_store_default_paths()
	test_store_legacy_retention_and_schema_v8()
	test_store_corrupt_backup_and_self_heal()
	test_store_type_and_range_clamping()
	test_display_controller()
	test_audio_settings()
	test_input_bindings()
	test_training_settings()
	test_end_to_end_subsystem_roundtrip()
	test_default_bindings_and_user_dir_unpolluted()
	_cleanup_dir(_tmp_dir)
	print("STAGE8_SETTINGS_QA passed=%d failures=%d" % [passed, failures])
	if failures == 0:
		print("STAGE8_SETTINGS_PASS")
	quit(1 if failures > 0 else 0)


func test_store_default_paths() -> void:
	var store := SettingsStoreScript.new()
	expect(store.settings_path() == "user://settings.cfg", "default settings path is user://settings.cfg")
	expect(store.keys_path() == "user://keys.cfg", "default keys path is user://keys.cfg")


func test_store_legacy_retention_and_schema_v8() -> void:
	var sub := _tmp_dir + "legacy/"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(sub))
	var store := SettingsStoreScript.new(sub)

	# 写入包含未知自定义段 [legacy] 与 [custom_mod] 的旧档（严格兼容 qa-stage4.gd）
	for fname in ["settings.cfg", "keys.cfg"]:
		var seed_cfg := ConfigFile.new()
		seed_cfg.set_value("legacy", "proof", "retained")
		seed_cfg.set_value("custom_mod", "flag", 42)
		expect(seed_cfg.save(sub + fname) == OK, "seed legacy fixture " + fname)

	# 增量保存 settings.cfg 与 keys.cfg
	var err_s: int = store.save_settings({
		"volume": {"master": 85, "bgm": 62, "sfx": 30, "voice": 0, "muted": false},
		"display": {"resolution_index": 2, "integer_scale": true, "vsync": false, "motion": false},
		"round": {"hp": 120, "time": 99, "wins": 2, "difficulty": 3},
	})
	var err_k: int = store.save_keys({
		"keys": {
			"0": [KEY_W, KEY_S, KEY_A, KEY_D, KEY_H, KEY_K, KEY_L, KEY_U, KEY_I, KEY_O],
			"1": [KEY_UP, KEY_DOWN, KEY_LEFT, KEY_RIGHT, KEY_KP_1, KEY_KP_2, KEY_KP_3, KEY_KP_4, KEY_KP_5, KEY_KP_6],
		},
		"display": {"motion": false},
	})
	expect(err_s == OK, "incremental save settings.cfg succeeds")
	expect(err_k == OK, "incremental save keys.cfg succeeds")

	# 再次增量写入另一个 section，确认第一次写的字段和 [legacy] 都完好保留
	expect(store.save_settings({"training": {"dummy_behavior": 5, "distance_tier": 3}}) == OK, "second incremental save succeeds")

	for fname in ["settings.cfg", "keys.cfg"]:
		var verify_cfg := ConfigFile.new()
		expect(verify_cfg.load(sub + fname) == OK, "reload " + fname + " ok")
		expect(verify_cfg.get_value("legacy", "proof", "") == "retained", fname + " retains [legacy] proof=retained")
		expect(int(verify_cfg.get_value("custom_mod", "flag", -1)) == 42, fname + " retains [custom_mod] flag=42")
		expect(int(verify_cfg.get_value("meta", "schema_version", 0)) == 8, fname + " schema_version is 8")

	var loaded: Dictionary = store.load_all()
	expect(int(loaded["volume"]["master"]) == 85, "loaded volume.master == 85")
	expect(int(loaded["volume"]["bgm"]) == 62, "loaded volume.bgm == 62")
	expect(int(loaded["volume"]["sfx"]) == 30, "loaded volume.sfx == 30")
	expect(int(loaded["volume"]["voice"]) == 0, "loaded volume.voice == 0")
	expect(int(loaded["training"]["dummy_behavior"]) == 5, "loaded training.dummy_behavior == 5")
	expect(int(loaded["keys"]["0"][4]) == KEY_H, "loaded 1P attack key == KEY_H")
	expect(bool(loaded["display"]["motion"]) == false, "loaded display.motion == false")

	# 验证旧版 keys.cfg [display] motion=false 向下迁移（当 settings.cfg 尚无 [display] 段时）
	var sub_mig := _tmp_dir + "legacy_mig/"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(sub_mig))
	var old_k := ConfigFile.new()
	old_k.set_value("display", "motion", false)
	old_k.set_value("legacy", "proof", "retained")
	expect(old_k.save(sub_mig + "keys.cfg") == OK, "seed legacy keys.cfg for motion migration")
	var mig_store := SettingsStoreScript.new(sub_mig)
	var mig_loaded: Dictionary = mig_store.load_all()
	expect(bool(mig_loaded["display"]["motion"]) == false, "legacy keys.cfg display.motion=false migrated")
	_cleanup_dir(sub_mig)

	_cleanup_dir(sub)


func test_store_corrupt_backup_and_self_heal() -> void:
	var sub := _tmp_dir + "corrupt/"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(sub))
	var store := SettingsStoreScript.new(sub)

	var garbage_settings := "[[[CORRUPT_SETTINGS_PAYLOAD\n===not=valid=cfg\nkey=\"unterminated"
	var garbage_keys := "[[[CORRUPT_KEYS_PAYLOAD\n[broken\n0=???"

	var f1 := FileAccess.open(store.settings_path(), FileAccess.WRITE)
	f1.store_string(garbage_settings)
	f1.close()
	var f2 := FileAccess.open(store.keys_path(), FileAccess.WRITE)
	f2.store_string(garbage_keys)
	f2.close()

	# 1) load_all() 触发坏档自愈：备份 .corrupt.bak + 重建干净配置
	var loaded: Dictionary = store.load_all()
	var recovered: Array = loaded.get("recovered", [])
	expect(recovered.size() == 2, "load_all recovered both corrupt files")
	expect(FileAccess.file_exists(store.settings_path() + ".corrupt.bak"), "settings.cfg.corrupt.bak created")
	expect(FileAccess.file_exists(store.keys_path() + ".corrupt.bak"), "keys.cfg.corrupt.bak created")
	expect(
		FileAccess.get_file_as_string(store.settings_path() + ".corrupt.bak") == garbage_settings,
		"settings.cfg.corrupt.bak preserves exact corrupt payload"
	)
	expect(
		FileAccess.get_file_as_string(store.keys_path() + ".corrupt.bak") == garbage_keys,
		"keys.cfg.corrupt.bak preserves exact corrupt payload"
	)

	var check_s := ConfigFile.new()
	expect(check_s.load(store.settings_path()) == OK, "rebuilt settings.cfg is valid ConfigFile")
	expect(int(check_s.get_value("meta", "schema_version", 0)) == 8, "rebuilt settings.cfg has schema v8")
	var check_k := ConfigFile.new()
	expect(check_k.load(store.keys_path()) == OK, "rebuilt keys.cfg is valid ConfigFile")

	# 2) 模拟保存前文件再次损坏（且 .corrupt.bak 已存在）——绝不死锁，必须覆写备份并成功写入新值
	var garbage_round2 := "[[[SECOND_CORRUPTION_EVENT\nfoo=\"unclosed"
	var f3 := FileAccess.open(store.settings_path(), FileAccess.WRITE)
	f3.store_string(garbage_round2)
	f3.close()

	var save_err: int = store.save_settings({"volume": {"master": 73, "bgm": 44}})
	expect(save_err == OK, "save_settings heals corrupt file instead of deadlocking")
	expect(store.pending_writes.is_empty(), "pending_writes cleared after self-heal save")
	expect(
		FileAccess.get_file_as_string(store.settings_path() + ".corrupt.bak") == garbage_round2,
		"second corruption replaces .corrupt.bak cleanly on Windows"
	)
	var after_heal: Dictionary = store.load_all()
	expect(int(after_heal["volume"]["master"]) == 73, "new value master=73 persisted after corrupt-save heal")
	expect(int(after_heal["volume"]["bgm"]) == 44, "new value bgm=44 persisted after corrupt-save heal")

	_cleanup_dir(sub)


func test_store_type_and_range_clamping() -> void:
	var sub := _tmp_dir + "clamp/"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(sub))
	var store := SettingsStoreScript.new(sub)

	var bad_s := ConfigFile.new()
	bad_s.set_value("volume", "master", 999)
	bad_s.set_value("volume", "bgm", -40)
	bad_s.set_value("volume", "sfx", "not_a_number")
	bad_s.set_value("volume", "voice", true) # bool 不应被当作 int 1
	bad_s.set_value("volume", "muted", "yes") # 非 bool 回退 false
	bad_s.set_value("display", "resolution_index", 88)
	bad_s.set_value("display", "window_mode", -9)
	bad_s.set_value("training", "dummy_behavior", 99)
	bad_s.set_value("training", "qi_start", 5000)
	bad_s.set_value("training", "air_jumps", 0)
	bad_s.set_value("round", "hp", 10)
	bad_s.set_value("round", "time", 999)
	expect(bad_s.save(store.settings_path()) == OK, "save dirty settings fixture")

	var bad_k := ConfigFile.new()
	bad_k.set_value("keys", "0", [KEY_W, KEY_S]) # 长度不足 10
	bad_k.set_value("keys", "1", [KEY_ESCAPE, KEY_DOWN, KEY_LEFT, KEY_RIGHT, KEY_KP_1, KEY_KP_2, KEY_KP_3, KEY_KP_4, KEY_KP_5, KEY_KP_6]) # 含保留键
	bad_k.set_value("joypad", "deadzone", 9.5)
	expect(bad_k.save(store.keys_path()) == OK, "save dirty keys fixture")

	var loaded: Dictionary = store.load_all()
	expect(int(loaded["volume"]["master"]) == 100, "volume.master clamped to 100")
	expect(int(loaded["volume"]["bgm"]) == 0, "volume.bgm clamped to 0")
	expect(int(loaded["volume"]["sfx"]) == 100, "volume.sfx invalid string falls back to 100")
	expect(int(loaded["volume"]["voice"]) == 100, "volume.voice bool rejected, falls back to 100")
	expect(bool(loaded["volume"]["muted"]) == false, "volume.muted non-bool falls back to false")
	expect(int(loaded["display"]["resolution_index"]) == 3, "resolution_index clamped to 3")
	expect(int(loaded["display"]["window_mode"]) == 0, "window_mode clamped to 0")
	expect(int(loaded["training"]["dummy_behavior"]) == 5, "dummy_behavior clamped to 5")
	expect(int(loaded["training"]["qi_start"]) == 300, "qi_start clamped to 300")
	expect(int(loaded["training"]["air_jumps"]) == 1, "air_jumps clamped to 1")
	expect(int(loaded["round"]["hp"]) == 100, "round.hp snaps to the minimum supported 100% tier")
	expect(int(loaded["round"]["time"]) == 180, "round.time clamped to 180")
	expect(loaded["keys"]["0"] == InputBindingsScript.DEFAULT_KEYBOARD_BINDINGS[0], "truncated 1P keys fall back to defaults")
	expect(loaded["keys"]["1"] == InputBindingsScript.DEFAULT_KEYBOARD_BINDINGS[1], "reserved key in 2P keys falls back to defaults")
	expect(is_equal_approx(float(loaded["joypad"]["deadzone"]), 0.90), "joypad.deadzone clamped to 0.90")

	_cleanup_dir(sub)


func test_display_controller() -> void:
	var dc := DisplayControllerScript.new()
	expect(dc.is_headless(), "DisplayController detects headless mode")
	expect(DisplayControllerScript.RESOLUTION_PRESETS.size() == 4, "4 resolution presets defined")
	expect(dc.get_resolution_size(0) == Vector2i(800, 600), "preset 0 is 800x600")
	expect(dc.get_resolution_size(1) == Vector2i(1280, 960), "preset 1 is 1280x960")
	expect(dc.get_resolution_size(2) == Vector2i(1600, 1200), "preset 2 is 1600x1200")
	expect(dc.get_resolution_size(3) == Vector2i(1920, 1080), "preset 3 is 1920x1080")
	expect(dc.resolution_index == 2 and not dc.integer_scale, "default uses fractional viewport expansion")

	# 边界裁剪
	dc.set_resolution_index(999)
	expect(dc.resolution_index == 3, "resolution_index clamped high to 3")
	dc.set_resolution_index(-5)
	expect(dc.resolution_index == 0, "resolution_index clamped low to 0")
	dc.set_window_mode(77)
	expect(dc.window_mode == DisplayControllerScript.WindowMode.EXCLUSIVE_FULLSCREEN, "window_mode clamped high")
	dc.set_window_mode(-2)
	expect(dc.window_mode == DisplayControllerScript.WindowMode.WINDOWED, "window_mode clamped low")

	# 2x 整数缩放 vs 分数缩放计算
	dc.set_integer_scale(true)
	expect(is_equal_approx(dc.compute_effective_scale(Vector2i(1600, 1200)), 2.0), "integer scale 1600x1200 == 2.0")
	expect(is_equal_approx(dc.compute_effective_scale(Vector2i(1280, 960)), 1.0), "integer scale 1280x960 == 1.0")
	expect(is_equal_approx(dc.compute_effective_scale(Vector2i(1920, 1080)), 1.0), "integer scale 1920x1080 == 1.0")
	expect(is_equal_approx(dc.compute_effective_scale(Vector2i(2400, 1800)), 3.0), "integer scale 2400x1800 == 3.0")
	dc.set_integer_scale(false)
	expect(is_equal_approx(dc.compute_effective_scale(Vector2i(1280, 960)), 1.6), "fractional scale 1280x960 == 1.6")
	expect(is_equal_approx(dc.compute_effective_scale(Vector2i(1920, 1080)), 1.8), "fractional scale 1920x1080 == 1.8")

	# Headless 安全跳过系统调用
	var snap: Dictionary = dc.apply(null)
	expect(bool(snap["headless"]) == true and bool(snap["applied_os"]) == false, "headless apply skips OS calls safely")
	expect(dc.headless_skipped_calls > 0, "headless_skipped_calls incremented")

	# Alt+Enter 全屏切换辅助接口（从干净默认状态验证）
	dc.reset_defaults()
	var plain_enter := InputEventKey.new()
	plain_enter.keycode = KEY_ENTER
	plain_enter.pressed = true
	expect(not dc.is_alt_enter_event(plain_enter), "plain Enter is not Alt+Enter")
	expect(not dc.handle_shortcut_event(plain_enter), "plain Enter not consumed")

	var alt_enter := InputEventKey.new()
	alt_enter.keycode = KEY_ENTER
	alt_enter.alt_pressed = true
	alt_enter.pressed = true
	expect(dc.is_alt_enter_event(alt_enter), "Alt+Enter detected")
	expect(dc.handle_shortcut_event(alt_enter), "Alt+Enter consumed")
	expect(dc.window_mode == DisplayControllerScript.WindowMode.BORDERLESS_FULLSCREEN, "Alt+Enter enters borderless fullscreen")
	expect(dc.handle_shortcut_event(alt_enter), "second Alt+Enter consumed")
	expect(dc.window_mode == DisplayControllerScript.WindowMode.WINDOWED, "second Alt+Enter returns to windowed")

	# 记住独占全屏模式
	dc.set_window_mode(DisplayControllerScript.WindowMode.EXCLUSIVE_FULLSCREEN)
	dc.toggle_fullscreen()
	expect(dc.window_mode == DisplayControllerScript.WindowMode.WINDOWED, "toggle from exclusive -> windowed")
	dc.toggle_fullscreen()
	expect(dc.window_mode == DisplayControllerScript.WindowMode.EXCLUSIVE_FULLSCREEN, "toggle restores exclusive fullscreen")

	# VSync / 整数缩放 / 场景动态序列化往返
	dc.set_integer_scale(false)
	dc.set_vsync(false)
	dc.set_stage_motion(false)
	var d_out: Dictionary = dc.to_dict()
	var dc2 := DisplayControllerScript.new()
	dc2.from_dict(d_out)
	expect(dc2.vsync == false and dc2.stage_motion == false and dc2.integer_scale == false, "display dict roundtrip ok")


func test_audio_settings() -> void:
	var audio := AudioSettingsScript.new()
	expect(audio.volumes == [100, 100, 100, 100] and not audio.muted, "audio defaults [100,100,100,100], unmuted")

	# 边界裁剪
	expect(audio.set_volume(AudioSettingsScript.Channel.MASTER, 250, false) == 100, "master clamped to 100")
	expect(audio.set_volume(AudioSettingsScript.Channel.BGM, -15, false) == 0, "bgm clamped to 0")
	expect(audio.set_volume(AudioSettingsScript.Channel.SFX, 101, false) == 100, "sfx clamped to 100")
	expect(audio.set_volume(AudioSettingsScript.Channel.VOICE, -1, false) == 0, "voice clamped to 0")

	# 向下兼容原 3 元素 mix 数组双向映射
	audio.from_legacy_mix([62, 30, 0])
	expect(audio.to_legacy_mix() == [62, 30, 0], "legacy mix roundtrip [62,30,0]")
	expect(audio.volumes == [100, 62, 30, 0], "4-track volumes synced from legacy mix")
	audio.set_volume(AudioSettingsScript.Channel.MASTER, 50, false)
	expect(audio.to_legacy_mix() == [62, 30, 0], "raw legacy mix preserved when master=50")
	expect(audio.to_effective_mix() == [31, 15, 0], "effective mix scaled by master=50 -> [31,15,0]")

	# 静音开关
	audio.set_muted(true)
	expect(audio.to_effective_mix() == [0, 0, 0], "muted effective mix is [0,0,0]")
	expect(is_equal_approx(audio.effective_db(AudioSettingsScript.Channel.SFX), -80.0), "muted effective_db is -80dB")
	audio.set_muted(false)
	expect(audio.to_effective_mix() == [31, 15, 0], "unmute restores previous mix levels")

	# 120ms 节流试听回调钩子（确定性虚拟时钟）
	var fake_clock := [1000]
	var preview_log: Array[Dictionary] = []
	audio.set_time_provider(func() -> int: return fake_clock[0])
	audio.set_preview_callback(func(ch_key: String, eff: int) -> void:
		preview_log.append({"key": ch_key, "eff": eff})
	, 120)

	audio.set_volume(AudioSettingsScript.Channel.MASTER, 100, false)
	audio.set_volume(AudioSettingsScript.Channel.SFX, 80, true)
	expect(preview_log.size() == 1 and preview_log[0]["key"] == "sfx" and preview_log[0]["eff"] == 80, "t=1000ms first SFX preview fires")

	fake_clock[0] = 1050
	audio.set_volume(AudioSettingsScript.Channel.SFX, 75, true)
	expect(preview_log.size() == 1, "t=1050ms (+50ms) SFX preview throttled")

	fake_clock[0] = 1119
	audio.set_volume(AudioSettingsScript.Channel.SFX, 70, true)
	expect(preview_log.size() == 1, "t=1119ms (+119ms) SFX preview still throttled")

	fake_clock[0] = 1120
	audio.set_volume(AudioSettingsScript.Channel.SFX, 65, true)
	expect(preview_log.size() == 2 and preview_log[1]["eff"] == 65, "t=1120ms (+120ms) SFX preview fires again")

	fake_clock[0] = 1130
	audio.set_volume(AudioSettingsScript.Channel.BGM, 50, true)
	expect(preview_log.size() == 3 and preview_log[2]["key"] == "bgm", "t=1130ms different channel BGM fires immediately")

	fake_clock[0] = 1500
	audio.set_muted(true)
	expect(not audio.request_preview(AudioSettingsScript.Channel.SFX), "muted suppresses preview")
	audio.set_muted(false)

	# 真实 MockCombatAudio 联动校验（Master 走总线，三轨传原值，静音传 [0,0,0]，避免双重衰减）
	var mock_audio := MockCombatAudio.new()
	audio.set_volume(AudioSettingsScript.Channel.MASTER, 80, false)
	audio.from_legacy_mix([60, 40, 20])
	audio.apply_to_combat_audio(mock_audio)
	expect(mock_audio.last_mix == [60, 40, 20], "apply_to_combat_audio passes raw [60,40,20] while Master bus scales")
	audio.set_muted(true)
	audio.apply_to_combat_audio(mock_audio)
	expect(mock_audio.last_mix == [0, 0, 0], "apply_to_combat_audio passes [0,0,0] when muted")
	audio.set_muted(false)
	audio.apply_to_audio_server()
	expect(audio.to_effective_mix() == [48, 32, 16], "effective 3-track mix is [48,32,16]")


func test_input_bindings() -> void:
	var ib := InputBindingsScript.new()
	expect(ib.keyboard_bindings[0].size() == 10 and ib.keyboard_bindings[1].size() == 10, "1P/2P have 10 keyboard slots")
	expect(ib.joypad_bindings[0].size() == 10 and ib.joypad_bindings[1].size() == 10, "1P/2P have 10 joypad slots")
	expect(is_equal_approx(ib.axis_deadzone, 0.35), "default axis deadzone is 0.35")

	# 保留系统/训练热键拦截
	for reserved in [KEY_ESCAPE, KEY_F1, KEY_F2, KEY_F7, KEY_F11, KEY_F12, KEY_PERIOD, KEY_6, KEY_KP_7, KEY_NONE]:
		var res: Dictionary = ib.bind_key(0, 4, reserved)
		expect(not bool(res["ok"]) and str(res["status"]) == "reserved", "reserved key blocked: " + str(reserved))

	# 交互式改键按 Esc 取消
	ib.begin_rebind(0, 4)
	expect(ib.is_rebinding(), "begin_rebind enters listening state")
	var esc_ev := InputEventKey.new()
	esc_ev.keycode = KEY_ESCAPE
	esc_ev.pressed = true
	var esc_res: Dictionary = ib.handle_rebind_event(esc_ev)
	expect(str(esc_res["status"]) == "cancelled" and not ib.is_rebinding(), "Esc cancels active rebinding")

	# 跨玩家键盘冲突检测告警
	var conflict_res: Dictionary = ib.bind_key(0, 4, ib.keyboard_bindings[1][4])
	expect(not bool(conflict_res["ok"]) and str(conflict_res["status"]) == "conflict", "cross-player keyboard conflict rejected")
	expect(str(conflict_res["message"]).contains("冲突"), "conflict message contains 冲突")

	# 正常改键 + 同玩家键位互换
	var r1: Dictionary = ib.bind_key(0, 4, KEY_H)
	expect(bool(r1["ok"]) and str(r1["status"]) == "bound" and ib.keyboard_bindings[0][4] == KEY_H, "1P attack bound to H")
	var r2: Dictionary = ib.bind_key(0, 4, KEY_K) # KEY_K 原为 1P jump (slot 5)
	expect(bool(r2["ok"]) and str(r2["status"]) == "swapped" and int(r2["swapped_slot"]) == 5, "same-player keyboard swap detected")
	expect(ib.keyboard_bindings[0][4] == KEY_K and ib.keyboard_bindings[0][5] == KEY_H, "same-player slots 4 and 5 swapped cleanly")

	# 2P 改键
	var r3: Dictionary = ib.bind_key(1, 7, KEY_P)
	expect(bool(r3["ok"]) and ib.keyboard_bindings[1][7] == KEY_P, "2P skill bound to P")

	# 一键恢复默认 + 多步 Undo 撤销栈验证
	var r_def: Dictionary = ib.restore_defaults()
	expect(bool(r_def["ok"]) and ib.keyboard_bindings == InputBindingsScript.DEFAULT_KEYBOARD_BINDINGS, "restore_defaults resets all")
	expect(ib.get_undo_depth() == 4, "undo stack depth is 4")

	var u1: Dictionary = ib.undo()
	expect(bool(u1["ok"]) and ib.keyboard_bindings[1][7] == KEY_P and ib.keyboard_bindings[0][4] == KEY_K, "undo #1 reverses restore_defaults")
	var u2: Dictionary = ib.undo()
	expect(bool(u2["ok"]) and ib.keyboard_bindings[1][7] == KEY_KP_4 and ib.keyboard_bindings[0][4] == KEY_K, "undo #2 reverses 2P bind")
	var u3: Dictionary = ib.undo()
	expect(bool(u3["ok"]) and ib.keyboard_bindings[0][4] == KEY_H and ib.keyboard_bindings[0][5] == KEY_K, "undo #3 reverses same-player swap")
	var u4: Dictionary = ib.undo()
	expect(bool(u4["ok"]) and ib.keyboard_bindings[0][4] == KEY_J, "undo #4 returns to original defaults")
	var u5: Dictionary = ib.undo()
	expect(not bool(u5["ok"]) and str(u5["status"]) == "empty", "undo #5 reports empty stack")

	# 手柄按键绑定：不同设备允许相同按钮，同设备跨玩家冲突拦截
	var pad_diff_dev: Dictionary = ib.bind_joypad(1, 4, {"type": "button", "button": JOY_BUTTON_X, "device": 1})
	expect(bool(pad_diff_dev["ok"]), "2P device 1 allowed to share JOY_BUTTON_X with 1P device 0")

	var pad_same_dev_conflict: Dictionary = ib.bind_joypad(1, 4, {"type": "button", "button": JOY_BUTTON_X, "device": 0})
	expect(
		not bool(pad_same_dev_conflict["ok"]) and str(pad_same_dev_conflict["status"]) == "conflict",
		"2P device 0 conflicts with 1P device 0 on JOY_BUTTON_X"
	)

	# 手柄同玩家同设备交换
	var pad_swap: Dictionary = ib.bind_joypad(0, 4, {"type": "button", "button": JOY_BUTTON_A, "device": 0})
	expect(bool(pad_swap["ok"]) and str(pad_swap["status"]) == "swapped" and int(pad_swap["swapped_slot"]) == 5, "1P joypad same-device swap ok")

	# 手柄摇杆轴 0.35 死区捕获与游戏输入边沿触发
	ib.begin_rebind(0, 2, "joypad")
	var weak_axis := InputEventJoypadMotion.new()
	weak_axis.device = 0
	weak_axis.axis = JOY_AXIS_LEFT_X
	weak_axis.axis_value = -0.34
	var weak_res: Dictionary = ib.handle_rebind_event(weak_axis)
	expect(str(weak_res["status"]) == "ignored" and str(weak_res["reason"]) == "below_deadzone", "axis -0.34 ignored below 0.35 deadzone")
	expect(ib.is_rebinding(), "still listening after sub-deadzone axis noise")

	var strong_axis := InputEventJoypadMotion.new()
	strong_axis.device = 0
	strong_axis.axis = JOY_AXIS_LEFT_X
	strong_axis.axis_value = -0.60
	var strong_res: Dictionary = ib.handle_rebind_event(strong_axis)
	expect(bool(strong_res["ok"]) and not ib.is_rebinding(), "axis -0.60 accepted and completes rebind")

	# 运行时 evaluate_event：死区过滤 + 边沿触发（防止推摇杆每帧重复 tap）
	var held: Array = [{}, {}]
	var taps: Array = [{}, {}]
	var m_noise := InputEventJoypadMotion.new()
	m_noise.device = 0
	m_noise.axis = JOY_AXIS_LEFT_X
	m_noise.axis_value = -0.20
	ib.evaluate_event(m_noise, held, taps)
	expect(not bool(held[0].get("left", false)) and not bool(taps[0].get("left", false)), "eval axis -0.20 stays inactive")

	var m_press := InputEventJoypadMotion.new()
	m_press.device = 0
	m_press.axis = JOY_AXIS_LEFT_X
	m_press.axis_value = -0.35
	ib.evaluate_event(m_press, held, taps)
	expect(bool(held[0].get("left", false)) and bool(taps[0].get("left", false)), "eval axis -0.35 triggers held & tap")

	taps = [{}, {}]
	var m_hold := InputEventJoypadMotion.new()
	m_hold.device = 0
	m_hold.axis = JOY_AXIS_LEFT_X
	m_hold.axis_value = -0.90
	ib.evaluate_event(m_hold, held, taps)
	expect(bool(held[0].get("left", false)) and not bool(taps[0].get("left", false)), "eval continued axis -0.90 holds without re-tap")

	var m_release := InputEventJoypadMotion.new()
	m_release.device = 0
	m_release.axis = JOY_AXIS_LEFT_X
	m_release.axis_value = -0.10
	ib.evaluate_event(m_release, held, taps)
	expect(not bool(held[0].get("left", false)), "eval axis -0.10 releases held")

	# 键盘/手柄按键方向组合键 tap 传播（兼容 arena.gd down+attack / down+skill / down+super）
	held = [{}, {}]
	taps = [{}, {}]
	var k_down := InputEventKey.new()
	k_down.keycode = KEY_S
	k_down.pressed = true
	ib.evaluate_event(k_down, held, taps)
	taps = [{}, {}]
	var k_skill := InputEventKey.new()
	k_skill.keycode = KEY_U
	k_skill.pressed = true
	ib.evaluate_event(k_skill, held, taps)
	expect(bool(taps[0].get("skill", false)) and bool(taps[0].get("down", false)), "holding down + pressing skill propagates down tap")

	var btn_ev := InputEventJoypadButton.new()
	btn_ev.device = 0
	btn_ev.button_index = JOY_BUTTON_A
	btn_ev.pressed = true
	taps = [{}, {}]
	ib.evaluate_event(btn_ev, held, taps)
	expect(bool(held[0].get("attack", false)) and bool(taps[0].get("attack", false)) and bool(taps[0].get("down", false)), "joypad button propagates held direction tap")

	# 可读键帽短名
	expect(InputBindingsScript.format_key_short(KEY_J) == "J", "short name KEY_J == J")
	expect(InputBindingsScript.format_key_short(KEY_SPACE) == "Space", "short name KEY_SPACE == Space")
	expect(InputBindingsScript.format_key_short(KEY_UP) == "↑", "short name KEY_UP == ↑")
	expect(InputBindingsScript.format_key_short(KEY_KP_4) == "Num4", "short name KEY_KP_4 == Num4")
	expect(InputBindingsScript.format_joypad_short({"type": "button", "button": JOY_BUTTON_A, "device": 0}) == "Pad A", "short name JOY_BUTTON_A == Pad A")
	expect(InputBindingsScript.format_joypad_short({"type": "button", "button": JOY_BUTTON_LEFT_SHOULDER, "device": 0}) == "Pad LB", "short name LB == Pad LB")
	expect(InputBindingsScript.format_joypad_short({"type": "button", "button": JOY_BUTTON_DPAD_UP, "device": 0}) == "D-Pad ↑", "short name D-Pad ↑")
	expect(InputBindingsScript.format_joypad_short({"type": "axis", "axis": JOY_AXIS_LEFT_X, "direction": -1, "device": 0}) == "L-Stick ←", "short name L-Stick ←")
	expect(InputBindingsScript.format_joypad_short({"type": "axis", "axis": JOY_AXIS_TRIGGER_RIGHT, "direction": 1, "device": 0}) == "Pad RT", "short name Pad RT")


func test_training_settings() -> void:
	var ts := TrainingSettingsScript.new()
	expect(ts.hp_regen_mode == TrainingSettingsScript.HpRegenMode.INSTANT_BVN and ts.unkillable, "training defaults to BVN instant regen & unkillable")
	expect(ts.qi_mode == TrainingSettingsScript.QiMode.AUTO_MAX and ts.qi_start == 300, "training defaults to BVN auto-max qi 300")

	# 5+1 档木桩行为
	expect(TrainingSettingsScript.DUMMY_BASE_COUNT == 5 and TrainingSettingsScript.DUMMY_TOTAL_COUNT == 6, "5+1 dummy behavior counts")
	var seen_labels: Array[String] = []
	for i in 6:
		ts.set_dummy_behavior(i)
		seen_labels.append(ts.get_dummy_label())
	expect(seen_labels == ["静止", "防御", "低波", "反击", "自动防御", "实战AI"], "5+1 dummy labels exact match")
	expect(ts.is_extended_dummy_mode(), "dummy mode 5 is extended (+1) mode")
	expect(ts.cycle_dummy_behavior(true) == 0, "cycle_dummy_behavior(true) wraps 5 -> 0")
	ts.set_dummy_behavior(4)
	expect(ts.cycle_dummy_behavior(false) == 0, "cycle_dummy_behavior(false) wraps base 5 modes 4 -> 0")

	# 回血与回气步进模型
	var step_bvn: Dictionary = ts.compute_resource_step(0.0, 1000.0, 100.0, 300.0, false, 0)
	expect(is_equal_approx(float(step_bvn["hp"]), 46.0), "BVN unkillable floor 1.0 + 45.0 regen == 46.0")
	expect(is_equal_approx(float(step_bvn["qi"]), 130.0), "BVN auto-max qi +30/tick")
	var step_combo: Dictionary = ts.compute_resource_step(0.0, 1000.0, 100.0, 300.0, true, 0)
	expect(is_equal_approx(float(step_combo["hp"]), 1.0), "during combo unkillable keeps hp >= 1 without regenerating")

	ts.set_hp_regen_mode(TrainingSettingsScript.HpRegenMode.GRADUAL)
	ts.set_qi_mode(TrainingSettingsScript.QiMode.LOCKED_LEVEL)
	ts.set_qi_start(200)
	var step_wait: Dictionary = ts.compute_resource_step(500.0, 1000.0, 50.0, 300.0, false, 10)
	expect(is_equal_approx(float(step_wait["hp"]), 500.0), "gradual regen waits until idle delay")
	expect(is_equal_approx(float(step_wait["qi"]), 200.0), "locked qi restores to configured 200")
	var step_gradual: Dictionary = ts.compute_resource_step(500.0, 1000.0, 50.0, 300.0, false, 30)
	expect(is_equal_approx(float(step_gradual["hp"]), 510.0), "gradual regen adds +10 after idle delay")

	# 判定框开关 & 帧差显示模型
	expect(ts.toggle_hitboxes() == true, "toggle_hitboxes enables hitboxes")
	var plus_fa: Dictionary = ts.record_contact_frame_advantage(10, 14, false, "砍1")
	expect(int(plus_fa["advantage"]) == 4 and str(plus_fa["badge"]) == "+4F" and str(plus_fa["category"]) == "plus", "frame advantage +4F plus")
	var even_fa: Dictionary = ts.record_contact_frame_advantage(12, 12, true, "砍2")
	expect(int(even_fa["advantage"]) == 0 and str(even_fa["badge"]) == "0F" and str(even_fa["category"]) == "even", "frame advantage 0F even")
	var minus_fa: Dictionary = ts.record_contact_frame_advantage(18, 13, true, "必杀")
	expect(int(minus_fa["advantage"]) == -5 and str(minus_fa["badge"]) == "-5F" and str(minus_fa["category"]) == "minus", "frame advantage -5F minus")

	# 四档距离重摆模型（92 / 160 / 320 / 650）
	var expected_dists := [92.0, 160.0, 320.0, 650.0]
	for tier in 4:
		ts.set_distance_tier(tier)
		expect(is_equal_approx(ts.get_distance(), expected_dists[tier]), "distance tier %d == %.0f" % [tier, expected_dists[tier]])

	ts.set_distance_tier(TrainingSettingsScript.DistanceTier.FULL) # 650
	var repo_center: Dictionary = ts.compute_reposition(0.0, 2000.0, 700.0, "center")
	expect(is_equal_approx(float(repo_center["distance"]), 650.0), "center reposition keeps exact 650px")
	expect(is_equal_approx(float(repo_center["camera_x"]), 1000.0), "center reposition camera at midpoint 1000")

	var repo_right: Dictionary = ts.compute_reposition(0.0, 1200.0, 900.0, "right_corner")
	expect(float(repo_right["p2_x"]) <= 1200.0 - TrainingSettingsScript.STAGE_WALL_MARGIN + 0.01, "right_corner clamps p2 inside wall margin")
	expect(is_equal_approx(float(repo_right["distance"]), 650.0), "right_corner maintains 650px separation")

	var repo_narrow: Dictionary = ts.compute_reposition(0.0, 400.0, 100.0, "spawn")
	expect(float(repo_narrow["p1_x"]) >= 64.0 and float(repo_narrow["p2_x"]) <= 336.0, "narrow stage clamps both fighters safely")


func test_end_to_end_subsystem_roundtrip() -> void:
	var sub := _tmp_dir + "roundtrip/"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(sub))
	var store := SettingsStoreScript.new(sub)

	var dc := DisplayControllerScript.new()
	dc.set_resolution_index(1, null, false)
	dc.set_window_mode(DisplayControllerScript.WindowMode.BORDERLESS_FULLSCREEN, null, false)
	dc.set_integer_scale(false, null, false)
	dc.set_vsync(false, null, false)
	dc.set_stage_motion(false)

	var audio := AudioSettingsScript.new()
	audio.set_volume(AudioSettingsScript.Channel.MASTER, 88, false)
	audio.set_volume(AudioSettingsScript.Channel.BGM, 64, false)
	audio.set_volume(AudioSettingsScript.Channel.SFX, 72, false)
	audio.set_volume(AudioSettingsScript.Channel.VOICE, 55, false)
	audio.set_muted(true)

	var ib := InputBindingsScript.new()
	ib.set_axis_deadzone(0.42)
	ib.bind_key(0, 4, KEY_H)
	ib.bind_joypad(0, 4, {"type": "button", "button": JOY_BUTTON_Y, "device": 0})

	var ts := TrainingSettingsScript.new()
	ts.set_hp_regen_mode(TrainingSettingsScript.HpRegenMode.GRADUAL)
	ts.set_qi_mode(TrainingSettingsScript.QiMode.LOCKED_LEVEL)
	ts.set_qi_start(100)
	ts.set_dummy_behavior(TrainingSettingsScript.DummyBehavior.CPU_SPAR)
	ts.set_show_hitboxes(true)
	ts.set_show_frame_advantage(false)
	ts.set_distance_tier(TrainingSettingsScript.DistanceTier.FAR)

	var save_res: Dictionary = store.save_from_subsystems(dc, audio, ib, ts, {"hp": 500, "time": 60, "wins": 3, "difficulty": 4})
	expect(bool(save_res["ok"]), "save_from_subsystems succeeds")

	var dc2 := DisplayControllerScript.new()
	var audio2 := AudioSettingsScript.new()
	var ib2 := InputBindingsScript.new()
	var ts2 := TrainingSettingsScript.new()
	var loaded: Dictionary = store.load_into_subsystems(dc2, audio2, ib2, ts2)

	expect(dc2.resolution_index == 1 and dc2.window_mode == DisplayControllerScript.WindowMode.BORDERLESS_FULLSCREEN, "roundtrip display preset/mode")
	expect(not dc2.integer_scale and not dc2.vsync and not dc2.stage_motion, "roundtrip display flags")
	expect(audio2.volumes == [88, 64, 72, 55] and audio2.muted == true, "roundtrip 4-track audio + mute")
	expect(ib2.keyboard_bindings[0][4] == KEY_H and is_equal_approx(ib2.axis_deadzone, 0.42), "roundtrip keyboard + deadzone")
	expect(int(ib2.joypad_bindings[0][4]["button"]) == JOY_BUTTON_Y, "roundtrip joypad binding")
	expect(ts2.hp_regen_mode == TrainingSettingsScript.HpRegenMode.GRADUAL and ts2.qi_start == 100, "roundtrip training hp/qi")
	expect(ts2.dummy_behavior == TrainingSettingsScript.DummyBehavior.CPU_SPAR and ts2.show_hitboxes and not ts2.show_frame_advantage, "roundtrip training dummy/boxes/fa")
	expect(ts2.distance_tier == TrainingSettingsScript.DistanceTier.FAR, "roundtrip training distance tier")
	expect(int(loaded["round"]["hp"]) == 500 and int(loaded["round"]["wins"]) == 3, "roundtrip round config")

	_cleanup_dir(sub)


func test_default_bindings_and_user_dir_unpolluted() -> void:
	# 硬门禁 ①：运行时校验 1P 默认键位严格为 W/S/A/D + J/K/L/U/I/O，普攻键严格等于 KEY_J (74)
	var expected_p1: Array = [KEY_W, KEY_S, KEY_A, KEY_D, KEY_J, KEY_K, KEY_L, KEY_U, KEY_I, KEY_O]
	expect(InputBindingsScript.SLOT_LABELS[4] == "普攻", "slot 4 label must be 普攻")
	expect(InputBindingsScript.DEFAULT_KEYBOARD_BINDINGS[0] == expected_p1, "1P DEFAULT_KEYBOARD_BINDINGS must be W/S/A/D/J/K/L/U/I/O")
	expect(int(InputBindingsScript.DEFAULT_KEYBOARD_BINDINGS[0][4]) == KEY_J and KEY_J == 74, "1P default attack key must be KEY_J (74)")

	var fresh_ib := InputBindingsScript.new()
	expect(int(fresh_ib.keyboard_bindings[0][4]) == KEY_J, "fresh InputBindings 1P attack == KEY_J (74)")
	expect(InputBindingsScript.format_key_short(int(fresh_ib.keyboard_bindings[0][4])) == "J", "1P attack short label == J")

	var fresh_audio := AudioSettingsScript.new()
	expect(fresh_audio.volumes == [100, 100, 100, 100] and not fresh_audio.muted, "fresh AudioSettings volumes == [100,100,100,100]")

	# 硬门禁 ②：校验真实 user://keys.cfg 与 user://settings.cfg 未被 qa-stage4 测试指纹污染
	var real_keys_cfg := ConfigFile.new()
	var has_real_keys := real_keys_cfg.load("user://keys.cfg") == OK
	var real_settings_cfg := ConfigFile.new()
	var has_real_settings := real_settings_cfg.load("user://settings.cfg") == OK

	if has_real_keys:
		expect(
			str(real_keys_cfg.get_value("legacy", "proof", "")) != "retained",
			"real user://keys.cfg must not contain qa-stage4 [legacy] proof=retained"
		)
	if has_real_settings:
		expect(
			str(real_settings_cfg.get_value("legacy", "proof", "")) != "retained",
			"real user://settings.cfg must not contain qa-stage4 [legacy] proof=retained"
		)
	if has_real_keys and has_real_settings:
		var p1_keys = real_keys_cfg.get_value("keys", "0", [])
		var p1_atk_is_h: bool = (p1_keys is Array and p1_keys.size() > 4 and int(p1_keys[4]) == KEY_H)
		var mix_is_qa_fixture: bool = (
			int(real_settings_cfg.get_value("volume", "bgm", -1)) == 62
			and int(real_settings_cfg.get_value("volume", "sfx", -1)) == 30
			and int(real_settings_cfg.get_value("volume", "voice", -1)) == 0
		)
		expect(not (p1_atk_is_h and mix_is_qa_fixture), "real user:// configs must not contain qa-stage4 fingerprint (KEY_H=72 + [62,30,0])")
