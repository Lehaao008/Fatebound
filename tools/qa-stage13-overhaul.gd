extends SceneTree
## Run with a disposable Godot user directory. --lane-c-only checks standalone
## settings, economy and PCM. The default is the full, post-merge Stage 13 gate.

const MAIN := preload("res://main.tscn")
const SETTINGS := preload("res://scripts/settings/settings_store.gd")
const SYNTH := preload("res://scripts/battle/combat_sfx_synth.gd")
const HIT_CUES := ["ice_heavy", "ice_bolt", "ice_beam", "ice_vortex", "ice_swordwave", "ice_columns", "ice_freeze", "ice_shatter", "ice_burial"]
const RANGED_MODES := ["projectile", "twin_projectile", "ground_chain", "pierce_wheel", "target_pillar", "sword_rain"]

var arena
var failures: Array[String] = []

func _initialize() -> void:
	call_deferred("run")

func check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
		printerr("STAGE13_FAIL ", message)

func step(tap: Dictionary = {}, hold: Dictionary = {}, opponent: Dictionary = {}) -> void:
	arena.taps = [tap, {}]
	arena.held = [hold, opponent]
	arena.core_step(1)

func reset_pair(first: String, second: String, gap: float = 220.0) -> void:
	arena.mode = 1
	arena.training = false
	arena.arcade_match = false
	arena.chosen = [arena.ids.find(first), arena.ids.find(second)]
	arena.stage_index = 0
	arena.stage_data = arena.stages[0]
	arena.trace_tick = 0
	arena.tick = 0
	arena.source_rng.seed = 1313
	arena.new_round()
	arena.fighters[0].x = 1000.0
	arena.fighters[1].x = 1000.0 + gap
	arena.taps = [{}, {}]
	arena.go("fight")

func check_settings() -> void:
	var prior_hp: int = arena.round_config.hp
	arena.round_config.hp = 100
	var observed: Array[int] = []
	for tier: int in SETTINGS.ROUND_HP_TIERS:
		check(arena.round_config.hp == tier, "Forward HP setting cycle reaches %d" % tier)
		for match_mode: int in [0, 1]:
			arena.training = false
			arena.mode = match_mode
			arena.selected_stage = 0
			arena.select_heroes = [0, 1]
			arena.begin_match()
			for f in arena.fighters:
				check(f.hp_max == tier * 10.0 and f.hp == tier * 10.0, "Mode %d starts both fighters at %d HP" % [match_mode, tier * 10])
		observed.append(int(arena.fighters[0].hp))
		arena.change_round_config(0)
	check(arena.round_config.hp == 100, "Forward HP cycle wraps to 100")
	arena.go("settings")
	arena.ui_router.settings_modal.set_tab(arena, 3)
	for i in arena.menu.size():
		if arena.menu[i][2] == "rule0":
			arena.selected = i
			break
	key_press(KEY_LEFT)
	check(arena.round_config.hp == 500, "Left key wraps the selected HP row to 500")
	key_press(KEY_RIGHT)
	check(arena.round_config.hp == 100, "Right key wraps the selected HP row to 100")
	key_press(KEY_LEFT)
	var settings = SETTINGS.new(arena.settings_store.base_dir)
	check(settings.load_all().round.hp == 500, "Fresh settings reader restores saved 500%")
	arena.round_config.hp = prior_hp
	arena.load_round_config()
	check(arena.round_config.hp == 500, "Arena reload restores saved 500%")
	check(SETTINGS.sanitize_field("round", "hp", 455) == 500 and SETTINGS.sanitize_field("round", "hp", 360) == 300,
		"Legacy values snap to nearest authored HP tier")
	check(int(arena.bindings[0][arena.KEYS.find("attack")]) == KEY_J and KEY_J == 74, "Default 1P attack is KEY_J (74)")
	arena.round_config.hp = prior_hp
	arena.save_round_config()
	print("STAGE13_HP ", observed, " both modes; stored 500%")

func key_press(code: Key) -> void:
	var input := InputEventKey.new()
	input.keycode = code
	input.pressed = true
	arena._input(input)

