extends RefCounted
## fate-v5 · BVN 高动态英雄镜头（近 1.05 / 远 0.75 · 26px 死区 + 临界阻尼弹簧 · 地板线锁 80% 屏高）
## 对外接口：update_camera / step_freeze_camera / set_theater_zoom_boost / decay_impact /
##   projection_scale / scr / draw_stage_layers / draw_layer / target_zoom_for_separation / stage_bounds。
## 镜头只写 arena.camera / arena.camera_y / arena.zoom_factor，不读写任何角色与判定状态。
## 舞台层约定（data/stages.json → layers）：keys=[far, mid, ground]，pan_limit、ground_world_height（缺省取 height）、
##   ground_parallax（缺省 1.0）、anchor_x（缺省舞台中心）、corner_totems。
## far / mid 不再死锁屏幕高度：以地平线为锚点向上按 660 / 640 px 基准高绘制，高度随 projection 光学耦合，
##   far 上缘之上由天空渐变无缝延展，任何缩放与浮空高度下 0 黑边。
## 缩放与阻尼常量同时暴露为同名实例变量，供 tools/qa-camera-isolation.gd 做三组极端参数隔离压测。

const LEGACY_CENTER := 1005.6
const VIEW := Vector2(800.0, 600.0)
const TICK := 1.0 / 60.0
const ZOOM_NEAR := 1.05
const ZOOM_FAR := 0.75
const ZOOM_SEP_START := 180.0
const ZOOM_SEP_SPAN := 600.0
const THEATER_BOOST_MAX := 1.15
const THEATER_BOOST_DAMP := 0.22
const THEATER_FOCUS_WEIGHT := 0.35
const DEADZONE_SCREEN := 26.0
const OMEGA_X := 11.0
const OMEGA_Z := 9.0
const OMEGA_Y := 8.5
const SCREEN_EDGE_PAD := 40.0
const ZOOM_STEP_MAX := 0.012
const FLOOR_SCREEN_Y := 480.0
const FLOOR_SCR_Y := 22.0
const SHAKE_MAX := 12.0
const TRAINING_ZOOMS := [0.0, 0.78, 0.73, 0.68]
const WIDE_STAGE_MIN := 2400.0
const FAR_BASE_HEIGHT := 660.0
const MID_BASE_HEIGHT := 640.0
const FAR_ZOOM_COUPLING := 0.35
const MID_ZOOM_COUPLING := 0.65
const SKY_GRADIENT_DEPTH := 0.22
const AIR_LIFT_START := -40.0
const AIR_LIFT_RATIO := 0.35
const AIR_LIFT_MAX_SCREEN := 96.0
const TOTEM_KEYS := ["enhanced/E-vfx-stage-corner-totems", "E-vfx-stage-corner-totems", "stage5c/E-vfx-stage-corner-totems"]
const TOTEM_PATH := "res://assets/sprites/enhanced/E-vfx-stage-corner-totems.png"
const VfxRenderer = preload("res://scripts/battle/vfx_renderer.gd")
const HitFeedback = preload("res://scripts/battle/hit_feedback.gd")
const KICK_OMEGA := 28.0
const KICK_MAX := 12.0
const TOTEM_GRID := Vector2i(4, 3)
const TOTEM_DEFAULTS := {
	"x": [140.0, 3060.0],
	"world_height": 330.0,
	"sink": 10.0,
	"frame_ticks": 6,
	"cells": {"wangting": [0, 1, 2, 3, 4, 5], "tianting": [6, 7, 8, 9, 10, 11]},
}

var arena
var zoom_near: float = ZOOM_NEAR
var zoom_far: float = ZOOM_FAR
var zoom_sep_start: float = ZOOM_SEP_START
var zoom_sep_span: float = ZOOM_SEP_SPAN
var theater_boost_max: float = THEATER_BOOST_MAX
var theater_boost_damp: float = THEATER_BOOST_DAMP
var deadzone_screen: float = DEADZONE_SCREEN
var omega_x: float = OMEGA_X
var omega_z: float = OMEGA_Z
var omega_y: float = OMEGA_Y
var screen_edge_pad: float = SCREEN_EDGE_PAD
var zoom_step_max: float = ZOOM_STEP_MAX
var ground_parallax: float = 1.0
var theater_zoom_boost := 1.0
var _boost_goal := 1.0
var _focus_x := NAN
var _base := NAN
var _v_z := 0.0
var _goal_x := NAN
var _v_x := 0.0
var _lift := 0.0
var _v_lift := 0.0
var _last_zoom := NAN
var _last_camera := NAN
var _last_camera_y := NAN
var _totem_sheet: Texture2D
var _totem_checked := false
var _sky_seam_colors: Dictionary = {}
var _shake_amp_x := 0.0
var _shake_amp_y := 0.0
var _shake_ticks_left := 0
var _shake_ticks_total := 0
var _shake_mode: String = HitFeedback.SHAKE_MODE_DEFAULT
var _shake_impulse_ticks := 0
var _kick_offset := Vector2.ZERO
var _kick_vel := Vector2.ZERO
var _kick_ticks_left := 0
var _legacy_shake_seen := 0.0

