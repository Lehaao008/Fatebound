extends RefCounted
## fate-v5 · 打击感反馈计算（Stage5B · 严格对齐 BVN 3.6 EffectModel 命中键表 + 《蛊真人》原著招式编排）
## Stage5C 升级：
##   非对称顿帧（受击方 / 共享）：light 4 · mid 6 · heavy 8 · launch 10 · super 14 · clash 10；
##     攻击方提前解冻 attacker_offset 帧（light/mid 1 · heavy/launch/break/super/slam 2 · clash 0）→ 返回 attacker_freeze_ticks / defender_freeze_ticks，
##     freeze_ticks 仍 = 共享顿帧（= 受击方），旧 arena 用 maxi 合并的行为不变。
##   方向性受击抖动：compute_hit_response(..., knockback) → hit_shake_axis；hit_shake_offset(amp, left, total, knockback)
##     沿击退向量先推后回弹、按顿帧时长线性衰减（整像素，确定性）。
##   受击闪光 shader uniform：r.flash_uniforms + hit_flash_uniforms(left, total, peak, hold, steps, color)
##     → {flash_amount, hit_flash, flash_color, aura_strength}，直接喂 bvn_fighter_aura.gdshader。
##   拼刀：clash_response() = "clash" 档（10t 对称顿帧 · 3px 短震 · 1 帧金白闪）。
## BVN 实测（bvn_36_hit_table.md）：
##   hit_1/2/4（轻/中普攻）= 50ms ≈ 3 帧顿帧 + 0 震屏 + 0 闪白，只在攻击框∩受击框中心放斜向斩击火花
##   hit_3/5/6（重击）     = 重顿帧 + 6px/400ms 震屏（renderShakeX：每 2 帧反向）+ 0.2 纯白闪
##   freeze 只延长不缩短（arena 侧用 maxi 合并）
## 本档位表（hit-feel.json v5）：
##   light   J1..J3 / KJ               : 3 帧顿帧 · 0 震屏 · 0 闪白 · 受击方独立抖 2px · punch_zoom 0
##   mid     J4/J5/SJ/SFJ/WJ/U/SU/WU   : 4~6 帧顿帧 · 1.0~2.0px 轻微左右震屏（每 2 帧交替）· 0 闪白
##   heavy/launch/super  I / WI / SI   : 9 / 10 / 12 帧顿帧 · 5~9px 2 帧交替震屏 · 1~2 帧纯白闪
##   slam_heavy（地震式重砸，Stage5B 新增）：
##     fy.si 万我大手印终掌 / lg.i 撼世龙锤 / lg.si 气盖山河终段 / lg2.si 龙门镇岳终段 / lg3.si 三气归来第 9 段
##     干净命中（非防御、非弹反）强制：freeze_ticks 10..12 · flash_ticks 2 · hit_shake_target 6 · 不吃 combo_decay
##     震屏 shake_mode = "seismic"：开头 impulse_ticks 帧整屏向下砸（y 固定方向、x 半幅），
##       之后 y 上下 + x 左右各自每 2 帧交替、线性衰减；shake_y ≥ shake（垂直主导）
##     tier_alias："hammer_impact" → slam_heavy + seismic.impacts.hammer_impact（3 帧冲量、垂直 1.6 倍、freeze ≥ 11）
##   multihit lg3.si「三气归来」         : 前 8 段 3~4 帧脆顿帧（不闪白），第 9 段终结 slam_heavy 11 帧 + 地震震屏 + 2 帧白闪
##   punch_zoom 全档为 0（防止双方人物忽大忽小）
##
## arena.gd 对接示例（"hit" 分支内替换原 freeze/shake/flash/tint/slow 五行）：
##   var mv: Dictionary = e[2]
##   var r: Dictionary = hit_feedback.compute_hit_response(tier, e[1] == "防御", e[1] in ["逆流","九龙","护印"],
##           contact.get("combo_peak", true), str(mv.get("slot", "")), str(mv.get("move_id", "")), int(contact.get("hit_index", -1)))
##   freeze_ticks = maxi(freeze_ticks, r.freeze_ticks)
##   if r.shake > 0.0:
##       if r.seismic or shake_mode != "seismic":            # 地震式优先，不被后续普通震屏覆盖
##           shake_mode = r.shake_mode; shake_impulse = r.impulse_ticks
##       shake = maxf(shake, r.shake); shake_y = maxf(shake_y, r.shake_y); shake_total = maxi(shake_total, r.shake_ticks)
##   flash = maxi(flash, r.flash_ticks)                 # light/mid 恒为 0，不闪白；slam_heavy 恒为 2
##   flash_alpha = maxf(flash_alpha, r.flash_alpha)
##   a.tint_frames = r.tint_frames
##   if r.slow_frames > 0: slow_frames = maxi(slow_frames, r.slow_frames)
##   a.set_meta("hit_shake", [r.hit_shake_target, r.hit_shake_ticks, r.hit_shake_vertical])
##   play_hit_sfx(r.sfx_tier)                           # S1_light / S2_mid / S3_heavy / S4_super
##   punch_zoom = 0                                     # r.punch_zoom 恒为 0
## 震屏渲染：camera.offset = screen_shake_offset(shake, shake_left, shake_total, shake_y, shake_mode, shake_impulse)
##   旧调用 screen_shake_offset(shake, shake_left, shake_total) 行为完全不变（y = x × 0.35，每 2 帧交替）。
##   seismic 的 y 符号：SLAM_Y_SIGN = -1 → Camera2D 上移 = 画面整体下砸。震屏结束时把 shake_mode 复位为 "alternate_2f"。
## 受击方微抖：a.position += target_shake_offset(amp, left, total, vertical)（vertical 缺省 0 = 纯水平旧行为）。
## 多段招：hit_index 为本招第几段命中（0 起）；multihit_hit_frames(move_id) 返回逐段命中帧，供 arena 覆盖 profile 的 hit_frames。
## 喊招 / 挥砍弧：lookup_move(profile_id, slot) 读 guzhenren-move-choreography.json，
##   取 hud_callout / callout_show 给 HUD，取 melee_arc_kind 交给 Fable 的 on_melee_swing(kind, ...)。
## Shader 联动（可选）：r.seismic 时给 EffectView 层 bvn_vfx_glow.intensity 拉到 2.2 维持 r.flash_ticks + 2 帧；
##   受击角色 bvn_fighter_aura.flash_amount = 1.0 维持 r.flash_ticks 帧。

