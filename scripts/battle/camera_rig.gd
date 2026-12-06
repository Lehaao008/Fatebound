extends RefCounted
## fate-v5 · Stage5C BVN 宽幅镜头（3200px 无缝舞台 · 1:1 地板像素锁 · 连续阻尼缩放 · 剧场聚焦）
## 对外接口与 Stage5B 完全兼容：update_camera / update_replay_camera / decay_impact / projection_scale /
##   scr / draw_stage_layers / draw_layer / screen_ceiling 签名不变。
## 新增（全部可选）：
##   set_theater_zoom_boost(boost, focus_x=NAN)  —— CombatTheater.step_theater().camera_zoom_boost（1.0..1.04）
##   step_freeze_camera()                         —— 顿帧 / 暗屏定格期间每 tick 调用，只推进聚焦缩放，不动人物
##   target_zoom_for_separation(sep)              —— 连续缩放曲线 [0.85, 0.94]，520px 处零断崖
##   max_fighter_separation()                     —— 当前缩放下两人允许的最大间距（屏幕牵引）
##   stage_bounds(index=-1)                       —— [left, right]
## 舞台层约定（data/stages.json → layers）：keys=[far, mid, ground]，height ≥ 660，pan_limit=1200，
##   可选 ground_parallax（缺省 1.0）、anchor_x（缺省舞台中心；旧 2047 舞台为 1005.6）、corner_totems。

const LEGACY_CENTER := 1005.6
const VIEW := Vector2(800.0, 600.0)
const ZOOM_NEAR := 0.94
const ZOOM_FAR := 0.85
const ZOOM_SEP_START := 260.0
const ZOOM_SEP_SPAN := 860.0
const ZOOM_DAMP := 0.06
const THEATER_BOOST_MAX := 1.04
const THEATER_BOOST_DAMP := 0.22
const THEATER_FOCUS_WEIGHT := 0.35
const CAMERA_FOLLOW := 0.16
const FIGHTER_MARGIN_SCREEN := 350.0
const SCREEN_EDGE_PAD := 40.0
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
var screen_leash := false
var theater_zoom_boost := 1.0
var _boost_goal := 1.0
var _focus_x := NAN
var _totem_sheet: Texture2D
var _totem_checked := false
var _prev_x := [NAN, NAN]

func _init(owner):
	arena=owner

func update_camera():
	var a=arena.fighters[0]
	var b=arena.fighters[1]
	if arena.legacy_replay_rules>0:
		update_replay_camera(a,b)
		return
	var sep=absf(a.x-b.x)
	_read_theater_goal()
	if arena.training and arena.training_camera>0:
		arena.zoom_factor=[1.0,0.92,0.88,0.72][arena.training_camera]
		theater_zoom_boost=1.0
		arena.shake=0.0
	elif a.movement.get("stage5c",false):
		var base=arena.zoom_factor/maxf(theater_zoom_boost,0.001)
		var target=target_zoom_for_separation(sep)
		base=lerpf(base,target,ZOOM_DAMP)
		if absf(base-target)<0.0002:base=target
		theater_zoom_boost=lerpf(theater_zoom_boost,_boost_goal,THEATER_BOOST_DAMP)
		arena.zoom_factor=base*theater_zoom_boost
		if screen_leash and _wide_stage():_apply_screen_leash(a,b)
	else:
		if a.movement.get("stage5a",false) and sep<=520.0:
			arena.zoom_factor=0.94
		else:
			var zoom_start=520.0 if a.movement.get("stage5a",false) else 460.0
			var goal=minf(maxf(0.72,0.94-maxf(0,sep-zoom_start)*0.00023),635.0/maxf(635.0,sep))
			arena.zoom_factor=lerpf(arena.zoom_factor,goal,0.04)
	var midpoint=(a.x+b.x)*0.5
	if not is_nan(_focus_x):midpoint=lerpf(midpoint,_focus_x,THEATER_FOCUS_WEIGHT*_boost_progress())
	arena.camera=lerpf(arena.camera,midpoint,CAMERA_FOLLOW)
	_clamp_camera_x(a,b,midpoint)
	var border=178.0 if arena.training else float(a.movement.screen_top)
	var headroom=float(a.movement.actor_headroom_world)
	var top=minf(a.y,b.y)-headroom+(arena.stage_data.ground-border)/arena.zoom_factor
	arena.camera_y=clampf(top,-520.0,0.0)
	_prev_x=[a.x,b.x]

