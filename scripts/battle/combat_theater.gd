class_name CombatTheater
extends RefCounted
## fate-v5 · Stage5C BVN 打击剧场：暗屏定格（BlackBackView）· 拼刀 / 对波震荡 · 破防槽 · 版边弹墙
## 纯整数 tick 驱动、无随机数 → 回放确定。arena 侧对接（全部可选，缺失时不影响旧流程）：
##   var theater := CombatTheater.new()
##   # 100 气 I/WI/KI → tier 1；300 气 SI → tier 2
##   var r := theater.trigger_super_freeze("p%d:%s" % [side + 1, a.profile_id], 2, "【杀招 · 万我大手印】")
##   freeze_ticks = maxi(freeze_ticks, r.freeze_ticks)
##   # 每个战斗 tick（resolve_strike 之前）：
##   var c := theater.check_clash(fighters[0], fighters[1], normal_box(fighters[0]), normal_box(fighters[1]))
##   if c.clashed: freeze_ticks = maxi(freeze_ticks, c.freeze_ticks); plugins.vfx.on_clash(c)  # E-vfx-clash-shockwave
##   # 每个渲染 tick（含 freeze 分支）：
##   var t := theater.step_theater(); camera_rig.set_theater_zoom_boost(t.camera_zoom_boost, t.focus_x); camera_rig.step_freeze_camera()
##   # _draw：theater.draw_front() 绘制暗幕、斜切和书法牌，立绘由 VFX 渲染器独立绘制。

const SUPER_TIERS := {
	1: {"freeze_ticks": 28, "dim_alpha": 0.65, "zoom_boost": 1.02, "crimson": 0.55, "label": "tactical"},
	2: {"freeze_ticks": 46, "dim_alpha": 0.84, "zoom_boost": 1.04, "crimson": 1.0, "label": "cinema"},
}
const CUTIN_PALETTES := {
	"frost": [Color("#101D33"), Color("#287FA9"), Color("#A0ECFF"), Color("#F0FFFF")],
	"dragon": [Color("#1A122B"), Color("#7545A7"), Color("#EEC272"), Color("#FFF3CD")],
	"river": [Color("#10231E"), Color("#277F65"), Color("#A6E8BD"), Color("#F0FFEE")],
}
const DEFAULT_CUTIN_PALETTE := [Color("#0A0B12"), Color("#B3121E"), Color("#FFD98A"), Color("#FFF6E8")]
const DIM_IN_TICKS := 4
const DIM_OUT_TICKS := 6
const SLASH_TICKS := 10
const SLASH_THIN_TICKS := 14
const SLASH_REST_WIDTH := 0.35
const BANNER_IN_TICKS := 8
const CLASH_FREEZE := 10
const CLASH_PUSHBACK := 96.0
const CLASH_PUSH_TICKS := 8
const CLASH_QI := 24.0
const CLASH_WINDOW := 3
const CLASH_COOLDOWN := 18
const CLASH_SLOTS := ["U", "SU", "WU", "KU", "招1", "招2", "招3", "跳招"]
const QI_MAX := 300.0
const GUARD_MAX := 100.0
const GUARD_REGEN_DELAY := 60
const GUARD_REGEN_RATE := 0.8
const GUARD_CRUSH_STUN := 42
const GUARD_DRAIN := {"light": 6.0, "mid": 10.0, "heavy": 16.0, "launch": 18.0, "break": 24.0, "super": 28.0, "slam_heavy": 30.0, "clash": 0.0}
const WALL_LEFT := 120.0
const WALL_RIGHT := 3080.0
const WALL_BOUNCE_MIN_KB := 22.0
const WALL_BOUNCE_VX := 8.0
const WALL_BOUNCE_VY := -15.0
const INK := Color("#0A0B12")
const CRIMSON := Color("#B3121E")
const BANNER_GOLD := Color("#F4D37A")
const SLASH_SHADER_PATH := "res://shaders/bvn_cutin_slash.gdshader"
const UI_THEME_TOKENS_PATH := "res://scripts/ui/ui_theme_tokens.gd"
const SLASH_Z := 90
const BANNER_Z := 92
const BANNER_PADDING := 96.0
const VFX_CLASH := "E-vfx-clash-shockwave"
const VFX_GUARD_CRUSH := "E-vfx-guard-crush"
const VFX_WALL_BOUNCE := "E-vfx-wall-bounce-crack"