func check_economy() -> void:
	reset_pair("fy", "lg")
	var a = arena.fighters[0]
	var b = arena.fighters[1]
	check(a.qi == 0.0 and b.qi == 0.0, "Versus starts with zero Qi")
	for frame in 180:
		step()
	check(a.qi == 0.0 and b.qi == 0.0, "180 active ticks grant zero passive Qi")
	for frame in 30:
		step({}, {"left": true})
	check(a.qi == 0.0 and b.qi == 0.0, "Movement grants zero passive Qi")

	check(b.take_hit(a, {"slot": "砍1", "power": 50.0, "hitType": 1}), "Economy clean hit lands")
	check(is_equal_approx(a.qi, 8.5) and is_equal_approx(b.qi, 4.0), "50-power clean hit grants 8.5/4.0 Qi")
	var clean := Vector2(a.qi, b.qi)
	b.invul = 0
	check(b.take_hit(a, {"slot": "超必杀", "power": 200.0, "hitType": 1}), "Economy super lands")
	check(is_equal_approx(a.qi, clean.x), "Super grants its caster zero Qi")

	reset_pair("fy", "lg")
	a = arena.fighters[0]
	b = arena.fighters[1]
	step({}, {}, {"down": true})
	var guard_hp: float = b.hp
	check(b.action == "防御" and b.take_hit(a, {"slot": "砍1", "power": 50.0, "hitType": 1}, true), "50-power projectile is guarded")
	check(is_equal_approx(a.qi, 3.0) and is_equal_approx(b.qi, 4.0) and b.hp == guard_hp, "50-power guard grants 3.0/4.0 Qi with zero chip")
	print("STAGE13_QI clean=", clean, " blocked=", Vector2(a.qi, b.qi), " passive=0.0 super_caster=0.0")

	reset_pair("fy", "lg", 66.0)
	a = arena.fighters[0]
	for frame in 220:
		step({"attack": true})
		if a.normal_hits & 32:
			break
	check((a.normal_hits & 63) == 63 and a.qi >= 55.0 and a.qi <= 75.0,
		"FY clean six-hit chain yields 55–75 Qi (received %.2f)" % a.qi)
	print("STAGE13_QI six-hit FY=", a.qi)

	arena.training = true
	arena.new_round()
	a = arena.fighters[0]
	b = arena.fighters[1]
	a.qi = 0.0
	b.qi = 0.0
	a.hp = 1.0
	b.hp = 1.0
	for frame in 120:
		step()
	check(a.hp == a.hp_max and b.hp == b.hp_max and a.qi == 300.0 and b.qi == 300.0, "Training rapidly refills both fighters' HP and Qi")
	arena.training = false

func pcm_samples(wav: AudioStreamWAV) -> PackedFloat64Array:
	var bytes: PackedByteArray = wav.data
	var out := PackedFloat64Array()
	out.resize(bytes.size() / 2)
	for i in out.size():
		out[i] = float(bytes.decode_s16(i * 2)) / 32768.0
	return out

func fft_power(samples: PackedFloat64Array, offset: int, count: int) -> PackedFloat64Array:
	var spectrum := PackedVector2Array()
	spectrum.resize(count)
	var reversed := 0
	for i in count:
		var p := offset + i
		if p >= 0 and p < samples.size():
			var window := 0.5 - 0.5 * cos(TAU * i / float(count - 1))
			spectrum[reversed] = Vector2(samples[p] * window, 0.0)
		var bit := count >> 1
		while bit > 0 and (reversed & bit):
			reversed ^= bit
			bit >>= 1
		reversed ^= bit
	var span := 2
	while span <= count:
		var half := span >> 1
		for k in half:
			var twiddle := Vector2.from_angle(-TAU * k / float(span))
			for first in range(k, count, span):
				var second := first + half
				var previous := spectrum[first]
				var v := spectrum[second]
				var rotated := Vector2(twiddle.x * v.x - twiddle.y * v.y, twiddle.y * v.x + twiddle.x * v.y)
				spectrum[first] = previous + rotated
				spectrum[second] = previous - rotated
		span <<= 1
	var power := PackedFloat64Array()
	power.resize(count / 2 + 1)
	for k in power.size():
		power[k] = spectrum[k].length_squared()
	return power

