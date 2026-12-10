extends "res://tools/capture-stage12-proof.gd"
## Run in OpenGL with -- <still directory> <video directory> <Stage 12 synth script>.
## Each written frame follows one game tick. PCM starts are indexed to that frame.

const SYNTH := preload("res://scripts/battle/combat_sfx_synth.gd")
var audio_frames: Array[Dictionary] = []
var sample_paths := {}

func record_sample(cue: String, stream: AudioStream, pitch: float, gain: float) -> void:
	var id := stream.get_instance_id()
	if not sample_paths.has(id):
		var stem := "sample_%03d" % sample_paths.size()
		var path := destination.path_join(stem)
		if stream is AudioStreamWAV:
			if stream.format == AudioStreamWAV.FORMAT_QOA:
				path += ".qoa"
				var file := FileAccess.open(path, FileAccess.WRITE)
				if file == null:
					errors.append("Could not save " + cue)
					return
				file.store_buffer(stream.data)
			elif stream.format in [AudioStreamWAV.FORMAT_8_BITS, AudioStreamWAV.FORMAT_16_BITS]:
				path += ".wav"
				if stream.save_to_wav(path) != OK:
					errors.append("Could not save " + cue)
					return
			else:
				errors.append("Could not save " + cue)
				return
		elif stream is AudioStreamMP3:
			path += ".mp3"
			var file := FileAccess.open(path, FileAccess.WRITE)
			if file == null:
				errors.append("Could not save " + cue)
				return
			file.store_buffer(stream.data)
		else:
			errors.append("Unsupported audio stream " + cue)
			return
		sample_paths[id] = path.get_file()
	audio_frames.append({"frame": video_frame, "cue": cue, "file": sample_paths[id], "pitch": pitch, "gain_db": gain})

func run_form(form: int) -> void:
	setup(bnb, lg, 0, 650.0)
	var actor = arena.fighters[0]
	actor.set_form_index(form)
	button(0, "right", true)
	for frame in 53:
		arena.core_step(1)
		var name := "run%d_%02d" % [form, frame] if frame >= 12 and frame <= 45 and frame % 3 == 0 else ""
		await capture(name, true)
	button(0, "right", false)
	await advance(19)

func guard(hero: int, id: String) -> void:
	setup(hero, lg, 0, 175.0)
	button(0, "down", true)
	var frame_cell := -1
	for frame in range(1, 193):
		arena.core_step(1)
		var pose: Dictionary = arena.actor_pose(arena.fighters[0])
		var still := frame in [4, 16, 48, 96, 144, 192]
		if frame == 16:
			frame_cell = int(pose.get("cell", -1))
		if frame >= 16:
			assert_state(arena.fighters[0].action == "防御" and int(pose.get("cell", -2)) == frame_cell,
				"Guard remains fixed for %s at %d" % [id, frame])
		await capture("guard_%s_%03d" % [id, frame] if still else "", frame <= 28)
	button(0, "down", false)

func combo(form: int) -> void:
	var actor = arena.fighters[0]
	var target = arena.fighters[1]
	var pending := {}
	var captured := {}
	for frame in 205:
		button(0, "attack", frame % 3 == 0 and (actor.normal_hits & 32) == 0)
		var before: float = target.hp
		arena.core_step(1)
		var index: int = actor.get_normal_slots().find(actor.action)
		if index >= 0 and target.hp < before and not pending.has(index) and not captured.has(index):
			pending[index] = frame + 3
		var still := ""
		for slot in pending.keys():
			if pending[slot] == frame:
				still = "combo%d_j%d" % [form, int(slot) + 1]
				captured[slot] = true
				pending.erase(slot)
		await capture(still, true)
	button(0, "attack", false)
	assert_state(captured.size() == 6, "Form %d showed %d distinct clean contacts" % [form, captured.size()])

func clip(name: String, keys: Array, frames: int, markers: Array[int]) -> void:
	buttons(0, keys, true)
	for frame in frames:
		arena.core_step(1)
		if frame == 0:
			buttons(0, keys, false)
		var still := "%s_%03d" % [name, frame] if frame in markers else ""
		await capture(still, true)

