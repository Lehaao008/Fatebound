extends SceneTree
## Run with the Windows release PCK, --fixed-fps 60 and --write-movie.

const PROFILES := ["fy", "fy2", "lg", "lg2", "lg3"]
const RUN_CELLS := [1, 5, 9, 13]
const CAMERA_SCR_MIN := 32.0
const CAMERA_SCR_MAX := 768.0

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
	for profile in ["fy", "lg"]:
		await capture_state_scale_chain(profile)
	await capture_camera()
	await capture_ground_shunpo()
	await capture_close_crossup_shunpo()
	await capture_air_chase()
	var report := FileAccess.open(output.path_join("frames.json"), FileAccess.WRITE)
	if report == null:
		quit(2)
		return
	report.store_line(JSON.stringify({"frames": frames, "errors": errors, "capture_hz": 60}, "\t"))
	report.close()
	for error in errors:
		push_error(error)
	print("S7_RENDER_CAPTURE ", frames.size(), " frames, ", movie_tick, " simulation ticks, ", errors.size(), " errors")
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
	var actor_scr_x: float = arena.scr(actor.x, actor.y).x
	var opponent_scr_x: float = arena.scr(opponent.x, opponent.y).x
	frames.append({"group": group, "label": label, "file": filename, "tick": movie_tick,
		"profile": actor.profile_id, "action": actor.action, "cell": arena.actor_pose(actor).get("cell", -1),
		"opponent_action": opponent.action, "separation": absf(actor.x - opponent.x), "zoom": arena.zoom_factor,
		"actor_x": actor.x, "opponent_x": opponent.x, "actor_face": actor.face, "opponent_face": opponent.face,
		"actor_scr_x": actor_scr_x, "opponent_scr_x": opponent_scr_x,
		"actor_y": actor.y, "opponent_y": opponent.y, "actor_hp": actor.hp, "opponent_hp": opponent.hp,
		"combo": actor.combo, "dash_remaining": actor.dash_remaining,
		"width": image.get_width(), "height": image.get_height()})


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


func capture_state_scale_chain(profile: String) -> void:
	var tag := profile.to_upper()
	# 1-3: Standing -> Jump takeoff -> Airborne apex
	setup(profile, 220.0)
	var got_stand := false
	var got_takeoff := false
	var got_air := false
	for tick in 56:
		await advance({"jump": true} if tick == 14 else {})
		if not got_stand and tick == 10 and pair[0].action == "站立":
			got_stand = true
			await save_frame("jump_air_hit_scale_strip", "%s   Standing" % tag)
		elif not got_takeoff and tick > 14 and pair[0].y < -10.0 and pair[0].vy < 0.0:
			got_takeoff = true
			await save_frame("jump_air_hit_scale_strip", "%s   Jump takeoff" % tag)
		elif got_takeoff and not got_air and pair[0].y < -70.0 and absf(pair[0].vy) <= 3.5:
			got_air = true
			await save_frame("jump_air_hit_scale_strip", "%s   Airborne" % tag)
	if not got_stand:
		errors.append("%s scale chain missing Standing frame" % tag)
	if not got_takeoff:
		errors.append("%s scale chain missing Jump takeoff frame" % tag)
	if not got_air:
		errors.append("%s scale chain missing Airborne frame" % tag)

	# 4-5: Hitstun (被打) -> Launched airborne (击飞) from opponent's real attacks
	setup(profile, 96.0)
	var got_hitstun := false
	var got_launch := false
	for tick in 190:
		var p2_tap := {"attack": true} if tick >= 14 and tick < 160 and not got_launch else {}
		await advance({}, {}, p2_tap, {})
		if not got_hitstun and pair[0].action == "被打":
			got_hitstun = true
			await save_frame("jump_air_hit_scale_strip", "%s   Hitstun" % tag)
		if not got_launch and pair[0].action.begins_with("击飞") and pair[0].y < -35.0:
			got_launch = true
			await save_frame("jump_air_hit_scale_strip", "%s   Launched" % tag)
			break
	if not got_hitstun:
		errors.append("%s scale chain missing Hitstun (被打) frame" % tag)
	if not got_launch:
		errors.append("%s scale chain missing Launched (击飞) frame" % tag)

	# 6: Skill 2 (砍技2, W+J)
	setup(profile, 110.0)
	var got_skill2 := false
	for tick in 48:
		var trigger := tick == 14
		await advance({"attack": true} if trigger else {}, {"up": true} if trigger else {})
		if not got_skill2 and pair[0].action == "砍技2" and pair[0].elapsed >= 4:
			got_skill2 = true
			await save_frame("jump_air_hit_scale_strip", "%s   Skill2 (W+J)" % tag)
			break
	if not got_skill2:
		errors.append("%s scale chain missing Skill2 (砍技2 / W+J) frame" % tag)


