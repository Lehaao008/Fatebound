extends SceneTree
## 三组极端镜头参数下重放标准对局 G1~G6，逐 tick 比对 arena.replay_snapshot() 与 tools/golden 的哈希。
## 每组 4,800 tick（G1~G5 各 720 + G6 1,200），三组合计 14,400 tick；任一 tick 不一致即失败。
## 用法：godot --headless --path . --script tools/qa-camera-isolation.gd [golden 目录]

const MAIN := preload("res://main.tscn")
const IDS := ["G1", "G2", "G3", "G4", "G5", "G6"]
const GROUPS := [
	{"name": "near-hard-follow", "zoom_near": 1.6, "zoom_far": 1.5, "zoom_sep_start": 0.0, "zoom_sep_span": 1.0,
		"deadzone_screen": 0.0, "omega_x": 60.0, "omega_z": 40.0, "omega_y": 60.0,
		"theater_boost_max": 2.0, "theater_boost_damp": 1.0, "screen_edge_pad": 0.0},
	{"name": "far-soft-lag", "zoom_near": 0.30, "zoom_far": 0.22, "zoom_sep_start": 0.0, "zoom_sep_span": 1.0,
		"deadzone_screen": 400.0, "omega_x": 0.2, "omega_z": 0.1, "omega_y": 0.1,
		"theater_boost_max": 1.0, "theater_boost_damp": 0.0, "screen_edge_pad": 200.0},
	{"name": "frozen-deadzone", "zoom_near": 1.0, "zoom_far": 1.0, "zoom_sep_start": 0.0, "zoom_sep_span": 1.0,
		"deadzone_screen": 1000000.0, "omega_x": 0.0, "omega_z": 0.0, "omega_y": 0.0,
		"theater_boost_max": 1.0, "theater_boost_damp": 0.0, "screen_edge_pad": 0.0},
]


func _initialize() -> void:
	call_deferred("run")


func run() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var folder: String = args[0] if args.size() == 1 else "res://tools/golden"
	var arena: Node = MAIN.instantiate()
	root.add_child(arena)
	arena.set_physics_process(false)
	var total: int = 0
	var failed: int = 0
	for group: Dictionary in GROUPS:
		apply_group(arena.camera_rig, group)
		var group_ticks: int = 0
		var group_failed: bool = false
		for id: String in IDS:
			var data: Dictionary = read_case(folder.path_join(id + ".json"), id)
			if data.is_empty():
				arena.free()
				quit(2)
				return
			var result: Dictionary = run_case(arena, data)
			group_ticks += int(result["ticks"])
			if int(result["mismatch"]) >= 0:
				group_failed = true
				printerr("%s %s MISMATCH tick=%d expected_sha256=%s actual_sha256=%s" % [group["name"], id,
					int(result["mismatch"]), result["expected"], result["actual"]])
				break
		total += group_ticks
		print("CAMERA_ISOLATION group=%s ticks=%d %s" % [group["name"], group_ticks, "FAIL" if group_failed else "MATCH"])
		if group_failed:
			failed += 1
	arena.free()
	print("CAMERA_ISOLATION total_ticks=%d groups=%d failed=%d" % [total, GROUPS.size(), failed])
	print("CAMERA_ISOLATION_PASS" if failed == 0 and total == 14400 else "CAMERA_ISOLATION_FAIL")
	quit(0 if failed == 0 and total == 14400 else 1)


func apply_group(rig: RefCounted, group: Dictionary) -> void:
	for key: String in group:
		if key == "name":
			continue
		rig.set(key, group[key])


func run_case(arena: Node, data: Dictionary) -> Dictionary:
	var random_seed: int = int(data.seed)
	seed(random_seed)
	arena.source_rng.seed = random_seed
	arena.match_seed = random_seed
	arena.arcade_match = false
	arena.diagnostic_mode = true
	arena.stage_motion = false
	arena.mode = 1
	arena.training = false
	arena.bindings = arena.DEFAULT_BINDINGS.duplicate(true)
	arena.round_config = {"hp": data.hp_percent, "time": 99, "boxes": false, "step": false}
	arena.chosen = [int(data.heroes[0]), int(data.heroes[1])]
	arena.stage_index = int(data.stage)
	arena.stage_data = arena.stages[arena.stage_index]
	arena.trace_tick = 0
	arena.tick = 0
	arena.round_index = 1
	arena.round_wins = [0, 0]
	arena.match_winner = -1
	arena.taps = [{}, {}]
	arena.new_round()

	var controllers: Array[RefCounted] = []
	var rngs: Array[RandomNumberGenerator] = []
	var hard_ai: bool = data.driver == "hard_ai"
	for side: int in 2:
		arena.fighters[side].x = float(data.positions[side])
		arena.fighters[side].qi = float(data.qi[side])
		if hard_ai:
			if arena.plugins.ai == null:
				printerr("Hard AI controller unavailable")
				return {"ticks": 0, "mismatch": 1, "expected": "", "actual": ""}
			controllers.append(arena.plugins.ai.get_script().new())
			var rng := RandomNumberGenerator.new()
			rng.seed = random_seed + side
			rngs.append(rng)

	var hashes: Array = data.hashes
	var input_index: int = 0
	for tick: int in range(1, int(data.ticks) + 1):
		while input_index < data.inputs.size() and int(data.inputs[input_index][0]) == tick:
			var event: Array = data.inputs[input_index]
			arena.stage3b_capture_input(int(event[1]), event[2], event[3])
			input_index += 1
		if hard_ai and accepts_input(arena):
			for side: int in 2:
				var choice: Dictionary = arena.plugins.decide(arena.trace_tick + 1, rngs[side],
					int(data.difficulty), arena.fighters[side], arena.fighters[1 - side],
					arena.shots, arena.stage_data, side, controllers[side])
				if choice.is_empty():
					printerr(data.id, " tick ", tick, ": Hard AI returned no input for side ", side + 1)
					return {"ticks": tick, "mismatch": tick, "expected": hashes[tick - 1], "actual": ""}
				arena.held[side] = choice.hold
				arena.taps[side] = choice.pressed
		arena.core_step(1)
		var hash: String = var_to_str(arena.replay_snapshot()).sha256_text()
		if hash != hashes[tick - 1]:
			return {"ticks": tick, "mismatch": tick, "expected": hashes[tick - 1], "actual": hash}
	return {"ticks": int(data.ticks), "mismatch": -1, "expected": "", "actual": ""}


func accepts_input(arena: Node) -> bool:
	return arena.view == "fight" and arena.round_intro_ticks == 0 and arena.round_over_ticks == 0 \
		and not arena.theater.is_freezing() and arena.freeze_ticks == 0 \
		and (arena.slow_frames == 0 or (arena.slow_frames - 1) % 3 == 0)


func read_case(path: String, id: String) -> Dictionary:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		printerr("Cannot read ", path, ": ", error_string(FileAccess.get_open_error()))
		return {}
	var parser := JSON.new()
	var status: Error = parser.parse(file.get_as_text())
	var data: Variant = parser.data
	if status != OK or not data is Dictionary or data.get("format") != 1 or data.get("id") != id:
		printerr("Invalid golden file ", path, ": ", parser.get_error_message())
		return {}
	var ticks: int = int(data.get("ticks", 0))
	if ticks < 600 or ticks > 1200 or not data.get("inputs") is Array \
			or not data.get("hashes") is Array or data.hashes.size() != ticks:
		printerr("Invalid tick data in ", path)
		return {}
	return data