func low_energy_ratio(samples: PackedFloat64Array) -> float:
	const N := 8192
	var low := 0.0
	var total := 0.0
	for offset in range(-N / 2, samples.size(), N / 2):
		var bins := fft_power(samples, offset, N)
		for k in bins.size():
			var energy := bins[k] * (1.0 if k in [0, N / 2] else 2.0)
			total += energy
			if float(k) * SYNTH.MIX_RATE / N < 150.0:
				low += energy
	return low / maxf(total, 0.000001)

func longest_laser_ms(samples: PackedFloat64Array) -> float:
	const N := 2048
	const HOP := 480
	var longest := 0
	var stable := 0
	var previous := -100
	var low := ceili(1500.0 * N / SYNTH.MIX_RATE)
	var high := floori(3500.0 * N / SYNTH.MIX_RATE)
	for offset in range(-N / 2, samples.size() - N / 2, HOP):
		var bins := fft_power(samples, offset, N)
		var peak := low
		var band := 0.0
		var total := 0.0
		for k in bins.size():
			total += bins[k]
		for k in range(low, high + 1):
			band += bins[k]
			if bins[k] > bins[peak]:
				peak = k
		var line: float = bins[peak - 1] + bins[peak] + bins[peak + 1]
		if line > maxf(band * 0.68, total * 0.04) and line > 0.01:
			stable = stable + 1 if absi(peak - previous) <= 2 else 1
			previous = peak
			longest = maxi(longest, stable)
		else:
			stable = 0
			previous = -100
	return float(longest * HOP) * 1000.0 / SYNTH.MIX_RATE

func check_audio() -> void:
	var synth = SYNTH.new()
	var laser := PackedFloat64Array()
	laser.resize(4800)
	for i in laser.size():
		laser[i] = sin(TAU * 2300.0 * i / SYNTH.MIX_RATE) * 0.7
	check(longest_laser_ms(laser) > 40.0 and low_energy_ratio(laser) < 0.01, "FFT rejects a known pure 2.3 kHz laser")
	for cue: String in SYNTH.ICE_CUES:
		var minimum_low := 1.0
		var max_peak := 0.0
		var longest_ms := 0.0
		for variant in 3:
			var wave: AudioStreamWAV = synth.synthesize_cue(cue, variant)
			check(wave.mix_rate == 48000 and wave.format == AudioStreamWAV.FORMAT_16_BITS and not wave.stereo, cue + " 48kHz mono 16-bit")
			check(wave.data == synth.synthesize_cue(cue, variant).data, cue + " bit-exact deterministic PCM")
			var samples := pcm_samples(wave)
			for sample in samples:
				max_peak = maxf(max_peak, absf(sample))
			minimum_low = minf(minimum_low, low_energy_ratio(samples))
			longest_ms = maxf(longest_ms, longest_laser_ms(samples))
		check(max_peak > 0.25 and max_peak < 0.98, cue + " audible with headroom")
		check(longest_ms <= 40.0, cue + " lacks a persistent narrowband laser")
		if cue in HIT_CUES:
			check(minimum_low >= 0.25, cue + " has >=25% energy below 150 Hz")
		print("STAGE13_PCM %s low_min=%.2f%% peak=%.4f tonal_max=%.0fms" % [cue, minimum_low * 100.0, max_peak, longest_ms])