func _init(owner):
	arena=owner

## 跨回合清理剧场聚焦缩放、弹簧与冲击震屏状态，防止上一回合大招缩放或震屏残留至下一局。
func reset_state() -> void:
	theater_zoom_boost=1.0
	_boost_goal=1.0
	_focus_x=NAN
	_base=NAN
	_v_z=0.0
	_goal_x=NAN
	_v_x=0.0
	_lift=0.0
	_v_lift=0.0
	_last_zoom=NAN
	_last_camera=NAN
	_last_camera_y=NAN
	_shake_amp_x=0.0
	_shake_amp_y=0.0
	_shake_ticks_left=0
	_shake_ticks_total=0
	_shake_mode=HitFeedback.SHAKE_MODE_DEFAULT
	_shake_impulse_ticks=0
	_kick_offset=Vector2.ZERO
	_kick_vel=Vector2.ZERO
	_kick_ticks_left=0
	_legacy_shake_seen=0.0

func update_camera():
	if arena.theater.is_freezing():
		step_freeze_camera()
		return arena.zoom_factor
	var a=arena.fighters[0]
	var b=arena.fighters[1]
	_read_theater_goal()
	_resync_external_state()
	var goal: float=target_zoom_for_separation(absf(a.x-b.x))
	if arena.training and arena.training_camera>0:
		goal=TRAINING_ZOOMS[arena.training_camera]
	var fighters_span := Vector2(minf(a.x, b.x), maxf(a.x, b.x))
	var framed_span: Vector2 = arena.assist_camera_span(fighters_span.x, fighters_span.y) if not arena.suppress_vfx else fighters_span
	var assist_zoom := INF
	if framed_span != fighters_span:
		var width: float = arena.get_viewport_rect().size.x
		assist_zoom = (width - 2.0 * screen_edge_pad) / (framed_span.y - framed_span.x)
		goal = minf(goal, assist_zoom)
	var zoom: Vector2=_spring(_base,_v_z,goal,omega_z)
	_base=zoom.x
	_v_z=zoom.y
	theater_zoom_boost=lerpf(theater_zoom_boost,_boost_goal,theater_boost_damp)
	_write_zoom()
	arena.zoom_factor = minf(arena.zoom_factor, assist_zoom)
	_update_camera_x(a,b)
	if framed_span != fighters_span:
		var half: float = (arena.get_viewport_rect().size.x * 0.5 - screen_edge_pad) / arena.zoom_factor
		var center := (framed_span.x + framed_span.y) * 0.5
		arena.camera = clampf(arena.camera, minf(center, framed_span.y - half), maxf(center, framed_span.x + half))
	_update_camera_y(a,b)
	_store_projection()
	return arena.zoom_factor

## 顿帧 / 暗屏定格期间每 tick 调用：只推进聚焦缩放，x / y / 缩放弹簧不积分（速度保留，解冻后无跳变）。
func step_freeze_camera() -> void:
	_read_theater_goal()
	_resync_external_state()
	theater_zoom_boost=lerpf(theater_zoom_boost,_boost_goal,theater_boost_damp)
	_write_zoom()
	_store_projection()

## 写入缩放时按每 tick ≤ zoom_step_max 限速：弹簧在普通追踪下峰值步进约 0.006，
## 只有回合重置继承外部 0.94 时才会超限；限速只约束写入值，不改变弹簧内部状态。
func _write_zoom() -> void:
	var target: float=_base*theater_zoom_boost
	if is_nan(_last_zoom):
		arena.zoom_factor=target
		return
	arena.zoom_factor=clampf(target,_last_zoom-zoom_step_max,_last_zoom+zoom_step_max)

## CombatTheater.step_theater().camera_zoom_boost → 1.0..THEATER_BOOST_MAX；focus_x（可选）= 施法者世界 x。
func set_theater_zoom_boost(boost: float, focus_x: float = NAN) -> void:
	_boost_goal=clampf(boost,1.0,theater_boost_max)
	_focus_x=focus_x if _boost_goal>1.0001 else NAN

## 连续缩放：sep ≤ 180 → 1.05，sep ≥ 780 → 0.75，中间连续单次 smoothstep 过渡；无任何分段断崖。
func target_zoom_for_separation(sep: float) -> float:
	var t: float=clampf((sep-zoom_sep_start)/maxf(zoom_sep_span,0.0001),0.0,1.0)
	t=smoothstep(0.0,1.0,t)
	return lerpf(zoom_near,zoom_far,t)

func stage_bounds(index: int = -1) -> Array:
	var stage=arena.stage_data if index<0 else arena.stages[index]
	return [float(stage.get("left",0.0)),float(stage.get("right",2047.0))]

