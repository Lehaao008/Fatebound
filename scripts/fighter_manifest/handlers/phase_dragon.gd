class_name PhaseDragonHandler
extends "res://scripts/fighter_manifest/handlers/phase_handler_base.gd"
## Stateless dragon multi-phase handler (龙御上宾 / 三气归来).
## Unified default berserk duration = 480 ticks (8.0s @ 60Hz).
## All mutable state lives in `f.ext`.

const DEFAULT_BERSERK_TICKS := 480


func init_state(f) -> void:
	super.init_state(f)
	f.ext["lg_phase"] = 1
	f.ext["lg_berserk"] = 0
	f.ext["lg_exhausted"] = false
	f.ext["lg_analyze_cd"] = 0


func resolve_form_index(f) -> int:
	var count: int = maxi(1, f.get_form_count())
	var phase: int = int(f.ext.get("lg_phase", 1))
	return clampi(phase - 1, 0, count - 1)


func on_tick(f) -> void:
	f.ext["lg_analyze_cd"] = maxi(0, int(f.ext.get("lg_analyze_cd", 0)) - 1)
	if f.training_resources:
		return
	var tr: Dictionary = f.get_transform_config()
	var drain: float = float(tr.get("phase_drain_per_second", 0.0))
	var drain_floor: float = float(tr.get("phase_drain_floor", 0.0))
	var phase: int = int(f.ext.get("lg_phase", 1))
	var exhausted: bool = bool(f.ext.get("lg_exhausted", false))
	if drain > 0.0 and f.hp > f.hp_max * drain_floor:
		f.hp = maxf(f.hp_max * drain_floor, f.hp - f.hp_max * drain / 60.0)
	elif phase >= 3 and not exhausted:
		var remaining: int = maxi(0, int(f.ext.get("lg_berserk", 0)) - 1)
		f.ext["lg_berserk"] = remaining
		if remaining == 0:
			f.ext["lg_exhausted"] = true
			f.ext["exhausted"] = true
			f.hp = 1.0
			f.invul = 0
			f.play("被打")
			f.stun = int(tr.get("exhaust_stun_ticks", 90))
			f.signal_fx.append(["notice", str(tr.get("exhaust_notice", "三气散尽 · 寿尽"))])


func select_form(f, index: int) -> void:
	super.select_form(f, index)
	f.ext["lg_phase"] = index + 1


func on_training_form_selected(f) -> void:
	if f.is_berserk_active() or int(f.ext.get("lg_phase", 1)) >= 3:
		f.ext["lg_berserk"] = int(f.movement.get("lg_berserk_ticks", DEFAULT_BERSERK_TICKS))


func on_manual_transform(f) -> bool:
	var phase: int = int(f.ext.get("lg_phase", 1))
	if f.form != 0 or phase >= 2:
		return false
	f.form = 1
	f.transformed = true
	f.ext["lg_phase"] = 2
	f.ext["form_index"] = 1
	f.refresh_profile()
	f.play("站立")
	f.display_name = str(f.profile.get("title", ""))
	f.banner = 36
	return true


func on_revive(f) -> bool:
	var tr: Dictionary = f.get_transform_config()
	var total_forms: int = maxi(1, f.get_form_count())
	var phase: int = int(f.ext.get("lg_phase", 1))
	var exhausted: bool = bool(f.ext.get("lg_exhausted", false))
	var threshold: float = float(tr.get("revive_hp_threshold", 0.15))
	if phase >= total_forms or exhausted or f.hp > f.hp_max * threshold:
		return false
	f.ext["lg_phase"] = total_forms
	f.ext["form_index"] = total_forms - 1
	var default_berserk: int = int(tr.get("berserk_ticks", DEFAULT_BERSERK_TICKS))
	f.ext["lg_berserk"] = int(f.movement.get("lg_berserk_ticks", default_berserk))
	f.form = 1
	f.transformed = true
	f.refresh_profile()
	var ratio: float = float(tr.get("revive_hp", 0.35))
	var immunity: int = int(tr.get("revive_invul_ticks", 75))
	f.recover_phase(ratio, immunity, str(f.profile.get("title", "")))
	f.signal_fx.append([str(tr.get("revive_fx", "lg_sanqi_phase3"))])
	return true


func is_exhausted(f) -> bool:
	return bool(f.ext.get("lg_exhausted", false))


func is_berserk_active(f) -> bool:
	return int(f.ext.get("lg_berserk", 0)) > 0 and not is_exhausted(f)


func has_berserk_steel(f) -> bool:
	return int(f.ext.get("lg_berserk", 0)) > 0 and not f.movement.get("stage4d", false)


func damage_taken_multiplier(f) -> float:
	if int(f.ext.get("lg_phase", 1)) >= 3 and int(f.ext.get("lg_berserk", 0)) <= 0:
		return 1.0
	return float(f.get_transform_config().get("damage_taken_multiplier", 1.0))
