extends SceneTree
## Stage 8 W3 Hard Proof:
## Zero-core-modification 3rd fighter archetype extensibility + regression & bugfix assertions.
## Loads `res://data/fighters/_archetype_test/manifest.json` (4-segment normal chain,
## 3-stage transform chain, custom gauge, custom counter, custom AI tags/params)
## and verifies locomotion, 4-hit fixed-beat combo, skills, hurt/parry, multi-stage transform,
## replay_snapshot(ext), deterministic AI, lg_berserk=480, reset_transient, pose div-by-0 guard,
## and lg2 42px air-chase blind-spot elimination.

const FighterScript = preload("res://fighter.gd")
const FighterRegistryScript = preload("res://scripts/fighter_manifest/fighter_registry.gd")
const BattlePluginsScript = preload("res://scripts/battle/battle_plugins.gd")
const ARCHETYPE_MANIFEST_PATH := "res://data/fighters/_archetype_test/manifest.json"

var failures: Array[String] = []


func _initialize() -> void:
	call_deferred("run")


func expect(ok: bool, msg: String) -> void:
	if not ok:
		failures.append(msg)
		push_error("STAGE8_W3_FAIL: " + msg)


func run() -> void:
	check_registry_and_manifests()
	check_archetype_locomotion()
	check_archetype_4hit_rhythm_and_chain()
	check_archetype_skills_hurt_parry_gauge()
	check_archetype_multistage_transform_and_snapshot()
	check_archetype_ai_determinism()
	check_bugfixes_and_live_arena()
	if failures.is_empty():
		print("STAGE8_MANIFEST_EXTENSIBILITY_PASS")
	else:
		printerr("STAGE8_MANIFEST_EXTENSIBILITY_FAIL count=", failures.size())
	quit(int(not failures.is_empty()))


func _stage5c_movement() -> Dictionary:
	return {
		"stage4d": true,
		"stage5a": true,
		"stage5b": true,
		"stage5c": true,
		"ground_velocity_world": 24.0,
		"ground_back_velocity_world": 24.0,
		"run_accel_ticks": 2,
		"dash": 480.0,
		"air_dash": 440.0,
		"ghost_step": 500.0,
		"dash_stamina_cost": 20.0,
		"dash_travel_ticks": 4,
		"dash_total_ticks": 4,
		"dash_invul_ticks": 14,
		"dash_pass_through_ticks": 14,
		"dash_cancel_tick": 3,
		"max_air_jumps": 1,
		"max_air_dashes": 1,
		"world_top": -520.0,
		"pushbox_half_width": 28.0,
		"pushbox_height": 125.0,
		"jump_velocity_world": -25.5,
		"double_jump_velocity_world": -23.0,
		"jump_run_velocity": 21.0,
		"air_steering_speed": 8.2,
		"air_steering_accel": 0.85,
		"jump_ascent_accel": 1.65,
		"jump_apex_accel": 0.82,
		"jump_descent_accel": 2.35,
		"fast_fall_velocity": 22.0,
		"jump_start_ticks": 1,
		"landing_recovery_ticks": 0,
		"hit_landing_recovery_ticks": 0,
		"normal_chain_buffer_ticks": 10,
		"normal_chain_reset_ticks": 12,
		"same_move_lock_ticks": 45,
		"combo_scaling_step": 0.06,
		"combo_scaling_floor": 0.4,
		"combo_scaling_reset_ticks": 90,
		"juggle_max_hits": 6,
		"juggle_reset_ticks": 40,
		"juggle_gravity_scale": 1.08,
		"juggle_gravity_step": 1.08,
		"juggle_gravity_cap": 1.6,
		"juggle_hitstun_decay": 0.82,
		"juggle_hitstun_floor": 8,
		"juggle_launch_decay": 0.9,
		"air_hitstun_scale": 1.15,
		"air_recovery_ticks": 12,
		"throw_range": 96.0,
		"defense_hp_chip_rate": 0.05,
		"defense_stamina_rate": 0.35,
		"steel_hurt_rate": 0.65,
		"river_parry_reflect_multiplier": 1.3,
	}