var guard_meter: Dictionary = {}          # fighter_id -> float（0..100）
var wall_bounce_used: Dictionary = {}     # fighter_id -> bool（每套连段 1 次）
var _guard_idle: Dictionary = {}
var _freeze := {}
var _clash := {}
var _clash_cooldown := 0
var _active_start: Dictionary = {}        # fighter key -> [move_key, start_clock]
var _pushes: Dictionary = {}              # fighter key -> [direction, ticks_done]
var _clock := 0
var _last := {}
var _slash_material: ShaderMaterial
var _dim_item := RID()
var _slash_item := RID()
var _banner_item := RID()
var _parent_item := RID()
var _font: Font                           # RS 画布只记录字形纹理 RID：字体对象必须活过本帧渲染，故缓存
var _theme_title_font_checked := false
var _theme_title_font: Font


func _notification(what):
	if what == NOTIFICATION_PREDELETE:
		for item in [_dim_item, _slash_item, _banner_item]:
			if item.is_valid():
				RenderingServer.free_rid(item)


func reset() -> void:
	guard_meter.clear()
	wall_bounce_used.clear()
	_guard_idle.clear()
	_freeze = {}
	_clash = {}
	_clash_cooldown = 0
	_active_start.clear()
	_pushes.clear()
	_clock = 0
	_last = {}


# ---------------------------------------------------------------- 暗屏定格 BlackBackView

## tier 1 = 100 气 I / WI / KI：28t · 65% 暗屏 · 1.02x；tier 2 = 300 气 SI：46t · 84% 暗屏 · 1.04x + HQ 立绘。
## caster_id 使用 "p1:fy" / "p2:lg2"，分别提供镜像方向与立绘形态。
func trigger_super_freeze(caster_id: String, tier: int, title: String, style: String = "") -> Dictionary:
	var t := clampi(tier, 1, 2)
	var spec: Dictionary = SUPER_TIERS[t]
	if not _freeze.is_empty() and int(_freeze.tier) > t and int(_freeze.left) > 0:
		return _freeze_result()
	_freeze = {
		"tier": t,
		"caster_id": caster_id,
		"total": int(spec.freeze_ticks),
		"left": int(spec.freeze_ticks),
		"dim_alpha": float(spec.dim_alpha) if style.is_empty() else 0.58,
		"palette": CUTIN_PALETTES.get(style, DEFAULT_CUTIN_PALETTE),
		"zoom_boost": float(spec.zoom_boost),
		"crimson": float(spec.crimson),
		"title": format_banner(title),
		"side": banner_side_for(caster_id),
		"cutin_key": cutin_key_for(caster_id) if t == 2 else "",
		"focus_x": NAN,
	}
	return _freeze_result()


## 可选：给定施法者世界 x，镜头 1.04x 时向施法者偏移聚焦。
func set_freeze_focus(world_x: float) -> void:
	if not _freeze.is_empty():
		_freeze.focus_x = world_x


func trigger_clash(point: Vector2) -> void:
	_clash = {"left": CLASH_FREEZE, "point": point}
	_clash_cooldown = CLASH_COOLDOWN

func is_freezing() -> bool:
	return is_freeze_active() or not _clash.is_empty()

func is_freeze_active() -> bool:
	return not _freeze.is_empty() and int(_freeze.left) > 0


