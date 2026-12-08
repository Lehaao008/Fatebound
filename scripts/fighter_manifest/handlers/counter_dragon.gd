class_name CounterDragonHandler
extends "res://scripts/fighter_manifest/handlers/counter_generic.gd"
## Stateless dragon parry / armor-burst / four-eye analyze counter handler.
## Supports both `kind == "dragon"` (form 1) and `kind == "profile"` with `dragon_armor_counter` (forms 2..3).


func _is_dragon_stance(f) -> bool:
	return str(f.get_counter_config().get("kind", "")) == "dragon"


func on_advance_move_cancels(f) -> void:
	if _is_dragon_stance(f) and f.action == "招2" and f.elapsed >= 20:
		f.next["砍1"] = true
		f.next["招1"] = true


func parry_window(f) -> Vector2i:
	if _is_dragon_stance(f):
		return Vector2i(15, 29) if f.movement.get("stage5c", false) else Vector2i(4, 18)
	return super.parry_window(f)


func parry_open(f) -> bool:
	if _is_dragon_stance(f):
		if f.action != "招2" or f.stun > 0:
			return false
		if f.movement.get("stage5c", false):
			return f.elapsed in range(15, 30)
		return f.elapsed >= 4 and f.elapsed <= 18
	return super.parry_open(f)


func has_counter_armor(f) -> bool:
	return _is_dragon_stance(f) and f.action == "招2"


func should_analyze_special(f, slot: String, guard: bool) -> bool:
	var policy: Dictionary = f.get_counter_config()
	return bool(policy.get("analyze_special", false)) \
		and int(f.ext.get("lg_phase", 1)) == 1 \
		and int(f.ext.get("lg_analyze_cd", 0)) == 0 \
		and not f.is_normal_slot(slot) \
		and not slot.begins_with("砍") \
		and not guard


func on_analyze_special(f) -> void:
	var policy: Dictionary = f.get_counter_config()
	f.ext["lg_analyze_cd"] = int(policy.get("analyze_cooldown_ticks", 480))
	f.signal_fx.append(["notice", str(policy.get("analyze_notice", "四眼·解析"))])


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
	var hit_label := str(policy.get("hit_label", "九龙" if _is_dragon_stance(f) else "护印"))
	f.signal_fx.append(["hit", hit_label, [14, 10, 6, 0.30, 6, 32], 0, hit])
	f.reflected_projectile = projectile
	if bool(policy.get("dragon_armor_counter", false)) and int(f.ext.get("lg_phase", 1)) >= 2 and str(policy.get("followup", "")) == "":
		trigger_armor_burst(f, source)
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


func on_armor_hit(f, source) -> void:
	var policy: Dictionary = f.get_counter_config()
	if bool(policy.get("dragon_armor_counter", false)) and int(f.ext.get("lg_phase", 1)) >= 2:
		trigger_armor_burst(f, source)


func trigger_armor_burst(f, source) -> void:
	f.signal_fx.append(["vfx_front", "nine_dragon_burst", f.x, f.y - 70.0, f.face])
	if absf(source.x - f.x) <= 135.0 and absf(source.y - f.y) < 100.0:
		source.gain_hurt_qi(f.damage_target(source, 45.0))
		source.vx = 10.0 * (-1.0 if source.x < f.x else 1.0)


func backstep_phase_merge(f, move_dict: Dictionary) -> Dictionary:
	var policy: Dictionary = f.get_counter_config()
	if bool(policy.get("dragon_armor_counter", false)) and int(f.ext.get("lg_phase", 1)) >= 2 and move_dict.has("phase2"):
		var merged: Dictionary = move_dict.duplicate()
		merged.merge(move_dict.phase2, true)
		return merged
	return move_dict
