extends RefCounted
## fate-v5 · 自然宽视野 BVN 镜头（近 0.78 / 远 0.68 · 26px 死区 + 临界阻尼弹簧 · 地板线锁 80% 屏高）
## 对外接口：update_camera / step_freeze_camera / set_theater_zoom_boost / decay_impact /
##   projection_scale / scr / draw_stage_layers / draw_layer / target_zoom_for_separation / stage_bounds。
## 镜头只写 arena.camera / arena.camera_y / arena.zoom_factor，不读写任何角色与判定状态。
## 舞台层约定（data/stages.json → layers）：keys=[far, mid, ground]，height ≥ 660，pan_limit=1200，
##   可选 ground_world_height（缺省取 height）、ground_parallax（缺省 1.0）、anchor_x（缺省舞台中心）、corner_totems。
## 缩放与阻尼常量同时暴露为同名实例变量，供 tools/qa-camera-isolation.gd 做三组极端参数隔离压测。

const LEGACY_CENTER := 1005.6
const VIEW := Vector2(800.0, 600.0)
const TICK := 1.0 / 60.0
const ZOOM_NEAR := 0.78
const ZOOM_FAR := 0.68
const ZOOM_SEP_START := 260.0
const ZOOM_SEP_SPAN := 800.0
const THEATER_BOOST_MAX := 1.15
const THEATER_BOOST_DAMP := 0.22
const THEATER_FOCUS_WEIGHT := 0.35
const DEADZONE_SCREEN := 26.0
const OMEGA_X := 12.0
const OMEGA_Z := 5.0
const OMEGA_Y := 10.0
const SCREEN_EDGE_PAD := 40.0
const ZOOM_STEP_MAX := 0.004
const FLOOR_SCREEN_Y := 480.0
const FLOOR_SCR_Y := 22.0
const SHAKE_MAX := 12.0
const TRAINING_ZOOMS := [0.0, 0.78, 0.73, 0.68]
const WIDE_STAGE_MIN := 2400.0
const MIN_BACKDROP_HEIGHT := 660.0
const GROUND_PARALLAX = 1.0
const TOTEM_KEYS := ["enhanced/E-vfx-stage-corner-totems", "E-vfx-stage-corner-totems", "stage5c/E-vfx-stage-corner-totems"]
const TOTEM_PATH := "res://assets/sprites/enhanced/E-vfx-stage-corner-totems.png"
const VfxRenderer = preload("res://scripts/battle/vfx_renderer.gd")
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

func _init(owner):
	arena=owner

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
	var zoom: Vector2=_spring(_base,_v_z,goal,omega_z)
	_base=zoom.x
	_v_z=zoom.y
	theater_zoom_boost=lerpf(theater_zoom_boost,_boost_goal,theater_boost_damp)
	_write_zoom()
	_update_camera_x(a,b)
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

## 写入缩放时按每 tick ≤ zoom_step_max 限速：弹簧在普通追踪下峰值步进约 0.0031，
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

## 连续缩放：sep ≤ 260 → 0.78，sep ≥ 1060 → 0.68，中间线性；无任何分段断崖。
func target_zoom_for_separation(sep: float) -> float:
	return clampf(lerpf(zoom_near,zoom_far,(sep-zoom_sep_start)/zoom_sep_span),minf(zoom_near,zoom_far),maxf(zoom_near,zoom_far))

func stage_bounds(index: int = -1) -> Array:
	var stage=arena.stage_data if index<0 else arena.stages[index]
	return [float(stage.get("left",0.0)),float(stage.get("right",2047.0))]

func decay_impact():
	arena.shake*=0.82

func projection_scale():
	return arena.zoom_factor

## 投影阶段对相机 x 取整（不回写模拟状态），整幅画面按整像素平移，杜绝亚像素漂浮。
func scr(x,y):
	var z: float=arena.zoom_factor
	return Vector2(400.0+(x-roundf(arena.camera))*z,float(arena.stage_data.ground)+(y-arena.camera_y-FLOOR_SCR_Y)*z)+_shake_offset()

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

