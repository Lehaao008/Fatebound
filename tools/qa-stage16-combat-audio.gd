extends SceneTree
## Run with a Windows audio driver and a visible display. Baseline uses -- --legacy.

const FORMS := ["fy", "fy2", "lg", "lg2", "lg3", "bnb", "bnb2"]
const CONTACTS := ["hit_light", "hit_mid", "hit_heavy", "hit_launch", "hit_break", "guard", "guard_crush", "parry"]
const NORMALS := ["砍1", "砍2", "砍3", "砍4", "砍5", "砍6", "跳砍"]
var combat
var legacy := false
var recording := AudioEffectCapture.new()
var events: Array[String] = []
var failures: Array[String] = []
var stage := ""
var profiles: Dictionary

func _initialize() -> void:
	call_deferred("_run")

func check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)

func wait_for(seconds: float) -> void:
	await create_timer(seconds).timeout

func _run() -> void:
	var arguments := OS.get_cmdline_user_args()
	legacy = "--legacy" in arguments
	profiles = JSON.parse_string(FileAccess.get_file_as_string("res://data/config/combat-profiles.json"))
	var frost: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/fighters/bnb/manifest.json"))
	for form in frost.forms:
		profiles[form.id] = form
	var output := arguments[arguments.size() - 1]
	var started := Time.get_ticks_msec()
	combat = load("res://combat_audio.gd").new()
	root.add_child(combat)
	print("ready_ms=", Time.get_ticks_msec() - started, " display=", DisplayServer.get_name(), " audio=", AudioServer.get_driver_name(), " mix_hz=", AudioServer.get_mix_rate())
	print("legacy_effects=", combat.external_ids.size(), " music_files=", combat.bgm_streams.keys(), " voice_files=", combat.voice_streams.keys())
	check(DisplayServer.get_name() != "headless" and AudioServer.get_driver_name() != "Dummy", "requires live audio output")
	combat.rng.seed = 16017
	combat.combat_sample_started.connect(func(cue, stream, pitch, db):
		events.append("%s,%s,%s,%.4f,%.2f" % [stage, cue, stream.resource_path, pitch, db])
	)
	if not legacy:
		_verify_mapping()
		stage = "dedup"
		combat.play_form_contact("fy", "lg", "hit_heavy", "same")
		combat.play_form_contact("fy", "lg", "hit_heavy", "same")
		combat.play_form_contact("fy", "lg", "hit_heavy", "other-segment")
		check(events.size() == 2, "one voice per event identity; separate segment retained")
		await wait_for(0.24)

	# Capture the actual master bus after its limiter. Each section is written separately.
	recording.buffer_length = 6.0
	AudioServer.add_bus_effect(0, recording)
	for profile in FORMS:
		stage = profile
		recording.clear_buffer()
		for step in 2:
			_move(profile, NORMALS[step], "release", step)
			await wait_for(0.075)
			_contact(profile, CONTACTS[step], step)
			await wait_for(0.14)
		_move(profile, "招1", "start", 10)
		await wait_for(0.15)
		_move(profile, "招1", "release", 10)
		await wait_for(0.21)
		_contact(profile, "guard", 3)
		await wait_for(0.15)
		_move(profile, "瞬步", "vanish", 11)
		await wait_for(0.092)
		_move(profile, "瞬步", "arrival", 11)
		await wait_for(0.15)
		_move(profile, "上必杀", "freeze", 12)
		await wait_for(0.24)
		_move(profile, "上必杀", "release", 12)
		await wait_for(0.08)
		_contact(profile, "hit_break", 4)
		await wait_for(0.47)
		_save_recording(output, profile)

	for mode in ["dense", "combo", "half", "mute", "restore"]:
		stage = mode
		combat.set_mix([100, {"half": 50, "mute": 0}.get(mode, 100), 100])
		for index in 24:
			combat.tick_audio()
		var sfx_bus := AudioServer.get_bus_index("SFX")
		check(AudioServer.is_bus_mute(sfx_bus) == (mode == "mute"), "SFX mute bus state")
		var expected_db := {"half": linear_to_db(0.5), "mute": -80.0}.get(mode, 0.0) as float
		check(is_equal_approx(AudioServer.get_bus_volume_db(sfx_bus), expected_db), "SFX volume state")
		await wait_for(0.38)
		recording.clear_buffer()
		var before := events.size()
		for step in 44:
			for index in (4 if mode == "dense" else 1):
				var profile: String = FORMS[(step + index) % FORMS.size()]
				var id := "%s:%d:%d" % [mode, step, index]
				_move(profile, "砍6", "release", step, id + ":release")
				_contact(profile, CONTACTS[(step + index) % CONTACTS.size()], step, id + ":hit")
			await wait_for(0.017 if mode == "dense" else 0.055)
		await wait_for(0.42)
		var stats := _save_recording(output, mode)
		print(mode, " playback_starts=", events.size() - before, " peak=", stats.x, " rms=", stats.y)
		check(stats.x < 0.999, mode + " clipping")
		check(stats.x < 0.0001 if mode == "mute" else stats.x > 0.001, mode + " expected audio output")
		if not legacy and mode == "dense":
			var contact_starts := 0
			for row in events.slice(before):
				if row.split(",")[1].get_slice("/", 1) in CONTACTS:
					contact_starts += 1
			print("dense_contact_starts=", contact_starts, "/176")
			check(contact_starts >= 44, "dense playback keeps contact transients")
		if not legacy and mode == "combo":
			check(events.size() - before == 88, "ordinary combo keeps all 44 release/contact pairs")
	var log := FileAccess.open(output.path_join("events.csv"), FileAccess.WRITE)
	log.store_string("stage,cue,resource,pitch,db\n" + "\n".join(events) + "\n")
	for failure in failures:
		printerr("FAIL: ", failure)
	print("PASS" if failures.is_empty() else "FAIL")
	AudioServer.remove_bus_effect(0, AudioServer.get_bus_effect_count(0) - 1)
	combat.free()
	quit(0 if failures.is_empty() else 1)