func _make_archetype(start_x: float = 1000.0) -> RefCounted:
	var f = FighterScript.new(2, [], start_x, {}, {}, "_archetype_test", ARCHETYPE_MANIFEST_PATH)
	f.movement = _stage5c_movement()
	f.world_top = float(f.movement.world_top)
	f.pushbox_half_width = float(f.movement.pushbox_half_width)
	f.left_edge = 0.0
	f.right_edge = 4400.0
	return f


func check_registry_and_manifests() -> void:
	var reg = FighterRegistryScript.shared()
	var fy_m = reg.get_manifest("fy")
	var lg_m = reg.get_manifest("lg")
	var arch_m = reg.load_manifest_from_path(ARCHETYPE_MANIFEST_PATH)
	expect(fy_m != null and fy_m.is_valid() and fy_m.form_count() == 2, "fy manifest valid with 2 forms")
	expect(lg_m != null and lg_m.is_valid() and lg_m.form_count() == 3, "lg manifest valid with 3 forms")
	expect(arch_m != null and arch_m.is_valid() and arch_m.form_count() == 3, "_archetype_test manifest valid with 3 forms")
	expect(arch_m.get_normal_chain() == ["砍1", "砍2", "砍3", "砍4"], "_archetype_test declares 4-hit normal chain")
	expect(reg.resolve_locomotion_family("lg2") == "lg", "lg2 resolves locomotion_family=lg")
	expect(reg.resolve_locomotion_family("_archetype_test_2") == "_archetype_test", "3rd archetype resolves own locomotion_family")
	expect(reg.resolve_peak_cell("lg2", 3, 6) == 7 and reg.resolve_peak_cell("lg2", 6, 6) == 9, "lg2 peak_cell data-driven 7/9")
	expect(reg.resolve_peak_cell("_archetype_test", 2, 4) == 8 and reg.resolve_peak_cell("_archetype_test", 4, 4) == 10, "3rd archetype peak_cell data-driven 8/10")
	print("STAGE8_W3_MANIFESTS fy=2forms lg=3forms _archetype_test=3forms/4normals")


func check_archetype_locomotion() -> void:
	var a = _make_archetype(1200.0)
	var b = _make_archetype(1800.0)
	var x0: float = a.x
	for _i in 6:
		a.update_input(b, {"right": true}, {})
		a.advance(b)
	expect(a.x > x0 + 50.0 and a.face == 1 and a.action == "走", "3rd archetype sprints right cleanly")
	expect(a.sprint_pose.get("fallback_atlas_id", "") == "E-_archetype_test-run", "3rd archetype locomotion never falls back to fy/lg")
	var x1: float = a.x
	for _i in 6:
		a.update_input(b, {"left": true}, {})
		a.advance(b)
	expect(a.x < x1 - 40.0 and a.face == -1, "3rd archetype reverses sprint left cleanly")
	print("STAGE8_W3_LOCOMOTION dx_right=", snappedf(x1 - x0, 0.1), " family=", a.get_locomotion_family())


func check_archetype_4hit_rhythm_and_chain() -> void:
	var results := []
	for interval in [1, 15]:
		var a = _make_archetype(1000.0)
		var b = _make_archetype(1900.0)
		expect(a.get_normal_slots() == ["砍1", "砍2", "砍3", "砍4"], "Fighter uses 4-slot normal chain from manifest")
		expect(a.act("砍1"), "3rd archetype starts 砍1")
		var beats := []
		var seen_slots := [a.action]
		var last_t := 0
		for t in range(1, 200):
			var prev: String = str(a.action)
			a.move_clean_contact = true
			a.update_input(b, {}, {"attack": true} if t % interval == 0 else {})
			a.advance(b)
			if a.action != prev:
				beats.append(t - last_t)
				last_t = t
				if a.action == "站立":
					break
				seen_slots.append(a.action)
		expect(seen_slots == ["砍1", "砍2", "砍3", "砍4"], "4-hit chain played exact 4 slots: " + str(seen_slots))
		expect(beats == [15, 15, 16, 32], "4-hit chain beats match manifest [15,15,16,32], got " + str(beats))
		results.append(beats)
	expect(results[0] == results[1], "4-hit chain 60Hz == 4Hz fixed rhythm")
	# Ensure buffering past 砍4 is rejected cleanly.
	var c = _make_archetype(1000.0)
	expect(c.act("砍4", 0.0, true), "Can start finisher 砍4")
	expect(c.next_normal_slot() == "", "No next normal slot after 砍4")
	expect(not c.rhythm.buffer_normal_input(c.rhythm_id, 10, "砍5"), "Buffer rejects past 4-slot limit")
	print("STAGE8_W3_4HIT_CHAIN 60Hz=", results[0], " 4Hz=", results[1])


