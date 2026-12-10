extends RefCounted
# The movement phase selects speed. Turning overrides the displayed atlas for TURN_TICKS ticks.
# Grounded run cells follow world travel. Start, stop and turn clips play once.

const FighterRegistryScript = preload("res://scripts/fighter_manifest/fighter_registry.gd")

const PHASE_IDLE := "idle"
const PHASE_START := "start"
const PHASE_RUN := "run"
const PHASE_STOP := "stop"

const RUN_CELL_TICKS := 2
const START_TICKS := 4
const STOP_TICKS := 6
const TURN_TICKS := 4
const TRANSITION_TICKS := 4
const ACCEL_TICKS := 2
const RUN_FRAMES := 16
const TURN_CELLS := [9, 12, 15]
const START_FIRST_CELL := 0
const START_LAST_CELL := 3
const STOP_FIRST_CELL := 4
const START_SPEED_SCALE := 0.88
const RUN_SPEED_SCALE := 1.0
const STOP_SPEED_SCALES := [0.55, 0.34, 0.16, 0.05]
const DEFAULT_GROUND_VELOCITY := 24.0
const DUST_RUN_INTERVAL := 6
const CANCEL_INTO := ["attack", "skill", "super", "jump", "dash", "guard"]

var move_phase: String = PHASE_IDLE
var phase_tick: int = 0
var run_dir: int = 0
var cell: int = 0
var atlas_kind: String = PHASE_IDLE
var atlas_id: String = ""
var atlas_key: String = ""
var speed_scale: float = 0.0
var world_vx: float = 0.0
var turn_face: int = 1
## Legacy (Stage 5B `fighter.gd` / `pose_resolver.gd` / `qa-stage5b.gd`) mirrors.
var age: int = 0
var direction: int = 0

var _states: Dictionary = {}
var run_strides: Dictionary = {}
var velocity := 0.0
var braking := false

func reset(f = null) -> void:
	velocity = 0.0
	braking = false
	if f == null:
		_states.clear()
		_apply_snapshot(_blank_state("default", 1, "default"))
		return
	var pid := _profile_of(f)
	var blank := _blank_state(pid, _face_of(f), _family_of(f, pid))
	_states[_fighter_key(f)] = blank
	_sync_to_fighter(f, blank)
	_apply_snapshot(blank)