func capture_camera() -> void:
	setup("fy", 120.0)
	var min_sx0 := INF
	var max_sx0 := -INF
	var min_sx1 := INF
	var max_sx1 := -INF
	var offscreen_tick := -1
	var offscreen_detail := ""
	for tick in 255:
		var away: bool = tick >= 25 and tick < 69
		var toward: bool = tick >= 120 and tick < 162
		var a_move := {"left": true} if away else ({"right": true} if toward else {})
		var b_move := {"right": true} if away else ({"left": true} if toward else {})
		await advance({}, a_move, {}, b_move)
		var sx0: float = arena.scr(pair[0].x, pair[0].y).x
		var sx1: float = arena.scr(pair[1].x, pair[1].y).x
		min_sx0 = minf(min_sx0, sx0)
		max_sx0 = maxf(max_sx0, sx0)
		min_sx1 = minf(min_sx1, sx1)
		max_sx1 = maxf(max_sx1, sx1)
		if offscreen_tick < 0 and (sx0 < CAMERA_SCR_MIN or sx0 > CAMERA_SCR_MAX or sx1 < CAMERA_SCR_MIN or sx1 > CAMERA_SCR_MAX):
			offscreen_tick = movie_tick
			offscreen_detail = "tick %d: 1P scr_x=%.1f, 2P scr_x=%.1f, sep=%.1f, zoom=%.3f" % [
				movie_tick, sx0, sx1, absf(pair[0].x - pair[1].x), arena.zoom_factor]
		if tick in [12, 46, 113, 146, 238]:
			var gap := absf(pair[0].x - pair[1].x)
			await save_frame("camera_near_far_stage_strip", "Distance %d px   zoom %.3f" % [roundi(gap), arena.zoom_factor])
			if tick == 113 and arena.zoom_factor > 0.76:
				errors.append("Far camera failed to settle")
			if tick in [12, 238] and arena.zoom_factor < 1.04:
				errors.append("Near camera failed to settle")
	if offscreen_tick >= 0:
		errors.append("Camera off-screen violation (must stay in [%.1f, %.1f]): first at %s; ranges 1P=[%.1f..%.1f] 2P=[%.1f..%.1f]" % [
			CAMERA_SCR_MIN, CAMERA_SCR_MAX, offscreen_detail, min_sx0, max_sx0, min_sx1, max_sx1])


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


