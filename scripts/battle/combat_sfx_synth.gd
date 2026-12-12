class_name CombatSfxSynth
extends RefCounted
## fate-v5 · Stage5C Deterministic Pure-GDScript Combat SFX Procedural Synthesizer (`combat_sfx_synth.gd`)
## Generates 48kHz 16-bit mono PCM `AudioStreamWAV` martial-arts & Gu-energy sound layers
## with zero external binary assets and 100% bit-exact deterministic output.

const MIX_RATE := 48000
const PEAK_TARGET := 0.76 # ~ -2.4 dBFS punchy martial headroom with soft-clip protection

# Fundamental, two material resonances, resonance balance, noise brightness and pulse rate.
const FORM_MATERIALS := {
	"fy": [112.0, 810.0, 1760.0, 0.52, 0.20, 14.0], # Steel edge and silk brush
	"fy2": [154.0, 410.0, 1240.0, 0.76, 0.12, 27.0], # Cicada flutter and silk
	"lg": [98.0, 235.0, 575.0, 0.32, 0.09, 9.0], # Palm and taut leather
	"lg2": [74.0, 342.0, 910.0, 0.56, 0.13, 17.0], # Claw, scale and gravel
	"lg3": [57.0, 275.0, 683.0, 0.78, 0.10, 32.0], # Three-qi pressure and beating modes
	"bnb": [142.0, 1130.0, 2290.0, 0.91, 0.24, 21.0], # Brittle thin ice
	"bnb2": [82.0, 551.0, 1472.0, 0.86, 0.17, 12.0], # Heavy frost blade and breath
}

# Duration, attack time, low body, abrasion, resonance, pitch glide, periodic texture.
const FORM_GESTURES := {
	"swing_light": [0.090, 0.008, 0.13, 1.05, 0.32, -0.30, 0.06],
	"swing_mid": [0.120, 0.012, 0.20, 1.03, 0.46, -0.23, 0.17],
	"swing_heavy": [0.155, 0.015, 0.47, 1.09, 0.58, -0.42, 0.26],
	"lift": [0.145, 0.012, 0.35, 0.90, 0.62, 0.40, 0.22],
	"flick": [0.104, 0.006, 0.14, 0.82, 0.84, -0.45, 0.24],
	"wheel": [0.170, 0.010, 0.35, 0.82, 0.67, -0.13, 0.76],
	"charge": [0.185, 0.022, 0.38, 0.54, 0.81, 0.75, 0.35],
	"ward": [0.238, 0.008, 0.36, 0.46, 0.94, 0.09, 0.21],
	"shot": [0.144, 0.005, 0.25, 0.86, 0.72, -0.57, 0.40],
	"beam": [0.224, 0.009, 0.34, 0.73, 0.99, 0.28, 0.08],
	"storm": [0.247, 0.013, 0.48, 1.02, 0.59, -0.27, 0.72],
	"burst": [0.228, 0.004, 0.95, 0.82, 0.62, -0.59, 0.34],
	"super": [0.319, 0.005, 1.14, 0.88, 0.92, -0.51, 0.53],
	"vanish": [0.111, 0.006, 0.16, 1.14, 0.42, 0.90, 0.25],
	"arrival": [0.082, 0.003, 0.54, 0.65, 0.30, -0.29, 0.08],
	"hit_light": [0.080, 0.002, 0.75, 0.86, 0.32, -0.25, 0.08],
	"hit_mid": [0.103, 0.002, 0.98, 0.87, 0.44, -0.31, 0.14],
	"hit_heavy": [0.141, 0.002, 1.20, 0.98, 0.54, -0.42, 0.19],
	"hit_launch": [0.153, 0.002, 1.02, 0.91, 0.62, 0.22, 0.15],
	"hit_break": [0.209, 0.002, 1.33, 0.99, 0.52, -0.44, 0.25],
	"guard": [0.116, 0.002, 0.53, 0.51, 1.04, -0.09, 0.05],
	"guard_crush": [0.205, 0.002, 1.01, 0.99, 0.86, -0.36, 0.67],
	"parry": [0.216, 0.003, 0.43, 0.48, 1.20, 0.31, 0.22],
}

const FORM_RATE := 24000

func synthesize_form_bank() -> Dictionary:
	var bank := {}
	for form: String in FORM_MATERIALS:
		var material: Array = FORM_MATERIALS[form]
		for gesture: String in FORM_GESTURES:
			var key := form + "/" + gesture
			bank[key] = _synthesize_form_cue(material, FORM_GESTURES[gesture], _seed_for(key, 0))
	return bank

func _synthesize_form_cue(material: Array, gesture: Array, state: int) -> AudioStreamWAV:
	var duration: float = gesture[0]
	var rise: float = gesture[1]
	var body_gain: float = gesture[2]
	var noise_gain: float = gesture[3]
	var ring_gain: float = gesture[4] * material[3]
	var glide: float = gesture[5]
	var pulse: float = gesture[6]
	var base: float = material[0]
	var ring_a: float = material[1]
	var ring_b: float = material[2]
	var brightness: float = material[4]
	var pulse_rate: float = material[5]
	var samples := PackedFloat32Array()
	samples.resize(roundi(duration * FORM_RATE))
	var body_phase := 0.0
	var edge_phase := 0.0
	var upper_phase := 0.0
	var high := 0.0
	var low := 0.0
	for index in samples.size():
		var t := float(index) / FORM_RATE
		var progress := t / duration
		state = _xorshift(state)
		var noise := _noise_from_state(state)
		high += (noise - high) * brightness
		low += (noise - low) * 0.024
		var bend := 1.0 + glide * (progress - 0.32)
		body_phase += TAU * (base * (1.34 - progress * 0.62)) / FORM_RATE
		edge_phase += TAU * ring_a * bend / FORM_RATE
		upper_phase += TAU * ring_b * bend / FORM_RATE
		var flutter := 1.0 - pulse * (0.5 - 0.5 * cos(TAU * pulse_rate * t))
		var body := body_gain * (sin(body_phase) + 0.30 * sin(2.0 * body_phase)) * exp(-6.5 * progress)
		var edge := noise_gain * (high - low) * (0.66 * exp(-12.0 * progress) + 1.28 * exp(-3.5 * progress)) * flutter
		var ring := ring_gain * (0.66 * sin(edge_phase) + 0.23 * sin(upper_phase) * exp(-3.0 * progress))
		ring *= exp(-4.0 * progress) * (0.56 + 0.44 * flutter)
		var envelope := smoothstep(0.0, rise, t) * (1.0 - smoothstep(0.72, 1.0, progress))
		samples[index] = (body + edge + ring) * envelope
	return _pack_wav_16bit(samples, FORM_RATE)