func check_archetype_skills_hurt_parry_gauge() -> void:
	var a = _make_archetype(1000.0)
	var b = _make_archetype(1080.0)
	a.qi = 300.0
	b.qi = 300.0

	# Custom skill U (招1)
	expect(a.act("招1"), "3rd archetype casts 招1")
	expect(a.move.get("move_id", "") == "arch.u" and is_equal_approx(float(a.move.get("bolt_speed", 0.0)), 18.0), "Custom skill parameters loaded from manifest")
	var saw_strike := false
	for _t in 35:
		a.advance(b)
		for fx in a.signal_fx:
			if fx[0] == "strike":
				saw_strike = true
		a.signal_fx.clear()
		if a.action == "站立":
			break
	expect(saw_strike and a.action == "站立", "招1 emitted strike and recovered to idle")

	# Custom super SI (超必杀)
	a.qi = 300.0
	var qi_before: float = a.qi
	expect(a.act("超必杀"), "3rd archetype casts 超必杀")
	expect(a.qi == qi_before - 300.0 and a.move.get("move_id", "") == "arch.si", "超必杀 spent 300 Qi and used arch.si")
	a.play("站立")

	# Custom gauge gain on clean hit + receiving hit
	var gauge_before: float = float(a.ext.get("gauges", {}).get("focus_charge", 0.0))
	var hit_ok: bool = b.take_hit(a, {"power": 40.0, "hitType": 1, "slot": "砍1"})
	expect(hit_ok and b.hp < b.hp_max and b.stun > 0, "3rd archetype target takes hit and enters hitstun")
	var gauge_after: float = float(a.ext.get("gauges", {}).get("focus_charge", 0.0))
	expect(is_equal_approx(gauge_after - gauge_before, 15.0), "Custom focus_charge gauge gained +15 on normal hit")

	# Custom counter parry (招2)
	b.stun = 0
	b.invul = 0
	b.play("站立")
	expect(b.act("招2"), "3rd archetype starts 招2 counter")
	b.elapsed = 5
	expect(b.parry_open(), "3rd archetype counter parry window is open")
	var a_hp_before: float = a.hp
	var parried: bool = b.take_hit(a, {"power": 50.0, "hitType": 2, "slot": "砍3"}, false)
	expect(parried and b.parry_count == 1 and a.hp < a_hp_before and a.stun >= 36, "3rd archetype counter parry reflected melee attack")
	var saw_label := false
	for fx in b.signal_fx:
		if fx[0] == "hit" and fx[1] == "镜反":
			saw_label = true
	expect(saw_label, "3rd archetype emitted manifest-configured parry hit_label '镜反'")
	print("STAGE8_W3_COMBAT gauge=", gauge_before, "->", gauge_after, " parry_count=", b.parry_count)