const CONFIG_PATH := "res://data/config/hit-feel.json"
const CHOREO_PATH := "res://data/config/guzhenren-move-choreography.json"
const TIER_ORDER := ["light", "mid", "heavy", "launch", "break", "super", "slam_heavy", "clash"]  # slam_heavy / clash 追加在末尾，保持旧 tier_level 不变
const SCALE_KEYS := ["freeze", "shake", "shake_y", "shake_ticks", "flash_ticks", "flash_alpha", "tint", "slow", "target_shake", "punch_zoom"]
const SHAKE_MODE_DEFAULT := "alternate_2f"
const SHAKE_MODE_SEISMIC := "seismic"
const LEGACY_Y_RATIO := 0.35
const SLAM_Y_SIGN := -1.0  # 地震冲量方向：camera.offset.y 为负 = 镜头上移 = 画面下砸
const FLASH_FALLBACK := {"peak": 0.7, "hold_ticks": 1, "steps": 4, "color": "#FFFFFF"}
const SEISMIC_FALLBACK := {"freeze_min": 10, "freeze_max": 12, "flash_ticks": 2, "flash_alpha_min": 0.22, "hit_shake_target": 6, "shake_min": 4.0, "shake_y_ratio": 1.35, "shake_ticks_min": 12, "impulse_ticks": 2, "y_floor": 1.0, "target_shake_vertical": 0.5}

