extends SceneTree

const MAIN := preload("res://main.tscn")
const BASELINE_TAG := "stage7-overhaul"
const DEFAULT_OUTPUT := "res://handoff/T1/baseline.json"
const RUN_PROFILES := ["fy", "lg", "lg3"]
const SEPARATIONS := [120, 300, 600, 900]

var arena: Node
var sprite_bounds: Dictionary = {}


func _initialize() -> void:
	call_deferred("run")


func run() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if args.size() > 1:
		printerr("Usage: --script tools/qa-locomotion.gd -- [output.json]")
		quit(2)
		return
	var destination: String = ProjectSettings.globalize_path(args[0] if args.size() == 1 else DEFAULT_OUTPUT)
	var revision: Array = []
	var project_path: String = ProjectSettings.globalize_path("res://")
	if OS.execute("git", ["-C", project_path, "rev-parse", "HEAD"], revision) != 0:
		printerr("Could not identify the Git revision under ", project_path)
		quit(2)
		return

	arena = MAIN.instantiate()
	root.add_child(arena)
	arena.set_physics_process(false)
	arena.diagnostic_mode = true
	arena.stage_motion = false
	arena.arcade_match = false
	arena.mode = 1
	arena.bindings = arena.DEFAULT_BINDINGS.duplicate(true)
	arena.stage_index = 0
	arena.stage_data = arena.stages[0]
	arena.round_config = {"hp": 300, "time": 99, "boxes": false, "step": false}

	var scenarios: Dictionary = {}
	for profile: String in RUN_PROFILES:
		var rows: Array = capture(profile, 1000.0, 3400.0, 360, {
			60: [["right"], true], 180: [["right"], false],
			210: [["left"], true], 330: [["left"], false],
		})
		scenarios["S1_" + profile] = rows
	for profile: String in ["fy", "lg"]:
		var inputs: Dictionary = {}
		for tick: int in range(8, 225, 2):
			inputs[tick] = [["attack"], true]
			inputs[tick + 1] = [["attack"], false]
		scenarios["S2_" + profile] = capture(profile, 1900.0, 1972.0, 260, inputs)
	scenarios["S3_idle_jump"] = capture("fy", 900.0, 1800.0, 120, {
		10: [["jump"], true], 11: [["jump"], false],
	})
	scenarios["S3_fwd_jump"] = capture("fy", 900.0, 1800.0, 120, {
		10: [["right", "jump"], true], 11: [["jump"], false], 42: [["right"], false],
	})
	var stage_center: float = (arena.stage_data.left + arena.stage_data.right) * 0.5
	for separation: int in SEPARATIONS:
		var offset: float = separation / 2.0
		scenarios["S4_sep%d" % separation] = capture("fy", stage_center - offset, stage_center + offset, 120, {})

	for name: String in scenarios:
		if scenarios[name].is_empty():
			quit(3)
			return
		print(name, " samples=", scenarios[name].size())
	var view_height: float = arena.get_viewport().get_visible_rect().size.y
	var summary: Dictionary = summarize(scenarios, view_height)
	var data: Dictionary = {
		"meta": {
			"commit": str(revision[0]).strip_edges(),
			"tag": BASELINE_TAG,
			"generated_at": Time.get_datetime_string_from_system(true) + "Z",
		},
		"scenarios": scenarios,
		"summary": summary,
	}
	if DirAccess.make_dir_recursive_absolute(destination.get_base_dir()) != OK:
		printerr("Cannot create output directory ", destination.get_base_dir())
		quit(2)
		return
	var output := FileAccess.open(destination, FileAccess.WRITE)
	if output == null:
		printerr("Cannot write ", destination, ": ", error_string(FileAccess.get_open_error()))
		quit(2)
		return
	output.store_line(JSON.stringify(data, "\t", true, true))
	output.flush()
	if output.get_error() != OK:
		printerr("Could not finish writing ", destination)
		quit(2)
		return
	output.close()
	print("LOCOMOTION_MEASURED ", destination)
	arena.free()
	quit(0)


