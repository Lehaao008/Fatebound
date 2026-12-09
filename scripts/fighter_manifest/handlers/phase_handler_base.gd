class_name PhaseHandlerBase
extends RefCounted
## Stateless base interface for fighter phase / transformation / gauge lifecycle.
## All mutable per-fighter state MUST live in `f.ext`.


func init_state(f) -> void:
	f.ext["form_index"] = 0
	f.ext["exhausted"] = false
	if not f.ext.has("gauges") or not (f.ext["gauges"] is Dictionary):
		f.ext["gauges"] = {}
	_init_manifest_gauges(f)


func resolve_form_index(f) -> int:
	var count: int = maxi(1, f.get_form_count())
	return clampi(int(f.ext.get("form_index", 0)), 0, count - 1)


func on_tick(f) -> void:
	if f.training_resources:
		return
	var tr: Dictionary = f.get_transform_config()
	var drain: float = float(tr.get("phase_drain_per_second", 0.0))
	var drain_floor: float = float(tr.get("phase_drain_floor", 0.0))
	if drain > 0.0 and f.hp > f.hp_max * drain_floor:
		f.hp = maxf(f.hp_max * drain_floor, f.hp - f.hp_max * drain / 60.0)


func select_form(f, index: int) -> void:
	f.ext["form_index"] = index


func on_training_form_selected(_f) -> void:
	pass


func on_manual_transform(_f) -> bool:
	return false


func on_revive(_f) -> bool:
	return false


func on_hit_dealt(f, _target, slot: String, _hit: Dictionary, clean_hit: bool) -> void:
	if not clean_hit:
		return
	var is_normal: bool = f.is_normal_slot(slot)
	var gauges_state: Dictionary = f.ext.get("gauges", {})
	for spec in f.get_gauges_config():
		if not (spec is Dictionary):
			continue
		var gid := str(spec.get("id", ""))
		if gid == "":
			continue
		var gain := float(spec.get("gain_normal", 0.0) if is_normal else spec.get("gain_special", 0.0))
		if gain == 0.0:
			continue
		var cur := float(gauges_state.get(gid, spec.get("initial", 0.0)))
		var gmax := float(spec.get("max", 100.0))
		var gmin := float(spec.get("min", 0.0))
		gauges_state[gid] = clampf(cur + gain, gmin, gmax)
	f.ext["gauges"] = gauges_state


func is_exhausted(f) -> bool:
	return bool(f.ext.get("exhausted", false))


func is_berserk_active(_f) -> bool:
	return false


func has_berserk_steel(_f) -> bool:
	return false


func damage_taken_multiplier(f) -> float:
	return float(f.get_transform_config().get("damage_taken_multiplier", 1.0))


func replenish_training(f) -> void:
	var gauges_state: Dictionary = f.ext.get("gauges", {})
	for spec in f.get_gauges_config():
		if not (spec is Dictionary):
			continue
		if bool(spec.get("training_fill", false)):
			var gid := str(spec.get("id", ""))
			if gid != "":
				gauges_state[gid] = float(spec.get("max", 100.0))
	f.ext["gauges"] = gauges_state


func _init_manifest_gauges(f) -> void:
	var gauges_state: Dictionary = f.ext.get("gauges", {})
	for spec in f.get_gauges_config():
		if not (spec is Dictionary):
			continue
		var gid := str(spec.get("id", ""))
		if gid != "" and not gauges_state.has(gid):
			gauges_state[gid] = float(spec.get("initial", 0.0))
	f.ext["gauges"] = gauges_state
