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
		feedback: Dictionary) -> Dictionary:
	var soften: bool = contact.has("combo_peak") and not bool(contact.combo_peak) and not guard
	var severity := int(tier[0]) if not tier.is_empty() and (tier[0] is int or tier[0] is float) else 5
	var freeze := 3 if severity <= 4 else (5 if severity <= 5 else (7 if severity <= 8 else 9))
	if guard: freeze = 3
	if parry: freeze = 9
	var raw_shake := float(tier[1]) if tier.size() > 1 else 2.0
	var raw_flash := float(tier[2]) if tier.size() > 2 else 0.0
	var raw_alpha := float(tier[3]) if tier.size() > 3 else 0.0
	var raw_tint := int(tier[4]) if tier.size() > 4 else 3
	var base_shake := raw_shake * (float(feedback.get("combo_shake", 0.7)) if soften else 1.0)
	var hit_index := _extract_hit_index(contact)
	var knockback := _extract_knockback(contact)
	var axis := knockback.normalized() if knockback.length_squared() > 0.0001 else Vector2.RIGHT
	var response := {
		"freeze_ticks": freeze,
		"defender_freeze_ticks": freeze,
		"attacker_freeze_ticks": maxi(2, freeze - (0 if parry else 1)),
		"shake": base_shake,
		"shake_y": base_shake * 0.35,
		"shake_mode": "alternate_2f",
		"impulse_ticks": 0,
		"shake_ticks": maxi(4, roundi(base_shake * 2.0)) if base_shake > 0.0 else 0,
		"seismic": false,
		"impact": "",
		"flash_ticks": roundi(raw_flash * (float(feedback.get("combo_flash", 0.7)) if soften else 1.0)),
		"flash_alpha": raw_alpha * (float(feedback.get("combo_alpha", 0.6)) if soften else 1.0),
		"tint_frames": raw_tint,
		"slow_frames": 0,
		"hit_shake_target": 2 if guard else 3,
		"hit_shake_ticks": freeze,
		"hit_shake_vertical": 0.0,
		"hit_shake_axis": axis,
		"camera_kick_x": roundf(axis.x * clampf(base_shake * 0.8, 1.5, 8.0)) if base_shake > 0.0 else 0.0,
		"camera_kick_y": 0.0,
		"camera_kick_ticks": 4 if base_shake > 0.0 else 0,
		"punch_zoom": 0,
		"camera_locked": base_shake <= 0.0,
		"sfx_tier": "parry" if parry else ("guard" if guard else ("S1_light" if severity <= 4 else ("S2_mid" if severity <= 5 else ("S3_heavy" if severity <= 12 else "S4_super")))),
		"tier_name": "mid",
		"tier_level": 1,
		"slot": str(contact.get("slot", "")),
		"is_guard": guard,
		"is_parry": parry,
		"multihit_index": hit_index,
		"multihit_total": 0,
		"multihit_final": false,
		"flash_uniforms": {
			"key": "parry" if parry else ("guard" if guard else "mid"),
			"peak": 0.85 if parry else (0.55 if guard else 0.75),
			"hold_ticks": 2,
			"steps": 3 if (guard or parry) else 4,
			"ticks": maxi(freeze, 3),
			"color": Color("#FFD25A") if parry else (Color("#9FD8FF") if guard else Color.WHITE),
		},
	}
	if hit_feedback != null:
		var combo_peak := bool(contact.get("combo_peak", true))
		var override = hit_feedback.compute_hit_response(
			tier.duplicate(),
			guard,
			parry,
			combo_peak,
			str(contact.get("slot", "")),
			str(contact.get("move_id", "")),
			hit_index,
			knockback
		)
		if override is Dictionary:
			for field in override.keys():
				var value = override[field]
				if value is int:
					response[field] = int(value) if (not response.has(field) or response[field] is int) else float(value)
				elif value is float:
					if is_finite(value):
						response[field] = int(roundi(value)) if (response.has(field) and response[field] is int) else value
				elif value is Dictionary:
					response[field] = (value as Dictionary).duplicate(true)
				elif value is Array:
					response[field] = (value as Array).duplicate(true)
				elif value is bool or value is String or value is StringName or value is Vector2 or value is Color:
					response[field] = value
	return response