const DEFAULT_CONFIG := {
	"tier_map": {"0": "light", "3": "light", "5": "mid", "8": "heavy", "12": "launch", "18": "break", "24": "super"},
	"tiers": {
		"light": {"freeze": 4, "attacker_offset": 1, "shake": 1.2, "shake_ticks": 4, "flash_ticks": 0, "flash_alpha": 0.0, "tint": 3, "slow": 0, "target_shake": 3, "punch_zoom": 0, "camera_kick": 2.0, "sfx": "S1_light"},
		"mid": {"freeze": 6, "attacker_offset": 1, "shake": 2.4, "shake_ticks": 6, "flash_ticks": 0, "flash_alpha": 0.0, "tint": 5, "slow": 0, "target_shake": 4, "punch_zoom": 0, "camera_kick": 3.5, "sfx": "S2_mid"},
		"heavy": {"freeze": 8, "attacker_offset": 2, "shake": 5.5, "shake_ticks": 10, "flash_ticks": 1, "flash_alpha": 0.22, "tint": 8, "slow": 0, "target_shake": 6, "punch_zoom": 0, "camera_kick": 6.0, "sfx": "S3_heavy"},
		"launch": {"freeze": 10, "attacker_offset": 2, "shake": 6.5, "shake_ticks": 12, "flash_ticks": 1, "flash_alpha": 0.24, "tint": 10, "slow": 0, "target_shake": 7, "punch_zoom": 0, "camera_kick": 7.0, "sfx": "S3_heavy"},
		"break": {"freeze": 11, "attacker_offset": 2, "shake": 8.0, "shake_ticks": 14, "flash_ticks": 2, "flash_alpha": 0.26, "tint": 12, "slow": 10, "target_shake": 8, "punch_zoom": 0, "camera_kick": 8.5, "sfx": "S4_super"},
		"super": {"freeze": 14, "attacker_offset": 2, "shake": 9.5, "shake_ticks": 16, "flash_ticks": 2, "flash_alpha": 0.28, "tint": 14, "slow": 14, "target_shake": 9, "punch_zoom": 0, "camera_kick": 9.5, "sfx": "S4_super"},
		"slam_heavy": {"freeze": 11, "attacker_offset": 2, "shake": 7.0, "shake_y": 9.5, "shake_ticks": 16, "flash_ticks": 2, "flash_alpha": 0.28, "tint": 14, "slow": 8, "target_shake": 8, "punch_zoom": 0, "camera_kick": 10.0, "sfx": "S4_super", "shake_mode": "seismic", "impact": "slam_heavy"},
		"clash": {"freeze": 10, "attacker_offset": 0, "shake": 3.5, "shake_ticks": 8, "flash_ticks": 1, "flash_alpha": 0.20, "tint": 0, "slow": 0, "target_shake": 4, "punch_zoom": 0, "camera_kick": 4.5, "sfx": "clash"},
	},
	"tier_alias": {"slam": "slam_heavy", "hammer_impact": "slam_heavy"},
	"seismic": {
		"impacts": {
			"slam_heavy": {"freeze_min": 10, "freeze_max": 12, "flash_ticks": 2, "flash_alpha_min": 0.22, "hit_shake_target": 6, "shake_min": 4.5, "shake_y_ratio": 1.38, "shake_ticks_min": 12, "impulse_ticks": 2, "y_floor": 1.0, "target_shake_vertical": 0.55},
			"hammer_impact": {"freeze_min": 11, "freeze_max": 12, "flash_ticks": 2, "flash_alpha_min": 0.24, "hit_shake_target": 7, "shake_min": 5.5, "shake_y_ratio": 1.6, "shake_ticks_min": 14, "impulse_ticks": 3, "y_floor": 1.0, "target_shake_vertical": 0.65},
		},
	},
	"slot_alias": {
		"砍1": "J1", "砍2": "J2", "砍3": "J3", "砍4": "J4", "砍5": "J5",
		"背身": "SJ", "砍技1": "SFJ", "砍技2": "WJ", "招1": "U", "招2": "SU", "招3": "WU",
		"必杀": "I", "上必杀": "WI", "超必杀": "SI", "跳砍": "KJ", "跳招": "KU", "空中必杀": "KI",
		"摔1": "LJ", "派生3": "A", "派生4": "B", "砍6": "J6", "拼刀": "CLASH",
	},
	"slot_map": {
		"J1": {"tier": "light", "freeze": 4, "shake": 1.2, "shake_ticks": 4, "camera_kick": 1.8},
		"J2": {"tier": "light", "freeze": 4, "shake": 1.5, "shake_ticks": 4, "camera_kick": 2.2},
		"J3": {"tier": "mid", "freeze": 5, "shake": 2.2, "shake_ticks": 6, "camera_kick": 3.0},
		"KJ": {"tier": "light", "freeze": 4, "shake": 1.4, "shake_ticks": 4, "camera_kick": 2.0},
		"SI": "super",
		"J4": {"tier": "mid", "freeze": 6, "shake": 3.0, "shake_ticks": 6, "camera_kick": 4.0},
		"J5": {"tier": "mid", "freeze": 8, "shake": 4.2, "shake_ticks": 8, "target_shake": 6, "camera_kick": 5.5},
		"J6": {"tier": "heavy", "freeze": 11, "shake": 6.5, "shake_ticks": 12, "flash_ticks": 1, "flash_alpha": 0.18, "target_shake": 9, "camera_kick": 7.5},
		"CLASH": "clash",
		"SJ": {"tier": "mid", "freeze": 5, "shake": 2.0, "shake_ticks": 5, "camera_kick": 3.0},
		"SFJ": {"tier": "mid", "freeze": 5, "shake": 2.0, "shake_ticks": 5, "camera_kick": 3.0},
		"WJ": {"tier": "mid", "freeze": 6, "shake": 2.6, "shake_ticks": 6, "target_shake": 5, "camera_kick": 4.0},
		"U": {"tier": "mid", "freeze": 5, "shake": 2.0, "shake_ticks": 5, "camera_kick": 3.0},
		"SU": {"tier": "mid", "freeze": 5, "shake": 2.0, "shake_ticks": 5, "camera_kick": 3.0},
		"WU": {"tier": "mid", "freeze": 6, "shake": 2.6, "shake_ticks": 6, "target_shake": 5, "camera_kick": 4.0},
		"I": "heavy",
		"WI": {"tier": "launch", "freeze": 10},
		"KU": {"tier": "mid", "freeze": 5, "shake": 2.0, "shake_ticks": 5, "camera_kick": 3.0},
		"KI": "heavy",
		"LJ": {"tier": "heavy", "freeze": 8, "shake": 3.0, "shake_ticks": 6, "flash_ticks": 0, "flash_alpha": 0.0, "camera_kick": 4.0},
		"A": {"tier": "mid", "freeze": 6, "shake": 2.4, "shake_ticks": 6, "camera_kick": 3.5},
		"B": {"tier": "mid", "freeze": 6, "shake": 2.4, "shake_ticks": 6, "camera_kick": 3.5},
	},
	"move_overrides": {
		"lg.i": {"name": "撼世龙锤", "tier": "hammer_impact", "freeze": 12, "shake": 7.0, "shake_y": 10.0, "shake_ticks": 18, "flash_alpha": 0.26, "slow": 10},
	},
	"multihit": {
		"lg3.si": {
			"name": "三气归来",
			"ignore_combo_decay": true,
			"hit_frames": [23, 27, 31, 35, 39, 43, 47, 51, 57],
			"segments": [
				{"tier": "light", "freeze": 3, "target_shake": 2},
				{"tier": "light", "freeze": 3, "target_shake": 2},
				{"tier": "light", "freeze": 4, "shake": 1.0, "shake_ticks": 2, "target_shake": 3, "sfx": "S2_mid"},
				{"tier": "light", "freeze": 3, "target_shake": 2},
				{"tier": "light", "freeze": 3, "target_shake": 2},
				{"tier": "light", "freeze": 4, "shake": 1.0, "shake_ticks": 2, "target_shake": 3, "sfx": "S2_mid"},
				{"tier": "light", "freeze": 3, "target_shake": 2},
				{"tier": "light", "freeze": 4, "shake": 1.5, "shake_ticks": 2, "target_shake": 3, "sfx": "S2_mid"},
				{"tier": "slam_heavy", "freeze": 11, "shake": 8.0, "shake_y": 10.0, "shake_ticks": 16, "flash_ticks": 2, "flash_alpha": 0.24, "tint": 14, "slow": 12, "target_shake": 6, "sfx": "S4_super"},
			],
		},
		"fy.si": {
			"name": "万我大手印",
			"ignore_combo_decay": true,
			"hit_frames": [29, 43, 57],
			"segments": [
				{"tier": "heavy", "freeze": 8, "flash_ticks": 1},
				{"tier": "heavy", "freeze": 8, "flash_ticks": 1},
				{"tier": "slam_heavy", "freeze": 12, "shake": 7.0, "shake_y": 10.0, "slow": 12},
			],
		},
		"lg.si": {
			"name": "气盖山河",
			"ignore_combo_decay": true,
			"segments": [
				{"tier": "heavy", "freeze": 9},
				{"tier": "heavy", "freeze": 9},
				{"tier": "slam_heavy", "freeze": 12, "shake": 7.0, "shake_y": 9.5, "slow": 12},
			],
		},
		"lg2.si": {
			"name": "气盖山河·龙门镇岳",
			"ignore_combo_decay": true,
			"hit_frames": [27, 41, 59],
			"segments": [
				{"tier": "heavy", "freeze": 9},
				{"tier": "heavy", "freeze": 9},
				{"tier": "hammer_impact", "freeze": 12, "shake": 7.5, "shake_y": 11.0, "slow": 12},
			],
		},
	},
	"guard_scale": {"freeze": 0.7, "freeze_add": 0, "shake": 0.45, "shake_y": 0.45, "shake_ticks": 0.5, "flash_ticks": 0.0, "flash_alpha": 0.0, "tint": 0.0, "slow": 0.0, "target_shake": 0.5, "punch_zoom": 0.0},
	"parry_scale": {"freeze": 1.0, "freeze_add": 3, "shake": 0.8, "shake_y": 0.8, "shake_ticks": 1.0, "flash_ticks": 1.0, "flash_ticks_add": 1, "flash_alpha": 1.0, "flash_alpha_add": 0.1, "tint": 0.0, "slow": 0.0, "target_shake": 0.6, "punch_zoom": 0.0},
	"combo_decay": {"freeze": 1.0, "freeze_add": 0, "shake": 0.7, "shake_y": 0.7, "shake_ticks": 0.75, "flash_ticks": 1.0, "flash_alpha": 0.6, "tint": 1.0, "slow": 0.5, "target_shake": 0.75, "punch_zoom": 0.0},
	"flash_uniforms": {
		"light": {"peak": 0.65, "hold_ticks": 2, "steps": 3, "color": "#FFFFFF"},
		"mid": {"peak": 0.78, "hold_ticks": 2, "steps": 4, "color": "#FFFFFF"},
		"heavy": {"peak": 0.95, "hold_ticks": 2, "steps": 4, "color": "#FFFFFF"},
		"launch": {"peak": 0.98, "hold_ticks": 2, "steps": 4, "color": "#FFFFFF"},
		"break": {"peak": 1.0, "hold_ticks": 3, "steps": 4, "color": "#FFE6B0"},
		"super": {"peak": 1.0, "hold_ticks": 3, "steps": 5, "color": "#FFF2D6"},
		"slam_heavy": {"peak": 1.0, "hold_ticks": 3, "steps": 5, "color": "#FFF2D6"},
		"clash": {"peak": 0.88, "hold_ticks": 2, "steps": 3, "color": "#FFE08A"},
		"guard": {"peak": 0.55, "hold_ticks": 2, "steps": 3, "color": "#9FD8FF"},
		"parry": {"peak": 0.88, "hold_ticks": 2, "steps": 3, "color": "#FFD25A"},
	},
	"directional_jitter": {"perpendicular": 0.0},
	"limits": {"freeze_min": 2, "freeze_max": 14, "shake_max": 10.0, "shake_y_max": 12.0, "shake_ticks_max": 24, "flash_ticks_min": 0, "flash_ticks_max": 2, "flash_alpha_max": 0.3, "tint_max": 18, "slow_max": 18, "target_shake_max": 12, "punch_zoom_max": 0},
}