func step(f, dir: int = 0, grounded: bool = true, locked: bool = false, accel_ticks: int = 2) -> Dictionary:
	var fid := _fighter_key(f)
	var pid := _profile_of(f)
	var family := _family_of(f, pid)
	var face := _face_of(f)
	var original_face := face
	var prev: Dictionary = _states.get(fid, _blank_state(pid, face, family))
	var prev_phase := str(prev.get("move_phase", PHASE_IDLE))
	var prev_tick := int(prev.get("phase_tick", 0))
	var prev_dir := int(prev.get("run_dir", 0))
	var prev_age := int(prev.get("age", 0))
	var norm_dir := signi(dir)
	var stun := int(_num_field(f, "stun", 0.0))
	var ac_ticks := maxi(1, accel_ticks)

	var next_phase := PHASE_IDLE
	var next_tick := 0
	var next_dir := 0
	var next_face := face
	var next_age := 0

	if grounded and not locked and stun <= 0:
		if norm_dir != 0:
			face = dir
			next_face = signi(face)
			next_dir = norm_dir
			if prev_phase == PHASE_RUN and prev_dir == norm_dir:
				next_phase = PHASE_RUN
				next_tick = prev_tick + 1
				next_age = prev_age + 1
			elif prev_phase == PHASE_START and prev_dir == norm_dir:
				next_tick = prev_tick + 1
				next_phase = PHASE_RUN if next_tick >= START_TICKS else PHASE_START
				next_age = prev_age + 1
			else:
				next_phase = PHASE_START
		elif prev_phase in [PHASE_START, PHASE_RUN] or (prev_phase == PHASE_STOP and prev_tick + 1 < STOP_TICKS):
			next_phase = PHASE_STOP
			next_tick = prev_tick + 1 if prev_phase == PHASE_STOP else 0
			next_dir = prev_dir
			next_face = prev_dir if prev_dir != 0 else face

	var turned: bool = next_face != original_face
	var turn_tick: int = -1
	if norm_dir != 0 and next_phase in [PHASE_START, PHASE_RUN]:
		if (turned and prev_phase in [PHASE_START, PHASE_RUN]) \
				or (prev_phase == PHASE_STOP and prev_tick <= 2
					and next_face != int(prev.get("last_move_face", original_face))):
			turn_tick = 0
		elif int(prev.turn_tick) >= 0 and int(prev.turn_tick) + 1 < TURN_TICKS:
			turn_tick = int(prev.turn_tick) + 1
	var spd := _compute_speed_scale(next_phase, next_tick, ac_ticks)
	var gv := float(_movement_of(f).get("ground_velocity_world", DEFAULT_GROUND_VELOCITY))
	var velocity_world: float = float(next_face) * gv * spd
	var kind: String = "move-trans" if turn_tick >= 0 else _compute_atlas_kind(next_phase)
	var last_move_face: int = next_face if next_phase in [PHASE_START, PHASE_RUN] \
		else int(prev.get("last_move_face", original_face))
	var next_cell: int = _transition_cell(next_phase, next_tick)
	var clips: Dictionary = _art_of(f).get("move_transition_cells", {})
	if turn_tick >= 0:
		next_cell = _clip_cell(clips.get("turn", []), turn_tick, TURN_TICKS,
			TURN_CELLS[clampi(turn_tick / RUN_CELL_TICKS, 0, TURN_CELLS.size() - 1)])
	elif next_phase == PHASE_RUN:
		next_cell = run_cell(f, RUN_FRAMES, _num_field(f, "walk_distance", 0.0))
	elif next_phase == PHASE_START:
		next_cell = _clip_cell(clips.get("start", []), next_tick, START_TICKS, next_cell)
	elif next_phase == PHASE_STOP:
		next_cell = _clip_cell(clips.get("stop", []), next_tick, STOP_TICKS, next_cell)
	var aid := "E-%s-%s" % [pid, kind]
	var fallback_aid := "E-%s-%s" % [family, kind]
	var snap := {
		"move_phase": next_phase,
		"phase_tick": next_tick,
		"run_dir": next_dir,
		"dir": norm_dir,
		"face": next_face,
		"turn_face": next_face,
		"turned": turned,
		"turn_tick": turn_tick,
		"last_move_face": last_move_face,
		"profile": pid,
		"atlas_kind": kind,
		"atlas_id": aid,
		"atlas_key": "stage4b/" + aid,
		"fallback_atlas_id": fallback_aid,
		"fallback_atlas_key": "stage4b/" + fallback_aid,
		"cell": next_cell,
		"cancelable": true,
		"cancel_into": CANCEL_INTO,
		"speed_scale": spd,
		"world_vx": velocity_world,
		"age": next_age,
		"dash_dust": _dust_due(next_phase, next_tick),
		"lean_rad": 0.045 if next_phase == PHASE_RUN else (0.025 if next_phase == PHASE_START else (-0.030 if next_phase == PHASE_STOP else 0.0)),
	}
	_states[fid] = snap
	_sync_to_fighter(f, snap)
	_apply_snapshot(snap)
	return snap

func should_spawn_dash_dust(f = null) -> bool:
	return bool(get_state(f).get("dash_dust", false))

func get_state(f = null) -> Dictionary:
	if f != null and _states.has(_fighter_key(f)):
		return (_states[_fighter_key(f)] as Dictionary).duplicate()
	return {
		"move_phase": move_phase,
		"phase_tick": phase_tick,
		"run_dir": run_dir,
		"turn_face": turn_face,
		"cell": cell,
		"atlas_kind": atlas_kind,
		"atlas_id": atlas_id,
		"atlas_key": atlas_key,
		"speed_scale": speed_scale,
		"world_vx": world_vx,
		"age": age,
		"dash_dust": _dust_due(move_phase, phase_tick),
	}

func is_moving(f = null) -> bool:
	return str(get_state(f).get("move_phase", PHASE_IDLE)) in [PHASE_START, PHASE_RUN]

func is_stopping(f = null) -> bool:
	return str(get_state(f).get("move_phase", PHASE_IDLE)) == PHASE_STOP

func is_cancelable(f = null) -> bool:
	return str(get_state(f).get("move_phase", PHASE_IDLE)) != PHASE_IDLE

## Maps canonical 16-cell sheet index safely if a fallback sheet has fewer frames (e.g. 8-cell legacy run).
func resolve_cell_for_count(count: int, f = null) -> int:
	if count <= 1:
		return 0
	var st := get_state(f)
	var c := int(st.get("cell", 0))
	if count < 16 and str(st.get("move_phase", PHASE_IDLE)) != PHASE_IDLE:
		return clampi(int(floor(float(c) * float(count) / 16.0)), 0, count - 1)
	return clampi(c, 0, count - 1)

