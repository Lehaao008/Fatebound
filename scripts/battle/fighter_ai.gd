extends RefCounted
## 《宿命决战·王庭之战（fate-v5）》Stage 5C 高机动双向疾奔、480px 瞬步闪避与六拍定拍立回 AI
## 适配 Stage 5C 全套核心升级：
##   1. 双向 24.0 疾奔（12.0 实际世界 px/tick）与 3200px 宽舞台立回摆动；
##   2. 480px L 瞬步闪避可读 20 px/tick U 飞行道具、100/300 气大招与空大反扑；
##   3. S+L（500px 鬼步绕背，落于对手身后 135px）主动破防、脱角与越弹反打；
##   4. 六拍定拍普攻（砍1..砍6，15..18t 单拍预输入）流畅确认接 SU / WU / I / WI / SI，含拼刀（Clash）对拼；
##   5. 防御中按 L（Guard-Dash）防破防 + 墙角受击 100 气替身（Hitstun Escape L）+ 破防/撞墙反弹兑现。
## 纯确定性输入契约：仅消费 state["rng_roll"] 与 state["tick"]，绝不依赖任何外部状态源。
## 地面坐标约定：y >= 0.0 为落地，y < 0.0 为浮空（越向上越小）。

const Tactic = preload("res://scripts/fighter_manifest/handlers/ai_tactic_base.gd")

const SPRINT_SPEED := 24.0
const ACTUAL_SPRINT_PX_PER_TICK := 12.0
const U_BOLT_SPEED := 20.0
const BAND_CLOSE_MAX := 88.0
const BAND_MID_MAX := 380.0
const SHUNBU_DIST := 480.0
const AIR_SHUNBU_DIST := 440.0
const GHOST_STEP_DIST := 500.0
const DASH_STAMINA_COST := 20.0
const DASH_CANCEL_TICK := 4
const CORNER_DANGER_MARGIN := 260.0

# Stage 5C 双向 24.0 疾奔差合摆动与大招诱避常量
const OSCILLATION_HOLD_MIN := 8
const OSCILLATION_HOLD_MAX := 18
const SPRINT_STOP_DIST := 62.0
const MELEE_ENTRY_DIST := SPRINT_STOP_DIST + ACTUAL_SPRINT_PX_PER_TICK * 0.5
const RETREAT_STOP_DIST := 340.0
const ULT_BAIT_MIN_DIST := 190.0
const ULT_BAIT_MAX_DIST := 420.0
const ULT_BAIT_EDGE_DIST := 260.0

# 六档难度参数表（difficulty 0..5）
const REACT_INTERVAL := [15, 11, 8, 5, 3, 2]
const AGGRO_RATE := [0.34, 0.48, 0.62, 0.78, 0.89, 0.97]
const DEFENSE_RATE := [0.30, 0.46, 0.60, 0.76, 0.88, 0.96]
const EVADE_SHOT_RATE := [0.36, 0.54, 0.70, 0.84, 0.93, 0.99]
const PUNISH_RATE := [0.24, 0.38, 0.56, 0.76, 0.88, 0.97]
const PARRY_RATE := [0.14, 0.24, 0.36, 0.54, 0.72, 0.86]
const CLASH_CHALLENGE_RATE := [0.05, 0.14, 0.26, 0.38, 0.48, 0.56]
const COMBO_MAX_SEG := [2, 3, 4, 5, 6, 6]
const DASH_STAMINA_FLOOR := [48.0, 42.0, 36.0, 30.0, 26.0, 22.0]
const BURST_ESCAPE_RATE := [0.10, 0.35, 0.58, 0.76, 0.88, 0.96]
const ULT_EVADE_DASH_RATE := [0.32, 0.52, 0.72, 0.86, 0.94, 0.99]

const NORMAL_CHAIN := ["砍1", "砍2", "砍3", "砍4", "砍5", "砍6"]
const OFFENSIVE_ACTIONS := [
	"砍1", "砍2", "砍3", "砍4", "砍5", "砍6",
	"砍技1", "砍技2", "背身", "摔1",
	"招1", "招2", "招3", "必杀", "上必杀", "超必杀",
	"跳砍", "跳招", "空中必杀", "派生3", "派生4"
]

var _last_tick: int = -1
var _self_side: int = -1
var _next_react_tick: int = 0
var _guard_until_tick: int = -1
var _move_intent: int = 0
var _last_press_tick: int = -10
var _last_dash_tick: int = -60
var _last_ghost_step_tick: int = -80
var _last_jump_tick: int = -60
var _last_throw_tick: int = -200
var _last_skill_tick: int = -120
var _last_parry_tick: int = -120
var _last_super_tick: int = -180
var _last_assist_tick: int = -300
var _normal_pulsed_seg: int = 0
var _normal_pulsed_tick: int = -10
var _want_throw_until: int = -1
var _air_chase_until: int = -1
var _special_route_cursor: int = 0
var _prev_action: String = ""
var _prev_foe_action: String = ""
var _dash_start_tick: int = -100
var _dash_offensive: bool = true
var _osc_dir: int = 0
var _osc_until_tick: int = -1
var _bait_active_until: int = -1
var _bait_cooldown_until: int = -1
var _ult_whiff_punish_until: int = -1
var _ult_whiff_foe_action: String = ""


func reset() -> void:
	_last_tick = -1
	_self_side = -1
	_next_react_tick = 0
	_guard_until_tick = -1
	_move_intent = 0
	_last_press_tick = -10
	_last_dash_tick = -60
	_last_ghost_step_tick = -80
	_last_jump_tick = -60
	_last_throw_tick = -200
	_last_skill_tick = -120
	_last_parry_tick = -120
	_last_super_tick = -180
	_last_assist_tick = -300
	_normal_pulsed_seg = 0
	_normal_pulsed_tick = -10
	_want_throw_until = -1
	_air_chase_until = -1
	_special_route_cursor = 0
	_prev_action = ""
	_prev_foe_action = ""
	_dash_start_tick = -100
	_dash_offensive = true
	_osc_dir = 0
	_osc_until_tick = -1
	_bait_active_until = -1
	_bait_cooldown_until = -1
	_ult_whiff_punish_until = -1
	_ult_whiff_foe_action = ""