const ENTRY_META_KEYS := ["tier", "name", "comment"]

var _tiers: Dictionary = {}
var _thresholds: Array = []  # [[阈值:int, 档位名:String], ...] 升序
var _slot_map: Dictionary = {}
var _slot_alias: Dictionary = {}
var _tier_alias: Dictionary = {}
var _seismic_impacts: Dictionary = {}
var _move_overrides: Dictionary = {}
var _multihit: Dictionary = {}
var _guard: Dictionary = {}
var _parry: Dictionary = {}
var _decay: Dictionary = {}
var _limits: Dictionary = {}
var _flash_uniforms: Dictionary = {}
var _jitter: Dictionary = {}
var _choreo: Dictionary = {}
var _choreo_loaded := false
var _ready := false


## 读取 JSON；文件缺失或解析失败时返回空字典（setup 会自动回落内置默认值，不报错）。
static func load_config(path: String = CONFIG_PATH) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(path)) != OK:
		return {}
	var data = json.data
	return data if data is Dictionary else {}


func setup(config: Dictionary) -> void:
	var cfg: Dictionary = config
	if cfg.is_empty():
		cfg = load_config()
	_tiers = {}
	var base_tiers: Dictionary = DEFAULT_CONFIG["tiers"]
	var user_tiers = cfg.get("tiers", {})
	for name in TIER_ORDER:
		var merged: Dictionary = (base_tiers[name] as Dictionary).duplicate()
		if user_tiers is Dictionary and user_tiers.get(name) is Dictionary:
			merged.merge(user_tiers[name], true)
		_tiers[name] = merged
	_guard = _merged(cfg, "guard_scale")
	_parry = _merged(cfg, "parry_scale")
	_decay = _merged(cfg, "combo_decay")
	_limits = _merged(cfg, "limits")
	_flash_uniforms = _merged(cfg, "flash_uniforms")
	_jitter = _merged(cfg, "directional_jitter")
	_slot_map = _merged(cfg, "slot_map")
	_slot_alias = _merged(cfg, "slot_alias")
	_tier_alias = _merged(cfg, "tier_alias")
	_move_overrides = _merged(cfg, "move_overrides")
	_multihit = _merged(cfg, "multihit")
	_seismic_impacts = {}
	var base_impacts: Dictionary = (DEFAULT_CONFIG["seismic"] as Dictionary)["impacts"]
	var user_seismic = cfg.get("seismic", {})
	var user_impacts = user_seismic.get("impacts", {}) if user_seismic is Dictionary else {}
	for key in base_impacts.keys():
		_seismic_impacts[key] = (base_impacts[key] as Dictionary).duplicate()
	if user_impacts is Dictionary:
		for key in user_impacts.keys():
			if user_impacts[key] is Dictionary:
				var prof: Dictionary = (_seismic_impacts.get(key, SEISMIC_FALLBACK) as Dictionary).duplicate()
				prof.merge(user_impacts[key], true)
				_seismic_impacts[key] = prof
	_thresholds = []
	var map: Dictionary = (DEFAULT_CONFIG["tier_map"] as Dictionary).duplicate()
	var user_map = cfg.get("tier_map", {})
	if user_map is Dictionary and not user_map.is_empty():
		map = user_map
	for key in map.keys():
		var tier_name := str(map[key])
		if _tiers.has(tier_name) and str(key).is_valid_float():
			_thresholds.append([int(float(str(key))), tier_name])
	_thresholds.sort_custom(func(x, y): return int(x[0]) < int(y[0]))
	_ready = true