# ───────────────────────── Legacy Stage 5B compatibility shims ─────────────────────────
func can_brake() -> bool:
	return move_phase in [PHASE_START, PHASE_RUN] or (move_phase == PHASE_STOP and phase_tick + 1 < STOP_TICKS)

func atlas_frame(face: int = 1) -> Array:
	if move_phase == PHASE_IDLE and (braking or direction != 0):return atlas_frame_legacy(face)
	return [atlas_kind, cell]

func can_brake_legacy() -> bool:
	return direction!=0 and (not braking or age<TRANSITION_TICKS-1)

func step_legacy(input_direction: int, face: int, rules: Dictionary) -> float:
	var target := 0.0
	var braking_now := input_direction==0
	if not braking_now:
		var speed_key := "ground_velocity_world" if input_direction==face else "ground_back_velocity_world"
		target=input_direction*float(rules[speed_key])
	if braking_now!=braking or (not braking_now and input_direction!=direction):
		age=0
	else:
		age+=1
	braking=braking_now
	if braking_now:
		# Preserve the last facing-relative travel direction until the skid settles.
		var brake_tick := age+1
		velocity=move_toward(velocity,0.0,absf(velocity)/maxi(1,ACCEL_TICKS-brake_tick+1))
		return velocity
	direction=input_direction
	velocity=lerpf(velocity,target,1.0 if age>0 else 1.0/ACCEL_TICKS)
	return velocity

func atlas_frame_legacy(face: int) -> Array:
	if braking:return ["move-trans",4+clampi(age,0,TRANSITION_TICKS-1)]
	if direction!=face:return ["move-trans",clampi(8 + age / 2, 8, 15)]
	if age<TRANSITION_TICKS:return ["move-trans",age]
	return ["run",0]

func run_cell(f, count: int, distance: float) -> int:
	if count <= 1:
		return 0
	var profile_id := _profile_of(f)
	var cycle_stride := float(run_strides.get(profile_id, run_strides.get(_family_of(f, profile_id), 0.0)))
	var default_stride := cycle_stride / count if cycle_stride > 0.0 else float(_movement_of(f).get("ground_velocity_world", DEFAULT_GROUND_VELOCITY))
	var stride_px := maxf(0.1, float(_art_of(f).get("run_stride_px", default_stride)))
	return posmod(floori(distance / stride_px), count)

func _clip_cell(cells: Array, tick: int, duration: int, fallback: int) -> int:
	if cells.size() != 2:
		return fallback
	var first := int(cells[0])
	var last := int(cells[1])
	return clampi(roundi(lerpf(first, last, float(tick) / maxi(1, duration - 1))), first, last)


# ───────────────────────────── Internal Helpers ─────────────────────────────
func _transition_cell(phase: String, tick: int) -> int:
	match phase:
		PHASE_START:
			var start_cells: int = maxi(1, START_TICKS / RUN_CELL_TICKS)
			return clampi(START_LAST_CELL - start_cells + 1 + tick / RUN_CELL_TICKS, START_FIRST_CELL, START_LAST_CELL)
		PHASE_STOP:
			var stop_cells: int = maxi(1, STOP_TICKS / RUN_CELL_TICKS)
			return clampi(STOP_FIRST_CELL + tick / RUN_CELL_TICKS, STOP_FIRST_CELL, STOP_FIRST_CELL + stop_cells - 1)
	return 0

func _compute_atlas_kind(phase: String) -> String:
	match phase:
		PHASE_RUN:
			return "run"
		PHASE_START, PHASE_STOP:
			return "move-trans"
	return "idle"

## 起步相位按动画节拍走 START_TICKS，速度仍按 run_accel_ticks 在 2 tick 内满速（check_mobility 的 10.56 → 22.56）。
func _compute_speed_scale(phase: String, tick: int, accel_ticks: int) -> float:
	match phase:
		PHASE_START:
			return START_SPEED_SCALE if tick < maxi(1, accel_ticks - 1) else RUN_SPEED_SCALE
		PHASE_RUN:
			return RUN_SPEED_SCALE
		PHASE_STOP:
			return float(STOP_SPEED_SCALES[clampi(tick, 0, STOP_SPEED_SCALES.size() - 1)])
	return 0.0

func _dust_due(phase: String, tick: int) -> bool:
	return (phase == PHASE_START and tick == 0) or (phase == PHASE_RUN and tick > 0 and tick % DUST_RUN_INTERVAL == 0)