static func format_banner(title: String) -> String:
	var s := title.strip_edges()
	if s == "":
		return ""
	if s.begins_with("【"):
		return s
	return "【杀招 · %s】" % s


static func banner_side_for(caster_id: String) -> String:
	var id := caster_id.to_lower()
	for tag in ["p2", "2p", "right", "side1", "cpu"]:
		if id.begins_with(tag) or id.contains(tag + ":"):
			return "right"
	if id == "1" or id.begins_with("1:"):
		return "right"
	return "left"


static func cutin_key_for(caster_id: String) -> String:
	var profile_id := caster_id.get_slice(":", 1)
	var registry = preload("res://scripts/fighter_manifest/fighter_registry.gd").shared()
	var manifest = registry.get_manifest_for_profile(profile_id)
	if manifest != null:
		return str(manifest.get_art_config(profile_id).get("cutin", ""))
	return ""

func _freeze_result() -> Dictionary:
	return {
		"freeze_ticks": int(_freeze.left),
		"dim_alpha": float(_freeze.dim_alpha),
		"zoom_boost": float(_freeze.zoom_boost),
		"tier": int(_freeze.tier),
		"caster_id": str(_freeze.caster_id),
		"banner_text": str(_freeze.title),
		"banner_side": str(_freeze.side),
		"cutin_key": str(_freeze.cutin_key),
		"sfx": "super_freeze",
		"vfx": "BlackBackView",
	}


## 每个渲染 tick 调用一次（含 arena freeze 分支）。返回剧场状态，供镜头 / HUD / shader 使用。
func step_theater() -> Dictionary:
	_clock += 1
	if _clash_cooldown > 0:
		_clash_cooldown -= 1
	var out := {
		"freeze_active": false, "duration": 0, "age": 0, "dim_alpha": 0.0, "banner_text": "", "banner_side": "left",
		"camera_zoom_boost": 1.0, "focus_x": NAN, "freeze_left": 0, "freeze_total": 0, "tier": 0,
		"banner_alpha": 0.0, "banner_slide": 0.0, "slash_progress": 0.0, "slash_alpha": 0.0, "slash_width": 1.0,
		"crimson": 0.0, "cutin_key": "", "caster_id": "",
		"clash_active": false, "clash_left": 0, "clash_point": Vector2.ZERO, "clash_ring": 0.0,
	}
	if not _freeze.is_empty():
		var total := int(_freeze.total)
		var left := int(_freeze.left)
		var age := total - left
		var env := _envelope(age, left)
		out.freeze_active = true
		out.freeze_left = left
		out.duration = total
		out.age = age
		out.freeze_total = total
		out.tier = int(_freeze.tier)
		out.dim_alpha = float(_freeze.dim_alpha) * env
		out["palette"] = _freeze.palette
		out.camera_zoom_boost = lerpf(1.0, float(_freeze.zoom_boost), env)
		out.focus_x = _freeze.focus_x
		out.banner_text = str(_freeze.title)
		out.banner_side = str(_freeze.side)
		out.banner_slide = _ease_out(clampf(float(age + 1) / float(BANNER_IN_TICKS), 0.0, 1.0))
		out.banner_alpha = env
		out.slash_progress = _ease_out(clampf(float(age + 1) / float(SLASH_TICKS), 0.0, 1.0))
		out.slash_alpha = env
		out.slash_width = lerpf(1.0, SLASH_REST_WIDTH, clampf(float(age - SLASH_TICKS) / float(SLASH_THIN_TICKS), 0.0, 1.0))
		out.crimson = float(_freeze.crimson) * env
		out.cutin_key = str(_freeze.cutin_key)
		out.caster_id = str(_freeze.caster_id)
		_freeze.left = left - 1
		if int(_freeze.left) <= 0:
			_freeze = {}
	if not _clash.is_empty():
		var cl := int(_clash.left)
		out.clash_active = true
		out.freeze_active = true
		out.duration = CLASH_FREEZE
		out.age = CLASH_FREEZE - cl
		out.clash_left = cl
		out.clash_point = _clash.point
		out.clash_ring = 1.0 - float(cl) / float(CLASH_FREEZE)
		_clash.left = cl - 1
		if int(_clash.left) <= 0:
			_clash = {}
	_last = out
	return out


