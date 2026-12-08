extends SceneTree

const MAIN := preload("res://main.tscn")
const FORMAT := 2
const SCHEMA_ID := "stage8-fixed-canonical-v1"
const BASELINE_COMMIT := "cf73038e89c42d799900b9411fa5c1cfea82e9b7"
const GENESIS_HASH := "0000000000000000000000000000000000000000000000000000000000000000"
const IDS := ["G1", "G2", "G3", "G4", "G5", "G6", "G7", "G8", "G9", "G10", "G11", "G12"]
const HARD := 4
const TITLES := {
	"G1": "跑停转身",
	"G2": "117t 六连斩 + 56px 推箱",
	"G3": "瞬步 / 绕背 / 空追",
	"G4": "跳跃空连",
	"G5": "必杀 / 超必杀",
	"G6": "高难 AI 确定性对打",
	"G7": "±3t 拼刀",
	"G8": "破防 + 弹墙",
	"G9": "五形态变身链 fy->fy2 / lg->lg2->lg3",
	"G10": "受击替身瞬步",
	"G11": "训练场不死秒回血回气",
	"G12": "第 200 tick 暂停恢复零分叉等价",
}


func _initialize() -> void:
	call_deferred("run")


func run() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if args.size() < 2 or args[0] not in ["record", "verify"]:
		printerr("Usage: --script tools/qa-golden-match.gd -- record|verify <dir> [--continue-on-fail] [--report <path>] [--only G1,G2]")
		quit(2)
		return
	var mode: String = args[0]
	var folder: String = args[1]
	var recording: bool = mode == "record"
	var continue_on_fail: bool = false
	var report_path: String = ""
	var selected_ids: Array[String] = []
	var arg_i: int = 2
	while arg_i < args.size():
		var token: String = args[arg_i]
		if token == "--continue-on-fail":
			continue_on_fail = true
		elif token == "--report" and arg_i + 1 < args.size():
			arg_i += 1
			report_path = args[arg_i]
		elif token == "--only" and arg_i + 1 < args.size():
			arg_i += 1
			for part: String in args[arg_i].split(",", false):
				var trimmed: String = part.strip_edges()
				if trimmed in IDS:
					selected_ids.append(trimmed)
				else:
					printerr("Unknown fixture id in --only: ", trimmed)
					quit(2)
					return
		else:
			printerr("Unknown argument: ", token)
			quit(2)
			return
		arg_i += 1
	if selected_ids.is_empty():
		for id: String in IDS:
			selected_ids.append(id)

	if recording and DirAccess.make_dir_recursive_absolute(folder) != OK:
		printerr("Cannot create ", folder)
		quit(2)
		return

	var started_ms: int = Time.get_ticks_msec()
	var arena: Node = MAIN.instantiate()
	root.add_child(arena)
	arena.set_physics_process(false)

	var results: Array[Dictionary] = []
	var matched_count: int = 0
	var failed_count: int = 0
	var exit_code: int = 0

	for id: String in selected_ids:
		var path: String = folder.path_join(id + ".json")
		var data: Dictionary = scenario(id) if recording else read_case(path, id)
		if data.is_empty():
			exit_code = 2
			failed_count += 1
			results.append({"id": id, "status": "ERROR", "error": "Invalid or missing fixture"})
			if not continue_on_fail:
				break
			continue

		var case_result: Dictionary = run_case(arena, data, recording)
		results.append(case_result)
		var status_code: int = int(case_result.get("code", 2))
		if status_code != 0:
			failed_count += 1
			if exit_code == 0 or status_code > exit_code:
				exit_code = status_code
			if not continue_on_fail:
				break
		else:
			if recording and not write_case(path, data):
				exit_code = 2
				failed_count += 1
				case_result["status"] = "WRITE_ERROR"
				if not continue_on_fail:
					break
				continue
			matched_count += 1

	var total_elapsed_ms: int = Time.get_ticks_msec() - started_ms
	arena.free()

	if not report_path.is_empty():
		write_report(report_path, {
			"format": FORMAT,
			"schema": SCHEMA_ID,
			"mode": mode,
			"matched": matched_count,
			"failed": failed_count,
			"total": selected_ids.size(),
			"elapsed_ms": total_elapsed_ms,
			"results": results,
		})

	print("GOLDEN_SUMMARY mode=%s matched=%d/%d failed=%d elapsed_ms=%d" % [
		mode, matched_count, selected_ids.size(), failed_count, total_elapsed_ms
	])
	quit(exit_code)


static func fmt_fixed(v: float) -> String:
	if is_nan(v):
		return "NaN"
	if is_inf(v):
		return "Inf" if v > 0.0 else "-Inf"
	var q: float = snappedf(v, 0.001)
	if absf(q) < 0.0005:
		q = 0.0
	return "%.3f" % q


static func canonical_encode(val: Variant) -> String:
	match typeof(val):
		TYPE_NIL:
			return "null"
		TYPE_BOOL:
			return "true" if val else "false"
		TYPE_INT:
			return str(val)
		TYPE_FLOAT:
			return JSON.stringify(fmt_fixed(float(val)))
		TYPE_STRING:
			return JSON.stringify(val)
		TYPE_ARRAY:
			var arr: Array = val
			var parts := PackedStringArray()
			parts.resize(arr.size())
			for i: int in arr.size():
				parts[i] = canonical_encode(arr[i])
			return "[" + ",".join(parts) + "]"
		TYPE_DICTIONARY:
			var d: Dictionary = val
			var keys: Array = d.keys()
			keys.sort()
			var parts := PackedStringArray()
			parts.resize(keys.size())
			for i: int in keys.size():
				var k: Variant = keys[i]
				parts[i] = JSON.stringify(str(k)) + ":" + canonical_encode(d[k])
			return "{" + ",".join(parts) + "}"
		_:
			return JSON.stringify(str(val))


static func chain_hash(prev_hash: String, canonical_text: String) -> String:
	return (prev_hash + "\n" + canonical_text).sha256_text()