## 先夹舞台边界（不露出 3200 以外），再保证两名角色离屏缘至少 SCREEN_EDGE_PAD 屏幕 px（角色优先）。
func _clamp_camera_x(a,b,z: float) -> void:
	var half: float=VIEW.x*0.5/z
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
	var reach: float=(VIEW.x*0.5-screen_edge_pad)/z
	arena.camera=clampf(arena.camera,a.x-reach,a.x+reach)
	arena.camera=clampf(arena.camera,b.x-reach,b.x+reach)

## 垂直：地板线锁 480 屏幕 px，仅跳高时上抬；投影式 G+(y-camera_y-22)*z 等价于 (world_y-top_world)*z。
func _update_camera_y(a,b) -> void:
	var z: float=maxf(arena.zoom_factor,0.01)
	var top_floor: float=_top_floor(z)
	var headroom: float=float(a.movement.actor_headroom_world)
	var goal: float=minf(0.0,minf(a.y,b.y)-headroom-screen_edge_pad/z-top_floor)
	var lift: Vector2=_spring(_lift,_v_lift,goal,omega_y)
	_lift=lift.x
	_v_lift=lift.y
	arena.camera_y=maxf(top_floor+_lift,_backdrop_top_world(z))-FLOOR_SCR_Y+float(arena.stage_data.ground)/z

func _top_floor(z: float) -> float:
	return FLOOR_SCR_Y-FLOOR_SCREEN_Y/z

## 背景层按固定屏幕高度贴在地平线上，其顶端对应的世界 y 与镜头无关；镜头不得越过它露出黑边。
func _backdrop_top_world(z: float) -> float:
	var layers: Dictionary=arena.stage_data.get("layers",{})
	var height: float=maxf(float(layers.get("height",MIN_BACKDROP_HEIGHT)),MIN_BACKDROP_HEIGHT)
	return FLOOR_SCR_Y-height*_stage_baseline(layers)/z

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
	return Vector2(sin(arena.trace_tick*9.5+arena.tick),cos(arena.tick*3.7))*arena.shake

## 舞台三层：far / mid 为背景视差层（高度恒 ≥ 660 满幅、不乘 projection、横向镜像平铺），
## ground 为 1:1 世界锁定层（parallax = 1.0、高度取 ground_world_height、与 scr() 同一套投影 → 脚底永不打滑）。
func draw_stage_layers(index, destination, stage_camera, ground, projection=1.0):
	var stage=arena.stages[index]
	var art=stage.layers
	if not art["keys"].all(func(key):return arena.pics.has(key)):return false
	var baseline=_stage_baseline(art)
	var parallax=art.get("parallax",arena.stage3a.get("wangting_parallax",[]))
	var scale=destination.size/VIEW
	var anchor=stage_anchor(stage)
	var live=is_equal_approx(float(stage_camera),float(arena.camera)) and is_equal_approx(float(projection),float(arena.zoom_factor))
	var shake_x=_shake_offset().x if live else 0.0
	var camera_x=anchor if is_equal_approx(float(stage_camera),LEGACY_CENTER) else roundf(float(stage_camera))
	var ground_index=int(art.get("ground_index",art["keys"].size()-1))
	var pan_limit=float(art.get("pan_limit",stage.get("pan_limit",1200.0)))
	for layer_index in art["keys"].size():
		var texture=arena.pics[art["keys"][layer_index]]
		var aspect=float(texture.get_width())/float(texture.get_height())
		if layer_index==ground_index:
			draw_corner_totems(stage,destination,camera_x,float(ground),float(projection),shake_x)
			var horizon=float(ground)
			var locked=float(art.get("ground_world_height",art.height))*float(projection)
			var tile_w=locked*aspect
			var height=maxf(locked,(VIEW.y+SHAKE_MAX-horizon)/maxf(1.0-baseline,0.01))
			var origin_x=roundf(400.0+(anchor-camera_x)*float(projection)*float(art.get("ground_parallax",GROUND_PARALLAX))+shake_x-tile_w*0.5)
			var seam_split=stage.id=="wangting"
			_tile_row(texture,origin_x,tile_w,horizon-height*baseline,height,baseline,horizon,seam_split,destination,scale)
		else:
			var horizon=float(stage.ground)
			var height=maxf(maxf(float(art.height),MIN_BACKDROP_HEIGHT),maxf((horizon+1.0)/baseline,(VIEW.y+1.0-horizon)/(1.0-baseline)))
			var tile_w=height*aspect
			var factor=float(parallax[layer_index]) if layer_index<parallax.size() else 0.0
			var pan=clampf((float(stage_camera)-anchor)*factor,-pan_limit,pan_limit)*float(projection)
			if layer_index>0 and layer_index<ground_index:
				# 中景柱列随镜头拉远温和缩小（以地平线为锚点整体缩放）；顶部露出的部分由 far 天空层无缝承接。
				var mid_scale: float=clampf(lerpf(1.0,float(projection)/maxf(zoom_near,0.01),0.75),0.86,1.04)
				var mid_height: float=maxf(height*mid_scale,(VIEW.y+SHAKE_MAX-horizon)/(1.0-baseline))
				var mid_tile_w=mid_height*aspect
				_tile_row(texture,400.0-pan-mid_tile_w*0.5,mid_tile_w,horizon-mid_height*baseline,mid_height,baseline,horizon,false,destination,scale)
				continue
			_tile_row(texture,400.0-pan-tile_w*0.5,tile_w,horizon-height*baseline,height,baseline,horizon,false,destination,scale)
	return true

