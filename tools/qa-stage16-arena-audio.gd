extends SceneTree
## Playback through Arena input bindings and real combat ticks, with a live audio driver.

const FORMS := ["fy", "fy2", "lg", "lg2", "lg3", "bnb", "bnb2"]
const FORM_INDEX := {"fy": 0, "fy2": 1, "lg": 0, "lg2": 1, "lg3": 2, "bnb": 0, "bnb2": 1}
const OLD_COMBAT := [
	"blade_swing", "sword_swing", "sword_fly", "hit_light", "hit_mid", "hit_heavy",
	"hit_launch", "hit_break", "heavy_hit", "guard", "guard_clang", "parry",
	"guard_crush", "guard_crush_shatter", "dash_whoosh", "blood_dash", "dragon_punch",
	"ice_slash", "ice_heavy", "ice_bolt", "ice_beam", "ice_mist", "ice_vortex",
	"ice_swordwave", "ice_columns", "ice_burial", "super_freeze", "ult_charge",
]
var arena
var audio
var capture := AudioEffectCapture.new()
var label := ""
var events: Array[String] = []
var lines: Array[String] = []
var failures: Array[String] = []
var output := ""
var frame := 0

func _initialize() -> void:
	call_deferred("_run")

func check(ok: bool, description: String) -> void:
	if not ok:
		failures.append(label + " " + description)

