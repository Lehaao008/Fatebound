extends SceneTree
## With the Windows PCK: --script tools/capture-w6-preview.gd -- run|combo|training|stills <output-directory> [profile]
## For video scenarios also enable --write-movie and --fixed-fps 60.

var arena
var fighters: Array
var scenario: String
var output: String
var profile := "fy"
var tick := 0
var slots: Array[String] = []
var run_cells: Dictionary = {}
var turn_cells: Array[int] = []
var micro_leads: Array[int] = []
var cadence: Array[int] = []
var last_run_cell := -1
var last_cell_change := 0
var contacts: Array[Dictionary] = []
var neutral_between_hits := false
var qi_levels: Array[int] = []
var min_hp := INF
var min_qi := INF
var previous_hp := 0.0
var previous_qi := 0.0
var recovery_tick := -1
var hp_full_tick := -1
var qi_full_tick := -1
var switched_in_place := false
var stepped := false


func _initialize() -> void:
	call_deferred("run")


func run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() not in [2, 3] or args[0] not in ["run", "combo", "training", "stills"] or DisplayServer.get_name() == "headless":
		quit(2)
		return
	scenario = args[0]
	output = args[1]
	if args.size() == 3:
		profile = args[2]
	if profile not in ["fy", "fy2", "lg", "lg2", "lg3"]:
		quit(2)
		return
	if DirAccess.make_dir_recursive_absolute(output) != OK:
		quit(2)
		return
	arena = load("res://main.tscn").instantiate()
	root.add_child(arena)
	arena.set_physics_process(false)
	arena.bindings = arena.DEFAULT_BINDINGS.duplicate(true)
	arena.round_config = {"hp":100, "time":99, "boxes":false, "step":false, "wins":2}
	arena.stage_motion = false
	arena.mode = 1
	arena.chosen = [0, 1] if profile.begins_with("fy") else [1, 0]
	if scenario == "stills":
		await capture_stills()
		return
	if scenario == "training":
		arena.dispatch("training")
		arena.training_distance = 96.0
		arena.training_dummy = 0
		arena.begin_match()
		fighters = arena.fighters
	else:
		setup(620.0 if scenario == "run" else 106.0)
	physics_frame.connect(step)


func setup(separation: float) -> void:
	fighters = arena.core_setup(separation)
	arena.battle_qa.test_profile(fighters[0], profile)
	fighters[0].x = 1600.0 - separation * 0.5
	fighters[1].x = 1600.0 + separation * 0.5
	arena.camera = 1600.0
	for settle in 200:
		arena.update_camera()