func _extract_hit_index(contact: Dictionary) -> int:
	if contact.has("hit_index"):
		return int(contact.get("hit_index", -1))
	if contact.has("segment_index"):
		return int(contact.get("segment_index", -1))
	if contact.has("audio_segment"):
		var seg = contact.get("audio_segment")
		if seg is int:
			return seg
		var s := str(seg)
		if s.is_valid_int():
			return int(s)
	return -1

func _extract_knockback(contact: Dictionary) -> Vector2:
	var direct = contact.get("knockback_vec", null)
	if direct is Vector2:
		return direct
	var face := 0.0
	for fk in ["attacker_face", "face", "dir"]:
		if contact.has(fk) and (contact[fk] is int or contact[fk] is float) and float(contact[fk]) != 0.0:
			face = signf(float(contact[fk]))
			break
	var raw = contact.get("knockback", null)
	if raw is Vector2:
		var v: Vector2 = raw
		if face != 0.0 and v.x > 0.0 and face < 0.0:
			v.x = -v.x
		return v
	if raw is Array and raw.size() >= 2:
		var kx := float(raw[0])
		var ky := float(raw[1])
		if face != 0.0:
			kx = absf(kx) * face if kx >= 0.0 else kx
		return Vector2(kx, ky)
	if raw is int or raw is float:
		var mag := float(raw)
		return Vector2((absf(mag) * face if face != 0.0 else mag), 0.0)
	if face != 0.0:
		return Vector2(face, 0.0)
	return Vector2.ZERO

func decide(tick: int, rng: RandomNumberGenerator, difficulty: int,
		actor, enemy, shots: Array, stage: Dictionary, side: int = 1, controller = null) -> Dictionary:
	var roll := rng.randf()
	if actor.awakening_ticks() > 0 or (actor.get_transform_config().get("ai_awaken", false) and actor.can_awaken() and absf(actor.x - enemy.x) > 205.0):
		var chord := {"attack": true, "jump": true}
		ai_debug_action = "awakening"
		return {"hold": chord, "pressed": chord.duplicate() if actor.awakening_ticks() == 0 else {}}
	var state := {"tick": tick, "rng_roll": roll, "difficulty": difficulty,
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
	var snap := {"x": f.x, "y": f.y, "vx": f.vx, "vy": f.vy, "face": f.face,
		"hero": f.hero, "base_profile_id": f.base_profile_id,
		"profile_id": f.profile_id, "form_index": f.form_index,
		"form_count": f.get_form_count() if f.has_method("get_form_count") else 1,
		"hp": f.hp, "hp_max": f.hp_max, "qi": f.qi,
		"stamina": f.stamina, "guard_meter": f.guard_meter,
		"support": f.support, "cooldown": f.cooldown,
		"action": f.action, "elapsed": f.elapsed, "animation_step": f.animation_step,
		"locked": f.locked, "stun": f.stun, "weakened": f.weakened,
		"combo": f.combo, "invul": f.invul, "flight_age": f.flight_age,
		"space_lock": f.space_lock, "cumulative_hurt": f.cumulative_hurt,
		"grounded": not f.is_airborne(), "platform_support": f.support_platform, "stage5c": f.movement.get("stage5c",false),
		"backstep_cooldown": f.backstep_cooldown,
		"river_water": f.river_water, "river_sealed": f.river_sealed,
		"lg_phase": f.lg_phase, "lg_berserk": f.lg_berserk, "lg_exhausted": f.lg_exhausted,
		"exhausted": f.is_exhausted() if f.has_method("is_exhausted") else f.lg_exhausted,
		"berserk_active": f.is_berserk_active() if f.has_method("is_berserk_active") else (f.lg_berserk > 0 and not f.lg_exhausted),
		"counter_kind": f.counter_kind() if f.has_method("counter_kind") else "",
		"normal_chain": f.get_normal_slots().duplicate() if f.has_method("get_normal_slots") else ["砍1", "砍2", "砍3", "砍4", "砍5", "砍6"],
		"ai": f.get_ai_config().duplicate(true) if f.has_method("get_ai_config") else {},
		"ext": f.ext.duplicate(true) if "ext" in f and f.ext is Dictionary else {},
		"transformed": f.transformed, "next": f.next.duplicate(true),
		"moves": f.moves.duplicate(true), "move": f.move.duplicate(true)}
	return snap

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
