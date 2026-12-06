extends SceneTree

const MAIN := preload("res://main.tscn")
const BASELINE_TAG := "stage5d-baseline"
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
		var rows: Array = capture(profile, 600.0, 2700.0, 360, {
			60: [["right"], true], 180: [["right"], false],
			210: [["left"], true], 330: [["left"], false],
		})
		scenarios["S1_" + profile] = rows
	for profile: String in ["fy", "lg"]:
		var inputs: Dictionary = {}
		for tick: int in range(8, 167, 2):
			inputs[tick] = [["attack"], true]
			inputs[tick + 1] = [["attack"], false]
		scenarios["S2_" + profile] = capture(profile, 900.0, 996.0, 220, inputs)
	scenarios["S3_idle_jump"] = capture("fy", 900.0, 1800.0, 120, {
		10: [["jump"], true], 11: [["jump"], false],
	})
	scenarios["S3_fwd_jump"] = capture("fy", 900.0, 1800.0, 120, {
		10: [["right", "jump"], true], 11: [["jump"], false], 42: [["right"], false],
	})
	for separation: int in SEPARATIONS:
		var offset: float = separation / 2.0
		scenarios["S4_sep%d" % separation] = capture("fy", 1600.0 - offset, 1600.0 + offset, 120, {})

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
	return {
		"tick": tick, "x": fighter.x, "y": fighter.y, "action": fighter.action,
		"key": sample.key, "cell": int(sample.cell), "foot": [foot.x, foot.y],
		"render_scale": art_scale, "visible_height": used.size.y,
		"zoom_factor": arena.zoom_factor, "camera": arena.camera, "camera_y": arena.camera_y,
		"bbox_screen": [bbox.position.x, bbox.position.y, bbox.size.x, bbox.size.y],
	}


func summarize(scenarios: Dictionary, view_height: float) -> Dictionary:
	var by_action: Dictionary = {}
	var transitions: Dictionary = {}
	var max_jump: float = 0.0
	var max_camera: float = 0.0
	var max_zoom: float = 0.0
	var m3: Dictionary = {}
	var m4: Dictionary = {}
	var m5: Dictionary = {"note": "approx using foot_anchor range before T3 contact"}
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
			var previous_height: float = world_height(before)
			var pct: float = absf(height - previous_height) / previous_height * 100.0
			var transition: String = "%s→%s" % [before.action, action]
			var entry: Dictionary = transitions.get(transition, {"count": 0, "max_pct": 0.0, "scenario": name, "tick": 0})
			entry.count += 1
			if pct > entry.max_pct:
				entry.max_pct = pct
				entry.scenario = name
				entry.tick = row.tick
			transitions[transition] = entry
			max_jump = maxf(max_jump, pct)
			if stationary:
				max_camera = maxf(max_camera, absf(row.camera - before.camera))
				max_zoom = maxf(max_zoom, absf(row.zoom_factor - before.zoom_factor))
		if stationary:
			m6[name.trim_prefix("S4_")] = median(occupancies)
		if name.begins_with("S1_"):
			var profile: String = name.trim_prefix("S1_")
			var run: Dictionary = run_metrics(rows)
			m3[profile] = run.root
			m4[profile + "_world_pp"] = run.vertical
			if profile in ["fy", "lg"]:
				m5[profile + "_stride_ratio_approx"] = run.stride
	for action: String in by_action.keys():
		var heights: Array = by_action[action]
		by_action[action] = {"min": heights.min(), "max": heights.max(), "median": median(heights)}
	return {
		"M1": {"by_action": by_action},
		"M2": {"max_jump_pct": max_jump, "transitions": transitions},
		"M3": m3, "M4": m4, "M5": m5, "M6": m6,
		"M7": {"max_delta_camera": max_camera, "max_delta_zoom": max_zoom},
	}


func run_metrics(rows: Array) -> Dictionary:
	var bottoms: Array[float] = []
	var zooms: Array[float] = []
	var scales: Array[float] = []
	var foot_xs: Array[float] = []
	var cell_durations: Array[int] = []
	var max_cell: int = -1
	var last_cell: int = -1
	var cell_duration: int = 0
	var squared: float = 0.0
	var peak: float = 0.0
	var pairs: int = 0
	var total_distance: float = 0.0
	for index: int in rows.size():
		var row: Dictionary = rows[index]
		if row.action != "走":
			continue
		bottoms.append(float(row.bbox_screen[1]) + float(row.bbox_screen[3]))
		zooms.append(float(row.zoom_factor))
		scales.append(row.render_scale)
		foot_xs.append(row.foot[0])
		var cell: int = row.cell
		max_cell = maxi(max_cell, cell)
		if last_cell != cell:
			if cell_duration > 0:
				cell_durations.append(cell_duration)
			last_cell = cell
			cell_duration = 0
		cell_duration += 1
		if index == 0 or rows[index - 1].action != "走":
			continue
		var before: Dictionary = rows[index - 1]
		var distance: float = row.x - before.x
		var residual: float = root_x(row) - root_x(before) - distance * float(row.zoom_factor)
		squared += residual * residual
		peak = maxf(peak, absf(residual))
		total_distance += absf(distance)
		pairs += 1
	if pairs == 0:
		return {"root": {"rms_px": 0.0, "max_px": 0.0}, "vertical": 0.0, "stride": 0.0}
	cell_durations.append(cell_duration)
	var cycle_cells: int = max_cell + 1 if max_cell >= 7 else 16
	var cycles: float = float(bottoms.size()) / (cycle_cells * median(cell_durations))
	var stride_world: float = (float(foot_xs.max()) - float(foot_xs.min())) * median(scales)
	return {
		"root": {"rms_px": sqrt(squared / pairs), "max_px": peak},
		"vertical": (float(bottoms.max()) - float(bottoms.min())) / median(zooms),
		"stride": total_distance / (cycles * stride_world) if stride_world > 0.0 else 0.0,
	}


func world_height(row: Dictionary) -> float:
	return float(row.visible_height) * float(row.render_scale)


func root_x(row: Dictionary) -> float:
	return float(row.bbox_screen[0]) + float(row.bbox_screen[2]) / 2.0


func median(values: Array) -> float:
	var sorted: Array = values.duplicate()
	sorted.sort()
	var upper: int = sorted.size() >> 1
	if sorted.size() % 2 != 0:
		return float(sorted[upper])
	return (float(sorted[upper - 1]) + float(sorted[upper])) / 2.0
