extends SceneTree
## Godot GL viewport proof. A recorded frame corresponds to one core tick.

const CHORD := ["attack", "jump"]
const STAGES := ["wangting", "tianting", "zhenyang_feige"]
const S1_KEYS := [["skill"], ["up", "skill"], ["up", "super"], ["down", "skill"]]
const S2_KEYS := [["down", "skill"], ["skill"], ["up", "skill"], ["up", "super"], ["super"]]
var arena
var destination := ""
var video_dir := ""
var video_frame := 0
var bnb := -1
var lg := -1
var errors: Array[String] = []

func _initialize() -> void:
	call_deferred("run")

func button(side: int, action: String, down: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = arena.bindings[side][arena.KEYS.find(action)]
	event.pressed = down
	arena._input(event)

func buttons(side: int, actions: Array, down: bool) -> void:
	for action in actions:
		button(side, action, down)

func setup(left: int, right: int, stage: int, distance: float) -> void:
	arena.mode = 1
	arena.training = false
	arena.arcade_match = false
	arena.chosen = [left, right]
	arena.stage_index = stage
	arena.stage_data = arena.stages[stage]
	arena.round_config = {"hp": 300, "time": 99, "boxes": false, "step": false, "wins": 2}
	arena.trace_tick = 0
	arena.tick = 0
	arena.source_rng.seed = 120912
	arena.new_round()
	arena.fighters[0].x = 2200.0 - distance * 0.5
	arena.fighters[1].x = 2200.0 + distance * 0.5
	arena.taps = [{}, {}]
	arena.held = [{}, {}]
	arena.go("fight")
	arena.ui_router.view_enter_t = 1.0

func capture(name: String, movie := false) -> void:
	if name.is_empty() and (not movie or video_dir.is_empty()):
		return
	arena.queue_redraw()
	arena.ui_router.queue_redraw()
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	if not name.is_empty():
		if img.save_png(destination.path_join(name + ".png")) != OK:
			errors.append(name)
		else:
			print("STAGE12_GL_FRAME ", name, " ", img.get_size())
	if movie and not video_dir.is_empty():
		if img.save_jpg(video_dir.path_join("f_%05d.jpg" % video_frame), 0.94) != OK:
			errors.append("movie frame %d" % video_frame)
		video_frame += 1

func advance(count: int, movie := true) -> void:
	for _i in count:
		arena.core_step(1)
		await capture("", movie)

func assert_state(test: bool, message: String) -> void:
	if not test:
		errors.append(message)
		push_error(message)

func normals(form: int) -> void:
	setup(bnb, lg, form, 65.0)
	var actor = arena.fighters[0]
	actor.set_form_index(form)
	await advance(16)
	var caught: Dictionary = {}
	var slots: Array = actor.get_normal_slots()
	for time in 180:
		# Press and release independently to use the regular buffered attack path.
		button(0, "attack", time % 4 == 0)
		arena.core_step(1)
		var segment: int = slots.find(actor.action)
		var pose: Dictionary = arena.actor_pose(actor)
		var active: bool = segment >= 0 and int(pose.get("cell", -1)) == actor.get_peak_cell(segment + 1)
		if active and not caught.has(segment):
			caught[segment] = true
			await capture("form%d_j%d" % [form + 1, segment + 1], true)
		else:
			await capture("", true)
	button(0, "attack", false)
	assert_state(caught.size() == 6, "attack chain rendered %d/6 for form %d" % [caught.size(), form + 1])

func skill(form: int, index: int, key: Array, duration: int) -> void:
	var distance := 156.0 if index != 0 or form != 0 else 235.0
	setup(bnb, lg, form, distance)
	var f = arena.fighters[0]
	f.set_form_index(form)
	f.qi = 300.0
	await advance(5)
	buttons(0, key, true)
	await advance(1)
	buttons(0, key, false)
	var action: String = f.action
	assert_state(f.move.has("effect_atlas"), "Expected authored effect for %s" % action)
	var target = arena.fighters[1]
	var frozen_at := -1
	var shattered_at := -1
	for t in duration:
		arena.core_step(1)
		var sample_at := 12 if form == 0 else 17
		if form == 0 and index == 2:
			sample_at = 27
		if form == 1 and index == 3:
			sample_at = 72
		if form == 1 and index == 4:
			sample_at = 50
		var name := "form%d_skill%d" % [form + 1, index + 1] if t == sample_at else ""
		if form == 1 and index == 3 and t == 24:
			await capture("form2_ultimate_cutin")
		if form == 0 and index == 2:
			if frozen_at < 0 and int(target.ext.get("frozen_ticks", 0)) > 0:
				frozen_at = t
			if shattered_at < 0 and arena.plugins.vfx.stage12_bursts.any(func(burst): return burst.kind == "shatter"):
				shattered_at = t
			if frozen_at >= 0 and t == frozen_at + 10:
				await capture("bnb_frozen")
			if shattered_at >= 0 and t == shattered_at + 17:
				await capture("bnb_shatter")
		await capture(name, true)
	if form == 0 and index == 2:
		assert_state(frozen_at >= 0 and shattered_at >= 0 and shattered_at + 17 < duration,
			"Bluebird Coffin freeze and shatter captured")

func awaken(left: int, profile: String, stage: int) -> void:
	setup(left, 0, stage, 132.0)
	var actor = arena.fighters[0]
	actor.qi = 300.0
	await advance(14)
	buttons(0, CHORD, true)
	await advance(18)
	buttons(0, CHORD, false)
	assert_state(actor.profile_id == profile, "Default chord awakens " + profile)
	await advance(17)
	await capture(profile + "_awakening_cutin", true)
	var passed := 0
	while arena.theater.is_freeze_active() and passed < 55:
		await advance(1)
		passed += 1
	await advance(26)
	await capture(profile + "_awakening", true)
	await advance(5)

func compare_stages() -> void:
	for stage in STAGES.size():
		setup(bnb, bnb, stage, 138.0)
		var recruits: Array = arena.fighters.duplicate()
		recruits[1].set_form_index(1)
		setup(0, lg, stage, 450.0)
		for i in 30:
			arena.update_camera()
		arena.fighters[0].x = 1940.0
		arena.fighters[1].x = 2460.0
		for i in recruits.size():
			var fighter = recruits[i]
			fighter.x = 2120.0 + i * 165.0
			fighter.face = 1
			if stage == 2 and i == 1:
				fighter.y = -152.0
				fighter.support_platform = fighter.platforms[0]
		var status: Array = arena.status_frames.duplicate(true)
		arena.status_frames.append(status[0].duplicate())
		arena.status_frames.append(status[1].duplicate())
		arena.fighters.append_array(recruits)
		arena.render_interp_alpha = 1.0
		await capture(STAGES[stage] + "_all_fighters")
		arena.fighters.resize(2)
		arena.status_frames = status

func run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty() or DisplayServer.get_name() == "headless":
		push_error("Run with OpenGL and -- <still directory> [video frame directory]")
		quit(2)
		return
	destination = args[0]
	video_dir = args[1] if args.size() > 1 else ""
	DirAccess.make_dir_recursive_absolute(destination)
	if not video_dir.is_empty():
		DirAccess.make_dir_recursive_absolute(video_dir)
	arena = load("res://main.tscn").instantiate()
	root.add_child(arena)
	arena.set_physics_process(false)
	arena.diagnostic_mode = true
	arena.input_bindings.restore_defaults("all")
	arena._sync_bindings_from_controller()
	arena.stage_motion = true
	root.size = Vector2i(1280, 720)
	root.content_scale_size = Vector2i(800, 600)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	root.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_EXPAND
	bnb = arena.ids.find("bnb")
	lg = arena.ids.find("lg")
	assert_state(arena.bindings[0][arena.KEYS.find("attack")] == KEY_J, "default attack remains J")
	assert_state(bnb >= 0 and lg >= 0, "BNB and LG available")
	if not errors.is_empty():
		quit(1)
		return
	arena.mode = 1
	arena.select_heroes = [bnb, bnb]
	arena.go("select")
	arena.select_heroes = [bnb, bnb]
	arena.ui_router.select_view.reset(arena, arena.ui_router)
	arena.ui_router.select_view.form_preview[1] = 1
	arena.ui_router.view_enter_t = 1.0
	await process_frame
	await capture("select")
	setup(bnb, lg, 0, 165.0)
	arena.fighters[0].qi = 300.0
	arena.fighters[1].qi = 300.0
	await capture("hud")
	arena.move_list_side = 0
	arena.move_list_page = 0
	arena.go("pause")
	arena.ui_router.view_enter_t = 1.0
	await capture("pause")
	await normals(0)
	for index in S1_KEYS.size():
		await skill(0, index, S1_KEYS[index], 140 if index == 2 else 62)
	setup(bnb, lg, 0, 120.0)
	button(0, "down", true)
	await advance(15)
	assert_state(arena.fighters[0].action == "防御", "BNB holds the authored ice ward")
	await capture("bnb_guard", true)
	button(0, "down", false)
	await awaken(bnb, "bnb2", 0)
	await normals(1)
	for index in S2_KEYS.size():
		await skill(1, index, S2_KEYS[index], 106 if index == 3 else 66)
	await awaken(lg, "lg2", 2)
	setup(lg, 0, 2, 125.0)
	var dragon = arena.fighters[0]
	dragon.hp = 0
	await advance(12)
	assert_state(dragon.profile_id == "lg3", "Lethal hit starts independent San Qi form")
	await capture("lg3_sanqi", true)
	await advance(28)
	await compare_stages()
	print("STAGE12_GL_RESULT stills_dir=", destination, " video_frames=", video_frame, " errors=", errors)
	quit(int(not errors.is_empty()))
