extends RefCounted
# 坐标使用角色原点，攻击框和受击框同取自 SWF 的显示列表。
const FighterManifestScript = preload("res://scripts/fighter_manifest/fighter_manifest.gd")
const FighterRegistryScript = preload("res://scripts/fighter_manifest/fighter_registry.gd")

var data: Dictionary
var forms: Array
var profiles: Dictionary
var manifest = null
var registry = null
var phase_handler = null
var counter_handler = null
var ext: Dictionary = {}
var form_index: int = 0
var normal_slots: Array = ["砍1","砍2","砍3","砍4","砍5","砍6"]
var profile_id := ""
var base_profile_id := ""
var hit_shake_ticks := 0
var hit_shake_amp := 0.0
var hit_shake_total := 0
var hurt_alternator: int = 0
const NORMAL_STANDOFF_GAP := 0.0
const NORMAL_FIRST_CONTACT_RANGE := 84.0
const NORMAL_FOLLOW_CONTACT_RANGE := 72.0
var profile: Dictionary
var base_moves: Dictionary
var route_index := -1
var route_progress := 0
var route_tick := 0
var repeat_until := {}
var chain_follow := ""
var chain_expires := 0
var river_parry_ready: int:
	get: return int(ext.get("river_parry_ready", 0))
	set(value): ext["river_parry_ready"] = value
var dash_destination := 0.0
var dash_remaining := 0
var dash_cross_direction := 0
var dash_arrival_face := 0
var dash_target_y := INF
var dash_follow_launch := false
var fast_fall := false
var last_juggle_hit := 0
var tick := 0
var commands := {}
var training_resources: bool = false
var notice := ""
var notice_ticks := 0
var hero: int
var form := 0
var x: float
var left_edge:=0.0
var right_edge:=2047.0
var y := 0.0
var vx := 0.0
var vy := 0.0
var face := 1
var hp := 1000.0
var qi := 0.0
var hp_max:=1000.0
var moves={}
var move={}
var elapsed=0
var prior_combo={}
var weakened=0
var cooldown=0
var space_lock=0
var transformed=false
var river_frames: int:
	get: return int(ext.get("river_frames", 0))
	set(value): ext["river_frames"] = value
var rewound: bool:
	get: return bool(ext.get("rewound", false))
	set(value): ext["rewound"] = value
var history: Array[Vector2]=[]
var tint_frames=0
var hit_color=Color.WHITE
var made_contact_at=-1
var stamina := 100.0
var support := 100.0
var assist_recharge_ticks := 720
var assist := 0
var action := ""
var frame := 1
var last := 1
var stun := 0
var hurt_elapsed := 0
var invul := 0
var chain := 0
var combo := 0
var max_combo := 0
var damage_dealt := 0.0
var parry_count := 0
var combo_time := 0
var steel := false
var air_chain := false
var movement={}
var world_top=-365.0
var walk_distance := 0.0
var walk_sample_x := 0.0
var guard_release_cell := 0
var locomotion=preload("res://scripts/battle/locomotion_controller.gd").new()
var animation_step=0
const FALL_ACCEL=2.5
const AWAKENING_COST := 300.0
const AWAKENING_TICKS := 18
const AWAKENING_CUE_TICK := 4
var platforms: Array = []
var support_platform: Dictionary = {}
var platform_drop_ticks := 0
var platform_jump_velocity := -34.0

var jumps_used=0
var phase_frames=0
var pass_through_frames := 0
var air_dashes_used := 0
var cumulative_hurt := 0.0
var river_water: float:
	get: return float(ext.get("river_water", 200.0))
	set(value): ext["river_water"] = value
const RIVER_MAX := 500.0
var river_parry_spent: bool:
	get: return bool(ext.get("river_parry_spent", false))
	set(value): ext["river_parry_spent"] = value
var profile_parry_spent := false
var river_parry_tick: int:
	get: return int(ext.get("river_parry_tick", 0))
	set(value): ext["river_parry_tick"] = value
var move_clean_contact := false
var ordinary_jump := false
var river_sealed: bool:
	get: return bool(ext.get("river_sealed", false))
	set(value): ext["river_sealed"] = value
var fy_phase2_timer: int:
	get: return int(ext.get("fy_phase2_timer", 0))
	set(value): ext["fy_phase2_timer"] = value
var wuzhi_hit_stacks: int:
	get: return int(ext.get("wuzhi_hit_stacks", 0))
	set(value): ext["wuzhi_hit_stacks"] = value
var lg_phase: int:
	get: return int(ext.get("lg_phase", 1))
	set(value): ext["lg_phase"] = value
var lg_berserk: int:
	get: return int(ext.get("lg_berserk", 0))
	set(value): ext["lg_berserk"] = value
var lg_exhausted: bool:
	get: return bool(ext.get("lg_exhausted", false))
	set(value): ext["lg_exhausted"] = value
var lg_analyze_cd: int:
	get: return int(ext.get("lg_analyze_cd", 0))
	set(value): ext["lg_analyze_cd"] = value
var reflected_projectile := false
var clean_hit := false
var pushbox_half_width=40.0
var unpaid_cost=0.0
var cast_serial=0
var normal_hits=0
const LEGACY_NORMAL_SLOTS=["砍1","砍2","砍3","砍4","砍5"]
const NORMAL_SLOTS=LEGACY_NORMAL_SLOTS+["砍6"]
const RHYTHM_SCRIPT="res://scripts/battle/combo_rhythm_controller.gd"
const ComboRhythm = preload(RHYTHM_SCRIPT)
var rhythm
var rhythm_id: String
var queued_normal_slot := ""
var sprint_pose: Dictionary = {}
var guard_meter_max := 180.0
var guard_meter := 180.0
var guard_recovery_delay := 0
var guard_crushed := false
var prev_x := 0.0
var prev_y := 0.0
var hit_flash_ticks := 0
var hit_flash_total := 0
var hit_flash_peak := 0.0
var hit_flash_color := Color.WHITE
var hit_flash_keep_body := false
var hit_shake_axis := Vector2.RIGHT
var wall_bounce_spent := false
var wall_launch_direction := 0
var impact_hold := 0
const MELEE_SLOTS=NORMAL_SLOTS+["跳砍","砍技1","砍技2","背身","派生3","派生4"]
var normal_previous=""
var normal_previous_age=0
var normal_previous_shared=0
var normal_follow_press_age=-1
var normal_accept_step=-1
var normal_press_step=-1
var last_attack_press_step=-1
var normal_contact_age=-1
var normal_contact_kind=""
var jump_windup=0
var jump_age=0
var jump_direction=0
var landing_frames=0
var air_attack_hit=false
var juggle_hits=0
var flight_age=0
var bounced=false
var tech_frames=0
var backstep_cooldown=0
var backstep_origin_face=0
var backstep_charge=0
var impact_type=0
var turn_window=0
var gravity := true
var heavy_hurt := false
var next := {}
var used := {}
var pending := {}
var held := {}
var signal_fx := []
var display_name := ""
var banner := 0
var strike_branch := ""
var trigger_box := ""
var touch_branch := ""
var contact := false
var locked := false
const FREE = ["站立","走","防御","防御恢复","跳","跳中","落","落地","起身"]
const SUPER_QI_COST = {"必杀":100, "上必杀":100, "超必杀":300, "空中必杀":100}
const GUARD_RELEASE_TICKS := 12
const CANCEL = {"setZhao1":"招1","setZhao2":"招2","setZhao3":"招3","setSkill1":"砍技1","setSkill2":"砍技2","setBisha":"必杀","setBishaUP":"上必杀","setBishaSUPER":"超必杀","setDash":"瞬步"}
func _init(index: int, packs: Array, start_x: float, rules: Dictionary, combat_profiles: Dictionary, base_id: String, manifest_override = null):
	registry = FighterRegistryScript.shared()
	base_moves = rules
	profiles = combat_profiles
	hero = index
	base_profile_id = base_id
	if manifest_override is String and manifest_override != "":
		manifest = registry.load_manifest_from_path(manifest_override)
	elif manifest_override != null:
		manifest = manifest_override
		registry.register_manifest(manifest)
	else:
		manifest = registry.get_manifest(base_id)
	if manifest != null and base_profile_id == "":
		base_profile_id = manifest.id
	forms = packs if not packs.is_empty() else [_build_fallback_pack()]
	data = forms[0]
	x = start_x
	prev_x = start_x
	prev_y = 0.0
	rhythm_id = str(get_instance_id())
	if ResourceLoader.exists(RHYTHM_SCRIPT):
		rhythm = load(RHYTHM_SCRIPT).new()
	_sync_handlers_for_base(true)
	refresh_profile()
	play("站立")

func _build_fallback_pack() -> Dictionary:
	var labels := {}
	var frames_arr := []
	var base_slots := ["站立","走","防御","防御恢复","起跳","跳","跳中","落","落地","起身","被打","击飞","击飞_落","击飞_弹","击飞_倒","击飞_起","瞬步","万解","摔1"]
	var chain_slots: Array = manifest.get_normal_chain() if manifest != null else NORMAL_SLOTS
	for s in base_slots:
		if not labels.has(s):
			frames_arr.append({"events": [], "boxes": {}, "hit": [], "hurt": [[-28, -110, 28, 0]]})
			labels[s] = frames_arr.size()
	for s in chain_slots:
		var slot_s := str(s)
		if not labels.has(slot_s):
			frames_arr.append({"events": [], "boxes": {}, "hit": [], "hurt": [[-28, -110, 28, 0]]})
			labels[slot_s] = frames_arr.size()
	if manifest != null:
		var slots := {}
		for definition in manifest.forms:
			slots.merge(manifest.get_moves_for_form(str(definition["id"])))
		for s in slots:
			var slot_s := str(s)
			if not labels.has(slot_s):
				frames_arr.append({"events": [], "boxes": {}, "hit": [], "hurt": [[-28, -110, 28, 0]]})
				labels[slot_s] = frames_arr.size()
	return {"labels": labels, "frames": frames_arr, "defs": {}}

func _sync_handlers_for_base(reset_ext: bool = false) -> void:
	if registry == null:
		registry = FighterRegistryScript.shared()
	if manifest == null or (base_profile_id != "" and manifest.id != base_profile_id):
		var found = registry.get_manifest(base_profile_id)
		if found != null:
			manifest = found
	var phase_id := "phase_generic"
	if manifest != null:
		phase_id = str(manifest.handlers.get("phase", "phase_generic"))
	elif profiles.has(base_profile_id):
		phase_id = str(profiles[base_profile_id].get("transform_rule", {}).get("tracker", "phase_generic"))
	phase_handler = registry.get_phase_handler(phase_id)
	if reset_ext:
		phase_handler.init_state(self)

func get_form_count() -> int:
	if manifest != null:
		return maxi(1, manifest.form_count())
	var rule: Dictionary = profiles.get(base_profile_id, {}).get("transform_rule", {})
	var phase_profiles = rule.get("phase_profiles", [])
	return maxi(1, phase_profiles.size()) if phase_profiles is Array else 1

func get_normal_slots() -> Array:
	return normal_slots if not normal_slots.is_empty() else NORMAL_SLOTS

func is_normal_slot(slot: String) -> bool:
	return slot in get_normal_slots()

func is_melee_slot(slot: String) -> bool:
	return is_normal_slot(slot) or slot in ["跳砍","砍技1","砍技2","背身","派生3","派生4"]

func get_art_config() -> Dictionary:
	if manifest != null:
		return manifest.get_art_config(profile_id)
	return profile.get("art", {})

func get_vfx_config() -> Dictionary:
	if manifest != null:
		return manifest.get_vfx_config(profile_id)
	return profile.get("vfx_palette", {})

func get_ai_config() -> Dictionary:
	if manifest != null:
		return manifest.get_ai_config(profile_id)
	return profile.get("ai", {})

func get_combat_config() -> Dictionary:
	return profile.get("combat", {})