const STAGE12_CUES := {
	"awakening_charge": [0.28, 140.0, 620.0, 0.12],

	"dragon_awaken": [0.95, 105.0, 41.0, 0.58],
}

const ICE_CUES := ["ice_slash","ice_heavy","ice_bolt","ice_beam","ice_mist","ice_vortex","ice_swordwave","ice_columns","ice_freeze","ice_shatter","ice_awaken","ice_burial"]

const CORE_CUES := [
	"blade_swing",
	"light_hit",
	"mid_hit",
	"heavy_hit",
	"guard_clang",
	"clash_clang",
	"super_freeze_boom",
	"guard_crush_shatter",
	"dash_whoosh",
	"parry_gong",
]

const ALIAS_CUES := {
	"clash": "clash_clang",
	"super_freeze": "super_freeze_boom",
	"guard_crush": "guard_crush_shatter",
	"dash": "dash_whoosh",
	"parry_counter": "parry_gong",
	"S1_light": "light_hit",
	"S2_mid": "mid_hit",
	"S3_heavy": "heavy_hit",
	"S4_super": "heavy_hit",
}

const MANIFEST_FALLBACK_MAP := {
	"sword_swing": ["blade_swing", 1.04],
	"sword_fly": ["blade_swing", 1.18],
	"hit_light": ["light_hit", 1.00],
	"hit_mid": ["mid_hit", 1.00],
	"hit_heavy": ["heavy_hit", 1.00],
	"hit_launch": ["heavy_hit", 0.90],
	"hit_break": ["guard_crush_shatter", 0.96],
	"guard": ["guard_clang", 1.00],
	"parry": ["parry_gong", 1.00],
	"ult_charge": ["super_freeze_boom", 1.00],
	"blood_dash": ["dash_whoosh", 0.94],
	"dragon_punch": ["heavy_hit", 0.86],
	"dragon_roar": ["super_freeze_boom", 1.12],
	"water_seal": ["cast_sigil", 0.96],
	"jump": ["dash_whoosh", 1.22],
	"land": ["wall_bounce", 1.18],
}

static var _BANK_CACHE: Dictionary = {}
static var _VARIANT_CACHE: Dictionary = {}

func synthesize_bank(force_rebuild: bool = false) -> Dictionary:
	if not force_rebuild and not _BANK_CACHE.is_empty():
		return _BANK_CACHE.duplicate()

	var bank: Dictionary = {}
	for cue in CORE_CUES + STAGE12_CUES.keys() + ICE_CUES:
		bank[cue] = synthesize_cue(cue, 0)
	bank["wall_bounce"] = synthesize_cue("wall_bounce", 0)
	bank["cast_sigil"] = synthesize_cue("cast_sigil", 0)

	for alias_id in ALIAS_CUES.keys():
		var src_id := str(ALIAS_CUES[alias_id])
		bank[alias_id] = synthesize_cue(src_id, 1)

	_BANK_CACHE = bank.duplicate()
	return bank

func synthesize_variant_bank(variants_per_cue: int = 3, force_rebuild: bool = false) -> Dictionary:
	var count := clampi(variants_per_cue, 1, 4)
	if not force_rebuild and _VARIANT_CACHE.has(count):
		return (_VARIANT_CACHE[count] as Dictionary).duplicate(true)

	var base_bank := synthesize_bank(force_rebuild)
	var out: Dictionary = {}

	for cue in CORE_CUES + ["wall_bounce", "cast_sigil"] + STAGE12_CUES.keys() + ICE_CUES:
		var arr: Array = []
		for v in count:
			arr.append(base_bank[cue] if v == 0 else synthesize_cue(str(cue), v))
		out[cue] = arr

	for alias_id in ALIAS_CUES.keys():
		var target := str(ALIAS_CUES[alias_id])
		out[alias_id] = (out[target] as Array).duplicate()

	for manifest_id in MANIFEST_FALLBACK_MAP.keys():
		var spec: Array = MANIFEST_FALLBACK_MAP[manifest_id]
		var base_cue := str(spec[0])
		var rate_scale := float(spec[1])
		var farr: Array = []
		for v in count:
			farr.append(_retune_wav(out[base_cue][v] as AudioStreamWAV, rate_scale * (1.0 + float(v - 1) * 0.025)))
		out[manifest_id] = farr

	_VARIANT_CACHE[count] = out.duplicate(true)
	return out

