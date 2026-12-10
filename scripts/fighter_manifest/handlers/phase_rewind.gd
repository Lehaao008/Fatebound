class_name PhaseRewindHandler
extends "res://scripts/fighter_manifest/handlers/phase_handler_base.gd"
## Stateless rewind / river-water phase handler (春秋蝉 / 逆流河).
## All mutable state lives in `f.ext`.

const DEFAULT_RIVER_INITIAL := 200.0
const DEFAULT_RIVER_MAX := 500.0
const DEFAULT_RIVER_UNSEAL := 120.0
const DEFAULT_REVIVE_WATER_MIN := 300.0
const DEFAULT_PHASE2_TIMER := 1620
const DEFAULT_RIVER_FRAMES := 360


func init_state(f) -> void:
	super.init_state(f)
	f.ext["rewound"] = false
	f.ext["river_water"] = DEFAULT_RIVER_INITIAL
	f.ext["river_sealed"] = false
	f.ext["river_frames"] = 0
	f.ext["fy_phase2_timer"] = 0
	f.ext["wuzhi_hit_stacks"] = 0


func resolve_form_index(f) -> int:
	var count: int = maxi(1, f.get_form_count())
	var idx: int = 1 if bool(f.ext.get("rewound", false)) else int(f.ext.get("form_index", 0))
	return clampi(idx, 0, count - 1)


func on_tick(f) -> void:
	if f.training_resources:
		return
	f.ext["fy_phase2_timer"] = maxi(0, int(f.ext.get("fy_phase2_timer", 0)) - 1)
	_unseal_if_replenished(f)


func on_training_form_selected(f) -> void:
	if f.form_index > 0:
		f.ext["rewound"] = true
		f.ext["fy_phase2_timer"] = DEFAULT_PHASE2_TIMER


func on_manual_transform(f) -> bool:
	if f.form != 0:
		return false
	var tr: Dictionary = f.get_transform_config()
	f.form = 1
	f.transformed = true
	f.ext["river_frames"] = int(tr.get("manual_river_frames", DEFAULT_RIVER_FRAMES))
	f.play("站立")
	return true


func on_revive(f) -> bool:
	var tr: Dictionary = f.get_transform_config()
	var threshold: float = float(tr.get("revive_hp_threshold", 0.0))
	if f.hp > f.hp_max * threshold or bool(f.ext.get("rewound", false)):
		return false
	f.ext["rewound"] = true
	f.ext["form_index"] = 1
	f.form = 1
	f.transformed = true
	f.refresh_profile()
	f.ext["river_water"] = maxf(float(f.ext.get("river_water", 0.0)), DEFAULT_REVIVE_WATER_MIN)
	_unseal_if_replenished(f)
	f.ext["fy_phase2_timer"] = int(tr.get("phase_timer_ticks", DEFAULT_PHASE2_TIMER))
	var ratio: float = float(tr.get("revive_hp", 0.5))
	var immunity: int = int(tr.get("revive_invul_ticks", 60))
	var title: String = str(tr.get("revive_title", "春秋蝉"))
	f.recover_phase(ratio, immunity, title)
	f.signal_fx.append([str(tr.get("revive_fx", "fy_cicada_phase2"))])
	return true


func on_hit_dealt(f, _target, slot: String, _hit: Dictionary, clean_hit: bool) -> void:
	if not clean_hit:
		return
	var max_w := _river_max(f)
	var gain: float = 18.0 if f.is_normal_slot(slot) or slot.begins_with("砍") else 24.0
	var next_w: float = minf(max_w, float(f.ext.get("river_water", 0.0)) + gain)
	f.ext["river_water"] = next_w
	_unseal_if_replenished(f)


func _unseal_if_replenished(f) -> void:
	if not bool(f.ext.get("river_sealed", false)):
		return
	var threshold: float = minf(_river_max(f), float(f.movement.get("river_unseal_water", DEFAULT_RIVER_UNSEAL)))
	if float(f.ext.get("river_water", 0.0)) >= threshold:
		f.ext["river_sealed"] = false
		f.signal_fx.append(["log", "river_unsealed water=%.2f" % float(f.ext["river_water"])])


func replenish_training(f) -> void:
	super.replenish_training(f)
	f.ext["river_water"] = _river_max(f)
	f.ext["river_sealed"] = false


func _river_max(f) -> float:
	for spec in f.get_gauges_config():
		if spec is Dictionary and str(spec.get("id", "")) == "river_water":
			return float(spec.get("max", DEFAULT_RIVER_MAX))
	return DEFAULT_RIVER_MAX