func capture(profile: String, left_x: float, right_x: float, ticks: int, inputs: Dictionary) -> Array:
	seed(60601)
	arena.source_rng.seed = 60601
	arena.chosen = [0, 1] if profile == "fy" else [1, 0]
	arena.trace_tick = 0
	arena.tick = 0
	arena.taps = [{}, {}]
	arena.new_round()
	var fighter: RefCounted = arena.fighters[0]
	arena.battle_qa.test_profile(fighter, profile)
	if fighter.profile_id != profile:
		printerr("Expected profile ", profile, " but loaded ", fighter.profile_id)
		return []
	fighter.x = left_x
	arena.fighters[1].x = right_x
	arena.camera = (left_x + right_x) / 2.0
	var rows: Array = []
	for tick: int in ticks:
		if inputs.has(tick):
			var input: Array = inputs[tick]
			arena.stage3b_capture_input(0, input[0], input[1])
		arena.core_step(1)
		var row: Dictionary = measure(fighter, tick)
		if row.is_empty():
			return []
		rows.append(row)
	return rows


func measure(fighter: RefCounted, tick: int) -> Dictionary:
	var sample: Dictionary = arena.actor_pose(fighter)
	if sample.is_empty():
		printerr("Missing pose for ", fighter.profile_id, " action=", fighter.action, " tick=", tick)
		return {}
	var texture: Texture2D = sample.texture
	var texture_id: int = texture.get_instance_id()
	if not sprite_bounds.has(texture_id):
		var texture_image: Image = texture.get_image()
		if texture_image == null:
			printerr("Missing image for ", sample.key, " cell=", sample.cell)
			return {}
		sprite_bounds[texture_id] = texture_image.get_used_rect()
	var used := Rect2(sprite_bounds[texture_id])
	if not used.has_area():
		printerr("Empty image for ", sample.key, " cell=", sample.cell)
		return {}

	var foot: Vector2 = sample.foot
	var art_scale: float = float(sample.render_scale)
	var projection: float = arena.projection_scale()
	var screen_foot: Vector2 = arena.scr(fighter.x, fighter.y + 22.0)
	var root_screen_x: float = screen_foot.x
	screen_foot.y += float(sample.get("stride_bob", 0.0)) * projection
	if fighter.hit_shake_ticks > 0:
		screen_foot.x += fighter.hit_shake_amp * (1.0 if arena.tick % 2 == 0 else -1.0)
	var face: float = float(fighter.face)
	var transform := Transform2D(float(sample.get("lean", 0.0)) * face, Vector2(face, 1.0),
		0.0, screen_foot.round())
	var scale: float = art_scale * projection
	var bbox := Rect2(transform * ((used.position - foot) * scale), Vector2.ZERO)
	for point: Vector2 in [Vector2(used.end.x, used.position.y),
			Vector2(used.position.x, used.end.y), used.end]:
		bbox = bbox.expand(transform * ((point - foot) * scale))
	var marks: Array = []
	if str(sample.key).begins_with("stage5c/"):
		marks = arena.stage5c_loaded.get(str(sample.key).trim_prefix("stage5c/"), [])
	var mark: Dictionary = marks[int(sample.cell)] if int(sample.cell) < marks.size() and marks[int(sample.cell)] is Dictionary else {}
	return {
		"tick": tick, "x": fighter.x, "y": fighter.y, "action": fighter.action,
		"key": sample.key, "cell": int(sample.cell), "foot": [foot.x, foot.y],
		"render_scale": art_scale, "visible_height": used.size.y,
		"zoom_factor": arena.zoom_factor, "camera": arena.camera, "camera_y": arena.camera_y,
		"bbox_screen": [bbox.position.x, bbox.position.y, bbox.size.x, bbox.size.y],
		"body_height_px": _body_height_px(sample, texture, mark, used),
		"neutral_ref_height_px": _neutral_ref_height_px(sample, marks, mark, used),
		"standing_height_world": float(arena.fighter_scales[str(sample.profile)].world_standing_height),
		"root_screen_x": root_screen_x,
		"camera_round": roundf(arena.camera),
		"contact": mark.get("contact", null),
		"contact_foot_dx": _contact_foot_dx(mark),
	}


## 躯干基准身高（像素）：stage5c 取原始标点 foot_anchor.y − head_top.y；stage4b 站立取 idle 基准（换算到运行期像素）；
## 其余回退到 alpha 包围盒高度。
func _body_height_px(sample: Dictionary, texture: Texture2D, mark: Dictionary, used: Rect2) -> float:
	if mark.has("foot_anchor") and mark.has("head_top"):
		return float(mark["foot_anchor"][1]) - float(mark["head_top"][1])
	var key: String = str(sample.key)
	if key.begins_with("stage4b/E-") and key.ends_with("-idle"):
		if sample.has("crown"):
			return float(sample.foot.y) - float(sample.crown.y)
		var reference: Dictionary = arena.fighter_scales[str(sample.profile)].idle_reference
		return float(reference.ref_px_height) * float(texture.get_height()) / float(reference.cell_height)
	return used.size.y