func capture_close_crossup_shunpo() -> void:
	setup("fy", 90.0)
	var start_face: int = pair[0].face
	var initial_hp: float = pair[1].hp
	var got_before := false
	var crossed := false
	var arrived_tick := -1
	var j1_hit := false
	for tick in 85:
		var a_tap := {}
		var a_held := {}
		if tick == 16:
			a_tap = {"dash": true}
			a_held = {"down": true}
		elif arrived_tick >= 0 and not j1_hit:
			var sep_now: float = absf(pair[0].x - pair[1].x)
			if sep_now > 92.0 and tick < arrived_tick + 12:
				a_held = {"left": true} if pair[0].x > pair[1].x else {"right": true}
			else:
				a_tap = {"attack": true}
		await advance(a_tap, a_held)
		if not got_before and tick == 15:
			got_before = true
			var sep_before: float = absf(pair[0].x - pair[1].x)
			if sep_before > 100.0:
				errors.append("Cross-up setup separation %.1f exceeded 100 px" % sep_before)
			await save_frame("shunpo_vanish_and_air_chase_strip", "Cross-up   close %d px before S+L" % roundi(sep_before))
		if tick > 16 and not crossed and pair[0].action != "瞬步":
			crossed = true
			arrived_tick = tick
			var landing_sep: float = absf(pair[0].x - pair[1].x)
			var behind: bool = (pair[0].x - pair[1].x) * float(start_face) > 0.0
			var turned: bool = pair[0].face == -start_face
			if not behind:
				errors.append("Close S+L did not cross behind opponent")
			if landing_sep < 110.0:
				errors.append("Close S+L landing separation %.1f < 110 px" % landing_sep)
			if not turned:
				errors.append("Close S+L did not auto-turn to face opponent (face=%d, start=%d)" % [pair[0].face, start_face])
			await save_frame("shunpo_vanish_and_air_chase_strip", "Cross-up   behind %d px, auto-turn" % roundi(landing_sep))
		if crossed and not j1_hit and pair[1].hp < initial_hp:
			j1_hit = true
			await save_frame("shunpo_vanish_and_air_chase_strip", "Cross-up   auto-turn J1 hit")
			break
	if not crossed:
		errors.append("Close cross-up S+L did not complete")
	if not j1_hit:
		errors.append("Close cross-up follow-up J1 did not connect")


func capture_air_chase() -> void:
	setup("fy", 96.0)
	var launched := false
	var launch_combo := 0
	var hp_after_launch := 0.0
	var chase_started := false
	var chase_arrived := false
	var air_hit := false
	var chase_start_tick := -1
	for tick in 230:
		var a_tap := {}
		var a_held := {}
		if not launched:
			if tick >= 14 and tick < 170:
				if pair[0].combo >= 2 and pair[0].action == "砍2":
					a_tap = {"attack": true}
					a_held = {"up": true}
				else:
					a_tap = {"attack": true}
		elif not chase_started:
			a_tap = {"dash": true}
		elif chase_arrived and not air_hit:
			a_tap = {"attack": true}
			a_held = {"right": true} if pair[1].x >= pair[0].x else {"left": true}
		await advance(a_tap, a_held)
		if not launched and pair[1].action.begins_with("击飞") and pair[1].y < -40.0:
			launched = true
			launch_combo = pair[0].combo
			hp_after_launch = pair[1].hp
			await save_frame("shunpo_vanish_and_air_chase_strip", "Air chase   real launch (combo %d)" % launch_combo)
		elif launched and not chase_started and pair[0].action == "瞬步":
			chase_started = true
			chase_start_tick = tick
			await save_frame("shunpo_vanish_and_air_chase_strip", "Air chase   L pursuit launch")
		elif chase_started and not chase_arrived and (pair[0].dash_remaining == 1 or (tick > chase_start_tick and pair[0].action != "瞬步")):
			chase_arrived = true
			if pair[0].y >= -15.0:
				errors.append("Air chase arrival was not airborne (actor_y=%.1f)" % pair[0].y)
			await save_frame("shunpo_vanish_and_air_chase_strip", "Air chase   arrival by airborne foe")
		elif chase_arrived and not air_hit and pair[1].hp < hp_after_launch:
			air_hit = true
			if pair[0].combo < 2 or pair[0].combo <= launch_combo:
				errors.append("Air chase aerial hit did not extend true combo (combo=%d, launch_combo=%d)" % [pair[0].combo, launch_combo])
			await save_frame("shunpo_vanish_and_air_chase_strip", "Air chase   aerial hit (combo %d)" % pair[0].combo)
			break
	if not launched:
		errors.append("Air chase failed to launch opponent into 击飞 (y < -40) with real attack")
	if not chase_started:
		errors.append("Air chase L pursuit did not trigger after real launch")
	if not chase_arrived:
		errors.append("Air chase did not arrive beside airborne opponent")
	if not air_hit:
		errors.append("Air chase did not produce a clean aerial true-combo hit")
