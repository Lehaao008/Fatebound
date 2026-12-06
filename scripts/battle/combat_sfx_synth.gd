class_name CombatSfxSynth
extends RefCounted
## fate-v5 · Stage5C Deterministic Pure-GDScript Combat SFX Procedural Synthesizer (`combat_sfx_synth.gd`)
## Generates 48kHz 16-bit mono PCM `AudioStreamWAV` martial-arts & Gu-energy sound layers
## with zero external binary assets and 100% bit-exact deterministic output.

const MIX_RATE := 48000
const PEAK_TARGET := 0.63 # ~ -4.0 dBFS (matches audio-manifest.json -5 dBFS headroom)

const CORE_CUES := [
	"blade_swing",
	"heavy_hit",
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
}

const MANIFEST_FALLBACK_MAP := {
	"sword_swing": ["blade_swing", 1.04],
	"sword_fly": ["blade_swing", 1.18],
	"hit_light": ["blade_swing", 0.86],
	"hit_mid": ["heavy_hit", 1.16],
	"hit_heavy": ["heavy_hit", 1.00],
	"hit_launch": ["heavy_hit", 0.90],
	"hit_break": ["guard_crush_shatter", 0.96],
	"guard": ["clash_clang", 0.82],
	"parry": ["parry_gong", 1.00],
	"ult_charge": ["super_freeze_boom", 1.00],
	"blood_dash": ["dash_whoosh", 0.94],
	"dragon_punch": ["heavy_hit", 0.84],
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
	for cue in CORE_CUES:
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

	for cue in CORE_CUES + ["wall_bounce", "cast_sigil"]:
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

	match canonical:
		"blade_swing":
			samples = _gen_blade_swing(detune, seed_base)
		"heavy_hit":
			samples = _gen_heavy_hit(detune, seed_base)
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

func integrate_combat_audio(audio_node: Object) -> Dictionary:
	var bank := synthesize_bank()
	if audio_node == null:
		return bank
	var vbank := synthesize_variant_bank(3)
	if "variants" in audio_node and audio_node.get("variants") is Dictionary:
		var variants: Dictionary = audio_node.get("variants")
		for k in vbank.keys():
			if k in CORE_CUES or ALIAS_CUES.has(k) or k in ["wall_bounce", "cast_sigil"] or not variants.has(k):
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

func _gen_heavy_hit(detune: float, seed_val: int) -> PackedFloat32Array:
	var dur := 0.26
	var n := int(dur * float(MIX_RATE))
	var out := PackedFloat32Array()
	out.resize(n)
	var inv_sr := 1.0 / float(MIX_RATE)
	var state := seed_val
	var ph_sub := 0.0
	var ph_body := 0.0
	var lp := 0.0
	var bp_l := 0.0
	var bp_b := 0.0

	for i in n:
		var t := float(i) * inv_sr
		state = _xorshift(state)
		var wn := _noise_from_state(state)

		# 1. Bone/leather impact crack transient (0..9ms)
		var snap_env := exp(-t * 210.0)
		var f_snap := 0.34
		bp_l += f_snap * bp_b
		var bp_h := wn - bp_l - 0.38 * bp_b
		bp_b += f_snap * bp_h
		var snap := (bp_b * 1.6 + wn * 0.5) * snap_env

		# 2. Martial seismic chest/earth sub-drop (182 Hz -> 41 Hz)
		var sub_hz := (41.0 + 141.0 * exp(-t * 36.0)) * detune
		ph_sub += TAU * sub_hz * inv_sr
		var sub_env := exp(-t * 11.5)
		var sub_wave := (sin(ph_sub) + 0.38 * sin(ph_sub * 2.0 + 0.3)) * sub_env

		# 3. Mid-low Gu-energy punch & grit tail (390 Hz -> 115 Hz)
		var body_hz := (115.0 + 275.0 * exp(-t * 28.0)) * detune
		ph_body += TAU * body_hz * inv_sr
		lp += 0.16 * (wn - lp)
		var grit_env := exp(-t * 19.0)
		var body_sig := (sin(ph_body + lp * 2.4) * 0.55 + lp * 0.9) * grit_env

		out[i] = _soft_clip((snap * 0.95 + sub_wave * 1.25 + body_sig * 0.78) * 1.25)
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
	var dur := 0.42
	var n := int(dur * float(MIX_RATE))
	var out := PackedFloat32Array()
	out.resize(n)
	var inv_sr := 1.0 / float(MIX_RATE)
	var state := seed_val
	var ph_sub := 0.0
	var shard_times := [0.0, 0.019, 0.041, 0.068, 0.102, 0.144]
	var shard_freqs := [2240.0, 3120.0, 3890.0, 4680.0, 2760.0, 5280.0]
	var shard_ph := [0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
	var hp_last := 0.0

	for i in n:
		var t := float(i) * inv_sr
		state = _xorshift(state)
		var wn := _noise_from_state(state)
		var hp := wn - hp_last
		hp_last = wn * 0.84

		# 1. Heavy barrier-buckle low impact (196 Hz -> 42 Hz)
		var sub_hz := (42.0 + 154.0 * exp(-t * 30.0)) * detune
		ph_sub += TAU * sub_hz * inv_sr
		var buckle := (sin(ph_sub) + 0.45 * sin(ph_sub * 2.5)) * exp(-t * 9.5) * 0.95

		# 2. Staggered hexagonal jade/gold barrier fracture chimes + glass grit bursts
		var shards := 0.0
		for s_i in shard_times.size():
			var dt := t - float(shard_times[s_i])
			if dt >= 0.0:
				var f_hz := float(shard_freqs[s_i]) * detune
				shard_ph[s_i] = float(shard_ph[s_i]) + TAU * f_hz * inv_sr
				var s_env := exp(-dt * (26.0 + float(s_i) * 3.0))
				var chime := (sin(float(shard_ph[s_i])) + 0.52 * sin(float(shard_ph[s_i]) * 1.414)) * s_env
				var burst := hp * exp(-dt * 150.0) * 0.62
				shards += (chime * 0.32 + burst) * (1.0 - float(s_i) * 0.10)

		out[i] = _soft_clip((buckle + shards) * 1.18)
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