func key(code: Key, pressed: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.pressed = pressed
	arena._input(event)


func tap(code: Key) -> void:
	key(code, true)
	key(code, false)


func step() -> void:
	tick += 1
	var player = fighters[0]
	var dummy = fighters[1]
	match scenario:
		"run":
			step_run(player)
		"combo":
			step_combo(player, dummy)
		"training":
			step_training(player, dummy)


func step_run(player) -> void:
	match tick:
		32: key(KEY_D, true)
		75: key(KEY_D, false)
		76: key(KEY_A, true)
		123: key(KEY_A, false)
		149, 167, 185, 203: key(KEY_D, true)
		155, 173, 191, 209: key(KEY_D, false)
	arena.core_step(1)
	if player.action == "走":
		var pose: Dictionary = arena.actor_pose(player)
		if str(pose.key).ends_with("-run"):
			run_cells[int(pose.cell)] = true
			if tick < 75 and int(pose.cell) != last_run_cell:
				if last_cell_change > 0:
					cadence.append(tick - last_cell_change)
				last_run_cell = int(pose.cell)
				last_cell_change = tick
			if tick >= 149 and (tick - 149) % 18 == 1:
				micro_leads.append(int(pose.cell))
		if tick in [76, 77, 78] and str(pose.key).ends_with("-move-trans"):
			turn_cells.append(int(pose.cell))
	if tick == 239:
		var alternating := micro_leads in [[0, 8, 0, 8], [8, 0, 8, 0]]
		finish({"profile": profile, "run_cells": run_cells.keys(), "turn_cells": turn_cells,
			"micro_leads": micro_leads, "run_ticks_per_cell": cadence},
			run_cells.size() == 16 and turn_cells == [9, 12, 15] and alternating
			and cadence.size() >= 16 and cadence.min() == 2 and cadence.max() == 2)


func step_combo(player, dummy) -> void:
	if tick in range(36, 194, 2):
		tap(KEY_J)
	var previous_hits: int = player.normal_hits
	arena.core_step(1)
	if player.action in player.NORMAL_SLOTS and (slots.is_empty() or slots.back() != player.action):
		slots.append(player.action)
	if player.normal_hits != previous_hits and player.normal_hits > 0:
		var pose: Dictionary = arena.actor_pose(player)
		var body_gap: float = absf(player.x - dummy.x) - player.pushbox_half_width - dummy.pushbox_half_width
		contacts.append({"tick": tick, "slot": player.action, "cell": pose.cell,
			"attacker_x": player.x, "defender_x": dummy.x, "pushbox_gap": body_gap})
	if player.normal_hits > 0 and player.normal_hits < 63 and dummy.action == "站立":
		neutral_between_hits = true
	if tick == 255:
		var peaks_locked := contacts.size() == 6
		var spacing_passed := contacts.size() == 6
		for contact in contacts:
			peaks_locked = peaks_locked and int(contact.cell) == 9
			spacing_passed = spacing_passed and float(contact.pushbox_gap) >= 16.0 and float(contact.pushbox_gap) <= 30.0
		finish({"profile": profile, "slots": slots, "hit_mask": player.normal_hits, "damage": player.damage_dealt,
			"contacts": contacts, "defender_returned_to_neutral": neutral_between_hits},
			slots == player.NORMAL_SLOTS and player.normal_hits == 63 and peaks_locked and spacing_passed and not neutral_between_hits)


func step_training(player, dummy) -> void:
	if tick in [10, 29]:
		tap(KEY_F2)
	if tick == 20:
		tap(KEY_PERIOD)
	if tick == 36:
		tap(KEY_J)
	# Put the dummy in lethal range just before the real hit. The game owns every subsequent value.
	if player.action == "砍1" and player.elapsed + 1 == int(player.move.hit_frames[0]) and player.damage_dealt == 0:
		dummy.hp = 15.0
	if tick == 180:
		key(KEY_S, true)
		tap(KEY_I)
		key(KEY_S, false)
	if tick == 430:
		tap(KEY_F3)
		tap(KEY_F5)
		tap(KEY_F7)
		switched_in_place = (
			arena.fighters[0] == player and arena.fighters[1] == dummy and player.profile_id == "fy2"
			and player.movement.max_air_jumps == arena.training_jumps - 1
			and player.qi == arena.training_qi and arena.training_dummy == 1
		)
		qi_levels.append(arena.training_qi)
	if tick in [450, 495, 540, 585]:
		tap(KEY_F6)
		if player.qi == arena.training_qi:
			qi_levels.append(arena.training_qi)
	var before: int = arena.trace_tick
	arena.core_step(1)
	if tick == 20:
		stepped = arena.trace_tick == before + 1
	if player.damage_dealt > 0 and tick < 180:
		min_hp = minf(min_hp, dummy.hp)
		if dummy.hp > previous_hp and previous_hp == 1.0 and recovery_tick < 0:
			recovery_tick = tick
		if recovery_tick > 0 and dummy.hp == dummy.hp_max and hp_full_tick < 0:
			hp_full_tick = tick
	previous_hp = dummy.hp
	if tick >= 180 and tick < 430:
		min_qi = minf(min_qi, player.qi)
		if min_qi < 300.0 and previous_qi < 300.0 and player.qi == 300.0 and qi_full_tick < 0:
			qi_full_tick = tick
	previous_qi = player.qi
	if tick == 630:
		finish({"minimum_hp": min_hp, "final_hp": dummy.hp, "minimum_qi": min_qi, "final_qi": player.qi,
			"first_hp_recovery_tick": recovery_tick, "hp_full_tick": hp_full_tick, "qi_full_tick": qi_full_tick,
			"single_step": stepped, "hotkeys_changed_in_place": switched_in_place, "f6_levels": qi_levels},
			(min_hp == 1.0 and dummy.hp == dummy.hp_max and hp_full_tick > recovery_tick and min_qi < 100.0
			and qi_full_tick > 0 and player.qi == 300.0 and stepped and switched_in_place
			and qi_levels == [300, 200, 100, 0, 300]))


func capture_stills() -> void:
	var values := {}
	for distance in [300, 600, 900]:
		setup(float(distance))
		arena.queue_redraw()
		await RenderingServer.frame_post_draw
		var image := root.get_texture().get_image()
		if image.save_png(output.path_join("sep%d.png" % distance)) != OK:
			quit(1)
			return
		values[str(distance)] = {"zoom": arena.zoom_factor, "floor_y": arena.scr(1600, 22).y}
	finish(values, true)


func finish(values: Dictionary, passed: bool) -> void:
	var file := FileAccess.open(output.path_join(scenario + ".json"), FileAccess.WRITE)
	if file == null:
		quit(2)
		return
	values["passed"] = passed
	file.store_line(JSON.stringify(values, "	"))
	file.close()
	print("R5_CAPTURE ", scenario, " ", JSON.stringify(values))
	if physics_frame.is_connected(step):
		physics_frame.disconnect(step)
	call_deferred("close_capture", int(not passed))


func close_capture(status: int) -> void:
	for player in arena.impact_audio.voices + arena.impact_audio.speech + [arena.impact_audio.bgm_player]:
		player.stop()
	fighters = []
	arena.queue_free()
	await process_frame
	await create_timer(0.15).timeout
	quit(status)