func check_guard_and_run() -> void:
	for profile: String in ["fy", "lg", "bnb", "bnb2"]:
		reset_pair("bnb" if profile == "bnb2" else profile, "lg")
		var actor = arena.fighters[0]
		if profile == "bnb2":
			actor.set_form_index(1)
		var held_cells := {}
		for frame in 192:
			step({}, {"down": true})
			check(actor.action == "防御", "%s holds S guard on tick %d" % [profile, frame])
			if frame >= 16:
				var pose: Dictionary = arena.actor_pose(actor)
				held_cells[pose.get("cell", -1)] = true
		check(held_cells.size() == 1 and not held_cells.has(-1), "%s guard is fixed by tick 16" % profile)
	var defense: Dictionary = arena.plugins.vfx.defense_style("fy")
	var palette: Dictionary = defense.get("defense_palette", {})
	check(defense.get("guard_style") == "blood_ink_veil" and defense.get("parry_style") == "reversal_ward" and not palette.is_empty(), "FY uses blood-ink guard and reversal")
	for value in palette.values():
		var color := Color(str(value))
		check(color.r >= color.g or color.g - color.r < 0.04, "FY guard palette excludes teal: %s" % str(value))

	for form in 2:
		var intervals: Array[float] = []
		for rate: float in [0.7, 1.25]:
			reset_pair("bnb", "fy", 1050.0)
			var bnb = arena.fighters[0]
			bnb.set_form_index(form)
			bnb.movement.ground_velocity_world *= rate
			var last_cell := -1
			var previous_x: float = bnb.x
			var travel := 0.0
			var cell_steps := 0
			var transitions := 0
			for frame in 80:
				step({}, {"right": true})
				var pose: Dictionary = arena.actor_pose(bnb)
				var cell := int(pose.get("cell", -1))
				if frame >= 12 and str(pose.get("key", "")).ends_with("-run") and cell != last_cell:
					if last_cell >= 0:
						var frame_count: int = arena.pixel_motion.get(str(pose.key), []).size()
						check(frame_count > 0, "Run sample resolves a loaded animation")
						cell_steps += posmod(cell - last_cell, maxi(1, frame_count))
						travel += absf(float(bnb.x) - previous_x)
						transitions += 1
					previous_x = bnb.x
					last_cell = cell
			check(transitions >= 3 and cell_steps > 0, "Form %d advances authored run cells while moving" % form)
			intervals.append(travel / maxi(1, cell_steps))
		check(intervals[0] > 0.0 and absf(intervals[0] - intervals[1]) / intervals[0] < 0.35, "Form %d stride spacing is stable across speeds: %s" % [form, intervals])

func check_awaken_and_revive() -> void:
	reset_pair("fy", "lg")
	var fy = arena.fighters[0]
	fy.qi = 300.0
	step({"attack": true, "jump": true}, {"attack": true, "jump": true})
	for frame in 30:
		step({}, {"attack": true, "jump": true})
	check(fy.profile_id == "fy" and not fy.can_awaken() and fy.awakening_ticks() == 0 and fy.qi == 300.0, "FY cannot awaken with J+K")
	step({"attack": true, "super": true}, {"attack": true, "super": true})
	for frame in 40:
		step()
	check(fy.profile_id == "fy" and not fy.can_manual_transform(), "FY has no manual transformation path")
	check(arena.move_list_rows(fy, 0).all(func(row): return row[2] != "主动觉醒" and row[1] != "专属觉醒"), "FY pause movelist contains no active awakening")
	fy.hp_max = 5000.0
	fy.hp = 0.0
	step()
	check(fy.profile_id == "fy2" and fy.rewound and fy.hp == 2500.0, "Lethal HP at 500% triggers FY2 with 2500 HP")