## Stage 9 双模震屏 + 打击方向镜头微冲 Kick（纯视觉偏移，绝不回写 arena.camera / 角色坐标，100% 守住 sep900/1202 边界锁）。
func trigger_impact(response: Dictionary) -> void:
	if response.is_empty():
		return
	var amp_x: float = clampf(float(response.get("shake", 0.0)), 0.0, SHAKE_MAX)
	var raw_y: float = float(response.get("shake_y", -1.0))
	var amp_y: float = clampf(amp_x * HitFeedback.LEGACY_Y_RATIO if raw_y < 0.0 else raw_y, 0.0, SHAKE_MAX)
	var mode: String = str(response.get("shake_mode", HitFeedback.SHAKE_MODE_DEFAULT))
	var is_seismic: bool = bool(response.get("seismic", false)) or mode == HitFeedback.SHAKE_MODE_SEISMIC
	var impulse: int = maxi(1, int(response.get("impulse_ticks", 2))) if is_seismic else 0
	var ticks: int = int(response.get("shake_ticks", 0))
	if amp_x > 0.0 or amp_y > 0.0:
		if ticks < 2:
			ticks = maxi(12, impulse + 4) if is_seismic else clampi(roundi(maxf(amp_x, amp_y) * 2.0), 4, 16)
		if _shake_ticks_left <= 0:
			_shake_amp_x = amp_x
			_shake_amp_y = amp_y
			_shake_ticks_total = ticks
			_shake_ticks_left = ticks
			_shake_mode = HitFeedback.SHAKE_MODE_SEISMIC if is_seismic else HitFeedback.SHAKE_MODE_DEFAULT
			_shake_impulse_ticks = impulse
		else:
			# 地震重砸优先级高于普通 2 帧震屏，不被后续轻震降级
			if is_seismic or _shake_mode != HitFeedback.SHAKE_MODE_SEISMIC:
				_shake_mode = HitFeedback.SHAKE_MODE_SEISMIC if is_seismic else HitFeedback.SHAKE_MODE_DEFAULT
				_shake_impulse_ticks = maxi(_shake_impulse_ticks, impulse) if is_seismic else 0
			_shake_amp_x = maxf(_shake_amp_x, amp_x)
			_shake_amp_y = maxf(_shake_amp_y, amp_y)
			_shake_ticks_left = maxi(_shake_ticks_left, ticks)
			_shake_ticks_total = maxi(_shake_ticks_total, _shake_ticks_left)
		if arena != null:
			arena.shake = maxf(float(arena.shake), maxf(_shake_amp_x, _shake_amp_y))
			_legacy_shake_seen = float(arena.shake)

	var kick_x: float = clampf(float(response.get("camera_kick_x", 0.0)), -KICK_MAX, KICK_MAX)
	var kick_y: float = clampf(float(response.get("camera_kick_y", 0.0)), -KICK_MAX, KICK_MAX)
	if absf(kick_x) < 0.01 and absf(kick_y) < 0.01 and response.has("hit_shake_axis") and (amp_x > 0.0 or amp_y > 0.0):
		var axis_val = response.get("hit_shake_axis", Vector2.RIGHT)
		var axis: Vector2 = axis_val if axis_val is Vector2 else Vector2.RIGHT
		var fallback_kick: float = clampf(maxf(amp_x, amp_y) * 0.65, 1.5, 8.0)
		kick_x = roundf(axis.x * fallback_kick)
		kick_y = roundf(axis.y * fallback_kick * 0.6)
	if Vector2(kick_x, kick_y).length_squared() >= 0.25:
		_kick_offset = Vector2(
			clampf(_kick_offset.x + kick_x, -KICK_MAX, KICK_MAX),
			clampf(_kick_offset.y + kick_y, -KICK_MAX, KICK_MAX)
		)
		_kick_vel = Vector2.ZERO
		_kick_ticks_left = maxi(_kick_ticks_left, maxi(3, int(response.get("camera_kick_ticks", 5))))