func synthesize_cue(cue_id: String, variant_idx: int = 0) -> AudioStreamWAV:
	var canonical := str(ALIAS_CUES.get(cue_id, cue_id))
	var detune := 1.0 + float(variant_idx) * 0.028
	var seed_base := _seed_for(canonical, variant_idx)
	var samples := PackedFloat32Array()
	if STAGE12_CUES.has(canonical):
		return _pack_wav_16bit(_awakening_pcm(STAGE12_CUES[canonical], detune, seed_base), MIX_RATE)

	match canonical:
		"ice_slash":
			samples = _gen_ice_slash(detune, seed_base)
		"ice_heavy":
			samples = _gen_ice_heavy(detune, seed_base)
		"ice_bolt":
			samples = _gen_ice_bolt(detune, seed_base)
		"ice_beam":
			samples = _gen_ice_beam(detune, seed_base)
		"ice_mist":
			samples = _gen_ice_mist(detune, seed_base)
		"ice_vortex":
			samples = _gen_ice_vortex(detune, seed_base)
		"ice_swordwave":
			samples = _gen_ice_swordwave(detune, seed_base)
		"ice_columns":
			samples = _gen_ice_columns(detune, seed_base)
		"ice_freeze":
			samples = _gen_ice_freeze(detune, seed_base)
		"ice_shatter":
			samples = _gen_ice_shatter(detune, seed_base)
		"ice_awaken":
			samples = _gen_ice_awaken(detune, seed_base)
		"ice_burial":
			samples = _gen_ice_burial(detune, seed_base)
		"blade_swing":
			samples = _gen_blade_swing(detune, seed_base)
		"light_hit", "hit_light":
			samples = _gen_light_hit(detune, seed_base)
		"mid_hit", "hit_mid":
			samples = _gen_mid_hit(detune, seed_base)
		"heavy_hit", "hit_heavy":
			samples = _gen_heavy_hit(detune, seed_base)
		"guard_clang", "guard":
			samples = _gen_guard_clang(detune, seed_base)
		"clash_clang":
			samples = _gen_clash_clang(detune, seed_base)
		"super_freeze_boom":
			samples = _gen_super_freeze_boom(detune, seed_base)
		"guard_crush_shatter":
			samples = _gen_guard_crush_shatter(detune, seed_base)
		"dash_whoosh":
			samples = _gen_dash_whoosh(detune, seed_base)
		"parry_gong":
			samples = _gen_parry_gong(detune, seed_base)
		"wall_bounce":
			samples = _gen_wall_bounce(detune, seed_base)
		"cast_sigil":
			samples = _gen_cast_sigil(detune, seed_base)
		_:
			samples = _gen_heavy_hit(detune, seed_base)

	return _pack_wav_16bit(samples, MIX_RATE)

func _awakening_pcm(spec: Array, detune: float, seed: int) -> PackedFloat32Array:
	var duration: float = spec[0]
	var first: float = spec[1] * detune
	var last: float = spec[2] * detune
	var noise_mix: float = spec[3]
	var samples := PackedFloat32Array()
	samples.resize(roundi(duration * MIX_RATE))
	var phase := 0.0
	var state := seed
	var filtered := 0.0
	for i in samples.size():
		var time := float(i) / MIX_RATE
		var t := time / duration
		phase += TAU * lerpf(first, last, t) / MIX_RATE
		state = (state * 1664525 + 1013904223) & 0xffffffff
		var noise := (float(state & 65535) / 32767.5) - 1.0
		filtered += (noise - filtered) * (0.58 if first > 600.0 else 0.12)
		var attack := smoothstep(0.0, 0.016 if duration > 0.4 else 0.006, time)
		var envelope := attack * pow(1.0 - t, 1.8)
		var resonance := sin(phase) * 0.56 + sin(phase * 2.73 + sin(phase * 0.51) * 0.7) * 0.20 + sin(phase * 4.14) * 0.10
		var crackle := noise_mix * (0.54 + 0.46 * pow(absf(sin(time * TAU * 31.0)), 4.0))
		var rumble := 0.21 * sin(TAU * (58.0 - 15.0 * t) * time) if first < 235.0 else 0.0
		samples[i] = envelope * (resonance + filtered * crackle + rumble)
	return samples

func _gen_ice_slash(detune: float, seed: int) -> PackedFloat32Array:
	return _ice_layers(0.17, 900.0, 280.0, 2660.0, 93.0, 0.080, 0.36, 0.30, 6, [0.015], detune, seed)

func _gen_ice_heavy(detune: float, seed: int) -> PackedFloat32Array:
	return _ice_layers(0.26, 870.0, 280.0, 2100.0, 72.0, 0.110, 0.40, 0.92, 9, [0.026], detune, seed)

func _gen_ice_bolt(detune: float, seed: int) -> PackedFloat32Array:
	return _ice_layers(0.23, 980.0, 330.0, 2900.0, 111.0, 0.067, 0.45, 0.41, 7, [0.008, 0.078], detune, seed)

func _gen_ice_beam(detune: float, seed: int) -> PackedFloat32Array:
	return _ice_layers(0.39, 950.0, 270.0, 2280.0, 79.0, 0.14, 0.52, 0.72, 10, [0.022, 0.104], detune, seed)

func _gen_ice_mist(detune: float, seed: int) -> PackedFloat32Array:
	return _ice_layers(0.47, 790.0, 280.0, 1930.0, 91.0, 0.13, 0.60, 0.30, 8, [0.038, 0.176, 0.292], detune, seed)

func _gen_ice_vortex(detune: float, seed: int) -> PackedFloat32Array:
	return _ice_layers(0.62, 920.0, 280.0, 1830.0, 66.0, 0.14, 0.57, 0.65, 12, [0.019, 0.158, 0.292, 0.414], detune, seed)

func _gen_ice_swordwave(detune: float, seed: int) -> PackedFloat32Array:
	return _ice_layers(0.39, 940.0, 300.0, 2120.0, 85.0, 0.11, 0.45, 0.75, 9, [0.019, 0.130], detune, seed)

func _gen_ice_columns(detune: float, seed: int) -> PackedFloat32Array:
	return _ice_layers(0.51, 830.0, 260.0, 2020.0, 62.0, 0.092, 0.37, 1.15, 11, [0.016, 0.116, 0.23], detune, seed)

func _gen_ice_freeze(detune: float, seed: int) -> PackedFloat32Array:
	return _ice_layers(0.48, 850.0, 310.0, 3040.0, 99.0, 0.10, 0.46, 0.54, 14, [0.046, 0.188], detune, seed)

func _gen_ice_shatter(detune: float, seed: int) -> PackedFloat32Array:
	return _ice_layers(0.43, 950.0, 290.0, 2470.0, 72.0, 0.074, 0.52, 0.81, 14, [0.009, 0.103], detune, seed)

func _gen_ice_awaken(detune: float, seed: int) -> PackedFloat32Array:
	return _ice_layers(0.84, 880.0, 280.0, 2200.0, 61.0, 0.14, 0.55, 0.81, 12, [0.119, 0.287, 0.416, 0.605], detune, seed)

func _gen_ice_burial(detune: float, seed: int) -> PackedFloat32Array:
	return _ice_layers(0.94, 900.0, 280.0, 1890.0, 60.0, 0.13, 0.47, 1.20, 14, [0.036, 0.164, 0.279, 0.445, 0.691], detune, seed)

