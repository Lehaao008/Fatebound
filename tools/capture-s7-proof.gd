extends SceneTree
## Run with the Windows release PCK, --fixed-fps 60 and --write-movie.

const PROFILES := ["fy", "fy2", "lg", "lg2", "lg3"]
const RUN_CELLS := [1, 5, 9, 13]

var arena
var pair: Array
var output: String
var frames: Array[Dictionary] = []
var errors: Array[String] = []
var movie_tick := 0


func _initialize() -> void:
	call_deferred("run")


func run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 1 or DisplayServer.get_name() == "headless":
		quit(2)
		return
	output = args[0]
	if DirAccess.make_dir_recursive_absolute(output) != OK:
		quit(2)
		return
	arena = load("res://main.tscn").instantiate()
	root.add_child(arena)
	arena.set_physics_process(false)
	arena.mode = 1
	arena.round_config = {"hp": 100, "time": 99, "boxes": false, "step": false, "wins": 2}
	for profile in PROFILES:
		await capture_run(profile)
	for profile in ["fy", "lg"]:
		await capture_combo(profile)
	await capture_camera()
	await capture_ground_shunpo()
	await capture_air_chase()
	var report := FileAccess.open(output.path_join("frames.json"), FileAccess.WRITE)
	if report == null:
		quit(2)
		return
	report.store_line(JSON.stringify({"frames": frames, "errors": errors, "capture_hz": 60}, "\t"))
	report.close()
	for error in errors:
		push_error(error)
	print("S7_RENDER_CAPTURE ", frames.size(), " frames, ", movie_tick, " simulation ticks")
	for player in arena.impact_audio.voices + arena.impact_audio.speech + [arena.impact_audio.bgm_player]:
		player.stop()
	pair.clear()
	arena.queue_free()
	await process_frame
	quit(int(not errors.is_empty()))


func setup(profile: String, separation: float) -> void:
	arena.chosen = [0, 1] if profile.begins_with("fy") else [1, 0]
	pair = arena.core_setup(separation)
	arena.battle_qa.test_profile(pair[0], profile)
	var center: float = (float(arena.stage_data.left) + float(arena.stage_data.right)) * 0.5
	pair[0].x = center - separation * 0.5
	pair[1].x = center + separation * 0.5
	arena.camera = center
	for tick in 150:
		arena.update_camera()


func advance(p1_taps: Dictionary = {}, p1_held: Dictionary = {}, p2_taps: Dictionary = {}, p2_held: Dictionary = {}) -> void:
	await process_frame
	arena.taps = [p1_taps, p2_taps]
	arena.held = [p1_held, p2_held]
	arena.core_step(1)
	arena.queue_redraw()
	movie_tick += 1


func save_frame(group: String, label: String) -> void:
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	var filename := "%04d.png" % movie_tick
	if image == null or image.save_png(output.path_join(filename)) != OK:
		errors.append("Could not save %s at %d" % [label, movie_tick])
		return
	var actor = pair[0]
	var opponent = pair[1]
	frames.append({"group": group, "label": label, "file": filename, "tick": movie_tick,
		"profile": actor.profile_id, "action": actor.action, "cell": arena.actor_pose(actor).get("cell", -1),
		"opponent_action": opponent.action, "separation": absf(actor.x - opponent.x), "zoom": arena.zoom_factor,
		"actor_y": actor.y, "opponent_y": opponent.y, "opponent_hp": opponent.hp,
		"dash_remaining": actor.dash_remaining, "width": image.get_width(), "height": image.get_height()})


func capture_run(profile: String) -> void:
	setup(profile, 590.0)
	var seen := {}
	for tick in 64:
		await advance({}, {"right": true} if tick >= 10 and tick < 48 else {})
		var pose: Dictionary = arena.actor_pose(pair[0])
		var cell := int(pose.get("cell", -1))
		if str(pose.get("key", "")).ends_with("-run") and cell in RUN_CELLS and not seen.has(cell):
			seen[cell] = true
			await save_frame("run_garments_strip", "%s   run cell %02d" % [profile.to_upper(), cell])
	if seen.size() != RUN_CELLS.size():
		errors.append("Incomplete sprint sample for " + profile)


func capture_combo(profile: String) -> void:
	setup(profile, 96.0)
	var hits := 0
	for tick in 202:
		var before: int = pair[0].normal_hits
		await advance({"attack": true} if tick >= 20 and tick < 160 else {})
		if pair[0].normal_hits & ~before:
			hits += 1
			await save_frame("normal_6hit_contact_strip", "%s   hit %d / 6" % [profile.to_upper(), hits])
	if hits != 6:
		errors.append("Incomplete six-hit sample for %s: %d" % [profile, hits])


func capture_camera() -> void:
	setup("fy", 120.0)
	for tick in 255:
		var away: bool = tick >= 25 and tick < 69
		var toward: bool = tick >= 120 and tick < 162
		var a_move := {"left": true} if away else ({"right": true} if toward else {})
		var b_move := {"right": true} if away else ({"left": true} if toward else {})
		await advance({}, a_move, {}, b_move)
		if tick in [12, 46, 113, 146, 238]:
			var gap := absf(pair[0].x - pair[1].x)
			await save_frame("camera_near_far_stage_strip", "Distance %d px   zoom %.3f" % [roundi(gap), arena.zoom_factor])
			if tick == 113 and arena.zoom_factor > 0.76:
				errors.append("Far camera failed to settle")
			if tick in [12, 238] and arena.zoom_factor < 1.04:
				errors.append("Near camera failed to settle")


func capture_ground_shunpo() -> void:
	setup("fy", 580.0)
	var start: float = pair[0].x
	for tick in 105:
		await advance({"dash": true} if tick == 26 else {}, {"right": true} if tick == 26 else {})
		match tick:
			25: await save_frame("shunpo_vanish_and_air_chase_strip", "Ground   before shunpo")
			26: await save_frame("shunpo_vanish_and_air_chase_strip", "Ground   departure, hidden")
			27: await save_frame("shunpo_vanish_and_air_chase_strip", "Ground   transit, hidden")
			28: await save_frame("shunpo_vanish_and_air_chase_strip", "Ground   arrival flash")
			32: await save_frame("shunpo_vanish_and_air_chase_strip", "Ground   afterimages")
		if tick == 29 and not is_equal_approx(pair[0].x - start, 480.0):
			errors.append("Ground shunpo did not travel 480 px")


func capture_air_chase() -> void:
	setup("fy", 220.0)
	var hit := false
	var initial_hp: float = pair[1].hp
	for tick in 133:
		var a_tap := {"dash": true} if tick == 32 else ({"attack": true} if tick == 35 else {})
		await advance(a_tap, {"up": true} if tick == 32 else {}, {"jump": true} if tick == 18 else {})
		match tick:
			12: await save_frame("jump_air_hit_scale_strip", "Standing reference")
			28: await save_frame("jump_air_hit_scale_strip", "Rising, before the chase")
			32: await save_frame("shunpo_vanish_and_air_chase_strip", "Air chase   launch")
			34: await save_frame("shunpo_vanish_and_air_chase_strip", "Air chase   arrival by opponent")
			36: await save_frame("jump_air_hit_scale_strip", "Aerial attack startup")
			112: await save_frame("jump_air_hit_scale_strip", "Recovered on the ground")
		if not hit and pair[1].hp < initial_hp:
			hit = true
			await save_frame("jump_air_hit_scale_strip", "Clean airborne hit and reaction")
	if not hit:
		errors.append("Air chase did not produce a clean hit")