func decide(state: Dictionary) -> Dictionary:
	var hold := {
		"left": false,
		"right": false,
		"up": false,
		"down": false,
	}
	var pressed := {
		"attack": false,
		"jump": false,
		"dash": false,
		"skill": false,
		"super": false,
		"assist": false,
	}

	var tick: int = _i(state, "tick", 0)
	if _last_tick >= 0 and tick < _last_tick:
		reset()
	_last_tick = tick

	var roll: float = clampf(_f(state, "rng_roll", 0.0), 0.0, 0.999999)
	var sub_a: float = _derive_roll(roll, tick, 1)
	var sub_b: float = _derive_roll(roll, tick, 2)
	var sub_c: float = _derive_roll(roll, tick, 3)
	var diff: int = clampi(_i(state, "difficulty", 2), 0, 5)

	var me: Dictionary = state.get("self", {}) if state.get("self") is Dictionary else {}
	var foe: Dictionary = state.get("enemy", {}) if state.get("enemy") is Dictionary else {}
	var bounds: Dictionary = state.get("stage_bounds", {}) if state.get("stage_bounds") is Dictionary else {}
	var shots: Array = state.get("active_shots", []) if state.get("active_shots") is Array else []

	var min_x: float = _f(bounds, "min_x", _f(bounds, "left", 0.0))
	var max_x: float = _f(bounds, "max_x", _f(bounds, "right", 3200.0))

	var me_normal_chain: Array = Tactic.resolve_normal_chain(me)
	var foe_normal_chain: Array = Tactic.resolve_normal_chain(foe)
	var sprint_stop_dist: float = Tactic.get_sprint_stop_dist(me, SPRINT_STOP_DIST)
	var melee_entry_dist: float = sprint_stop_dist + ACTUAL_SPRINT_PX_PER_TICK * 0.5

	var me_x: float = _f(me, "x", 1380.0)
	var me_y: float = _f(me, "y", 0.0)
	var me_vy: float = _f(me, "vy", 0.0)
	var me_hp: float = _f(me, "hp", 1000.0)
	var me_hp_max: float = maxf(1.0, _f(me, "hp_max", 1000.0))
	var me_hp_ratio: float = me_hp / me_hp_max
	var me_qi: float = _f(me, "qi", 0.0)
	var me_stamina: float = _f(me, "stamina", 100.0)
	var me_guard_meter: float = _f(me, "guard_meter", me_stamina)
	var me_stun: int = _i(me, "stun", 0)
	var me_locked: bool = _b(me, "locked", false)
	var me_action: String = _s(me, "action", "站立")
	var me_elapsed: int = _i(me, "elapsed", 0)
	var me_anim_step: int = _i(me, "animation_step", 0)
	var me_combo: int = _i(me, "combo", 0)
	var me_support: float = _f(me, "support", 0.0)
	var me_cooldown: int = _i(me, "cooldown", 0)
	var me_backstep_cd: int = _i(me, "backstep_cooldown", 0)
	var me_space_lock: int = _i(me, "space_lock", 0)
	var me_cum_hurt: float = _f(me, "cumulative_hurt", 0.0)
	var me_exhausted: bool = Tactic.is_exhausted(me)

	var foe_x: float = _f(foe, "x", 1820.0)
	var foe_y: float = _f(foe, "y", 0.0)
	var foe_hp: float = _f(foe, "hp", 1000.0)
	var foe_qi: float = _f(foe, "qi", 0.0)
	var foe_stamina: float = _f(foe, "stamina", 100.0)
	var foe_guard_meter: float = _f(foe, "guard_meter", foe_stamina)
	var foe_stun: int = _i(foe, "stun", 0)
	var foe_locked: bool = _b(foe, "locked", false)
	var foe_action: String = _s(foe, "action", "站立")
	var foe_elapsed: int = _i(foe, "elapsed", 0)
	var foe_combo: int = _i(foe, "combo", 0)
	var foe_weakened: int = _i(foe, "weakened", 0)
	var foe_flight_age: int = _i(foe, "flight_age", 0)
	var foe_exhausted: bool = Tactic.is_exhausted(foe)
	var foe_berserk: bool = Tactic.is_berserk_active(foe)

	# 敌方大招威胁感知（数据驱动自敌方 manifest ai.tags）
	var foe_holds_big_ult: bool = Tactic.has_grand_ult_100(foe) or Tactic.has_grand_ult_300(foe)
	var foe_has_grand_ult: bool = Tactic.has_grand_ult_threat(foe)

	if tick > _ult_whiff_punish_until or (not foe_locked and foe_stun == 0 and foe_action not in ["必杀", "上必杀", "超必杀"]):
		if tick > _ult_whiff_punish_until:
			_ult_whiff_foe_action = ""

	var prev_foe_act: String = _prev_foe_action
	_prev_foe_action = foe_action

	# 瞬步帧龄追踪（480px 瞬步 4 帧位移 + 14 帧无敌）
	if me_action == "瞬步":
		if _prev_action != "瞬步":
			_dash_start_tick = tick
			if _last_dash_tick < tick - 2:
				_dash_offensive = true
	else:
		_dash_start_tick = -100
	_prev_action = me_action

	var dash_age: int = maxi(me_elapsed, me_anim_step)
	if me_action == "瞬步" and dash_age == 0 and _dash_start_tick >= 0:
		dash_age = (tick - _dash_start_tick) + (1 if _last_dash_tick == _dash_start_tick - 1 else 0)

	_resolve_self_side(me, foe, me_x, foe_x, shots)

	var on_ground: bool = _b(me, "grounded", me_y >= 0.0)
	var is_air: bool = not on_ground
	var foe_air: bool = not _b(foe, "grounded", foe_y >= 0.0)
	var enemy_platform: Dictionary = foe.get("platform_support", {})
	if not enemy_platform.is_empty() and me_y > foe_y + 50.0 and not me_locked and me_stun == 0:
		var target := clampf(foe_x, float(enemy_platform.x_min) + 32.0, float(enemy_platform.x_max) - 32.0)
		if absf(target - me_x) > 38.0:
			hold["right" if target > me_x else "left"] = true
		if on_ground and me_x >= float(enemy_platform.x_min) + 12.0 and me_x <= float(enemy_platform.x_max) - 12.0:
			pressed["jump"] = true
		return _pack(hold, pressed, "platform_approach")

	var dx_to_foe: float = foe_x - me_x
	var dist: float = absf(dx_to_foe)
	var toward_key: String = "right" if dx_to_foe >= 0.0 else "left"
	var away_key: String = "left" if dx_to_foe >= 0.0 else "right"
	var me_face: int = _i(me, "face", 1 if dx_to_foe >= 0.0 else -1)
	var forward_key: String = "right" if me_face >= 0 else "left"

	# 墙角危险态判定（3200px 舞台墙角反弹区 x <= 120 / x >= 3080 外扩 140px）
	var me_cornered: bool = ((me_x - min_x) <= CORNER_DANGER_MARGIN) or ((max_x - me_x) <= CORNER_DANGER_MARGIN)
	var foe_near_wall: bool = ((foe_x - min_x) <= 220.0) or ((max_x - foe_x) <= 220.0)

	# 破防（含 Guard-Crush 42t 硬直）与受击浮空 / 墙角反弹确认判定
	var foe_guard_broken: bool = (
		foe_weakened > 0
		or foe_stun >= 38
		or foe_action == "破防"
		or (prev_foe_act == "防御" and foe_action in ["被打", "击飞", "破防"] and foe_stun >= 26)
		or (foe_action == "防御" and foe_guard_meter <= 14.0 and dist <= 175.0)
	)
	var foe_float_confirmed: bool = (
		foe_y < -8.0
		and (foe_stun > 0 or foe_flight_age > 0 or foe_action.begins_with("击飞"))
	)
	var foe_wall_bounced: bool = foe_near_wall and foe_float_confirmed

	var qi_starved: bool = me_qi < 100.0
	var qi_building: bool = me_qi < 300.0

	var critical_hp: bool = Tactic.is_critical_hp(me, foe)
	var glass_cannon_rush: bool = Tactic.is_glass_cannon_rush(me, foe)
	var tempo: Dictionary = Tactic.adjust_tempo(
		me, foe, float(AGGRO_RATE[diff]), float(DASH_STAMINA_FLOOR[diff]),
		int(REACT_INTERVAL[diff]), DASH_STAMINA_COST, qi_starved, qi_building
	)
	var aggro: float = float(tempo["aggro"])
	var stam_floor: float = float(tempo["stam_floor"])
	var react_step: int = int(tempo["react_step"])

	# 1. 自身力竭/寿尽硬直态
	if me_exhausted:
		_move_intent = 0
		return _pack(hold, pressed, "exhausted_lockout")

	# 2. 受击硬直管理：Stage 5C 墙角 100 气受击替身脱身（Hitstun Escape L）+ 危机脱身
	if me_stun > 0:
		_guard_until_tick = -1
		_move_intent = 0
		_normal_pulsed_seg = 0
		var corner_escape_ready: bool = me_cornered and me_qi >= 100.0 and me_space_lock <= 0
		var discount_ready: bool = me_cum_hurt >= 360.0
		var escape_cost: float = 100.0 if corner_escape_ready else (25.0 if discount_ready else (50.0 if is_air else 100.0))
		var escape_rate: float = float(BURST_ESCAPE_RATE[diff])
		if corner_escape_ready and diff >= 1:
			escape_rate = minf(0.97, escape_rate + (0.28 if foe_combo >= 2 else 0.18))
			if tick - _last_dash_tick >= 12 and roll < escape_rate:
				_dash_offensive = false
				_last_dash_tick = tick
				hold[toward_key] = true
				pressed["dash"] = true
				return _pack(hold, pressed, "corner_100qi_hitstun_escape_l")

		var lethal_danger: bool = (
			critical_hp
			or foe_berserk
			or discount_ready
			or (me_hp_ratio <= 0.30 and (foe_combo >= 3 or is_air))
		)
		var protect_300_bank: bool = (me_qi >= 235.0 and me_hp_ratio > 0.28 and not discount_ready and not critical_hp and not me_cornered)
		if critical_hp and diff >= 1:
			escape_rate = minf(0.95, escape_rate + 0.30)
		if me_space_lock <= 0 and me_qi >= escape_cost and lethal_danger and (not protect_300_bank) and roll < escape_rate:
			if tick - _last_dash_tick >= 12:
				_dash_offensive = false
				_last_dash_tick = tick
				pressed["dash"] = true
				return _pack(hold, pressed, "crisis_burst_escape" if critical_hp else "stun_escape_dash_l")
		return _pack(hold, pressed, "in_stun_wait")

	# 3. 援助协同（不耗气）
	if me_support >= 100.0 and me_cooldown <= 0 and dist <= 420.0 and tick - _last_assist_tick >= 60:
		var assist_gate: float = 0.20 + float(diff) * 0.14
		if foe_berserk or critical_hp or qi_starved:
			assist_gate = minf(0.95, assist_gate + 0.16)
		if sub_b < assist_gate:
			pressed["assist"] = true
			_last_assist_tick = tick

	# 4. 定拍普攻连段（支持任意自定义长度 normal_chain）
	if me_action not in me_normal_chain:
		_normal_pulsed_seg = 0

	var normal_seg: int = me_normal_chain.find(me_action) + 1
	if normal_seg > 0:
		var chain_res: Dictionary = _handle_normal_chain(
			hold, pressed, tick, diff, roll, sub_a, sub_c,
			me, me_normal_chain.size(), normal_seg,
			on_ground, dist, toward_key, forward_key,
			me_qi, me_elapsed, me_combo, me_backstep_cd, me_space_lock,
			foe_hp, foe_stun, foe_action, foe_guard_broken, foe_float_confirmed, foe_wall_bounced,
			foe_berserk, critical_hp
		)
		if not chain_res.is_empty():
			return chain_res

	# 砍技2（WJ）挑空后：优先确认破防/浮空/撞墙反弹接 SI/WI/I，否则前跳追击接「跳砍 -> 跳招」
	if me_action == "砍技2" and me_elapsed >= 7:
		if (foe_guard_broken or foe_float_confirmed or foe_wall_bounced) and on_ground and tick - _last_super_tick >= 70:
			if me_qi >= 300.0 and diff >= 2:
				_last_super_tick = tick
				_last_press_tick = tick
				hold["down"] = true
				pressed["super"] = true
				return _pack(hold, pressed, "wj_float_confirm_si")
		if (me_combo >= 1 or foe_y < -4.0 or foe_stun > 0) and diff >= 1 and tick - _last_jump_tick >= 5:
			_air_chase_until = tick + 34
			hold[toward_key] = true
			pressed["jump"] = true
			_last_jump_tick = tick
			return _pack(hold, pressed, "launcher_jump_follow")

	if on_ground and not me_locked and tick <= _air_chase_until and (foe_float_confirmed or (foe_y < -6.0 and foe_stun > 0)):
		if dist <= 195.0 and tick - _last_jump_tick >= 6:
			_air_chase_until = -1
			hold[toward_key] = true
			pressed["jump"] = true
			_last_jump_tick = tick
			return _pack(hold, pressed, "launcher_post_recovery_jump")

	# 480px 瞬步 / 500px S+L 鬼步第 4 帧全取消
	if me_action == "瞬步" and dash_age >= DASH_CANCEL_TICK and _dash_offensive and not foe_berserk:
		if tick - _last_press_tick >= 3:
			if is_air:
				hold[toward_key] = true
				if dist <= 175.0:
					pressed["attack"] = true
					_last_press_tick = tick
					return _pack(hold, pressed, "dash_480_cancel_kj")
			else:
				if dist <= 145.0:
					if sub_c < 0.22 and diff >= 2:
						hold["down"] = true
						hold[forward_key] = true
						pressed["attack"] = true
						_last_press_tick = tick
						return _pack(hold, pressed, "dash_480_cancel_sfj")
					if sub_c >= 0.22 and sub_c < 0.38 and diff >= 2:
						hold["up"] = true
						pressed["attack"] = true
						_air_chase_until = tick + 36
						_last_press_tick = tick
						return _pack(hold, pressed, "dash_480_cancel_wj")
					if dist < BAND_CLOSE_MAX:
						hold[toward_key] = true
						pressed["attack"] = true
						_last_press_tick = tick
						return _pack(hold, pressed, "dash_480_cancel_j1")
				if dist <= 185.0:
					hold["down"] = true
					hold[forward_key] = true
					pressed["attack"] = true
					_last_press_tick = tick
					return _pack(hold, pressed, "dash_480_cancel_sweep_sfj")
				elif dist <= 290.0 and me_qi >= 55.0 and diff >= 2 and sub_a < 0.34:
					hold[toward_key] = true
					pressed["skill"] = true
					_last_skill_tick = tick
					_last_press_tick = tick
					return _pack(hold, pressed, "dash_480_cancel_u")

	if is_air:
		return _handle_airborne_state(
			hold, pressed, tick, diff, sub_a,
			me, critical_hp, foe_berserk,
			me_locked, me_action, me_elapsed, me_qi, me_stamina, stam_floor, me_y, me_vy,
			foe_y, foe_stun, foe_locked, foe_guard_broken, foe_float_confirmed,
			dist, toward_key, away_key
		)

	# 特殊技硬直内的连携取消窗口
	if me_locked:
		return _handle_locked_special_cancels(
			hold, pressed, tick, diff, sub_a, sub_c,
			me, on_ground,
			dist, toward_key, forward_key,
			me_action, me_elapsed, me_qi, me_combo,
			foe_hp, foe_y, foe_stun, foe_guard_broken, foe_float_confirmed, foe_wall_bounced, foe_berserk
		)

	# 5. 敌方力竭/寿尽硬直：立刻终结
	if foe_exhausted and diff >= 1:
		return _handle_finish_exhausted_foe(
			hold, pressed, tick, dist, melee_entry_dist, toward_key, me_qi, me_stamina
		)

	# 6. 确认敌方破防（Guard-Crush）/ 浮空 / 墙角反弹（Wall-Bounce）窗口：精准兑现 SI / WI / I
	if (foe_guard_broken or foe_float_confirmed or foe_wall_bounced) and on_ground and diff >= 1 and tick - _last_super_tick >= 70:
		var cashout_res: Dictionary = _try_confirmed_super_cashout(
			hold, pressed, tick, diff, me,
			dist, me_qi, foe_hp, foe_guard_broken, foe_float_confirmed, foe_wall_bounced
		)
		if not cashout_res.is_empty():
			return cashout_res

	# 7. Stage 5C 飞行道具威胁扫描与主动规避
	var shot_threat: Dictionary = _scan_projectile_threat(me_x, me_y, shots)
	if _b(shot_threat, "active", false):
		var evade_res: Dictionary = _handle_projectile_evasion(
			hold, pressed, tick, diff, roll, sub_a,
			me, critical_hp, foe_berserk, qi_building,
			on_ground, dist, toward_key, away_key,
			min_x, max_x, me_x, me_qi, me_stamina, stam_floor,
			foe_action, shot_threat
		)
		if not evade_res.is_empty():
			return evade_res

	# 8. 面对敌方狂暴计时态：双向 24.0 疾奔 + 480px L 瞬步拉扯拖时间
	if foe_berserk and (diff >= 1 or roll < 0.70):
		return _handle_kite_berserk(
			hold, pressed, tick, diff, roll, sub_a,
			me, on_ground,
			dist, toward_key, away_key, min_x, max_x, me_x,
			me_qi, me_stamina, stam_floor, me_backstep_cd, me_space_lock,
			foe_locked, foe_action, foe_stun
		)

	# 9. 敌方正在起手远程 U（招1）：用 480px L / S+L 鬼步直接闪到身后反打，或前跳越弹
	if on_ground and foe_action == "招1" and foe_locked and dist >= 115.0 and dist <= 470.0:
		var u_punish_gate: float = maxf(float(PUNISH_RATE[diff]), float(EVADE_SHOT_RATE[diff]) * 0.90)
		if diff >= 1 and roll < u_punish_gate:
			if me_stamina >= stam_floor and dist <= 455.0 and tick - _last_ghost_step_tick >= 24 and sub_a < 0.56:
				_dash_offensive = true
				_last_dash_tick = tick
				_last_ghost_step_tick = tick
				_last_press_tick = tick
				hold["down"] = true
				pressed["dash"] = true
				return _pack(hold, pressed, "ghost_step_sl_punish_u_windup")
			if me_stamina >= stam_floor and tick - _last_dash_tick >= 16 and sub_a < 0.85:
				_dash_offensive = true
				_last_dash_tick = tick
				_last_press_tick = tick
				hold[toward_key] = true
				pressed["dash"] = true
				return _pack(hold, pressed, "shunbu_480_punish_u_windup")
			if dist <= 345.0 and tick - _last_jump_tick >= 16:
				_last_jump_tick = tick
				_last_press_tick = tick
				_move_intent = 1
				hold[toward_key] = true
				pressed["jump"] = true
				return _pack(hold, pressed, "momentum_jump_punish_u")

	# 10. 持续防御窗口维持 + Stage 5C Guard-Dash
	if tick < _guard_until_tick:
		if me_guard_meter <= 28.0 and me_stamina >= DASH_STAMINA_COST and tick - _last_dash_tick >= 14 and diff >= 1:
			_guard_until_tick = -1
			_dash_offensive = false
			_last_dash_tick = tick
			_last_press_tick = tick
			if me_cornered:
				hold["down"] = true
				pressed["dash"] = true
				return _pack(hold, pressed, "guard_dash_sl_escape_crush")
			hold[away_key] = true
			pressed["dash"] = true
			return _pack(hold, pressed, "guard_dash_l_prevent_crush")
		if foe_action == "摔1" and dist <= 108.0 and diff >= 2:
			_guard_until_tick = -1
			hold[away_key] = true
			pressed["jump"] = true
			_last_jump_tick = tick
			return _pack(hold, pressed, "jump_escape_throw")
		if me_stamina >= 24.0:
			hold["down"] = true
			return _pack(hold, pressed, "sustain_guard_build_qi")
		_guard_until_tick = -1

	# 11. 敌方近中距出招起手反制
	if foe_locked and foe_stun == 0 and _is_enemy_startup_threat(foe_action, foe_elapsed, dist, critical_hp, foe_normal_chain):
		var counter_res: Dictionary = _handle_enemy_attack_threat(
			hold, pressed, tick, diff, roll, sub_a, sub_b,
			me, critical_hp, qi_building,
			on_ground, dist, toward_key, away_key, min_x, max_x, me_x, me_cornered,
			me_qi, me_stamina, stam_floor, me_backstep_cd, me_space_lock,
			foe_action, foe_elapsed, foe_normal_chain
		)
		if not counter_res.is_empty():
			return counter_res

	# 12. 对空拦截
	if on_ground and foe_air and foe_y < -12.0 and dist <= BAND_MID_MAX:
		if diff >= 3 or tick >= _next_react_tick:
			var aa_res: Dictionary = _handle_anti_air(
				hold, pressed, tick, diff, roll,
				me, critical_hp, away_key,
				dist, me_qi, me_stamina, stam_floor, foe_hp, foe_float_confirmed
			)
			if not aa_res.is_empty():
				_next_react_tick = tick + maxi(2, react_step / 2)
				return aa_res

	# 12.5 最高优先级：敌方空大惩罚
	if _is_enemy_ult_whiff_window(tick, foe_locked, foe_stun, foe_action, foe_elapsed, dist):
		var ult_punish_gate: float = minf(0.99, float(PUNISH_RATE[diff]) + 0.20)
		if diff >= 1 and roll < ult_punish_gate:
			var ult_punish_res: Dictionary = _handle_whiffed_ult_punish(
				hold, pressed, tick, diff, sub_c,
				on_ground, dist, melee_entry_dist, toward_key, forward_key,
				me_qi, me_stamina, stam_floor, foe_hp, foe_action,
				foe_guard_broken, foe_float_confirmed
			)
			if not ult_punish_res.is_empty():
				_next_react_tick = tick + maxi(1, react_step / 2)
				return ult_punish_res

	# 13. 敌方收招硬直与受击确认惩罚
	if _is_enemy_punish_window(foe_locked, foe_stun, foe_action, foe_elapsed, foe_normal_chain):
		var punish_gate: float = float(PUNISH_RATE[diff])
		if glass_cannon_rush or qi_starved:
			punish_gate = minf(0.99, punish_gate + 0.14)
		if roll < punish_gate:
			var punish_res: Dictionary = _handle_whiff_punish(
				hold, pressed, tick, diff, sub_a, sub_c,
				on_ground, dist, melee_entry_dist, toward_key, forward_key,
				me_qi, me_stamina, stam_floor, foe_hp, foe_action,
				foe_guard_broken, foe_float_confirmed
			)
			if not punish_res.is_empty():
				_next_react_tick = tick + react_step
				return punish_res

	# 14. 防御压制后预定近身拆投择
	if tick <= _want_throw_until and dist <= 102.0 and absf(foe_y - me_y) < 60.0 and tick - _last_throw_tick >= 75:
		_want_throw_until = -1
		_last_throw_tick = tick
		_last_press_tick = tick
		pressed["dash"] = true
		pressed["attack"] = true
		return _pack(hold, pressed, "pressure_guard_throw")

	# 15. 双向 24.0 疾奔立回摆动节拍门控
	if tick < _next_react_tick or tick < _osc_until_tick:
		if tick <= _bait_active_until and foe_has_grand_ult and not critical_hp:
			if _osc_dir > 0 and dist > ULT_BAIT_EDGE_DIST:
				hold[toward_key] = true
				return _pack(hold, pressed, "sprint_24_bait_probe_in")
			elif _osc_dir < 0 and dist < ULT_BAIT_MAX_DIST and _has_back_room(me_x, away_key, min_x, max_x, 180.0):
				hold[away_key] = true
				return _pack(hold, pressed, "sprint_24_bait_pull_out")
		if _osc_dir > 0 and dist > sprint_stop_dist and not critical_hp:
			hold[toward_key] = true
			return _pack(hold, pressed, "sprint_24_smooth_advance")
		elif _osc_dir < 0 and dist < RETREAT_STOP_DIST and _has_back_room(me_x, away_key, min_x, max_x, 160.0):
			hold[away_key] = true
			return _pack(hold, pressed, "sprint_24_tactical_retreat")
		if tick < _next_react_tick:
			if (_move_intent >= 0 and qi_starved and dist > sprint_stop_dist and not critical_hp) or (_move_intent > 0 and dist > 96.0 and not critical_hp):
				hold[toward_key] = true
				return _pack(hold, pressed, "footsie_sprint_24_in")
			elif _move_intent < 0 and _has_back_room(me_x, away_key, min_x, max_x, 160.0):
				hold[away_key] = true
				return _pack(hold, pressed, "footsie_sprint_24_back")
			return _pack(hold, pressed, "neutral_observe")

	_next_react_tick = tick + react_step

	# 16. 三段距离带立回决策
	if dist < BAND_CLOSE_MAX:
		return _decide_close_band(
			hold, pressed, tick, diff, roll, sub_a, sub_c, aggro,
			me, critical_hp, qi_starved, me_cornered,
			dist, melee_entry_dist, toward_key, away_key, forward_key,
			min_x, max_x, me_x, me_y, foe_y,
			me_qi, me_stamina, stam_floor, me_backstep_cd, me_space_lock,
			foe_action, foe_stun, foe_guard_broken, foe_float_confirmed
		)
	elif dist <= BAND_MID_MAX:
		return _decide_mid_band(
			hold, pressed, tick, diff, roll, sub_a, sub_c, aggro,
			me, glass_cannon_rush, critical_hp,
			qi_starved, me_cornered, dist, toward_key, away_key, forward_key,
			min_x, max_x, me_x, me_qi, me_stamina, stam_floor,
			me_backstep_cd, me_space_lock, foe_qi, foe_holds_big_ult
		)
	else:
		return _decide_far_band(
			hold, pressed, tick, diff, roll, sub_a, aggro,
			me, glass_cannon_rush, critical_hp,
			qi_starved, dist, toward_key, away_key, min_x, max_x, me_x,
			me_qi, me_stamina, stam_floor, foe_qi, foe_holds_big_ult
		)


