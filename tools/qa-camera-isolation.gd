extends SceneTree
## 三组极端镜头参数 + UI/音量/平滑HUD 扰动下重放 Stage 8 标准对局 G1~G12，
## 逐 tick 比对定点 Canonical 链式 SHA-256（与 tools/qa-golden-match.gd 同源）。
## 用法：godot --headless --path . --script tools/qa-camera-isolation.gd -- [golden 目录] [--approved-ids G2,G5]

const MAIN := preload("res://main.tscn")
const Golden := preload("res://tools/qa-golden-match.gd")
const IDS := Golden.IDS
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
	var folder: String = "res://tools/golden"
	var approved_ids: Dictionary = {}
	var idx: int = 0
	if idx < args.size() and not args[idx].begins_with("--"):
		folder = args[idx]
		idx += 1
	while idx < args.size():
		if args[idx] == "--approved-ids" and idx + 1 < args.size():
			idx += 1
			for part: String in args[idx].split(",", false):
				var trimmed: String = part.strip_edges()
				if not trimmed.is_empty():
					approved_ids[trimmed] = true
		else:
			printerr("Unknown argument: ", args[idx])
			quit(2)
			return
		idx += 1

	var started_ms: int = Time.get_ticks_msec()
	var arena: Node = MAIN.instantiate()
	root.add_child(arena)
	arena.set_physics_process(false)

	var cases: Dictionary = {}
	var expected_per_group: int = 0
	for id: String in IDS:
		var data: Dictionary = Golden.read_case(folder.path_join(id + ".json"), id)
		if data.is_empty():
			arena.free()
			quit(2)
			return
		cases[id] = data
		expected_per_group += int(data.ticks)

	# For approved drifted fixtures (Track B), record a default-camera reference sequence
	# so extreme camera parameters are still proven 0-divergence from default camera.
	var default_refs: Dictionary = {}
	if not approved_ids.is_empty():
		for id: String in IDS:
			if approved_ids.has(id):
				var ref_res: Dictionary = run_case(arena, cases[id], [], -1)
				if int(ref_res["mismatch"]) >= 0:
					printerr("default-ref %s ERROR" % id)
					arena.free()
					quit(2)
					return
				default_refs[id] = ref_res["hashes"]

	var total: int = 0
	var failed: int = 0
	var expected_total: int = expected_per_group * GROUPS.size()

	for group_index: int in GROUPS.size():
		var group: Dictionary = GROUPS[group_index]
		apply_group(arena.camera_rig, group)
		var group_ticks: int = 0
		var group_failed: bool = false
		for id: String in IDS:
			var data: Dictionary = cases[id]
			var target_hashes: Array = default_refs[id] if default_refs.has(id) else data.hashes
			var result: Dictionary = run_case(arena, data, target_hashes, group_index)
			group_ticks += int(result["ticks"])
			if int(result["mismatch"]) >= 0:
				group_failed = true
				printerr("%s %s MISMATCH tick=%d expected_sha256=%s actual_sha256=%s" % [
					group["name"], id, int(result["mismatch"]), result["expected"], result["actual"]
				])
				break
		total += group_ticks
		print("CAMERA_ISOLATION group=%s ticks=%d %s" % [group["name"], group_ticks, "FAIL" if group_failed else "MATCH"])
		if group_failed:
			failed += 1

	var elapsed_ms: int = Time.get_ticks_msec() - started_ms
	arena.free()
	print("CAMERA_ISOLATION total_ticks=%d expected_ticks=%d groups=%d fixtures=%d failed=%d elapsed_ms=%d" % [
		total, expected_total, GROUPS.size(), IDS.size(), failed, elapsed_ms
	])
	var ok: bool = failed == 0 and total == expected_total
	print("CAMERA_ISOLATION_PASS" if ok else "CAMERA_ISOLATION_FAIL")
	quit(0 if ok else 1)


func apply_group(rig: RefCounted, group: Dictionary) -> void:
	for key: String in group:
		if key == "name":
			continue
		rig.set(key, group[key])


func perturb_presentation(arena: Node, group_index: int, tick: int) -> void:
	if group_index < 0:
		return
	# Perturb pure UI / audio / HUD smoothing / camera visual fields to prove strict decoupling.
	arena.mix = [10 + group_index * 35, 25 + (tick % 50), 90 - group_index * 20]
	arena.selected = (group_index + tick) % 5
	arena.shake = 3.5 * float(group_index + 1)
	arena.flash = (group_index + 1) % 3
	arena.flash_alpha = 0.25 * float(group_index)
	arena.hp_trails = [123.45 + float(group_index), 678.90 - float(group_index)]
	arena.camera_rig.theater_zoom_boost = 1.0 + 0.04 * float(group_index + 1)


func run_case(arena: Node, data: Dictionary, expected_hashes: Array, group_index: int) -> Dictionary:
	var ctx: Dictionary = Golden.setup_arena_for_case(arena, data)
	if ctx.has("error"):
		printerr(ctx["error"])
		return {"ticks": 0, "mismatch": 1, "expected": "", "actual": "", "hashes": []}
	var controllers: Array = ctx["controllers"]
	var rngs: Array = ctx["rngs"]
	var hard_ai: bool = bool(ctx["hard_ai"])

	var total_ticks: int = int(data.ticks)
	var pause_tick: int = int(data.get("pause_tick", 0))
	var pause_frames: int = int(data.get("pause_frames", 0))
	var input_index: int = 0
	var prev_hash: String = Golden.GENESIS_HASH
	var computed_hashes: Array = []

	perturb_presentation(arena, group_index, 0)

	for tick: int in range(1, total_ticks + 1):
		while input_index < data.inputs.size() and int(data.inputs[input_index][0]) == tick:
			var event: Array = data.inputs[input_index]
			arena.stage3b_capture_input(int(event[1]), event[2], event[3])
			input_index += 1

		if hard_ai and Golden.accepts_input(arena):
			for side: int in 2:
				var choice: Dictionary = arena.plugins.decide(arena.trace_tick + 1, rngs[side],
					int(data.difficulty), arena.fighters[side], arena.fighters[1 - side],
					arena.shots, arena.stage_data, side, controllers[side])
				if choice.is_empty():
					printerr(data.id, " tick ", tick, ": Hard AI returned no input for side ", side + 1)
					return {"ticks": tick, "mismatch": tick, "expected": expected_hashes[tick - 1] if not expected_hashes.is_empty() else "", "actual": "", "hashes": computed_hashes}
				arena.held[side] = choice.hold
				arena.taps[side] = choice.pressed

		if tick % 120 == 1:
			perturb_presentation(arena, group_index, tick)

		arena.core_step(1)

		var state: Dictionary = Golden.capture_canonical_state(arena)
		var canonical: String = Golden.canonical_encode(state)
		var cur_hash: String = Golden.chain_hash(prev_hash, canonical)
		prev_hash = cur_hash
		if expected_hashes.is_empty():
			computed_hashes.append(cur_hash)
		elif cur_hash != str(expected_hashes[tick - 1]):
			return {"ticks": tick, "mismatch": tick, "expected": str(expected_hashes[tick - 1]), "actual": cur_hash, "hashes": computed_hashes}

		if pause_tick > 0 and tick == pause_tick:
			arena.go("pause")
			perturb_presentation(arena, group_index, tick)
			arena.core_step(pause_frames)
			arena.resume_match()

	return {"ticks": total_ticks, "mismatch": -1, "expected": "", "actual": "", "hashes": computed_hashes}
