extends RefCounted

const HIT_SCRIPT = "res://scripts/battle/hit_feedback.gd"
const VFX_SCRIPT = "res://scripts/battle/vfx_renderer.gd"
const AI_SCRIPT = "res://scripts/battle/fighter_ai.gd"
const HIT_CONFIG = "res://data/config/hit-feel.json"
const LEGACY_BALANCE_CONFIG = "res://data/config/replay-v11-balance.json"
const BALANCE_CONFIG = "res://data/config/frame-balance-patch.json"
const STAGE4D_MOVEMENT = {
	"dash": 310, "air_dash": 270, "ghost_step": 340, "world_top": -520,
	"dash_cancel_tick": 4, "dash_travel_ticks": 5, "dash_total_ticks": 6,
	"dash_pass_through_ticks": 10, "dash_invul_ticks": 12,
	"jump_velocity_world": -25.5, "jump_run_velocity": 8.8, "air_steering_speed": 8.2,
	"air_steering_accel": 0.85, "jump_ascent_accel": 1.65, "jump_apex_accel": 0.82,
	"jump_descent_accel": 2.35, "fast_fall_velocity": 22.0, "landing_recovery_ticks": 0,
	"hit_landing_recovery_ticks": 0, "normal_chain_buffer_ticks": 6, "lg_berserk_ticks": 480,
}

var hit_feedback
var vfx
var ai
var hit_config: Dictionary = {}
var original_moves: Dictionary = {}
var original_profiles: Dictionary = {}
var replay_v8_moves: Dictionary = {}
var replay_v8_profiles: Dictionary = {}
var replay_v8_combat: Dictionary = {}
var ai_debug_action := ""

func load_optional() -> void:
	hit_config = load_json(HIT_CONFIG)
	hit_feedback = load_slot(HIT_SCRIPT, {"setup": 1, "compute_hit_response": 4})
	if hit_feedback != null:
		hit_feedback.setup(hit_config.duplicate(true))
	vfx = load_slot(VFX_SCRIPT, {"reset": 0, "on_cast_start": 1, "on_hit_confirm": 1,
		"step": 1, "draw_back": 2, "draw_front": 2})
	ai = load_slot(AI_SCRIPT, {"reset": 0, "decide": 1})

func load_slot(path: String, contract: Dictionary):
	if not ResourceLoader.exists(path):
		return null
	var script = ResourceLoader.load(path)
	if script is Script and script.can_instantiate():
		var methods := {}
		for method in script.get_script_method_list():
			methods[method.name] = method.args.size()
		if contract.keys().all(func(name): return methods.get(name, -1) == contract[name]):
			var module = script.new()
			if module is RefCounted:
				return module
			if module is Node:
				module.free()
	push_warning("Stage 4C 插槽回退，签名不符：" + path)
	return null