func check_ranged() -> void:
	for gap: float in [0.0, 80.0, 145.0, 180.0]:
		reset_pair("bnb", "lg", gap)
		var a = arena.fighters[0]
		var b = arena.fighters[1]
		if gap == 0.0:
			a.x = a.left_edge
			b.x = a.x
		var hp: float = b.hp
		var landed := {}
		var escaped_ticks := 0
		var shatters := 0
		var launched := false
		for i in 6:
			check(a.moves["砍%d" % (i + 1)].get("ranged_mode", "") == RANGED_MODES[i], "Stage 13 ranged contract on J%d" % (i + 1))
		for frame in 280:
			var before: float = b.hp
			var prior_contacts: Dictionary = a.prior_combo.duplicate()
			var prior_frost: int = int(b.ext.get("frost_stacks", 0))
			step({"attack": true})
			if b.hp < before:
				for slot in a.prior_combo:
					if a.prior_combo[slot] == prior_contacts.get(slot, -1):
						continue
					landed[slot] = int(landed.get(slot, 0)) + 1
					if slot == "砍5":
						launched = b.vy < -8.0 and b.y < 0.0
					elif slot == "砍6" and prior_frost > 0 and not b.ext.has("frost_stacks"):
						shatters += 1
			elif not landed.is_empty() and b.stun == 0 and not b.locked and not b.ext.has("frozen_ticks"):
				escaped_ticks += 1
			if a.normal_hits & 32 and (a.action != "砍6" or a.elapsed >= int(a.move.get("frames", 0)) - 2):
				break
		check((a.normal_hits & 63) == 63 and a.max_combo >= 6 and b.hp < hp,
			"BNB six contact routes at %.0fpx (mask=%d combo=%d escapes=%d landed=%s)" % [gap, a.normal_hits, a.max_combo, escaped_ticks, landed])
		check(landed.get("砍2", 0) == 2 and landed.get("砍4", 0) == 1 and landed.get("砍6", 0) == 3 and launched and shatters > 0,
			"BNB twin and wheel hits, launch and all burial waves at %.0fpx: %s launch=%s shatter=%d" % [gap, landed, launched, shatters])
		check(a.qi >= 25.0 and a.qi <= 38.0, "BNB six-segment route yields 25–38 Qi (received %.2f)" % a.qi)
		print("STAGE13_RANGED gap=", gap, " route_mask=", a.normal_hits, " combo=", a.max_combo, " damage=", hp - b.hp, " qi=", a.qi, " waves=", landed, " shatters=", shatters)

	for gap: float in [230.0, 280.0, 320.0]:
		reset_pair("bnb", "lg", gap)
		var target = arena.fighters[1]
		var full_hp: float = target.hp
		for frame in 180:
			step({"attack": true})
		check(target.hp == full_hp, "BNB stage-one normals whiff against an opponent at %.0fpx" % gap)

	reset_pair("bnb", "lg", 180.0)
	var a = arena.fighters[0]
	var b = arena.fighters[1]
	var hp: float = b.hp
	for frame in 38:
		step({"attack": true} if frame == 0 else {}, {}, {"down": true})
	check(b.hp == hp and b.guard_meter < b.guard_meter_max and arena.shots.is_empty(), "Ranged J1 hits guard with zero chip and the shot stops")

	reset_pair("bnb", "lg", 140.0)
	a = arena.fighters[0]
	b = arena.fighters[1]
	hp = b.hp
	var before_fan: int = arena.release_events
	step({"jump": true}, {"jump": true})
	for frame in 8:
		step()
	check(a.is_airborne(), "BNB can jump into the air fan")
	step({"attack": true})
	for frame in 32:
		step()
	check(arena.release_events - before_fan == 3 and b.hp < hp, "Air KJ emits three real downward shots and reaches the ground target")

	reset_pair("bnb", "lg", 124.0)
	a = arena.fighters[0]
	b = arena.fighters[1]
	a.set_form_index(1)
	hp = b.hp
	var initial_releases: int = arena.release_events
	check(a.moves["砍1"].get("ranged_mode", "").is_empty(), "BNB2 J1 uses the melee path")
	for frame in 24:
		step({"attack": true} if frame == 0 else {})
	check(b.hp < hp and a.normal_hits & 1 and arena.release_events == initial_releases, "BNB2 heavy slash lands via melee without shot release")

func run() -> void:
	arena = MAIN.instantiate()
	root.add_child(arena)
	arena.set_physics_process(false)
	arena.diagnostic_mode = true
	arena.stage_motion = false
	check_settings()
	check_economy()
	check_audio()
	var lane_only := "--lane-c-only" in OS.get_cmdline_user_args()
	if not lane_only:
		check_guard_and_run()
		check_awaken_and_revive()
		check_ranged()
		for failure in preload("res://tools/qa-directional.gd").new().run(arena):
			check(false, failure)
	if failures.is_empty():
		print("STAGE13_LANE_C_PASS" if lane_only else "STAGE13_OVERHAUL_PASS")
	quit(0 if failures.is_empty() else 1)