func get_transform_config() -> Dictionary:
	if profile.has("transform_rule") and profile["transform_rule"] is Dictionary:
		return profile["transform_rule"]
	if manifest != null:
		return manifest.get_transform_config(profile_id)
	return {}

func get_counter_config() -> Dictionary:
	if profile.has("counter_policy") and profile["counter_policy"] is Dictionary:
		return profile["counter_policy"]
	if manifest != null:
		return manifest.get_counter_config(profile_id)
	return {}

func get_gauges_config() -> Array:
	if manifest != null:
		return manifest.get_gauges(profile_id)
	var g = profile.get("gauges", [])
	return g if g is Array else []

func get_locomotion_family() -> String:
	var art_cfg := get_art_config()
	var fam := str(art_cfg.get("locomotion_family", ""))
	if fam != "":
		return fam
	return base_profile_id if base_profile_id != "" else profile_id

func get_peak_cell(segment: int) -> int:
	if manifest != null:
		return manifest.get_peak_cell(profile_id, segment, get_normal_slots().size())
	return 9

func get_air_chase_stop_dist() -> float:
	return float(get_combat_config().get("air_chase_stop_dist", 52.0))

func get_normal_reach_scale() -> float:
	return maxf(0.5, float(get_combat_config().get("normal_reach_scale", get_transform_config().get("normal_reach_scale", 1.0))))

func get_normal_height_scale() -> float:
	return maxf(0.5, float(get_combat_config().get("normal_height_scale", get_transform_config().get("normal_height_scale", 1.0))))

func get_normal_damage_scale() -> float:
	return maxf(0.1, float(get_transform_config().get("normal_damage_scale", 1.0)))

func snapshot_prev_render_pos() -> void:
	prev_x = x
	prev_y = y

func render_pos(alpha: float) -> Vector2:
	if alpha >= 0.999 or absf(x - prev_x) > 120.0 or absf(y - prev_y) > 120.0:
		return Vector2(x, y)
	var t: float = clampf(alpha, 0.0, 1.0)
	return Vector2(lerpf(prev_x, x, t), lerpf(prev_y, y, t))

static func resolve_guard_config(rules: Dictionary) -> Dictionary:
	var defaults := {
		"max": 180.0,
		"chip_rate": 0.0,
		"super_chip_rate": 0.0,
		"recovery_delay": 45,
		"recovery_rate": 1.6,
		"crush_stun_ticks": int(rules.get("guard_crush_stun_ticks", 42)),
		"drain_normal_min": 8.0,
		"drain_normal_max": 15.0,
		"drain_special_min": 14.0,
		"drain_special_max": 22.0,
		"drain_super100_min": 16.0,
		"drain_super100_max": 24.0,
		"drain_super300_min": 20.0,
		"drain_super300_max": 28.0,
	}
	var raw = rules.get("guard_config", {})
	if not (raw is Dictionary) or raw.is_empty():
		return defaults
	var out := defaults.duplicate()
	for k in out:
		if raw.has(k):
			out[k] = int(raw[k]) if out[k] is int else float(raw[k])
	if raw.has("max_guard") and not raw.has("max"):
		out["max"] = float(raw["max_guard"])
	return out

func get_move_speed_scale() -> float:
	var scale := float(get_combat_config().get("move_speed_scale", 1.0))
	return scale * (1.0 - 0.06 * int(ext.get("frost_stacks", 0)))

func guard_cfg() -> Dictionary:
	var cfg := resolve_guard_config(movement)
	var combat := get_combat_config()
	cfg["max"] = float(combat.get("guard_max_override", cfg["max"]))
	cfg["recovery_rate"] *= float(combat.get("guard_recovery_scale", 1.0))
	return cfg

func sync_guard_config(reset_meter: bool = false) -> float:
	var cfg: Dictionary = guard_cfg()
	guard_meter_max = maxf(1.0, float(cfg.get("max", 180.0)))
	if reset_meter:
		guard_meter = guard_meter_max
		guard_recovery_delay = 0
		guard_crushed = false
	else:
		guard_meter = clampf(guard_meter, 0.0, guard_meter_max)
	return guard_meter_max

func compute_guard_drain(source, slot: String, power: float, _hit_type: int, is_projectile: bool) -> float:
	var cfg: Dictionary = guard_cfg()
	if slot == "超必杀":
		return clampf(18.0 + power * 0.08, float(cfg.get("drain_super300_min", 20.0)), float(cfg.get("drain_super300_max", 28.0)))
	if slot in ["必杀", "上必杀", "空中必杀"]:
		return clampf(14.0 + power * 0.06, float(cfg.get("drain_super100_min", 16.0)), float(cfg.get("drain_super100_max", 24.0)))
	var is_norm: bool = (source != null and source.is_normal_slot(slot)) or slot in NORMAL_SLOTS or slot == "跳砍"
	if is_norm and not is_projectile:
		return clampf(6.0 + power * 0.14, float(cfg.get("drain_normal_min", 8.0)), float(cfg.get("drain_normal_max", 15.0)))
	return clampf(12.0 + power * 0.12, float(cfg.get("drain_special_min", 14.0)), float(cfg.get("drain_special_max", 22.0)))

static func _is_stage9_qi_config(qe: Dictionary) -> bool:
	if qe.is_empty():
		return false
	for k in ["hit_base", "hit_per_power", "hit_cap", "block_atk_base", "block_def_base", "hurt_base", "hurt_per_dmg", "passive_active", "round_carry_ratio", "clash_qi", "parry_qi"]:
		if qe.has(k):
			return true
	if float(qe.get("start_qi", 0.0)) > 0.0 or float(qe.get("hit_qi_gain_cap", 0.0)) > 10.0 or float(qe.get("parry_qi_gain", 0.0)) > 18.0 or float(qe.get("passive_qi_per_tick", 0.0)) > 0.0:
		return true
	return false

static func resolve_qi_economy(rules: Dictionary) -> Dictionary:
	var defaults := {
		"max_qi": 300.0,
		"start_qi": 50.0,
		"round_carry_ratio": 0.65,
		"hit_base": 7.0,
		"hit_per_power": 0.20,
		"hit_cap": 22.0,
		"block_atk_base": 4.0,
		"block_atk_per_power": 0.10,
		"block_atk_cap": 12.0,
		"block_def_base": 5.0,
		"block_def_per_power": 0.12,
		"block_def_cap": 14.0,
		"hurt_base": 5.0,
		"hurt_per_dmg": 0.14,
		"hurt_cap": 22.0,
		"passive_active": 0.04,
		"clash_qi": 24.0,
		"parry_qi": 32.0,
		"super_gives_qi": false,
	}
	var raw = rules.get("qi_economy", {})
	if not (raw is Dictionary) or not _is_stage9_qi_config(raw):
		return defaults
	var out := defaults.duplicate()
	var aliases := {
		"max_qi": ["max_qi"],
		"start_qi": ["start_qi"],
		"round_carry_ratio": ["round_carry_ratio", "carry_ratio"],
		"hit_base": ["hit_base", "hit_qi_gain_base"],
		"hit_per_power": ["hit_per_power", "hit_qi_gain_per_power"],
		"hit_cap": ["hit_cap", "hit_qi_gain_cap"],
		"block_atk_base": ["block_atk_base", "guard_atk_qi_base", "block_attacker_base"],
		"block_atk_per_power": ["block_atk_per_power", "guard_atk_qi_per_power", "block_attacker_per_power"],
		"block_atk_cap": ["block_atk_cap", "guard_atk_qi_cap", "block_attacker_cap"],
		"block_def_base": ["block_def_base", "guard_qi_gain_base", "block_defender_base"],
		"block_def_per_power": ["block_def_per_power", "guard_qi_gain_per_power", "block_defender_per_power"],
		"block_def_cap": ["block_def_cap", "guard_qi_gain_cap", "block_defender_cap"],
		"hurt_base": ["hurt_base", "hurt_qi_gain_base"],
		"hurt_per_dmg": ["hurt_per_dmg", "hurt_per_damage", "hurt_qi_gain_per_damage", "hurt_qi_gain_per_dmg"],
		"hurt_cap": ["hurt_cap", "hurt_qi_gain_cap"],
		"passive_active": ["passive_active", "passive_active_per_tick", "passive_qi_per_tick"],
		"clash_qi": ["clash_qi", "clash_bonus", "clash_qi_gain"],
		"parry_qi": ["parry_qi", "parry_bonus", "parry_qi_gain"],
	}
	for canonical in aliases:
		for k in aliases[canonical]:
			if raw.has(k):
				out[canonical] = float(raw[k])
				break
	if raw.has("super_gives_qi"):
		out["super_gives_qi"] = bool(raw["super_gives_qi"])
	if not raw.has("clash_qi") and not raw.has("clash_bonus") and not raw.has("clash_qi_gain") and rules.has("clash_qi_gain"):
		var cg := float(rules["clash_qi_gain"])
		if cg > 12.0:
			out["clash_qi"] = cg
	return out

func qi_cfg() -> Dictionary:
	return resolve_qi_economy(movement)

func get_parry_qi_gain() -> float:
	if not movement.get("stage5a", false):
		return 20.0
	return float(qi_cfg().get("parry_qi", 32.0))

func is_exhausted() -> bool:
	return phase_handler.is_exhausted(self) if phase_handler != null else bool(ext.get("exhausted", false))

func is_berserk_active() -> bool:
	return phase_handler.is_berserk_active(self) if phase_handler != null else false

func is_parry_spent() -> bool:
	return counter_handler.is_parry_spent(self) if counter_handler != null else profile_parry_spent

func is_airborne() -> bool:
	return y < 0.0 and (support_platform.is_empty() or y != float(support_platform.y_offset) or not _over_platform(support_platform, x) or vy != 0.0)

func _over_platform(platform: Dictionary, at_x: float) -> bool:
	return at_x >= float(platform.x_min) and at_x <= float(platform.x_max)

func _detach_unsupported_platform() -> void:
	if not support_platform.is_empty() and is_airborne():
		support_platform = {}
		landing_frames = 0

func shadow_floor(at: Vector2) -> float:
	var plane := 0.0
	for platform in platforms:
		var top := float(platform.y_offset)
		if top >= at.y and top < plane and _over_platform(platform, at.x):
			plane = top
	return plane

func _landing_platform(before_y: float) -> Dictionary:
	var surface: Dictionary = {}
	var highest := 0.0
	if platform_drop_ticks == 0 and vy >= 0.0:
		for platform in platforms:
			var top := float(platform.y_offset)
			if top < highest and before_y <= top + 4.0 and y >= top and _over_platform(platform, x):
				surface = platform
				highest = top
	return surface

func reset_transient() -> void:
	combo = 0
	combo_time = 0
	prior_combo.clear()
	wall_bounce_spent = false
	sync_guard_config(true)
	normal_previous = ""
	normal_previous_age = 0
	normal_previous_shared = 0
	normal_follow_press_age = -1
	normal_accept_step = -1
	normal_press_step = -1
	normal_contact_age = -1
	normal_contact_kind = ""
	queued_normal_slot = ""
	hit_shake_ticks = 0
	hit_shake_amp = 0.0
	hit_shake_total = 0
	hit_flash_ticks = 0
	hit_flash_total = 0
	hit_flash_peak = 0.0
	hit_flash_color = Color.WHITE
	hit_flash_keep_body = false
	hit_shake_axis = Vector2.RIGHT
	if rhythm != null:
		rhythm.reset(rhythm_id)

func replay_snapshot() -> Dictionary:
	return {
		"base_profile_id": base_profile_id,
		"profile_id": profile_id,
		"form": form,
		"form_index": form_index,
		"transformed": transformed,
		"x": x, "y": y, "vx": vx, "vy": vy, "face": face,
		"hp": hp, "hp_max": hp_max, "qi": qi,
		"stamina": stamina, "guard_meter": guard_meter, "guard_meter_max": guard_meter_max,
		"support": support, "action": action, "frame": frame,
		"elapsed": elapsed, "stun": stun, "invul": invul,
		"combo": combo, "max_combo": max_combo,
		"damage_dealt": damage_dealt, "parry_count": parry_count,
		"ext": ext.duplicate(true),
	}