## 顿帧 / 暗屏定格期间（arena 的 freeze_ticks 分支）调用：只推进剧场聚焦缩放，人物、相机 x/y 不动。
func step_freeze_camera():
	if arena.legacy_replay_rules>0 or (arena.training and arena.training_camera>0):return
	_read_theater_goal()
	var base=arena.zoom_factor/maxf(theater_zoom_boost,0.001)
	theater_zoom_boost=lerpf(theater_zoom_boost,_boost_goal,THEATER_BOOST_DAMP)
	arena.zoom_factor=base*theater_zoom_boost

## CombatTheater.step_theater().camera_zoom_boost → 1.0..1.04；focus_x（可选）= 施法者世界 x。
func set_theater_zoom_boost(boost: float, focus_x: float = NAN):
	_boost_goal=clampf(boost,1.0,THEATER_BOOST_MAX)
	_focus_x=focus_x if _boost_goal>1.0001 else NAN

## 连续缩放：sep ≤ 260 → 0.94，sep ≥ 1120 → 0.85，中间线性；无任何分段断崖。
func target_zoom_for_separation(sep: float) -> float:
	return clampf(lerpf(ZOOM_NEAR,ZOOM_FAR,(sep-ZOOM_SEP_START)/ZOOM_SEP_SPAN),ZOOM_FAR,ZOOM_NEAR)

func max_fighter_separation() -> float:
	return (VIEW.x-2.0*SCREEN_EDGE_PAD)/maxf(arena.zoom_factor,0.01)

func stage_bounds(index: int = -1) -> Array:
	var stage=arena.stage_data if index<0 else arena.stages[index]
	return [float(stage.get("left",0.0)),float(stage.get("right",2047.0))]

func _wide_stage() -> bool:
	var bounds=stage_bounds()
	return bounds[1]-bounds[0]>=WIDE_STAGE_MIN

func _read_theater_goal():
	set_theater_zoom_boost(float(arena.theater_state.get("camera_zoom_boost",1.0)),
		float(arena.theater_state.get("focus_x",NAN)))

func _boost_progress() -> float:
	return clampf((theater_zoom_boost-1.0)/(THEATER_BOOST_MAX-1.0),0.0,1.0)

## BVN 屏幕牵引：两人间距不超过一屏。谁在往外跑谁被拦住；都没动（被击退等）则对半分摊。
func _apply_screen_leash(a,b):
	var limit=max_fighter_separation()
	var sep=absf(a.x-b.x)
	if sep<=limit:return
	var excess=sep-limit
	var left=a if a.x<=b.x else b
	var right=b if left==a else a
	var li=0 if left==a else 1
	var ri=1-li
	var away_left=maxf(0.0,float(_prev_x[li])-left.x) if not is_nan(float(_prev_x[li])) else 0.0
	var away_right=maxf(0.0,right.x-float(_prev_x[ri])) if not is_nan(float(_prev_x[ri])) else 0.0
	var total=away_left+away_right
	var share_left=0.5 if total<=0.0001 else away_left/total
	left.x+=excess*share_left
	right.x-=excess*(1.0-share_left)

## 先夹舞台边界（不露出 3200 以外），再保证两名角色都在画面内（角色优先）。
func _clamp_camera_x(a,b,midpoint):
	var half=VIEW.x*0.5/arena.zoom_factor
	var bounds=stage_bounds()
	if bounds[1]-bounds[0]>2.0*half:
		arena.camera=clampf(arena.camera,bounds[0]+half,bounds[1]-half)
	var margin=FIGHTER_MARGIN_SCREEN/arena.zoom_factor
	var low=maxf(a.x,b.x)-margin
	var high=minf(a.x,b.x)+margin
	arena.camera=clampf(arena.camera,low,high) if low<=high else midpoint