func _ice_layers(duration: float, wind_start: float, wind_end: float, blade_hz: float,
		hammer_hz: float, wind_time: float, wind_gain: float, hammer_gain: float,
		crack_count: int, accents: Array, detune: float, seed: int) -> PackedFloat32Array:
	var samples := PackedFloat32Array()
	samples.resize(roundi(duration * MIX_RATE))
	var state := seed
	var high_mix := 0.0
	var low_mix := 0.0
	var crack_filter := 0.0
	var crack_starts := PackedFloat32Array()
	var crack_lengths := PackedFloat32Array()
	for pulse in crack_count:
		state = _xorshift(state)
		crack_starts.append(0.014 + duration * 0.71 * (float(pulse) + 0.8 * float(state & 65535) / 65535.0) / crack_count)
		state = _xorshift(state)
		crack_lengths.append(lerpf(0.003, 0.008, float(state & 65535) / 65535.0))
	var crack_index := 0
	var accent_index := 0
	for i in samples.size():
		var time := float(i) / MIX_RATE
		while accent_index + 1 < accents.size() and time >= float(accents[accent_index + 1]):
			accent_index += 1
		var age := time - float(accents[accent_index])
		var phrasing := pow(0.8, accent_index)
		state = _xorshift(state)
		var noise := float(state & 65535) / 32767.5 - 1.0

		# A swept band of air, using the difference of two low-pass filters.
		var wind_age := time if accent_index == 0 else age
		var sweep := clampf(wind_age / wind_time, 0.0, 1.0)
		var center := lerpf(wind_start, wind_end, sweep)
		high_mix += (noise - high_mix) * (1.0 - exp(-TAU * center * 1.62 / MIX_RATE))
		low_mix += (noise - low_mix) * (1.0 - exp(-TAU * center * 0.62 / MIX_RATE))
		var wind := (high_mix - low_mix) * wind_gain * sin(PI * sweep) * 2.4

		var steel := 0.0
		var hammer := 0.0
		if age >= 0.0 and age < 0.13:
			if age < 0.032:
				var phase := TAU * blade_hz * detune * age
				var metal := sin(phase * 0.85) + 0.63 * sin(phase * 1.15 + 0.45) + 0.37 * sin(phase * 1.44)
				steel = metal * exp(-age * 136.0) * smoothstep(0.0, 0.001, age) * (0.075 + 0.045 * noise)
			var body := sin(TAU * hammer_hz * detune * age)
			hammer = hammer_gain * body * smoothstep(0.0, 0.007, age) * exp(-age * 34.0) * (1.0 - smoothstep(0.09, 0.13, age))
			hammer += 0.10 * hammer_gain * noise * sin(PI * clampf(age / 0.008, 0.0, 1.0))

		while crack_index + 1 < crack_count and time >= crack_starts[crack_index + 1]:
			crack_index += 1
		crack_filter += (noise - crack_filter) * (1.0 - exp(-TAU * 4100.0 / MIX_RATE))
		var crack_age := clampf((time - crack_starts[crack_index]) / crack_lengths[crack_index], 0.0, 1.0)
		var crystal := (noise - crack_filter) * sin(PI * crack_age) * (0.10 + 0.009 * crack_count)
		samples[i] = wind * phrasing + (steel + hammer) * phrasing + crystal
	return samples

func integrate_combat_audio(audio_node: Object) -> Dictionary:
	var bank := synthesize_bank()
	if audio_node == null:
		return bank
	var vbank := synthesize_variant_bank(3)
	if "variants" in audio_node and audio_node.get("variants") is Dictionary:
		var variants: Dictionary = audio_node.get("variants")
		for k in vbank.keys():
			if k in CORE_CUES or k in ICE_CUES or ALIAS_CUES.has(k) or k in ["wall_bounce", "cast_sigil"] or not variants.has(k):
				variants[k] = vbank[k]
	return bank

# ───────────────────────────── Acoustic Layer Generators ─────────────────────────────

func _gen_blade_swing(detune: float, seed_val: int) -> PackedFloat32Array:
	var dur := 0.17
	var n := int(dur * float(MIX_RATE))
	var out := PackedFloat32Array()
	out.resize(n)
	var inv_sr := 1.0 / float(MIX_RATE)
	var state := seed_val
	var bp_low := 0.0
	var bp_band := 0.0
	var ph_edge := 0.0
	var ph_air := 0.0

	for i in n:
		var t := float(i) * inv_sr
		var u := t / dur
		state = _xorshift(state)
		var wn := _noise_from_state(state)

		# 1. Steel draw transient (first 14ms crisp high-sheen slice)
		var draw_env := exp(-t * 145.0)
		var draw_sig := wn * draw_env * 0.55

		# 2. Resonant state-variable bandpass wind slice (1950 Hz -> 560 Hz -> 1080 Hz)
		var sweep_hz := (1950.0 * exp(-t * 15.0) + 460.0 + 420.0 * sin(u * PI)) * detune
		var f := clampf(2.0 * sin(PI * sweep_hz * inv_sr), 0.02, 0.82)
		var q := 0.24
		bp_low += f * bp_band
		var bp_high := wn - bp_low - q * bp_band
		bp_band += f * bp_high
		var wind_env := sin(pow(u, 0.62) * PI) * exp(-t * 5.2)

		# 3. Sword-Qi singing harmonic edge (2620 Hz -> 1680 Hz with subtle FM)
		var edge_hz := lerpf(2620.0, 1680.0, pow(u, 0.55)) * detune
		ph_air += TAU * 310.0 * inv_sr
		ph_edge += TAU * (edge_hz + sin(ph_air) * 95.0) * inv_sr
		var edge_env := smoothstep(0.0, 0.012, t) * exp(-t * 21.0)
		var edge_sig := sin(ph_edge) * edge_env * 0.34

		out[i] = draw_sig + bp_band * wind_env * 1.45 + edge_sig
	return out

