class_name CounterHandlerBase
extends RefCounted
## Stateless base interface for fighter counter / parry / defensive-armor mechanics.
## All mutable state MUST live in `f.ext` or core `Fighter` fields.


func init_state(_f) -> void:
	pass


func on_play_reset(_f) -> void:
	pass


func is_repeat_locked(_f, _label: String) -> bool:
	return false


func can_start_counter(_f, _label: String) -> bool:
	return true


func should_consume_on_fail(_f, _base_label: String) -> bool:
	return false


func on_counter_start(_f, _label: String) -> void:
	pass


func on_input_tick(_f) -> void:
	pass


func on_combat_tick(_f) -> void:
	pass


func on_advance_move(_f) -> bool:
	return false


func on_advance_move_cancels(_f) -> void:
	pass


func parry_window(f) -> Vector2i:
	var skill: Dictionary = f.moves.get("招2", {})
	var start: int = int(skill.get("startup", 4))
	return Vector2i(start, start + int(skill.get("active", 10)) - 1)


func parry_state(_f) -> String:
	return ""


func parry_open(f) -> bool:
	if f.action != "招2" or f.stun > 0:
		return false
	var window: Vector2i = parry_window(f)
	return not f.profile_parry_spent and f.elapsed + 1 >= window.x and f.elapsed + 1 <= window.y


func is_parry_spent(f) -> bool:
	return f.profile_parry_spent


func on_parry_success(f, source, hit: Dictionary, projectile: bool) -> void:
	var policy: Dictionary = f.get_counter_config()
	var previous_hp: float = source.hp
	var previous_water: float = f.river_water
	f.parry_count += 1
	f.qi = minf(300.0, f.qi + (18.0 if f.movement.get("stage5a", false) else 20.0))
	f.hit_color = Color.GOLD
	f.profile_parry_spent = true
	f.invul = 4
	f.next["招1"] = true
	f.next["砍1"] = true
	var hit_label := str(policy.get("hit_label", "护印"))
	f.signal_fx.append(["hit", hit_label, [14, 10, 6, 0.30, 6, 32], 0, hit])
	f.reflected_projectile = projectile
	if str(policy.get("followup", "")) != "":
		f.signal_fx.append(["counter", f.move.duplicate(true)])
	if not projectile and bool(policy.get("reflects_melee", false)):
		apply_melee_reflect(f, source, hit, false)
	f.signal_fx.append([
		"log",
		"parry_success cast=%d tick=%d projectile=%s incoming_hp=%.2f->%.2f water=%.2f->%.2f" % [
			f.cast_serial, f.elapsed + 1, projectile, previous_hp, source.hp, previous_water, f.river_water
		]
	])


func apply_melee_reflect(f, source, hit: Dictionary, use_river_cap: bool) -> void:
	var counter: float = float(hit.power) * float(f.movement.get("river_parry_reflect_multiplier", 1.5))
	if use_river_cap and f.movement.get("stage4d", false):
		counter = minf(counter, float(f.movement.get("river_parry_reflect_cap", 130))) + float(f.movement.get("river_parry_counter_damage", 14))
	source.gain_hurt_qi(f.damage_target(source, counter))
	source.vx = 40.0 * f.face * 0.26
	source.stun = maxi(source.stun, 36)
	if source.locked and not source.move.is_empty():
		source.signal_fx.append(["interrupt", source.cast_serial, source.move.slot, source.unpaid_cost])
	source.jump_windup = 0
	source.landing_frames = 0
	source.play("被打")


func has_counter_armor(_f) -> bool:
	return false


func should_analyze_special(_f, _slot: String, _guard: bool) -> bool:
	return false


func on_analyze_special(_f) -> void:
	pass


func on_armor_hit(_f, _source) -> void:
	pass


func is_counter_fail_state(_f) -> bool:
	return false


func backstep_phase_merge(_f, move_dict: Dictionary) -> Dictionary:
	return move_dict