func set_form_index(index: int) -> void:
	var target: int = clampi(index, 0, maxi(0, get_form_count() - 1))
	phase_handler.select_form(self, target)
	form = int(target > 0)
	transformed = target > 0
	refresh_profile()

func refresh_profile():
	_sync_handlers_for_base(false)
	var target_idx: int = phase_handler.resolve_form_index(self) if phase_handler != null else 0
	var id := ""
	if manifest != null:
		var form_def: Dictionary = manifest.get_form_at(target_idx)
		id = str(form_def.get("id", base_profile_id))
	else:
		var rule: Dictionary = profiles.get(base_profile_id, {}).get("transform_rule", {})
		var phase_profiles: Array = rule.get("phase_profiles", [base_profile_id])
		id = str(phase_profiles[clampi(target_idx, 0, maxi(0, phase_profiles.size() - 1))])
	if id == profile_id and form_index == target_idx and not profile.is_empty():
		return
	form_index = target_idx
	ext["form_index"] = target_idx
	profile_id = id
	profile = manifest.build_profile_dict(id, profiles) if manifest != null else profiles.get(id, {})
	normal_slots = manifest.get_normal_chain(id) if manifest != null else NORMAL_SLOTS.duplicate()
	if rhythm != null:
		rhythm.set_normal_chain(rhythm_id, normal_slots)
	var counter_cfg: Dictionary = get_counter_config()
	var counter_id := str(counter_cfg.get("handler", counter_cfg.get("kind", "counter_generic")))
	counter_handler = registry.get_counter_handler(counter_id)
	counter_handler.init_state(self)
	moves = base_moves.duplicate(true)
	for label in profile.get("moves", {}):
		if not moves.has(label):
			moves[label] = {}
		moves[label].merge(profile.moves[label], true)
		if bool(get_combat_config().get("scale_skill_bounds", false)) and not is_normal_slot(label):
			for key in ["reach", "width", "height"]:
				if moves[label].has(key):
					moves[label][key] *= get_normal_height_scale() if key == "height" else get_normal_reach_scale()
		var raw_hits = moves[label].get("hit_frames", [])
		moves[label]["hit_frames"] = raw_hits.map(func(frame_index): return int(frame_index)) if raw_hits is Array else []
		if not moves[label].has("slot"):
			moves[label]["slot"] = label
		moves[label]["profile_id"] = id
	var pack_idx: int = int(profile.get("transform_rule", {}).get("pack_index", 0))
	data = forms[clampi(pack_idx, 0, maxi(0, forms.size() - 1))]
	pending.clear()
	commands.clear()
	repeat_until.clear()
	chain_follow = ""
	route_index = -1
	route_progress = 0
	notice = ""
	notice_ticks = 0
	ordinary_jump = false
	reset_transient()
	signal_fx.append(["profile", id])

func backing_label(label: String) -> String:
	if label == "背身" and (not data.labels.has(label) or not get_art_config().get("native_body", false)):
		label = "砍技1"
	if data.labels.has(label):
		return label
	if is_normal_slot(label):
		var slots := get_normal_slots()
		var idx := slots.find(label)
		for prev in range(idx - 1, -1, -1):
			var candidate := str(slots[prev])
			if data.labels.has(candidate):
				return candidate
	if moves.get(label, {}).get("frames", 0) > 0 and data.labels.has("站立"):
		return "站立"
	return ""

func show_notice(message: String):
	notice=message
	notice_ticks=90
	signal_fx.append(["log","command_reject %s %s"%[profile_id,message]])

func current_route() -> Array:
	return [] if route_index<0 else profile.routes[route_index]

func open_route() -> bool:
	return route_index>=0 and route_progress<current_route().size() and tick<=route_tick

func route_for(label: String) -> String:
	if not open_route():return label
	var route=current_route()
	if route_progress>=route.size() or route[route_progress]!=label:return label
	return "派生"+str(3+route_index) if route_progress==route.size()-1 else label

func register_route_contact(slot: String):
	for i in profile.get("routes",[]).size():
		if profile.routes[i][0]!=slot:continue
		route_index=i
		route_progress=1
		route_tick=tick+8
		return
	if open_route() and route_progress>1 and current_route()[route_progress-1]==slot:route_tick=tick+50

func uses_river_parry() -> bool:
	return counter_kind()=="river"

func uses_dragon_parry() -> bool:
	return counter_kind()=="dragon"

func counter_kind() -> String:
	var policy: Dictionary = get_counter_config()
	return str(policy.get("kind", "profile"))

func try_command(button: String) -> bool:
	if not commands.has(button):return false
	var entry=commands[button]
	var label=str(entry.label)
	var slots := get_normal_slots()
	if label=="normal":
		if uses_rhythm() and is_normal_slot(action):
			var following=next_normal_slot()
			if rhythm.buffer_normal_input(rhythm_id,elapsed,following):
				queued_normal_slot=following
				consume([button])
			elif following.is_empty():
				consume([button])
			return false
		var first_normal := str(slots[0]) if not slots.is_empty() else "砍1"
		var continuation=chain_follow if movement.get("stage4d",false) and not locked and tick<chain_expires and chain_follow!="" else first_normal
		label=next.get("attack",continuation)
	if label=="摔1" and not entry.get("within_throw",false):return false
	if label=="超必杀" and is_airborne():return false
	if label in ["跳砍","跳招","空中必杀"] and not is_airborne():return false
	var base=label
	var route_direction=bool(get_transform_config().get("directional_routes",false)) or entry.get("neutral",true)
	if route_direction:label=route_for(label)
	if label == "空中必杀" and not moves.has(label):
		show_notice("请落地后释放必杀")
		consume([button])
		return false
	var routed=route_direction and (label!=base or (open_route() and current_route()[route_progress]==base))
	if routed:
		if route_progress==1 and tick<route_tick-6:return false
		if route_progress>1 and current_route()[route_progress-1]==move.get("slot",""):
			var strikes=move.get("hit_frames",[])
			var minimum=4 if strikes.is_empty() else int(strikes[0])
			if elapsed<minimum:return false
	if not can(label) and not routed:return false
	if movement.get("stage4d",false) and (tick<int(repeat_until.get(label,0)) or
			(counter_handler != null and counter_handler.is_repeat_locked(self, label))):
		consume([button])
		return false
	var cost=float(moves.get(label,{}).get("qi",0))
	if not can_afford(cost):
		show_notice("%s需 %d 气／当前 %d"%[moves[label].name,cost,qi])
		consume([button])
		return false
	if not act(label,-1,routed,entry.face):
		if counter_handler != null and counter_handler.should_consume_on_fail(self, base):
			consume([button])
		return false
	if routed:
		if label!=base:
			signal_fx.append(["log","route_finish %s %s"%[profile_id,move.get("move_id",label)]])
			route_index=-1
		else:
			route_progress+=1
			route_tick=tick+50
	var used_buttons=[button]
	if base=="摔1":used_buttons.append("dash")
	consume(used_buttons)
	return true

func queue_commands(other, down: Dictionary, pressed: Dictionary):
	var low=down.get("down",false) or pressed.get("down",false)
	var up=down.get("up",false) or pressed.get("up",false)
	var dir=int(down.get("right",false) or pressed.get("right",false))-int(down.get("left",false) or pressed.get("left",false))
	var air=is_airborne() and landing_frames==0
	var throw_reach=absf(other.y-y)<70 and absf(other.x-x)<=float(movement.get("throw_range",96))
	if pressed.get("attack",false):
		var label="normal"
		if air:label="跳砍"
		elif throw_reach and (pressed.get("dash",false) or (not dash_cancel_open() and (held.get("dash",false) or pending.has("dash")))):label="摔1"
		elif up:label="砍技2"
		elif low:label="砍技1" if dir==face and moves.has("砍技1") else "背身"
		commands.attack={"label":label,"face":face,"within_throw":throw_reach,"neutral":dir==0 and not low and not up}
	if pressed.get("skill",false):
		commands.skill={"label":"跳招" if air else ("招2" if low else ("招3" if up else "招1")),"face":face,"neutral":dir==0 and not low and not up}
	if pressed.get("super",false):
		var landing_super=air and low and open_route() and current_route()[route_progress]=="超必杀"
		commands.super={"label":"空中必杀" if air and not landing_super else ("超必杀" if low else ("上必杀" if up else "必杀")),"face":face,"neutral":dir==0 and not low and not up}
		if landing_super:pending.super=15
func play(label: String):
	var backing=backing_label(label)
	if backing=="":return
	if label == "防御恢复":
		guard_release_cell = clampi(animation_step / 4, 0, 3) if action == "防御" else 0
	if movement.get("stage5c", false) and action == "瞬步" and dash_remaining == 1:
		x = dash_destination
	action=label
	if label!="走":
		locomotion.reset()
		sprint_pose.clear()
	walk_distance = 0.0
	walk_sample_x = x
	queued_normal_slot=""
	dash_remaining=0
	dash_cross_direction=0
	dash_arrival_face=0
	dash_target_y=INF
	dash_follow_launch=false
	normal_previous=""
	normal_previous_age=0
	normal_previous_shared=0
	normal_follow_press_age=-1
	normal_accept_step=-1
	normal_press_step=-1
	normal_contact_age=-1
	normal_contact_kind=""
	animation_step=0
	unpaid_cost=0
	move=moves.get(label,{})
	elapsed=0
	if uses_rhythm() and is_normal_slot(label) and not move.get("hit_frames",[]).is_empty():
		# The controller validates the predecessor and starts a fresh buffer per segment.
		# Clearing before this call loses the committed beat of every preceding strike.
		rhythm.on_normal_start(rhythm_id,label,move,int(move.hit_frames[0]),get_normal_slots())
	elif rhythm != null:
		rhythm.reset(rhythm_id)
	made_contact_at=-1
	move_clean_contact=false
	if counter_handler != null:
		counter_handler.on_play_reset(self)
	frame=int(data.labels[backing])
	last=data.frames.size()
	for value in data.labels.values():
		if int(value)>frame: last=mini(last,int(value)-1)
	next.clear()
	used.clear()
	steel=phase_handler.has_berserk_steel(self) if phase_handler != null else false
	contact=false
	strike_branch=""
	trigger_box=""
	touch_branch=""
	locked=not action in FREE
	gravity=true
	if move.has("name"):
		display_name=move.name
		banner=36
func row() -> Dictionary:
	return data.frames[clampi(frame-1,0,data.frames.size()-1)]
func dash_cancel_open() -> bool:
	if not movement.get("stage4d", false) or action != "瞬步" or not move.is_empty():
		return false
	if movement.get("stage5c", false):
		return dash_remaining <= 1
	return animation_step + 1 >= int(movement.dash_cancel_tick)

func can(label: String) -> bool:
	return stun==0 and not is_exhausted() and (not locked or next.has(label) or dash_cancel_open())

func can_afford(cost: float) -> bool:
	return qi>=cost if movement.get("stage5a",false) else qi+0.0001>=cost

