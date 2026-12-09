class_name PhaseGenericHandler
extends "res://scripts/fighter_manifest/handlers/phase_handler_base.gd"
## Stateless generic N-form transformation & gauge lifecycle handler.
## Supports arbitrary 0..N `forms[]` chains driven purely by manifest JSON.


func init_state(f) -> void:
	super.init_state(f)
	f.ext["form_index"] = 0
	f.ext["phase_timer"] = 0
	f.ext["exhausted"] = false


func resolve_form_index(f) -> int:
	var count: int = maxi(1, f.get_form_count())
	return clampi(int(f.ext.get("form_index", 0)), 0, count - 1)


func on_tick(f) -> void:
	super.on_tick(f)
	if f.training_resources:
		return
	var tr: Dictionary = f.get_transform_config()
	var timer: int = int(f.ext.get("phase_timer", 0))
	if timer > 0:
		timer -= 1
		f.ext["phase_timer"] = timer
		if timer == 0 and bool(tr.get("exhaust_on_timer_end", false)) and not bool(f.ext.get("exhausted", false)):
			f.ext["exhausted"] = true
			f.hp = 1.0
			f.invul = 0
			f.play("被打")
			f.stun = int(tr.get("exhaust_stun_ticks", 60))
			f.signal_fx.append(["notice", str(tr.get("exhaust_notice", "真元耗尽"))])


func on_manual_transform(f) -> bool:
	var count: int = f.get_form_count()
	if count <= 1:
		return false
	var cur: int = resolve_form_index(f)
	var tr: Dictionary = f.get_transform_config()
	var manual_mode := str(tr.get("manual", "advance"))
	if manual_mode == "none" or manual_mode == "":
		return false
	var target_idx: int = int(tr.get("manual_next_form", cur + 1))
	if target_idx <= cur or target_idx >= count:
		return false
	f.ext["form_index"] = target_idx
	f.transformed = target_idx > 0
	f.refresh_profile()
	var next_tr: Dictionary = f.get_transform_config()
	var timer_ticks: int = int(next_tr.get("phase_timer_ticks", 0))
	if timer_ticks > 0:
		f.ext["phase_timer"] = timer_ticks
	f.play("站立" if f.y >= 0.0 else "落")
	f.display_name = str(f.profile.get("title", ""))
	f.banner = 36
	return true


func on_revive(f) -> bool:
	var count: int = f.get_form_count()
	if count <= 1 or is_exhausted(f) or not f.get_transform_config().get("revive_enabled", true):
		return false
	var cur: int = resolve_form_index(f)
	var tr: Dictionary = f.get_transform_config()
	var threshold: float = float(tr.get("revive_hp_threshold", 0.0))
	if threshold <= 0.0 and f.hp > 0.0:
		return false
	if f.hp > f.hp_max * threshold:
		return false
	var target_idx: int = int(tr.get("revive_next_form", cur + 1))
	if target_idx <= cur or target_idx >= count:
		return false
	f.ext["form_index"] = target_idx
	f.transformed = target_idx > 0
	f.refresh_profile()
	var next_tr: Dictionary = f.get_transform_config()
	var timer_ticks: int = int(next_tr.get("phase_timer_ticks", tr.get("phase_timer_ticks", 0)))
	if timer_ticks > 0:
		f.ext["phase_timer"] = timer_ticks
	var ratio: float = float(tr.get("revive_hp", 0.5))
	var immunity: int = int(tr.get("revive_invul_ticks", 60))
	var title: String = str(tr.get("revive_title", f.profile.get("title", "")))
	f.recover_phase(ratio, immunity, title)
	var fx_name := str(tr.get("revive_fx", ""))
	if fx_name != "":
		f.signal_fx.append([fx_name])
	return true


func is_berserk_active(f) -> bool:
	return int(f.ext.get("phase_timer", 0)) > 0 and not is_exhausted(f)


func damage_taken_multiplier(f) -> float:
	var tr: Dictionary = f.get_transform_config()
	if bool(tr.get("exhaust_on_timer_end", false)) and int(f.ext.get("phase_timer", 0)) <= 0:
		return 1.0
	return float(tr.get("damage_taken_multiplier", 1.0))
