extends SceneTree
## 180s Hard vs Hard 实时压测 + 双局逐 tick 哈希校验（已脱离 match_replay.gd）。
## 确定性校验：同一 match_seed 用两个全新 arena 实例各跑一局，逐 tick 比对
## var_to_str(arena.replay_snapshot()).sha256_text()；任何一 tick 不一致即判定回放不可复现。
## 用法：godot --headless --path . --script tools/qa-stage5c-hard.gd [csv 路径] [json 路径]
## 退出码：0 通过 / 1 指标不达标或哈希不一致 / 2 参数或文件错误 / 3 Hard AI 槽缺失 / 4 AI 未返回输入 / 5 非有限状态

const MAIN := preload("res://main.tscn")
const HARD := 4
const DURATION_MS := 180000
const MIN_STEPS := 10800
const SEED := 4042404
const VERIFY_TICKS := 1800
const VERIFY_SEEDS := [4042404, 4042415]
const DEFAULT_CSV := "res://reports/stage6-hard-stress-180s.csv"
const DEFAULT_JSON := "res://reports/stage6-hard-stress-180s.json"

var arena
var controllers := []
var rngs := []
var fighters := []
var output: FileAccess
var csv_path := ""
var json_path := ""
var started := 0
var match_count := 0
var steps := 0
var sim_steps := 0
var decisions := [0, 0]
var casts := [0, 0]
var damage_events := [0, 0]
var actions := [{}, {}]
var peak_shots := 0
var crashes := 0
var fatal := 0
var reported_second := -1
var verified_replays := 0
var deterministic := true
var verification: Array = []


func _initialize():
	call_deferred("start")


func start():
	var args := OS.get_cmdline_user_args()
	if args.size() > 2:
		quit(2)
		return
	csv_path = args[0] if args.size() >= 1 else DEFAULT_CSV
	json_path = args[1] if args.size() >= 2 else DEFAULT_JSON
	for path in [csv_path, json_path]:
		var folder := ProjectSettings.globalize_path(path).get_base_dir()
		if folder != "":
			DirAccess.make_dir_recursive_absolute(folder)
	output = FileAccess.open(csv_path, FileAccess.WRITE)
	if output == null:
		push_error("Cannot write %s: %s" % [csv_path, error_string(FileAccess.get_open_error())])
		quit(2)
		return
	if not verify_replays():
		finish(0)
		return
	arena = new_arena()
	if arena == null:
		quit(3)
		return
	controllers = []
	rngs = []
	for side in 2:
		controllers.append(arena.plugins.ai.get_script().new())
		var rng := RandomNumberGenerator.new()
		rng.seed = SEED + side
		rngs.append(rng)
	start_match()
	output.store_line("wall_ms,physics_steps,simulation_steps,matches,casts_p1,casts_p2,damage_events_p1,damage_events_p2,active_shots")
	print("HARD_VS_HARD_START difficulty_index=", HARD, " seed=", SEED, " duration_ms=", DURATION_MS,
		" verified_replays=", verified_replays)
	started = Time.get_ticks_msec()
	physics_frame.connect(step)


## 全新对局实例：Hard AI 槽缺失时返回 null。
func new_arena():
	var instance: Node = MAIN.instantiate()
	root.add_child(instance)
	instance.set_physics_process(false)
	instance.diagnostic_mode = true
	instance.difficulty = HARD
	instance.mode = 1
	instance.training = false
	instance.round_config = {"hp": 100, "time": 99, "qi": 100, "boxes": false, "step": false, "wins": 1}
	if instance.plugins.ai == null:
		push_error("Hard vs Hard could not load the imported AI slot")
		instance.free()
		return null
	return instance


## 与 arena.begin_match() 等价的手工装配，但种子 / 英雄 / 舞台完全固定，保证可复现。
func prepare_match(instance, match_seed: int, index: int) -> void:
	seed(match_seed)
	instance.source_rng.seed = match_seed
	instance.match_seed = match_seed
	instance.stage_index = index % 2
	instance.stage_data = instance.stages[instance.stage_index]
	instance.chosen = [index % 2, 1 - index % 2]
	instance.match_config = [1, 100, 99, 100, 1, 1, HARD]
	instance.arcade_match = true
	instance.round_wins = [0, 0]
	instance.round_index = 1
	instance.match_winner = -1
	instance.result_profiles = []
	instance.result_portrait_key = ""
	instance.match_stats = [{"combo": 0, "damage": 0.0, "parries": 0, "ticks": 0},
		{"combo": 0, "damage": 0.0, "parries": 0, "ticks": 0}]
	instance.trace_tick = 0
	instance.tick = 0
	instance.profile_events.clear()
	instance.projectile_serial = 0
	instance.held = [{}, {}]
	instance.taps = [{}, {}]
	instance.new_round()


func accepts_input(instance) -> bool:
	return instance.view == "fight" and instance.round_intro_ticks == 0 and instance.round_over_ticks == 0 \
		and not instance.theater.is_freezing() and instance.freeze_ticks == 0 \
		and (instance.slow_frames == 0 or (instance.slow_frames - 1) % 3 == 0)