func _blank_state(pid: String, face: int, family: String = "") -> Dictionary:
	var fam := family if family != "" else _base_profile(pid)
	var aid := "E-%s-idle" % pid
	var fallback_aid := "E-%s-idle" % fam
	return {
		"move_phase": PHASE_IDLE,
		"phase_tick": 0,
		"run_dir": 0,
		"dir": 0,
		"face": face,
		"turn_face": face,
		"turned": false,
		"profile": pid,
		"atlas_kind": "idle",
		"atlas_id": aid,
		"atlas_key": "stage4b/" + aid,
		"fallback_atlas_id": fallback_aid,
		"fallback_atlas_key": "stage4b/" + fallback_aid,
		"cell": 0,
		"turn_tick": -1,
		"last_move_face": face,
		"cancelable": true,
		"cancel_into": CANCEL_INTO,
		"speed_scale": 0.0,
		"world_vx": 0.0,
		"age": 0,
		"dash_dust": false,
		"lean_rad": 0.0,
	}

func _apply_snapshot(snap: Dictionary) -> void:
	move_phase = str(snap.get("move_phase", PHASE_IDLE))
	phase_tick = int(snap.get("phase_tick", 0))
	run_dir = int(snap.get("run_dir", 0))
	cell = int(snap.get("cell", 0))
	atlas_kind = str(snap.get("atlas_kind", PHASE_IDLE))
	atlas_id = str(snap.get("atlas_id", ""))
	atlas_key = str(snap.get("atlas_key", ""))
	speed_scale = float(snap.get("speed_scale", 0.0))
	world_vx = float(snap.get("world_vx", 0.0))
	turn_face = int(snap.get("turn_face", 1))
	age = int(snap.get("age", 0))
	direction = run_dir

func _sync_to_fighter(f, snap: Dictionary) -> void:
	if f == null:
		return
	var moving: bool = str(snap["move_phase"]) in [PHASE_START, PHASE_RUN]
	if f is Dictionary:
		var d := f as Dictionary
		for key in ["move_phase", "phase_tick", "run_dir"]:
			if d.has(key): d[key] = snap[key]
		if moving and d.has("face"): d["face"] = snap["turn_face"]
		return
	if f is Object:
		var o := f as Object
		for key in ["move_phase", "phase_tick", "run_dir"]:
			if key in o: o.set(key, snap[key])
		if moving and "face" in o: o.set("face", snap["turn_face"])
		o.set_meta("locomotion", snap)

func _fighter_key(f) -> int:
	if f == null:
		return 0
	if f is Object:
		return (f as Object).get_instance_id()
	if f is Dictionary:
		var d := f as Dictionary
		if d.has("side"):
			return 1000 + int(d["side"])
		if d.has("id"):
			return 2000 + int(str(d["id"]).hash())
	return 0

func _face_of(f) -> int:
	return 1 if _num_field(f, "face", 1.0) >= 0.0 else -1

func _movement_of(f) -> Dictionary:
	if f is Dictionary:
		var v = (f as Dictionary).get("movement", {})
		return v if v is Dictionary else {}
	if f is Object and "movement" in (f as Object):
		var v2 = (f as Object).get("movement")
		return v2 if v2 is Dictionary else {}
	return {}

func _profile_of(f) -> String:
	var p := _str_field(f, "profile_id", "")
	if p == "":
		p = _str_field(f, "profile", "")
	if p == "":
		p = _str_field(f, "base_profile_id", "")
	if p == "":
		p = _str_field(f, "id", "default")
	return p

func _art_of(f) -> Dictionary:
	if f is Dictionary:
		return f.get("art", {})
	if f is Object and f.has_method("get_art_config"):
		return f.get_art_config()
	return {}

func _family_of(f, pid: String) -> String:
	if f is Object and (f as Object).has_method("get_locomotion_family"):
		var fam := str((f as Object).call("get_locomotion_family"))
		if fam != "":
			return fam
	if f is Dictionary:
		var d := f as Dictionary
		var fam := str(d.get("locomotion_family", d.get("base_profile_id", "")))
		if fam != "":
			return fam
	return _base_profile(pid)

func _base_profile(pid: String) -> String:
	if pid == "":
		return "default"
	return FighterRegistryScript.shared().resolve_locomotion_family(pid)

func _num_field(f, key: String, def: float) -> float:
	if f == null:
		return def
	var v = null
	if f is Dictionary:
		v = (f as Dictionary).get(key, null)
	elif f is Object and key in (f as Object):
		v = (f as Object).get(key)
	return float(v) if v is int or v is float else def

func _str_field(f, key: String, def: String) -> String:
	if f == null:
		return def
	var v = null
	if f is Dictionary:
		v = (f as Dictionary).get(key, null)
	elif f is Object and key in (f as Object):
		v = (f as Object).get(key)
	return str(v) if v is String or v is StringName else def