func key(side: int, action: String, down: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = arena.bindings[side][arena.KEYS.find(action)]
	event.physical_keycode = event.keycode
	event.pressed = down
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func setup(name: String, profile: String, side: int, meter: float, distance: float = 67.0) -> void:
	label = name
	frame = 0
	events.clear()
	arena.mode = 1
	arena.training = false
	arena.diagnostic_mode = false
	arena.arcade_match = false
	arena.view = "fight"
	var family := profile.trim_suffix("2").trim_suffix("3")
	var opponent := "lg" if family == "fy" else "fy"
	arena.chosen = [arena.ids.find(family), arena.ids.find(opponent)]
	if side == 1:
		arena.chosen.reverse()
	arena.stage_index = 0
	arena.stage_data = arena.stages[0]
	arena.round_config = {"hp": 300, "time": 99, "boxes": false, "step": false, "wins": 2}
	arena.source_rng.seed = 16016
	arena.taps = [{}, {}]
	arena.new_round()
	audio.bgm_player.stop()
	for i in 2:
		arena.fighters[i].x = 1550.0 + distance * i
		arena.fighters[i].face = 1 if i == 0 else -1
	arena.fighters[side].set_form_index(FORM_INDEX[profile])
	arena.fighters[side].qi = meter
	if profile == "lg3":
		arena.fighters[side].lg_berserk = int(arena.v5_rules.lg_berserk_ticks)
	audio.rng.seed = 16019
	check(arena.fighters[side].profile_id == profile, "profile setup")
	capture.clear_buffer()

func frames(count: int) -> void:
	for i in count:
		await physics_frame
		frame += 1
		arena.core_step(1)
		audio.tick_audio()

func tap(side: int, action: String, direction := "") -> void:
	if not direction.is_empty():
		key(side, direction, true)
	key(side, action, true)
	await frames(1)
	key(side, action, false)
	if not direction.is_empty():
		key(side, direction, false)

func count(prefix: String) -> int:
	var total := 0
	for cue in events:
		total += int(cue.begins_with(prefix))
	return total

func no_legacy() -> void:
	for cue in events:
		check(cue not in OLD_COMBAT, "legacy cue " + cue)

func normal(profile: String) -> void:
	setup(profile + "-attack", profile, 0, 0)
	var before: float = arena.fighters[1].hp
	await tap(0, "attack")
	await frames(34)
	check(arena.fighters[1].hp < before, "normal changes target HP")
	check(count(profile + "/hit_") == 1, "one contact cue")
	check(events.size() == 2, "one strike and one contact")
	no_legacy()
	save_capture()

func guard(profile: String) -> void:
	setup(profile + "-guard", profile, 1, 0)
	var defender = arena.fighters[1]
	var meter: float = defender.guard_meter
	key(1, "down", true)
	await frames(3)
	await tap(0, "attack")
	await frames(31)
	key(1, "down", false)
	check(defender.guard_meter < meter, "normal drains guard")
	check(count(profile + "/guard") == 1, "one defender-material guard")
	check(count("fy/hit_") + count("lg/hit_") == 0, "guard has no hit cue")
	no_legacy()
	save_capture()

func whiff() -> void:
	setup("fy-whiff", "fy", 0, 0, 360)
	var before: float = arena.fighters[1].hp
	await tap(0, "attack")
	await frames(34)
	check(is_equal_approx(arena.fighters[1].hp, before), "whiff leaves target HP intact")
	check(events == ["fy/swing_light"], "whiff emits a swing only")
	no_legacy()
	save_capture()

func parry() -> void:
	setup("bnb-parry", "bnb", 1, 300)
	await tap(1, "skill", "down")
	await frames(1)
	await tap(0, "attack")
	await frames(34)
	check(arena.fighters[1].parry_count == 1, "counter window resolves a real parry")
	check(count("bnb/ward") == 1 and count("bnb/parry") == 1, "one ward and one parry")
	check(count("fy/hit_") == 0, "parry suppresses normal hit cue")
	no_legacy()
	save_capture()

func guard_crush() -> void:
	setup("lg2-guard-crush", "lg2", 1, 0)
	var defender = arena.fighters[1]
	defender.guard_meter = 1.0
	key(1, "down", true)
	await frames(3)
	await tap(0, "attack")
	await frames(34)
	key(1, "down", false)
	check(defender.guard_crushed, "guard break confirmed")
	check(count("lg2/guard_crush") == 1 and count("fy/hit_") == 0, "one guard-crush cue")
	no_legacy()
	save_capture()

func ranged_segments() -> void:
	setup("bnb-two-normals", "bnb", 0, 0, 140)
	await tap(0, "attack")
	await frames(17)
	await tap(0, "attack")
	await frames(40)
	check(count("bnb/flick") == 1 and count("bnb/shot") == 2, "J1 and both J2 projectile releases")
	no_legacy()
	save_capture()

func dash(profile: String) -> void:
	setup(profile + "-dash", profile, 0, 300, 235)
	await tap(0, "dash", "right")
	await frames(25)
	check(count(profile + "/vanish") == 1, "one departure")
	check(count(profile + "/arrival") == 1, "one arrival")
	check(events.find(profile + "/vanish") < events.find(profile + "/arrival"), "departure precedes arrival")
	no_legacy()
	save_capture()

func skill(profile: String) -> void:
	setup(profile + "-skill", profile, 0, 300, 150)
	await tap(0, "skill")
	var slot: String = arena.fighters[0].action
	await frames(55)
	check(slot == "招1", "skill button uses 招1, got " + slot)
	check(count(profile + "/charge") == 1, "one skill startup")
	check(count(profile + "/") >= 2, "skill plays release")
	no_legacy()
	save_capture()

func super_case(profile: String, direction: String, side: int, meter: int) -> void:
	setup("%s-%s-I-%d-p%d" % [profile, direction, meter, side + 1], profile, side, meter)
	var actor = arena.fighters[side]
	var target = arena.fighters[1 - side]
	var old_hp: float = target.hp
	await tap(side, "super", direction)
	var is_si := direction == "down"
	var price := 300 if is_si else 100
	var expected := ("blue_coffin" if is_si else "frost_cross") if profile == "bnb" else ("immortal_burial" if is_si else "mist_clones")
	var move: String = actor.move.get("effect_kind", "")
	await frames(8)
	# Cost commits past freeze; wait through the actual action and check release cues.
	var spent := 0
	for i in (237 if meter >= price else 42):
		await frames(1)
		if move.is_empty() and actor.action in ["超必杀", "上必杀"]:
			move = actor.move.get("effect_kind", "")
		if move == expected:
			spent = maxi(spent, meter - roundi(actor.qi))
	if meter >= price:
		check(move == expected and spent == price, "swapped skill and fee %s/%d got %s/%d" % [expected, price, move, spent])
		check(count(profile + "/charge") == 1, "one super-freeze cue")
		check(count(profile + ("/super" if is_si else ("/storm" if profile == "bnb2" else "/swing_heavy"))) >= 1, "one or more authored releases")
		check(old_hp > target.hp, "super hits target")
	else:
		check(move.is_empty() and is_equal_approx(old_hp, target.hp), "unaffordable SI causes no cast or damage")
		check(events.is_empty(), "unaffordable SI emits no audio")
	no_legacy()
	save_capture()

func volume_cases() -> void:
	arena.set_master_volume(100, false)
	arena.set_volume(0, 0, false)
	arena.set_volume(2, 0, false)
	var rms := {}
	for mode in ["full", "half", "sfx-muted", "master-muted", "restored"]:
		setup("volume-" + mode, "lg", 0, 0)
		arena.set_volume(1, 50 if mode == "half" else (0 if mode == "sfx-muted" else 100), false)
		if mode in ["master-muted", "restored"]:
			arena.toggle_audio_mute(false)
		await frames(24)
		capture.clear_buffer()
		await tap(0, "attack")
		await frames(39)
		rms[mode] = save_capture().y
	check(rms["full"] > 0.005 and rms["restored"] > 0.005, "audible at full volume and restored")
	check(is_zero_approx(rms["sfx-muted"]) and is_zero_approx(rms["master-muted"]), "channel and master mutes are digital silence")
	var ratio: float = rms["half"] / maxf(rms["full"], 0.00001)
	check(absf(ratio - 0.5) < 0.05, "half-volume RMS ratio %.3f" % ratio)

func save_capture() -> Vector2:
	var frames_read := capture.get_buffer(capture.get_frames_available())
	var pcm := PackedByteArray()
	pcm.resize(frames_read.size() * 4)
	var peak := 0.0
	var square_sum := 0.0
	for i in frames_read.size():
		var sample := frames_read[i]
		peak = maxf(peak, maxf(absf(sample.x), absf(sample.y)))
		square_sum += sample.length_squared()
		pcm.encode_s16(i * 4, roundi(clampf(sample.x, -1.0, 1.0) * 32767.0))
		pcm.encode_s16(i * 4 + 2, roundi(clampf(sample.y, -1.0, 1.0) * 32767.0))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.stereo = true
	stream.mix_rate = roundi(AudioServer.get_mix_rate())
	stream.data = pcm
	check(stream.save_to_wav(output.path_join(label + ".wav")) == OK, "can save recording")
	check(frames_read.size() > 0 and peak < 0.999, "recorded PCM without clipping")
	var rms := sqrt(square_sum / maxf(1.0, 2.0 * frames_read.size()))
	print("%s peak=%.6f rms=%.6f %s" % [label, peak, rms, " ".join(events)])
	return Vector2(peak, rms)

func _run() -> void:
	var arguments := OS.get_cmdline_user_args()
	output = arguments[0]
	arena = load("res://main.tscn").instantiate()
	root.add_child(arena)
	arena.set_physics_process(false)
	arena.input_bindings.restore_defaults("all")
	audio = arena.impact_audio
	print(DisplayServer.get_name(), " / ", AudioServer.get_driver_name(), " / ", AudioServer.get_mix_rate())
	check(DisplayServer.get_name() != "headless" and AudioServer.get_driver_name() != "Dummy", "live audio driver")
	audio.combat_sample_started.connect(func(cue, stream, pitch, db):
		events.append(cue)
		lines.append("%s,%d,%d,%s,%s,%.4f,%.2f" % [label, frame, audio.simulation_step, cue, stream.resource_path, pitch, db])
	)
	audio.configure_trace(output.path_join("arena-events.csv"))
	capture.buffer_length = 8.0
	AudioServer.add_bus_effect(0, capture)
	arena.set_master_volume(100, false)
	arena.set_volume(0, 0, false)
	arena.set_volume(1, 100, false)
	arena.set_volume(2, 0, false)
	for profile in FORMS:
		await normal(profile)
		await guard(profile)
		await dash(profile)
		await skill(profile)
	await whiff()
	await parry()
	await guard_crush()
	await ranged_segments()
	for profile in ["bnb", "bnb2"]:
		await super_case(profile, "up", 1, 100)
		await super_case(profile, "down", 0, 300)
		await super_case(profile, "down", 1, 100)
	await volume_cases()
	var csv := FileAccess.open(output.path_join("voice-starts.csv"), FileAccess.WRITE)
	csv.store_string("case,frame,simulation_tick,cue,source,pitch,db\n" + "\n".join(lines) + "\n")
	for failure in failures:
		printerr("FAIL ", failure)
	print("FAILURES ", failures.size())
	AudioServer.remove_bus_effect(0, AudioServer.get_bus_effect_count(0) - 1)
	arena.queue_free()
	await process_frame
	quit(int(not failures.is_empty()))
