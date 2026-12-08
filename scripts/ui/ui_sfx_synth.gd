class_name UISfxSynth
extends RefCounted
## 程序化玉磬 / 金石印章 UI 音效合成器（零外置音频依赖，纯确定性 16-bit PCM WAV）

const SAMPLE_RATE := 22050
const POOL_SIZE := 3

var _owner: Node
var _players: Array[AudioStreamPlayer] = []
var _streams: Dictionary = {}
var _cursor := 0
var _last_hover_msec := 0

func setup(owner: Node) -> void:
	_owner = owner
	_build_bank()
	for i in POOL_SIZE:
		var p := AudioStreamPlayer.new()
		p.bus = "SFX" if AudioServer.get_bus_index("SFX") >= 0 else "Master"
		p.volume_db = -10.0
		_owner.add_child(p)
		_players.append(p)

func _build_bank() -> void:
	# 悬停：轻敲玉磬清音（五声音阶泛音）
	_streams["hover"] = _synth_tone(0.048, [1318.5, 1975.5], [0.42, 0.22], 62.0, 0.0, 0.04)
	# 确认：青铜玉印落章（沉稳金石泛音 + 低频印身微震）
	_streams["confirm"] = _synth_tone(0.115, [659.25, 987.77, 1318.5, 165.0], [0.45, 0.28, 0.14, 0.26], 24.0, 0.0, 0.07)
	# 返回：沉玉缓降
	_streams["back"] = _synth_tone(0.095, [523.25, 392.0], [0.42, 0.30], 30.0, -0.22, 0.03)
	# 切换页签：竹简/玉牌脆响
	_streams["tab"] = _synth_tone(0.056, [880.0, 1480.0], [0.38, 0.24], 54.0, 0.05, 0.09)
	# 拒绝 / 冲突：钝木朱砂双顿
	_streams["error"] = _synth_tone(0.125, [220.0, 165.0], [0.55, 0.40], 22.0, -0.18, 0.06)

func _synth_tone(
	duration_sec: float,
	freqs: Array,
	amps: Array,
	decay: float,
	pitch_bend: float,
	click_noise: float
) -> AudioStreamWAV:
	var count := maxi(1, int(roundf(duration_sec * float(SAMPLE_RATE))))
	var data := PackedByteArray()
	data.resize(count * 2)
	var seed_val: int = 2463534242
	for i in count:
		var t := float(i) / float(SAMPLE_RATE)
		var norm := float(i) / float(count)
		var attack := clampf(t / 0.0025, 0.0, 1.0)
		var env := attack * exp(-decay * t)
		var sample := 0.0
		var bend := 1.0 + pitch_bend * norm
		for k in freqs.size():
			var f := float(freqs[k]) * bend
			var a := float(amps[k]) if k < amps.size() else 0.2
			sample += sin(TAU * f * t) * a
		if click_noise > 0.0 and t < 0.012:
			seed_val = (seed_val * 1664525 + 1013904223) & 0x7FFFFFFF
			var n := (float(seed_val & 0xFFFF) / 32768.0) - 1.0
			sample += n * click_noise * (1.0 - t / 0.012)
		var v := clampi(int(roundf(sample * env * 22000.0)), -32767, 32767)
		data[i * 2] = v & 0xFF
		data[i * 2 + 1] = (v >> 8) & 0xFF
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = SAMPLE_RATE
	wav.stereo = false
	wav.data = data
	return wav

func play(cue: String, sfx_mix_pct: int = 100) -> void:
	if DisplayServer.get_name() == "headless":
		return
	if sfx_mix_pct <= 0 or _players.is_empty():
		return
	if not _streams.has(cue):
		return
	if cue == "hover":
		var now := Time.get_ticks_msec()
		if now - _last_hover_msec < 38:
			return
		_last_hover_msec = now
	var p := _players[_cursor % _players.size()]
	_cursor += 1
	p.stream = _streams[cue]
	p.volume_db = -14.0 if cue == "hover" else -9.5
	p.pitch_scale = 1.0
	p.play()
