extends SceneTree
## Run headless for combat traces. Pass an output directory after -- for GL capture.

const DIRECTION_PEAKS := {
	"bnb": {"wj": 14, "sj": 15, "kj": 24},
	"bnb2": {"wj": 16, "sj": 30, "kj": 26},
}
const BURIAL_HITS := [[82, 32, 101.48, 11], [110, 49, 95.3912, 14],
	[142, 67, 89.3024, 16], [179, 88, 133.5288, 26]]

var arena
var output := ""
var modes := PackedStringArray()
var failures := 0

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var args := OS.get_cmdline_user_args()
	if not args.is_empty():
		output = args[0]
		modes = args.slice(1)
	arena = load("res://main.tscn").instantiate()
	root.add_child(arena)
	arena.set_physics_process(false)
	arena.set_process_input(false)
	arena.diagnostic_mode = true
	arena.input_bindings.restore_defaults("all")
	arena._sync_bindings_from_controller()
	if not modes.has("baseline"):
		check_wall_framing()
	if capture_enabled():
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		root.size = Vector2i(960, 600)
	await process_frame
	if modes.has("isolate"):
		for profile: String in DIRECTION_PEAKS:
			for move: String in DIRECTION_PEAKS[profile]:
				await play(profile, move, 1, 65.0, false, true)
	else:
		for face in [1, -1]:
			for profile: String in DIRECTION_PEAKS:
				for move: String in DIRECTION_PEAKS[profile]:
					await compare(profile, move, face, 65.0)
			for gap in [65.0, 480.0]:
				await compare("bnb2", "si", face, gap)
	arena.queue_free()
	await process_frame
	print("STAGE15_R2 failures=", failures)
	quit(int(failures > 0))

func capture_enabled() -> bool:
	return not output.is_empty() and not modes.has("trace")

func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)