func _handle_normal_chain(
	hold: Dictionary,
	pressed: Dictionary,
	tick: int,
	diff: int,
	roll: float,
	sub: float,
	sub_route: float,
	me: Dictionary,
	chain_len: int,
	seg: int,
	on_ground: bool,
	dist: float,
	toward_key: String,
	forward_key: String,
	me_qi: float,
	me_elapsed: int,
	me_combo: int,
	me_backstep_cd: int,
	me_space_lock: int,
	foe_hp: float,
	foe_stun: int,
	foe_action: String,
	foe_guard_broken: bool,
	foe_float_confirmed: bool,
	foe_wall_bounced: bool,
	foe_berserk: bool,
	critical_hp: bool
) -> Dictionary:
	# Stage 5C 定拍普攻（适配任意长度 normal_chain）
	var cancel_ready: bool = me_elapsed >= 6
	if not cancel_ready:
		return _pack(hold, pressed, "normal_startup_j" + str(seg))

	var confirmed: bool = (me_combo >= 1) or (foe_stun > 0)
	var blocked: bool = (foe_action == "防御") and (dist <= 168.0)
	var can_sj: bool = (me_backstep_cd <= 0) and (me_space_lock <= 0) and (me_qi >= 35.0)
	var retreat_sj_tag: bool = Tactic.has_tag(me, "whiff_retreat_sj")

	if foe_berserk and foe_stun == 0:
		if retreat_sj_tag and can_sj and tick - _last_press_tick >= 5:
			hold["down"] = true
			pressed["attack"] = true
			_last_press_tick = tick
			return _pack(hold, pressed, "abort_chain_vs_berserk_sj")
		return _pack(hold, pressed, "abort_chain_vs_berserk")

	var whiff_tick_limit: int = 14
	var whiffed: bool = (not confirmed) and (not blocked) and (dist > 162.0 or me_elapsed >= whiff_tick_limit)
	if whiffed:
		if retreat_sj_tag and (diff >= 2 or critical_hp) and can_sj and dist < 185.0 and tick - _last_press_tick >= 5:
			hold["down"] = true
			pressed["attack"] = true
			_last_press_tick = tick
			return _pack(hold, pressed, "whiff_retreat_sj")
		return _pack(hold, pressed, "normal_whiff_stop")

	# 被防压制连段
	if blocked and not confirmed:
		if critical_hp and can_sj and tick - _last_press_tick >= 5:
			hold["down"] = true
			pressed["attack"] = true
			_last_press_tick = tick
			return _pack(hold, pressed, "lowhp_block_retreat_sj")

		if foe_guard_broken and on_ground and seg <= chain_len and tick - _last_super_tick >= 70:
			if me_qi >= 300.0 and diff >= 2:
				_last_super_tick = tick
				_last_press_tick = tick
				hold["down"] = true
				pressed["super"] = true
				return _pack(hold, pressed, "block_crush_confirm_si")
			if me_qi >= 100.0 and diff >= 2:
				_last_super_tick = tick
				_last_press_tick = tick
				hold["up"] = true
				pressed["super"] = true
				return _pack(hold, pressed, "block_crush_confirm_wi")

		if seg < chain_len and tick - _last_press_tick >= 5:
			if seg >= 2 and can_sj and diff >= 2 and sub_route < 0.30:
				_special_route_cursor = (_special_route_cursor + 1) % 5
				_last_press_tick = tick
				hold["down"] = true
				pressed["attack"] = true
				return _pack(hold, pressed, "block_chain_crossup_sj")
			if seg >= 2 and diff >= 1 and sub_route < 0.62:
				_special_route_cursor = (_special_route_cursor + 1) % 5
				_last_press_tick = tick
				hold["down"] = true
				hold[forward_key] = true
				pressed["attack"] = true
				return _pack(hold, pressed, "block_chain_low_sfj")
			if seg >= mini(3, maxi(2, chain_len - 1)) and me_qi >= 45.0 and diff >= 2 and tick - _last_skill_tick >= 30:
				_special_route_cursor = (_special_route_cursor + 1) % 5
				_last_skill_tick = tick
				_last_press_tick = tick
				hold["up"] = true
				pressed["skill"] = true
				return _pack(hold, pressed, "block_chain_pressure_wu")
			if seg <= 2 and dist <= 155.0:
				var block_pulse_ok: bool = (_normal_pulsed_seg != seg) or (tick - _normal_pulsed_tick >= 6)
				if block_pulse_ok:
					pressed["attack"] = true
					_normal_pulsed_seg = seg
					_normal_pulsed_tick = tick
					_last_press_tick = tick
					return _pack(hold, pressed, "block_string_build_qi_j" + str(seg + 1))
			if dist <= 106.0 and not critical_hp:
				_want_throw_until = tick + 20
			return _pack(hold, pressed, "normal_block_mixup_end")
		return _pack(hold, pressed, "normal_block_stop")

	# 命中确认后的 100/300 气大招兑现检查
	var si_seg_gate: int = maxi(2, chain_len - 2)
	var i_seg_gate: int = maxi(2, chain_len - 1)
	if confirmed and on_ground and tick - _last_super_tick >= 70:
		if me_qi >= 300.0 and diff >= 2 and (seg >= si_seg_gate or foe_guard_broken or foe_float_confirmed or foe_wall_bounced):
			_last_super_tick = tick
			_last_press_tick = tick
			hold["down"] = true
			pressed["super"] = true
			return _pack(hold, pressed, "combo_confirm_si")
		if me_qi >= 100.0 and diff >= 2 and (seg >= i_seg_gate or foe_guard_broken or foe_float_confirmed or foe_wall_bounced):
			if me_qi < 220.0 or foe_hp <= 260.0 or foe_guard_broken or foe_wall_bounced:
				_last_super_tick = tick
				_last_press_tick = tick
				if foe_float_confirmed or foe_wall_bounced or sub < 0.50:
					hold["up"] = true
					pressed["super"] = true
					return _pack(hold, pressed, "combo_confirm_wi")
				pressed["super"] = true
				return _pack(hold, pressed, "combo_confirm_i")

	# 连段中途特殊技确认穿插
	var route_slot: int = (_special_route_cursor + int(floor(sub_route * 5.0))) % 5
	var weave_start: int = mini(3, maxi(2, chain_len - 1))
	if confirmed and diff >= 1 and seg >= weave_start and seg < chain_len and tick - _last_press_tick >= 5:
		var weave_gate: float = 0.24 if seg == weave_start else (0.34 if seg == weave_start + 1 else 0.48)
		if roll < weave_gate:
			if route_slot == 0 and dist <= 148.0:
				_special_route_cursor = (_special_route_cursor + 1) % 5
				_air_chase_until = tick + 36
				_last_press_tick = tick
				hold["up"] = true
				pressed["attack"] = true
				return _pack(hold, pressed, "combo_weave_launcher_wj")
			if route_slot == 1 and dist <= 165.0:
				_special_route_cursor = (_special_route_cursor + 1) % 5
				_last_press_tick = tick
				hold["down"] = true
				hold[forward_key] = true
				pressed["attack"] = true
				return _pack(hold, pressed, "combo_weave_low_sfj")
			if route_slot == 2 and me_qi >= 35.0 and dist <= 172.0 and tick - _last_skill_tick >= 24:
				_special_route_cursor = (_special_route_cursor + 1) % 5
				_last_skill_tick = tick
				_last_press_tick = tick
				hold["up"] = true
				pressed["skill"] = true
				return _pack(hold, pressed, "combo_weave_skill_wu")
			if route_slot == 3 and me_qi >= 30.0 and dist <= 158.0 and tick - _last_skill_tick >= 28:
				_special_route_cursor = (_special_route_cursor + 1) % 5
				_last_skill_tick = tick
				_last_press_tick = tick
				hold["down"] = true
				pressed["skill"] = true
				return _pack(hold, pressed, "combo_weave_skill_su")
			if route_slot == 4 and can_sj:
				_special_route_cursor = (_special_route_cursor + 1) % 5
				_last_press_tick = tick
				hold["down"] = true
				pressed["attack"] = true
				return _pack(hold, pressed, "combo_weave_backstep_sj")

	var max_seg: int = mini(chain_len, int(COMBO_MAX_SEG[diff]))
	if confirmed and diff >= 3:
		max_seg = chain_len

	# 末段或难度上限段收尾确认
	if seg >= chain_len or seg >= max_seg:
		if confirmed and tick - _last_press_tick >= 4:
			if me_qi >= 300.0 and on_ground and diff >= 2 and tick - _last_super_tick >= 70:
				_last_super_tick = tick
				_last_press_tick = tick
				hold["down"] = true
				pressed["super"] = true
				return _pack(hold, pressed, "combo_finisher_si")
			if me_qi >= 100.0 and on_ground and diff >= 2 and (me_qi < 220.0 or foe_hp <= 280.0) and tick - _last_super_tick >= 70:
				_last_super_tick = tick
				_last_press_tick = tick
				pressed["super"] = true
				return _pack(hold, pressed, "combo_finisher_i")
			if me_qi >= 35.0 and diff >= 1 and tick - _last_skill_tick >= 24:
				_last_skill_tick = tick
				_last_press_tick = tick
				hold["up"] = true
				pressed["skill"] = true
				return _pack(hold, pressed, "combo_finisher_cancel_wu")
			if me_qi >= 30.0 and diff >= 2 and tick - _last_skill_tick >= 28:
				_last_skill_tick = tick
				_last_press_tick = tick
				hold["down"] = true
				pressed["skill"] = true
				return _pack(hold, pressed, "combo_finisher_cancel_su")
			if me_qi >= 20.0 and me_qi < 260.0 and diff >= 2 and tick - _last_skill_tick >= 24:
				_last_skill_tick = tick
				_last_press_tick = tick
				pressed["skill"] = true
				return _pack(hold, pressed, "combo_finisher_cancel_u")
		return _pack(hold, pressed, "normal_chain_end")

	# 稳定节奏推进下一拍
	var can_pulse: bool = (_normal_pulsed_seg != seg) or (tick - _normal_pulsed_tick >= 7)
	if can_pulse and dist <= 178.0:
		if dist > 122.0 and Tactic.should_hold_forward_in_chain(me):
			hold[toward_key] = true
		pressed["attack"] = true
		_normal_pulsed_seg = seg
		_normal_pulsed_tick = tick
		_last_press_tick = tick
		return _pack(hold, pressed, "fixed_beat_chain_j" + str(seg + 1))

	return _pack(hold, pressed, "normal_chain_hold_j" + str(seg))


