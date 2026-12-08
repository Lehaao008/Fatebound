extends RefCounted
## Stage 8 · 训练场设置与规则模型
## 覆盖：回血/回气模式（默认 BVN 极速回血回气不死）、5+1 档木桩行为、判定框开关、帧差（Frame Advantage）显示与计算、四档距离重摆模型。

enum HpRegenMode {
	INSTANT_BVN = 0,
	GRADUAL = 1,
	OFF = 2,
}

enum QiMode {
	AUTO_MAX = 0,
	LOCKED_LEVEL = 1,
	NORMAL = 2,
}

enum DummyBehavior {
	STAND = 0,
	GUARD = 1,
	LOW_WAVE = 2,
	COUNTER = 3,
	AUTO_GUARD = 4,
	CPU_SPAR = 5, # +1 扩展档：实战 AI 对练
}

enum DistanceTier {
	CLOSE = 0,
	MID = 1,
	FAR = 2,
	FULL = 3,
}

const HP_REGEN_LABELS: Array[String] = [
	"极速回满 (BVN)",
	"缓速恢复",
	"关闭回血",
]

const QI_MODE_LABELS: Array[String] = [
	"极速满气 (BVN)",
	"锁定气量",
	"实战积攒",
]

const QI_PRESETS: Array[int] = [300, 200, 100, 0]

const DUMMY_BASE_COUNT := 5
const DUMMY_TOTAL_COUNT := 6
const DUMMY_BEHAVIORS: Array[Dictionary] = [
	{"id": "stand", "label": "静止", "extended": false},
	{"id": "guard", "label": "防御", "extended": false},
	{"id": "low_wave", "label": "低波", "extended": false},
	{"id": "counter", "label": "反击", "extended": false},
	{"id": "auto_guard", "label": "自动防御", "extended": false},
	{"id": "cpu_spar", "label": "实战AI", "extended": true},
]

const DISTANCE_PRESETS: Array[Dictionary] = [
	{"id": "close", "distance": 92.0, "label": "贴身 (92)"},
	{"id": "mid", "distance": 160.0, "label": "中距 (160)"},
	{"id": "far", "distance": 320.0, "label": "远距 (320)"},
	{"id": "full", "distance": 650.0, "label": "全屏 (650)"},
]

const CAMERA_LABELS: Array[String] = ["自动", "近", "中", "远"]

const BVN_HP_REGEN_PER_TICK := 45.0
const GRADUAL_HP_REGEN_PER_TICK := 10.0
const GRADUAL_HP_IDLE_DELAY_TICKS := 30
const BVN_QI_REGEN_PER_TICK := 30.0
const STAGE_WALL_MARGIN := 64.0

var hp_regen_mode: int = HpRegenMode.INSTANT_BVN
var unkillable: bool = true
var qi_mode: int = QiMode.AUTO_MAX
var qi_start: int = 300
var dummy_behavior: int = DummyBehavior.STAND
var dummy_ai_difficulty: int = 2
var show_hitboxes: bool = false
var show_frame_advantage: bool = true
var distance_tier: int = DistanceTier.MID
var camera_preset: int = 0
var step_mode: bool = false
var panel_open: bool = true
var air_jumps: int = 4
var player_side: int = 0

var last_frame_advantage: int = 0
var last_frame_guarded: bool = false
var last_frame_move: String = ""
var last_frame_badge: String = "0F"
var last_frame_category: String = "even"


func get_hp_regen_label() -> String:
	return HP_REGEN_LABELS[clampi(hp_regen_mode, 0, HP_REGEN_LABELS.size() - 1)]


func get_qi_mode_label() -> String:
	return QI_MODE_LABELS[clampi(qi_mode, 0, QI_MODE_LABELS.size() - 1)]


func get_dummy_behavior_info(index: int = -1) -> Dictionary:
	var idx: int = dummy_behavior if index < 0 else index
	idx = clampi(idx, 0, DUMMY_TOTAL_COUNT - 1)
	return DUMMY_BEHAVIORS[idx]


func get_dummy_label(index: int = -1) -> String:
	return str(get_dummy_behavior_info(index)["label"])


func is_extended_dummy_mode() -> bool:
	return bool(get_dummy_behavior_info().get("extended", false))


func set_hp_regen_mode(mode_value: int) -> int:
	hp_regen_mode = clampi(mode_value, HpRegenMode.INSTANT_BVN, HpRegenMode.OFF)
	return hp_regen_mode


func cycle_hp_regen_mode(step: int = 1) -> int:
	hp_regen_mode = posmod(hp_regen_mode + step, HP_REGEN_LABELS.size())
	return hp_regen_mode


func set_qi_mode(mode_value: int) -> int:
	qi_mode = clampi(mode_value, QiMode.AUTO_MAX, QiMode.NORMAL)
	return qi_mode


func cycle_qi_mode(step: int = 1) -> int:
	qi_mode = posmod(qi_mode + step, QI_MODE_LABELS.size())
	return qi_mode