func act(label: String, cost: float=-1.0, route_cancel: bool=false, command_face: int=0) -> bool:
	if cost<0:cost=moves.get(label,{}).get("qi",0)
	if movement.get("stage5a",false) and SUPER_QI_COST.has(label) and not get_combat_config().get("explicit_super_costs", false):cost=SUPER_QI_COST[label]
	var backing=backing_label(label)
	if backing=="" or stun>0 or not (route_cancel or can(label) or (label=="背身" and can(backing))) or not can_afford(cost):return false
	if command_face!=0 and not (movement.get("stage5c", false) and dash_cancel_open()):face=command_face
	if movement.get("stage4d",false) and tick<int(repeat_until.get(label,0)):return false
	if counter_handler != null and not counter_handler.can_start_counter(self, label):
		return false
	if label=="背身" and (backstep_cooldown>0 or space_lock>0):return false
	if label=="背身" and moves.get(label,{}).get("style","")=="profile_action":backstep_cooldown=100
	if label=="万解" and (space_lock>0 or not can_manual_transform()):return false
	var old_backstep=label=="背身" and moves.get(label,{}).get("style","")!="profile_action"
	var delayed=cost>0 and moves.get(label,{}).has("startup") and not (movement.get("stage5c",false) and SUPER_QI_COST.has(label))
	if not delayed and not old_backstep:qi=maxf(0,qi-cost)
	var slots := get_normal_slots()
	if not slots.is_empty() and label==str(slots[0]):normal_hits=0
	if moves.get(label,{}).get("style")=="five_swords":wuzhi_hit_stacks=0
	cast_serial+=1
	profile_parry_spent=false
	if locked:signal_fx.append(["log","cancel_ok %s → %s"%[action,label]])
	var previous_action=action
	var previous_age=elapsed
	var shared=normal_follow_preview_count()
	play("砍技1" if old_backstep else label)
	var segment=slots.find(label)
	if movement.get("stage4d",false):
		var repeat_ticks=int(move.get("repeat_lock_ticks",0))
		if repeat_ticks>0:repeat_until[label]=tick+repeat_ticks
		chain_follow=""
	if counter_handler != null:
		counter_handler.on_counter_start(self, label)
	if segment>=0:
		vx=0.0
		normal_accept_step=tick+1
		normal_press_step=last_attack_press_step
		if segment>0 and previous_action==str(slots[segment-1]):
			normal_previous=previous_action
			normal_previous_age=previous_age
			normal_previous_shared=shared
	if delayed and not old_backstep:unpaid_cost=cost
	if old_backstep:
		move=moves[label]
		if counter_handler != null:
			move = counter_handler.backstep_phase_merge(self, move)
		banner=36
		display_name=move.name
		backstep_origin_face=0
		backstep_charge=0
	if label=="瞬步" and movement.get("stage5a",false):signal_fx.append(["afterimage",x,y,face])
	signal_fx.append(["move",label,move])
	
	return true
func uses_rhythm() -> bool:
	return movement.get("stage5c",false) and rhythm!=null

func next_normal_slot() -> String:
	var slots := get_normal_slots()
	var segment=slots.find(action)
	return str(slots[segment+1]) if segment>=0 and segment<slots.size()-1 else ""

func normal_follow_preview_count() -> int:
	if uses_rhythm():return 0
	if normal_follow_press_age<0 or not pending.has("attack") or not is_normal_slot(action):return 0
	var first_contact=int(move.hit_frames[0])
	var recovery=maxi(normal_follow_press_age,maxi(first_contact,normal_contact_age))
	return clampi(elapsed-recovery,0,2)

func normal_cancel_window() -> bool:
	if elapsed < ComboRhythm.last_spawn_tick(move):
		return false
	var window=move.get("hit_cancel_window",move.get("cancel_window",[])) if move_clean_contact else move.get("cancel_window",[])
	if window.size()!=2:return false
	var first=int(window[0])-1
	if movement.get("stage4d",false) and is_normal_slot(action) and not contact and not move_clean_contact and not move.hit_frames.is_empty():
		first=maxi(first,int(move.hit_frames[0]))
	return elapsed>=first and elapsed<=int(window[1])-1

func update_move_cancels():
	if uses_rhythm() and is_normal_slot(action):
		next.clear()
		var hit_cancel: bool = rhythm.special_cancel_open(rhythm_id, elapsed, move_clean_contact)
		var cancel_open: bool = hit_cancel if move_clean_contact else normal_cancel_window()
		if cancel_open:
			for label in move.get("cancel_into",[]):
				if not is_normal_slot(label) and backing_label(label)!="":next[label]=true
		if hit_cancel:
			next["瞬步"]=true
			next["跳"]=true
		return
	if movement.get("stage4d",false) and move.has("cancel_into"):
		next.clear()
		if not normal_cancel_window():return
		for label in move.cancel_into:
			if backing_label(label)=="" or label==action:continue
			next[label]=true
			if is_normal_slot(label):next["attack"]=label
		return
	var slots := get_normal_slots()
	if not is_normal_slot(action) or slots.size() < 2 or not moves.has(str(slots[slots.size()-1])):return
	next.clear()
	if not normal_cancel_window():return
	if move_clean_contact and action in ["砍3","砍4"]:next["派生"+action.right(1)]=true
	for label in ["背身","砍技1","砍技2","招1","招2","招3","必杀","上必杀"]:next[label]=true
	var following=next_normal_slot()
	if following!="" and backing_label(following)!="":
		next["attack"]=following
		next[following]=true

func consume(keys: Array):
	for key in keys:
		pending.erase(key)
		commands.erase(key)
func awakening_ticks() -> int:
	return int(ext.get("awakening_ticks", 0))

func manual_transform_disabled(config: Dictionary) -> bool:
	# Older Fang Yuan manifests also follow the revival-only rule.
	return base_profile_id == "fy" or str(config.get("manual", "")) == "never" \
		or (config.has("awakening_form") and int(config["awakening_form"]) < 0)

func can_awaken() -> bool:
	var config := get_transform_config()
	if manual_transform_disabled(config):
		return false
	var target := int(config.get("awakening_form", -1))
	if target <= form_index or target >= get_form_count() or ext.get("active_awakened", false):
		return false
	if qi < AWAKENING_COST or hp <= 0.0 or stun > 0 or impact_hold > 0 or jump_windup > 0 or is_airborne() or is_exhausted():
		return false
	return action in ["站立", "走"] or (is_normal_slot(action) and (normal_cancel_window() or awakening_ticks() > 0))

func update_awakening(other, down: Dictionary, pressed: Dictionary) -> bool:
	var charge := awakening_ticks()
	var directional := bool(down.get("down", false) or down.get("up", false) or pressed.get("down", false) or pressed.get("up", false))
	if not can_awaken() or not (down.get("attack", false) and down.get("jump", false)) or directional:
		ext.erase("awakening_ticks")
		if charge in range(1, 6) and can_awaken() and not directional:
			if down.get("jump", false):
				pressed["jump"] = true
			elif down.get("attack", false):
				pressed["attack"] = true
		return false
	if charge == 0 and not (pressed.get("attack", false) or pressed.get("jump", false)):
		return false
	charge += 1
	consume(["attack", "jump"])
	vx = 0.0
	if action == "走":
		play("站立")
	if charge == AWAKENING_CUE_TICK:
		signal_fx.append(["awakening_charge"])
	if charge < AWAKENING_TICKS:
		ext["awakening_ticks"] = charge
		return true
	var transform := get_transform_config()
	ext.erase("awakening_ticks")
	ext["active_awakened"] = true
	qi -= AWAKENING_COST
	set_form_index(int(transform["awakening_form"]))
	play("站立")
	display_name = str(transform.get("awakening_title", profile.get("title", "觉醒")))
	banner = 48
	invul = maxi(invul, 40)
	if absf(other.x - x) <= 228.0 and absf(other.y - y) <= 116.0 and other.invul == 0:
		var direction := face if is_equal_approx(x, other.x) else int(signf(other.x - x))
		other.x = clampf(other.x + direction * 82.0, other.left_edge, other.right_edge)
		other.vx = direction * 14.0
	signal_fx.append(["awakening_burst", str(transform.get("awakening_style", "energy"))])
	return true

func update_input(other, down: Dictionary, pressed: Dictionary):
	held=down
	if int(ext.get("frozen_ticks", 0)) > 0:
		return
	if awakening_ticks() > 0:
		pressed = pressed.duplicate()
	if update_awakening(other, down, pressed):
		return
	if pressed.get("attack",false):
		last_attack_press_step=tick+1
		var modifier=["up","down","jump","dash"].any(func(key):return down.get(key,false) or pressed.get(key,false))
		if not modifier and is_normal_slot(action) and not pending.has("attack"):
			normal_follow_press_age=elapsed
	if counter_handler != null:
		counter_handler.on_input_tick(self)
	update_move_cancels()
	for key in pressed:
		if pressed[key]:
			pending[key]=int(movement.get("normal_chain_buffer_ticks",5)) if key in ["attack","skill","super"] else 5
	queue_commands(other,down,pressed)
	var dir=int(down.get("right",false))-int(down.get("left",false))
	var low=down.get("down",false) or pressed.get("down",false)
	var up=down.get("up",false) or pressed.get("up",false)
	var modern=movement.get("stage4d",false)
	var stage5c=movement.get("stage5c",false)
	var a=pending.has("attack")
	var k=pending.has("jump")
	var dash=pending.has("dash")
	if not support_platform.is_empty() and not is_airborne() and stun == 0 and low and pressed.get("jump", false) and (not locked or action in ["防御", "落地"]):
		support_platform = {}
		platform_drop_ticks = 12
		landing_frames = 0
		vy = 2.0
		play("落")
		consume(["jump"])
		return
	var follow=move.get("jump_follow_ticks",[])
	var jump_follow=move_clean_contact and not follow.is_empty() and elapsed>=int(follow[0]) and elapsed<=int(follow[1])
	if turn_window>0 and dir!=0 and stun==0 and not (stage5c and action=="瞬步" and dash_remaining==1):face=dir
	if (pending.has("assist") or pending.has("assist_alt") or pending.has("assist_sword")) and support>=100 and cooldown==0 and stun==0:
		support=0
		var assist_index: int = 4 if pending.has("assist_sword") else assist * 2 + int(pending.has("assist_alt"))
		var cooldowns: Array = movement.get("assist_cooldowns", [])
		assist_recharge_ticks = int(cooldowns[assist_index]) if assist_index < cooldowns.size() else 720
		cooldown = assist_recharge_ticks
		signal_fx.append(["assist",assist_index])
		consume(["assist","assist_alt","assist_sword"])
	if is_exhausted():
		for button in pending.keys():consume([button])
		return
	if stun<=0:hurt_alternator=0
	if stage5c and dash and action=="防御" and space_lock==0 and try_dash(other,dir,low,up):
		consume(["dash"])
	elif stage5c and stun>0:
		if dash and qi>=100.0 and space_lock==0:
			qi-=100.0
			stun=0
			if guard_crushed:
				sync_guard_config(true)
			hurt_alternator=0
			impact_hold=0
			cumulative_hurt=0.0
			flight_age=0
			juggle_hits=0
			tech_frames=0
			wall_launch_direction=0
			begin_stage5c_dash(other,dir,low,false,18,true)
			consume(["dash","jump"])
	elif stun>0:
		var airborne=is_airborne() or tech_frames>0
		var escape_ready=cumulative_hurt>=float(movement.get("escape_hurt_threshold",360.0))
		var price=25 if escape_ready else (50 if airborne else 60)
		if (dash or (k and airborne)) and qi>=price and space_lock==0:
			qi-=price
			stun=0
			if guard_crushed:
				sync_guard_config(true)
			cumulative_hurt=0
			flight_age=0
			juggle_hits=0
			tech_frames=0
			if movement.get("stage5a",false):signal_fx.append(["afterimage",x,y,face])
			x=clampf(other.x-other.face*96,left_edge,right_edge)
			y=0
			vy=0
			jumps_used=0
			air_dashes_used=0
			play("瞬步")
			move={}
			invul=40
			consume(["dash","jump"])
	elif jump_windup>0 or landing_frames>0:
		if landing_frames>0 and low and not dash:
			landing_frames=0
			if action!="防御":play("防御")
			vx=0
	elif is_airborne():
		var follow_launch := dash_follow_launch and dash_cancel_open()
		if (air_chain or dash_cancel_open()) and (try_command("super") or try_command("skill") or try_command("attack")):
			if follow_launch and action == "跳砍":
				vx = other.vx
				vy = other.vy
				var hits: Array = move.get("hit_frames", [])
				var hold_pass: int = int(hits[0]) + 1 if not hits.is_empty() else 9
				pass_through_frames = maxi(pass_through_frames, hold_pass)
		elif dash and try_dash(other,dir,low,up):consume(["dash"])
		elif k and (not locked or dash_cancel_open() or (not modern and action=="瞬步" and animation_step>=int(movement.get("dash_cancel_tick",7)))):
			if modern and low:
				fast_fall=true
				vy=maxf(vy,float(movement.fast_fall_velocity))
				jumps_used=1+int(movement.get("max_air_jumps",1))
				play("落")
			else:start_air_jump(dir)
			consume(["jump"])
		elif modern and ordinary_jump and not locked and dir!=0:
			vx=move_toward(vx,dir*float(movement.air_steering_speed),float(movement.air_steering_accel))
	elif pressed.get("attack", false) and pressed.get(str(get_transform_config().get("special_transform_chord", "")), false) and can_manual_transform() and act("万解"):
		consume(["attack", str(get_transform_config()["special_transform_chord"])])
	elif stage5c and k and pending.has("super") and can_afford(SUPER_QI_COST["空中必杀"]) and can("跳"):
		start_air_jump(dir)
		commands.super.label="空中必杀"
		try_command("super")
		consume(["jump"])
	elif a and k and not get_transform_config().has("awakening_form") and can_manual_transform() and act("万解"):
		consume(["attack","jump"])
	elif try_command("super") or try_command("attack") or try_command("skill"):
		pass
	elif low and (not locked or dash_cancel_open()) and not dash:
		if action!="防御":play("防御")
		vx=0
	elif dash and try_dash(other,dir,low,up):
		consume(["dash"])
	elif k and (not locked or dash_cancel_open() or (not modern and action=="瞬步" and animation_step>=int(movement.get("dash_cancel_tick",7))) or next.has("attack") or next.has("跳") or jump_follow or (open_route() and current_route()[route_progress]=="K")):
		if open_route() and current_route()[route_progress]=="K":
			route_progress+=1
			route_tick=tick+50
		jump_windup=int(movement.get("jump_start_ticks",1))
		jump_age=0
		jump_direction=face if jump_follow and dir==0 else dir
		if modern and jump_direction==0 and action=="走":
			jump_direction=int(signf(vx))
		air_attack_hit=false
		vx=0
		play("起跳" if data.labels.has("起跳") else "跳")
		consume(["jump"])
	elif dir!=0 and (not locked or dash_cancel_open()):
		if action!="走":play("走")
		if stage5c:
			step_sprint(dir)
		elif movement.get("stage5b",false):
			vx=locomotion.step_legacy(dir,face,movement)
		else:vx=dir*float(movement.get("ground_velocity_world",7.2))
	elif not locked and action=="走" and movement.get("stage5b",false) and (locomotion.can_brake() if stage5c else locomotion.can_brake_legacy()):
		if stage5c:step_sprint(0)
		else:vx=locomotion.step_legacy(0,face,movement)
	elif not locked:
		if action == "防御":
			play("防御恢复")
		elif action != "防御恢复" and action != "站立":
			play("站立")
		vx=0
	for key in pending.keys():
		if key!="jump" or landing_frames==0:pending[key]-=1
		if pending[key]<=0:consume([key])