func last_state() -> Dictionary:
	return _last


static func _envelope(age: int, left: int) -> float:
	var k_in := clampf(float(age + 1) / float(DIM_IN_TICKS), 0.0, 1.0)
	var k_out := clampf(float(left) / float(DIM_OUT_TICKS), 0.0, 1.0)
	return minf(k_in, k_out)


static func _ease_out(k: float) -> float:
	return 1.0 - (1.0 - k) * (1.0 - k)


# ---------------------------------------------------------------- 拼刀 / 对波

## p1 / p2 为 fighter（Object）或 projectile（Dictionary，需含 side）。p*_box 为当前攻击判定框（无判定 = 空 Rect2）。
## 近战：双方判定框重叠且两段判定起始相差 ≤ 3 tick → 拼刀；飞行道具：两枚不同阵营的 U 系弹道相撞 → 对波（双双消散）。
## 结果：10t 共享顿帧、双方各被推开 96px（8 tick 缓出，自动在后续 check_clash 调用中施加）、双方 +12 气。
## apply = false 时只判定不改动任何对象（AI / 预测用）。
func check_clash(p1, p2, p1_box: Rect2, p2_box: Rect2, apply: bool = true) -> Dictionary:
	var none := {"clashed": false, "x": 0.0, "y": 0.0}
	if p1 == null or p2 == null:
		return none
	var projectile := p1 is Dictionary and p2 is Dictionary
	if apply and not projectile:
		_apply_push(p1)
		_apply_push(p2)
	var k1 := _key(p1)
	var k2 := _key(p2)
	var clock := _combat_clock(p1)
	if not projectile:
		_track_active(k1, p1, p1_box, clock)
		_track_active(k2, p2, p2_box, clock)
	if not p1_box.has_area() or not p2_box.has_area() or not p1_box.intersects(p2_box):
		return none
	if projectile:
		if int(p1.get("side", -1)) == int(p2.get("side", -2)) or not (_clashable_shot(p1) and _clashable_shot(p2)):
			return none
		if bool(p1.get("clashed", false)) or bool(p2.get("clashed", false)):
			return none
	else:
		if _clash_cooldown > 0 or not _active_start.has(k1) or not _active_start.has(k2):
			return none
		if absi(int(_active_start[k1][1]) - int(_active_start[k2][1])) > CLASH_WINDOW:
			return none
	var mid := p1_box.intersection(p2_box).get_center()
	var x1 := _num(p1, "x", p1_box.get_center().x)
	var x2 := _num(p2, "x", p2_box.get_center().x)
	var dir1 := -1.0 if x1 < x2 or (is_equal_approx(x1, x2) and k1 < k2) else 1.0
	var result := {
		"clashed": true, "point": mid, "x": mid.x, "y": mid.y, "projectile": projectile,
		"freeze_ticks": CLASH_FREEZE, "pushback": CLASH_PUSHBACK, "qi_gain": CLASH_QI,
		"p1_push": dir1 * CLASH_PUSHBACK, "p2_push": -dir1 * CLASH_PUSHBACK,
		"hit_tier": "clash", "vfx": VFX_CLASH, "sfx": "clash",
	}
	if not apply:
		return result
	_clash = {"left": CLASH_FREEZE, "point": Vector2(mid.x, mid.y)}
	_clash_cooldown = CLASH_COOLDOWN
	if projectile:
		for shot in [p1, p2]:
			shot["clashed"] = true
			shot["life"] = 0
	else:
		_pushes[k1] = [dir1, 0]
		_pushes[k2] = [-dir1, 0]
		_add_qi(p1, CLASH_QI)
		_add_qi(p2, CLASH_QI)
	return result