## 中立基准身高（像素）：标点图集取第 0 格，旧图集取实际用于标定的参考帧。
func _neutral_ref_height_px(sample: Dictionary, marks: Array, mark: Dictionary, used: Rect2) -> float:
	if not marks.is_empty() and marks[0] is Dictionary:
		var first: Dictionary = marks[0]
		if first.has("foot_anchor") and first.has("head_top"):
			return float(first["foot_anchor"][1]) - float(first["head_top"][1])
	var reference_height: float = float(sample.get("neutral_ref_height_px", 0.0))
	return reference_height if reference_height > 0.0 else _body_height_px(sample, sample.texture, mark, used)


func _contact_foot_dx(mark: Dictionary):
	if not (mark.get("contact", null) in ["L", "R"]):
		return null
	var contact_foot = mark.get("contact_foot", null)
	var root = mark.get("root", null)
	if not (contact_foot is Array and root is Array and contact_foot.size() == 2 and root.size() == 2):
		return null
	return float(contact_foot[0]) - float(root[0])


func summarize(scenarios: Dictionary, view_height: float) -> Dictionary:
	var by_action: Dictionary = {}
	var transitions: Dictionary = {}
	var max_jump: float = 0.0
	var max_cross: float = 0.0
	var max_same: float = 0.0
	var max_camera: float = 0.0
	var max_zoom: float = 0.0
	var m3: Dictionary = {}
	var m4: Dictionary = {}
	var m5: Dictionary = {"note": "stride ratio from run-atlas cell advance vs run_stride_world"}
	var m6: Dictionary = {}
	for name: String in scenarios:
		var rows: Array = scenarios[name]
		var stationary: bool = name.begins_with("S4_")
		var occupancies: Array[float] = []
		for index: int in rows.size():
			var row: Dictionary = rows[index]
			var action: String = row.action
			var height: float = world_height(row)
			if not by_action.has(action):
				by_action[action] = []
			by_action[action].append(height)
			if stationary:
				occupancies.append(float(row.bbox_screen[3]) / view_height)
			if index == 0:
				continue
			var before: Dictionary = rows[index - 1]
			var cross_atlas: bool = before.key != row.key
			var previous: float = neutral_world(before) if cross_atlas else float(before.render_scale)
			var current: float = neutral_world(row) if cross_atlas else float(row.render_scale)
			if previous <= 0.0:
				continue
			var pct: float = absf(current - previous) / previous * 100.0
			var transition: String = "%s→%s" % [before.action, action]
			var entry: Dictionary = transitions.get(transition, {"count": 0, "max_pct": 0.0, "scenario": name, "tick": 0, "kind": "cross_atlas" if cross_atlas else "same_atlas"})
			entry.count += 1
			if pct > entry.max_pct:
				entry.max_pct = pct
				entry.scenario = name
				entry.tick = row.tick
			transitions[transition] = entry
			max_jump = maxf(max_jump, pct)
			if cross_atlas:
				max_cross = maxf(max_cross, pct)
			else:
				max_same = maxf(max_same, pct)
			if stationary:
				max_camera = maxf(max_camera, absf(row.camera - before.camera))
				max_zoom = maxf(max_zoom, absf(row.zoom_factor - before.zoom_factor))
		if stationary:
			m6[name.trim_prefix("S4_")] = median(occupancies)
		if name.begins_with("S1_"):
			var profile: String = name.trim_prefix("S1_")
			var run: Dictionary = run_metrics(rows, profile)
			m3[profile] = run.root
			m4[profile + "_world_pp"] = run.vertical
			m4[profile + "_flight_clearance_world_pp"] = run.flight_clearance
			m5[profile + "_stride_ratio_approx"] = run.stride
			m5[profile + "_cycles"] = run.cycles
			m5[profile + "_disp_per_cycle"] = run.disp_per_cycle
			m5[profile + "_stride_world"] = run.stride_world
			m5[profile + "_contact_segments"] = run.contact_segments
	for action: String in by_action.keys():
		var heights: Array = by_action[action]
		by_action[action] = {"min": heights.min(), "max": heights.max(), "median": median(heights)}
	return {
		"M1": {"by_action": by_action},
		"M2": {"max_jump_pct": max_jump, "cross_action_max_pct": max_cross,
			"same_action_render_scale_max_pct": max_same, "transitions": transitions},
		"M3": m3, "M4": m4, "M5": m5, "M6": m6,
		"M7": {"max_delta_camera": max_camera, "max_delta_zoom": max_zoom},
	}