func decay_impact():
	var ext_shake: float = float(arena.shake) if arena != null else 0.0
	if ext_shake > _legacy_shake_seen + 0.05 and _shake_ticks_left <= 0:
		# 兼容未直连 trigger_impact 的旧路径：自动升格为 2 帧硬切整数震屏
		_shake_amp_x = clampf(ext_shake, 0.0, SHAKE_MAX)
		_shake_amp_y = _shake_amp_x * HitFeedback.LEGACY_Y_RATIO
		_shake_mode = HitFeedback.SHAKE_MODE_DEFAULT
		_shake_impulse_ticks = 0
		_shake_ticks_total = clampi(roundi(_shake_amp_x * 2.0), 4, 16)
		_shake_ticks_left = _shake_ticks_total
	if _shake_ticks_left > 0:
		_shake_ticks_left -= 1
		if _shake_ticks_left <= 0:
			_shake_amp_x = 0.0
			_shake_amp_y = 0.0
			_shake_ticks_total = 0
			_shake_mode = HitFeedback.SHAKE_MODE_DEFAULT
			_shake_impulse_ticks = 0
			if arena != null:
				arena.shake = 0.0
		elif arena != null:
			arena.shake = maxf(_shake_amp_x, _shake_amp_y) * (float(_shake_ticks_left) / float(maxi(1, _shake_ticks_total)))
	elif arena != null:
		arena.shake *= 0.72
		if arena.shake < 0.25:
			arena.shake = 0.0
	_legacy_shake_seen = float(arena.shake) if arena != null else 0.0

	if _kick_ticks_left > 0 or _kick_offset.length_squared() > 0.04 or _kick_vel.length_squared() > 1.0:
		var sx: Vector2 = _spring(_kick_offset.x, _kick_vel.x, 0.0, KICK_OMEGA)
		var sy: Vector2 = _spring(_kick_offset.y, _kick_vel.y, 0.0, KICK_OMEGA)
		_kick_offset = Vector2(sx.x, sy.x)
		_kick_vel = Vector2(sx.y, sy.y)
		if _kick_ticks_left > 0:
			_kick_ticks_left -= 1
		if _kick_ticks_left <= 0 and _kick_offset.length_squared() < 0.09 and _kick_vel.length_squared() < 1.0:
			_kick_offset = Vector2.ZERO
			_kick_vel = Vector2.ZERO

func get_impact_offset() -> Vector2:
	return _shake_offset()

func get_impact_state() -> Dictionary:
	return {
		"shake_amp_x": _shake_amp_x,
		"shake_amp_y": _shake_amp_y,
		"shake_ticks_left": _shake_ticks_left,
		"shake_ticks_total": _shake_ticks_total,
		"shake_mode": _shake_mode,
		"impulse_ticks": _shake_impulse_ticks,
		"kick_offset": _kick_offset,
		"kick_ticks_left": _kick_ticks_left,
		"offset": _shake_offset(),
	}

func projection_scale():
	return arena.zoom_factor

## 投影阶段对相机 x 取整（不回写模拟状态），整幅画面按整像素平移，杜绝亚像素漂浮。
func scr(x,y):
	var z: float=arena.zoom_factor
	return Vector2(arena.get_viewport_rect().size.x*0.5+(x-roundf(arena.camera))*z,float(arena.stage_data.ground)+(y-arena.camera_y-FLOOR_SCR_Y)*z)+_shake_offset()

## 水平：26px 屏幕死区 + 临界阻尼弹簧（精确闭式解，任意 dt 不过冲），再夹舞台边界与屏缘硬保险。
func _update_camera_x(a,b) -> void:
	var z: float=maxf(arena.zoom_factor,0.01)
	var mid: float=(a.x+b.x)*0.5
	if not is_nan(_focus_x):
		mid=lerpf(mid,_focus_x,THEATER_FOCUS_WEIGHT*_boost_progress())
	var deadzone: float=deadzone_screen/z
	var error: float=mid-_goal_x
	if absf(error)>deadzone:
		_goal_x+=error-signf(error)*deadzone
	var camera: Vector2=_spring(arena.camera,_v_x,_goal_x,omega_x)
	arena.camera=camera.x
	_v_x=camera.y
	_clamp_camera_x(a,b,z)

## 先夹舞台边界（不露出 3200 以外），再对称夹取两名角色的屏缘硬保险（角色优先）：
## 以两人 x 的 min / max 作为夹取区间，等价于「1P 夹取 ∩ 2P 夹取」；两人间距超过 2*reach 时交集为空，
## 此时严格居中并清零弹簧速度，保证反向跑开时 1P / 2P 都留在屏内，不会有一方被甩出屏幕。
func _clamp_camera_x(a,b,z: float) -> void:
	var half: float=arena.get_viewport_rect().size.x*0.5/z
	var bounds: Array=stage_bounds()
	if bounds[1]-bounds[0]>2.0*half:
		var low: float=bounds[0]+half
		var high: float=bounds[1]-half
		if arena.camera<low:
			arena.camera=low
			_v_x=0.0
		elif arena.camera>high:
			arena.camera=high
			_v_x=0.0
	var reach: float=(arena.get_viewport_rect().size.x*0.5-screen_edge_pad)/z
	var lo_x: float=minf(a.x,b.x)
	var hi_x: float=maxf(a.x,b.x)
	if hi_x-lo_x<=2.0*reach:
		arena.camera=clampf(arena.camera,hi_x-reach,lo_x+reach)
	else:
		var center: float=(lo_x+hi_x)*0.5
		if bounds[1]-bounds[0]>2.0*half:
			center=clampf(center,bounds[0]+half,bounds[1]-half)
		arena.camera=center
		_v_x=0.0

