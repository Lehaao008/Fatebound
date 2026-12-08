class_name CounterRiverHandler
extends "res://scripts/fighter_manifest/handlers/counter_handler_base.gd"
## Stateless river-parry counter handler (逆流护身印).
## All mutable state lives in `f.ext`.


func init_state(f) -> void:
	f.ext["river_parry_ready"] = 0
	f.ext["river_parry_spent"] = false
	f.ext["river_parry_tick"] = 0


func on_play_reset(f) -> void:
	f.ext["river_parry_spent"] = false
	f.ext["river_parry_tick"] = 0


func is_repeat_locked(f, label: String) -> bool:
	return label == "招2" and f.tick < int(f.ext.get("river_parry_ready", 0))


func can_start_counter(f, label: String) -> bool:
	if label != "招2":
		return true
	var min_water: float = float(f.movement.get("river_parry_min_water", 40.0))
	if bool(f.ext.get("river_sealed", false)) or float(f.ext.get("river_water", 0.0)) < min_water:
		f.signal_fx.append(["notice", "逆流封印"])
		return false
	if f.movement.get("stage4d", false) and f.tick < int(f.ext.get("river_parry_ready", 0)):
		return false
	return true


func should_consume_on_fail(f, base_label: String) -> bool:
	if base_label != "招2":
		return false
	var min_water: float = float(f.movement.get("river_parry_min_water", 40.0))
	return bool(f.ext.get("river_sealed", false)) or float(f.ext.get("river_water", 0.0)) < min_water


func on_counter_start(f, label: String) -> void:
	if label != "招2" or not f.movement.get("stage4d", false):
		return
	f.ext["river_parry_ready"] = f.tick + int(f.movement.get("river_parry_cooldown_ticks", 0))
	var cost: float = float(f.movement.get("river_parry_water_cost", 0.0))
	f.ext["river_water"] = maxf(0.0, float(f.ext.get("river_water", 0.0)) - cost)


func parry_duration(f) -> int:
	if f.movement.get("stage4d", false):
		return int(f.movement.get("river_parry_duration_ticks", 18))
	return int(f.movement.get("river_parry_total_ticks", 20))


func on_input_tick(f) -> void:
	if f.action == "招2" and f.elapsed >= parry_duration(f):
		f.play("站立")


func on_combat_tick(f) -> void:
	if f.action == "招2":
		f.ext["river_parry_tick"] = f.elapsed + 1


func on_advance_move(f) -> bool:
	if f.action != "招2":
		return false
	if f.elapsed >= parry_duration(f):
		f.play("站立")
	else:
		f.elapsed += 1
		if f.elapsed % 2 == 0:
			f.frame = mini(f.last, f.frame + 1)
	return true


func on_advance_move_cancels(f) -> void:
	if f.action == "招2" and f.elapsed >= 20:
		f.next["砍1"] = true
		f.next["招1"] = true


func parry_window(f) -> Vector2i:
	return Vector2i(
		int(f.movement.get("river_parry_first_tick", 4)),
		int(f.movement.get("river_parry_last_tick", 12))
	)


func parry_state(f) -> String:
	if f.action != "招2" or f.stun > 0 or f.hp <= 0:
		return ""
	if bool(f.ext.get("river_parry_spent", false)):
		return "成功"
	var p_tick: int = int(f.ext.get("river_parry_tick", 0))
	if p_tick < int(f.movement.get("river_parry_first_tick", 4)):
		return "起手"
	if p_tick <= mini(parry_duration(f), int(f.movement.get("river_parry_last_tick", 12))):
		return "可弹反"
	return "收招"


func parry_open(f) -> bool:
	return parry_state(f) == "可弹反"


func is_parry_spent(f) -> bool:
	return bool(f.ext.get("river_parry_spent", false))


func is_counter_fail_state(f) -> bool:
	return f.action == "招2"


func on_parry_success(f, source, hit: Dictionary, projectile: bool) -> void:
	var policy: Dictionary = f.get_counter_config()
	var previous_water: float = float(f.ext.get("river_water", 0.0))
	var previous_hp: float = source.hp
	f.parry_count += 1
	f.qi = minf(300.0, f.qi + (18.0 if f.movement.get("stage5a", false) else 20.0))
	f.hit_color = Color.GOLD
	f.ext["river_parry_spent"] = true
	if f.movement.get("stage4d", false):
		f.ext["river_water"] = minf(f.RIVER_MAX, previous_water + float(f.movement.get("river_parry_water_refund", 0.0)))
	else:
		f.ext["river_water"] = maxf(0.0, previous_water - float(hit.power) * float(f.movement.get("river_parry_water_per_damage", 0.85)))
	if float(f.ext.get("river_water", 0.0)) == 0.0:
		f.ext["river_sealed"] = true
	f.signal_fx.append(["river_parry"])
	f.signal_fx.append(["hit", str(policy.get("hit_label", "逆流")), [14, 10, 6, 0.30, 6, 32], 0, hit])
	f.reflected_projectile = projectile
	if str(policy.get("followup", "")) != "":
		f.signal_fx.append(["counter", f.move.duplicate(true)])
	if not projectile and bool(policy.get("reflects_melee", true)):
		apply_melee_reflect(f, source, hit, true)
	f.signal_fx.append([
		"log",
		"parry_success cast=%d tick=%d projectile=%s incoming_hp=%.2f->%.2f water=%.2f->%.2f" % [
			f.cast_serial, int(f.ext.get("river_parry_tick", 0)), projectile,
			previous_hp, source.hp, previous_water, float(f.ext.get("river_water", 0.0))
		]
	])