func _clashable_shot(shot: Dictionary) -> bool:
	if bool(shot.get("assist", false)):
		return false
	var def = shot.get("def", {})
	var slot := str(def.get("slot", "")) if def is Dictionary else ""
	return slot == "" or slot in CLASH_SLOTS


func _track_active(key: String, f, box: Rect2, clock: int) -> void:
	if not box.has_area():
		_active_start.erase(key)
		return
	var move_key := "%s#%s" % [str(_prop(f, "action", "")), str(_prop(f, "cast_serial", 0))]
	if not _active_start.has(key) or str(_active_start[key][0]) != move_key:
		_active_start[key] = [move_key, clock]


## 推开：96px 按 8,7,…,1 权重缓出分 8 tick 施加，夹在 left_edge / right_edge 内。
func _apply_push(f) -> void:
	var key := _key(f)
	if not _pushes.has(key):
		return
	var entry: Array = _pushes[key]
	var done := int(entry[1])
	var weight := float(CLASH_PUSH_TICKS - done) / float(CLASH_PUSH_TICKS * (CLASH_PUSH_TICKS + 1) / 2)
	var nx: float = _num(f, "x", 0.0) + float(entry[0]) * CLASH_PUSHBACK * weight
	nx = clampf(nx, _num(f, "left_edge", -INF), _num(f, "right_edge", INF))
	_set_prop(f, "x", nx)
	entry[1] = done + 1
	if done + 1 >= CLASH_PUSH_TICKS:
		_pushes.erase(key)


func pending_push(fighter) -> float:
	var key := _key(fighter)
	if not _pushes.has(key):
		return 0.0
	var done := int(_pushes[key][1])
	var rest := 0.0
	for i in range(done, CLASH_PUSH_TICKS):
		rest += float(CLASH_PUSH_TICKS - i)
	return float(_pushes[key][0]) * CLASH_PUSHBACK * rest / float(CLASH_PUSH_TICKS * (CLASH_PUSH_TICKS + 1) / 2)


func _add_qi(f, amount: float) -> void:
	if f is Object and "qi" in f:
		f.qi = minf(QI_MAX, float(f.qi) + amount)


func _combat_clock(f) -> int:
	var t = _prop(f, "tick", null)
	return int(t) if t != null else _clock


func _key(p) -> String:
	if p is Dictionary:
		return "shot:%s:%s" % [str(p.get("side", -1)), str(p.get("id", ""))]
	if p is Object:
		return "f:%d" % p.get_instance_id()
	return str(p)


static func _prop(o, name: String, fallback):
	if o is Dictionary:
		return o.get(name, fallback)
	if o is Object and name in o:
		return o.get(name)
	return fallback


static func _num(o, name: String, fallback: float) -> float:
	var v = _prop(o, name, null)
	return float(v) if (v is float or v is int) else fallback


static func _set_prop(o, name: String, value) -> void:
	if o is Dictionary:
		o[name] = value
	elif o is Object:
		o.set(name, value)


# ---------------------------------------------------------------- 破防槽

## 每次防御命中调用：按档位扣槽（或显式 drain）。槽空 → 破防：42t 硬直 + E-vfx-guard-crush，槽归零后按常规回复。
func on_guard_hit(fighter_id: String, tier_name: String = "mid", drain: float = -1.0) -> Dictionary:
	var amount := drain if drain >= 0.0 else float(GUARD_DRAIN.get(tier_name, GUARD_DRAIN["mid"]))
	var meter := maxf(0.0, get_guard_meter(fighter_id) - amount)
	_guard_idle[fighter_id] = 0
	var crushed := meter <= 0.0
	guard_meter[fighter_id] = meter
	return {
		"guard_meter": meter, "drained": amount, "crushed": crushed,
		"stun_ticks": GUARD_CRUSH_STUN if crushed else 0,
		"vfx": VFX_GUARD_CRUSH if crushed else "", "sfx": "guard_crush" if crushed else "",
		"hit_tier": "break" if crushed else "",
	}