## 垂直：地板线锁 480 屏幕 px；任一角色浮空（y < AIR_LIFT_START）即平滑上抬，且抬升量封顶
## AIR_LIFT_MAX_SCREEN 屏幕 px，让空中追击与地面参照始终同框；投影式 G+(y-camera_y-22)*z 等价于 (world_y-top_world)*z。
func _update_camera_y(a,b) -> void:
	var z: float=maxf(arena.zoom_factor,0.01)
	var top_floor: float=_top_floor(z)
	var headroom: float=float(a.movement.actor_headroom_world)
	var lowest: float=minf(a.y,b.y)
	var air_lift: float=clampf((AIR_LIFT_START-lowest)*AIR_LIFT_RATIO,0.0,AIR_LIFT_MAX_SCREEN/z)
	if not arena.stage_data.get("platforms", []).is_empty():
		var upper_floor: float = minf(float(a.support_platform.get("y_offset", 0.0)), float(b.support_platform.get("y_offset", 0.0)))
		air_lift = maxf(air_lift, -upper_floor * 0.42)
	var head_lift: float=maxf(0.0,top_floor+screen_edge_pad/z-lowest+headroom)
	var goal: float=-minf(maxf(air_lift,head_lift),AIR_LIFT_MAX_SCREEN/z)
	var lift: Vector2=_spring(_lift,_v_lift,goal,omega_y)
	_lift=lift.x
	_v_lift=lift.y
	arena.camera_y=top_floor+_lift-FLOOR_SCR_Y+float(arena.stage_data.ground)/z

func _top_floor(z: float) -> float:
	return FLOOR_SCR_Y-(FLOOR_SCREEN_Y + arena.get_viewport_rect().size.y - VIEW.y)/z

func _stage_baseline(layers: Dictionary) -> float:
	return float(layers.get("baseline",arena.stage3a.get("wangting_ground_baseline_fraction",0.78)))

## 临界阻尼弹簧闭式解：返回 (新位置, 新速度)。
func _spring(x: float, v: float, goal: float, omega: float) -> Vector2:
	var y: float=x-goal
	var t: float=(v+omega*y)*TICK
	var decay: float=exp(-omega*TICK)
	return Vector2(goal+(y+t)*decay,(v-omega*t)*decay)

## 回合重置（arena.new_round 写 zoom_factor / camera / camera_y）后把弹簧状态对齐到外部值，避免开场跳变。
func _resync_external_state() -> void:
	var z: float=arena.zoom_factor
	if is_nan(_base) or absf(z-_last_zoom)>0.0001:
		_base=z/maxf(theater_zoom_boost,0.001)
		_v_z=0.0
		_last_zoom=z
	if is_nan(_goal_x) or absf(arena.camera-_last_camera)>0.5:
		_goal_x=arena.camera
		_v_x=0.0
	if is_nan(_last_camera_y) or absf(arena.camera_y-_last_camera_y)>0.5:
		_lift=arena.camera_y+FLOOR_SCR_Y-float(arena.stage_data.ground)/maxf(z,0.01)-_top_floor(z)
		_v_lift=0.0

func _store_projection() -> void:
	_last_zoom=arena.zoom_factor
	_last_camera=arena.camera
	_last_camera_y=arena.camera_y

func _read_theater_goal():
	set_theater_zoom_boost(float(arena.theater_state.get("camera_zoom_boost",1.0)),
		float(arena.theater_state.get("focus_x",NAN)))

func _boost_progress() -> float:
	return clampf((theater_zoom_boost-1.0)/maxf(_boost_goal-1.0,0.0001),0.0,1.0)

func _shake_offset() -> Vector2:
	var shake_vec := Vector2.ZERO
	if _shake_ticks_left > 0 and _shake_ticks_total > 0:
		shake_vec = HitFeedback.screen_shake_offset(
			_shake_amp_x,
			_shake_ticks_left,
			_shake_ticks_total,
			_shake_amp_y,
			_shake_mode,
			_shake_impulse_ticks
		)
	elif arena != null and float(arena.shake) > 0.25:
		var amp: float = clampf(float(arena.shake), 0.0, SHAKE_MAX)
		var half: int = int(arena.tick) >> 1
		var dir: float = 1.0 if half % 2 == 0 else -1.0
		shake_vec = Vector2(roundf(dir * amp), roundf(dir * amp * HitFeedback.LEGACY_Y_RATIO))
	var kick_vec := _kick_offset.round() if _kick_offset.length_squared() >= 0.25 else Vector2.ZERO
	var total := shake_vec + kick_vec
	if total == Vector2.ZERO:
		return Vector2.ZERO
	return Vector2(clampf(roundf(total.x), -SHAKE_MAX, SHAKE_MAX), clampf(roundf(total.y), -SHAKE_MAX, SHAKE_MAX))

## 舞台三层：far / mid 为背景视差层（以地平线为锚点向上绘制、高度随 projection 光学耦合、横向镜像平铺），
## ground 为 1:1 世界锁定层（parallax = 1.0、高度取 ground_world_height、与 scr() 同一套投影 → 脚底永不打滑）。
const STAGE_PIXEL_WORLD_SIZE := 122.0 / 176.0