func _handle_locked_special_cancels(
	hold: Dictionary,
	pressed: Dictionary,
	tick: int,
	diff: int,
	sub: float,
	sub_c: float,
	me: Dictionary,
	on_ground: bool,
	dist: float,
	toward_key: String,
	forward_key: String,
	me_action: String,
	me_elapsed: int,
	me_qi: float,
	me_combo: int,
	foe_hp: float,
	foe_y: float,
	foe_stun: int,
	foe_guard_broken: bool,
	foe_float_confirmed: bool,
	foe_wall_bounced: bool,
	foe_berserk: bool
) -> Dictionary:
	if foe_berserk and foe_stun == 0:
		return _pack(hold, pressed, "locked_wait")

	if me_action == "砍技1" and me_elapsed >= 9 and tick - _last_press_tick >= 4:
		if (me_combo >= 1 or foe_stun > 0) and diff >= 1:
			if me_qi >= 35.0 and dist <= 178.0 and tick - _last_skill_tick >= 20:
				_last_skill_tick = tick
				_last_press_tick = tick
				hold["up"] = true
				pressed["skill"] = true
				return _pack(hold, pressed, "sfj_cancel_into_wu")
			if me_qi >= 20.0 and me_qi < 250.0 and dist <= 210.0 and sub < 0.45 and tick - _last_skill_tick >= 28:
				_last_skill_tick = tick
				_last_press_tick = tick
				pressed["skill"] = true
				return _pack(hold, pressed, "sfj_cancel_into_u")

	var sj_cancel_frame: int = Tactic.get_sj_cancel_frame(me)
	if me_action == "背身" and me_elapsed >= sj_cancel_frame and dist <= 156.0 and tick - _last_press_tick >= 4:
		if diff >= 2 and sub_c < 0.36:
			_air_chase_until = tick + 36
			_last_press_tick = tick
			hold["up"] = true
			pressed["attack"] = true
			return _pack(hold, pressed, "sj_followup_launcher_wj")
		_last_press_tick = tick
		pressed["attack"] = true
		return _pack(hold, pressed, "sj_followup_chain_j1")

	if me_action == "招3" and me_elapsed >= 10 and on_ground and tick - _last_super_tick >= 70:
		if me_qi >= 300.0 and (me_combo >= 1 or foe_float_confirmed or foe_guard_broken or foe_wall_bounced) and diff >= 2:
			_last_super_tick = tick
			_last_press_tick = tick
			hold["down"] = true
			pressed["super"] = true
			return _pack(hold, pressed, "wu_confirm_finisher_si")
		if me_qi >= 100.0 and (foe_float_confirmed or foe_guard_broken or foe_wall_bounced) and diff >= 2 and (me_qi < 220.0 or foe_hp <= 260.0 or foe_guard_broken):
			_last_super_tick = tick
			_last_press_tick = tick
			hold["up"] = true
			pressed["super"] = true
			return _pack(hold, pressed, "wu_float_confirm_wi")
		if (foe_y < -8.0 and foe_stun > 0) and me_elapsed >= 22 and diff >= 2 and tick - _last_jump_tick >= 8:
			_air_chase_until = tick + 24
			hold[toward_key] = true
			pressed["jump"] = true
			_last_jump_tick = tick
			return _pack(hold, pressed, "wu_launch_jump_chase")

	if me_action == "招2" and me_elapsed >= 18 and dist < 148.0 and tick - _last_press_tick >= 4:
		if sub < 0.35 and diff >= 2:
			_last_press_tick = tick
			hold["down"] = true
			hold[forward_key] = true
			pressed["attack"] = true
			return _pack(hold, pressed, "parry_followup_sfj")
		_last_press_tick = tick
		pressed["attack"] = true
		return _pack(hold, pressed, "parry_followup_j1")

	return _pack(hold, pressed, "locked_wait")


