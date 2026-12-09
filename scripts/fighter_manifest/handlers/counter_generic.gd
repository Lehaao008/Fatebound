class_name CounterGenericHandler
extends "res://scripts/fighter_manifest/handlers/counter_handler_base.gd"
## Stateless generic data-driven counter handler driven by manifest `counter` policy.


func on_parry_success(f, source, hit: Dictionary, projectile: bool) -> void:
	super.on_parry_success(f, source, hit, projectile)
	var policy: Dictionary = f.get_counter_config()
	var frost := int(policy.get("frost_stacks", 0))
	if frost <= 0:
		return
	if not projectile:
		source.apply_frost(frost, int(policy.get("freeze_ticks", 0)))
		if policy.get("frost_backstrike", false):
			f.x = clampf(source.x + f.face * 94.0, f.left_edge, f.right_edge)
			f.face = -f.face
			source.gain_hurt_qi(f.damage_target(source, float(f.move.get("damage", 0.0)) * float(f.get_combat_config().get("damage_dealt_scale", 1.0))))
	else:
		hit["frost_stacks"] = frost
		hit["freeze_ticks"] = int(policy.get("freeze_ticks", 0))