func load_json(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var data = JSON.parse_string(FileAccess.get_file_as_string(path))
	if data is Dictionary:
		return data
	push_warning("Stage 4C 需要 JSON 对象：" + path)
	return {}

func reset() -> void:
	if vfx != null:
		vfx.reset()
	if ai != null:
		ai.reset()
	ai_debug_action = ""

func hit_response(tier: Array, guard: bool, parry: bool, contact: Dictionary,
		feedback: Dictionary, legacy_rules: int) -> Dictionary:
	var soften: bool = contact.has("combo_peak") and not contact.combo_peak and not guard
	var severity := int(tier[0])
	var freeze := 3 if severity <= 4 else (5 if severity <= 5 else (7 if severity <= 8 else 9))
	if guard: freeze = 3
	if parry: freeze = 9
	var response := {
		"freeze_ticks": severity + severity if legacy_rules in [5,6,7] else freeze,
		"shake": float(tier[1]) * (float(feedback.combo_shake) if soften else 1.0),
		"flash_ticks": roundi(float(tier[2]) * (float(feedback.combo_flash) if soften else 1.0)),
		"flash_alpha": float(tier[3]) * (float(feedback.combo_alpha) if soften else 1.0),
		"tint_frames": int(tier[4]),
		"slow_frames": 18 if legacy_rules in [5,6,7] and severity == 18 else 0,
		"hit_shake_target": 0 if legacy_rules in [5,6,7] else (2 if guard else 3),
	}
	if hit_feedback != null and legacy_rules in [0,8]:
		var override = hit_feedback.compute_hit_response(tier.duplicate(), guard, parry, bool(contact.get("combo_peak", false)))
		if override is Dictionary:
			for field in response:
				var value = override.get(field)
				if (value is int or value is float) and is_finite(float(value)):
					response[field] = int(value) if response[field] is int else float(value)
	return response

func decide(tick: int, rng: RandomNumberGenerator, difficulty: int,
		actor, enemy, shots: Array, stage: Dictionary, side: int = 1, controller = null) -> Dictionary:
	var state := {"tick": tick, "rng_roll": rng.randf(), "difficulty": difficulty,
		"self": snapshot_fighter(actor), "enemy": snapshot_fighter(enemy),
		"active_shots": shots.map(snapshot_shot),
		"stage_bounds": {"left": stage.left, "right": stage.right, "ground": stage.ground}}
	state.self["side"] = side
	state.enemy["side"] = 1-side
	make_read_only(state)
	var decision = (ai if controller == null else controller).decide(state)
	if not decision is Dictionary or not decision.get("hold") is Dictionary or not decision.get("pressed") is Dictionary:
		ai_debug_action = ""
		return {}
	ai_debug_action = str(decision.get("debug_action", ""))
	return {"hold": decision.hold.duplicate(), "pressed": decision.pressed.duplicate()}

func snapshot_fighter(f) -> Dictionary:
	return {"x": f.x, "y": f.y, "vx": f.vx, "vy": f.vy, "face": f.face,
		"profile_id": f.profile_id, "hp": f.hp, "hp_max": f.hp_max, "qi": f.qi,
		"stamina": f.stamina, "support": f.support, "cooldown": f.cooldown,
		"action": f.action, "elapsed": f.elapsed, "locked": f.locked, "stun": f.stun,
		"combo": f.combo, "invul": f.invul, "flight_age": f.flight_age,
		"grounded": f.y >= 0, "stage5c": f.movement.get("stage5c",false),
		"backstep_cooldown": f.backstep_cooldown,
		"river_water": f.river_water, "river_sealed": f.river_sealed,
		"transformed": f.transformed, "next": f.next.duplicate(true),
		"moves": f.moves.duplicate(true), "move": f.move.duplicate(true)}

func snapshot_shot(shot: Dictionary) -> Dictionary:
	var state := {}
	for field in ["x", "y", "v", "vy", "side", "kind", "life", "age", "serial", "extent", "move_id"]:
		if shot.has(field):
			state[field] = shot[field]
	return state

func make_read_only(value) -> void:
	if value is Dictionary:
		for entry in value.values():
			make_read_only(entry)
		value.make_read_only()
	elif value is Array:
		for entry in value:
			make_read_only(entry)
		value.make_read_only()

func apply_balance(moves: Dictionary, profiles: Dictionary, combat: Dictionary, ids: Array) -> void:
	original_moves = moves.duplicate(true)
	original_profiles = profiles.duplicate(true)
	# v8 used the previous merge rules and the original transformation values.
	for id in ["fy2", "lg3"]:
		original_profiles[id].transform_rule.damage_multiplier = 1.08 if id == "lg3" else 1.0
		original_profiles[id].transform_rule.erase("damage_taken_multiplier")
	replay_v8_moves = original_moves.duplicate(true)
	replay_v8_profiles = original_profiles.duplicate(true)
	replay_v8_combat = combat.duplicate(true)
	merge_balance(replay_v8_moves, replay_v8_profiles, replay_v8_combat, ids,
		load_json("res://data/config/replay-v8-balance.json"), false)
	merge_fields(combat, STAGE4D_MOVEMENT)
	merge_balance(moves, profiles, combat, ids, load_json(LEGACY_BALANCE_CONFIG), true)
	combat["stage4d"] = true

func merge_balance(moves: Dictionary, profiles: Dictionary, combat: Dictionary, ids: Array,
		patch: Dictionary, modern: bool) -> void:
	var constants = patch.get("combat_constants", {})
	if constants is Dictionary:
		merge_fields(combat, constants)
	var profile_patch = patch.get("profiles_patch", {})
	if not profile_patch is Dictionary: profile_patch = {}
	for id in profile_patch:
		if not profiles.has(id) or not profile_patch[id] is Dictionary:
			continue
		if not modern:
			merge_fields(profiles[id], profile_patch[id])
			continue
		for field in profile_patch[id]:
			if field != "moves" and not profiles[id].moves.has(field):
				merge_fields(profiles[id], {field: profile_patch[id][field]})
	var move_patch = patch.get("moves_patch", patch.get("moves", {}))
	if not move_patch is Dictionary:
		return
	for index in ids.size():
		var base = ids[index]
		var group: Dictionary = moves.heroes[index]
		var grouped = move_patch.get("heroes", {})
		var fields = move_patch.get(base, move_patch.get(str(index), {}))
		if modern:
			patch_moves(group, move_patch)
		var grouped_fields = {}
		if grouped is Array and index < grouped.size():
			grouped_fields = grouped[index]
		elif grouped is Dictionary:
			grouped_fields = grouped.get(base, grouped.get(str(index), {}))
		patch_moves(group, grouped_fields)
		patch_moves(group, fields)
		for id in profiles:
			if profiles[id].base_id != base:
				continue
			var definitions: Dictionary = profiles[id].moves
			for slot in definitions:
				var entry = definitions[slot]
				var by_profile = move_patch.get(id, {})
				if modern:
					var from_profile = profile_patch.get(id, {})
					if not from_profile is Dictionary: from_profile = {}
					for source in [move_patch, grouped_fields, fields, from_profile, from_profile.get("moves", {})]:
						if source is Dictionary and source.get(slot) is Dictionary:
							merge_fields(entry, source[slot])
				if id != base and by_profile is Dictionary and by_profile.get(slot) is Dictionary:
					merge_fields(entry, by_profile[slot])
				var by_id = move_patch.get(entry.get("move_id", ""), {})
				if by_id is Dictionary:
					merge_fields(entry, by_id)
	var assist_patch = move_patch.get("assist", {})
	for index in moves.assist.size():
		var fields = assist_patch.get(str(index), {}) if assist_patch is Dictionary else (
			assist_patch[index] if assist_patch is Array and index < assist_patch.size() else {})
		if fields is Dictionary:
			merge_fields(moves.assist[index], fields)

func patch_moves(group: Dictionary, patch) -> void:
	if not patch is Dictionary:
		return
	for slot in patch:
		if group.has(slot) and patch[slot] is Dictionary:
			merge_fields(group[slot], patch[slot])

func merge_fields(target: Dictionary, patch: Dictionary) -> void:
	for field in patch:
		if target.get(field) is Dictionary and patch[field] is Dictionary:
			merge_fields(target[field], patch[field])
		else:
			target[field] = patch[field]