func _handle_airborne_state(
	hold: Dictionary,
	pressed: Dictionary,
	tick: int,
	diff: int,
	sub: float,
	me: Dictionary,
	critical_hp: bool,
	foe_berserk: bool,
	me_locked: bool,
	me_action: String,
	me_elapsed: int,
	me_qi: float,
	me_stamina: float,
	stam_floor: float,
	me_y: float,
	me_vy: float,
	foe_y: float,
	foe_stun: int,
	foe_locked: bool,
	foe_guard_broken: bool,
	foe_float_confirmed: bool,
	dist: float,
	toward_key: String,
	away_key: String
) -> Dictionary:
	if foe_berserk and foe_stun == 0:
		if dist < 240.0 and me_stamina >= stam_floor and tick - _last_dash_tick >= 20:
			_dash_offensive = false
			_last_dash_tick = tick
			hold[away_key] = true
			pressed["dash"] = true
			return _pack(hold, pressed, "air_dash_440_kite_berserk")
		hold[away_key if dist < 260.0 else toward_key] = true
		return _pack(hold, pressed, "air_kite_berserk")

	if dist > 56.0:
		hold[toward_key] = true

	if me_locked:
		if me_action == "跳砍" and me_elapsed >= 5 and diff >= 1 and me_qi >= 15.0 and dist <= 168.0:
			if tick - _last_press_tick >= 3:
				pressed["skill"] = true
				_last_skill_tick = tick
				_last_press_tick = tick
				return _pack(hold, pressed, "air_combo_kj_to_ku")
		return _pack(hold, pressed, "air_locked")

	if dist > 185.0 and dist <= AIR_SHUNBU_DIST and (foe_stun > 0 or foe_float_confirmed) and me_stamina >= stam_floor and tick - _last_dash_tick >= 18 and diff >= 2:
		_dash_offensive = true
		_last_dash_tick = tick
		_last_press_tick = tick
		hold[toward_key] = true
		pressed["dash"] = true
		return _pack(hold, pressed, "air_dash_440_chase")

	if me_y > -26.0 and me_vy > 2.0 and foe_y >= 0.0 and (foe_locked or foe_stun > 0) and dist <= 112.0 and diff >= 3 and sub < 0.36:
		return _pack(hold, pressed, "air_zero_land_setup")

	if dist <= 168.0 and absf(foe_y - me_y) <= 145.0 and tick - _last_press_tick >= 4:
		if Tactic.has_tag(me, "heal_air_skill") and critical_hp and me_qi >= 15.0 and diff >= 1:
			pressed["skill"] = true
			_last_skill_tick = tick
			_last_press_tick = tick
			return _pack(hold, pressed, "air_heal_ku")

		if dist <= 150.0:
			pressed["attack"] = true
			_last_press_tick = tick
			return _pack(hold, pressed, "air_combo_starter_kj")

		if me_qi >= 35.0 and me_qi < 265.0 and diff >= 2:
			pressed["skill"] = true
			_last_skill_tick = tick
			_last_press_tick = tick
			return _pack(hold, pressed, "air_far_poke_ku")

	return _pack(hold, pressed, "air_approach")


func _try_confirmed_super_cashout(
	hold: Dictionary,
	pressed: Dictionary,
	tick: int,
	diff: int,
	me: Dictionary,
	dist: float,
	me_qi: float,
	foe_hp: float,
	foe_guard_broken: bool,
	foe_float_confirmed: bool,
	foe_wall_bounced: bool
) -> Dictionary:
	if tick - _last_press_tick < 4:
		return {}

	if me_qi >= 300.0 and dist <= 265.0:
		_last_super_tick = tick
		_last_press_tick = tick
		_move_intent = 0
		hold["down"] = true
		pressed["super"] = true
		return _pack(hold, pressed, "confirmed_wall_or_crush_si" if (foe_wall_bounced or foe_guard_broken) else "confirmed_300qi_si")

	var allow_wi_spend: bool = foe_guard_broken or foe_wall_bounced or me_qi < 220.0 or foe_hp <= 260.0
	if me_qi >= 100.0 and allow_wi_spend:
		var wi_range: float = Tactic.get_wi_range(me)
		if dist <= wi_range and diff >= 1:
			_last_super_tick = tick
			_last_press_tick = tick
			_move_intent = 0
			if foe_float_confirmed or foe_wall_bounced:
				hold["up"] = true
				pressed["super"] = true
				return _pack(hold, pressed, "confirmed_break_float_wi")
			pressed["super"] = true
			return _pack(hold, pressed, "confirmed_guard_crush_i")

	return {}


func _handle_kite_berserk(
	hold: Dictionary,
	pressed: Dictionary,
	tick: int,
	diff: int,
	roll: float,
	sub: float,
	me: Dictionary,
	on_ground: bool,
	dist: float,
	toward_key: String,
	away_key: String,
	min_x: float,
	max_x: float,
	me_x: float,
	me_qi: float,
	me_stamina: float,
	stam_floor: float,
	me_backstep_cd: int,
	me_space_lock: int,
	foe_locked: bool,
	foe_action: String,
	foe_stun: int
) -> Dictionary:
	var has_back: bool = _has_back_room(me_x, away_key, min_x, max_x, 220.0)
	var safe_stam: float = maxf(DASH_STAMINA_COST, stam_floor - 4.0)

	if foe_locked and foe_stun == 0 and dist <= 280.0:
		if has_back and me_stamina >= safe_stam and tick - _last_dash_tick >= 14:
			_dash_offensive = false
			_last_dash_tick = tick
			_last_press_tick = tick
			_move_intent = -1
			hold[away_key] = true
			pressed["dash"] = true
			return _pack(hold, pressed, "kite_berserk_shunbu_480_back")
		if not has_back and me_stamina >= safe_stam and tick - _last_ghost_step_tick >= 18:
			_dash_offensive = false
			_last_dash_tick = tick
			_last_ghost_step_tick = tick
			_last_press_tick = tick
			_move_intent = 1
			hold["down"] = true
			pressed["dash"] = true
			return _pack(hold, pressed, "kite_berserk_corner_ghost_step_sl")
		if on_ground and Tactic.can_river_style_parry(me) and dist <= 160.0 and sub < float(PARRY_RATE[diff]) and tick - _last_parry_tick >= 44:
			_last_parry_tick = tick
			_last_press_tick = tick
			hold["down"] = true
			pressed["skill"] = true
			return _pack(hold, pressed, "kite_berserk_parry")
		if on_ground and me_stamina >= 24.0 and foe_action != "摔1":
			_guard_until_tick = tick + 8
			hold["down"] = true
			return _pack(hold, pressed, "kite_berserk_guard")

	if dist < 380.0:
		if has_back:
			if dist < 245.0 and me_stamina >= stam_floor and tick - _last_dash_tick >= 18:
				_dash_offensive = false
				_last_dash_tick = tick
				_last_press_tick = tick
				_move_intent = -1
				hold[away_key] = true
				pressed["dash"] = true
				return _pack(hold, pressed, "kite_berserk_shunbu_480_back")
			_move_intent = -1
			hold[away_key] = true
			return _pack(hold, pressed, "kite_berserk_sprint_24_away")
		else:
			if me_stamina >= safe_stam and tick - _last_ghost_step_tick >= 18:
				_dash_offensive = false
				_last_dash_tick = tick
				_last_ghost_step_tick = tick
				_last_press_tick = tick
				_move_intent = 1
				hold["down"] = true
				pressed["dash"] = true
				return _pack(hold, pressed, "kite_berserk_corner_ghost_step_sl")
			if on_ground and tick - _last_jump_tick >= 18:
				_last_jump_tick = tick
				_last_press_tick = tick
				_move_intent = 1
				hold[toward_key] = true
				pressed["jump"] = true
				return _pack(hold, pressed, "kite_berserk_corner_escape_jump")

	if has_back and dist < 560.0:
		_move_intent = -1
		hold[away_key] = true
		return _pack(hold, pressed, "kite_berserk_sprint_24_space")

	_move_intent = 0
	return _pack(hold, pressed, "kite_berserk_stall_wait")


func _handle_finish_exhausted_foe(
	hold: Dictionary,
	pressed: Dictionary,
	tick: int,
	dist: float,
	melee_entry_dist: float,
	toward_key: String,
	me_qi: float,
	me_stamina: float
) -> Dictionary:
	if dist <= melee_entry_dist and tick - _last_press_tick >= 4:
		_last_press_tick = tick
		pressed["attack"] = true
		return _pack(hold, pressed, "finish_exhausted_j1")
	if dist <= 260.0 and me_qi >= 20.0 and tick - _last_skill_tick >= 16:
		_last_skill_tick = tick
		_last_press_tick = tick
		pressed["skill"] = true
		return _pack(hold, pressed, "finish_exhausted_u")
	if dist > 130.0 and me_stamina >= DASH_STAMINA_COST and tick - _last_dash_tick >= 14:
		_dash_offensive = true
		_last_dash_tick = tick
		_last_press_tick = tick
		hold[toward_key] = true
		pressed["dash"] = true
		return _pack(hold, pressed, "finish_exhausted_dash_480")
	hold[toward_key] = true
	return _pack(hold, pressed, "finish_exhausted_sprint_24")


func _scan_projectile_threat(me_x: float, me_y: float, shots: Array) -> Dictionary:
	var best := {"active": false}
	var best_tti: float = 9999.0

	for item in shots:
		if not (item is Dictionary):
			continue
		var shot: Dictionary = item
		var shot_side: int = _i(shot, "side", -1)
		if _self_side >= 0 and shot_side == _self_side:
			continue

		var sx: float = _f(shot, "x", 0.0)
		var sy: float = _f(shot, "y", 0.0)
		var sv: float = _f(shot, "v", 0.0)
		var svy: float = _f(shot, "vy", 0.0)
		var kind: String = _s(shot, "kind", "")

		var dx: float = me_x - sx
		var abs_dx: float = absf(dx)
		var approaching: bool = (dx > 0.0 and sv > 0.05) or (dx < 0.0 and sv < -0.05) or abs_dx < 36.0
		if not approaching:
			continue

		var pred_y: float = sy + svy * 4.0
		var vertical_overlap: bool = (sy >= me_y - 145.0 and sy <= me_y + 44.0) or (pred_y >= me_y - 145.0 and pred_y <= me_y + 44.0)
		if not vertical_overlap:
			continue

		# Stage 5C 可读 U 飞行道具（bolt_speed = 20.0 px/tick）：提前在 <= 480px 识别并规划 480px L 闪避/绕背
		var raw_speed: float = absf(sv)
		var speed_per_tick: float = maxf(2.0, raw_speed if raw_speed <= U_BOLT_SPEED + 2.0 else raw_speed * 0.5)
		var max_detect: float = clampf(speed_per_tick * 24.0, 140.0, SHUNBU_DIST)
		if abs_dx > max_detect:
			continue

		var tti: float = abs_dx / speed_per_tick
		if tti < best_tti:
			best_tti = tti
			best = {
				"active": true,
				"abs_dx": abs_dx,
				"tti": tti,
				"y": sy,
				"v": sv,
				"kind": kind,
			}

	return best