## tier 为 arena 原始数组：[hitstop, shake, flash, flash_alpha, tint]（tier[0] 也可以直接是档位名字符串，含 "slam_heavy" / "hammer_impact"）。
## slot（可选）：槽位 "J1".."J5"/"SJ"/"WJ"/"U"/"I"/"WI"/"SI"… 或中文 "砍1"/"背身"/"砍技2"/"招1"/"必杀"…（经 slot_alias 归一）。
##   命中 slot_map 时强制该档位并叠加绝对覆写（普攻永不升到重击档）。
## move_id（可选）：如 "lg3.si"；命中 move_overrides 再覆写；命中 multihit 时按 hit_index 逐段取参数。
## hit_index（可选）：本招第几段命中，0 起；-1 表示不按段。
## knockback（可选，Stage5C）：击退向量（如 Vector2(face * kb_x, kb_y)），决定 hit_shake_axis 方向性抖动。
## 可选参数按位置传入：compute_hit_response(tier, guard, parry, peak, slot, move_id, hit_index, knockback)。
## Stage5C：声明为 4 个固定参数 + 变长参数 → 满足 battle_plugins.load_slot 的 {"compute_hit_response": 4} 签名契约
##   （5B 的 7 参数声明不满足契约，插槽一直回落到内置表、hit-feel.json 从未生效），旧的 4~7 参数调用全部照常可用。
func compute_hit_response(tier: Array, is_guard: bool, is_parry: bool, combo_peak: bool, ...extra: Array) -> Dictionary:
	var slot := str(extra[0]) if extra.size() > 0 and extra[0] != null else ""
	var move_id := str(extra[1]) if extra.size() > 1 and extra[1] != null else ""
	var hit_index := int(extra[2]) if extra.size() > 2 and extra[2] != null else -1
	var knockback: Vector2 = extra[3] if extra.size() > 3 and extra[3] is Vector2 else Vector2.ZERO
	return _compute_hit_response(tier, is_guard, is_parry, combo_peak, slot, move_id, hit_index, knockback)