func step_sprint(dir: int) -> void:
	var phase: String = locomotion.move_phase
	if sprint_pose.get("atlas_kind", "") == "run" and dir == int(sprint_pose.run_dir):
		walk_distance = get_walk_distance()
	else:
		walk_distance = 0.0
	walk_sample_x = x
	sprint_pose=locomotion.step(self,dir,true,locked,int(movement.run_accel_ticks))
	if sprint_pose.atlas_kind != "run":
		walk_distance = 0.0
	vx=sprint_pose.world_vx * get_move_speed_scale()
	if phase!=sprint_pose.move_phase and sprint_pose.move_phase in ["start","stop"]:
		signal_fx.append(["motion","sprint_start" if dir!=0 else "sprint_stop"])

func get_walk_distance() -> float:
	if sprint_pose.get("atlas_kind", "") == "run":
		# The render sample includes the final arena pushbox and wall corrections.
		return walk_distance + clampf((x - walk_sample_x) * float(sprint_pose.run_dir), 0.0, absf(vx) * 0.5)
	return walk_distance

func start_air_jump(dir):
	var modern=movement.get("stage4d",false)
	var ceiling=world_top if modern else maxf(world_top,-365.0)
	if is_airborne() and y<=ceiling+1.0:return
	if is_airborne() and jumps_used>=1+int(movement.get("max_air_jumps",1)) and not movement.get("unlimited_mobility",false):
		return
	var next_count=jumps_used+1
	play("跳")
	jumps_used=next_count
	jump_age=0
	air_chain=true
	support_platform = {}
	y=minf(y,-0.001)
	ordinary_jump=true
	fast_fall=false
	vy=float(movement.get("jump_velocity_world",-28.1) if next_count==1 else movement.get("double_jump_velocity_world",-23.8))
	if next_count == 1 and not platforms.is_empty():
		vy = minf(vy, platform_jump_velocity)
	if modern:
		if dir!=0:vx=dir*float(movement.jump_run_velocity)
	else:vx=dir*5.5
	if dir!=0:face=dir
	signal_fx.append(["motion","jump"])
	if next_count>1:signal_fx.append(["air_step",x,y,face])

func try_dash(other,dir,low,up):
	var modern=movement.get("stage4d",false)
	if movement.get("stage5c",false):
		var guarding=action=="防御"
		var launch_chase: bool = not low and can_chase_launch(other)
		if space_lock>0 or (not guarding and not launch_chase and not can("瞬步")) or stamina<float(movement.dash_stamina_cost):
			return false
		if is_airborne() and air_dashes_used>=int(movement.max_air_dashes):return false
		stamina-=float(movement.dash_stamina_cost)
		if guarding:
			stun=0
			hurt_alternator=0
			impact_hold=0
		begin_stage5c_dash(other, dir, low, up, int(movement.dash_invul_ticks), false, launch_chase)
		return true
	if space_lock>0 or (locked and not (can("瞬步") if modern else (action=="瞬步" or next.has("瞬步")))):return false
	var air=is_airborne()
	var stam_cost=float(movement.get("ghost_stamina_cost",35.0)) if low or up else float(movement.get("dash_stamina_cost",30.0))
	if stamina<stam_cost or (air and air_dashes_used>=int(movement.get("max_air_dashes",1))):return false
	stamina=maxf(0.0,stamina-stam_cost)
	if air:air_dashes_used+=1
	var direction=dir if dir!=0 else face
	var distance=movement.get("ghost_jump",118) if up else (movement.get("ghost_step",130) if low else movement.get("dash",100))
	signal_fx.append(["afterimage",x,y,direction])
	play("瞬步")
	move={}
	face=direction
	if modern:
		pass_through_frames=int(movement.dash_pass_through_ticks)
		invul=maxi(invul,int(movement.dash_invul_ticks))
		var travel=float(movement.air_dash if air else movement.dash)
		var target=x+direction*travel
		if low and absf(other.x-x)<=float(movement.ghost_step) and absf(other.y-y)<float(movement.pushbox_height):
			var toward=1 if other.x>=x else -1
			var spacing=pushbox_half_width+other.pushbox_half_width
			target=other.x+toward*spacing
			dash_cross_direction=toward
			face=toward
		dash_destination=clampf(target,left_edge,right_edge)
		dash_remaining=int(movement.dash_travel_ticks)
	else:
		pass_through_frames=8
		invul=maxi(invul,12)
		x=clampf(x+direction*float(distance),left_edge,right_edge)
	var dash_style := str(get_vfx_config().get("dash_style", ""))
	if not movement.get("stage5a",false) and dash_style=="blood_dash":
		signal_fx.append(["vfx_front",dash_style,x,y-64,face])
	vx=0
	if up:
		ordinary_jump=false
		if not air:jumps_used=1
		y=minf(y,-0.001)
		vy=-14
		air_chain=true
	signal_fx.append(["move","瞬步",moves.get("瞬步",{})])
	return true

func can_chase_launch(other) -> bool:
	return move_clean_contact and absf(other.x - x) <= 520.0 and other.stun > 0 \
		and other.is_airborne() and other.action in ["击飞", "击飞_落", "击飞_弹"]

func begin_stage5c_dash(other, dir: int, low: bool, up: bool, immunity: int, substitution := false, launch_chase := false) -> void:
	var origin := Vector2(x, y)
	var airborne := is_airborne()
	var direction := dir if dir != 0 else face
	var travel := float(movement.ghost_step if low else (movement.air_dash if airborne else movement.dash)) * get_move_speed_scale()
	var target_x := x + direction * travel
	var target_y := INF
	var toward := 1 if other.x >= x else -1
	var arrival_face := direction
	var cross_direction := 0
	var sep := absf(other.x - x)
	var pursuing := false
	if sep <= 520.0:
		if substitution:
			target_x = other.x - other.face * 96.0
			arrival_face = other.face
			cross_direction = -other.face
		elif low:
			target_x = other.x + toward * 135.0
			arrival_face = -toward
			cross_direction = toward
		elif launch_chase or (other.y < -36.0 and (up or combo > 0 or move_clean_contact)):
			target_x = other.x - toward * get_air_chase_stop_dist()
			target_y = clampf(other.y + 8.0, -360.0, -24.0)
			arrival_face = toward
			pursuing = true
		elif not airborne and (dir == 0 or dir == toward):
			if sep <= 130.0:
				target_x = other.x + toward * 78.0
				arrival_face = -toward
				cross_direction = toward
			else:
				target_x = other.x - toward * 58.0
				arrival_face = toward
	play("瞬步")
	move = {}
	dash_destination = clampf(target_x, left_edge, right_edge)
	dash_target_y = target_y
	dash_follow_launch = launch_chase
	dash_remaining = int(movement.dash_travel_ticks)
	dash_cross_direction = cross_direction
	dash_arrival_face = arrival_face
	face = int(signf(dash_destination - x)) if not is_equal_approx(dash_destination, x) else arrival_face
	vx = 0.0
	pass_through_frames = int(movement.dash_pass_through_ticks)
	invul = maxi(invul, immunity)
	if airborne or pursuing: air_dashes_used += 1
	if pursuing:
		ordinary_jump = false
		vy = 0.0
		air_chain = true
	elif up and not low and not substitution:
		ordinary_jump = false
		y = minf(y, -0.001)
		vy = -14.0
		air_chain = true
	var travel_y := target_y - origin.y if pursuing else 0.0
	if up and not low and not substitution and not pursuing:
		var steps := maxi(1, dash_remaining - 1)
		travel_y = vy * 0.5 * steps + FALL_ACCEL * 0.125 * steps * steps
		travel_y = maxf(world_top - origin.y, travel_y)
	signal_fx.append(["shunpo", origin, Vector2(dash_destination - origin.x, travel_y), face])
	signal_fx.append(["move", "瞬步", moves.get("瞬步", {})])

func river_parry_duration() -> int:
	if counter_handler != null and counter_handler.has_method("parry_duration"):
		return int(counter_handler.call("parry_duration", self))
	if movement.get("stage4d",false):
		return int(movement.get("river_parry_duration_ticks",18))
	return int(movement.get("river_parry_total_ticks",20))

func begin_combat_tick():
	if counter_handler != null:
		counter_handler.on_combat_tick(self)

func river_parry_state() -> String:
	return counter_handler.parry_state(self) if counter_handler != null else ""

func parry_window() -> Vector2i:
	if counter_handler != null:
		return counter_handler.parry_window(self)
	var skill=moves.get("招2",{})
	var start=int(skill.get("startup",4))
	return Vector2i(start,start+int(skill.get("active",10))-1)

func parry_open() -> bool:
	return counter_handler.parry_open(self) if counter_handler != null else false

func parry(source,hit: Dictionary,projectile: bool):
	if counter_handler != null:
		counter_handler.on_parry_success(self, source, hit, projectile)

