extends SceneTree

const ARENA := preload("res://main.tscn")
const CHORD := ["attack", "jump"]
const SLOTS := ["砍1", "砍2", "砍3", "砍4", "砍5", "砍6", "跳砍", "背身", "砍技2", "招1", "招2", "招3", "必杀", "超必杀", "上必杀"]
var arena
var failures: Array[String] = []

func _initialize() -> void:
	call_deferred("run")

func expect(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
		push_error(message)

func key(code: int, is_down: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.pressed = is_down
	arena._input(event)

func buttons(side: int, actions: Array, is_down: bool) -> void:
	for action in actions:
		key(arena.bindings[side][arena.KEYS.find(action)], is_down)

func reset_pair(left: int, right: int, distance: float = 330.0, stage: int = 0) -> void:
	arena.mode = 1
	arena.arcade_match = false
	arena.chosen = [left, right]
	arena.stage_index = stage
	arena.stage_data = arena.stages[stage]
	arena.round_config = {"hp": 300, "time": 99, "boxes": false, "step": false}
	arena.trace_tick = 0
	arena.tick = 0
	arena.source_rng.seed = 120912
	arena.new_round()
	arena.fighters[0].x = 1280.0
	arena.fighters[1].x = 1280.0 + distance
	arena.taps = [{}, {}]
	arena.go("fight")

func check_awakening(lg: int, bnb: int) -> void:
	for selection in [[lg, bnb], [bnb, lg]]:
		for side in 2:
			reset_pair(selection[0], selection[1], 150.0)
			var f = arena.fighters[side]
			var opponent = arena.fighters[1 - side]
			var original: String = f.profile_id
			f.qi = 299.0
			buttons(side, CHORD, true)
			arena.core_step(1)
			buttons(side, CHORD, false)
			expect(f.awakening_ticks() == 0, "299 Qi rejects the chord")
			reset_pair(selection[0], selection[1], 150.0)
			f = arena.fighters[side]
			opponent = arena.fighters[1 - side]
			f.qi = 300.0
			buttons(side, CHORD, true)
			arena.core_step(7)
			buttons(side, CHORD, false)
			arena.core_step(1)
			expect(f.qi == 300.0 and f.awakening_ticks() == 0, original + " cancelled without Qi charge")
			buttons(side, ["jump"], true)
			arena.core_step(2)
			buttons(side, ["jump"], false)
			buttons(side, ["attack"], true)
			arena.core_step(1)
			buttons(side, ["attack"], false)
			expect(f.action == "跳砍" and f.awakening_ticks() == 0, original + " jump slash remains immediate")
			reset_pair(selection[0], selection[1], 150.0)
			f = arena.fighters[side]
			opponent = arena.fighters[1 - side]
			var before_gap: float = absf(f.x - opponent.x)
			f.qi = 300.0
			buttons(side, CHORD, true)
			arena.core_step(17)
			expect(f.profile_id == original and f.awakening_ticks() == 17 and f.qi == 300.0, original + " 17-tick charge")
			arena.core_step(1)
			buttons(side, CHORD, false)
			expect(f.profile_id == original + "2" and f.qi == 0.0 and f.invul > 0, original + " 18-tick cost and immunity")
			expect(arena.theater.is_freeze_active() and absf(f.x - opponent.x) > before_gap, original + " awakening theater and pushback")
			expect(arena.plugins.vfx != null and not arena.plugins.vfx.stage12_bursts.is_empty(), original + " activation VFX instantiated")
			if original == "lg":
				expect(arena.plugins.vfx.stage12_bursts.back().get("atlas") == "E-vfx-lg2-dragon-pillar",
					"LG2 awakening queues the authored 12-frame dragon pillar")
			expect(f.replay_snapshot().ext.get("active_awakened", false), original + " activation snapshots")
	var fy: int = arena.ids.find("fy")
	for side in 2:
		reset_pair(fy if side == 0 else bnb, fy if side == 1 else bnb, 150.0)
		var f = arena.fighters[side]
		f.qi = 300.0
		buttons(side, CHORD, true)
		arena.core_step(32)
		buttons(side, CHORD, false)
		expect(not f.can_awaken() and f.awakening_ticks() == 0 and f.profile_id == "fy" and f.qi == 300.0,
			"FY rejects manual awakening at 300 Qi on side %d" % side)
		f.hp = 0.0
		arena.core_step(1)
		expect(f.rewound and f.profile_id == "fy2" and f.hp > 0.0, "FY Spring Autumn Cicada revives on side %d" % side)
	print("STAGE12_AWAKENING LG/BNB keyboard awakening and FY revival checked on both sides")

func check_input_devices(bnb: int) -> void:
	reset_pair(bnb, 0)
	var f = arena.fighters[0]
	var attack: int = arena.KEYS.find("attack")
	var jump: int = arena.KEYS.find("jump")
	arena.input_bindings.bind_key(0, attack, KEY_H)
	arena.input_bindings.bind_key(0, jump, KEY_SPACE)
	arena._sync_bindings_from_controller()
	f.qi = 300.0
	expect(arena.awakening_key_label(0) == "H+Space", "remap changes awakening label")
	buttons(0, CHORD, true)
	arena.core_step(18)
	buttons(0, CHORD, false)
	expect(f.profile_id == "bnb2", "remapped chord awakens")
	arena.input_bindings.restore_defaults()
	arena._sync_bindings_from_controller()
	reset_pair(bnb, 0)
	f = arena.fighters[0]
	f.qi = 300.0
	for control in [JOY_BUTTON_X, JOY_BUTTON_A]:
		var event := InputEventJoypadButton.new()
		event.device = 0
		event.button_index = control
		event.pressed = true
		arena._input(event)
	arena.core_step(18)
	expect(f.profile_id == "bnb2", "joypad attack+jump awakens through bindings")
	reset_pair(0, bnb)
	f = arena.fighters[0]
	f.qi = 300.0
	buttons(0, ["attack", "super"], true)
	arena.core_step(1)
	buttons(0, ["attack", "super"], false)
	expect(f.action != "万解" and not f.can_manual_transform(), "Fang Yuan J+I cannot trigger the legacy seal")
	arena.core_step(80)
	expect(f.profile_id == "fy" and f.river_frames == 0 and not f.ext.has("active_awakened"), "Fang Yuan J+I leaves the revival state untouched")
	arena.apply_training_profile(f, "bnb2")
	expect(f.profile_id == "bnb2" and f.guard_meter_max == 215, "training switches across character manifests into BNB2")
	arena.apply_training_profile(f, "fy")
	expect(f.profile_id == "fy", "training can switch back to a legacy character")
	print("STAGE12_INPUT_DEVICES remapped keyboard, joypad, Fang Yuan manual seal rejection and training profile switch")

func check_dragon(lg: int) -> void:
	reset_pair(lg, 0)
	var dragon = arena.fighters[0]
	var foe = arena.fighters[1]
	var base_drain: float = dragon.compute_guard_drain(foe, "砍1", 60.0, 1, false)
	var expected := [
		[1.0, 1.0, 1.0, 180.0, 1.0],
		[1.10, 1.15, 0.90, 210.0, 1.20],
		[1.18, 1.28, 0.78, 240.0, 1.38],
	]
	for profile in 3:
		reset_pair(lg, 0)
		dragon = arena.fighters[0]
		foe = arena.fighters[1]
		if profile == 1:
			dragon.qi = 300.0
			buttons(0, CHORD, true)
			arena.core_step(18)
			buttons(0, CHORD, false)
		if profile == 2:
			dragon.hp = 0.0
			dragon.revive()
		var row: Array = expected[profile]
		expect(is_equal_approx(dragon.get_move_speed_scale(), row[0]), "dragon phase %d movement scale" % profile)
		expect(is_equal_approx(float(dragon.get_combat_config().get("damage_dealt_scale", 1.0)), row[1]), "dragon phase %d damage scale" % profile)
		expect(is_equal_approx(dragon.damage_taken_multiplier(), row[2]), "dragon phase %d damage received" % profile)
		expect(is_equal_approx(dragon.guard_meter_max, row[3]), "dragon phase %d guard max" % profile)
		expect(is_equal_approx(dragon.get_normal_reach_scale(), row[4]), "dragon phase %d normal reach" % profile)
		foe.invul = 0
		foe.play("站立")
		dragon.combo = 0
		dragon.prior_combo.clear()
		var before_hit: float = foe.hp
		foe.take_hit(dragon, {"power": 20.0, "hitType": 1, "slot": "招1"})
		expect(is_equal_approx(before_hit - foe.hp, 20.0 * row[1]), "dragon phase %d real damage dealt" % profile)
		var before_damage: float = dragon.hp
		foe.damage_target(dragon, 14.0)
		expect(is_equal_approx(before_damage - dragon.hp, 14.0 * row[2]), "dragon phase %d real damage received" % profile)
	expect(dragon.profile_id == "lg3" and dragon.hp > 0.0 and dragon.lg_berserk == 480, "dragon independent Sanqi lethal recovery")
	expect(is_equal_approx(dragon.get_normal_height_scale(), 1.18), "Sanqi vertical bounds")
	dragon.invul = 0
	dragon.play("防御")
	dragon.take_hit(foe, {"power": 60.0, "hitType": 1, "slot": "砍1"})
	expect(is_equal_approx(240.0 - dragon.guard_meter, base_drain * 0.75), "Sanqi actual guard drain")
	print("STAGE12_DRAGON active and lethal forms plus guard drain")

func check_moves_and_frost(bnb: int) -> void:
	var action_buttons := {"背身": ["down", "attack"], "砍技2": ["up", "attack"], "招1": ["skill"], "招2": ["down", "skill"],
		"招3": ["up", "skill"], "必杀": ["super"], "超必杀": ["down", "super"], "上必杀": ["up", "super"]}
	reset_pair(bnb, 0, 67.0)
	var f = arena.fighters[0]
	var target = arena.fighters[1]
	var first: Dictionary = f.moves.duplicate(true)
	f.set_form_index(1)
	var second: Dictionary = f.moves.duplicate(true)
	for slot in SLOTS:
		for moves in [first, second]:
			var art: String = "stage5c/" + str(moves[slot].get("effect_atlas", ""))
			var frames: Array = arena.pixel_atlases.get(art, [])
			expect(frames.size() == 12 and frames[0].get_size() == Vector2(512, 512), slot + " uses 12 authored VFX frames")
		for field in ["move_id", "frames", "damage", "reach", "effect_kind", "effect_atlas"]:
			expect(first[slot][field] != second[slot][field], "%s independent %s" % [slot, field])
		for profile in [0, 1]:
			reset_pair(bnb, 0, 67.0)
			f = arena.fighters[0]
			if profile > 0:
				f.set_form_index(profile)
			f.qi = 300.0
			var expected: Dictionary = first[slot] if profile == 0 else second[slot]
			if action_buttons.has(slot):
				buttons(0, action_buttons[slot], true)
				arena.core_step(1)
				buttons(0, action_buttons[slot], false)
			else:
				expect(f.act(slot, -1.0, true), "%s playable %s" % [f.profile_id, slot])
			expect(f.move.get("move_id") == expected.move_id, "actual move profile %s" % expected.move_id)
			arena.core_step(int(expected.frames) + 12)
	reset_pair(bnb, 0, 67.0)
	f = arena.fighters[0]
	target = arena.fighters[1]
	for i in 3:
		target.invul = 0
		expect(target.take_hit(f, {"power": 8.0, "hitType": 1, "slot": "砍1"}), "frost hit %d" % i)
		expect(int(target.ext.get("frost_stacks", 0)) == i + 1, "frost layer %d" % i)
	var saved: Dictionary = target.replay_snapshot()
	expect(saved.ext.frozen_ticks == 32 and saved.ext.frost_stacks == 3, "frost snapshot stores freeze")
	var old_x: float = target.x
	for frame in 30:
		if int(target.ext.get("frozen_ticks", 0)) <= 27:
			break
		arena.core_step(1)
	expect(target.x == old_x and target.ext.frozen_ticks == 27 and saved.ext.frozen_ticks == 32, "freeze immobilizes and snapshot is detached")
	var hp: float = target.hp
	target.invul = 0
	target.take_hit(f, {"power": 20.0, "hitType": 3, "slot": "砍6"})
	expect(hp - target.hp > 50.0 and not target.ext.has("frost_stacks") and not target.ext.has("frozen_ticks"), "heavy hit shatters for extra damage and clears state")
	var runs: Array[Dictionary] = []
	for replay in 2:
		reset_pair(bnb, 0, 605.0)
		f = arena.fighters[0]
		target = arena.fighters[1]
		f.set_form_index(1)
		buttons(0, ["skill"], true)
		arena.core_step(1)
		buttons(0, ["skill"], false)
		arena.core_step(18)
		expect(int(target.ext.get("frozen_ticks", 0)) in range(28, 39) and int(target.ext.get("frost_stacks", 0)) == 3,
			"Cold Eye direct freeze at range from neutral")
		runs.append(target.replay_snapshot())
	expect(runs[0] == runs[1], "duplicate Cold Eye runs produce identical fighter snapshots")
	for profile in [0, 1]:
		reset_pair(bnb, 0)
		f = arena.fighters[0]
		f.set_form_index(profile)
		f.hp = 0
		arena.core_step(1)
		expect(f.hp == 0 and arena.view == "result" and f.form_index == profile, "BNB normal KO from form %d" % profile)
	print("STAGE12_BNB two distinct move sets, frozen snapshot, shatter, clean KO")

func check_selection_and_platform(bnb: int) -> void:
	reset_pair(bnb, bnb)
	var select = arena.ui_router.select_view
	arena.go("select")
	select.cursors = [2, 2]
	for code in [KEY_J, KEY_1, KEY_J, KEY_1]:
		key(code, true)
		key(code, false)
	expect(arena.select_heroes == [2, 2] and select.phases == [select.READY, select.READY], "24-slot independent same-cell selection")
	arena.begin_match()
	expect(arena.chosen == [bnb, bnb], "third-character mirror launches")
	arena.go("select")
	select.reset(arena, arena.ui_router)
	select.cursors = [2, arena.ui_router.random_grid_slot()]
	for code in [KEY_J, KEY_1, KEY_J, KEY_1]:
		key(code, true)
		key(code, false)
	expect(int(arena.select_heroes[1]) == arena.ui_router.get_roster().size(), "random grid cell reaches random selection")
	arena.begin_match()
	expect(int(arena.chosen[1]) in range(arena.ids.size()), "random resolves to an available fighter")
	var stages: Array = arena.stages
	var platform_stage: int = stages.find_custom(func(entry): return entry.id == "zhenyang_feige")
	expect(platform_stage >= 0, "platform stage in stage list")
	if platform_stage < 0:
		return
	reset_pair(bnb, 0, 330.0, platform_stage)
	var f = arena.fighters[0]
	expect(not f.platforms.is_empty(), "platform surfaces loaded")
	if f.platforms.is_empty():
		return
	var surface: Dictionary = f.platforms[0]
	f.x = (float(surface.x_min) + float(surface.x_max)) / 2.0
	f.y = float(surface.y_offset) - 32.0
	f.vy = 8.0
	f.play("落")
	arena.core_step(12)
	expect(not f.support_platform.is_empty(), "fall onto one-way platform")
	buttons(0, ["down", "jump"], true)
	arena.core_step(1)
	buttons(0, ["down", "jump"], false)
	expect(f.support_platform.is_empty() and f.platform_drop_ticks > 0, "down+jump drops through")
	f.support = 100.0
	f.assist = 0
	buttons(0, ["assist"], true)
	arena.core_step(1)
	buttons(0, ["assist"], false)
	expect(not arena.allies.is_empty() and f.support < 100.0, "white-ice assist summons")
	print("STAGE12_SELECT same-cell fighters, stage landing, platform drop and assist")

func ai_probe(bnb: int, lg: int) -> void:
	reset_pair(bnb, lg, 350.0)
	var controllers := [arena.plugins.ai.get_script().new(), arena.plugins.ai.get_script().new()]
	var steps := 0
	var frames := 0
	while steps < 1800 and frames < 4800:
		frames += 1
		for side in 2:
			var decision: Dictionary = arena.plugins.decide(arena.trace_tick + 1, arena.source_rng, 4, arena.fighters[side], arena.fighters[1 - side], arena.shots, arena.stage_data, side, controllers[side])
			arena.held[side] = decision.hold
			arena.taps[side] = decision.pressed
		var before: int = arena.trace_tick
		arena.core_step(1)
		steps += arena.trace_tick - before
		if arena.view == "result":
			reset_pair(bnb, lg, 350.0)
			for controller in controllers:
				controller.reset()
	expect(arena.fighters.size() == 2 and steps == 1800, "AI battle advanced 1800 simulation ticks")
	print("STAGE12_AI physics_frames=", frames, " simulation_ticks=", steps)

func run() -> void:
	arena = ARENA.instantiate()
	root.add_child(arena)
	arena.set_physics_process(false)
	arena.diagnostic_mode = true
	arena.arcade_match = false
	expect(arena.bindings[0][arena.KEYS.find("attack")] == KEY_J and KEY_J == 74, "default P1 attack is J")
	expect(arena.awakening_key_label(0) == "J+K" and arena.awakening_key_label(1) == "1+2", "default HUD labels")
	var bnb: int = arena.ids.find("bnb")
	var lg: int = arena.ids.find("lg")
	expect(bnb >= 0 and lg >= 0, "roster discovers BNB and LG")
	if bnb >= 0 and lg >= 0:
		check_awakening(lg, bnb)
		check_input_devices(bnb)
		check_dragon(lg)
		check_moves_and_frost(bnb)
		check_selection_and_platform(bnb)
		ai_probe(bnb, lg)
	print("STAGE12_BAININGBING_%s failures=%d" % ["PASS" if failures.is_empty() else "FAIL", failures.size()])
	quit(int(not failures.is_empty()))