## 每个战斗 tick 调用：blocking = 本 tick 处于防御 / 防御硬直。闲置满 60t 后每 tick +0.8。
func step_guard(fighter_id: String, blocking: bool = false) -> float:
	var meter := get_guard_meter(fighter_id)
	if blocking:
		_guard_idle[fighter_id] = 0
		return meter
	var idle := int(_guard_idle.get(fighter_id, 0)) + 1
	_guard_idle[fighter_id] = idle
	if idle > GUARD_REGEN_DELAY and meter < GUARD_MAX:
		meter = minf(GUARD_MAX, meter + GUARD_REGEN_RATE)
		guard_meter[fighter_id] = meter
	return meter


func get_guard_meter(fighter_id: String) -> float:
	return float(guard_meter.get(fighter_id, GUARD_MAX))


func reset_guard(fighter_id: String = "") -> void:
	if fighter_id == "":
		guard_meter.clear()
		_guard_idle.clear()
	else:
		guard_meter.erase(fighter_id)
		_guard_idle.erase(fighter_id)


# ---------------------------------------------------------------- 版边弹墙

## 被击方位于版边（x ≤ 120 或 x ≥ 3080）且击退 |knockback_x| ≥ 22 朝墙方向 → 每套连段弹墙 1 次：
## vy = -15，vx = -attacker_face × 8（弹回攻击方一侧）。left / right 可按舞台覆写（stage.left + 120 / stage.right - 120）。
func check_wall_bounce(fighter_id: String, x: float, knockback_x: float, attacker_face: int, left: float = WALL_LEFT, right: float = WALL_RIGHT) -> Dictionary:
	var none := {"bounced": false}
	if bool(wall_bounce_used.get(fighter_id, false)) or absf(knockback_x) < WALL_BOUNCE_MIN_KB:
		return none
	var at_left := x <= left and knockback_x < 0.0
	var at_right := x >= right and knockback_x > 0.0
	if not (at_left or at_right):
		return none
	var face := attacker_face if attacker_face != 0 else (1 if at_right else -1)
	wall_bounce_used[fighter_id] = true
	return {
		"bounced": true, "vx": -float(face) * WALL_BOUNCE_VX, "vy": WALL_BOUNCE_VY,
		"x": left if at_left else right, "wall": "left" if at_left else "right",
		"vfx": VFX_WALL_BOUNCE, "sfx": "heavy_hit", "hit_tier": "heavy",
	}


func is_wall_bounce_used(fighter_id: String) -> bool:
	return bool(wall_bounce_used.get(fighter_id, false))


## 连段结束（被击方落地恢复 / combo 归零）时调用。
func reset_combo(fighter_id: String = "") -> void:
	if fighter_id == "":
		wall_bounce_used.clear()
	else:
		wall_bounce_used.erase(fighter_id)


# ---------------------------------------------------------------- 绘制

func _draw_dim(viewport: Rect2) -> void:
	var s := _last
	if s.is_empty() or float(s.dim_alpha) <= 0.001:
		return
	# The HUD draws above the full-viewport dimmer.
	var palette: Array = s.get("palette", DEFAULT_CUTIN_PALETTE)
	RenderingServer.canvas_item_add_rect(_dim_item, viewport, Color(palette[0], float(s.dim_alpha)))
	var tint := float(s.crimson) * 0.18
	if tint > 0.001:
		RenderingServer.canvas_item_add_rect(_dim_item, viewport, Color(palette[1], tint))


func clear_overlay() -> void:
	for item in [_dim_item, _slash_item, _banner_item]:
		if item.is_valid():
			RenderingServer.canvas_item_clear(item)