func _compute_hit_response(tier: Array, is_guard: bool, is_parry: bool, combo_peak: bool, slot: String, move_id: String, hit_index: int, knockback: Vector2) -> Dictionary:
	if not _ready:
		setup({})
	var over := {}
	var tier_name := resolve_tier_name(tier)
	if not tier.is_empty() and (tier[0] is String or tier[0] is StringName) and _tier_alias.has(str(tier[0])):
		over["impact"] = str(tier[0])
	var slot_key := canonical_slot(slot)
	if slot_key != "" and _slot_map.has(slot_key):
		tier_name = _take_entry(_slot_map[slot_key], tier_name, over)
	if move_id != "" and _move_overrides.has(move_id):
		tier_name = _take_entry(_move_overrides[move_id], tier_name, over)
	var seg := _multihit_segment(move_id, hit_index)
	var is_multihit := not seg.is_empty()
	var ignore_decay := false
	if is_multihit:
		over = {}  # 段参数完整定义本段，不继承槽位覆写
		tier_name = _take_entry(seg["entry"], tier_name, over)
		ignore_decay = bool((_multihit[move_id] as Dictionary).get("ignore_combo_decay", true))
	var src: Dictionary = _tiers.get(tier_name, _tiers["mid"])
	var v := {}
	for key in SCALE_KEYS:
		v[key] = float(over.get(key, src.get(key, -1.0 if key == "shake_y" else 0.0)))  # shake_y < 0 = 未指定（走旧 0.35 比例）

	# 非显式 multihit 表的多段招（hit_index > 0）按段数阶梯递增强度，突出终结感
	var generic_hit_ramp := 1.0
	if not is_multihit and hit_index > 0:
		generic_hit_ramp = 1.0 + minf(float(hit_index) * 0.08, 0.35)
		if float(v["shake"]) > 0.0:
			v["shake"] = float(v["shake"]) * generic_hit_ramp
		if float(v["shake_y"]) > 0.0:
			v["shake_y"] = float(v["shake_y"]) * generic_hit_ramp

	# ---- 地震式重砸（slam_heavy / hammer_impact）----
	var shake_mode := str(over.get("shake_mode", src.get("shake_mode", SHAKE_MODE_DEFAULT)))
	var seismic := shake_mode == SHAKE_MODE_SEISMIC
	var clean_hit := not is_guard and not is_parry
	var impact := ""
	var prof: Dictionary = {}
	if seismic:
		impact = str(over.get("impact", src.get("impact", tier_name)))
		prof = _impact_profile(impact)
		if float(v["shake_y"]) < 0.0:
			v["shake_y"] = float(v["shake"]) * float(prof.get("shake_y_ratio", 1.35))
		ignore_decay = true  # 大招终结重砸不被连段衰减削弱
	else:
		shake_mode = SHAKE_MODE_DEFAULT

	if is_parry:
		_apply(v, _parry)
	elif is_guard:
		_apply(v, _guard)
	elif not combo_peak and not ignore_decay:
		_apply(v, _decay)  # 连段中段：只软化震屏/白闪，阶梯顿帧保持不变

	var freeze := clampi(roundi(v["freeze"]), int(_limits["freeze_min"]), int(_limits["freeze_max"]))
	var shake := clampf(float(v["shake"]), 0.0, float(_limits["shake_max"]))
	if seismic and clean_hit:
		shake = maxf(shake, float(prof.get("shake_min", 4.0)))
	if shake < 0.5:
		shake = 0.0
	var shake_y := 0.0
	if shake > 0.0:
		if float(v["shake_y"]) < 0.0:
			shake_y = shake * LEGACY_Y_RATIO
		else:
			shake_y = clampf(float(v["shake_y"]), 0.0, float(_limits.get("shake_y_max", 12.0)))
		if seismic and clean_hit:
			shake_y = maxf(shake_y, shake)  # 垂直主导：shake_y ≥ shake
	var impulse_ticks := int(prof.get("impulse_ticks", 2)) if seismic else 0
	var shake_ticks := clampi(roundi(v["shake_ticks"]), 0, int(_limits["shake_ticks_max"])) if shake > 0.0 else 0
	if shake > 0.0 and shake_ticks < 2:
		shake_ticks = 2  # 至少一个完整的 2 帧交替周期
	if seismic and shake > 0.0:
		var min_ticks := impulse_ticks + 2
		if clean_hit:
			min_ticks = maxi(min_ticks, int(prof.get("shake_ticks_min", 12)))
		shake_ticks = clampi(maxi(shake_ticks, min_ticks), 0, int(_limits["shake_ticks_max"]))
	var flash_ticks := clampi(roundi(v["flash_ticks"]), int(_limits["flash_ticks_min"]), int(_limits["flash_ticks_max"]))
	var flash_alpha := clampf(float(v["flash_alpha"]), 0.0, float(_limits["flash_alpha_max"])) if flash_ticks > 0 else 0.0
	if flash_alpha <= 0.0:
		flash_ticks = 0
	var target_shake := clampi(roundi(v["target_shake"]), 0, int(_limits["target_shake_max"]))
	if seismic and clean_hit:
		freeze = clampi(freeze, int(prof.get("freeze_min", 10)), int(prof.get("freeze_max", 12)))
		flash_ticks = clampi(int(prof.get("flash_ticks", 2)), 0, int(_limits["flash_ticks_max"]))
		flash_alpha = clampf(maxf(float(v["flash_alpha"]), float(prof.get("flash_alpha_min", 0.22))), 0.0, float(_limits["flash_alpha_max"]))
		if flash_ticks <= 0:
			flash_alpha = 0.0
		target_shake = clampi(int(prof.get("hit_shake_target", 6)), 0, int(_limits["target_shake_max"]))
	if shake <= 0.0:
		shake_mode = SHAKE_MODE_DEFAULT
		impulse_ticks = 0
	var attacker_offset := int(over.get("attacker_offset", src.get("attacker_offset", 0)))
	var attacker_freeze := clampi(freeze - maxi(attacker_offset, 0), mini(int(_limits["freeze_min"]), freeze), freeze)
	var flash_key := "parry" if is_parry else ("guard" if is_guard else tier_name)
	var flash_prof := flash_profile(flash_key)
	var flash_span := maxi(freeze, int(flash_prof.get("hold_ticks", 2)) + 1)
	var axis := jitter_axis(knockback, float(_jitter.get("perpendicular", 0.0)))
	var kick_base := float(over.get("camera_kick", src.get("camera_kick", maxf(shake * 0.85, 1.5))))
	var kb_len := knockback.length()
	var kb_boost := 1.0 + clampf((kb_len - 10.0) / 36.0, 0.0, 0.35)
	if is_multihit:
		kick_base *= 1.22 if bool(seg.get("final", false)) else 0.62
	else:
		kick_base *= generic_hit_ramp
	if is_guard:
		kick_base *= 0.55
	elif is_parry:
		kick_base *= 0.75
	elif not combo_peak and not ignore_decay:
		kick_base *= 0.78
	var kick_amp := clampf(kick_base * kb_boost, 0.0, 11.0)
	var camera_kick_x := roundf(axis.x * kick_amp) if kick_amp >= 0.5 else 0.0
	var camera_kick_y := 0.0
	if seismic and clean_hit:
		camera_kick_y = roundf(SLAM_Y_SIGN * maxf(kick_amp * 0.85, 4.0))
	elif kick_amp >= 0.5 and absf(axis.y) > 0.05:
		camera_kick_y = roundf(axis.y * kick_amp * 0.6)
	var camera_kick_ticks := clampi(maxi(3, roundi(float(freeze) * 0.65)), 3, 10) if (absf(camera_kick_x) >= 0.5 or absf(camera_kick_y) >= 0.5) else 0
	return {
		"freeze_ticks": freeze,
		"shake": shake,
		"flash_ticks": flash_ticks,
		"flash_alpha": flash_alpha,
		"tint_frames": clampi(roundi(v["tint"]), 0, int(_limits["tint_max"])),
		"slow_frames": clampi(roundi(v["slow"]), 0, int(_limits["slow_max"])),
		"hit_shake_target": target_shake,
		# 以下为附加键（Stage 9 全字段透传至 battle_plugins / arena / camera_rig / battle_shaders）
		"hit_shake_ticks": freeze if target_shake > 0 else 0,
		"hit_shake_vertical": float(prof.get("target_shake_vertical", 0.0)) if seismic else 0.0,
		"shake_ticks": shake_ticks,
		"shake_y": shake_y,
		"shake_mode": shake_mode,
		"impulse_ticks": impulse_ticks,
		"seismic": seismic and shake > 0.0,
		"impact": impact,
		"punch_zoom": clampi(roundi(v["punch_zoom"]), 0, int(_limits["punch_zoom_max"])),
		"camera_locked": shake <= 0.0 and camera_kick_ticks <= 0,
		"camera_kick_x": camera_kick_x,
		"camera_kick_y": camera_kick_y,
		"camera_kick_ticks": camera_kick_ticks,
		"tier_name": tier_name,
		"tier_level": TIER_ORDER.find(tier_name),
		"sfx_tier": "parry" if is_parry else ("guard" if is_guard else str(over.get("sfx", src.get("sfx", "")))),
		"slot": slot_key,
		"is_guard": is_guard,
		"is_parry": is_parry,
		"multihit_index": int(seg.get("index", hit_index if hit_index >= 0 else -1)),
		"multihit_total": int(seg.get("total", 0)),
		"multihit_final": bool(seg.get("final", false)),
		# Stage5C/Stage9：非对称顿帧 · 方向性抖动 · 受击闪光 uniform
		"defender_freeze_ticks": freeze,
		"attacker_freeze_ticks": attacker_freeze,
		"hit_shake_axis": axis,
		"flash_uniforms": {
			"key": flash_key,
			"peak": float(flash_prof.get("peak", 0.7)),
			"hold_ticks": int(flash_prof.get("hold_ticks", 2)),
			"steps": int(flash_prof.get("steps", 4)),
			"ticks": flash_span,
			"color": Color(str(flash_prof.get("color", "#FFFFFF"))),
		},
	}


## 拼刀档：10t 对称顿帧（攻防双方同时解冻）。
func clash_response() -> Dictionary:
	return compute_hit_response(["clash"], false, false, true, "CLASH")


func flash_profile(key: String) -> Dictionary:
	if not _ready:
		setup({})
	var prof = _flash_uniforms.get(key, _flash_uniforms.get("mid", FLASH_FALLBACK))
	return (prof as Dictionary).duplicate() if prof is Dictionary else FLASH_FALLBACK.duplicate()


## 击退向量 → 单位抖动轴（零向量回落水平 +x）。perpendicular > 0 时混入少量法向分量（斜向震颤）。
static func jitter_axis(knockback: Vector2, perpendicular: float = 0.0) -> Vector2:
	if knockback.length_squared() < 0.0001:
		return Vector2.RIGHT
	var axis := knockback.normalized()
	if perpendicular > 0.0:
		axis = (axis + Vector2(-axis.y, axis.x) * perpendicular).normalized()
	return axis