static func capture_fighter_state(f: RefCounted) -> Dictionary:
	return {
		"action": str(f.action),
		"air_chain": bool(f.air_chain),
		"air_dashes_used": int(f.air_dashes_used),
		"bounced": bool(f.bounced),
		"cast_serial": int(f.cast_serial),
		"combo": int(f.combo),
		"combo_time": int(f.combo_time),
		"cooldown": int(f.cooldown),
		"damage_dealt": fmt_fixed(float(f.damage_dealt)),
		"dash_cross_direction": int(f.dash_cross_direction),
		"dash_destination": fmt_fixed(float(f.dash_destination)),
		"dash_remaining": int(f.dash_remaining),
		"elapsed": int(f.elapsed),
		"face": int(f.face),
		"flight_age": int(f.flight_age),
		"form": int(f.form),
		"frame": int(f.frame),
		"fy_phase2_timer": int(f.fy_phase2_timer),
		"guard_meter": fmt_fixed(float(f.guard_meter)),
		"guard_recovery_delay": int(f.guard_recovery_delay),
		"hero": int(f.hero),
		"hp": fmt_fixed(float(f.hp)),
		"hp_max": fmt_fixed(float(f.hp_max)),
		"impact_hold": int(f.impact_hold),
		"invul": int(f.invul),
		"juggle_hits": int(f.juggle_hits),
		"jumps_used": int(f.jumps_used),
		"landing_frames": int(f.landing_frames),
		"lg_analyze_cd": int(f.lg_analyze_cd),
		"lg_berserk": int(f.lg_berserk),
		"lg_exhausted": bool(f.lg_exhausted),
		"lg_phase": int(f.lg_phase),
		"max_combo": int(f.max_combo),
		"normal_hits": int(f.normal_hits),
		"parry_count": int(f.parry_count),
		"pass_through_frames": int(f.pass_through_frames),
		"profile_id": str(f.profile_id),
		"qi": fmt_fixed(float(f.qi)),
		"rewound": bool(f.rewound),
		"river_sealed": bool(f.river_sealed),
		"river_water": fmt_fixed(float(f.river_water)),
		"space_lock": int(f.space_lock),
		"stamina": fmt_fixed(float(f.stamina)),
		"stun": int(f.stun),
		"support": fmt_fixed(float(f.support)),
		"transformed": bool(f.transformed),
		"vx": fmt_fixed(float(f.vx)),
		"vy": fmt_fixed(float(f.vy)),
		"wall_bounce_spent": bool(f.wall_bounce_spent),
		"wall_launch_direction": int(f.wall_launch_direction),
		"weakened": int(f.weakened),
		"x": fmt_fixed(float(f.x)),
		"y": fmt_fixed(float(f.y)),
	}


static func capture_canonical_state(arena: Node) -> Dictionary:
	var shots_arr: Array = []
	for shot: Dictionary in arena.shots:
		shots_arr.append({
			"age": int(shot.get("age", 0)),
			"assist": bool(shot.get("assist", false)),
			"hits": int(shot.get("hits", 0)),
			"kind": str(shot.get("kind", "")),
			"life": int(shot.get("life", 0)),
			"move_id": str(shot.get("move_id", "")),
			"profile_id": str(shot.get("profile_id", "")),
			"serial": int(shot.get("serial", -1)),
			"side": int(shot.get("side", -1)),
			"v": fmt_fixed(float(shot.get("v", 0.0))),
			"vy": fmt_fixed(float(shot.get("vy", 0.0))),
			"x": fmt_fixed(float(shot.get("x", 0.0))),
			"y": fmt_fixed(float(shot.get("y", 0.0))),
		})
	shots_arr.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if int(a["serial"]) != int(b["serial"]):
			return int(a["serial"]) < int(b["serial"])
		if int(a["side"]) != int(b["side"]):
			return int(a["side"]) < int(b["side"])
		return int(a["age"]) < int(b["age"])
	)

	var allies_arr: Array = []
	for ally: Dictionary in arena.allies:
		allies_arr.append({
			"age": int(ally.get("age", 0)),
			"face": int(ally.get("face", 1)),
			"id": int(ally.get("id", 0)),
			"side": int(ally.get("side", -1)),
			"x": fmt_fixed(float(ally.get("x", 0.0))),
		})
	allies_arr.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if int(a["side"]) != int(b["side"]):
			return int(a["side"]) < int(b["side"])
		if int(a["id"]) != int(b["id"]):
			return int(a["id"]) < int(b["id"])
		if int(a["age"]) != int(b["age"]):
			return int(a["age"]) < int(b["age"])
		return str(a["x"]) < str(b["x"])
	)

	var prof_ev: Array = []
	for ev: Array in arena.profile_events:
		prof_ev.append([int(ev[0]), int(ev[1]), str(ev[2])])

	var sw_ev: Array = []
	for ev: Array in arena.sword_events:
		var pos: Vector2 = ev[5] if ev[5] is Vector2 else Vector2.ZERO
		sw_ev.append([
			int(ev[0]), int(ev[1]), int(ev[2]), str(ev[3]), int(ev[4]),
			fmt_fixed(pos.x), fmt_fixed(pos.y), int(ev[6]),
		])

	var round_wins_copy: Array = []
	for w in arena.round_wins:
		round_wins_copy.append(int(w))

	var theater_freeze: Dictionary = arena.theater._freeze
	var theater_clash: Dictionary = arena.theater._clash

	return {
		"allies": allies_arr,
		"arena": {
			"freeze_ticks": int(arena.freeze_ticks),
			"match_winner": int(arena.match_winner),
			"projectile_serial": int(arena.projectile_serial),
			"round_index": int(arena.round_index),
			"round_intro_ticks": int(arena.round_intro_ticks),
			"round_over_ticks": int(arena.round_over_ticks),
			"round_timeout": bool(arena.round_timeout),
			"round_winner": int(arena.round_winner),
			"round_wins": round_wins_copy,
			"slow_frames": int(arena.slow_frames),
			"stage_index": int(arena.stage_index),
			"theater_clash_cooldown": int(arena.theater._clash_cooldown),
			"theater_clash_left": int(theater_clash.get("left", 0)),
			"theater_freeze_left": int(theater_freeze.get("left", 0)),
			"theater_freeze_tier": int(theater_freeze.get("tier", 0)),
			"time_left": int(arena.time_left),
			"trace_tick": int(arena.trace_tick),
			"training": bool(arena.training),
		},
		"events": {
			"profile_events": prof_ev,
			"sword_events": sw_ev,
		},
		"p1": capture_fighter_state(arena.fighters[0]),
		"p2": capture_fighter_state(arena.fighters[1]),
		"rng": {
			"source_rng_state": str(arena.source_rng.state),
		},
		"shots": shots_arr,
	}


static func flatten_state(state: Dictionary) -> Dictionary:
	var flat: Dictionary = {}
	for group_key: String in ["arena", "rng", "p1", "p2", "events"]:
		var group: Dictionary = state[group_key]
		for k: String in group:
			var v: Variant = group[k]
			flat[group_key + "." + k] = canonical_encode(v) if (v is Array or v is Dictionary) else str(v)
	flat["shots"] = canonical_encode(state["shots"])
	flat["allies"] = canonical_encode(state["allies"])
	return flat


static func reconstruct_expected_fields(field_deltas: Array, up_to_tick: int) -> Dictionary:
	var expected: Dictionary = {}
	var limit: int = mini(up_to_tick, field_deltas.size())
	for idx: int in limit:
		expected.merge(field_deltas[idx], true)
	return expected


static func collect_field_diffs(expected: Dictionary, actual: Dictionary) -> Array[Dictionary]:
	var all_keys: Dictionary = {}
	for k: String in expected:
		all_keys[k] = true
	for k: String in actual:
		all_keys[k] = true
	var sorted_keys: Array = all_keys.keys()
	sorted_keys.sort()
	var diffs: Array[Dictionary] = []
	for k: String in sorted_keys:
		var ev: Variant = expected.get(k, "<missing>")
		var av: Variant = actual.get(k, "<missing>")
		if str(ev) != str(av):
			diffs.append({"field": k, "expected": str(ev), "actual": str(av)})
	return diffs