func button(action: String, down: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = arena.bindings[0][arena.KEYS.find(action)]
	event.pressed = down
	arena._input(event)

func compare(profile: String, move: String, face: int, gap: float) -> void:
	for wall in [false, true]:
		var on := await play(profile, move, face, gap, wall, true)
		var off := await play(profile, move, face, gap, wall, false)
		check(on == off, "%s.%s face=%d gap=%d wall=%s preserves state with FX toggled" % [profile, move, face, gap, wall])

func check_wall_framing() -> void:
	var renderer = arena.plugins.vfx
	for width in [800.0, 960.0, 1280.0]:
		var viewport := Rect2(0.0, 0.0, width, 600.0)
		var left := Vector2(25.0, 390.0)
		var right := Vector2(width - left.x, left.y)
		var span := 660.0 * 1.05
		var left_fit: Vector2 = renderer._ice_wall_center(left, span, -1, viewport)
		var right_fit: Vector2 = renderer._ice_wall_center(right, span, 1, viewport)
		check(left_fit.y == left.y and right_fit.y == right.y, "Wall framing keeps effect height")
		check(is_equal_approx(left_fit.x, width - right_fit.x), "Wall framing mirrors the direction")
		check(left_fit.x - span * 0.5 >= 12.0 and right_fit.x + span * 0.5 <= width - 12.0,
			"Wall framing fits the full-size arch at viewport width %d" % width)
		check(renderer._ice_wall_center(left, span, 0, viewport) == left, "Center effects keep authored placement")
	check(renderer.ice_hit_wall("lg.wj", 20.0, 0.0, 4400.0) == 0, "Dragon Duke stays out of ice wall routing")

func play(profile: String, move: String, face: int, gap: float, wall: bool, fx: bool) -> Array:
	var tag := "%s-%s-%s-%d-%s-%s" % [profile, move, "right" if face > 0 else "left", gap,
		"wall" if wall else "center", "on" if fx else "off"]
	var folder := output.path_join(tag)
	var log_file: FileAccess
	if not output.is_empty():
		DirAccess.make_dir_recursive_absolute(folder)
		log_file = FileAccess.open(folder.path_join("ticks.jsonl"), FileAccess.WRITE)
		assert(log_file != null)
	arena.mode = 1
	arena.training = false
	arena.arcade_match = false
	arena.chosen = [arena.ids.find("bnb"), arena.ids.find("lg")]
	arena.stage_index = 0
	arena.stage_data = arena.stages[0]
	arena.round_config = {"hp": 300, "time": 99, "boxes": false, "step": false, "wins": 2}
	arena.tick = 0
	arena.trace_tick = 0
	arena.source_rng.seed = 120912
	arena.new_round()
	var actor = arena.fighters[0]
	var target = arena.fighters[1]
	var center: float = (target.left_edge + target.right_edge) * 0.5
	target.x = center + face * gap * 0.5
	if wall:
		target.x = target.right_edge - 20.0 if face > 0 else target.left_edge + 20.0
	actor.x = target.x - face * gap
	actor.face = face
	target.face = -face
	actor.set_form_index(int(profile == "bnb2"))
	actor.qi = 300
	target.hp = 3000
	arena.taps = [{}, {}]
	arena.held = [{}, {}]
	arena.go("fight")
	arena.ui_router.view_enter_t = 1.0
	arena.suppress_vfx = not fx
	for i in 40:
		arena.update_camera()
	var trace := []
	var contacts := []
	var renderer = arena.plugins.vfx
	var peak: int = 179 if move == "si" else DIRECTION_PEAKS[profile][move]
	for t in 270 if move == "si" else 90:
		match move:
			"si":
				button("down", t == 5)
				button("super", t == 5)
			"wj", "sj":
				button("up" if move == "wj" else "down", t == 5)
				button("attack", t == 5)
			"kj":
				button("jump", t == 4)
				button("attack", t == 18)
		var hp: float = target.hp
		arena.core_step(1)
		arena.render_interp_alpha = 1.0
		var delta: float = hp - target.hp
		var point := []
		if delta > 0.0:
			contacts.append([t, actor.elapsed, snappedf(delta, 0.0001), arena.freeze_ticks])
			var impact: Dictionary = renderer.stage12_bursts.back()
			var shared: Dictionary = renderer._bursts.back()
			var anchor: Vector2 = shared.p
			point.assign([anchor.x, anchor.y])
			if not modes.has("baseline"):
				check(impact.kind == "ice_impact" and impact.feet == anchor, tag + " uses the true contact point")
				check_ice_routing(profile, move, face if wall else 0, target, impact, shared, tag)
		var pose: Dictionary = arena.actor_pose(actor)
		var hurt: Dictionary = arena.actor_pose(target)
		var row := [t, actor.x, actor.y, actor.face, actor.action, actor.elapsed, pose.get("key"), pose.get("cell"),
			target.x, target.y, target.face, target.action, hurt.get("key"), hurt.get("cell"), target.hp, target.guard_meter,
			target.stun, target.vx, target.vy, target.ext.get("frozen_ticks", 0), arena.freeze_ticks, delta,
			arena.camera, arena.camera_y, arena.zoom_factor, arena.scr(actor.x, actor.y), arena.scr(target.x, target.y), point]
		trace.append(row)
		if log_file != null:
			log_file.store_line(JSON.stringify(row))
		if capture_enabled():
			if modes.has("isolate"):
				if t == peak:
					await isolate(folder)
			else:
				await capture(folder.path_join("f_%05d.png" % t) if t in [peak, 82, 192, 205, 220] else
					folder.path_join("f_%05d.jpg" % t))
	if move == "si":
		check(contacts.size() == BURIAL_HITS.size(), tag + " preserves four impacts")
		for i in mini(contacts.size(), BURIAL_HITS.size()):
			var hit: Array = contacts[i]
			var expected: Array = BURIAL_HITS[i]
			check(hit[0] == expected[0] and hit[1] == expected[1] and is_equal_approx(hit[2], expected[2])
				and hit[3] == expected[3], tag + " preserves impact: " + str(hit))
	else:
		check(contacts.any(func(hit): return hit[0] == peak), tag + " lands at audit peak: " + str(contacts))
	print("CONTACTS ", tag, " ", JSON.stringify(contacts))
	return trace

func check_ice_routing(profile: String, move: String, wall: int, target, impact: Dictionary, shared: Dictionary, tag: String) -> void:
	var protect := wall != 0 or move == "si"
	check(impact.ice_wall_side == wall and shared.ice_wall_side == wall, tag + " scopes the wall composition")
	check(target.hit_flash_keep_body == protect and impact.behind_fighters == protect and shared.behind_fighters == protect,
		tag + " keeps the bright layers behind the wall or burial hit poses")
	if profile == "bnb" and move in ["wj", "sj"]:
		check(not impact.ground_lines, tag + " disables the horizontal hit fissure")

func isolate(folder: String) -> void:
	var renderer = arena.plugins.vfx
	var bursts: Array[Dictionary] = renderer.stage12_bursts.duplicate(true)
	var common: Array = renderer._bursts.duplicate()
	var all_flash: float = arena.flash_alpha
	var shine: float = renderer._shine_alpha
	await capture(folder.path_join("full.png"))
	for burst in bursts:
		print("LAYER ", burst.kind, " ", burst.atlas, " ", burst.age, " ", burst.life,
			" ", renderer._atlases.has("stage5c/" + str(burst.atlas)), " ", renderer._frames(burst.atlas).size())
	for burst in renderer.stage12_bursts:
		burst["ground_lines"] = false
	await capture(folder.path_join("no-ground.png"))
	renderer._bursts.clear()
	await capture(folder.path_join("no-common.png"))
	arena.flash_alpha = 0.0
	renderer._shine_alpha = 0.0
	await capture(folder.path_join("no-shine.png"))
	renderer.stage12_bursts.clear()
	await capture(folder.path_join("no-stage12.png"))
	renderer.stage12_bursts = bursts
	renderer._bursts = common
	arena.flash_alpha = all_flash
	renderer._shine_alpha = shine

func capture(path: String) -> void:
	arena.queue_redraw()
	arena.ui_router.queue_redraw()
	await RenderingServer.frame_post_draw
	var frame := root.get_texture().get_image()
	var result := frame.save_png(path) if path.ends_with(".png") else frame.save_jpg(path, 0.90)
	check(result == OK, "Save " + path)