func _gen_light_hit(detune: float, seed_val: int) -> PackedFloat32Array:
	var dur := 0.15
	var n := int(dur * float(MIX_RATE))
	var out := PackedFloat32Array()
	out.resize(n)
	var inv_sr := 1.0 / float(MIX_RATE)
	var state := seed_val
	var ph_chest := 0.0
	var ph_body := 0.0
	var bp_l := 0.0
	var bp_b := 0.0
	var lp := 0.0

	for i in n:
		var t := float(i) * inv_sr
		state = _xorshift(state)
		var wn := _noise_from_state(state)

		# 1. 皮肉脆响瞬态 (0..6ms, resonant slap around 2250 Hz)
		var slap_env := exp(-t * 255.0)
		var f_slap := clampf(2.0 * sin(PI * (2250.0 * detune) * inv_sr), 0.04, 0.72)
		bp_l += f_slap * bp_b
		var bp_h := wn - bp_l - 0.34 * bp_b
		bp_b += f_slap * bp_h
		var slap := (bp_b * 1.55 + wn * 0.42) * slap_env

		# 2. 135Hz 胸腔短促低频鼓点 (135 Hz -> 76 Hz fast punch thump)
		var chest_hz := (76.0 + 59.0 * exp(-t * 48.0)) * detune
		ph_chest += TAU * chest_hz * inv_sr
		var chest_env := exp(-t * 23.0)
		var chest := (sin(ph_chest) + 0.38 * sin(ph_chest * 2.0 + 0.25)) * chest_env

		# 3. 拳肉实打中频骨感 (410 Hz -> 175 Hz)
		var body_hz := (175.0 + 235.0 * exp(-t * 42.0)) * detune
		ph_body += TAU * body_hz * inv_sr
		lp += 0.24 * (wn - lp)
		var body := (sin(ph_body + lp * 1.6) * 0.50 + lp * 0.65) * exp(-t * 34.0)

		out[i] = _soft_clip((slap * 0.92 + chest * 1.32 + body * 0.72) * 1.28)
	return out

func _gen_mid_hit(detune: float, seed_val: int) -> PackedFloat32Array:
	var dur := 0.21
	var n := int(dur * float(MIX_RATE))
	var out := PackedFloat32Array()
	out.resize(n)
	var inv_sr := 1.0 / float(MIX_RATE)
	var state := seed_val
	var ph_sub := 0.0
	var ph_body := 0.0
	var bp_l := 0.0
	var bp_b := 0.0
	var lp := 0.0

	for i in n:
		var t := float(i) * inv_sr
		state = _xorshift(state)
		var wn := _noise_from_state(state)

		# 1. 骨骼闷脆瞬态 (0..8ms, 1550 Hz crack)
		var snap_env := exp(-t * 215.0)
		var f_snap := clampf(2.0 * sin(PI * (1550.0 * detune) * inv_sr), 0.04, 0.65)
		bp_l += f_snap * bp_b
		var bp_h := wn - bp_l - 0.36 * bp_b
		bp_b += f_snap * bp_h
		var snap := (bp_b * 1.60 + wn * 0.48) * snap_env

		# 2. 95Hz 沉重冲击低音 (195 Hz -> 95 Hz -> 56 Hz)
		var sub_hz := (56.0 + 39.0 * exp(-t * 18.0) + 100.0 * exp(-t * 52.0)) * detune
		ph_sub += TAU * sub_hz * inv_sr
		var sub_env := exp(-t * 14.5)
		var sub_wave := (sin(ph_sub) + 0.46 * sin(ph_sub * 2.0 + 0.3) + 0.16 * sin(ph_sub * 3.0)) * sub_env

		# 3. 拳劲穿透沉闷躯体回响 (320 Hz -> 122 Hz)
		var body_hz := (122.0 + 198.0 * exp(-t * 30.0)) * detune
		ph_body += TAU * body_hz * inv_sr
		lp += 0.18 * (wn - lp)
		var body_sig := (sin(ph_body + lp * 2.1) * 0.56 + lp * 0.85) * exp(-t * 21.0)

		out[i] = _soft_clip((snap * 0.96 + sub_wave * 1.38 + body_sig * 0.82) * 1.32)
	return out

func _gen_heavy_hit(detune: float, seed_val: int) -> PackedFloat32Array:
	var dur := 0.28
	var n := int(dur * float(MIX_RATE))
	var out := PackedFloat32Array()
	out.resize(n)
	var inv_sr := 1.0 / float(MIX_RATE)
	var state := seed_val
	var ph_sub := 0.0
	var ph_body := 0.0
	var ph_tear := 0.0
	var lp := 0.0
	var bp_l := 0.0
	var bp_b := 0.0

	for i in n:
		var t := float(i) * inv_sr
		state = _xorshift(state)
		var wn := _noise_from_state(state)

		# 1. 重拳破甲骨裂瞬态 (0..10ms)
		var snap_env := exp(-t * 195.0)
		var f_snap := 0.34
		bp_l += f_snap * bp_b
		var bp_h := wn - bp_l - 0.36 * bp_b
		bp_b += f_snap * bp_h
		var snap := (bp_b * 1.70 + wn * 0.55) * snap_env

		# 2. 70Hz 重锤地震震荡 (210 Hz -> 70 Hz -> 36 Hz)
		var sub_hz := (36.0 + 34.0 * exp(-t * 12.0) + 140.0 * exp(-t * 42.0)) * detune
		ph_sub += TAU * sub_hz * inv_sr
		var sub_env := exp(-t * 10.2)
		var sub_wave := (sin(ph_sub) + 0.48 * sin(ph_sub * 2.0 + 0.3) + 0.22 * sin(ph_sub * 3.0)) * sub_env

		# 3. 气劲撕裂与胸腔轰鸣 (460 Hz -> 108 Hz)
		var body_hz := (108.0 + 352.0 * exp(-t * 26.0)) * detune
		ph_body += TAU * body_hz * inv_sr
		lp += 0.16 * (wn - lp)
		var grit_env := exp(-t * 16.5)
		var body_sig := (sin(ph_body + lp * 2.6) * 0.58 + lp * 0.96) * grit_env

		# 4. 气爆撕裂高频尾波 (980 Hz -> 260 Hz)
		var tear_hz := (260.0 + 720.0 * exp(-t * 34.0)) * detune
		ph_tear += TAU * tear_hz * inv_sr
		var tear_sig := sin(ph_tear + wn * 1.8) * exp(-t * 28.0) * 0.34

		out[i] = _soft_clip((snap * 1.02 + sub_wave * 1.48 + body_sig * 0.88 + tear_sig) * 1.35)
	return out