func scenario(id: String) -> Dictionary:
	var data: Dictionary = {
		"format": FORMAT,
		"schema": SCHEMA_ID,
		"baseline_commit": BASELINE_COMMIT,
		"id": id,
		"title": TITLES.get(id, id),
		"seed": 60800 + IDS.find(id) + 1,
		"stage": 0,
		"heroes": [0, 1],
		"positions": [1050, 2150],
		"qi": [0, 0],
		"hp_percent": 300,
		"training": false,
		"ticks": 720,
		"inputs": [],
		"driver": "scripted",
	}
	var inputs: Array = data.inputs
	match id:
		"G1":
			# 跑停转身
			for side: int in 2:
				var outward: String = "left" if side == 0 else "right"
				var inward: String = "right" if side == 0 else "left"
				for start: int in [16, 236, 456]:
					hold(inputs, start + side * 10, 50, side, [outward])
					hold(inputs, start + 83 + side * 10, 58, side, [inward])
		"G2":
			# 117t 六连斩 + 56px 推箱
			data.positions = [900, 996]
			for tick: int in range(8, 120, 2):
				hold(inputs, tick, 1, 0, ["attack"])
		"G3":
			# 瞬步 / 绕背 / 空追
			data.positions = [900, 1700]
			# 1. Ground forward shunpo (dash_cross_direction == 0)
			hold(inputs, 10, 1, 0, ["right", "dash"])
			# 2. Air dash by P2
			hold(inputs, 90, 1, 1, ["jump"])
			hold(inputs, 100, 1, 1, ["right", "dash"])
			# 3. Walk closer then cross-up shunpo (down + dash -> behind opponent)
			hold(inputs, 170, 22, 0, ["right"])
			hold(inputs, 210, 1, 0, ["down", "dash"])
			# 4. Walk back into melee range, launch with 砍技2 (up + attack) or 招3 (up + skill), then air chase (dash)
			hold(inputs, 260, 10, 0, ["left"])
			hold(inputs, 280, 1, 0, ["up", "attack"])
			hold(inputs, 294, 1, 0, ["dash"])
			hold(inputs, 304, 1, 0, ["attack"])
			# Backup second launcher + air chase via 招3 (up + skill) if needed
			hold(inputs, 420, 1, 0, ["down", "dash"])
			hold(inputs, 450, 1, 0, ["up", "skill"])
			hold(inputs, 474, 1, 0, ["dash"])
			hold(inputs, 484, 1, 0, ["attack"])
		"G4":
			# 跳跃空连 (Jump, double jump, fast-fall, 跳砍 + 跳招 air combo)
			data.positions = [900, 990]
			data.qi = [100, 100]
			# Launch P2 with 砍技2 (up + attack), jump chase, hit 跳砍 -> cancel into 跳招 air combo
			hold(inputs, 10, 1, 0, ["up", "attack"])
			hold(inputs, 25, 8, 0, ["right"])
			hold(inputs, 25, 1, 0, ["jump"])
			hold(inputs, 32, 1, 0, ["attack"])
			hold(inputs, 42, 1, 0, ["skill"])
			# P2 double jump + 跳招
			hold(inputs, 180, 1, 1, ["jump"])
			hold(inputs, 191, 1, 1, ["jump"])
			hold(inputs, 202, 1, 1, ["skill"])
			# P1 jump + fast-fall (down + jump)
			hold(inputs, 330, 1, 0, ["jump"])
			hold(inputs, 348, 1, 0, ["down", "jump"])
			# Second air jump-in combo
			hold(inputs, 420, 10, 0, ["right"])
			hold(inputs, 430, 1, 0, ["jump"])
			hold(inputs, 436, 1, 0, ["attack"])
			hold(inputs, 446, 1, 0, ["skill"])
		"G5":
			# 必杀 / 超必杀
			data.positions = [900, 1070]
			data.qi = [300, 300]
			hold(inputs, 10, 1, 0, ["super"])
			hold(inputs, 240, 1, 1, ["down", "super"])
		"G6":
			# 高难 AI 确定性对打
			data.ticks = 1200
			data.positions = [1380, 1820]
			data.driver = "hard_ai"
			data.difficulty = HARD
			data.ai_inputs = []
		"G7":
			# ±3t 拼刀 (0t exact clash, +3t boundary clash, -3t boundary clash, projectile clash)
			data.ticks = 600
			data.positions = [1380, 1456]
			# Clash 1: exact 0t simultaneous 砍1
			hold(inputs, 10, 1, 0, ["attack"])
			hold(inputs, 10, 1, 1, ["attack"])
			# Close back in after 96px*2 pushback (sep ~268px, sprint 12px/tick each -> ~8 ticks)
			hold(inputs, 40, 9, 0, ["right"])
			hold(inputs, 40, 9, 1, ["left"])
			# Clash 2: +3t boundary offset (P1 at 65, P2 at 68 -> diff = +3t == CLASH_WINDOW)
			hold(inputs, 65, 1, 0, ["attack"])
			hold(inputs, 68, 1, 1, ["attack"])
			# Close back in again
			hold(inputs, 110, 9, 0, ["right"])
			hold(inputs, 110, 9, 1, ["left"])
			# Clash 3: -3t boundary offset (P2 at 135, P1 at 138 -> diff = -3t == CLASH_WINDOW)
			hold(inputs, 135, 1, 1, ["attack"])
			hold(inputs, 138, 1, 0, ["attack"])
			# Clash 4: mid-range projectile clash (招1 vs 招1)
			hold(inputs, 200, 1, 0, ["skill"])
			hold(inputs, 200, 1, 1, ["skill"])
		"G8":
			# 破防 + 弹墙 (Guard crush in right corner -> 砍1..砍6 launcher -> wall bounce)
			data.ticks = 780
			# Stage 0 right edge = 4400 -> right wall = 4280
			data.positions = [4130, 4210]
			data.qi = [200, 0]
			# P2 holds guard continuously until Stage 9 180-guard crush (~ticks 5..390)
			hold(inputs, 5, 395, 1, ["down"])
			# P1 applies relentless guard pressure (normals) to drain guard_meter from 180 to 0
			for tick: int in range(10, 386, 4):
				hold(inputs, tick, 1, 0, ["attack"])
			# After guard crush (stun=42, weakened=90), walk/re-align and land full 6-hit combo ending in 砍6 (kb_x=28 > 22 -> wall bounce!)
			for tick: int in range(410, 620, 3):
				hold(inputs, tick, 1, 0, ["attack"])
		"G9":
			# 五形态变身链 fy->fy2 / lg->lg2->lg3
			data.ticks = 900
			data.hp_percent = 30
			data.positions = [1380, 1480]
			data.qi = [300, 300]
			# 1. P2 triggers 万解 (lg -> lg2, costs 200 Qi, takes ~60 ticks)
			hold(inputs, 10, 2, 1, ["attack", "jump"])
			# 2. P2 (now lg2, 100 Qi left) punishes P1 (fy, 300 HP) with 必杀 + 4-hit combo to trigger fy -> fy2 Cicada Revive without killing fy2!
			hold(inputs, 90, 1, 1, ["super"])
			for tick: int in range(200, 236, 4):
				hold(inputs, tick, 1, 1, ["attack"])
			# 3. After fy2 revives (45t freeze + 60t invul), P1 (fy2, 300 Qi) unleashes 五指拳心剑 (down + super) + follow-up to drop lg2 <= 15% HP -> lg3 Sanqi Revive!
			hold(inputs, 430, 1, 0, ["down", "super"])
			for tick: int in range(580, 740, 4):
				hold(inputs, tick, 1, 0, ["attack"])
		"G10":
			# 受击替身瞬步 (Hitstun substitution escape dash for both P2 and P1)
			data.ticks = 600
			data.positions = [1380, 1460]
			data.qi = [200, 200]
			# P1 hits P2 with 砍1 -> 砍2; while P2 is in hitstun, P2 presses dash -> substitution escape!
			hold(inputs, 10, 1, 0, ["attack"])
			hold(inputs, 24, 1, 0, ["attack"])
			hold(inputs, 27, 1, 1, ["dash"])
			# P2 closes 96px cross-up gap (4t sprint toward P1), hits P1 with 砍1 -> 砍2; while P1 is in hitstun, P1 presses dash -> substitution escape!
			hold(inputs, 44, 4, 1, ["right"])
			hold(inputs, 50, 1, 1, ["attack"])
			hold(inputs, 64, 1, 1, ["attack"])
			hold(inputs, 67, 1, 0, ["dash"])
			# Verify follow-up combat after both escapes
			hold(inputs, 110, 10, 0, ["left"])
			hold(inputs, 130, 1, 0, ["attack"])
		"G11":
			# 训练场不死秒回血回气
			data.ticks = 600
			data.training = true
			data.hp_percent = 30
			data.positions = [1380, 1480]
			data.qi = [300, 300]
			# P1 unleashes 超必杀 (spends 300 Qi, deals lethal >300 dmg to P2 -> P2 clamps at HP >= 1.0!)
			hold(inputs, 10, 1, 0, ["down", "super"])
			# Follow-up normals while P2 is at low HP to prove immortality floor >= 1.0
			for tick: int in range(160, 210, 6):
				hold(inputs, tick, 1, 0, ["attack"])
			# Pause attacking ticks 220..420 -> combo_time expires, P2 HP rapidly regenerates to full hp_max, P1 Qi regenerates to 300!
			# At tick 440: P1 fires 必杀 proving recovered Qi is immediately usable!
			hold(inputs, 440, 1, 0, ["super"])
		"G12":
			# 第 200 tick 模拟暂停态跳过推进再恢复，与无暂停直跑哈希一致
			data.ticks = 720
			data.positions = [1200, 1460]
			data.qi = [200, 200]
			data.pause_tick = 200
			data.pause_frames = 45
			# Phase 1 (ticks 1..180): approach, 3-hit combo, dash, skill (all keys released cleanly before tick 195)
			hold(inputs, 10, 14, 0, ["right"])
			hold(inputs, 28, 1, 0, ["attack"])
			hold(inputs, 42, 1, 0, ["attack"])
			hold(inputs, 56, 1, 0, ["attack"])
			hold(inputs, 100, 1, 1, ["skill"])
			hold(inputs, 130, 1, 0, ["dash"])
			# Quiet window around tick 200 (ticks 180..219: no held keys)
			# Phase 2 (ticks 220..680): post-resume combat with super, jump attack, dash, normals
			hold(inputs, 225, 12, 0, ["right"])
			hold(inputs, 245, 1, 0, ["super"])
			hold(inputs, 380, 1, 1, ["jump"])
			hold(inputs, 392, 1, 1, ["attack"])
			hold(inputs, 460, 1, 1, ["skill"])
			hold(inputs, 520, 10, 0, ["left"])
			hold(inputs, 540, 1, 0, ["attack"])
	inputs.sort_custom(func(a: Array, b: Array) -> bool: return int(a[0]) < int(b[0]))
	return data