func check_archetype_multistage_transform_and_snapshot() -> void:
	var a = _make_archetype(1000.0)
	var b = _make_archetype(1200.0)
	# Dirty transient state before transform to verify reset_transient()
	a.combo = 4
	a.combo_time = 60
	a.guard_meter = 25.0
	a.normal_previous = "砍2"
	a.hit_shake_ticks = 5
	a.hit_shake_amp = 4.0

	# Form 0 -> Form 1 (manual)
	a.transform_now()
	expect(a.form_index == 1 and a.profile_id == "_archetype_test_2" and a.transformed, "Manual transform 0 -> 1 succeeded")
	expect(a.moves["砍4"].get("name", "") == "太白斩星" and int(a.moves["砍4"].get("damage", 0)) == 78, "Form 1 move override applied")
	expect(a.combo == 0 and is_equal_approx(a.guard_meter, a.guard_meter_max) and is_equal_approx(a.guard_meter_max, 180.0) and a.normal_previous == "" and a.hit_shake_ticks == 0,
		"reset_transient() cleared combo/guard_meter/normal_previous/hit_shake on transform")

	# Form 1 -> Form 2 (manual again! Proves arbitrary N-stage chain without form!=0 lock)
	a.transform_now()
	expect(a.form_index == 2 and a.profile_id == "_archetype_test_3", "Manual transform 1 -> 2 succeeded (no form!=0 lock)")
	expect(int(a.ext.get("phase_timer", 0)) == 240, "Form 2 initialized 240-tick phase_timer in ext")
	expect(is_equal_approx(a.damage_taken_multiplier(), 0.8), "Form 2 damage_taken_multiplier=0.8")

	# Snapshot determinism including ext
	var snap1: Dictionary = a.replay_snapshot()
	expect(snap1.has("ext") and int(snap1.ext.get("form_index", -1)) == 2 and int(snap1.ext.get("phase_timer", -1)) == 240,
		"replay_snapshot() includes ext dictionary")

	# Advance to exhaustion
	for _t in 240:
		a.advance(b)
	expect(a.is_exhausted() and is_equal_approx(a.hp, 1.0) and a.stun >= 59, "Form 2 timer expiry triggers exhaustion cleanly")

	# Also verify HP revive chain (0 -> 1 via revive_hp_threshold=0.25)
	var r = _make_archetype(1000.0)
	r.hp = r.hp_max * 0.20
	r.revive()
	expect(r.form_index == 1 and r.profile_id == "_archetype_test_2" and is_equal_approx(r.hp, r.hp_max * 0.55),
		"Generic HP threshold revive 0 -> 1 succeeded")
	print("STAGE8_W3_TRANSFORM forms=0->1->2 exhausted=", a.is_exhausted(), " revive_hp=", r.hp)


func check_archetype_ai_determinism() -> void:
	var plugins = BattlePluginsScript.new()
	plugins.load_optional()
	expect(plugins.ai != null, "BattlePlugins loaded fighter_ai.gd")
	var ai1 = plugins.ai.get_script().new()
	var ai2 = plugins.ai.get_script().new()
	var stage := {"left": 0.0, "right": 4400.0, "ground": 555.0}

	var rng1 := RandomNumberGenerator.new()
	var rng2 := RandomNumberGenerator.new()
	rng1.seed = 20261208
	rng2.seed = 20261208

	var a1 = _make_archetype(1400.0)
	var b1 = _make_archetype(1580.0)
	var a2 = _make_archetype(1400.0)
	var b2 = _make_archetype(1580.0)
	a1.qi = 150.0
	a2.qi = 150.0

	var actions_seen := 0
	for tick in range(1, 121):
		var d1: Dictionary = plugins.decide(tick, rng1, 4, a1, b1, [], stage, 0, ai1)
		var d2: Dictionary = plugins.decide(tick, rng2, 4, a2, b2, [], stage, 0, ai2)
		expect(not d1.is_empty() and d1 == d2, "AI decision deterministic at tick %d" % tick)
		a1.update_input(b1, d1.hold, d1.pressed)
		a1.advance(b1)
		a2.update_input(b2, d2.hold, d2.pressed)
		a2.advance(b2)
		if a1.action != "站立":
			actions_seen += 1
	expect(var_to_str(a1.replay_snapshot()) == var_to_str(a2.replay_snapshot()), "Two 3rd-archetype AI runs produce bit-exact replay_snapshot")
	expect(actions_seen > 0, "3rd-archetype AI actively moved/attacked")

	# Verify exhausted AI lockout via manifest/ext state
	a1.ext["exhausted"] = true
	var d_ex: Dictionary = plugins.decide(200, rng1, 4, a1, b1, [], stage, 0, ai1)
	expect(plugins.ai_debug_action == "exhausted_lockout" and not d_ex.pressed.values().has(true),
		"AI respects generic exhausted state from ext")
	print("STAGE8_W3_AI ticks=120 active_ticks=", actions_seen, " deterministic=true")