func update_replay_camera(a,b):
	if arena.training and arena.training_camera>0:
		arena.camera_y=0.0
		arena.zoom_factor=[1.0,0.92,0.88,0.72][arena.training_camera]
		arena.shake=0.0
		return
	var width=absf(a.x-b.x)
	var height=absf(a.y-b.y)
	var fit=minf(635.0/maxf(635,width),286.0/maxf(286,height))
	var normal_zoom=lerpf(0.96,0.84,clampf((width-100.0)/620.0,0,1))
	var goal=minf(normal_zoom,fit) if arena.legacy_replay_rules==8 else fit
	arena.zoom_factor=minf(goal,lerpf(arena.zoom_factor,goal,0.08))
	arena.camera=lerpf(arena.camera,(a.x+b.x)*0.5,0.16)
	arena.camera=clampf(arena.camera,maxf(a.x,b.x)-350.0/arena.zoom_factor,minf(a.x,b.x)+350.0/arena.zoom_factor)
	arena.camera_y=clampf(minf(a.y,b.y)+280.0/arena.zoom_factor,-260,0)
	for f in arena.fighters:
		var limit=maxf(f.world_top,screen_ceiling(f))
		if f.y<limit:
			f.y=limit
			f.vy=maxf(0,f.vy)

func decay_impact():
	arena.shake*=0.82

func projection_scale():
	return arena.zoom_factor

func scr(x,y):
	var point=Vector2(400+(x-arena.camera)*arena.zoom_factor,arena.stage_data.ground+(y-arena.camera_y-22)*arena.zoom_factor)
	return point+Vector2(sin(arena.trace_tick*9.5+arena.tick),cos(arena.tick*3.7))*arena.shake

## 舞台三层：far / mid 为背景视差层（高度恒 ≥ 660 满幅、不乘 projection、横向镜像平铺），
## ground 为 1:1 世界锁定层（parallax = 1.0、宽度随 projection 缩放、与 scr() 同一套投影 → 脚底永不打滑）。
func draw_stage_layers(index, destination, stage_camera, ground, projection=1.0):
	var stage=arena.stages[index]
	var art=stage.layers
	if not art["keys"].all(func(key):return arena.pics.has(key)):return false
	var baseline=float(art.get("baseline",arena.stage3a.wangting_ground_baseline_fraction))
	var parallax=art.get("parallax",arena.stage3a.wangting_parallax)
	var scale=destination.size/VIEW
	var anchor=stage_anchor(stage)
	if is_equal_approx(float(stage_camera),LEGACY_CENTER):stage_camera=anchor
	var live=is_equal_approx(float(stage_camera),float(arena.camera)) and is_equal_approx(float(projection),float(arena.zoom_factor))
	var shake_x=scr(arena.camera,22).x-400.0 if live else 0.0
	var ground_index=int(art.get("ground_index",art["keys"].size()-1))
	var pan_limit=float(art.get("pan_limit",stage.get("pan_limit",1200.0)))
	for layer_index in art["keys"].size():
		var texture=arena.pics[art["keys"][layer_index]]
		var aspect=float(texture.get_width())/float(texture.get_height())
		if layer_index==ground_index:
			draw_corner_totems(stage,destination,float(stage_camera),float(ground),float(projection),shake_x)
			var horizon=float(ground)
			var locked=float(art.height)*float(projection)
			var tile_w=locked*aspect
			var height=maxf(locked,(601.0-horizon)/maxf(1.0-baseline,0.01))
			var origin_x=400.0+(anchor-float(stage_camera))*float(projection)*float(art.get("ground_parallax",GROUND_PARALLAX))+shake_x-tile_w*0.5
			var seam_split=stage.id=="wangting"
			_tile_row(texture,origin_x,tile_w,horizon-height*baseline,height,baseline,horizon,seam_split,destination,scale)
		else:
			var horizon=float(stage.ground)
			var height=maxf(maxf(float(art.height),MIN_BACKDROP_HEIGHT),maxf((horizon+1.0)/baseline,(601.0-horizon)/(1.0-baseline)))
			var tile_w=height*aspect
			var factor=float(parallax[layer_index]) if layer_index<parallax.size() else 0.0
			var pan=clampf((float(stage_camera)-anchor)*factor,-pan_limit,pan_limit)*float(projection)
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

func screen_ceiling(f):
	var rules=f.movement
	var border=float(rules.screen_top)
	if arena.training:border=178.0
	return (border-arena.stage_data.ground)/arena.zoom_factor+arena.camera_y+float(rules.actor_headroom_world)