func hold(inputs: Array, tick: int, duration: int, side: int, keys: Array) -> void:
	inputs.append([tick, side, keys, true])
	inputs.append([tick + duration, side, keys, false])


static func setup_arena_for_case(arena: Node, data: Dictionary) -> Dictionary:
	var random_seed: int = int(data.seed)
	seed(random_seed)
	arena.source_rng.seed = random_seed
	arena.match_seed = random_seed
	arena.arcade_match = false
	arena.diagnostic_mode = true
	arena.stage_motion = false
	arena.mode = 1
	arena.training = bool(data.get("training", false))
	arena.training_profile = ""
	arena.training_opponent_profile = ""
	arena.training_dummy = 0
	arena.training_side = 0
	arena.training_jumps = 4
	arena.training_qi = 300
	arena.training_step_mode = false
	arena.training_camera = 0
	arena.bindings = arena.DEFAULT_BINDINGS.duplicate(true)
	arena.round_config = {"hp": int(data.hp_percent), "time": 99, "boxes": false, "step": false}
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
	var hard_ai: bool = str(data.get("driver", "scripted")) == "hard_ai"
	for side: int in 2:
		arena.fighters[side].x = float(data.positions[side])
		arena.fighters[side].qi = float(data.qi[side])
		if hard_ai:
			if arena.plugins.ai == null:
				return {"error": "Hard AI controller unavailable"}
			controllers.append(arena.plugins.ai.get_script().new())
			var rng := RandomNumberGenerator.new()
			rng.seed = random_seed + side
			rngs.append(rng)
	for side: int in 2:
		arena.fighters[side].face = 1 if arena.fighters[side].x <= arena.fighters[1 - side].x else -1
	arena.minimum_spacing = INF
	return {"controllers": controllers, "rngs": rngs, "hard_ai": hard_ai}


static func accepts_input(arena: Node) -> bool:
	return arena.view == "fight" and arena.round_intro_ticks == 0 and arena.round_over_ticks == 0 \
		and not arena.theater.is_freezing() and arena.freeze_ticks == 0 \
		and (arena.slow_frames == 0 or (arena.slow_frames - 1) % 3 == 0)