## 方向性受击抖动（只作用于受击角色）：第 1 帧沿击退方向满幅推出，之后沿同一轴每帧反向回弹，
## 振幅按剩余顿帧线性衰减到 0；整像素输出。knockback 为零时等价于水平左右抖动。
static func hit_shake_offset(amplitude: float, ticks_left: int, ticks_total: int, knockback: Vector2 = Vector2.ZERO, perpendicular: float = 0.0) -> Vector2:
	if amplitude <= 0.0 or ticks_left <= 0 or ticks_total <= 0:
		return Vector2.ZERO
	var axis := jitter_axis(knockback, perpendicular)
	var k := float(ticks_left) / float(ticks_total)
	var elapsed := ticks_total - ticks_left
	var dir := 1.0 if elapsed % 2 == 0 else -1.0
	return (axis * amplitude * k * dir).round()


## 受击闪光 shader uniform（bvn_fighter_aura.flash_amount / battle_shaders 的 hit_flash）：
## 前 hold_ticks 帧满值硬白，之后按 steps 级阶梯衰减（像素风不做平滑渐变）。
static func hit_flash_uniforms(ticks_left: int, ticks_total: int, peak: float = 0.7, hold_ticks: int = 1, steps: int = 4, color: Color = Color.WHITE) -> Dictionary:
	var amount := 0.0
	if ticks_left > 0 and ticks_total > 0:
		var elapsed := ticks_total - ticks_left
		if elapsed < hold_ticks:
			amount = peak
		else:
			var span := maxi(1, ticks_total - hold_ticks)
			var k := float(ticks_left) / float(span)
			var n := float(maxi(1, steps))
			amount = peak * clampf(ceilf(k * n) / n, 0.0, 1.0)
	return {"flash_amount": amount, "hit_flash": amount, "flash_color": color, "aura_strength": amount * 0.35}


## 便捷版：直接用 compute_hit_response 返回的 r.flash_uniforms。
static func flash_uniforms_from(response: Dictionary, ticks_left: int) -> Dictionary:
	var fu = response.get("flash_uniforms", {})
	if not fu is Dictionary or fu.is_empty():
		return hit_flash_uniforms(0, 0)
	return hit_flash_uniforms(ticks_left, int(fu.get("ticks", 0)), float(fu.get("peak", 0.7)), int(fu.get("hold_ticks", 1)), int(fu.get("steps", 4)), fu.get("color", Color.WHITE))


## 受击方独立微抖：给定剩余帧数，返回本帧像素偏移（左右交替、逐帧衰减，确定性）。只作用于受击角色，不动镜头。
## vertical_ratio（可选，slam 用 r.hit_shake_vertical）：附加反相垂直分量 → 斜向震颤；缺省 0 = 旧行为。
static func target_shake_offset(amplitude: int, ticks_left: int, ticks_total: int, vertical_ratio: float = 0.0) -> Vector2:
	if amplitude <= 0 or ticks_left <= 0 or ticks_total <= 0:
		return Vector2.ZERO
	var k := float(ticks_left) / float(ticks_total)
	var dir := 1.0 if ticks_left % 2 == 0 else -1.0
	var y := roundf(-dir * float(amplitude) * k * vertical_ratio) if vertical_ratio > 0.0 else 0.0
	return Vector2(roundf(dir * float(amplitude) * k), y)


## BVN renderShakeX/Y：全屏震屏每 2 帧反向一次、线性衰减（shake > 0 时才有值；light 恒为 0）。
## amplitude_y < 0（缺省）= 旧行为 y = x × 0.35；mode = "seismic" 时转 seismic_shake_offset。
static func screen_shake_offset(amplitude: float, ticks_left: int, ticks_total: int, amplitude_y: float = -1.0, mode: String = SHAKE_MODE_DEFAULT, impulse_ticks: int = 2) -> Vector2:
	if amplitude <= 0.0 or ticks_left <= 0 or ticks_total <= 0:
		return Vector2.ZERO
	if mode == SHAKE_MODE_SEISMIC:
		return seismic_shake_offset(amplitude, amplitude_y if amplitude_y >= 0.0 else amplitude * LEGACY_Y_RATIO, ticks_left, ticks_total, impulse_ticks)
	var k := float(ticks_left) / float(ticks_total)
	var elapsed := maxi(0, ticks_total - ticks_left)
	var half := elapsed >> 1
	var dir := 1.0 if half % 2 == 0 else -1.0
	if amplitude_y < 0.0 or absf(amplitude_y - amplitude * LEGACY_Y_RATIO) < 0.0001:
		return Vector2(roundf(dir * maxf(amplitude * k, 1.0)), roundf(dir * amplitude * k * 0.35))
	return Vector2(roundf(dir * maxf(amplitude * k, 1.0)), roundf(dir * amplitude_y * k))


## 地震式重砸震屏（slam_heavy / hammer_impact）：
##   前 impulse_ticks 帧：y = SLAM_Y_SIGN × 满幅（整屏下砸，不交替），x 半幅；
##   之后：y 以「先回弹」相位每 2 帧上下交替、x 每 2 帧左右交替，均线性衰减，y 至少 y_floor 像素（隆隆余震）。
##   全部 roundf → 整像素，像素画不发虚；纯整数帧驱动 → 回放确定。
static func seismic_shake_offset(amplitude_x: float, amplitude_y: float, ticks_left: int, ticks_total: int, impulse_ticks: int = 2, y_floor: float = 1.0) -> Vector2:
	if (amplitude_x <= 0.0 and amplitude_y <= 0.0) or ticks_left <= 0 or ticks_total <= 0:
		return Vector2.ZERO
	var k := float(ticks_left) / float(ticks_total)
	var elapsed := ticks_total - ticks_left
	var hdir := 1.0 if (ticks_left >> 1) % 2 == 0 else -1.0
	var x := roundf(hdir * maxf(amplitude_x * k, 1.0)) if amplitude_x > 0.0 else 0.0
	var y := 0.0
	if elapsed < impulse_ticks:
		x = roundf(x * 0.5)
		y = SLAM_Y_SIGN * maxf(amplitude_y, 1.0)
	elif amplitude_y > 0.0:
		var phase := (elapsed - impulse_ticks) >> 1
		var vdir := -SLAM_Y_SIGN if phase % 2 == 0 else SLAM_Y_SIGN
		y = vdir * maxf(amplitude_y * k, y_floor)
	return Vector2(x, roundf(y))