func check_bugfixes_and_live_arena() -> void:
	var arena = load("res://main.tscn").instantiate()
	root.add_child(arena)
	arena.set_physics_process(false)
	arena.diagnostic_mode = true
	arena.mode = 1

	# 1. Unified lg_berserk_ticks = 480 default truth (even when movement omits lg_berserk_ticks)
	arena.chosen = [1, 0]
	var pair_lg: Array = arena.core_setup(300)
	var lg = pair_lg[0]
	lg.movement = lg.movement.duplicate()
	lg.movement.erase("lg_berserk_ticks")
	lg.hp = lg.hp_max * 0.10
	lg.revive()
	expect(lg.profile_id == "lg3" and lg.lg_berserk == 480, "Unified default lg_berserk_ticks == 480, got %d" % lg.lg_berserk)

	# 2. pose_resolver.gd:78 division-by-zero protection
	arena.chosen = [0, 1]
	var pair_pose: Array = arena.core_setup(300)
	var fy = pair_pose[0]
	fy.action = "砍1"
	fy.move = {"frames": 0}
	fy.elapsed = 3
	var pose_str := str(arena.pose.fighter_pose(fy))
	expect(pose_str != "", "pose_resolver.fighter_pose safely handles frames=0 without div-by-zero: " + pose_str)

	# 3. lg2 air-chase stop distance == 42px AND eliminates 5px reverse_arc whiff blind spot!
	arena.chosen = [1, 0]
	var pair_chase: Array = arena.core_setup(220)
	var lg2 = pair_chase[0]
	var target = pair_chase[1]
	arena.battle_qa.test_profile(lg2, "lg2")
	expect(is_equal_approx(lg2.get_air_chase_stop_dist(), 42.0), "lg2 manifest air_chase_stop_dist == 42.0")
	target.y = -140.0
	target.stun = 40
	target.flight_age = 1
	target.action = "击飞"
	lg2.combo = 1
	lg2.combo_time = 30
	var target_x_at_start: float = target.x
	arena.taps = [{"dash": true}, {}]
	arena.held = [{}, {}]
	arena.core_step(1)
	arena.taps = [{}, {}]
	arena.core_step(2)
	var expected_x: float = target_x_at_start - 42.0
	expect(lg2.dash_remaining == 1 and lg2.dash_cancel_open() and is_equal_approx(lg2.x, expected_x),
		"lg2 air chase lands at 42px stop distance (got %.2f, expected %.2f)" % [lg2.x, expected_x])

	# Full live launch-chase combo: lg2 砍6 -> L air chase -> 跳砍 (reverse_arc) MUST connect!
	arena.chosen = [1, 0]
	var pair_live: Array = arena.core_setup(100)
	var lg2_live = pair_live[0]
	var foe_live = pair_live[1]
	arena.battle_qa.test_profile(lg2_live, "lg2")
	expect(lg2_live.act("砍6"), "lg2 starts 砍6 launch finisher")
	for _t in 24:
		arena.taps = [{}, {}]
		arena.held = [{}, {}]
		arena.core_step(1)
		if foe_live.action == "击飞":
			break
	while arena.freeze_ticks > 0:
		arena.taps = [{}, {}]
		arena.core_step(1)
	arena.taps = [{"dash": true}, {}]
	arena.core_step(1)
	for _t in 8:
		if lg2_live.dash_cancel_open():
			break
		arena.taps = [{}, {}]
		arena.core_step(1)
	expect(lg2_live.dash_cancel_open() and absf(foe_live.x - lg2_live.x) <= 45.0,
		"lg2 live launch-chase arrives within 42px window (sep=%.2f)" % absf(foe_live.x - lg2_live.x))
	var hp_before: float = foe_live.hp
	arena.taps = [{"attack": true}, {}]
	arena.core_step(1)
	expect(lg2_live.action == "跳砍", "lg2 live launch-chase cancels into 跳砍")
	arena.taps = [{}, {}]
	for _t in 18:
		arena.core_step(1)
		if lg2_live.combo >= 2:
			break
	expect(lg2_live.combo == 2 and foe_live.hp < hp_before,
		"lg2 live launch-chase 跳砍 (reverse_arc) connects with zero 5px blind spot (combo=%d)" % lg2_live.combo)

	for player in arena.impact_audio.voices + arena.impact_audio.speech + [arena.impact_audio.bgm_player]:
		player.stop()
	arena.queue_free()
	await process_frame
	print("STAGE8_W3_BUGFIXES lg_berserk=480 pose_div0_safe=true lg2_chase_42px_hit=true")