func _handle_projectile_evasion(
	hold: Dictionary,
	pressed: Dictionary,
	tick: int,
	diff: int,
	roll: float,
	sub: float,
	me: Dictionary,
	critical_hp: bool,
	foe_berserk: bool,
	qi_building: bool,
	on_ground: bool,
	dist: float,
	toward_key: String,
	away_key: String,
	min_x: float,
	max_x: float,
	me_x: float,
	me_qi: float,
	me_stamina: float,
	stam_floor: float,
	foe_action: String,
	threat: Dictionary
) -> Dictionary:
	var evade_gate: float = float(EVADE_SHOT_RATE[diff])
	if critical_hp:
		evade_gate = minf(0.99, evade_gate + 0.14)
	if roll >= evade_gate:
		return {}

	var abs_dx: float = _f(threat, "abs_dx", 160.0)
	var shot_y: float = _f(threat, "y", -40.0)
	var kind: String = _s(threat, "kind", "")

	if foe_berserk:
		if on_ground and me_stamina >= stam_floor and tick - _last_dash_tick >= 16 and _has_back_room(me_x, away_key, min_x, max_x, 180.0):
			_dash_offensive = false
			_last_dash_tick = tick
			_last_press_tick = tick
			hold[away_key] = true
			pressed["dash"] = true
			return _pack(hold, pressed, "kite_berserk_dash_480_shot")
		if on_ground and abs_dx >= 48.0 and tick - _last_jump_tick >= 16:
			_last_jump_tick = tick
			_last_press_tick = tick
			if _has_back_room(me_x, away_key, min_x, max_x, 120.0):
				hold[away_key] = true
			pressed["jump"] = true
			return _pack(hold, pressed, "kite_berserk_jump_shot")
		if on_ground and me_stamina >= 22.0:
			_guard_until_tick = tick + 6
			hold["down"] = true
			return _pack(hold, pressed, "kite_berserk_guard_shot")
		return {}

	# 1) S+L 鬼步绕背惩罚
	if on_ground and not critical_hp and me_stamina >= stam_floor and dist >= 120.0 and dist <= GHOST_STEP_DIST and abs_dx <= 340.0 and tick - _last_ghost_step_tick >= 24:
		if diff >= 2 and sub < 0.46:
			_dash_offensive = true
			_last_dash_tick = tick
			_last_ghost_step_tick = tick
			_last_press_tick = tick
			hold["down"] = true
			pressed["dash"] = true
			return _pack(hold, pressed, "evade_ghost_step_sl_u_projectile")

	# 2) 480px L 瞬步穿弹
	if diff >= 1 and not critical_hp and me_stamina >= stam_floor and abs_dx <= 300.0 and dist >= 105.0 and tick - _last_dash_tick >= 14:
		if sub < 0.78 or kind in ["boomerang_fang", "sword_wave", "anqisha"]:
			_dash_offensive = true
			_last_dash_tick = tick
			_last_press_tick = tick
			hold[toward_key] = true
			pressed["dash"] = true
			return _pack(hold, pressed, "evade_shunbu_480_u_projectile")

	# 3) 弹反飞行道具
	if on_ground and Tactic.can_river_style_parry(me) and abs_dx <= 115.0 and tick - _last_parry_tick >= 44:
		var parry_gate: float = float(PARRY_RATE[diff]) + (0.14 if qi_building else 0.0)
		if sub < parry_gate:
			_last_parry_tick = tick
			_last_press_tick = tick
			hold["down"] = true
			pressed["skill"] = true
			return _pack(hold, pressed, "parry_projectile_gain_qi")

	# 4) 惯性前跳越弹
	if on_ground and abs_dx >= 48.0 and tick - _last_jump_tick >= 18:
		if kind == "ground_wave" or shot_y > -58.0 or me_stamina < 30.0 or (diff >= 1 and sub < 0.72):
			_last_jump_tick = tick
			_last_press_tick = tick
			if dist > 130.0 and not critical_hp:
				hold[toward_key] = true
			elif critical_hp and _has_back_room(me_x, away_key, min_x, max_x, 120.0):
				hold[away_key] = true
			pressed["jump"] = true
			return _pack(hold, pressed, "evade_jump_u_projectile")

	# 5) 稳健蹲防吃弹回气
	if on_ground and me_stamina >= 24.0:
		_guard_until_tick = tick + 6
		hold["down"] = true
		return _pack(hold, pressed, "evade_guard_shot_gain_qi")

	return {}


func _handle_enemy_attack_threat(
	hold: Dictionary,
	pressed: Dictionary,
	tick: int,
	diff: int,
	roll: float,
	sub: float,
	sub_clash: float,
	me: Dictionary,
	critical_hp: bool,
	qi_building: bool,
	on_ground: bool,
	dist: float,
	toward_key: String,
	away_key: String,
	min_x: float,
	max_x: float,
	me_x: float,
	me_cornered: bool,
	me_qi: float,
	me_stamina: float,
	stam_floor: float,
	me_backstep_cd: int,
	me_space_lock: int,
	foe_action: String,
	foe_elapsed: int,
	foe_normal_chain: Array
) -> Dictionary:
	var is_grand_ult_startup: bool = foe_action in ["必杀", "上必杀", "超必杀"]
	if is_grand_ult_startup and foe_elapsed <= 30:
		var ult_evade_gate: float = float(ULT_EVADE_DASH_RATE[diff])
		if tick <= _bait_active_until:
			ult_evade_gate = minf(0.99, ult_evade_gate + 0.12)
		var can_shunbu_evade: bool = me_stamina >= maxf(DASH_STAMINA_COST, stam_floor - 4.0) and tick - _last_dash_tick >= 12
		if can_shunbu_evade and roll < ult_evade_gate:
			var has_wide_back: bool = _has_back_room(me_x, away_key, min_x, max_x, 260.0)
			var prefer_ghost_crossup: bool = (
				(foe_action == "上必杀" and dist <= 420.0)
				or (me_cornered and dist <= 460.0)
				or (not has_wide_back and dist <= 460.0)
				or (dist <= 260.0 and sub < 0.52)
			)
			_last_dash_tick = tick
			_last_press_tick = tick
			_osc_dir = 0
			_osc_until_tick = -1
			_bait_active_until = -1
			_ult_whiff_punish_until = tick + (96 if foe_action == "超必杀" else 74)
			_ult_whiff_foe_action = foe_action
			if prefer_ghost_crossup:
				_dash_offensive = true
				_last_ghost_step_tick = tick
				_move_intent = 1
				hold["down"] = true
				pressed["dash"] = true
				return _pack(hold, pressed, "ghost_step_sl_cross_grand_ult")
			elif has_wide_back:
				_dash_offensive = false
				_move_intent = -1
				hold[away_key] = true
				pressed["dash"] = true
				return _pack(hold, pressed, "shunbu_480_evade_grand_ult")

	# 拼刀（Clash）主动对拼
	var foe_seg: int = foe_normal_chain.find(foe_action)
	var is_melee_clashable: bool = (foe_seg >= 0 and foe_seg < 4) or foe_action in ["砍技1", "砍技2"]
	if on_ground and is_melee_clashable and foe_elapsed <= 4 and dist <= 135.0 and not critical_hp:
		if diff >= 2 and sub_clash < float(CLASH_CHALLENGE_RATE[diff]) and tick - _last_press_tick >= 5:
			_last_press_tick = tick
			pressed["attack"] = true
			return _pack(hold, pressed, "clash_challenge_j1")

	if critical_hp and diff >= 1:
		var lethal_swing: bool = foe_action in ["必杀", "上必杀", "超必杀", "摔1", "背身", "派生3", "派生4"] or foe_seg >= 2
		if lethal_swing:
			if not me_cornered and _has_back_room(me_x, away_key, min_x, max_x, 180.0) and me_stamina >= DASH_STAMINA_COST and tick - _last_dash_tick >= 14:
				_dash_offensive = false
				_last_dash_tick = tick
				_last_press_tick = tick
				hold[away_key] = true
				pressed["dash"] = true
				return _pack(hold, pressed, "lowhp_evade_dash_480")
			if me_cornered and me_stamina >= DASH_STAMINA_COST and tick - _last_ghost_step_tick >= 18:
				_dash_offensive = false
				_last_dash_tick = tick
				_last_ghost_step_tick = tick
				_last_press_tick = tick
				hold["down"] = true
				pressed["dash"] = true
				return _pack(hold, pressed, "lowhp_corner_ghost_step_sl")

	# 河系/免气弹反近战
	if on_ground and Tactic.can_river_style_parry(me) and tick - _last_parry_tick >= 46:
		var parry_gate: float = float(PARRY_RATE[diff]) * Tactic.get_parry_rate_scale(me) + (0.14 if qi_building else 0.0)
		if critical_hp:
			parry_gate = minf(0.92, parry_gate + 0.14)
		if roll < parry_gate:
			_last_parry_tick = tick
			_last_press_tick = tick
			hold["down"] = true
			pressed["skill"] = true
			return _pack(hold, pressed, "counter_river_parry")

	# 耗气/护印反制
	if on_ground and Tactic.can_qi_counter_parry(me) and dist < 155.0 and tick - _last_parry_tick >= 54:
		if roll < float(PARRY_RATE[diff]) * Tactic.get_parry_rate_scale(me):
			_last_parry_tick = tick
			_last_press_tick = tick
			hold["down"] = true
			pressed["skill"] = true
			return _pack(hold, pressed, "counter_qi_parry_su")

	var def_gate: float = float(DEFENSE_RATE[diff])
	if critical_hp:
		def_gate = minf(0.99, def_gate + 0.20)
	if roll >= def_gate:
		return {}

	var guard_break_risk: bool = foe_action in ["摔1", "背身", "超必杀"] or (foe_action in ["必杀", "上必杀"] and (me_stamina < 42.0 or critical_hp))
	if guard_break_risk and diff >= 2:
		if me_stamina >= stam_floor and tick - _last_dash_tick >= 16 and sub < 0.65:
			_dash_offensive = false
			_last_dash_tick = tick
			_last_press_tick = tick
			if me_cornered:
				_last_ghost_step_tick = tick
				hold["down"] = true
				pressed["dash"] = true
				return _pack(hold, pressed, "evade_unblockable_ghost_step_sl")
			hold[away_key] = true
			pressed["dash"] = true
			return _pack(hold, pressed, "evade_unblockable_dash_480")
		if on_ground and tick - _last_jump_tick >= 16:
			_last_jump_tick = tick
			_last_press_tick = tick
			hold[away_key] = true
			pressed["jump"] = true
			return _pack(hold, pressed, "evade_unblockable_jump")

	if on_ground and me_stamina >= 24.0:
		_guard_until_tick = tick + (9 if foe_action.contains("必杀") else 6)
		hold["down"] = true
		return _pack(hold, pressed, "guard_enemy_attack_gain_qi")

	return {}


func _handle_anti_air(
	hold: Dictionary,
	pressed: Dictionary,
	tick: int,
	diff: int,
	roll: float,
	me: Dictionary,
	critical_hp: bool,
	away_key: String,
	dist: float,
	me_qi: float,
	me_stamina: float,
	stam_floor: float,
	foe_hp: float,
	foe_float_confirmed: bool
) -> Dictionary:
	if roll >= float(DEFENSE_RATE[diff]):
		return {}

	if critical_hp and me_stamina >= stam_floor and dist <= 185.0 and tick - _last_dash_tick >= 16:
		_dash_offensive = false
		_last_dash_tick = tick
		_last_press_tick = tick
		hold[away_key] = true
		pressed["dash"] = true
		return _pack(hold, pressed, "lowhp_antiair_evade")

	var allow_wi_antiair: bool = foe_float_confirmed and me_qi >= 100.0 and (me_qi >= 300.0 or me_qi < 220.0 or foe_hp <= 260.0)
	var wi_aa_range: float = Tactic.get_wi_range(me) - 5.0
	if allow_wi_antiair and dist <= wi_aa_range and tick - _last_super_tick >= 70:
		_last_super_tick = tick
		_last_press_tick = tick
		hold["up"] = true
		pressed["super"] = true
		return _pack(hold, pressed, "confirmed_float_antiair_wi")

	if dist <= 155.0 and tick - _last_press_tick >= 5:
		_air_chase_until = tick + 34
		_last_press_tick = tick
		hold["up"] = true
		pressed["attack"] = true
		return _pack(hold, pressed, "antiair_uppercut_wj")

	if me_qi >= 35.0 and me_qi < 265.0 and dist <= 190.0 and tick - _last_skill_tick >= 30:
		_last_skill_tick = tick
		_last_press_tick = tick
		hold["up"] = true
		pressed["skill"] = true
		return _pack(hold, pressed, "antiair_skill_wu")

	return {}


