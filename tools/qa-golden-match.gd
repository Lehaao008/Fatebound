extends SceneTree

const MAIN := preload("res://main.tscn")
const IDS := ["G1", "G2", "G3", "G4", "G5", "G6"]
const HARD := 4
const FIGHTER_FIELDS := [
	"hp", "x", "y", "qi", "stamina", "action", "frame", "damage_dealt",
	"max_combo", "parry_count", "river_water", "support",
]
const GLOBAL_FIELDS := ["round_wins", "match_winner", "trace_tick", "stage_index"]
const EVENT_FIELDS := ["sword_events", "stage3b_events", "profile_events", "projectile_serial", "shots"]


func _initialize() -> void:
	call_deferred("run")


func run() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if args.size() != 2 or args[0] not in ["record", "verify"]:
		printerr("Usage: --script tools/qa-golden-match.gd -- record|verify <dir>")
		quit(2)
		return
	var folder: String = args[1]
	var recording: bool = args[0] == "record"
	if recording and DirAccess.make_dir_recursive_absolute(folder) != OK:
		printerr("Cannot create ", folder)
		quit(2)
		return

	var arena: Node = MAIN.instantiate()
	root.add_child(arena)
	arena.set_physics_process(false)
	for id: String in IDS:
		var path: String = folder.path_join(id + ".json")
		var data: Dictionary = scenario(id) if recording else read_case(path, id)
		if data.is_empty():
			quit(2)
			return
		var status: int = run_case(arena, data, recording)
		if status != 0:
			quit(status)
			return
		if recording and not write_case(path, data):
			quit(2)
			return
	arena.free()
	quit(0)


func scenario(id: String) -> Dictionary:
	var data: Dictionary = {
		"format": 1, "id": id, "seed": 60500 + IDS.find(id) + 1, "stage": 0,
		"heroes": [0, 1], "positions": [1050, 2150], "qi": [0, 0],
		"hp_percent": 300, "ticks": 720, "inputs": [], "driver": "scripted",
	}
	var inputs: Array = data.inputs
	match id:
		"G1":
			for side: int in 2:
				var outward: String = "left" if side == 0 else "right"
				var inward: String = "right" if side == 0 else "left"
				for start: int in [16, 236, 456]:
					hold(inputs, start + side * 10, 50, side, [outward])
					hold(inputs, start + 83 + side * 10, 58, side, [inward])
		"G2":
			data.positions = [900, 996]
			for tick: int in range(8, 167, 2):
				hold(inputs, tick, 1, 0, ["attack"])
		"G3":
			data.positions = [900, 1700]
			hold(inputs, 10, 1, 0, ["right", "dash"])
			hold(inputs, 115, 1, 1, ["jump"])
			hold(inputs, 125, 1, 1, ["right", "dash"])
			hold(inputs, 280, 28, 1, ["left"])
			hold(inputs, 325, 1, 0, ["down", "dash"])
		"G4":
			data.positions = [900, 1070]
			hold(inputs, 10, 12, 0, ["right"])
			hold(inputs, 10, 1, 0, ["jump"])
			hold(inputs, 22, 1, 0, ["attack"])
			hold(inputs, 160, 1, 1, ["jump"])
			hold(inputs, 171, 1, 1, ["jump"])
			hold(inputs, 185, 1, 1, ["skill"])
			hold(inputs, 325, 1, 0, ["jump"])
			hold(inputs, 343, 1, 0, ["down", "jump"])
		"G5":
			data.positions = [900, 1070]
			data.qi = [300, 300]
			hold(inputs, 10, 1, 0, ["super"])
			hold(inputs, 240, 1, 1, ["down", "super"])
		"G6":
			data.ticks = 1200
			data.positions = [1380, 1820]
			data.driver = "hard_ai"
			data.difficulty = HARD
			data.ai_inputs = []
	inputs.sort_custom(func(a: Array, b: Array) -> bool: return int(a[0]) < int(b[0]))
	return data


func hold(inputs: Array, tick: int, duration: int, side: int, keys: Array) -> void:
	inputs.append([tick, side, keys, true])
	inputs.append([tick + duration, side, keys, false])


