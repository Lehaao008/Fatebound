class_name CounterGenericHandler
extends "res://scripts/fighter_manifest/handlers/counter_handler_base.gd"
## Stateless generic data-driven counter handler driven by manifest `counter` policy.


func on_parry_success(f, source, hit: Dictionary, projectile: bool) -> void:
	super.on_parry_success(f, source, hit, projectile)