func advance_move(other):
	var duration=int(move.get("frames",0))
	if duration==0:return false
	if counter_handler != null and counter_handler.on_advance_move(self):
		return true
	if counter_handler != null:
		counter_handler.on_advance_move_cancels(self)
	var slots := get_normal_slots()
	var normal=is_normal_slot(action)
	var last_normal := str(slots[slots.size() - 1]) if not slots.is_empty() else ""
	for event in row().events:
		if normal and (last_normal == "" or not moves.has(last_normal)) and event[0]=="setAttack":
			var following=str(event[1])
			if data.labels.has(following):
				next["attack"]=following
				next[following]=true
	var window=move.get("cancel_window",[])
	update_move_cancels()
	if (not movement.get("stage4d",false) or not move.has("cancel_into")) and window.size()==2 and elapsed>=int(window[0])-1 and elapsed<=int(window[1])-1:
		if move.get("slot")=="背身":next[str(slots[0]) if not slots.is_empty() else "砍1"]=true
		elif action=="砍技1" or action=="砍技2":next["招3"]=true
		if action=="招1":next["必杀"]=true
		if action=="摔1":next["必杀"]=true
		if action=="瞬步":
			for label in moves:next[label]=true
		if action=="招3":next[str(slots[0]) if not slots.is_empty() else "砍1"]=true
		if action=="跳砍":next["跳招"]=true
	if move.get("slot")=="背身" and move.get("style","")!="profile_action":
		backstep_charge+=1
		if elapsed==24 and held.get("attack",false) and backstep_charge<48:return true
		if elapsed==24:
			pass_through_frames=4
			qi=maxf(0,qi-35)
			backstep_cooldown=180
			signal_fx.append(["afterimage",x,y,face])
			signal_fx.append(["log","sj_commit cooldown=90"])
		if elapsed==26:
			backstep_origin_face=other.face
			other.turn_window=16
			if move.get("style","")!="dragon_gate":
				x=clampf(other.x-other.face*96,left_edge,right_edge)
				face=1 if x<other.x else -1
	var commit_tick=int(move.get("startup",0))
	if move.get("style")=="five_swords" and not move.get("hit_frames",[]).is_empty():commit_tick=mini(commit_tick,int(move.hit_frames[0]))
	if unpaid_cost>0 and elapsed+1>=commit_tick:
		var spend=unpaid_cost
		if move.get("style")=="five_swords":signal_fx.append(["log","wuzhi_cost cast=%d qi=%.2f"%[cast_serial,spend]])
		qi=maxf(0,qi-spend)
		unpaid_cost=0
		var manual_mode := str(get_transform_config().get("manual", ""))
		if move.get("style","") in ["five_swords","sword_waves","pillar","palm_press"] or (move.get("style","")=="profile_action" and action in ["上必杀","超必杀"]) or (manual_mode in ["dragon","advance"] and action=="万解"):signal_fx.append(["cut",action])
	if normal and not move.hit_frames.is_empty():
		advance_normal_step(other, int(move.hit_frames[0]))
	var invincible: Array = move.get("invul_window", [])
	if invincible.size() == 2 and elapsed + 1 >= int(invincible[0]) and elapsed + 1 <= int(invincible[1]):
		invul = maxi(invul, 2)
	if move.has("movement_step") and elapsed + 1 >= maxi(1, int(move.startup) - 5) and elapsed + 1 < int(move.startup) + int(move.active):
		var advance_x := float(move.movement_step) * face
		var separation: float = (other.x - x) * face
		if int(pass_through_frames) > 0 or separation > pushbox_half_width + other.pushbox_half_width + absf(advance_x):
			x = clampf(x + advance_x, left_edge, right_edge)
	var hit_frame=elapsed if move.get("slot")=="背身" and move.get("style","")!="profile_action" else elapsed+1
	if not normal and move.hit_frames.has(hit_frame):
		signal_fx.append(["strike",move,move.hit_frames.find(hit_frame)])
	elapsed+=1
	if normal and uses_rhythm():
		var following=rhythm.try_consume_chain(rhythm_id,elapsed,move_clean_contact)
		if following!="" and act(following,0,true):return true
	if elapsed>=duration:
		if not move.get("sfx",[]).is_empty() and action in ["跳招","空中必杀"]:signal_fx.append(["motion",move.sfx[2]])
		if movement.get("stage4d",false) and normal and contact:
			var following_idx=slots.find(action)+1
			if not uses_rhythm() and following_idx>0 and following_idx<slots.size() and str(slots[following_idx]) in move.get("cancel_into",[]):
				chain_follow=str(slots[following_idx])
				chain_expires=tick+int(movement.get("normal_chain_reset_ticks",0))
		if action=="万解":transform_now()
		else:play("落" if is_airborne() else "站立")
	else:
		if elapsed%2==0:frame=mini(last,frame+1)
	return true
func advance_normal_step(other: RefCounted, hit_frame: int) -> void:
	var ticks: int = mini(clampi(hit_frame - 3, 6, 8), hit_frame - 2)
	var step_tick: int = elapsed - 2
	if step_tick < 0 or step_tick >= ticks:
		return
	# Difference of the quadratic ease-out at the two ends of this tick.
	var dx: float = maxf(0.0, float(move.get("step", 5))) * (2.0 * (ticks - step_tick) - 1.0) / (ticks * ticks)
	var edge: float = right_edge if face > 0 else left_edge
	dx = minf(dx, maxf(0.0, (edge - x) * face))
	var separation: float = (other.x - x) * face
	var pushbox_height: float = float(movement.get("pushbox_height", 125.0))
	if separation >= 0.0 and absf(y - other.y) < pushbox_height and pass_through_frames == 0 and other.pass_through_frames == 0:
		var is_5c: bool = movement.get("stage5c", false)
		var standoff: float = NORMAL_STANDOFF_GAP if is_5c else 0.0
		var push_ratio: float = 0.35 if is_5c else 0.5
		var gap: float = maxf(0.0, separation - pushbox_half_width - other.pushbox_half_width - standoff)
		var free: float = minf(dx, gap)
		var push: float = (dx - free) * push_ratio
		if is_airborne() or other.is_airborne() or other.action in ["击飞_倒", "起身"]:
			push = 0.0
		var other_edge: float = other.right_edge if face > 0 else other.left_edge
		push = minf(push, maxf(0.0, (other_edge - other.x) * face))
		other.x += face * push
		dx = free + push
	x += face * dx

func replenish_training_resources() -> void:
	qi = minf(300.0, qi + 8.0)
	stamina = 100.0
	sync_guard_config(true)
	support = 100.0
	cooldown = 0
	river_water = RIVER_MAX
	river_sealed = false
	if phase_handler != null:
		phase_handler.replenish_training(self)

func can_manual_transform() -> bool:
	var tr: Dictionary = get_transform_config()
	if manual_transform_disabled(tr):
		return false
	var manual_mode := str(tr.get("manual", "none"))
	if manual_mode == "advance":
		return form_index + 1 < get_form_count()
	return not transformed

func transform_now():
	if phase_handler != null and can_manual_transform() and phase_handler.on_manual_transform(self):
		return
	play("落" if is_airborne() else "站立")

func advance_phase():
	if phase_handler != null:
		phase_handler.on_tick(self)