func set_qi_start(value: int) -> int:
	qi_start = clampi(value, 0, 300)
	return qi_start


func cycle_qi_preset() -> int:
	var idx: int = QI_PRESETS.find(qi_start)
	qi_start = QI_PRESETS[(idx + 1) % QI_PRESETS.size()]
	return qi_start


func set_dummy_behavior(behavior_value: int) -> int:
	dummy_behavior = clampi(behavior_value, 0, DUMMY_TOTAL_COUNT - 1)
	return dummy_behavior


func cycle_dummy_behavior(include_extended: bool = true, step: int = 1) -> int:
	var count: int = DUMMY_TOTAL_COUNT if include_extended else DUMMY_BASE_COUNT
	dummy_behavior = posmod(dummy_behavior + step, count)
	return dummy_behavior


func set_dummy_ai_difficulty(level: int) -> int:
	dummy_ai_difficulty = clampi(level, 0, 5)
	return dummy_ai_difficulty


func set_show_hitboxes(enabled: bool) -> bool:
	show_hitboxes = enabled
	return show_hitboxes


func toggle_hitboxes() -> bool:
	show_hitboxes = not show_hitboxes
	return show_hitboxes


func set_show_frame_advantage(enabled: bool) -> bool:
	show_frame_advantage = enabled
	return show_frame_advantage


func toggle_frame_advantage() -> bool:
	show_frame_advantage = not show_frame_advantage
	return show_frame_advantage


func set_distance_tier(tier: int) -> int:
	distance_tier = clampi(tier, 0, DISTANCE_PRESETS.size() - 1)
	return distance_tier


func cycle_distance_tier(step: int = 1) -> int:
	distance_tier = posmod(distance_tier + step, DISTANCE_PRESETS.size())
	return distance_tier


func get_distance_preset(tier: int = -1) -> Dictionary:
	var idx: int = distance_tier if tier < 0 else tier
	idx = clampi(idx, 0, DISTANCE_PRESETS.size() - 1)
	return DISTANCE_PRESETS[idx]


func get_distance(tier: int = -1) -> float:
	return float(get_distance_preset(tier)["distance"])


func get_distance_label(tier: int = -1) -> String:
	return str(get_distance_preset(tier)["label"])


func compute_reposition(
	stage_left: float,
	stage_right: float,
	spawn_x: float = 0.0,
	anchor_mode: String = "spawn"
) -> Dictionary:
	var min_x: float = stage_left + STAGE_WALL_MARGIN
	var max_x: float = maxf(min_x + 40.0, stage_right - STAGE_WALL_MARGIN)
	var span: float = max_x - min_x
	var dist: float = minf(get_distance(), span)
	var p1_x: float = min_x
	var p2_x: float = min_x + dist

	match anchor_mode:
		"center":
			var mid: float = (min_x + max_x) * 0.5
			p1_x = mid - dist * 0.5
			p2_x = mid + dist * 0.5
		"left_corner":
			p1_x = min_x
			p2_x = min_x + dist
		"right_corner":
			p2_x = max_x
			p1_x = max_x - dist
		_: # "spawn": 兼容 arena.gd F11 逻辑
			p1_x = clampf(spawn_x, min_x, max_x - dist)
			p2_x = p1_x + dist

	p1_x = clampf(p1_x, min_x, max_x)
	p2_x = clampf(p2_x, min_x, max_x)
	var p1_face: int = 1 if p1_x <= p2_x else -1
	return {
		"tier": distance_tier,
		"distance": absf(p2_x - p1_x),
		"requested_distance": get_distance(),
		"anchor_mode": anchor_mode,
		"p1_x": p1_x,
		"p2_x": p2_x,
		"p1_face": p1_face,
		"p2_face": -p1_face,
		"camera_x": (p1_x + p2_x) * 0.5,
	}


static func compute_frame_advantage(attacker_recovery_left: int, defender_stun_left: int) -> int:
	return defender_stun_left - attacker_recovery_left


static func format_frame_advantage(advantage: int) -> String:
	if advantage > 0:
		return "+%dF" % advantage
	if advantage < 0:
		return "%dF" % advantage
	return "0F"


static func classify_frame_advantage(advantage: int) -> String:
	if advantage > 0:
		return "plus"
	if advantage < 0:
		return "minus"
	return "even"


func record_contact_frame_advantage(
	attacker_recovery_left: int,
	defender_stun_left: int,
	guarded: bool = false,
	move_label: String = ""
) -> Dictionary:
	var adv: int = compute_frame_advantage(attacker_recovery_left, defender_stun_left)
	last_frame_advantage = adv
	last_frame_guarded = guarded
	last_frame_move = move_label
	last_frame_badge = format_frame_advantage(adv)
	last_frame_category = classify_frame_advantage(adv)
	return {
		"advantage": adv,
		"badge": last_frame_badge,
		"category": last_frame_category,
		"guarded": guarded,
		"move": move_label,
		"visible": show_frame_advantage,
	}