func execute_run(arena: Node, data: Dictionary, recording: bool, simulate_pause: bool,
		compare_hashes: Array = [], compare_deltas: Array = [], compare_ai: Array = []) -> Dictionary:
	var ctx: Dictionary = setup_arena_for_case(arena, data)
	if ctx.has("error"):
		return {"code": 2, "error": str(ctx["error"])}
	var controllers: Array = ctx["controllers"]
	var rngs: Array = ctx["rngs"]
	var hard_ai: bool = bool(ctx["hard_ai"])

	var total_ticks: int = int(data.ticks)
	var pause_tick: int = int(data.get("pause_tick", 0)) if simulate_pause else 0
	var pause_frames: int = int(data.get("pause_frames", 0)) if simulate_pause else 0

	var hashes: Array = []
	var field_deltas: Array = []
	var ai_inputs: Array = []
	var prev_fields: Dictionary = {}
	var prev_hash: String = GENESIS_HASH
	var input_index: int = 0

	# Coverage trackers
	var actions: Array[Dictionary] = [{}, {}]
	var super_freeze: Dictionary = {}
	var dash_entries: Array[Array] = []
	var previous_actions: Array[String] = ["", ""]
	var previous_faces: Array[int] = [int(arena.fighters[0].face), int(arena.fighters[1].face)]
	var face_changes: Array[int] = [0, 0]
	var brake_ticks: Array[int] = [0, 0]
	var max_normal_hits: Array[int] = [0, 0]
	var normal_chain_ticks: Array[int] = [0, 0]
	var ground_dash_count: int = 0
	var crossup_dash_count: int = 0
	var air_dash_count: int = 0
	var launch_chase_count: int = 0
	var max_jumps_used: Array[int] = [0, 0]
	var fast_fall_seen: bool = false
	var clash_count: int = 0
	var prev_clash_left: int = 0
	var min_guard_meter: Array[float] = [999.0, 999.0]
	var max_weakened: Array[int] = [0, 0]
	var wall_bounce_seen: bool = false
	var profiles_seen: Array[Dictionary] = [{}, {}]
	var substitution_escapes: int = 0
	var min_hp: Array[float] = [float(arena.fighters[0].hp), float(arena.fighters[1].hp)]
	var max_hp_after_low: Array[float] = [0.0, 0.0]
	var min_qi: Array[float] = [float(arena.fighters[0].qi), float(arena.fighters[1].qi)]
	var max_qi_after_low: Array[float] = [0.0, 0.0]
	var ai_decision_ticks: int = 0
	var pause_verified_frames: int = 0
	var damage_before_pause: float = 0.0
	var damage_after_pause: float = 0.0

	for side: int in 2:
		profiles_seen[side][str(arena.fighters[side].profile_id)] = true

	var mismatch_info: Dictionary = {}

	for tick: int in range(1, total_ticks + 1):
		while input_index < data.inputs.size() and int(data.inputs[input_index][0]) == tick:
			var event: Array = data.inputs[input_index]
			arena.stage3b_capture_input(int(event[1]), event[2], event[3])
			input_index += 1

		var ai_row: Array = []
		if hard_ai and accepts_input(arena):
			ai_decision_ticks += 1
			for side: int in 2:
				var choice: Dictionary = arena.plugins.decide(arena.trace_tick + 1, rngs[side],
					int(data.difficulty), arena.fighters[side], arena.fighters[1 - side],
					arena.shots, arena.stage_data, side, controllers[side])
				if choice.is_empty():
					return {"code": 2, "error": "%s tick %d: Hard AI returned no input for side %d" % [data.id, tick, side + 1]}
				arena.held[side] = choice.hold
				arena.taps[side] = choice.pressed
				ai_row.append([choice.hold.duplicate(), choice.pressed.duplicate()])

		var before_x: Array[float] = [float(arena.fighters[0].x), float(arena.fighters[1].x)]
		var before_stun: Array[int] = [int(arena.fighters[0].stun), int(arena.fighters[1].stun)]
		var before_qi: Array[float] = [float(arena.fighters[0].qi), float(arena.fighters[1].qi)]
		var before_action: Array[String] = [str(arena.fighters[0].action), str(arena.fighters[1].action)]
		var before_trace_tick: int = int(arena.trace_tick)

		arena.core_step(1)

		var state: Dictionary = capture_canonical_state(arena)
		var canonical: String = canonical_encode(state)
		var cur_hash: String = chain_hash(prev_hash, canonical)
		prev_hash = cur_hash

		if recording:
			hashes.append(cur_hash)
			var fields: Dictionary = flatten_state(state)
			var changes: Dictionary = {}
			for field: String in fields:
				if fields[field] != prev_fields.get(field):
					changes[field] = fields[field]
			field_deltas.append(changes)
			prev_fields = fields
			if hard_ai:
				ai_inputs.append(ai_row)
		else:
			hashes.append(cur_hash)
			if not compare_hashes.is_empty() and cur_hash != str(compare_hashes[tick - 1]):
				var expected_fields: Dictionary = reconstruct_expected_fields(compare_deltas, tick)
				var actual_fields: Dictionary = flatten_state(state)
				mismatch_info = {
					"tick": tick,
					"expected_sha256": str(compare_hashes[tick - 1]),
					"actual_sha256": cur_hash,
					"diffs": collect_field_diffs(expected_fields, actual_fields),
				}
				return {
					"code": 1,
					"mismatch": mismatch_info,
					"hashes": hashes,
				}
			if hard_ai and not compare_ai.is_empty() and ai_row != compare_ai[tick - 1]:
				mismatch_info = {
					"tick": tick,
					"expected_sha256": str(compare_hashes[tick - 1]),
					"actual_sha256": cur_hash,
					"diffs": [{"field": "ai_inputs", "expected": JSON.stringify(compare_ai[tick - 1]), "actual": JSON.stringify(ai_row)}],
				}
				return {
					"code": 1,
					"mismatch": mismatch_info,
					"hashes": hashes,
				}

		# Update coverage trackers
		var clash_left: int = int(arena.theater._clash.get("left", 0))
		if clash_left > 0 and prev_clash_left == 0:
			clash_count += 1
		prev_clash_left = clash_left

		var stepped_sim: bool = int(arena.trace_tick) > before_trace_tick
		for side: int in 2:
			var f: RefCounted = arena.fighters[side]
			var act_name: String = str(f.action)
			actions[side][act_name] = int(actions[side].get(act_name, 0)) + 1
			profiles_seen[side][str(f.profile_id)] = true
			if int(f.face) != previous_faces[side]:
				face_changes[side] += 1
				previous_faces[side] = int(f.face)
			if f.sprint_pose is Dictionary and str(f.sprint_pose.get("move_phase", "")) == "stop":
				brake_ticks[side] += 1
			max_normal_hits[side] = maxi(max_normal_hits[side], int(f.normal_hits))
			if stepped_sim and (act_name in ["砍1", "砍2", "砍3", "砍4", "砍5", "砍6"] or before_action[side] == "砍6"):
				normal_chain_ticks[side] += 1
			if act_name == "瞬步" and previous_actions[side] != "瞬步":
				dash_entries.append([tick, side + 1, snappedf(f.y, 0.01), int(f.dash_cross_direction),
					snappedf(f.dash_destination - before_x[side], 0.01)])
				if bool(f.dash_follow_launch) or is_finite(float(f.dash_target_y)):
					launch_chase_count += 1
				elif int(f.dash_cross_direction) != 0:
					crossup_dash_count += 1
				elif float(f.y) < -1.0:
					air_dash_count += 1
				else:
					ground_dash_count += 1
				if before_stun[side] > 0 and before_action[side] in ["被打", "击飞", "击飞_落", "击飞_弹"] \
						and int(f.stun) == 0 and before_qi[side] - float(f.qi) >= 99.0 and int(f.invul) >= 14:
					substitution_escapes += 1
			previous_actions[side] = act_name
			if arena.theater.is_freezing() and act_name in ["必杀", "超必杀"]:
				super_freeze[act_name] = int(super_freeze.get(act_name, 0)) + 1
			max_jumps_used[side] = maxi(max_jumps_used[side], int(f.jumps_used))
			if bool(f.fast_fall):
				fast_fall_seen = true
			min_guard_meter[side] = minf(min_guard_meter[side], float(f.guard_meter))
			max_weakened[side] = maxi(max_weakened[side], int(f.weakened))
			if bool(f.wall_bounce_spent):
				wall_bounce_seen = true
			min_hp[side] = minf(min_hp[side], float(f.hp))
			if min_hp[side] < float(f.hp_max) * 0.5:
				max_hp_after_low[side] = maxf(max_hp_after_low[side], float(f.hp))
			min_qi[side] = minf(min_qi[side], float(f.qi))
			if min_qi[side] < 100.0:
				max_qi_after_low[side] = maxf(max_qi_after_low[side], float(f.qi))

		# G12: Simulate pause at pause_tick, skip simulation for pause_frames, perturb UI/audio, then resume
		if pause_tick > 0 and tick == pause_tick:
			damage_before_pause = float(arena.fighters[0].damage_dealt) + float(arena.fighters[1].damage_dealt)
			var frozen_trace: int = int(arena.trace_tick)
			var frozen_tick_before: int = int(arena.tick)
			var frozen_canonical: String = canonical
			var saved_mix: Array = arena.mix.duplicate()
			arena.go("pause")
			if arena.view != "pause":
				return {"code": 2, "error": "G12 failed to enter pause view"}
			arena.mix = [15, 25, 35]
			arena.selected = mini(2, maxi(0, arena.menu.size() - 1))
			for _pf: int in pause_frames:
				arena.core_step(1)
				if int(arena.trace_tick) != frozen_trace:
					return {"code": 1, "error": "G12 trace_tick mutated during pause"}
				var paused_canonical: String = canonical_encode(capture_canonical_state(arena))
				if paused_canonical != frozen_canonical:
					return {"code": 1, "error": "G12 canonical physics state mutated during pause"}
				pause_verified_frames += 1
			if int(arena.tick) != frozen_tick_before + pause_frames:
				return {"code": 1, "error": "G12 arena.tick did not advance during pause"}
			arena.mix = saved_mix
			arena.resume_match()
			if arena.view != "fight":
				return {"code": 2, "error": "G12 failed to resume fight view"}

	damage_after_pause = float(arena.fighters[0].damage_dealt) + float(arena.fighters[1].damage_dealt) - damage_before_pause

	var coverage: Dictionary = {
		"actions": actions,
		"super_freeze": super_freeze,
		"dash_entries": dash_entries,
		"face_changes": face_changes,
		"brake_ticks": brake_ticks,
		"max_normal_hits": max_normal_hits,
		"normal_chain_ticks": normal_chain_ticks,
		"minimum_spacing": snappedf(arena.minimum_spacing, 0.01) if is_finite(arena.minimum_spacing) else -1.0,
		"ground_dash_count": ground_dash_count,
		"crossup_dash_count": crossup_dash_count,
		"air_dash_count": air_dash_count,
		"launch_chase_count": launch_chase_count,
		"max_jumps_used": max_jumps_used,
		"fast_fall_seen": fast_fall_seen,
		"clash_count": clash_count,
		"min_guard_meter": [snappedf(min_guard_meter[0], 0.01), snappedf(min_guard_meter[1], 0.01)],
		"max_weakened": max_weakened,
		"wall_bounce_seen": wall_bounce_seen,
		"profiles_seen": [profiles_seen[0].keys(), profiles_seen[1].keys()],
		"profile_events_count": arena.profile_events.size(),
		"substitution_escapes": substitution_escapes,
		"min_hp": [snappedf(min_hp[0], 0.01), snappedf(min_hp[1], 0.01)],
		"max_hp_after_low": [snappedf(max_hp_after_low[0], 0.01), snappedf(max_hp_after_low[1], 0.01)],
		"hp_max": [snappedf(float(arena.fighters[0].hp_max), 0.01), snappedf(float(arena.fighters[1].hp_max), 0.01)],
		"min_qi": [snappedf(min_qi[0], 0.01), snappedf(min_qi[1], 0.01)],
		"max_qi_after_low": [snappedf(max_qi_after_low[0], 0.01), snappedf(max_qi_after_low[1], 0.01)],
		"final_qi": [snappedf(float(arena.fighters[0].qi), 0.01), snappedf(float(arena.fighters[1].qi), 0.01)],
		"damage": [snappedf(float(arena.fighters[0].damage_dealt), 0.01), snappedf(float(arena.fighters[1].damage_dealt), 0.01)],
		"max_combo": [int(arena.fighters[0].max_combo), int(arena.fighters[1].max_combo)],
		"match_winner": int(arena.match_winner),
		"trace_tick": int(arena.trace_tick),
		"ai_decision_ticks": ai_decision_ticks,
		"pause_verified_frames": pause_verified_frames,
		"damage_before_pause": snappedf(damage_before_pause, 0.01),
		"damage_after_pause": snappedf(damage_after_pause, 0.01),
	}

	return {
		"code": 0,
		"hashes": hashes,
		"field_deltas": field_deltas,
		"ai_inputs": ai_inputs,
		"final_hash": hashes.back() if not hashes.is_empty() else "",
		"coverage": coverage,
	}