func platform_pixel_source(texture: Texture2D, world_size: Vector2) -> Rect2:
	var source_size := world_size / STAGE_PIXEL_WORLD_SIZE
	return Rect2(Vector2((texture.get_width() - source_size.x) * 0.5, 0.0), source_size)

func draw_stage_layers(index, destination, stage_camera, ground, projection=1.0):
	var stage=arena.stages[index]
	var art=stage.layers
	if not art["keys"].all(func(key):return arena.pics.has(key)):return false
	var baseline=_stage_baseline(art)
	var parallax=art.get("parallax",arena.stage3a.get("wangting_parallax",[]))
	var scale=Vector2.ONE * (destination.size.y / VIEW.y) if destination.size.y < VIEW.y else Vector2.ONE
	var frame: Vector2 = destination.size / scale
	var anchor=stage_anchor(stage)
	var live=is_equal_approx(float(stage_camera),float(arena.camera)) and is_equal_approx(float(projection),float(arena.zoom_factor))
	var impact_ofs := _shake_offset() if live else Vector2.ZERO
	var shake_x := impact_ofs.x
	var shake_y := impact_ofs.y
	var camera_x=anchor if is_equal_approx(float(stage_camera),LEGACY_CENTER) else roundf(float(stage_camera))
	var ground_index=int(art.get("ground_index",art["keys"].size()-1))
	var pan_limit=float(art.get("pan_limit",stage.get("pan_limit",1200.0)))
	var pixel_anchors: Array = art.get("pixel_layer_anchors", [])
	for layer_index in art["keys"].size():
		if layer_index < pixel_anchors.size():
			_draw_pixel_stage_layer(stage, layer_index, ground_index, float(pixel_anchors[layer_index]),
				destination, scale, frame, float(stage_camera), camera_x, float(ground), float(projection), impact_ofs)
			continue
		var texture=arena.pics[art["keys"][layer_index]]
		var aspect=float(texture.get_width())/float(texture.get_height())
		if layer_index==ground_index:
			var horizon=float(ground)+shake_y
			draw_corner_totems(stage,destination,camera_x,horizon,float(projection),shake_x)
			var locked=float(art.get("ground_world_height",art.height))*float(projection)
			var tile_w=locked*aspect
			var height=maxf(locked,(frame.y+SHAKE_MAX-horizon)/maxf(1.0-baseline,0.01))
			var origin_x=roundf(frame.x*0.5+(anchor-camera_x)*float(projection)*float(art.get("ground_parallax",ground_parallax))+shake_x-tile_w*0.5)
			_tile_row(texture,origin_x,tile_w,horizon-height*baseline,height,baseline,horizon,false,destination,scale)
		else:
			# 远 / 中景以地平线为锚点向上生长：基准高 660 / 640 px，缩放系数按 0.35 / 0.65 与 projection 耦合，
			# 建筑不再死锁屏幕高度；far 上缘之上由天空渐变无缝延展，任何缩放或浮空高度下 0 黑边。
			# 与 ground 层共用动态地板线（实机 480），不再用死常数 stage.ground=514。
			var is_mid: bool=layer_index>0 and layer_index<ground_index
			var horizon=float(ground)+roundf(shake_y*(0.55 if is_mid else 0.25))
			var base_height: float=MID_BASE_HEIGHT if is_mid else FAR_BASE_HEIGHT
			var coupling: float=MID_ZOOM_COUPLING if is_mid else FAR_ZOOM_COUPLING
			var height: float=base_height*lerpf(1.0,float(projection)/maxf(zoom_near,0.01),coupling)
			var tile_w=height*aspect
			var factor=float(parallax[layer_index]) if layer_index<parallax.size() else 0.0
			var pan=clampf((float(stage_camera)-anchor)*factor,-pan_limit,pan_limit)*float(projection)
			var top=horizon-height*baseline
			if layer_index==0:
				_draw_sky_fill(texture,destination,scale,top)
			_tile_row(texture,frame.x*0.5-pan+roundf(shake_x*(0.5 if is_mid else 0.2))-tile_w*0.5,tile_w,top,height,baseline,horizon,false,destination,scale)
	return true