func compute_resource_step(
	hp: float,
	hp_max: float,
	qi: float,
	qi_max: float,
	in_combo_or_stun: bool,
	idle_ticks: int
) -> Dictionary:
	var next_hp: float = hp
	if unkillable:
		next_hp = maxf(1.0, next_hp)
	if not in_combo_or_stun:
		match hp_regen_mode:
			HpRegenMode.INSTANT_BVN:
				next_hp = minf(hp_max, next_hp + BVN_HP_REGEN_PER_TICK)
			HpRegenMode.GRADUAL:
				if idle_ticks >= GRADUAL_HP_IDLE_DELAY_TICKS:
					next_hp = minf(hp_max, next_hp + GRADUAL_HP_REGEN_PER_TICK)
			HpRegenMode.OFF:
				pass

	var next_qi: float = clampf(qi, 0.0, qi_max)
	match qi_mode:
		QiMode.AUTO_MAX:
			if not in_combo_or_stun:
				next_qi = minf(qi_max, next_qi + BVN_QI_REGEN_PER_TICK)
		QiMode.LOCKED_LEVEL:
			if not in_combo_or_stun:
				next_qi = clampf(float(qi_start), 0.0, qi_max)
		QiMode.NORMAL:
			pass

	return {
		"hp": next_hp,
		"qi": next_qi,
	}


func to_dict() -> Dictionary:
	return {
		"hp_regen": hp_regen_mode,
		"unkillable": unkillable,
		"qi_mode": qi_mode,
		"qi_start": qi_start,
		"dummy_behavior": dummy_behavior,
		"dummy_ai_difficulty": dummy_ai_difficulty,
		"show_hitboxes": show_hitboxes,
		"show_frame_advantage": show_frame_advantage,
		"distance_tier": distance_tier,
		"camera_preset": camera_preset,
		"step_mode": step_mode,
		"panel_open": panel_open,
		"air_jumps": air_jumps,
		"player_side": player_side,
	}


func from_dict(data: Dictionary) -> void:
	if data.is_empty():
		return
	if data.has("hp_regen") and (data["hp_regen"] is int or data["hp_regen"] is float):
		set_hp_regen_mode(int(data["hp_regen"]))
	if data.has("unkillable") and data["unkillable"] is bool:
		unkillable = bool(data["unkillable"])
	if data.has("qi_mode") and (data["qi_mode"] is int or data["qi_mode"] is float):
		set_qi_mode(int(data["qi_mode"]))
	if data.has("qi_start") and (data["qi_start"] is int or data["qi_start"] is float):
		set_qi_start(int(data["qi_start"]))
	if data.has("dummy_behavior") and (data["dummy_behavior"] is int or data["dummy_behavior"] is float):
		set_dummy_behavior(int(data["dummy_behavior"]))
	if data.has("dummy_ai_difficulty") and (data["dummy_ai_difficulty"] is int or data["dummy_ai_difficulty"] is float):
		set_dummy_ai_difficulty(int(data["dummy_ai_difficulty"]))
	if data.has("show_hitboxes") and data["show_hitboxes"] is bool:
		show_hitboxes = bool(data["show_hitboxes"])
	if data.has("show_frame_advantage") and data["show_frame_advantage"] is bool:
		show_frame_advantage = bool(data["show_frame_advantage"])
	if data.has("distance_tier") and (data["distance_tier"] is int or data["distance_tier"] is float):
		set_distance_tier(int(data["distance_tier"]))
	if data.has("camera_preset") and (data["camera_preset"] is int or data["camera_preset"] is float):
		camera_preset = clampi(int(data["camera_preset"]), 0, CAMERA_LABELS.size() - 1)
	if data.has("step_mode") and data["step_mode"] is bool:
		step_mode = bool(data["step_mode"])
	if data.has("panel_open") and data["panel_open"] is bool:
		panel_open = bool(data["panel_open"])
	if data.has("air_jumps") and (data["air_jumps"] is int or data["air_jumps"] is float):
		air_jumps = clampi(int(data["air_jumps"]), 1, 6)
	if data.has("player_side") and (data["player_side"] is int or data["player_side"] is float):
		player_side = clampi(int(data["player_side"]), 0, 1)


func reset_defaults() -> void:
	hp_regen_mode = HpRegenMode.INSTANT_BVN
	unkillable = true
	qi_mode = QiMode.AUTO_MAX
	qi_start = 300
	dummy_behavior = DummyBehavior.STAND
	dummy_ai_difficulty = 2
	show_hitboxes = false
	show_frame_advantage = true
	distance_tier = DistanceTier.MID
	camera_preset = 0
	step_mode = false
	panel_open = true
	air_jumps = 4
	player_side = 0
	last_frame_advantage = 0
	last_frame_guarded = false
	last_frame_move = ""
	last_frame_badge = "0F"
	last_frame_category = "even"