func _gen_guard_clang(detune: float, seed_val: int) -> PackedFloat32Array:
	var dur := 0.24
	var n := int(dur * float(MIX_RATE))
	var out := PackedFloat32Array()
	out.resize(n)
	var inv_sr := 1.0 / float(MIX_RATE)
	var state := seed_val
	# 玄玉金罡盾防：厚实青铜玄玉共鸣模态（比拼刀更沉稳干脆，绝不尖刺）
	var modes := [640.0, 1085.0, 1690.0, 2480.0, 3520.0]
	var decays := [14.5, 17.5, 22.0, 28.0, 36.0]
	var amps := [0.46, 0.40, 0.32, 0.22, 0.14]
	var phases := [0.0, 0.5, 1.2, 2.1, 3.0]
	var ph_mod := 0.0
	var ph_brace := 0.0
	var hp_prev := 0.0

	for i in n:
		var t := float(i) * inv_sr
		state = _xorshift(state)
		var wn := _noise_from_state(state)
		var hp := wn - hp_prev
		hp_prev = wn * 0.85

		# 1. 金铁格挡脆击火花 (0..6ms)
		var spark := hp * exp(-t * 275.0) * 0.92

		# 2. 玄玉金罡共鸣铿锵
		ph_mod += TAU * (1620.0 * detune) * inv_sr
		var fm_sig := sin(ph_mod) * 1.9 * exp(-t * 48.0)
		var clang := 0.0
		for m in modes.size():
			phases[m] = float(phases[m]) + TAU * (float(modes[m]) * detune) * inv_sr
			clang += sin(float(phases[m]) + fm_sig * (0.32 + float(m) * 0.14)) * float(amps[m]) * exp(-t * float(decays[m]))

		# 3. 稳固扎马承力低频顿感 (148 Hz -> 62 Hz)
		var brace_hz := (62.0 + 86.0 * exp(-t * 42.0)) * detune
		ph_brace += TAU * brace_hz * inv_sr
		var brace := (sin(ph_brace) + 0.32 * sin(ph_brace * 2.0)) * exp(-t * 21.0) * 0.86

		out[i] = _soft_clip((spark + clang * 0.96 + brace) * 1.28)
	return out

func _gen_clash_clang(detune: float, seed_val: int) -> PackedFloat32Array:
	var dur := 0.34
	var n := int(dur * float(MIX_RATE))
	var out := PackedFloat32Array()
	out.resize(n)
	var inv_sr := 1.0 / float(MIX_RATE)
	var state := seed_val
	# Inharmonic forged-steel katana/spear modal partials
	var modes := [1188.0, 1762.0, 2684.0, 3915.0, 5240.0, 6610.0]
	var decays := [9.5, 11.5, 14.0, 18.5, 24.0, 31.0]
	var amps := [0.44, 0.38, 0.34, 0.25, 0.18, 0.12]
	var phases := [0.0, 0.4, 1.1, 2.0, 2.7, 3.5]
	var ph_mod := 0.0
	var ph_sub := 0.0
	var hp_prev := 0.0

	for i in n:
		var t := float(i) * inv_sr
		state = _xorshift(state)
		var wn := _noise_from_state(state)
		var hp := wn - hp_prev
		hp_prev = wn * 0.88

		# 1. Anvil spark burst (0..7ms + secondary scrape 8..22ms)
		var spark := hp * (exp(-t * 260.0) * 0.95 + exp(-maxf(0.0, t - 0.009) * 95.0) * 0.28)

		# 2. FM metallic clash bell ring
		ph_mod += TAU * (2415.0 * detune) * inv_sr
		var fm_idx := 2.6 * exp(-t * 42.0)
		var fm_sig := sin(ph_mod) * fm_idx
		var ring := 0.0
		for m in modes.size():
			phases[m] = float(phases[m]) + TAU * (float(modes[m]) * detune) * inv_sr
			ring += sin(float(phases[m]) + fm_sig * (0.4 + float(m) * 0.18)) * float(amps[m]) * exp(-t * float(decays[m]))

		# 3. Shockwave air-pressure thump underneath
		var sub_hz := 46.0 + 118.0 * exp(-t * 38.0)
		ph_sub += TAU * sub_hz * inv_sr
		var sub := sin(ph_sub) * exp(-t * 18.0) * 0.58

		out[i] = _soft_clip((spark + ring * 0.92 + sub) * 1.22)
	return out

func _gen_super_freeze_boom(detune: float, seed_val: int) -> PackedFloat32Array:
	var dur := 0.62
	var n := int(dur * float(MIX_RATE))
	var out := PackedFloat32Array()
	out.resize(n)
	var inv_sr := 1.0 / float(MIX_RATE)
	var state := seed_val
	var ph_tear := 0.0
	var ph_sub := 0.0
	var chord_hz := [220.0, 330.0, 495.0, 660.0, 990.0]
	var chord_ph := [0.0, 0.7, 1.5, 2.3, 3.1]
	var lp_noise := 0.0

	for i in n:
		var t := float(i) * inv_sr
		state = _xorshift(state)
		var wn := _noise_from_state(state)
		lp_noise += 0.09 * (wn - lp_noise)

		# 1. Pre-snap vacuum pull (0..32ms) -> BVN BlackBackView time-halt flash at t = 32ms
		var pre_env := smoothstep(0.0, 0.030, t) * step_fall(t, 0.032, 160.0)
		var hit_t := maxf(0.0, t - 0.028)
		var hit_on := 1.0 if t >= 0.028 else 0.0

		# 2. Downward dimensional slash sweep (2900 Hz -> 92 Hz)
		var tear_hz := (92.0 + 2800.0 * exp(-hit_t * 26.0)) * detune
		ph_tear += TAU * tear_hz * inv_sr
		var tear := sin(ph_tear + wn * 0.35 * exp(-hit_t * 40.0)) * exp(-hit_t * 14.0) * hit_on * 0.52

		# 3. Colossal tectonic bass boom (98 Hz -> 31 Hz)
		var sub_hz := (31.0 + 67.0 * exp(-hit_t * 11.0)) * detune
		ph_sub += TAU * sub_hz * inv_sr
		var sub_env := exp(-hit_t * 4.4) * hit_on
		var sub := (sin(ph_sub) + 0.42 * sin(ph_sub * 2.0) + 0.18 * sin(ph_sub * 3.0)) * sub_env

		# 4. Spring-Autumn-Cicada / Dragon-Emperor crystalline time-freeze resonance
		var shimmer := 0.0
		var shim_env := smoothstep(0.028, 0.085, t) * exp(-hit_t * 3.6) * hit_on
		for c_i in chord_hz.size():
			var vibrato := 1.0 + 0.006 * sin(t * 24.0 + float(c_i))
			chord_ph[c_i] = float(chord_ph[c_i]) + TAU * float(chord_hz[c_i]) * detune * vibrato * inv_sr
			shimmer += sin(float(chord_ph[c_i])) * (0.24 / float(1 + c_i * 0.35))

		var crack := wn * exp(-hit_t * 190.0) * hit_on * 0.65
		var pre_whoosh := lp_noise * pre_env * 1.4
		out[i] = _soft_clip((pre_whoosh + crack + tear + sub * 0.95 + shimmer * shim_env * 0.85) * 1.15)
	return out