func draw_front(canvas: CanvasItem, viewport: Rect2, font: Font, show_banner: bool, show_text: bool) -> void:
	if int(_last.get("tier", 0)) == 0:
		return
	_ensure_items(canvas)
	_draw_dim(viewport)
	if show_banner:
		_draw_slash(viewport, _last)
		_draw_banner(canvas, viewport, _last, font, show_text)


func _draw_slash(viewport: Rect2, s: Dictionary) -> void:
	var side := -1.0 if str(s.banner_side) == "right" else 1.0
	var palette: Array = s.get("palette", DEFAULT_CUTIN_PALETTE)
	if _slash_material != null:
		var m := _slash_material
		m.set_shader_parameter("rect_size", viewport.size)
		m.set_shader_parameter("progress", float(s.slash_progress))
		m.set_shader_parameter("intensity", float(s.slash_alpha))
		m.set_shader_parameter("crimson", float(s.crimson))
		m.set_shader_parameter("ink_color", palette[0])
		m.set_shader_parameter("crimson_color", palette[1])
		m.set_shader_parameter("edge_color", palette[2])
		m.set_shader_parameter("core_color", palette[3])
		m.set_shader_parameter("side", side)
		m.set_shader_parameter("tier", float(s.tier))
		m.set_shader_parameter("width_scale", float(s.slash_width))
		m.set_shader_parameter("time_sec", float(_clock) / 60.0)
		RenderingServer.canvas_item_add_rect(_slash_item, viewport, Color.WHITE)
		return
	var a := float(s.slash_alpha)
	var p := float(s.slash_progress)
	var ws := float(s.slash_width)
	var c := viewport.get_center()
	var dir := Vector2(cos(-0.42), sin(-0.42)) * side
	var n := Vector2(-dir.y, dir.x)
	var head := c + dir * lerpf(-560.0, 560.0, p)
	var tail := c - dir * 560.0
	for band in [[18.0, palette[1]], [8.0, palette[3]]]:
		var w: float = band[0] * ws
		var col: Color = band[1]
		RenderingServer.canvas_item_add_polygon(_slash_item, PackedVector2Array([tail + n * w, head, tail - n * w]), PackedColorArray([Color(col.r, col.g, col.b, a)]))


static func banner_layout(viewport: Rect2, font: Font, text: String, tier: int, slide: float) -> Dictionary:
	var size := 40 if tier >= 2 else 32
	var text_width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	# Keep the centered text and its outline inside the viewport at every animation tick.
	var available := maxf(1.0, viewport.size.x - BANNER_PADDING - 36.0)
	while text_width > available and size > 1:
		size -= 1
		text_width = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var band_w := maxf(viewport.size.x * 0.78, text_width + BANNER_PADDING)
	var height := font.get_height(size) + 16.0
	var center := viewport.position + Vector2(viewport.size.x * 0.5, viewport.size.y * (0.55 if tier >= 2 else 0.30))
	center.y += (1.0 - slide) * 14.0
	var rect := Rect2(center - Vector2(band_w, height) * 0.5, Vector2(band_w, height))
	var baseline := Vector2(center.x - text_width * 0.5, rect.position.y + 8.0 + font.get_ascent(size))
	return {"rect": rect, "baseline": baseline, "text_width": text_width, "font_size": size}