func advance(other):
	var ignore_platforms := platform_drop_ticks > 0
	if impact_hold>0:
		impact_hold-=1
		return
	tick+=1
	if tick_frost():
		return
	notice_ticks=maxi(0,notice_ticks-1)
	advance_phase()
	pass_through_frames=maxi(0,pass_through_frames-1)
	phase_frames=maxi(0,phase_frames-1)
	animation_step+=1
	backstep_cooldown=maxi(0,backstep_cooldown-1)
	turn_window=maxi(0,turn_window-1)
	tech_frames=maxi(0,tech_frames-1)
	banner=maxi(0,banner-1)
	invul=maxi(0,invul-1)
	combo_time=maxi(0,combo_time-1)
	if combo_time==0:
		combo=0
		prior_combo.clear()
		wall_bounce_spent=false
	if movement.get("stage5c",false):
		var gcfg: Dictionary = guard_cfg()
		guard_meter_max = maxf(1.0, float(gcfg.get("max", 180.0)))
		guard_recovery_delay=maxi(0,guard_recovery_delay-1)
		if guard_recovery_delay==0 and action!="防御" and not guard_crushed:
			guard_meter=minf(guard_meter_max,guard_meter+float(gcfg.get("recovery_rate",1.6)))
	river_frames=maxi(0,river_frames-1)
	cooldown=maxi(0,cooldown-1)
	space_lock=maxi(0,space_lock-1)
	weakened=maxi(0,weakened-1)
	if not training_resources:
		var active_combat: bool = stun == 0 and not is_exhausted() and (
			action == "走"
			or (is_airborne() and action != "瞬步")
			or (locked and action != "瞬步" and not SUPER_QI_COST.has(action) and not action.begins_with("击飞") and action != "被打")
			or (action == "防御" and absf(other.x - x) <= 360.0)
		)
		if active_combat:
			var qe := qi_cfg()
			qi = minf(float(qe["max_qi"]), qi + float(qe["passive_active"]))
	support = 100.0 * (1.0 - float(cooldown) / float(assist_recharge_ticks))
	history.append(Vector2(x,y))
	if history.size()>180:history.pop_front()
	if pass_through_frames==0:
		stamina=minf(100,stamina+0.5*(0.8 if action=="防御" else (1.1 if locked else 2.0)))
	if not locked and stun==0 and turn_window==0 and not (movement.get("stage5c",false) and action=="走"):
		face=1 if x<other.x else -1
	var modern=movement.get("stage4d",false)
	var prior_x=x
	var stage5c_dash: bool = movement.get("stage5c", false) and dash_remaining > 0
	if stage5c_dash and dash_remaining > 1 and dash_follow_launch:
		dash_destination = clampf(other.x + other.vx * 0.5 - dash_arrival_face * get_air_chase_stop_dist(), left_edge, right_edge)
		dash_target_y = clampf(other.y + 8.0, -360.0, -24.0)
	var steer_dash_height := stage5c_dash and dash_remaining > 1 and is_finite(dash_target_y)
	if dash_remaining>0:
		var arrival_tick := 1 if stage5c_dash else 0
		var progress := 1.0 / maxi(1, dash_remaining - arrival_tick)
		x=lerpf(x,dash_destination,progress)
		if steer_dash_height:
			y = lerpf(y, dash_target_y, progress)
		dash_remaining-=1
		if dash_remaining == arrival_tick:
			if dash_cross_direction != 0:
				var edge := right_edge if dash_cross_direction > 0 else left_edge
				if x == edge and other.x == edge:
					other.x = edge - dash_cross_direction
			if stage5c_dash:
				face = dash_arrival_face
				if steer_dash_height: vy = -5.5
				signal_fx.append(["shunpo_arrival", face])
		if not stage5c_dash and animation_step<=mini(3,int(movement.dash_travel_ticks)-1):
			signal_fx.append(["afterimage",x,y,face])
	else:
		var jump_steering=modern and ordinary_jump and is_airborne() and not locked and stun==0
		x=clampf(x+vx*0.5,left_edge,right_edge)
		if wall_launch_direction!=0 and not other.wall_bounce_spent:
			var wall=left_edge+120.0 if wall_launch_direction<0 else right_edge-120.0
			if (x-wall)*wall_launch_direction>=0:
				other.wall_bounce_spent=true
				x=wall
				vx=-wall_launch_direction*8.0
				vy=-15.0
				y=minf(y,-0.1)
				wall_launch_direction=0
				signal_fx.append(["wall_bounce",x,y,int(signf(vx))])
				return
		if not jump_steering and not (movement.get("stage5b",false) and action=="走"):
			vx=move_toward(vx,0,0.065 if is_airborne() else 0.6)
	_detach_unsupported_platform()
	if action == "走" and not movement.get("stage5c", false):
		walk_distance += absf(x - prior_x)
	if jump_windup>0:
		jump_windup-=1
		if jump_windup==0:
			start_air_jump(jump_direction)
		else:return
	if landing_frames>0:
		landing_frames-=1
		if landing_frames==0 and stun==0:play("防御" if held.get("down",false) else "站立")
		return
	if not steer_dash_height and (is_airborne() or vy!=0):
		jump_age+=1
		if flight_age>0:flight_age+=1
		if modern and flight_age>0 and tick-last_juggle_hit>=int(movement.get("juggle_reset_ticks",40)) and stun==0:
			flight_age=0
			juggle_hits=0
		var jump_physics=ordinary_jump and action in ["跳","跳中","落","落地","瞬步","跳砍","跳招","空中必杀"]
		var accel=1.0 if flight_age>0 else (float(movement.get("jump_gravity_world",3.6)) if jump_physics else FALL_ACCEL)
		if modern:
			if flight_age>0:
				accel*=minf(float(movement.get("juggle_gravity_cap",1.6)),float(movement.get("juggle_gravity_scale",1.08))*pow(float(movement.get("juggle_gravity_step",1.08)),juggle_hits))
			elif jump_physics:
				accel=2.0*float(movement.jump_descent_accel if fast_fall or vy>4.0 else (movement.jump_ascent_accel if vy< -4.0 else movement.jump_apex_accel))
		var before_y: float = y
		y+=vy*0.5+(accel*0.125 if gravity else 0.0)
		if gravity:vy+=accel*0.5
		var ceiling=world_top if modern else maxf(world_top,-365.0)
		if y<ceiling:
			y=ceiling
			vy=maxf(vy,0)
		var platform: Dictionary = {} if ignore_platforms else _landing_platform(before_y)
		if ignore_platforms:
			platform_drop_ticks -= 1
		if (y>=-0.002 and vy>0) or not platform.is_empty():
			ordinary_jump=false
			fast_fall=false
			wall_launch_direction=0
			support_platform = platform
			y = float(platform.get("y_offset", 0.0))
			vy=0
			jumps_used=0
			air_dashes_used=0
			platform_drop_ticks=0
			if flight_age>0:
				signal_fx.append(["log","juggle_ground frames=%d bounce=%s"%[flight_age,not bounced]])
				tech_frames=int(movement.get("air_recovery_ticks",12)) if modern else 24
				if not bounced:
					bounced=true
					vy=-6
					y-=0.001
					support_platform = {}
					play("击飞_弹")
				else:
					flight_age=0
					juggle_hits=0
					play("击飞_倒")
					stun=maxi(24,stun)
				invul=maxi(invul,stun)
			elif move.get("style")=="hammer":pass
			elif touch_branch!="":play(touch_branch)
			else:
				play("落地")
				landing_frames=int(movement.get("hit_landing_recovery_ticks",10) if air_attack_hit else movement.get("landing_recovery_ticks",6))
			air_chain=false
			signal_fx.append(["motion","land"])
		elif not locked and stun==0:
			var pose="跳" if jump_age<=12 else ("跳中" if vy<3 else "落")
			if action!=pose:play(pose)
	if stun>0:
		stun-=1
		hurt_elapsed+=1
		if is_airborne() and vy>0 and action=="击飞":play("击飞_落")
		if stun==0 and flight_age>0 and not modern:stun=1
		if stun==0:
			hurt_alternator=0
			cumulative_hurt=0.0
			if guard_crushed:
				sync_guard_config(true)
			if modern and is_airborne():
				play("落")
				air_chain=true
			elif action.begins_with("击飞"):
				play("起身")
				invul=40
			elif action in ["防御","防御恢复"]:
				if not held.get("down", false):play("防御恢复")
				elif action!="防御":play("防御")
			else:play("站立")
		return
	if action == "防御恢复":
		if animation_step >= GUARD_RELEASE_TICKS:play("站立")
		return
	if movement.get("stage5b",false) and action=="走":return
	if action=="瞬步" and move.is_empty():
		if not modern and animation_step>=int(movement.get("dash_cancel_tick",7)):
			for label in ["砍1","跳砍"]:next[label]=true
		if animation_step>=int(movement.get("dash_total_ticks",12)):play("落" if is_airborne() else "站立")
		return
	if advance_move(other):
		return
	if animation_step%2!=0:return
	if is_airborne() and not locked:
		frame=mini(last,frame+1)
		return
	for e in row().events:
		var method=e[0]
		var arg=str(e[1])
		var ps=arg.split(",")
		match method:
			"setAttack":
				next["attack"]=arg
				next[arg]=true
			"movePercent":
				vx=float(ps[0])*6*face
				if ps.size()>1 and float(ps[1])!=0:vy=float(ps[1])*6
			"stopMove","dashStop":vx=0
			"isApplyG":gravity=arg=="true"
			"move":
				vx=float(ps[0])*face
				if ps.size()>1:vy=float(ps[1])
			"moveOnce":
				x=clampf(x+float(ps[0])*face,left_edge,right_edge)
				if ps.size()>1:y=minf(0,y+float(ps[1]))
			"moveToTarget":
				x=clampf(other.x+float(ps[0])*face,left_edge,right_edge)
			"setSkillAIR":next["跳招"]=true
			"setBishaAIR":next["空中必杀"]=true
			"justHitToPlay":
				if contact and ps.size()>1 and data.labels.has(ps[1]):
					play(ps[1])
					return
			"setSteelBody":steel=ps[0]=="true"
			"setTouchFloor":touch_branch=ps[0]
			"setHitTarget":
				if ps.size()>1:
					trigger_box=ps[0]
					strike_branch=ps[1]
			"fire","addAttacker":
				if not movement.get("stage5a",false) or (action!="瞬步" and not is_melee_slot(action)):
					signal_fx.append(["projectile",ps[0].trim_suffix("atm"),e[2] if e.size()>2 else {}])
			"doWanKai":
				transform_now()
				return
			"idle","endAct":
				if locked and action!="万解":
					play("落" if is_airborne() else "站立")
					return
			_:
				if CANCEL.has(method):next[CANCEL[method]]=true
	if frame>=last:
		if action=="万解":transform_now()
		elif action=="必杀" and data.labels.has("必杀1"):play("必杀1" if contact else "必杀0")
		elif action=="超必杀" and data.labels.has("超必杀2"):
			var landing=touch_branch
			play("超必杀2")
			touch_branch=landing
		elif action=="防御" and held.get("down",false):frame=last
		else:play("落" if is_airborne() else "站立")
	else:frame+=1
func rect(raw: Array) -> Rect2:
	var left=x+(raw[0] if face==1 else -raw[2])
	return Rect2(left,y+raw[1],raw[2]-raw[0],raw[3]-raw[1])
func damage_taken_multiplier() -> float:
	if get_combat_config().has("damage_taken_scale"):
		return float(get_combat_config()["damage_taken_scale"])
	if not movement.get("stage4d",false):return 1.0
	if phase_handler != null:
		return phase_handler.damage_taken_multiplier(self)
	return float(get_transform_config().get("damage_taken_multiplier",1.0))

func damage_target(target, power: float, tally: bool=true, non_lethal: bool=false) -> float:
	var damage=maxf(0.0,power*target.damage_taken_multiplier())
	var hp_floor: float = 1.0 if (target.training_resources or non_lethal) else 0.0
	var loss=minf(maxf(0.0,target.hp-hp_floor),damage)
	target.hp-=loss
	if tally:damage_dealt+=loss
	return damage

func nine_dragon_counter(source):
	if counter_handler != null and counter_handler.has_method("trigger_armor_burst"):
		counter_handler.call("trigger_armor_burst", self, source)
		return
	signal_fx.append(["vfx_front","nine_dragon_burst",x,y-70,face])
	if absf(source.x-x)<=135 and absf(source.y-y)<100:
		source.gain_hurt_qi(damage_target(source,45))
		source.vx=10.0*(-1 if source.x<x else 1)

func gain_hurt_qi(damage: float):
	var qe := qi_cfg()
	var gain := minf(float(qe["hurt_cap"]), float(qe["hurt_base"]) + damage * float(qe["hurt_per_dmg"]))
	qi = minf(float(qe["max_qi"]), qi + gain)