func run_case(arena: Node, data: Dictionary, recording: bool) -> int:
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
				return 2
			controllers.append(arena.plugins.ai.get_script().new())
			var rng := RandomNumberGenerator.new()
			rng.seed = random_seed + side
			rngs.append(rng)

	var hashes: Array = [] if recording else data.hashes
	var field_deltas: Array = [] if recording else data.field_deltas
	var expected: Dictionary = {}
	var input_index: int = 0
	var actions: Array[Dictionary] = [{}, {}]
	var super_freeze: Dictionary = {}
	var dash_entries: Array[Array] = []
	var previous_actions: Array[String] = ["", ""]
	for tick: int in range(1, int(data.ticks) + 1):
		while input_index < data.inputs.size() and int(data.inputs[input_index][0]) == tick:
			var event: Array = data.inputs[input_index]
			arena.stage3b_capture_input(int(event[1]), event[2], event[3])
			input_index += 1

		var ai_row: Array = []
		if hard_ai and accepts_input(arena):
			for side: int in 2:
				var choice: Dictionary = arena.plugins.decide(arena.trace_tick + 1, rngs[side],
					int(data.difficulty), arena.fighters[side], arena.fighters[1 - side],
					arena.shots, arena.stage_data, side, controllers[side])
				if choice.is_empty():
					printerr(data.id, " tick ", tick, ": Hard AI returned no input for side ", side + 1)
					return 2
				arena.held[side] = choice.hold
				arena.taps[side] = choice.pressed
				ai_row.append([choice.hold.duplicate(), choice.pressed.duplicate()])

		var before_x: Array = arena.fighters.map(func(f: RefCounted) -> float: return f.x)
		arena.core_step(1)
		var snapshot: Array = arena.replay_snapshot()
		var hash: String = var_to_str(snapshot).sha256_text()
		if recording:
			hashes.append(hash)
			var fields: Dictionary = snapshot_fields(snapshot)
			var changes: Dictionary = {}
			for field: String in fields:
				if fields[field] != expected.get(field):
					changes[field] = fields[field]
			field_deltas.append(changes)
			expected = fields
			if hard_ai:
				data.ai_inputs.append(ai_row)
		else:
			expected.merge(field_deltas[tick - 1], true)
			if hash != hashes[tick - 1]:
				print_difference(data.id, tick, hashes[tick - 1], hash, expected, snapshot_fields(snapshot))
				return 1
			if hard_ai and ai_row != data.ai_inputs[tick - 1]:
				print_difference(data.id, tick, hashes[tick - 1], hash,
					{"ai_inputs": data.ai_inputs[tick - 1]}, {"ai_inputs": ai_row})
				return 1

		for side: int in 2:
			var fighter: RefCounted = arena.fighters[side]
			var action: String = fighter.action
			actions[side][action] = int(actions[side].get(action, 0)) + 1
			if action == "瞬步" and previous_actions[side] != action:
				dash_entries.append([tick, side + 1, snappedf(fighter.y, 0.01), int(fighter.dash_cross_direction),
					snappedf(fighter.dash_destination - float(before_x[side]), 0.01)])
			previous_actions[side] = action
			if arena.theater.is_freezing() and action in ["必杀", "超必杀"]:
				super_freeze[action] = int(super_freeze.get(action, 0)) + 1

	if recording:
		data.hashes = hashes
		data.field_deltas = field_deltas
	print("%s %s ticks=%d simulation_ticks=%d actions=%s dash_entries=%s super_freeze=%s damage=%s" % [
		data.id, "RECORDED" if recording else "MATCH", int(data.ticks), arena.trace_tick,
		JSON.stringify(actions), JSON.stringify(dash_entries), JSON.stringify(super_freeze),
		JSON.stringify(arena.fighters.map(func(f: RefCounted) -> float: return f.damage_dealt)),
	])
	return 0


func accepts_input(arena: Node) -> bool:
	return arena.view == "fight" and arena.round_intro_ticks == 0 and arena.round_over_ticks == 0 \
		and not arena.theater.is_freezing() and arena.freeze_ticks == 0 \
		and (arena.slow_frames == 0 or (arena.slow_frames - 1) % 3 == 0)


func snapshot_fields(snapshot: Array) -> Dictionary:
	var fields: Dictionary = {}
	for index: int in GLOBAL_FIELDS.size():
		fields[GLOBAL_FIELDS[index]] = var_to_str(snapshot[index])
	for side: int in 2:
		for index: int in FIGHTER_FIELDS.size():
			fields["p%d.%s" % [side + 1, FIGHTER_FIELDS[index]]] = var_to_str(snapshot[4 + side][index])
	for index: int in EVENT_FIELDS.size():
		fields[EVENT_FIELDS[index]] = var_to_str(snapshot[6 + index])
	return fields


func print_difference(id: String, tick: int, expected_hash: String, actual_hash: String,
		expected: Dictionary, actual: Dictionary) -> void:
	printerr("%s MISMATCH tick=%d expected_sha256=%s actual_sha256=%s" % [id, tick, expected_hash, actual_hash])
	for field: String in actual:
		if expected.get(field) != actual[field]:
			printerr("  %s expected=%s actual=%s" % [field, expected.get(field), actual[field]])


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
	if ticks < 600 or ticks > 1200 or (id == "G6" and ticks != 1200) \
			or not data.get("inputs") is Array or not data.get("hashes") is Array \
			or not data.get("field_deltas") is Array or data.hashes.size() != ticks \
			or data.field_deltas.size() != ticks or (data.driver == "hard_ai" \
			and (not data.get("ai_inputs") is Array or data.ai_inputs.size() != ticks)):
		printerr("Invalid tick data in ", path)
		return {}
	return data


func write_case(path: String, data: Dictionary) -> bool:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		printerr("Cannot write ", path, ": ", error_string(FileAccess.get_open_error()))
		return false
	file.store_line("{")
	var keys: Array = data.keys()
	for index: int in keys.size():
		var key: String = keys[index]
		var suffix: String = "," if index + 1 < keys.size() else ""
		if key in ["inputs", "ai_inputs", "hashes", "field_deltas"]:
			file.store_line("  " + JSON.stringify(key) + ": [")
			var rows: Array = data[key]
			for row: int in rows.size():
				file.store_line("    " + JSON.stringify(rows[row]) + ("," if row + 1 < rows.size() else ""))
			file.store_line("  ]" + suffix)
		else:
			file.store_line("  " + JSON.stringify(key) + ": " + JSON.stringify(data[key]) + suffix)
	file.store_line("}")
	file.flush()
	return file.get_error() == OK