## 镜像平铺一行：tile k 覆盖 [origin_x + k*w, origin_x + (k+1)*w]，奇数 tile 水平镜像 → 接缝两侧像素列相同，绝对无缝。
func _tile_row(texture, origin_x, tile_w, top, height, baseline, horizon, seam_split, destination, scale):
	if tile_w<=1.0:return
	var first=floori(-origin_x/tile_w)
	var last=floori((VIEW.x-origin_x)/tile_w)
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

func draw_layer(texture, world: Rect2, texture_rect: Rect2, destination: Rect2, scale: Vector2, mirror: bool = false):
	var visible=world.intersection(Rect2(Vector2.ZERO,VIEW))
	if not visible.has_area():return
	var ratio=texture_rect.size/world.size
	var source_y=texture_rect.position.y+(visible.position.y-world.position.y)*ratio.y
	var target=Rect2(destination.position+visible.position*scale,visible.size*scale)
	if not mirror:
		var source=Rect2(Vector2(texture_rect.position.x+(visible.position.x-world.position.x)*ratio.x,source_y),visible.size*ratio)
		arena.draw_texture_rect_region(texture,target,source)
		return
	var source_x=texture_rect.end.x-(visible.end.x-world.position.x)*ratio.x
	arena.draw_set_transform(Vector2(target.end.x,target.position.y),0,Vector2(-1,1))
	arena.draw_texture_rect_region(texture,Rect2(Vector2.ZERO,target.size),Rect2(Vector2(source_x,source_y),visible.size*ratio))
	arena.draw_set_transform(Vector2.ZERO)

## 版边图腾 E-vfx-stage-corner-totems（512×512，4×3=12 帧）：x=140 / x=3060，脚踩地平线，随 ground 1:1 移动；
## 右侧图腾水平镜像。图集缺失时静默跳过。只在宽幅舞台（或 layers.corner_totems 显式配置）绘制。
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
	var foot=ground+float(config.get("sink",TOTEM_DEFAULTS.sink))*projection
	for side in xs.size():
		var sx=400.0+(float(xs[side])-stage_camera)*projection+shake_x
		var world=Rect2(sx-width*0.5,foot-height,width,height)
		if world.intersects(Rect2(Vector2.ZERO,VIEW)):
			draw_layer(sheet,world,region,destination,destination.size/VIEW,side%2==1)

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