func take_hit(source, h: Dictionary, projectile: bool=false):
	reflected_projectile=false
	clean_hit=false
	if invul>0 or phase_frames>0:return false
	var modern=movement.get("stage4d",false)
	if flight_age>0 and juggle_hits>=int(movement.get("juggle_max_hits",6) if modern else 3) and not h.get("tri_union_link",false):return false
	var type=int(h.get("hitType",0))
	var power=float(h.get("power",0))
	var qi_power=power
	if parry_open() and not h.get("already_reflected",false):
		parry(source,h,projectile)
		return true
	impact_type=type
	var failed=counter_handler != null and counter_handler.is_counter_fail_state(self)
	var slot=str(h.get("slot",source.action))
	var same_cast: bool = slot == str(source.move.get("slot", "")) and (not projectile or h.get("cast", -1) == source.cast_serial)
	if same_cast and not h.has("hitstop") and source.move.has("hitstop"):
		h = h.duplicate()
		h["hitstop"] = int(source.move.hitstop)
	var stage5c=movement.get("stage5c",false)
	var guard_stance: bool = action == "防御" or (landing_frames > 0 and not is_airborne() and held.get("down", false))
	var guard=guard_stance and type!=11
	var broken=guard and bool(h.get("isBreakDef",false))
	var gcfg: Dictionary = guard_cfg()
	if stage5c and guard:
		sync_guard_config(false)
		var pressure := float(h.get("guard_pressure_scale", 1.0))
		if not projectile and slot == str(source.move.get("slot", "")):
			pressure = float(source.move.get("guard_pressure_scale", pressure))
		var drain: float = compute_guard_drain(source, slot, power, type, projectile) * pressure * float(get_combat_config().get("guard_drain_scale", 1.0))
		guard_meter=maxf(0.0,guard_meter-drain)
		guard_recovery_delay=int(gcfg.get("recovery_delay",45))
		broken=broken or guard_meter<=0.0
		if broken:
			guard_meter=0.0
			guard_crushed=true
	elif guard and not broken:
		stamina=maxf(0.0,stamina-power*float(movement.get("defense_stamina_rate",0.35)))
		broken=stamina<=0
	if guard and not broken and action != "防御":
		landing_frames = 0
		play("防御")
	if flight_age>0 and not modern:power*=pow(0.85,juggle_hits+1)
	var hit_pid: String = str(h.get("profile_id", source.profile_id))
	var attacker_profile: Dictionary = source.profile if hit_pid == source.profile_id else profiles.get(hit_pid, source.profile)
	var tr_rule: Dictionary = attacker_profile.get("transform_rule", {})
	var improved=float(attacker_profile.get("combat", {}).get("damage_dealt_scale", tr_rule.get("damage_multiplier",1.0)))
	if source.is_normal_slot(slot):
		improved *= float(tr_rule.get("normal_damage_scale", 1.0))
	var cast_move=attacker_profile.get("moves",{}).get(slot,source.base_moves.get(slot,source.moves.get(slot,{})))
	var frost: Dictionary = h if h.has("frost_stacks") else cast_move
	var frost_move_id := str(h.get("move_id", cast_move.get("move_id", "")))
	var shatter: bool = int(ext.get("frozen_ticks", 0)) > 0 and (frost.get("shatter", false) or type in [3,5,6,11] or (not source.is_melee_slot(slot) and slot in source.moves))
	if shatter and (not guard or broken):
		clear_frost()
		power += 52.0
		signal_fx.append(["frost_shatter", hit_pid, true, frost_move_id])
	var raw_kb = h.get("knockback", cast_move.get("knockback", null)) if stage5c else null
	var analyze=counter_handler != null and counter_handler.should_analyze_special(self, slot, guard)
	var counter_armor=counter_handler != null and counter_handler.has_counter_armor(self)
	var armor=((steel and elapsed<8) or (move.get("super_armor",false) and elapsed<int(move.get("armor_frames",999))) or counter_armor) and not broken
	var scaling=1.0 if guard and not broken else maxf(0.35,pow(0.92,source.combo))
	if modern and (not guard or broken):
		scaling=1.0-float(movement.get("combo_scaling_step",0.06))*source.combo
		if int(source.prior_combo.get(slot,0))>source.tick and not source.contact:scaling*=0.85
		scaling=maxf(float(movement.get("combo_scaling_floor",0.4)),scaling)
	elif not guard and source.prior_combo.has(slot) and not source.contact:scaling*=0.85
	var factor: float = 1.0
	var non_lethal_chip := false
	if guard and not broken:
		if stage5c:
			factor = float(gcfg.get("super_chip_rate", 0.0)) if slot == "超必杀" else float(gcfg.get("chip_rate", 0.0))
			non_lethal_chip = factor > 0.0
		else:
			factor = float(movement.get("defense_hp_chip_rate", 0.0))
	elif armor:
		factor = float(movement.get("steel_hurt_rate", 0.65))
	var damage=source.damage_target(self,power*factor*scaling*improved*(1.35 if weakened>0 else 1.0),
		not guard or broken, non_lethal_chip)
	clean_hit=not guard or broken
	if clean_hit and not shatter:
		var assist_freeze := int(h.get("assist_freeze_ticks", 0))
		var show_ground_lines: bool = hit_pid != "bnb" or not (source.is_normal_slot(slot) or slot == "跳砍")
		apply_frost(int(frost.get("frost_stacks", 0)), int(frost.get("freeze_ticks", 0)), hit_pid, assist_freeze,
			show_ground_lines, frost_move_id)
	if clean_hit:hurt_alternator=(hurt_alternator if stun>0 else 0)+1
	var qe := qi_cfg()
	var atk_qe: Dictionary = source.qi_cfg()
	var allow_atk_qi: bool = not SUPER_QI_COST.has(slot) or bool(atk_qe["super_gives_qi"])
	if clean_hit:
		gain_hurt_qi(damage)
		if allow_atk_qi:
			var qi_scale := float(h.get("attack_qi_scale", 1.0))
			var atk_gain := minf(float(atk_qe["hit_cap"]), float(atk_qe["hit_base"]) + qi_power * float(atk_qe["hit_per_power"]) * qi_scale)
			source.qi = minf(float(atk_qe["max_qi"]), source.qi + atk_gain)
	else:
		var def_gain := minf(float(qe["block_def_cap"]), float(qe["block_def_base"]) + qi_power * float(qe["block_def_per_power"]))
		qi = minf(float(qe["max_qi"]), qi + def_gain)
		if allow_atk_qi:
			var atk_gain := minf(float(atk_qe["block_atk_cap"]), float(atk_qe["block_atk_base"]) + qi_power * float(atk_qe["block_atk_per_power"]))
			source.qi = minf(float(atk_qe["max_qi"]), source.qi + atk_gain)
	if same_cast and projectile and not str(source.move.get("ranged_mode", "")).is_empty():
		source.normal_contact_age = source.elapsed
		source.normal_contact_kind = "hit" if clean_hit else "guard"
	if clean_hit:
		if same_cast and h.has("slot"):
			source.move_clean_contact=true
			if not guard:source.register_route_contact(slot)
		source.combo+=1
		source.max_combo=maxi(source.max_combo,source.combo)
		source.prior_combo[slot]=source.tick+int(movement.get("same_move_lock_ticks",45)) if modern else true
		if source.phase_handler != null:
			source.phase_handler.on_hit_dealt(source, self, slot, h, true)
		if not armor and not analyze:cumulative_hurt+=damage
	source.contact=true
	if source.is_airborne():
		source.air_attack_hit=true
		source.vx*=0.8
	source.made_contact_at=source.elapsed
	invul=4
	var tier={0:[3,2,2,0.10,2,12],1:[5,4,3,0.14,2,16],2:[8,6,4,0.20,2,24],3:[12,8,5,0.26,2,32],5:[18,12,6,0.34,2,48],6:[24,12,8,0.38,2,48],11:[12,6,3,0.18,2,24]}.get(type,[5,4,3,0.14,2,16])
	if slot.contains("必杀"):tier=[12,8,5,0.26,5,16]
	if slot=="超必杀":tier=[18,12,8,0.34,6,16]
	if h.get("tri_union",false) and not h.get("finisher",false):tier=[5,4,3,0.14,2,10]
	if guard and not broken:tier=[4,2,2,0.08,2,4]
	hit_color=Color("#92c7ff") if guard and not broken else Color.WHITE
	signal_fx.append(["hit","破防" if broken else ("防御" if guard else ""),tier,damage,h])
	if broken:
		signal_fx.append(["guard_crush", x, y - 58.0, face])
	if failed:signal_fx.append(["log","parry_fail frame=%d"%river_parry_tick])
	if broken:weakened=90
	if analyze and counter_handler != null:
		counter_handler.on_analyze_special(self)
	if armor and counter_handler != null:
		counter_handler.on_armor_hit(self, source)
	if (armor and not failed and not broken) or analyze:
		source.combo_time=maxi(source.combo_time,int(movement.get("combo_scaling_reset_ticks",90)) if modern else 24)
		return true
	hurt_elapsed=0
	heavy_hurt=type>=2
	var old=stun
	var launches: bool = type in [3, 5]
	# Stage 5C normals author their launch in the vertical knockback. Hit type still controls impact feedback.
	if stage5c and source.is_normal_slot(slot) and raw_kb is Array and raw_kb.size() >= 2:
		launches = float(raw_kb[1]) < 0.0 and clean_hit
	var fly: bool = launches or is_airborne() or h.get("dive", false) or (h.get("finisher", false) and not guard)
	var push={0:6,1:10,2:18,3:0,5:40,6:24,11:0}.get(type,10)
	var duration={0:8,1:12,2:18,3:22,5:26,6:42,11:30}.get(type,12)
	if guard and not broken:duration=5
	else:
		if locked and not move.is_empty():
			signal_fx.append(["interrupt",cast_serial,move.slot,unpaid_cost])
		jump_windup=0
		landing_frames=0
		route_index=-1
		chain_follow=""
		play("击飞" if fly else "被打")
	if modern:
		var field="blockstun" if guard and not broken else "hitstun"
		duration=int(h.get(field,cast_move.get(field,42 if broken else duration)))
		if fly and not h.get("tri_union",false):
			duration=roundi(duration*float(movement.get("air_hitstun_scale",1.0)))
			if flight_age>0:
				duration=maxi(int(movement.get("juggle_hitstun_floor",8)),roundi(duration*pow(float(movement.get("juggle_hitstun_decay",0.82)),juggle_hits+1)))
		var crush_stun: int = int(gcfg.get("crush_stun_ticks", 42))
		stun=crush_stun if stage5c and broken else maxi(old,duration)
		if stun==0 and not (guard and not broken):play("落" if is_airborne() else "站立")
		source.combo_time=int(movement.get("combo_scaling_reset_ticks",90))
	else:
		if failed:duration+=8
		duration*=2
		stun=42 if broken else (old+maxi(12,roundi(duration*0.8)) if old>0 else duration)
		source.combo_time=stun+24
	vx=0 if fly else float(push)*0.26*source.face
	if fly:
		last_juggle_hit=tick
		if flight_age==0:
			flight_age=1
			bounced=false
			juggle_hits=0
			vy=float(h.get("launch",-18 if type==5 else -16))
		else:
			juggle_hits+=1
			var launch_scale=pow(float(movement.get("juggle_launch_decay",0.9)),juggle_hits) if modern else 1.0
			vy=minf(vy,0)-8*launch_scale
		if h.get("dive",false):vy=maxf(8,vy+16)
		y=minf(y,-0.1)
	if stage5c:
		var kb_x: float = 0.0
		var kb_y: float = 0.0
		if raw_kb is Array and raw_kb.size()>=2:
			kb_x=absf(float(raw_kb[0]))
			kb_y=float(raw_kb[1])
		elif raw_kb is Vector2:
			kb_x=absf(raw_kb.x)
			kb_y=raw_kb.y
		elif raw_kb is float or raw_kb is int:
			kb_x=absf(float(raw_kb))
		if kb_x>0.0:
			if fly:
				vx=kb_x*(float(source.face) if is_equal_approx(x,source.x) else (1.0 if x>source.x else -1.0))
				if kb_x>22.0:wall_launch_direction=int(signf(vx))
				if clean_hit and kb_y< -8.0 and flight_age==1:vy=minf(vy,kb_y)
			else:
				var slide_px: float = kb_x if clean_hit else kb_x*0.65
				var source_slots: Array = source.get_normal_slots()
				var follow_index := source_slots.find(slot) + 1
				if clean_hit and not is_airborne() and not source.is_airborne() and follow_index > 0 and follow_index < source_slots.size():
					# Reserve travel for the last windup step and the per-tick recoil integration.
					var follow_move: Dictionary = source.moves.get(str(source_slots[follow_index]), {})
					var follow_step := float(follow_move.get("step", 0.0))
					var room := NORMAL_FOLLOW_CONTACT_RANGE + follow_step * 0.9 - absf(x - source.x)
					slide_px = minf(slide_px, maxf(0.0, room - 3.0))
				vx=float(source.face)*sqrt(2.4*slide_px)
	return true
func clear_frost() -> void:
	ext.erase("frozen_ticks")
	ext.erase("frost_stacks")
	ext.erase("frost_mark_ticks")

func apply_soul_pressure(duration: int) -> bool:
	if invul > 0 or phase_frames > 0 or hp <= 0.0:
		return false
	if locked and not move.is_empty():
		signal_fx.append(["interrupt",cast_serial,move.slot,unpaid_cost])
	jump_windup = 0
	landing_frames = 0
	route_index = -1
	chain_follow = ""
	vx = 0.0
	play("击飞" if is_airborne() else "被打")
	stun = maxi(stun, duration)
	space_lock = maxi(space_lock, duration)
	return true

func apply_frost(stacks: int, force_ticks: int = 0, source_form: String = "", assist_ticks: int = 0,
		show_ground_lines: bool = true, move_id: String = "") -> void:
	force_ticks = maxi(force_ticks, assist_ticks)
	if hp <= 0.0 or (stacks <= 0 and force_ticks <= 0) or int(ext.get("frozen_ticks", 0)) > 0:
		return
	var total := mini(3, int(ext.get("frost_stacks", 0)) + stacks)
	ext["frost_stacks"] = 3 if force_ticks > 0 else total
	ext["frost_mark_ticks"] = 220
	if force_ticks <= 0 and total < 3:
		return
	ext["frozen_ticks"] = assist_ticks if assist_ticks > 0 else (clampi(force_ticks, 28, 38) if force_ticks > 0 else 32)
	ext.erase("awakening_ticks")
	signal_fx.append(["frost_freeze", source_form, show_ground_lines, move_id])

func tick_frost() -> bool:
	var frozen := int(ext.get("frozen_ticks", 0))
	if frozen > 0:
		vx = 0.0
		vy = 0.0
		invul = maxi(0, invul - 1)
		if frozen == 1:
			clear_frost()
		else:
			ext["frozen_ticks"] = frozen - 1
		return true
	if not ext.has("frost_mark_ticks"):
		return false
	var ttl := int(ext["frost_mark_ticks"]) - 1
	if ttl <= 0:
		clear_frost()
	else:
		ext["frost_mark_ticks"] = ttl
	return false

func revive():
	if phase_handler != null:
		phase_handler.on_revive(self)

func recover_phase(ratio: float, immunity: int, title: String):
	if locked and not move.is_empty():
		signal_fx.append(["interrupt",cast_serial,move.slot,unpaid_cost])
	hp=hp_max*ratio
	stun=0
	hurt_alternator=0
	vx=0
	vy=0
	flight_age=0
	juggle_hits=0
	tech_frames=0
	jump_windup=0
	landing_frames=0
	cumulative_hurt=0
	invul=immunity
	sync_guard_config(true)
	snapshot_prev_render_pos()
	play("站立" if not is_airborne() else "落")
	display_name=title
	banner=36