func _draw_banner(canvas: CanvasItem, viewport: Rect2, s: Dictionary, font: Font, show_text: bool) -> void:
	var text := str(s.banner_text)
	if text == "":
		return
	if font is FontFile:
		_font = font
	else:
		var theme_font := _resolve_theme_title_font()
		if theme_font is FontFile:
			_font = theme_font
		elif font != null:
			_font = font
		elif _font == null:
			_font = _canvas_font(canvas)
	var a := float(s.banner_alpha)
	var layout := banner_layout(viewport, _font, text, int(s.tier), float(s.banner_slide))
	var rect: Rect2 = layout.rect
	var bevel := 14.0
	var corners := PackedVector2Array([
		rect.position + Vector2(bevel, 0), Vector2(rect.end.x, rect.position.y),
		rect.end - Vector2(bevel, 0), Vector2(rect.position.x, rect.end.y),
	])
	RenderingServer.canvas_item_add_polygon(_banner_item, corners, PackedColorArray([Color(INK, 0.96 * a)]))
	RenderingServer.canvas_item_add_polyline(_banner_item, PackedVector2Array([corners[0], corners[1], corners[2], corners[3], corners[0]]), PackedColorArray([Color(BANNER_GOLD, 0.89 * a)]), 2.0)
	if not show_text:
		return
	_font.draw_string_outline(_banner_item, layout.baseline, text, HORIZONTAL_ALIGNMENT_LEFT, -1, layout.font_size, 5, Color(INK, a))
	_font.draw_string(_banner_item, layout.baseline, text, HORIZONTAL_ALIGNMENT_LEFT, -1, layout.font_size, Color(BANNER_GOLD, a))


func _resolve_theme_title_font() -> Font:
	if _theme_title_font_checked:
		return _theme_title_font
	_theme_title_font_checked = true
	if not ResourceLoader.exists(UI_THEME_TOKENS_PATH):
		return null
	var tokens_script = ResourceLoader.load(UI_THEME_TOKENS_PATH)
	if not (tokens_script is Script):
		return null
	for method in (tokens_script as Script).get_script_method_list():
		if str(method.get("name", "")) != "get_title_font":
			continue
		var is_static := bool(int(method.get("flags", 0)) & METHOD_FLAG_STATIC)
		var loaded = null
		if is_static:
			loaded = tokens_script.call("get_title_font")
		elif (tokens_script as Script).can_instantiate():
			var inst = (tokens_script as Script).new()
			if inst != null and inst.has_method("get_title_font"):
				loaded = inst.call("get_title_font")
		if loaded is Font:
			_theme_title_font = loaded
		break
	return _theme_title_font


func _canvas_font(canvas: CanvasItem) -> Font:
	var theme_font := _resolve_theme_title_font()
	if theme_font != null:
		return theme_font
	if canvas != null:
		var named = canvas.get("titlefont")
		if named is Font:
			return named
	var sys := SystemFont.new()
	sys.font_names = PackedStringArray(["STKaiti", "KaiTi", "Microsoft YaHei", "Noto Sans CJK SC"])
	return sys


func _ensure_items(canvas: CanvasItem) -> void:
	var parent := canvas.get_canvas_item()
	if _slash_item.is_valid() and parent == _parent_item:
		return
	dispose()
	_parent_item = parent
	_dim_item = RenderingServer.canvas_item_create()
	_slash_item = RenderingServer.canvas_item_create()
	_banner_item = RenderingServer.canvas_item_create()
	for item in [_dim_item, _slash_item, _banner_item]:
		RenderingServer.canvas_item_set_parent(item, parent)
	RenderingServer.canvas_item_set_z_index(_dim_item, SLASH_Z)
	RenderingServer.canvas_item_set_z_index(_slash_item, SLASH_Z)
	RenderingServer.canvas_item_set_z_index(_banner_item, BANNER_Z)
	if _slash_material == null and ResourceLoader.exists(SLASH_SHADER_PATH):
		var shader := load(SLASH_SHADER_PATH) as Shader
		if shader != null:
			_slash_material = ShaderMaterial.new()
			_slash_material.shader = shader
	if _slash_material != null:
		RenderingServer.canvas_item_set_material(_slash_item, _slash_material.get_rid())


func dispose() -> void:
	for item in [_dim_item, _slash_item, _banner_item]:
		if item.is_valid():
			RenderingServer.free_rid(item)
	_dim_item = RID()
	_slash_item = RID()
	_banner_item = RID()
	_parent_item = RID()