func _verify_mapping() -> void:
	var mapped := 0
	var sample_hashes := {}
	var peak_onset_ms := 0.0
	for profile in FORMS:
		var slots: Dictionary = profiles[profile].moves.duplicate()
		for slot in NORMALS:
			if not slots.has(slot):
				slots[slot] = {}
		for slot in slots:
			if slot == "瞬步":
				continue
			var gesture: String = combat.form_move_gesture(slot, slots[slot], "release")
			check(combat.form_bank.has(profile + "/" + gesture), "release mapping %s %s" % [profile, slot])
			mapped += 1
		for gesture in CONTACTS + ["vanish", "arrival", "charge", "swing_light"]:
			var key: String = profile + "/" + gesture
			var stream: AudioStreamWAV = combat.form_bank[key]
			var pcm := stream.data
			var hash_value := hash(pcm)
			check(not sample_hashes.has(hash_value), "distinct PCM " + key)
			sample_hashes[hash_value] = true
			var onset := 0
			while onset < pcm.size() / 2 and abs(pcm.decode_s16(onset * 2)) < 1036:
				onset += 1
			peak_onset_ms = maxf(peak_onset_ms, 1000.0 * onset / stream.mix_rate)
			check(pcm.decode_s16(0) == 0 and pcm.decode_s16(pcm.size() - 2) == 0, "zero endpoints " + key)
	print("form_bank=", combat.form_bank.size(), " release_slots=", mapped, " distinct_checked=", sample_hashes.size(), " max_minus_30db_onset_ms=", peak_onset_ms)

func _move(profile: String, slot: String, phase: String, index: int, id := "") -> void:
	if id.is_empty():
		id = "%s:%s:%s:%d" % [stage, slot, phase, index]
	if not legacy:
		var move := {"qi": 100} if phase == "freeze" else {}
		if profile == "bnb" and slot in NORMALS:
			move["ranged_mode"] = "projectile" if index == 0 else "twin_projectile"
		if profile == "bnb2" and slot == "招1":
			move["effect_kind"] = "cold_eye"
		combat.play_form_move(profile, slot, move, phase, id, index)
	elif slot in NORMALS:
		if profile in ["bnb", "bnb2"]:
			combat.play_effect("ice_slash" if profile == "bnb" else "ice_heavy")
		combat.play_effect("blade_swing")
	elif phase == "vanish":
		combat.play_effect("dash_whoosh")
	elif phase == "freeze":
		combat.play_effect("super_freeze")
	elif phase == "start":
		var move: Dictionary = profiles[profile].moves.get(slot, {})
		var cast_cue := str(move.get("sfx_cue", ""))
		if not cast_cue.is_empty():
			combat.play_effect(cast_cue)
	elif phase == "release" and profile not in ["bnb", "bnb2"]:
		combat.play_effect("sword_fly")

func _contact(profile: String, cue: String, index: int, id := "") -> void:
	if id.is_empty():
		id = "%s:hit:%d" % [stage, index]
	if legacy:
		combat.play_effect(cue, id)
		if profile in ["lg", "lg2", "lg3"] and cue.begins_with("hit"):
			combat.play_effect("dragon_punch")
		if profile in ["bnb", "bnb2"] and cue.begins_with("hit"):
			combat.play_effect("ice_shatter")
	else:
		combat.play_form_contact(profile, profile, cue, id)

func _save_recording(output: String, label: String) -> Vector2:
	var frames := recording.get_buffer(recording.get_frames_available())
	var pcm := PackedByteArray()
	pcm.resize(frames.size() * 4)
	var peak := 0.0
	var sum_squares := 0.0
	for index in frames.size():
		var frame := frames[index]
		peak = maxf(peak, maxf(absf(frame.x), absf(frame.y)))
		sum_squares += frame.length_squared()
		pcm.encode_s16(index * 4, roundi(clampf(frame.x, -1.0, 1.0) * 32767.0))
		pcm.encode_s16(index * 4 + 2, roundi(clampf(frame.y, -1.0, 1.0) * 32767.0))
	var wav := AudioStreamWAV.new()
	wav.stereo = true
	wav.mix_rate = roundi(AudioServer.get_mix_rate())
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.data = pcm
	check(wav.save_to_wav(output.path_join(label + ".wav")) == OK, "save " + label)
	return Vector2(peak, sqrt(sum_squares / maxf(1.0, 2.0 * frames.size())))