func run_metrics(rows: Array, profile: String) -> Dictionary:
	var bottoms: Array[float] = []
	var ground_bottoms: Array[float] = []
	var zooms: Array[float] = []
	var squared: float = 0.0
	var peak: float = 0.0
	var pairs: int = 0
	var run_cells: int = 0
	var run_distance: float = 0.0
	var segments: Array = []
	var open_side: String = ""
	var open_segment: Dictionary = {}
	for index: int in rows.size():
		var row: Dictionary = rows[index]
		if row.action != "走":
			continue
		var bottom: float = float(row.bbox_screen[1]) + float(row.bbox_screen[3])
		bottoms.append(bottom)
		zooms.append(float(row.zoom_factor))
		var contact = row.get("contact", null)
		if contact in ["L", "R"]:
			ground_bottoms.append(bottom)
			if contact != open_side:
				open_side = contact
				open_segment = {"side": contact, "cells": 0, "first_dx": row.get("contact_foot_dx", 0.0),
					"last_dx": row.get("contact_foot_dx", 0.0), "first_x": row.x, "last_x": row.x,
					"render_scale": row.render_scale}
				segments.append(open_segment)
			open_segment.cells += 1
			open_segment.last_dx = row.get("contact_foot_dx", 0.0)
			open_segment.last_x = row.x
		if index == 0 or rows[index - 1].action != "走":
			continue
		var before: Dictionary = rows[index - 1]
		var distance: float = float(row.x) - float(before.x)
		var residual: float = (float(row.root_screen_x) - float(before.root_screen_x)) \
			- (distance - (float(row.camera_round) - float(before.camera_round))) * float(row.zoom_factor)
		squared += residual * residual
		peak = maxf(peak, absf(residual))
		pairs += 1
		if str(row.key).ends_with("-run") and str(before.key).ends_with("-run"):
			run_distance += absf(distance)
			var advance: int = int(row.cell) - int(before.cell)
			run_cells += advance + 16 if advance < 0 else advance
	if pairs == 0:
		return {"root": {"rms_px": 0.0, "max_px": 0.0}, "vertical": 0.0, "flight_clearance": 0.0,
			"stride": 0.0, "cycles": 0.0, "disp_per_cycle": 0.0, "stride_world": 0.0, "contact_segments": []}
	var zoom: float = median(zooms)
	var support: Array[float] = ground_bottoms if not ground_bottoms.is_empty() else bottoms
	var cycles: float = float(run_cells) / 16.0
	var stride_world: float = float(arena.fighter_scales[profile].get("run_stride_world", 0.0))
	var disp_per_cycle: float = run_distance / cycles if cycles > 0.0 else 0.0
	for segment: Dictionary in segments:
		segment["implied_world"] = (float(segment.first_dx) - float(segment.last_dx)) * float(segment.render_scale)
		segment["measured_world"] = float(segment.last_x) - float(segment.first_x)
		segment["per_cell_world"] = float(segment.implied_world) / maxi(1, int(segment.cells))
	return {
		"root": {"rms_px": sqrt(squared / pairs), "max_px": peak},
		"vertical": (float(support.max()) - float(support.min())) / zoom,
		"flight_clearance": (float(bottoms.max()) - float(bottoms.min())) / zoom,
		"stride": disp_per_cycle / stride_world if stride_world > 0.0 else 0.0,
		"cycles": cycles,
		"disp_per_cycle": disp_per_cycle,
		"stride_world": stride_world,
		"contact_segments": segments,
	}


func world_height(row: Dictionary) -> float:
	return float(row.body_height_px) * float(row.render_scale)


func neutral_world(row: Dictionary) -> float:
	return float(row.neutral_ref_height_px) * float(row.render_scale)


func median(values: Array) -> float:
	var sorted: Array = values.duplicate()
	sorted.sort()
	var upper: int = sorted.size() >> 1
	if sorted.size() % 2 != 0:
		return float(sorted[upper])
	return (float(sorted[upper - 1]) + float(sorted[upper])) / 2.0