func validate_coverage(id: String, cov: Dictionary) -> Array[String]:
	var errs: Array[String] = []
	var actions: Array = cov["actions"]
	var damage: Array = cov["damage"]
	match id:
		"G1":
			for side: int in 2:
				if int(actions[side].get("走", 0)) < 150:
					errs.append("P%d sprint ticks too low: %d" % [side + 1, int(actions[side].get("走", 0))])
				if int(actions[side].get("站立", 0)) < 50:
					errs.append("P%d idle ticks too low: %d" % [side + 1, int(actions[side].get("站立", 0))])
				if int(cov["face_changes"][side]) < 2:
					errs.append("P%d turnaround count < 2: %d" % [side + 1, int(cov["face_changes"][side])])
				if int(cov["brake_ticks"][side]) < 3:
					errs.append("P%d brake ticks < 3: %d" % [side + 1, int(cov["brake_ticks"][side])])
		"G2":
			for slot: String in ["砍1", "砍2", "砍3", "砍4", "砍5", "砍6"]:
				if int(actions[0].get(slot, 0)) <= 0:
					errs.append("P1 missing normal slot " + slot)
			if int(cov["max_normal_hits"][0]) != 63:
				errs.append("P1 normal_hits bitmask expected 63, got %d" % int(cov["max_normal_hits"][0]))
			if int(cov["normal_chain_ticks"][0]) != 117:
				errs.append("P1 6-hit chain duration expected 117t, got %dt" % int(cov["normal_chain_ticks"][0]))
			if int(cov["max_combo"][0]) < 6:
				errs.append("P1 max_combo < 6: %d" % int(cov["max_combo"][0]))
			var min_sp: float = float(cov["minimum_spacing"])
			if min_sp < 55.9 or min_sp > 56.5:
				errs.append("Pushbox minimum_spacing expected ~56.0, got %.2f" % min_sp)
		"G3":
			if int(cov["ground_dash_count"]) < 1:
				errs.append("G3 missing ground shunpo")
			if int(cov["crossup_dash_count"]) < 1:
				errs.append("G3 missing cross-up dash (绕背)")
			if int(cov["air_dash_count"]) < 1:
				errs.append("G3 missing air dash")
			if int(cov["launch_chase_count"]) < 1:
				errs.append("G3 missing air launch chase (空追)")
		"G4":
			if int(actions[0].get("跳砍", 0)) <= 0:
				errs.append("G4 P1 missing 跳砍")
			if int(actions[0].get("跳招", 0)) <= 0 and int(actions[1].get("跳招", 0)) <= 0:
				errs.append("G4 missing 跳招")
			if int(cov["max_jumps_used"][1]) < 2 and int(cov["max_jumps_used"][0]) < 2:
				errs.append("G4 missing double jump")
			if not bool(cov["fast_fall_seen"]):
				errs.append("G4 missing fast-fall")
			if int(cov["max_combo"][0]) < 2 or float(damage[0]) <= 0.0:
				errs.append("G4 missing air combo contact (max_combo=%d damage=%.1f)" % [int(cov["max_combo"][0]), float(damage[0])])
		"G5":
			var sf: Dictionary = cov["super_freeze"]
			if int(sf.get("必杀", 0)) < 20:
				errs.append("G5 missing 必杀 freeze: %d" % int(sf.get("必杀", 0)))
			if int(sf.get("超必杀", 0)) < 40:
				errs.append("G5 missing 超必杀 freeze: %d" % int(sf.get("超必杀", 0)))
			if float(damage[0]) <= 0.0 or float(damage[1]) <= 0.0:
				errs.append("G5 both supers must deal damage: %s" % JSON.stringify(damage))
		"G6":
			if int(cov["ai_decision_ticks"]) < 200:
				errs.append("G6 Hard AI decision ticks too low: %d" % int(cov["ai_decision_ticks"]))
			if actions[0].size() < 4 or actions[1].size() < 4:
				errs.append("G6 Hard AI action variety too low: [%d, %d]" % [actions[0].size(), actions[1].size()])
			if float(damage[0]) + float(damage[1]) <= 0.0:
				errs.append("G6 Hard AI dealt zero total damage")
		"G7":
			if int(cov["clash_count"]) < 3:
				errs.append("G7 clash_count expected >= 3 (0t, +3t, -3t/projectile), got %d" % int(cov["clash_count"]))
			if float(cov["final_qi"][0]) < 36.0 or float(cov["final_qi"][1]) < 36.0:
				errs.append("G7 clash Qi gain too low: %s" % JSON.stringify(cov["final_qi"]))
		"G8":
			if int(actions[1].get("防御", 0)) < 10:
				errs.append("G8 P2 guard ticks too low: %d" % int(actions[1].get("防御", 0)))
			if float(cov["min_guard_meter"][1]) > 0.01:
				errs.append("G8 P2 guard_meter did not crush to 0: %.2f" % float(cov["min_guard_meter"][1]))
			if int(cov["max_weakened"][1]) < 80:
				errs.append("G8 P2 guard-crush weakened not applied: %d" % int(cov["max_weakened"][1]))
			if not bool(cov["wall_bounce_seen"]):
				errs.append("G8 corner wall bounce did not trigger")
		"G9":
			var p1_forms: Array = cov["profiles_seen"][0]
			var p2_forms: Array = cov["profiles_seen"][1]
			for req: String in ["fy", "fy2"]:
				if req not in p1_forms:
					errs.append("G9 P1 missing profile " + req + " (seen=" + JSON.stringify(p1_forms) + ")")
			for req: String in ["lg", "lg2", "lg3"]:
				if req not in p2_forms:
					errs.append("G9 P2 missing profile " + req + " (seen=" + JSON.stringify(p2_forms) + ")")
			if int(cov["profile_events_count"]) < 3:
				errs.append("G9 profile_events_count < 3: %d" % int(cov["profile_events_count"]))
		"G10":
			if int(cov["substitution_escapes"]) < 2:
				errs.append("G10 substitution_escapes expected >= 2, got %d" % int(cov["substitution_escapes"]))
		"G11":
			if float(damage[0]) < 250.0:
				errs.append("G11 training lethal damage probe too low: %.1f" % float(damage[0]))
			if float(cov["min_hp"][1]) < 1.0 or float(cov["min_hp"][1]) > 5.0:
				errs.append("G11 training immortality HP floor expected in [1.0, 5.0], got %.2f" % float(cov["min_hp"][1]))
			if int(cov["match_winner"]) != -1:
				errs.append("G11 training mode must never end match: match_winner=%d" % int(cov["match_winner"]))
			if float(cov["max_hp_after_low"][1]) < float(cov["hp_max"][1]) - 0.1:
				errs.append("G11 P2 HP failed to auto-regen back to hp_max: %.2f / %.2f" % [float(cov["max_hp_after_low"][1]), float(cov["hp_max"][1])])
			if float(cov["min_qi"][0]) > 50.0 or float(cov["max_qi_after_low"][0]) < 299.9:
				errs.append("G11 P1 Qi failed spend+auto-regen cycle: min=%.2f max_after=%.2f" % [float(cov["min_qi"][0]), float(cov["max_qi_after_low"][0])])
		"G12":
			if int(cov["pause_verified_frames"]) < 45:
				errs.append("G12 pause frames not executed: %d" % int(cov["pause_verified_frames"]))
			if float(cov["damage_before_pause"]) <= 0.0:
				errs.append("G12 no combat damage before tick 200 pause")
			if float(cov["damage_after_pause"]) <= 0.0:
				errs.append("G12 no combat damage after tick 200 resume")
	return errs