func resolve_tier_name(tier: Array) -> String:
	if tier.is_empty():
		return "mid"
	var head = tier[0]
	if head is String or head is StringName:
		var s := str(head)
		if _tier_alias.has(s):
			s = str(_tier_alias[s])
		return s if _tiers.has(s) else "mid"
	var value := int(head)
	var result := "light"
	for pair in _thresholds:
		if value >= int(pair[0]):
			result = str(pair[1])
	return result


## 中文槽位 / 小写 → 规范槽位码（"砍技2" → "WJ"，"si" → "SI"）。
func canonical_slot(slot: String) -> String:
	if slot == "":
		return ""
	if not _ready:
		setup({})
	if _slot_alias.has(slot):
		return str(_slot_alias[slot])
	return slot.to_upper()


func get_tier(tier_name: String) -> Dictionary:
	return (_tiers.get(tier_name, {}) as Dictionary).duplicate()


## 地震冲击参数（"slam_heavy" / "hammer_impact"）；未知名回落 slam_heavy。
func get_impact_profile(impact: String) -> Dictionary:
	if not _ready:
		setup({})
	return _impact_profile(impact).duplicate()


## 多段招逐段命中帧（未配置时返回空数组，arena 继续用 combat-profiles 的 hit_frames）。
func multihit_hit_frames(move_id: String) -> Array:
	if not _ready:
		setup({})
	var prof = _multihit.get(move_id)
	if prof is Dictionary and prof.get("hit_frames") is Array:
		return (prof["hit_frames"] as Array).duplicate()
	return []


## 读原著招式编排：profile_id 如 "fy2"，slot 可为中文槽位或槽位码。
## 返回 {gzr_name, hud_callout, callout_show, melee_arc_kind, hit_tier, sfx_tier, sfx, ...}；未配置返回 {}。
func lookup_move(profile_id: String, slot: String) -> Dictionary:
	if not _choreo_loaded:
		_choreo = load_config(CHOREO_PATH)
		_choreo_loaded = true
	var profiles = _choreo.get("profiles", {})
	if not profiles is Dictionary:
		return {}
	var code := canonical_slot(slot)
	var pid := profile_id
	var guard := 0
	while pid != "" and guard < 4:
		guard += 1
		var prof = profiles.get(pid)
		if not prof is Dictionary:
			return {}
		var moves = prof.get("moves", {})
		if moves is Dictionary:
			if moves.get(slot) is Dictionary:
				return (moves[slot] as Dictionary).duplicate()
			for k in moves.keys():
				if canonical_slot(str(k)) == code and moves[k] is Dictionary:
					return (moves[k] as Dictionary).duplicate()
		pid = str(prof.get("inherit", ""))
	return {}


## 挥砍弧参数（供 Fable on_melee_swing 使用）：返回 arc_kinds[kind]，未知 kind 返回 {}。
func get_arc_kind(kind: String) -> Dictionary:
	if not _choreo_loaded:
		_choreo = load_config(CHOREO_PATH)
		_choreo_loaded = true
	var kinds = _choreo.get("arc_kinds", {})
	if kinds is Dictionary and kinds.get(kind) is Dictionary:
		return (kinds[kind] as Dictionary).duplicate()
	return {}


func _impact_profile(impact: String) -> Dictionary:
	if _seismic_impacts.get(impact) is Dictionary:
		return _seismic_impacts[impact]
	if _seismic_impacts.get("slam_heavy") is Dictionary:
		return _seismic_impacts["slam_heavy"]
	return SEISMIC_FALLBACK


func _multihit_segment(move_id: String, hit_index: int) -> Dictionary:
	if move_id == "" or hit_index < 0 or not _multihit.has(move_id):
		return {}
	var prof = _multihit[move_id]
	if not prof is Dictionary:
		return {}
	var segs = prof.get("segments", [])
	if not segs is Array or (segs as Array).is_empty():
		return {}
	var idx := clampi(hit_index, 0, segs.size() - 1)
	return {"entry": segs[idx], "index": idx, "total": segs.size(), "final": idx == segs.size() - 1}


## 档位条目：字符串 = 档位名（可为 tier_alias）；字典 = {tier, 其余键为绝对覆写}。覆写写入 over，返回最终档位名。
func _take_entry(entry, fallback: String, over: Dictionary) -> String:
	if entry is String or entry is StringName:
		return _resolve_entry_tier(str(entry), fallback, over)
	if entry is Dictionary:
		for k in entry.keys():
			if not str(k) in ENTRY_META_KEYS:
				over[str(k)] = entry[k]
		var name := _resolve_entry_tier(str(entry.get("tier", fallback)), fallback, over)
		if entry.has("impact"):
			over["impact"] = str(entry["impact"])  # 显式 impact 优先于别名推导
		return name
	return fallback


## 别名档位（hammer_impact）→ 真实档位（slam_heavy），并把别名记为 impact；非别名档位清掉上一层残留 impact。
func _resolve_entry_tier(name: String, fallback: String, over: Dictionary) -> String:
	var s := name
	if _tier_alias.has(s):
		over["impact"] = s
		s = str(_tier_alias[s])
	else:
		over.erase("impact")
	return s if _tiers.has(s) else fallback


func _merged(cfg: Dictionary, key: String) -> Dictionary:
	var out: Dictionary = (DEFAULT_CONFIG[key] as Dictionary).duplicate(true)
	var user = cfg.get(key, {})
	if user is Dictionary:
		out.merge(user, true)
	return out


func _apply(v: Dictionary, scale: Dictionary) -> void:
	for key in SCALE_KEYS:
		if key == "shake_y" and float(v[key]) < 0.0:
			continue  # 未指定的 shake_y 保持哨兵值，最终按 shake × 0.35 推导
		v[key] = float(v[key]) * float(scale.get(key, 1.0)) + float(scale.get(key + "_add", 0.0))