func _handle_whiffed_ult_punish(
	hold: Dictionary,
	pressed: Dictionary,
	tick: int,
	diff: int,
	sub_c: float,
	on_ground: bool,
	dist: float,
	melee_entry_dist: float,
	toward_key: String,
	forward_key: String,
	me_qi: float,
	me_stamina: float,
	stam_floor: float,
	foe_hp: float,
	foe_action: String,
	foe_guard_broken: bool,
	foe_float_confirmed: bool
) -> Dictionary:
	if tick - _last_press_tick < 3:
		return {}

	if dist <= 145.0:
		if on_ground and me_qi >= 300.0 and diff >= 2 and tick - _last_super_tick >= 65:
			_last_super_tick = tick
			_last_press_tick = tick
			_ult_whiff_punish_until = -1
			hold["down"] = true
			pressed["super"] = true
			return _pack(hold, pressed, "punish_whiffed_ult_si")
		if on_ground and me_qi >= 100.0 and (foe_guard_broken or foe_float_confirmed or foe_hp <= 260.0 or me_qi < 220.0) and diff >= 2 and tick - _last_super_tick >= 65:
			_last_super_tick = tick
			_last_press_tick = tick
			_ult_whiff_punish_until = -1
			hold["up"] = true
			pressed["super"] = true
			return _pack(hold, pressed, "punish_whiffed_ult_wi")
		if diff >= 2 and sub_c < 0.36:
			_air_chase_until = tick + 36
			_last_press_tick = tick
			_ult_whiff_punish_until = -1
			hold["up"] = true
			pressed["attack"] = true
			return _pack(hold, pressed, "punish_whiffed_ult_wj")
		if dist > melee_entry_dist:
			_move_intent = 1
			hold[toward_key] = true
			return _pack(hold, pressed, "punish_whiffed_ult_sprint_24")
		_last_press_tick = tick
		_ult_whiff_punish_until = -1
		pressed["attack"] = true
		return _pack(hold, pressed, "punish_whiffed_ult_chain_j1")

	if dist <= SHUNBU_DIST + 60.0 and me_stamina >= maxf(DASH_STAMINA_COST, stam_floor - 4.0) and tick - _last_dash_tick >= 12:
		_dash_offensive = true
		_last_dash_tick = tick
		_last_press_tick = tick
		_move_intent = 1
		_set_oscillation(1, tick, 8)
		hold[toward_key] = true
		pressed["dash"] = true
		return _pack(hold, pressed, "punish_whiffed_ult_shunbu_480")

	if dist <= 190.0:
		_last_press_tick = tick
		_ult_whiff_punish_until = -1
		hold["down"] = true
		hold[forward_key] = true
		pressed["attack"] = true
		return _pack(hold, pressed, "punish_whiffed_ult_sfj")

	if dist <= 460.0:
		_move_intent = 1
		_set_oscillation(1, tick, 10)
		hold[toward_key] = true
		return _pack(hold, pressed, "punish_whiffed_ult_sprint_24")

	return {}


func _handle_whiff_punish(
	hold: Dictionary,
	pressed: Dictionary,
	tick: int,
	diff: int,
	sub: float,
	sub_c: float,
	on_ground: bool,
	dist: float,
	melee_entry_dist: float,
	toward_key: String,
	forward_key: String,
	me_qi: float,
	me_stamina: float,
	stam_floor: float,
	foe_hp: float,
	foe_action: String,
	foe_guard_broken: bool,
	foe_float_confirmed: bool
) -> Dictionary:
	if tick - _last_press_tick < 4:
		return {}

	if dist < 130.0:
		if on_ground and me_qi >= 300.0 and diff >= 2 and tick - _last_super_tick >= 70:
			_last_super_tick = tick
			_last_press_tick = tick
			hold["down"] = true
			pressed["super"] = true
			return _pack(hold, pressed, "punish_300qi_super_si")
		if on_ground and me_qi >= 100.0 and (foe_guard_broken or foe_float_confirmed) and (me_qi < 220.0 or foe_hp <= 260.0 or foe_guard_broken) and tick - _last_super_tick >= 70:
			_last_super_tick = tick
			_last_press_tick = tick
			hold["up"] = true
			pressed["super"] = true
			return _pack(hold, pressed, "punish_confirmed_wi")
		if diff >= 2 and sub_c < 0.28:
			_air_chase_until = tick + 36
			_last_press_tick = tick
			hold["up"] = true
			pressed["attack"] = true
			return _pack(hold, pressed, "punish_launcher_wj")
		if dist > melee_entry_dist:
			_move_intent = 1
			hold[toward_key] = true
			return _pack(hold, pressed, "punish_sprint_24_to_contact")
		_last_press_tick = tick
		pressed["attack"] = true
		return _pack(hold, pressed, "punish_confirm_chain_j1")

	if dist <= SHUNBU_DIST + 40.0 and diff >= 1 and me_stamina >= stam_floor and tick - _last_dash_tick >= 16:
		_dash_offensive = true
		_last_dash_tick = tick
		_last_press_tick = tick
		if dist >= 160.0 and dist <= GHOST_STEP_DIST and sub < 0.32 and tick - _last_ghost_step_tick >= 26:
			_last_ghost_step_tick = tick
			hold["down"] = true
			pressed["dash"] = true
			return _pack(hold, pressed, "punish_ghost_step_sl")
		hold[toward_key] = true
		pressed["dash"] = true
		return _pack(hold, pressed, "punish_shunbu_480_raid")

	if dist <= 185.0:
		_last_press_tick = tick
		hold["down"] = true
		hold[forward_key] = true
		pressed["attack"] = true
		return _pack(hold, pressed, "punish_sweep_sfj")

	return {}


func _decide_close_band(
	hold: Dictionary,
	pressed: Dictionary,
	tick: int,
	diff: int,
	roll: float,
	sub: float,
	sub_c: float,
	aggro: float,
	me: Dictionary,
	critical_hp: bool,
	qi_starved: bool,
	me_cornered: bool,
	dist: float,
	melee_entry_dist: float,
	toward_key: String,
	away_key: String,
	forward_key: String,
	min_x: float,
	max_x: float,
	me_x: float,
	me_y: float,
	foe_y: float,
	me_qi: float,
	me_stamina: float,
	stam_floor: float,
	me_backstep_cd: int,
	me_space_lock: int,
	foe_action: String,
	foe_stun: int,
	foe_guard_broken: bool,
	foe_float_confirmed: bool
) -> Dictionary:
	var can_throw: bool = dist <= 98.0 and absf(foe_y - me_y) < 60.0 and tick - _last_throw_tick >= 95
	var can_sj: bool = me_backstep_cd <= 0 and me_space_lock <= 0 and me_qi >= 35.0

	if foe_action == "防御":
		if can_throw and (diff >= 1 or sub < 0.50):
			_last_throw_tick = tick
			_last_press_tick = tick
			_move_intent = 0
			pressed["dash"] = true
			pressed["attack"] = true
			return _pack(hold, pressed, "close_guard_throw")
		if me_stamina >= stam_floor and diff >= 2 and sub_c < 0.45 and tick - _last_ghost_step_tick >= 28:
			_dash_offensive = true
			_last_dash_tick = tick
			_last_ghost_step_tick = tick
			_last_press_tick = tick
			_move_intent = 1
			hold["down"] = true
			pressed["dash"] = true
			return _pack(hold, pressed, "close_guard_ghost_step_sl")
		if can_sj and diff >= 2 and sub_c < 0.72 and tick - _last_press_tick >= 6:
			_last_press_tick = tick
			_move_intent = 0
			hold["down"] = true
			pressed["attack"] = true
			return _pack(hold, pressed, "close_guard_crossup_sj")

	if me_cornered and diff >= 2 and me_stamina >= stam_floor and tick - _last_ghost_step_tick >= 36 and sub_c < 0.35:
		_dash_offensive = true
		_last_dash_tick = tick
		_last_ghost_step_tick = tick
		_last_press_tick = tick
		hold["down"] = true
		pressed["dash"] = true
		return _pack(hold, pressed, "close_corner_escape_ghost_step_sl")

	if critical_hp and roll >= aggro:
		if Tactic.can_river_style_parry(me) and sub < 0.54 and tick - _last_parry_tick >= 45:
			_last_parry_tick = tick
			_last_press_tick = tick
			_move_intent = 0
			hold["down"] = true
			pressed["skill"] = true
			return _pack(hold, pressed, "lowhp_close_parry")
		if _has_back_room(me_x, away_key, min_x, max_x, 180.0) and me_stamina >= stam_floor and tick - _last_dash_tick >= 18:
			_dash_offensive = false
			_last_dash_tick = tick
			_last_press_tick = tick
			_move_intent = -1
			hold[away_key] = true
			pressed["dash"] = true
			return _pack(hold, pressed, "lowhp_close_backdash_480")

	if roll < aggro:
		if me_qi >= 300.0 and (foe_stun > 0 or foe_guard_broken or foe_float_confirmed) and diff >= 2 and tick - _last_super_tick >= 80:
			_last_super_tick = tick
			_last_press_tick = tick
			_move_intent = 0
			hold["down"] = true
			pressed["super"] = true
			return _pack(hold, pressed, "close_confirmed_super_si")

		if can_throw and sub < 0.14 and tick - _last_throw_tick >= 150:
			_last_throw_tick = tick
			_last_press_tick = tick
			_move_intent = 0
			pressed["dash"] = true
			pressed["attack"] = true
			return _pack(hold, pressed, "close_mixup_throw")

		if dist > melee_entry_dist:
			_move_intent = 1
			hold[toward_key] = true
			return _pack(hold, pressed, "close_sprint_to_contact")

		var j1_bias: float = Tactic.get_j1_bias(me)
		if sub < j1_bias:
			_last_press_tick = tick
			_move_intent = 1
			pressed["attack"] = true
			return _pack(hold, pressed, "close_starter_j1")

		if sub < 0.78 and diff >= 1:
			_air_chase_until = tick + 36
			_last_press_tick = tick
			_move_intent = 1
			hold["up"] = true
			pressed["attack"] = true
			return _pack(hold, pressed, "close_launcher_wj")

		if sub < 0.90:
			_last_press_tick = tick
			_move_intent = 1
			hold["down"] = true
			hold[forward_key] = true
			pressed["attack"] = true
			return _pack(hold, pressed, "close_low_sfj")

		if can_sj and sub_c < 0.55 and diff >= 2:
			_last_press_tick = tick
			_move_intent = 0
			hold["down"] = true
			pressed["attack"] = true
			return _pack(hold, pressed, "close_mixup_backstep_sj")

		if me_qi >= 35.0 and me_qi < 265.0 and diff >= 1 and tick - _last_skill_tick >= 32:
			_last_skill_tick = tick
			_last_press_tick = tick
			_move_intent = 1
			hold["up"] = true
			pressed["skill"] = true
			return _pack(hold, pressed, "close_special_wu")

		_last_press_tick = tick
		_move_intent = 1
		pressed["attack"] = true
		return _pack(hold, pressed, "close_fallback_j1")

	if Tactic.can_river_style_parry(me) and sub < float(PARRY_RATE[diff]) * 0.72 and tick - _last_parry_tick >= 56:
		_last_parry_tick = tick
		_last_press_tick = tick
		_move_intent = 0
		hold["down"] = true
		pressed["skill"] = true
		return _pack(hold, pressed, "close_read_parry")

	if not qi_starved and _has_back_room(me_x, away_key, min_x, max_x, 160.0) and sub < 0.48:
		_move_intent = -1
		hold[away_key] = true
		return _pack(hold, pressed, "close_sprint_24_shimmy_back")

	_move_intent = 1
	hold[toward_key] = true
	return _pack(hold, pressed, "close_hold_ground")