func _draw_pixel_stage_layer(stage: Dictionary, layer: int, ground_index: int, anchor_row: float,
		destination: Rect2, scale: Vector2, frame: Vector2, stage_camera: float, camera_x: float,
		ground: float, projection: float, impact: Vector2) -> void:
	var art: Dictionary = stage.layers
	var texture: Texture2D = arena.pics[art["keys"][layer]]
	var is_ground := layer == ground_index
	var is_mid := layer > 0 and not is_ground
	var stage_x := stage_anchor(stage)
	var texel := STAGE_PIXEL_WORLD_SIZE * projection * (1.0 if is_ground else 2.0)
	var size := texture.get_size()
	var tile_w := size.x * texel
	var horizon := ground + (impact.y if is_ground else roundf(impact.y * (0.55 if is_mid else 0.25)))
	var top := horizon - anchor_row * texel
	var origin: float
	if is_ground:
		draw_corner_totems(stage, destination, camera_x, horizon, projection, impact.x)
		origin = roundf(frame.x * 0.5 + (stage_x - camera_x) * projection * float(art.get("ground_parallax", ground_parallax)) + impact.x - tile_w * 0.5)
	else:
		var parallax: Array = art.get("parallax", arena.stage3a.get("wangting_parallax", []))
		var factor := float(parallax[layer]) if layer < parallax.size() else 0.0
		var limit := float(art.get("pan_limit", stage.get("pan_limit", 1200.0)))
		var pan := clampf((stage_camera - stage_x) * factor, -limit, limit) * projection
		origin = frame.x * 0.5 - pan + roundf(impact.x * (0.5 if is_mid else 0.2)) - tile_w * 0.5
		if layer == 0:
			_draw_sky_fill(texture, destination, scale, top)
	_tile_row(texture, origin, tile_w, top, size.y * texel, 0.0, horizon, false, destination, scale)
	if not is_ground:
		return
	# Continue the opaque floor at the same sampling scale and tile phase.
	var strip := Rect2(0.0, anchor_row, size.x, size.y - anchor_row)
	var strip_h := strip.size.y * texel
	var bottom := top + size.y * texel
	var first := floori(-origin / tile_w)
	var last := floori((frame.x - origin) / tile_w)
	for row in ceili(maxf(0.0, frame.y - bottom) / strip_h):
		for column in range(first, last + 1):
			var target := Rect2(origin + column * tile_w, bottom + row * strip_h, tile_w, strip_h)
			draw_layer(texture, target, strip, destination, scale, posmod(column, 2) == 1, row % 2 == 0)

## far 上缘之上的天空渐变：下缘取 far 贴图首行均值（与贴图上缘无缝），向上渐深至屏幕顶端。
func _draw_sky_fill(texture: Texture2D, destination: Rect2, scale: Vector2, top: float) -> void:
	if top<=0.0:return
	var seam: Color=_sky_seam_color(texture)
	var crown: Color=seam.darkened(SKY_GRADIENT_DEPTH)
	var rect:=Rect2(destination.position,Vector2(destination.size.x,top*scale.y))
	arena.draw_polygon(
		PackedVector2Array([rect.position,Vector2(rect.end.x,rect.position.y),rect.end,Vector2(rect.position.x,rect.end.y)]),
		PackedColorArray([crown,crown,seam,seam]))

func _sky_seam_color(texture: Texture2D) -> Color:
	var id: int=texture.get_instance_id()
	if _sky_seam_colors.has(id):return _sky_seam_colors[id]
	var color:=Color(0.11,0.18,0.25)
	var image: Image=texture.get_image()
	if image!=null and not image.is_empty() and not image.is_compressed():
		var width: int=image.get_width()
		var step: int=maxi(1,width/64)
		var r:=0.0
		var g:=0.0
		var b:=0.0
		var samples:=0
		for x in range(0,width,step):
			var pixel: Color=image.get_pixel(x,0)
			r+=pixel.r
			g+=pixel.g
			b+=pixel.b
			samples+=1
		if samples>0:color=Color(r/samples,g/samples,b/samples,1.0)
	_sky_seam_colors[id]=color
	return color

## 镜像平铺一行：tile k 覆盖 [origin_x + k*w, origin_x + (k+1)*w]，奇数 tile 水平镜像 → 接缝两侧像素列相同，绝对无缝。
func _tile_row(texture, origin_x, tile_w, top, height, baseline, horizon, seam_split, destination, scale):
	if tile_w<=1.0:return
	var first=floori(-origin_x/tile_w)
	var last=floori((destination.size.x/scale.x-origin_x)/tile_w)
	var size=texture.get_size()
	for k in range(first,last+1):
		var left=origin_x+k*tile_w
		var right=origin_x+(k+1)*tile_w
		var world=Rect2(left,top,right-left,height)
		var mirror=posmod(k,2)==1
		if seam_split:
			# Lower the visible railing around the floor seam while preserving the floor tiles.
			var seam=size.y*baseline
			var upper=Rect2(world.position+Vector2(0,height*baseline*0.13),Vector2(world.size.x,height*baseline*0.87))
			var lower=Rect2(left,horizon,world.size.x,height*(1.0-baseline))
			draw_layer(texture,upper,Rect2(0,0,size.x,seam),destination,scale,mirror)
			draw_layer(texture,lower,Rect2(0,seam,size.x,size.y-seam),destination,scale,mirror)
		else:
			draw_layer(texture,world,Rect2(Vector2.ZERO,size),destination,scale,mirror)

func stage_anchor(stage) -> float:
	if stage.get("layers",{}).has("anchor_x"):return float(stage.layers.anchor_x)
	var left=float(stage.get("left",0.0))
	var right=float(stage.get("right",2047.0))
	return (left+right)*0.5 if right-left>=WIDE_STAGE_MIN else LEGACY_CENTER