func run_case(arena: Node, data: Dictionary, recording: bool) -> Dictionary:
	var id: String = str(data.id)
	var t0: int = Time.get_ticks_msec()
	var is_pause_case: bool = int(data.get("pause_tick", 0)) > 0

	if recording:
		var rec: Dictionary = execute_run(arena, data, true, is_pause_case)
		if int(rec.get("code", 2)) != 0:
			printerr("%s RECORD_ERROR: %s" % [id, str(rec.get("error", "unknown"))])
			return {"id": id, "status": "ERROR", "code": int(rec.get("code", 2)), "error": str(rec.get("error", ""))}

		# For G12, also run an unpaused straight run and assert 100% tick-by-tick hash identity!
		if is_pause_case:
			var straight: Dictionary = execute_run(arena, data, false, false, rec["hashes"], rec["field_deltas"])
			if int(straight.get("code", 2)) != 0:
				var mm: Dictionary = straight.get("mismatch", {})
				printerr("%s PAUSE_EQUIVALENCE_FAIL tick=%d expected=%s actual=%s" % [
					id, int(mm.get("tick", -1)), str(mm.get("expected_sha256", "")), str(mm.get("actual_sha256", ""))
				])
				for d: Dictionary in mm.get("diffs", []):
					printerr("  %s expected=%s actual=%s" % [d["field"], d["expected"], d["actual"]])
				return {"id": id, "status": "PAUSE_MISMATCH", "code": 1, "mismatch": mm}

		var cov_errors: Array[String] = validate_coverage(id, rec["coverage"])
		if not cov_errors.is_empty():
			for msg: String in cov_errors:
				printerr("%s COVERAGE_FAIL: %s" % [id, msg])
			return {"id": id, "status": "COVERAGE_FAIL", "code": 1, "coverage": rec["coverage"], "coverage_errors": cov_errors}

		data["hashes"] = rec["hashes"]
		data["field_deltas"] = rec["field_deltas"]
		data["final_hash"] = rec["final_hash"]
		if str(data.get("driver", "scripted")) == "hard_ai":
			data["ai_inputs"] = rec["ai_inputs"]

		var elapsed_ms: int = Time.get_ticks_msec() - t0
		print("%s RECORDED ticks=%d simulation_ticks=%d final_sha256=%s elapsed_ms=%d coverage_ok=true" % [
			id, int(data.ticks), int(rec["coverage"]["trace_tick"]), str(rec["final_hash"]).substr(0, 16), elapsed_ms
		])
		return {
			"id": id,
			"status": "RECORDED",
			"code": 0,
			"ticks": int(data.ticks),
			"simulation_ticks": int(rec["coverage"]["trace_tick"]),
			"final_hash": str(rec["final_hash"]),
			"expected_final_hash": str(rec["final_hash"]),
			"elapsed_ms": elapsed_ms,
			"coverage": rec["coverage"],
			"coverage_errors": [],
		}
	else:
		var ver: Dictionary = execute_run(arena, data, false, is_pause_case,
			data.hashes, data.field_deltas, data.get("ai_inputs", []))
		var elapsed_ms: int = Time.get_ticks_msec() - t0
		if int(ver.get("code", 2)) != 0:
			var mm: Dictionary = ver.get("mismatch", {})
			if not mm.is_empty():
				printerr("%s MISMATCH tick=%d expected_sha256=%s actual_sha256=%s" % [
					id, int(mm["tick"]), str(mm["expected_sha256"]), str(mm["actual_sha256"])
				])
				for d: Dictionary in mm.get("diffs", []):
					printerr("  %s expected=%s actual=%s" % [d["field"], d["expected"], d["actual"]])
			else:
				printerr("%s VERIFY_ERROR: %s" % [id, str(ver.get("error", "unknown"))])
			return {
				"id": id,
				"status": "MISMATCH" if not mm.is_empty() else "ERROR",
				"code": int(ver.get("code", 1)),
				"ticks": int(data.ticks),
				"expected_final_hash": str(data.get("final_hash", data.hashes.back())),
				"first_mismatch_tick": int(mm.get("tick", -1)),
				"expected_tick_hash": str(mm.get("expected_sha256", "")),
				"actual_tick_hash": str(mm.get("actual_sha256", "")),
				"diffs": mm.get("diffs", []),
				"error": str(ver.get("error", "")),
				"elapsed_ms": elapsed_ms,
			}

		# For G12, ALSO verify unpaused straight run matches recorded golden 100%!
		if is_pause_case:
			var straight: Dictionary = execute_run(arena, data, false, false,
				data.hashes, data.field_deltas, data.get("ai_inputs", []))
			elapsed_ms = Time.get_ticks_msec() - t0
			if int(straight.get("code", 2)) != 0:
				var mm: Dictionary = straight.get("mismatch", {})
				printerr("%s STRAIGHT_VS_PAUSE_MISMATCH tick=%d expected_sha256=%s actual_sha256=%s" % [
					id, int(mm.get("tick", -1)), str(mm.get("expected_sha256", "")), str(mm.get("actual_sha256", ""))
				])
				for d: Dictionary in mm.get("diffs", []):
					printerr("  %s expected=%s actual=%s" % [d["field"], d["expected"], d["actual"]])
				return {
					"id": id,
					"status": "MISMATCH",
					"code": 1,
					"ticks": int(data.ticks),
					"expected_final_hash": str(data.get("final_hash", data.hashes.back())),
					"first_mismatch_tick": int(mm.get("tick", -1)),
					"expected_tick_hash": str(mm.get("expected_sha256", "")),
					"actual_tick_hash": str(mm.get("actual_sha256", "")),
					"diffs": mm.get("diffs", []),
					"error": "Straight run diverged from paused run",
					"elapsed_ms": elapsed_ms,
				}

		var cov_errors: Array[String] = validate_coverage(id, ver["coverage"])
		if not cov_errors.is_empty():
			for msg: String in cov_errors:
				printerr("%s COVERAGE_FAIL: %s" % [id, msg])
			return {
				"id": id,
				"status": "COVERAGE_FAIL",
				"code": 1,
				"ticks": int(data.ticks),
				"final_hash": str(ver["final_hash"]),
				"expected_final_hash": str(data.get("final_hash", data.hashes.back())),
				"coverage": ver["coverage"],
				"coverage_errors": cov_errors,
				"elapsed_ms": elapsed_ms,
			}

		print("%s MATCH ticks=%d simulation_ticks=%d final_sha256=%s elapsed_ms=%d" % [
			id, int(data.ticks), int(ver["coverage"]["trace_tick"]), str(ver["final_hash"]).substr(0, 16), elapsed_ms
		])
		return {
			"id": id,
			"status": "MATCH",
			"code": 0,
			"ticks": int(data.ticks),
			"simulation_ticks": int(ver["coverage"]["trace_tick"]),
			"final_hash": str(ver["final_hash"]),
			"expected_final_hash": str(data.get("final_hash", data.hashes.back())),
			"elapsed_ms": elapsed_ms,
			"coverage": ver["coverage"],
			"coverage_errors": [],
		}


static func read_case(path: String, id: String) -> Dictionary:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		printerr("Cannot read ", path, ": ", error_string(FileAccess.get_open_error()))
		return {}
	var parser := JSON.new()
	var status: Error = parser.parse(file.get_as_text())
	var data: Variant = parser.data
	if status != OK or not data is Dictionary or int(data.get("format", 0)) != FORMAT or str(data.get("id", "")) != id:
		printerr("Invalid golden file ", path, ": ", parser.get_error_message())
		return {}
	var ticks: int = int(data.get("ticks", 0))
	if ticks < 300 or ticks > 1200 or (id == "G6" and ticks != 1200) \
			or not data.get("inputs") is Array or not data.get("hashes") is Array \
			or not data.get("field_deltas") is Array or data.hashes.size() != ticks \
			or data.field_deltas.size() != ticks or (str(data.get("driver", "scripted")) == "hard_ai" \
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


func write_report(path: String, payload: Dictionary) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		printerr("Cannot write report ", path, ": ", error_string(FileAccess.get_open_error()))
		return
	file.store_string(JSON.stringify(payload, "  "))
	file.flush()
