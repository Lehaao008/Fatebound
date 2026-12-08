class_name AiTacticBase
extends RefCounted
## Pure deterministic, IO-free stateless helper for data-driven AI decisions.
## Reads manifest-sourced `ai.tags`, `ai.params`, `normal_chain`, `ext`, and `moves`
## from read-only fighter snapshots with zero character ID hardcoding.

const DEFAULT_NORMAL_CHAIN := ["砍1", "砍2", "砍3", "砍4", "砍5", "砍6"]


static func get_ai_dict(actor: Dictionary) -> Dictionary:
	var ai = actor.get("ai", {})
	return ai if ai is Dictionary else {}


static func get_tags(actor: Dictionary) -> Array:
	var tags = get_ai_dict(actor).get("tags", [])
	return tags if tags is Array else []


static func has_tag(actor: Dictionary, tag: String) -> bool:
	return tag in get_tags(actor)


static func get_param(actor: Dictionary, key: String, fallback):
	var params = get_ai_dict(actor).get("params", {})
	if params is Dictionary and params.has(key) and params[key] != null:
		return params[key]
	return fallback


static func resolve_normal_chain(actor: Dictionary) -> Array:
	var chain = actor.get("normal_chain", [])
	if chain is Array and not chain.is_empty():
		return chain
	return DEFAULT_NORMAL_CHAIN


static func is_exhausted(actor: Dictionary) -> bool:
	if bool(actor.get("exhausted", false)):
		return true
	var ext = actor.get("ext", {})
	if ext is Dictionary and (bool(ext.get("exhausted", false)) or bool(ext.get("lg_exhausted", false))):
		return true
	return bool(actor.get("lg_exhausted", false))


static func is_berserk_active(actor: Dictionary) -> bool:
	if is_exhausted(actor):
		return false
	if bool(actor.get("berserk_active", false)):
		return true
	var ext = actor.get("ext", {})
	if ext is Dictionary:
		if int(ext.get("lg_berserk", 0)) > 0:
			return true
		if int(ext.get("phase_timer", 0)) > 0 and has_tag(actor, "berserk_rush"):
			return true
	return int(actor.get("lg_berserk", 0)) > 0


static func has_grand_ult_100(actor: Dictionary) -> bool:
	return has_tag(actor, "grand_ult_100") and float(actor.get("qi", 0.0)) >= 100.0


static func has_grand_ult_300(actor: Dictionary) -> bool:
	return has_tag(actor, "grand_ult_300") and float(actor.get("qi", 0.0)) >= 300.0


static func has_grand_ult_threat(foe: Dictionary) -> bool:
	return has_grand_ult_100(foe) or has_grand_ult_300(foe) or float(foe.get("qi", 0.0)) >= 300.0


static func is_critical_hp(me: Dictionary, foe: Dictionary) -> bool:
	if not has_tag(me, "glass_cannon"):
		return false
	var hp := float(me.get("hp", 1000.0))
	var hp_max := maxf(1.0, float(me.get("hp_max", 1000.0)))
	var ratio := hp / hp_max
	var base_thresh := float(get_param(me, "critical_hp_ratio", 0.25))
	var threat_thresh := float(get_param(me, "critical_hp_threat_ratio", 0.33))
	var foe_threat := float(foe.get("qi", 0.0)) >= 100.0 or is_berserk_active(foe)
	return ratio <= base_thresh or (ratio <= threat_thresh and foe_threat)


static func is_glass_cannon_rush(me: Dictionary, foe: Dictionary) -> bool:
	return has_tag(me, "glass_cannon") and (not is_critical_hp(me, foe)) and (not is_berserk_active(foe))


static func can_river_style_parry(me: Dictionary) -> bool:
	if not has_tag(me, "river_parry"):
		return false
	if has_tag(me, "free_parry"):
		return true
	var sealed := bool(me.get("river_sealed", false))
	var water := float(me.get("river_water", 200.0))
	var ext = me.get("ext", {})
	if ext is Dictionary:
		if ext.has("river_sealed"):
			sealed = bool(ext["river_sealed"])
		if ext.has("river_water"):
			water = float(ext["river_water"])
	var min_water := float(get_param(me, "parry_water_min", 70.0))
	return (not sealed) and (water >= min_water)


static func can_qi_counter_parry(me: Dictionary) -> bool:
	if not (has_tag(me, "dragon_parry") or has_tag(me, "profile_parry")):
		return false
	var qi := float(me.get("qi", 0.0))
	var min_qi := float(get_param(me, "parry_qi_min", 30.0))
	return qi >= min_qi and (qi < 250.0 or qi >= 300.0)


static func get_parry_rate_scale(me: Dictionary) -> float:
	return float(get_param(me, "parry_rate_scale", 0.85))


static func get_sj_cancel_frame(me: Dictionary) -> int:
	var explicit = get_param(me, "sj_cancel_frame", -1)
	if int(explicit) > 0:
		return int(explicit)
	var moves = me.get("moves", {})
	if moves is Dictionary and moves.has("背身") and moves["背身"] is Dictionary:
		return maxi(6, int(moves["背身"].get("startup", 24)))
	return 24


static func get_sprint_stop_dist(me: Dictionary, fallback: float = 62.0) -> float:
	return float(get_param(me, "sprint_stop_dist", fallback))


static func get_wi_range(me: Dictionary) -> float:
	return float(get_param(me, "wi_range", 275.0 if has_tag(me, "heavy_wi") else 225.0))


static func get_j1_bias(me: Dictionary) -> float:
	return float(get_param(me, "j1_bias", 0.62))


static func should_hold_forward_in_chain(me: Dictionary) -> bool:
	return bool(get_param(me, "chain_forward_hold", int(me.get("form_index", 0)) > 0))


static func get_probe_u_label(me: Dictionary) -> String:
	return str(get_param(me, "probe_u_label", "skill_u"))


static func adjust_tempo(me: Dictionary, foe: Dictionary, base_aggro: float, base_stam_floor: float,
		base_react: int, dash_stamina_cost: float, qi_starved: bool, qi_building: bool) -> Dictionary:
	var aggro := base_aggro
	var stam_floor := base_stam_floor
	var react_step := base_react
	var foe_berserk := is_berserk_active(foe)
	if has_tag(me, "berserk_rush") or is_berserk_active(me):
		aggro = minf(0.99, aggro + float(get_param(me, "berserk_aggro_bonus", 0.16)))
		stam_floor = maxf(dash_stamina_cost, stam_floor + float(get_param(me, "berserk_stam_delta", -4.0)))
		react_step = maxi(1, react_step + int(get_param(me, "berserk_react_delta", -2)))
	elif is_glass_cannon_rush(me, foe):
		aggro = minf(0.99, aggro + float(get_param(me, "rush_aggro_bonus", 0.14)))
		stam_floor = maxf(dash_stamina_cost, stam_floor + float(get_param(me, "rush_stam_delta", -4.0)))
		react_step = maxi(1, react_step + int(get_param(me, "rush_react_delta", -2)))
	elif is_critical_hp(me, foe):
		aggro *= float(get_param(me, "critical_aggro_scale", 0.58))
	elif not foe_berserk:
		if qi_starved:
			aggro = minf(0.98, aggro + 0.12)
			react_step = maxi(1, react_step - 1)
		elif qi_building:
			aggro = minf(0.97, aggro + 0.06)
	return {"aggro": aggro, "stam_floor": stam_floor, "react_step": react_step}
