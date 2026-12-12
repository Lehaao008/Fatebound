extends SceneTree
## Check unavailable moves, keypad fallback, qi costs and cancel routes.
## Usage: godot --headless --path . --script res://tools/qa-stage16-controls.gd

const MAIN := preload("res://main.tscn")
var arena
var failures := 0
var lines: Array[String] = []

func _initialize() -> void:
	call_deferred("run")

func expect(ok: bool, name: String, detail: String) -> void:
	var status := "PASS" if ok else "FAIL"
	if not ok:
		failures += 1
	lines.append("%s %s | %s" % [status, name, detail])
	print("%s %s | %s" % [status, name, detail])

func keycode(side: int, action: String) -> int:
	return int(arena.bindings[side][arena.KEYS.find(action)])

func key(side: int, action: String, down: bool) -> void:
	var e := InputEventKey.new()
	var code := keycode(side, action)
	e.keycode = code
	e.physical_keycode = code
	e.pressed = down
	arena._input(e)

func key_raw(side: int, code: int, down: bool, physical_only: bool = false) -> void:
	var e := InputEventKey.new()
	e.keycode = 0 if physical_only else code
	e.physical_keycode = code
	e.pressed = down
	arena._input(e)

func step(n: int = 1) -> void:
	arena.core_step(n)

func reset(profile: String, distance: float = 200.0) -> Array:
	var base: String = arena.fighter_registry.resolve_base_id(profile)
	arena.mode = 1
	arena.training = false
	arena.arcade_match = false
	arena.chosen = [arena.ids.find(base), arena.ids.find("fy")]
	arena.stage_index = 0
	arena.stage_data = arena.stages[0]
	arena.round_config = {"hp": 300, "time": 99, "boxes": false, "step": false}
	arena.trace_tick = 0
	arena.tick = 0
	arena.source_rng.seed = 160016
	arena.new_round()
	arena.go("fight")
	arena.held = [{}, {}]
	arena.taps = [{}, {}]
	var a = arena.fighters[0]
	var b = arena.fighters[1]
	a.x = 1280.0
	b.x = 1280.0 + distance
	a.y = 0.0
	b.y = 0.0
	a.qi = 0.0
	b.qi = 0.0
	a.hp = a.hp_max
	b.hp = b.hp_max
	arena.go("fight")
	step(1)
	return [a, b]

func run() -> void:
	arena = MAIN.instantiate()
	root.add_child(arena)
	arena.set_physics_process(false)
	arena.set_process_input(false)
	arena.diagnostic_mode = true
	arena.input_bindings.restore_defaults("all")
	arena._sync_bindings_from_controller()
	await process_frame

	# T1: bnb has no 空中必杀 -> input must not be silently dropped
	var pair := reset("bnb")
	var f = pair[0]
	f.qi = 300.0
	key(0, "jump", true)
	step(3)
	key(0, "jump", false)
	key(0, "super", true)
	step(1)
	key(0, "super", false)
	var notice: String = str(f.notice)
	expect(str(f.pending.keys()).find("super") == -1 and notice.contains("落地") and f.qi == 300.0,
		"T1 bnb air super is surfaced", "action=%s pending=%s notice=%s qi=%s" % [f.action, f.pending.keys(), notice, f.qi])

	# T2: legacy air super still casts
	pair = reset("fy")
	f = pair[0]
	f.qi = 300.0
	key(0, "jump", true)
	step(3)
	key(0, "jump", false)
	key(0, "super", true)
	step(1)
	key(0, "super", false)
	expect(str(f.action) == "空中必杀", "T2 legacy air super unchanged", "action=%s qi=%s" % [f.action, f.qi])

	# T3: 2P numpad event with physical-only keycode must cast
	pair = reset("fy")
	var p2 = pair[1]
	p2.qi = 300.0
	var super_code := keycode(1, "super")
	key_raw(1, super_code, true, true)
	step(1)
	key_raw(1, super_code, false, true)
	expect(str(p2.action) == "必杀", "T3 physical-only keypad casts", "action=%s qi=%s" % [p2.action, p2.qi])

	# T4: 2P numpad keycode path still casts
	pair = reset("fy")
	p2 = pair[1]
	p2.qi = 300.0
	key_raw(1, super_code, true, false)
	step(1)
	key_raw(1, super_code, false, false)
	expect(str(p2.action) == "必杀", "T4 keypad keycode path unchanged", "action=%s qi=%s" % [p2.action, p2.qi])

	# T5: bnb S+I -> 超必杀 costs 300
	pair = reset("bnb")
	f = pair[0]
	f.qi = 300.0
	key(0, "down", true)
	key(0, "super", true)
	step(1)
	key(0, "super", false)
	key(0, "down", false)
	expect(str(f.action) == "超必杀" and absf(float(f.qi)) < 0.01,
		"T5 bnb down+super cost", "action=%s move=%s qi=%s" % [f.action, f.move.get("move_id", ""), f.qi])

	# T6: legacy S+I -> 超必杀 costs 300
	pair = reset("lg")
	f = pair[0]
	f.qi = 300.0
	key(0, "down", true)
	key(0, "super", true)
	step(1)
	key(0, "super", false)
	key(0, "down", false)
	expect(str(f.action) == "超必杀" and absf(float(f.qi)) < 0.01,
		"T6 legacy down+super cost", "action=%s move=%s qi=%s" % [f.action, f.move.get("move_id", ""), f.qi])

	# T7: bnb six-hit J chain still reaches 砍6 under mash
	pair = reset("bnb", 78.0)
	f = pair[0]
	var seen := {}
	for t in 220:
		key(0, "attack", true)
		step(1)
		key(0, "attack", false)
		if str(f.action).begins_with("砍"):
			seen[str(f.action)] = true
	expect(seen.size() >= 6, "T7 bnb six-hit chain", "seen=%s" % [str(seen.keys())])

	# T8: 砍1 -> 招1 cancel still works on fy
	pair = reset("fy", 78.0)
	f = pair[0]
	f.qi = 300.0
	key(0, "attack", true)
	step(1)
	key(0, "attack", false)
	var cancelled := ""
	for t in 40:
		step(1)
		if not str(f.action).begins_with("砍"):
			break
		if int(f.elapsed) < 5:
			continue
		key(0, "skill", true)
		step(1)
		key(0, "skill", false)
		if not str(f.action).begins_with("砍"):
			cancelled = str(f.action)
			break
	expect(cancelled == "招1", "T8 cancel into skill", "action=%s" % cancelled)

	# A Windows navigation alias is not a separate press of the cursor key.
	for pair_codes in [[KEY_DOWN, KEY_KP_2, "jump"], [KEY_LEFT, KEY_KP_4, "skill"], [KEY_RIGHT, KEY_KP_6, "assist"], [KEY_DOWN, KEY_DOWN, "down"]]:
		var held := [{}, {}]
		var taps := [{}, {}]
		var event := InputEventKey.new()
		event.keycode = pair_codes[0]
		event.physical_keycode = pair_codes[1]
		for state in [true, false]:
			event.pressed = state
			var output: Dictionary = arena.input_bindings.evaluate_event(event, held, taps)
			expect(output.events.size() == 1 and output.events[0].action == pair_codes[2] and held[1].get(pair_codes[2]) == state,
				"Keypad/cursor " + str(pair_codes), str(output.events))

	print("STAGE16_PATCH_VERIFY failures=%d" % failures)
	quit(1 if failures > 0 else 0)