func _decide_mid_band(
	hold: Dictionary,
	pressed: Dictionary,
	tick: int,
	diff: int,
	roll: float,
	sub: float,
	sub_c: float,
	aggro: float,
	me: Dictionary,
	glass_cannon_rush: bool,
	critical_hp: bool,
	qi_starved: bool,
	me_cornered: bool,
	dist: float,
	toward_key: String,
	away_key: String,
	forward_key: String,
	min_x: float,
	max_x: float,
	me_x: float,
	me_qi: float,
	me_stamina: float,
	stam_floor: float,
	me_backstep_cd: int,
	me_space_lock: int,
	foe_qi: float,
	foe_holds_big_ult: bool
) -> Dictionary:
	var can_sj: bool = me_backstep_cd <= 0 and me_space_lock <= 0 and me_qi >= 35.0
	var can_spend_poke_u: bool = (me_qi >= 115.0 and me_qi < 245.0) or me_qi >= 300.0
	var osc_hold: int = OSCILLATION_HOLD_MIN + int(floor(sub_c * float(OSCILLATION_HOLD_MAX - OSCILLATION_HOLD_MIN + 1)))

	if foe_holds_big_ult and not critical_hp and diff >= 2 and dist >= ULT_BAIT_MIN_DIST and me_stamina >= stam_floor + 8.0 and tick >= _bait_cooldown_until:
		if sub < 0.34 and _has_back_room(me_x, away_key, min_x, max_x, 200.0):
			_bait_active_until = tick + 18
			_bait_cooldown_until = tick + 44
			if dist > ULT_BAIT_EDGE_DIST:
				_move_intent = 1
				_set_oscillation(1, tick, 10)
				hold[toward_key] = true
				return _pack(hold, pressed, "bait_ult_sprint_24_probe")
			else:
				_move_intent = -1
				_set_oscillation(-1, tick, 12)
				hold[away_key] = true
				return _pack(hold, pressed, "bait_ult_sprint_24_retreat")

	if critical_hp:
		if foe_qi >= 100.0 and dist < 260.0 and _has_back_room(me_x, away_key, min_x, max_x, 160.0):
			_move_intent = -1
			_set_oscillation(-1, tick, osc_hold)
			hold[away_key] = true
			return _pack(hold, pressed, "lowhp_sprint_24_space")
		if me_qi >= 40.0 and dist >= 165.0 and sub < 0.45 and tick - _last_skill_tick >= 48:
			_last_skill_tick = tick
			_last_press_tick = tick
			pressed["skill"] = true
			return _pack(hold, pressed, "lowhp_safe_poke_u")

	if roll < aggro:
		if dist >= 160.0 and diff >= 2 and not critical_hp and me_stamina >= stam_floor and tick - _last_ghost_step_tick >= 30:
			if (me_cornered and sub_c < 0.65) or sub < 0.28:
				_dash_offensive = true
				_last_dash_tick = tick
				_last_ghost_step_tick = tick
				_last_press_tick = tick
				_move_intent = 1
				hold["down"] = true
				pressed["dash"] = true
				return _pack(hold, pressed, "mid_ghost_step_sl_crossup")

		if dist >= 185.0 and diff >= 1 and not critical_hp and me_stamina >= stam_floor and sub < 0.62 and tick - _last_dash_tick >= 16:
			_dash_offensive = true
			_last_dash_tick = tick
			_last_press_tick = tick
			_move_intent = 1
			hold[toward_key] = true
			pressed["dash"] = true
			return _pack(hold, pressed, "mid_shunbu_480_raid")

		if dist <= 178.0 and sub < 0.80:
			_last_press_tick = tick
			_move_intent = 1
			hold["down"] = true
			hold[forward_key] = true
			pressed["attack"] = true
			return _pack(hold, pressed, "mid_footsie_sweep_sfj")

		if can_sj and not qi_starved and diff >= 2 and sub < 0.88:
			_last_press_tick = tick
			_move_intent = 0
			hold["down"] = true
			pressed["attack"] = true
			return _pack(hold, pressed, "mid_backstep_sj")

		if can_spend_poke_u and dist >= 155.0 and tick - _last_skill_tick >= 52:
			_last_skill_tick = tick
			_last_press_tick = tick
			_move_intent = 1
			pressed["skill"] = true
			return _pack(hold, pressed, "mid_poke_" + Tactic.get_probe_u_label(me))

		_move_intent = 1
		_set_oscillation(1, tick, osc_hold)
		hold[toward_key] = true
		return _pack(hold, pressed, "mid_sprint_24_in")

	if not qi_starved and dist < 260.0 and _has_back_room(me_x, away_key, min_x, max_x, 180.0) and (critical_hp or foe_holds_big_ult or sub < 0.44):
		_move_intent = -1
		_set_oscillation(-1, tick, osc_hold)
		hold[away_key] = true
		return _pack(hold, pressed, "mid_sprint_24_tactical_retreat")

	_move_intent = 1
	_set_oscillation(1, tick, osc_hold)
	hold[toward_key] = true
	return _pack(hold, pressed, "mid_sprint_24_advance")


func _decide_far_band(
	hold: Dictionary,
	pressed: Dictionary,
	tick: int,
	diff: int,
	roll: float,
	sub: float,
	aggro: float,
	me: Dictionary,
	glass_cannon_rush: bool,
	critical_hp: bool,
	qi_starved: bool,
	dist: float,
	toward_key: String,
	away_key: String,
	min_x: float,
	max_x: float,
	me_x: float,
	me_qi: float,
	me_stamina: float,
	stam_floor: float,
	foe_qi: float,
	foe_holds_big_ult: bool
) -> Dictionary:
	var dash_cd: int = 16 if (glass_cannon_rush or qi_starved) else 20
	var reserve_stam: float = stam_floor + (10.0 if foe_holds_big_ult else 0.0)
	var can_safe_dash: bool = (me_stamina >= reserve_stam) and (tick - _last_dash_tick >= dash_cd)
	var far_osc_hold: int = OSCILLATION_HOLD_MIN + int(floor(sub * float(OSCILLATION_HOLD_MAX - OSCILLATION_HOLD_MIN + 1)))

	if critical_hp and foe_qi >= 100.0 and dist < 460.0:
		if me_qi >= 60.0 and tick - _last_skill_tick >= 56:
			_last_skill_tick = tick
			_last_press_tick = tick
			pressed["skill"] = true
			return _pack(hold, pressed, "lowhp_far_probe_u")

	var dash_bias: float = 0.86 if (glass_cannon_rush or qi_starved) else (0.78 if dist <= 560.0 else 0.70)
	if can_safe_dash and roll < aggro and sub < dash_bias:
		_dash_offensive = true
		_last_dash_tick = tick
		_last_press_tick = tick
		_move_intent = 1
		if dist <= GHOST_STEP_DIST and diff >= 3 and sub < 0.25 and tick - _last_ghost_step_tick >= 36:
			_last_ghost_step_tick = tick
			hold["down"] = true
			pressed["dash"] = true
			return _pack(hold, pressed, "far_ghost_step_sl_approach")
		hold[toward_key] = true
		pressed["dash"] = true
		return _pack(hold, pressed, "far_shunbu_480_approach")

	if ((me_qi >= 135.0 and me_qi < 240.0) or me_qi >= 300.0) and dist <= 620.0 and sub < 0.40 and tick - _last_skill_tick >= 68:
		_last_skill_tick = tick
		_last_press_tick = tick
		_move_intent = 1
		pressed["skill"] = true
		return _pack(hold, pressed, "far_probe_" + Tactic.get_probe_u_label(me))

	_move_intent = 1
	_set_oscillation(1, tick, far_osc_hold)
	hold[toward_key] = true
	if me_stamina < stam_floor:
		return _pack(hold, pressed, "far_sprint_24_save_stamina")
	return _pack(hold, pressed, "far_sprint_24_approach")


func _is_enemy_startup_threat(foe_action: String, foe_elapsed: int, dist: float, high_alert: bool = false, foe_normal_chain: Array = []) -> bool:
	if foe_action not in OFFENSIVE_ACTIONS and foe_action not in foe_normal_chain:
		return false
	var pad: float = 40.0 if high_alert else 0.0
	if foe_action == "上必杀":
		return foe_elapsed <= 30 and dist <= 520.0 + pad
	if foe_action == "超必杀":
		return foe_elapsed <= 32 and dist <= 440.0 + pad
	if foe_action == "必杀":
		return foe_elapsed <= 28 and dist <= 380.0 + pad
	if foe_action in ["背身", "招1", "招2", "招3", "派生3", "派生4"]:
		return foe_elapsed <= 18 and dist <= 235.0 + pad
	if foe_action == "摔1":
		return foe_elapsed <= 8 and dist <= 118.0 + pad * 0.5
	return foe_elapsed <= 10 and dist <= 180.0 + pad


func _is_enemy_ult_whiff_window(
	tick: int,
	foe_locked: bool,
	foe_stun: int,
	foe_action: String,
	foe_elapsed: int,
	dist: float
) -> bool:
	if dist > SHUNBU_DIST + 80.0:
		return false
	if foe_action == "必杀" and foe_locked and foe_elapsed >= 34:
		return true
	if foe_action == "上必杀" and foe_locked and foe_elapsed >= 38:
		return true
	if foe_action == "超必杀" and foe_locked and foe_elapsed >= 48:
		return true
	if tick <= _ult_whiff_punish_until and _ult_whiff_foe_action != "":
		if foe_stun > 0:
			return true
		if foe_locked and foe_action == _ult_whiff_foe_action and foe_elapsed >= 32:
			return true
	return false


func _set_oscillation(dir: int, tick: int, hold_ticks: int) -> void:
	_osc_dir = dir
	_osc_until_tick = tick + maxi(6, hold_ticks)


func _is_enemy_punish_window(foe_locked: bool, foe_stun: int, foe_action: String, foe_elapsed: int, foe_normal_chain: Array = []) -> bool:
	if foe_stun > 0:
		return true
	if not foe_locked:
		return false
	if foe_action in ["超必杀", "上必杀", "必杀"]:
		return foe_elapsed >= 36
	if foe_action in ["摔1", "招1", "招2", "招3", "背身", "派生3", "派生4"]:
		return foe_elapsed >= 18
	if foe_action in foe_normal_chain or foe_action in NORMAL_CHAIN or foe_action in ["砍技1", "砍技2"]:
		return foe_elapsed >= 14
	return foe_elapsed >= 18


func _resolve_self_side(me: Dictionary, foe: Dictionary, me_x: float, foe_x: float, shots: Array) -> void:
	if me.has("side"):
		_self_side = _i(me, "side", 1)
		return
	if foe.has("side"):
		_self_side = 1 - _i(foe, "side", 0)
		return
	for item in shots:
		if not (item is Dictionary):
			continue
		var s: Dictionary = item
		var sx: float = _f(s, "x", 0.0)
		var sv: float = _f(s, "v", 0.0)
		var s_side: int = _i(s, "side", -1)
		if s_side < 0:
			continue
		if absf(sx - foe_x) < 48.0 and absf(sx - me_x) > 110.0 and ((me_x - foe_x) * sv > 0.0):
			_self_side = 1 - s_side
			return
	if _self_side < 0 and absf(me_x - foe_x) > 1.0:
		_self_side = 1 if me_x > foe_x else 0


func _has_back_room(me_x: float, away_key: String, min_x: float, max_x: float, margin: float) -> bool:
	if away_key == "left":
		return (me_x - min_x) >= margin
	return (max_x - me_x) >= margin


func _derive_roll(base_roll: float, tick: int, salt: int) -> float:
	var mixed: float = base_roll * (11.37 + float(salt) * 6.19) + float((tick + salt * 37) % 257) * 0.0389105
	return fposmod(mixed, 1.0)


func _pack(hold: Dictionary, pressed: Dictionary, debug_action: String) -> Dictionary:
	return {
		"hold": hold,
		"pressed": pressed,
		"debug_action": debug_action,
	}


func _f(d: Dictionary, key: String, fallback: float) -> float:
	if not d.has(key) or d[key] == null:
		return fallback
	var v = d[key]
	var t: int = typeof(v)
	if t == TYPE_FLOAT or t == TYPE_INT:
		return float(v)
	return fallback


func _i(d: Dictionary, key: String, fallback: int) -> int:
	if not d.has(key) or d[key] == null:
		return fallback
	var v = d[key]
	var t: int = typeof(v)
	if t == TYPE_INT or t == TYPE_FLOAT:
		return int(v)
	return fallback


func _b(d: Dictionary, key: String, fallback: bool) -> bool:
	if not d.has(key) or d[key] == null:
		return fallback
	var v = d[key]
	if typeof(v) == TYPE_BOOL:
		return v
	if typeof(v) == TYPE_INT:
		return int(v) != 0
	return fallback


func _s(d: Dictionary, key: String, fallback: String) -> String:
	if not d.has(key) or d[key] == null:
		return fallback
	return str(d[key])
