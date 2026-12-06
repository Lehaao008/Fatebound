extends SceneTree
## With the Windows PCK: --script tools/capture-w6-preview.gd -- run|combo|training|stills <output-directory>
## For video scenarios also enable --write-movie and --fixed-fps 60.

var arena
var fighters: Array
var scenario: String
var output: String
var tick := 0
var slots: Array[String] = []
var run_cells: Dictionary = {}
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
	if args.size() != 2 or args[0] not in ["run", "combo", "training", "stills"] or DisplayServer.get_name() == "headless":
		quit(2)
		return
	scenario = args[0]
	output = args[1]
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
	arena.chosen = [0, 1]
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
		setup(480.0 if scenario == "run" else 96.0)
	physics_frame.connect(step)


func setup(separation: float) -> void:
	fighters = arena.core_setup(separation)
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
			match tick:
				40: key(KEY_D, true)
				63:
					key(KEY_D, false)
					key(KEY_A, true)
				105: key(KEY_A, false)
				131: key(KEY_D, true)
				180: key(KEY_D, false)
			arena.core_step(1)
			if player.action == "走":
				var pose: Dictionary = arena.actor_pose(player)
				run_cells["%s/%d" % [pose.key, pose.cell]] = true
			if tick == 245:
				finish({"run_cells": run_cells.keys()}, run_cells.size() >= 16)
		"combo":
			if tick in range(36, 194, 2):
				tap(KEY_J)
			arena.core_step(1)
			if player.action in player.NORMAL_SLOTS and (slots.is_empty() or slots.back() != player.action):
				slots.append(player.action)
			if tick == 255:
				finish({"slots": slots, "hit_mask": player.normal_hits, "damage": player.damage_dealt},
					slots == player.NORMAL_SLOTS and player.normal_hits == 63 and player.damage_dealt > 0)
		"training":
			step_training(player, dummy)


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
		tap(KEY_F6)
		tap(KEY_F7)
		switched_in_place = (
			arena.fighters[0] == player and arena.fighters[1] == dummy and player.profile_id == "fy2"
			and player.movement.max_air_jumps == arena.training_jumps - 1
			and player.qi == arena.training_qi and arena.training_dummy == 1
		)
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
	if tick == 476:
		finish({"minimum_hp": min_hp, "final_hp": dummy.hp, "minimum_qi": min_qi, "final_qi": player.qi,
			"first_hp_recovery_tick": recovery_tick, "hp_full_tick": hp_full_tick, "qi_full_tick": qi_full_tick,
			"single_step": stepped, "hotkeys_changed_in_place": switched_in_place},
			(min_hp == 1.0 and dummy.hp == dummy.hp_max and hp_full_tick > recovery_tick and min_qi < 100.0
			and qi_full_tick > 0 and player.qi == 300.0 and stepped and switched_in_place))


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
	print("W6_CAPTURE ", scenario, " ", JSON.stringify(values))
	if physics_frame.is_connected(step):
		physics_frame.disconnect(step)
	call_deferred("close_capture", int(not passed))


func close_capture(status: int) -> void:
	fighters = []
	arena.free()
	quit(status)