func run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 3 or DisplayServer.get_name() == "headless":
		quit(2)
		return
	destination = args[0]
	video_dir = args[1]
	DirAccess.make_dir_recursive_absolute(destination)
	DirAccess.make_dir_recursive_absolute(video_dir)
	arena = load("res://main.tscn").instantiate()
	root.add_child(arena)
	arena.set_physics_process(false)
	arena.diagnostic_mode = true
	arena.input_bindings.restore_defaults("all")
	arena._sync_bindings_from_controller()
	arena.stage_motion = true
	arena.impact_audio.rng.seed = 1313
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	root.size = Vector2i(1280, 720)
	root.content_scale_size = Vector2i(800, 600)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	root.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_EXPAND
	bnb = arena.ids.find("bnb")
	lg = arena.ids.find("lg")
	var fy: int = arena.ids.find("fy")
	assert_state(arena.bindings[0][arena.KEYS.find("attack")] == KEY_J, "Default 1P attack is J")
	await process_frame
	arena.go("settings")
	arena.ui_router.view_enter_t = 1.0
	arena.ui_router.settings_modal.set_tab(arena, 3)
	arena.round_config.hp = 100
	arena.build_menu()
	for hp in [100, 200, 300, 500]:
		assert_state(arena.round_config.hp == hp, "Settings step is %d%%" % hp)
		await capture("hp_%d" % hp)
		if hp != 500:
			arena.change_round_config(0, 1)
			arena.build_menu()
	setup(fy, lg, 0, 145.0)
	arena.round_config.hp = 500
	arena.new_round()
	arena.go("fight")
	assert_state(arena.fighters[0].hp == 5000.0 and arena.fighters[0].qi == 0.0, "5000 HP and zero initial Qi")
	await capture("hp_5000_qi_0")
	arena.impact_audio.combat_sample_started.connect(record_sample)
	for form in 2:
		await run_form(form)
	await guard(bnb, "bnb")
	await guard(fy, "fy")
	await guard(lg, "lg")
	setup(bnb, lg, 0, 220.0)
	await advance(8)
	await combo(0)
	setup(bnb, lg, 0, 140.0)
	button(0, "jump", true)
	await advance(1)
	button(0, "jump", false)
	await advance(8)
	await clip("ice_fan", ["attack"], 54, [9, 17, 24])
	setup(bnb, lg, 0, 165.0)
	arena.fighters[0].qi = 300.0
	await clip("storm", ["up", "skill"], 96, [18, 32, 50])
	setup(bnb, lg, 0, 155.0)
	arena.fighters[0].qi = 300.0
	await clip("coffin", ["up", "super"], 150, [18, 31, 46, 62, 84, 107])
	setup(bnb, lg, 2, 68.0)
	var actor = arena.fighters[0]
	actor.qi = 300.0
	buttons(0, CHORD, true)
	await advance(18)
	buttons(0, CHORD, false)
	assert_state(actor.profile_id == "bnb2", "J+K activates BNB2")
	await advance(21)
	await capture("bnb2_awakening")
	await advance(72)
	await combo(1)
	actor.qi = 300.0
	await clip("baixiang", ["super"], 125, [18, 43, 61, 85])
	setup(fy, lg, 0, 66.0)
	arena.round_config.hp = 500
	arena.new_round()
	arena.fighters[0].x = 2165.0
	arena.fighters[1].x = 2231.0
	arena.go("fight")
	actor = arena.fighters[0]
	actor.qi = 300.0
	await advance(24)
	await capture("fy_300_hud")
	assert_state(not actor.can_awaken() and not actor.can_manual_transform(), "FY has no active transformation")
	actor.hp = 1.0
	button(1, "attack", true)
	await advance(1)
	button(1, "attack", false)
	for frame in 102:
		arena.core_step(1)
		await capture("cicada_%03d" % frame if frame in [10, 20, 30, 45, 60, 80] else "", true)
	assert_state(actor.profile_id == "fy2" and actor.hp == 2500.0, "Lethal strike revives FY2 with 2500 HP")
	await advance(maxi(0, 1512 - video_frame))
	var synth := SYNTH.new()
	for cue in SYNTH.ICE_CUES + ["heavy_hit"]:
		var wav: AudioStreamWAV = synth.synthesize_cue(cue)
		assert_state(wav.save_to_wav(destination.path_join("spectrum_" + cue + ".wav")) == OK, "Saved PCM for " + cue)
	var legacy_script := GDScript.new()
	legacy_script.source_code = FileAccess.get_file_as_string(args[2]).replace("\r\n", "\n").trim_prefix("class_name CombatSfxSynth\n")
	if legacy_script.reload() == OK:
		var legacy_wave: AudioStreamWAV = legacy_script.new().synthesize_cue("ice_beam")
		assert_state(legacy_wave.save_to_wav(destination.path_join("spectrum_stage12_ice_beam.wav")) == OK, "Saved the actual Stage 12 beam PCM")
	else:
		assert_state(false, "Stage 12 synth source must be readable")
	var report := FileAccess.open(destination.path_join("capture.json"), FileAccess.WRITE)
	report.store_string(JSON.stringify({"samples": audio_frames, "frames": video_frame, "errors": errors}, "\t"))
	print("STAGE13_GL frames=", video_frame, " samples=", audio_frames.size(), " errors=", errors)
	quit(int(not errors.is_empty()))