## 双局哈希校验：每个种子跑两局独立实例，逐 tick 比对快照哈希。
func verify_replays() -> bool:
	for index in VERIFY_SEEDS.size():
		var match_seed: int = VERIFY_SEEDS[index]
		var reference: Array = []
		var entry := {"seed": match_seed, "ticks": 0, "match": false}
		for run in 2:
			var instance = new_arena()
			if instance == null:
				fatal = 3
				return false
			prepare_match(instance, match_seed, index)
			var run_controllers := []
			var run_rngs := []
			for side in 2:
				run_controllers.append(instance.plugins.ai.get_script().new())
				var rng := RandomNumberGenerator.new()
				rng.seed = match_seed + side
				run_rngs.append(rng)
			var sequence: Array = []
			var aborted := false
			for tick in VERIFY_TICKS:
				if instance.view != "fight":
					break
				if accepts_input(instance):
					for side in 2:
						var choice: Dictionary = instance.plugins.decide(instance.trace_tick + 1, run_rngs[side], HARD,
							instance.fighters[side], instance.fighters[1 - side], instance.shots,
							instance.stage_data, side, run_controllers[side])
						if choice.is_empty():
							push_error("Imported AI did not return input for side %d" % side)
							fatal = 4
							aborted = true
							break
						instance.held[side] = choice.hold
						instance.taps[side] = choice.pressed
				if aborted:
					break
				instance.core_step(1)
				sequence.append(var_to_str(instance.replay_snapshot()).sha256_text())
			instance.free()
			if aborted:
				return false
			if run == 0:
				reference = sequence
				entry["ticks"] = sequence.size()
				entry["digest"] = "".join(sequence).sha256_text()
				continue
			if sequence.size() != reference.size():
				entry["match"] = false
				entry["reason"] = "tick_count %d != %d" % [sequence.size(), reference.size()]
			else:
				entry["match"] = true
				for i in reference.size():
					if reference[i] != sequence[i]:
						entry["match"] = false
						entry["tick"] = i + 1
						entry["expected"] = reference[i]
						entry["actual"] = sequence[i]
						break
		verification.append(entry)
		if entry["match"]:
			verified_replays += 1
		else:
			deterministic = false
		print("HARD_VS_HARD_VERIFY seed=", match_seed, " ticks=", entry["ticks"],
			" ", "MATCH" if entry["match"] else "MISMATCH")
	return fatal == 0


func start_match():
	prepare_match(arena, SEED + match_count, match_count)
	match_count += 1


func step():
	var elapsed := Time.get_ticks_msec() - started
	if arena.view == "result":
		start_match()
	if arena.fighters != fighters:
		fighters = arena.fighters.duplicate()
		for controller in controllers:
			controller.reset()
	var before_tick: int = arena.trace_tick
	var before_hp: Array = fighters.map(func(f): return f.hp)
	var before_cast: Array = fighters.map(func(f): return f.cast_serial)
	if accepts_input(arena):
		for side in 2:
			var choice: Dictionary = arena.plugins.decide(before_tick + 1, rngs[side], HARD,
				fighters[side], fighters[1 - side], arena.shots, arena.stage_data, side, controllers[side])
			if choice.is_empty():
				push_error("Imported AI did not return input for side %d" % side)
				crashes += 1
				fatal = 4
				finish(elapsed)
				return
			decisions[side] += 1
			arena.held[side] = choice.hold
			arena.taps[side] = choice.pressed
	arena.core_step(1)
	steps += 1
	sim_steps += maxi(0, arena.trace_tick - before_tick)
	peak_shots = maxi(peak_shots, arena.shots.size())
	for side in 2:
		var fighter = fighters[side]
		if not (is_finite(fighter.x) and is_finite(fighter.y) and is_finite(fighter.hp)):
			push_error("Non-finite fighter state for side %d" % side)
			crashes += 1
			fatal = 5
			finish(elapsed)
			return
		if fighter.cast_serial > before_cast[side]:
			casts[side] += 1
			actions[side][fighter.action] = int(actions[side].get(fighter.action, 0)) + 1
		if fighter.hp < before_hp[side]:
			damage_events[side] += 1
	var second := elapsed / 1000
	if second != reported_second:
		reported_second = second
		output.store_csv_line(PackedStringArray([elapsed, steps, sim_steps, match_count,
			casts[0], casts[1], damage_events[0], damage_events[1], arena.shots.size()]))
		output.flush()
	if elapsed < DURATION_MS or steps < MIN_STEPS:
		return
	finish(elapsed)


func finish(elapsed: int) -> void:
	if output != null:
		output.close()
	var report := {
		"ticks": steps,
		"wall_ms": elapsed,
		"simulation_steps": sim_steps,
		"matches": match_count,
		"crashes": crashes,
		"difficulty": "Hard",
		"deterministic_replay_match": deterministic,
		"verified_replays": verified_replays,
		"verification": verification,
		"casts": casts,
		"damage_events": damage_events,
		"peak_shots": peak_shots,
		"actions": actions,
	}
	var data := FileAccess.open(json_path, FileAccess.WRITE)
	if data == null:
		push_error("Cannot write %s: %s" % [json_path, error_string(FileAccess.get_open_error())])
		quit(2)
		return
	data.store_string(JSON.stringify(report))
	data.close()
	print("HARD_VS_HARD_RESULT wall_ms=", elapsed, " physics_steps=", steps, " simulation_steps=", sim_steps,
		" matches=", match_count, " decisions=", decisions, " casts=", casts, " received_damage_events=", damage_events,
		" peak_shots=", peak_shots, " actions=", actions, " crashes=", crashes,
		" verified_replays=", verified_replays, " deterministic_replay_match=", deterministic)
	var ok: bool = fatal == 0 and crashes == 0 and deterministic and verified_replays >= 1 \
		and elapsed >= DURATION_MS and steps >= MIN_STEPS and sim_steps >= 1000 \
		and casts.min() > 0 and damage_events.min() > 0
	print("HARD_VS_HARD_PASS" if ok else "HARD_VS_HARD_FAIL")
	quit(0 if ok else (fatal if fatal != 0 else 1))