func draw_layer(texture, world: Rect2, texture_rect: Rect2, destination: Rect2, scale: Vector2, mirror: bool = false, mirror_y: bool = false):
	var visible=world.intersection(Rect2(Vector2.ZERO,destination.size/scale))
	if not visible.has_area():return
	var ratio=texture_rect.size/world.size
	var source_x = texture_rect.end.x - (visible.end.x - world.position.x) * ratio.x if mirror else texture_rect.position.x + (visible.position.x - world.position.x) * ratio.x
	var source_y = texture_rect.end.y - (visible.end.y - world.position.y) * ratio.y if mirror_y else texture_rect.position.y + (visible.position.y - world.position.y) * ratio.y
	var target := Rect2(destination.position + visible.position * scale, visible.size * scale)
	var source := Rect2(Vector2(source_x, source_y), visible.size * ratio)
	if not mirror and not mirror_y:
		arena.draw_texture_rect_region(texture, target, source)
		return
	var origin := Vector2(target.end.x if mirror else target.position.x, target.end.y if mirror_y else target.position.y)
	arena.draw_set_transform(origin, 0, Vector2(-1 if mirror else 1, -1 if mirror_y else 1))
	arena.draw_texture_rect_region(texture, Rect2(Vector2.ZERO, target.size), source)
	arena.draw_set_transform(Vector2.ZERO)

## 版边图腾 E-vfx-stage-corner-totems（512×512，4×3=12 帧）：x 缺省 140 / 3060（stages.json 可覆盖），脚踩地平线，
## 随 ground 1:1 移动；右侧图腾水平镜像。图集缺失时静默跳过。只在宽幅舞台（或 layers.corner_totems 显式配置）绘制。
func draw_corner_totems(stage, destination: Rect2, stage_camera: float, ground: float, projection: float, shake_x: float = 0.0):
	var art=stage.get("layers",{})
	var config=art.get("corner_totems",null)
	if config==null:
		if float(stage.get("right",0.0))-float(stage.get("left",0.0))<WIDE_STAGE_MIN:return
		config={}
	if config is Dictionary and config.get("enabled",true)==false:return
	var sheet=_corner_totem_sheet()
	if sheet==null:return
	var xs=config.get("x",TOTEM_DEFAULTS.x)
	var cells=config.get("cells",TOTEM_DEFAULTS.cells.get(stage.get("id",""),[0]))
	if cells.is_empty():cells=[0]
	var frame_ticks=maxi(1,int(config.get("frame_ticks",TOTEM_DEFAULTS.frame_ticks)))
	var cell=int(cells[int(arena.tick/frame_ticks)%cells.size()])
	var grid_size=sheet.get_size()/Vector2(TOTEM_GRID)
	var region=Rect2(Vector2(cell%TOTEM_GRID.x,cell/TOTEM_GRID.x)*grid_size,grid_size)
	var height=float(config.get("world_height",TOTEM_DEFAULTS.world_height))*projection
	var width=height*grid_size.x/grid_size.y
	# foot_y 是地板线锁在 FLOOR_SCREEN_Y 时的脚底屏幕 y：按地板线相对偏移并随 projection 缩放，镜头抬升时图腾仍踩在地面上。
	var foot=ground+(float(config.get("foot_y",FLOOR_SCREEN_Y+float(config.get("sink",TOTEM_DEFAULTS.sink))))-FLOOR_SCREEN_Y)*projection
	for side in xs.size():
		var scale := Vector2.ONE * minf(1.0, destination.size.y / VIEW.y)
		var frame := destination.size / scale
		var sx=frame.x*0.5+(float(xs[side])-stage_camera)*projection+shake_x
		var world=Rect2(sx-width*0.5,foot-height,width,height)
		if world.intersects(Rect2(Vector2.ZERO,frame)):
			draw_layer(sheet,world,region,destination,scale,side%2==1)

func _corner_totem_sheet() -> Texture2D:
	if _totem_checked:return _totem_sheet
	_totem_checked=true
	for key in TOTEM_KEYS:
		var found=arena.pics.get(key)
		if found==null and arena.get("pixel_atlases") is Dictionary:
			var frames=arena.pixel_atlases.get(key,[])
			if frames is Array and not frames.is_empty() and frames[0] is AtlasTexture:found=frames[0].atlas
		if found is Texture2D and not VfxRenderer.is_stage5c_vfx_placeholder("E-vfx-stage-corner-totems",found):
			_totem_sheet=found
			return _totem_sheet
	if ResourceLoader.exists(TOTEM_PATH):
		var texture=load(TOTEM_PATH) as Texture2D
		if texture!=null and not VfxRenderer.is_stage5c_vfx_placeholder("E-vfx-stage-corner-totems",texture):
			_totem_sheet=texture
	return _totem_sheet