func _gen_guard_crush_shatter(detune: float, seed_val: int) -> PackedFloat32Array:
	var dur := 0.44
	var n := int(dur * float(MIX_RATE))
	var out := PackedFloat32Array()
	out.resize(n)
	var inv_sr := 1.0 / float(MIX_RATE)
	var state := seed_val
	var ph_sub := 0.0
	var shard_times := [0.0, 0.017, 0.038, 0.064, 0.096, 0.138]
	var shard_freqs := [2240.0, 3120.0, 3890.0, 4680.0, 2760.0, 5280.0]
	var shard_ph := [0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
	var hp_last := 0.0
	var lp_boom := 0.0

	for i in n:
		var t := float(i) * inv_sr
		state = _xorshift(state)
		var wn := _noise_from_state(state)
		var hp := wn - hp_last
		hp_last = wn * 0.84
		lp_boom += 0.14 * (wn - lp_boom)

		# 1. Heavy barrier-buckle low impact (215 Hz -> 36 Hz)
		var sub_hz := (36.0 + 179.0 * exp(-t * 28.0)) * detune
		ph_sub += TAU * sub_hz * inv_sr
		var buckle := (sin(ph_sub) + 0.50 * sin(ph_sub * 2.0) + 0.25 * sin(ph_sub * 3.0)) * exp(-t * 8.4) * 1.18
		var blast := lp_boom * exp(-t * 14.0) * 0.75

		# 2. Staggered hexagonal jade/gold barrier fracture chimes + glass grit bursts
		var shards := 0.0
		for s_i in shard_times.size():
			var dt := t - float(shard_times[s_i])
			if dt >= 0.0:
				var f_hz := float(shard_freqs[s_i]) * detune
				shard_ph[s_i] = float(shard_ph[s_i]) + TAU * f_hz * inv_sr
				var s_env := exp(-dt * (25.0 + float(s_i) * 3.0))
				var chime := (sin(float(shard_ph[s_i])) + 0.52 * sin(float(shard_ph[s_i]) * 1.414)) * s_env
				var burst := hp * exp(-dt * 145.0) * 0.68
				shards += (chime * 0.34 + burst) * (1.0 - float(s_i) * 0.09)

		out[i] = _soft_clip((buckle + blast + shards) * 1.28)
	return out

func _gen_dash_whoosh(detune: float, seed_val: int) -> PackedFloat32Array:
	var dur := 0.16
	var n := int(dur * float(MIX_RATE))
	var out := PackedFloat32Array()
	out.resize(n)
	var inv_sr := 1.0 / float(MIX_RATE)
	var state := seed_val
	var bp_low := 0.0
	var bp_band := 0.0
	var ph_step := 0.0
	var ph_zap := 0.0

	for i in n:
		var t := float(i) * inv_sr
		var u := t / dur
		state = _xorshift(state)
		var wn := _noise_from_state(state)

		# 1. Crisp footwork push-off thump (148 Hz -> 56 Hz)
		var step_hz := (56.0 + 92.0 * exp(-t * 58.0)) * detune
		ph_step += TAU * step_hz * inv_sr
		var foot := sin(ph_step) * exp(-t * 36.0) * 0.62

		# 2. High-speed Shunpo Doppler air displacement (540 -> 2480 -> 420 Hz)
		var doppler := sin(pow(u, 0.72) * PI)
		var cutoff := (420.0 + 2060.0 * doppler) * detune
		var f := clampf(2.0 * sin(PI * cutoff * inv_sr), 0.03, 0.85)
		bp_low += f * bp_band
		var bp_high := wn - bp_low - 0.30 * bp_band
		bp_band += f * bp_high
		var air_env := sin(pow(u, 0.58) * PI) * exp(-t * 4.5)

		# 3. Subtle lightning/qi static crackle on vanish
		ph_zap += TAU * (3350.0 * detune) * inv_sr
		var zap := sin(ph_zap + wn * 3.2) * exp(-t * 52.0) * 0.24

		out[i] = _soft_clip((foot + bp_band * air_env * 1.45 + zap) * 1.15)
	return out

func _gen_parry_gong(detune: float, seed_val: int) -> PackedFloat32Array:
	var dur := 0.48
	var n := int(dur * float(MIX_RATE))
	var out := PackedFloat32Array()
	out.resize(n)
	var inv_sr := 1.0 / float(MIX_RATE)
	var state := seed_val
	# Bronze martial-temple gong & Reverse-Flow jade seal modal partials
	var modes := [312.0, 468.5, 661.0, 994.0, 1496.0, 2235.0, 3180.0]
	var decays := [4.2, 5.0, 6.2, 8.0, 11.5, 16.0, 23.0]
	var amps := [0.48, 0.36, 0.32, 0.26, 0.20, 0.15, 0.10]
	var phases := [0.0, 0.3, 0.9, 1.7, 2.4, 3.1, 4.0]
	var ph_fm := 0.0

	for i in n:
		var t := float(i) * inv_sr
		state = _xorshift(state)
		var wn := _noise_from_state(state)

		# Characteristic bronze gong pitch-glide bloom in first 40ms
		var bloom := 1.0 - 0.022 * exp(-t * 28.0)
		ph_fm += TAU * (936.0 * detune) * inv_sr
		var fm_shimmer := sin(ph_fm) * 1.85 * exp(-t * 16.0)

		var gong := 0.0
		for m in modes.size():
			var beat := 1.0 + (0.0035 if m % 2 == 1 else -0.0025)
			phases[m] = float(phases[m]) + TAU * (float(modes[m]) * detune * bloom * beat) * inv_sr
			gong += sin(float(phases[m]) + fm_shimmer * (0.25 + float(m) * 0.14)) * float(amps[m]) * exp(-t * float(decays[m]))

		var strike := wn * exp(-t * 195.0) * 0.55
		out[i] = _soft_clip((strike + gong * 0.92) * 1.15)
	return out

func _gen_wall_bounce(detune: float, seed_val: int) -> PackedFloat32Array:
	var dur := 0.28
	var n := int(dur * float(MIX_RATE))
	var out := PackedFloat32Array()
	out.resize(n)
	var inv_sr := 1.0 / float(MIX_RATE)
	var state := seed_val
	var ph_rock := 0.0
	var lp := 0.0

	for i in n:
		var t := float(i) * inv_sr
		state = _xorshift(state)
		var wn := _noise_from_state(state)
		lp += 0.22 * (wn - lp)

		var rock_hz := (38.0 + 132.0 * exp(-t * 32.0)) * detune
		ph_rock += TAU * rock_hz * inv_sr
		var slam := (sin(ph_rock) + 0.35 * sin(ph_rock * 2.2)) * exp(-t * 10.5)
		var rubble := lp * (exp(-t * 24.0) * 0.85 + exp(-maxf(0.0, t - 0.045) * 35.0) * 0.42)
		out[i] = _soft_clip((slam * 1.15 + rubble) * 1.2)
	return out

func _gen_cast_sigil(detune: float, seed_val: int) -> PackedFloat32Array:
	var dur := 0.30
	var n := int(dur * float(MIX_RATE))
	var out := PackedFloat32Array()
	out.resize(n)
	var inv_sr := 1.0 / float(MIX_RATE)
	var state := seed_val
	var notes := [261.63, 392.00, 523.25, 783.99, 1174.66]
	var ph := [0.0, 0.5, 1.2, 2.1, 2.9]

	for i in n:
		var t := float(i) * inv_sr
		var u := t / dur
		state = _xorshift(state)
		var wn := _noise_from_state(state)
		var env := smoothstep(0.0, 0.035, t) * exp(-t * 5.8)
		var rise := 1.0 + 0.06 * u
		var sig := 0.0
		for k in notes.size():
			ph[k] = float(ph[k]) + TAU * float(notes[k]) * detune * rise * inv_sr
			sig += sin(float(ph[k])) * (0.28 / float(1 + k * 0.4))
		var sparkle := wn * exp(-t * 65.0) * 0.22
		out[i] = _soft_clip((sig * env + sparkle) * 1.1)
	return out

# ───────────────────────────── Deterministic DSP & PCM Packing ─────────────────────────────

func step_fall(t: float, edge: float, sharpness: float) -> float:
	if t <= edge:
		return 1.0
	return exp(-(t - edge) * sharpness)

func _soft_clip(x: float) -> float:
	var x2 := x * x
	return x * (27.0 + x2) / (27.0 + 9.0 * x2)

func _seed_for(name: String, variant_idx: int) -> int:
	var h := 2166136261
	for i in name.length():
		h = ((h ^ name.unicode_at(i)) * 16777619) & 0x7fffffff
	h = ((h ^ ((variant_idx + 1) * 2654435761)) * 1274126177) & 0x7fffffff
	return maxi(1, h)

func _xorshift(state: int) -> int:
	var x := state & 0x7fffffff
	if x == 0:
		x = 0x13579bdf
	x = (x ^ ((x << 13) & 0x7fffffff)) & 0x7fffffff
	x = (x ^ (x >> 17)) & 0x7fffffff
	x = (x ^ ((x << 5) & 0x7fffffff)) & 0x7fffffff
	return maxi(1, x)

func _noise_from_state(state: int) -> float:
	return (float(state & 0xffff) / 32767.5) - 1.0

func _pack_wav_16bit(samples: PackedFloat32Array, mix_rate: int) -> AudioStreamWAV:
	var count := samples.size()
	var peak := 0.0001
	for i in count:
		var a := absf(samples[i])
		if a > peak:
			peak = a
	var gain := PEAK_TARGET / peak

	# Short 2.5ms anti-click de-esser fade-out on final tail samples
	var fade_samples := mini(int(float(mix_rate) * 0.004), maxi(1, count / 8))
	var fade_start := count - fade_samples

	var pcm := PackedByteArray()
	pcm.resize(count * 2)
	for i in count:
		var s := samples[i] * gain
		if i >= fade_start:
			s *= float(count - 1 - i) / float(fade_samples)
		var q := clampi(roundi(s * 32767.0), -32768, 32767)
		var u16 := q & 0xffff
		var o := i * 2
		pcm[o] = u16 & 0xff
		pcm[o + 1] = (u16 >> 8) & 0xff

	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = mix_rate
	wav.stereo = false
	wav.loop_mode = AudioStreamWAV.LOOP_DISABLED
	wav.data = pcm
	return wav

func _retune_wav(base: AudioStreamWAV, rate_scale: float) -> AudioStreamWAV:
	var wav := AudioStreamWAV.new()
	wav.format = base.format
	wav.mix_rate = clampi(roundi(float(base.mix_rate) * rate_scale), 16000, 96000)
	wav.stereo = base.stereo
	wav.loop_mode = base.loop_mode
	wav.data = base.data
	return wav
