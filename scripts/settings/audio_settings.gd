extends RefCounted
## Stage 8 · 四轨混音与试听控制器（Master + BGM + SFX + Voice，0..100）
## 向下兼容旧版 3 元素 mix 数组 [bgm, sfx, voice] 双向映射；内建静音开关与 120ms 节流试听回调钩子。

enum Channel {
	MASTER = 0,
	BGM = 1,
	SFX = 2,
	VOICE = 3,
}

const CHANNEL_KEYS: Array[String] = ["master", "bgm", "sfx", "voice"]
const CHANNEL_LABELS: Array[String] = ["主音量", "背景音乐", "战斗音效", "角色语音"]
const BUS_NAMES: Array[String] = ["Master", "Battle", "SFX", "Voice"]
const LEGACY_KEYS: Array[String] = ["bgm", "sfx", "voice"]
const MUTE_DB := -80.0
const DEFAULT_PREVIEW_THROTTLE_MS := 120

var volumes: Array[int] = [100, 100, 100, 100]
var muted: bool = false
var preview_throttle_ms: int = DEFAULT_PREVIEW_THROTTLE_MS
var preview_callback: Callable = Callable()
var preview_count: int = 0
var last_preview_event: Dictionary = {}

var _last_preview_ms: Dictionary = {}
var _time_provider: Callable = Callable()


func set_time_provider(provider: Callable) -> void:
	_time_provider = provider


func set_preview_callback(callback: Callable, throttle_ms: int = DEFAULT_PREVIEW_THROTTLE_MS) -> void:
	preview_callback = callback
	preview_throttle_ms = maxi(0, throttle_ms)


func reset_preview_throttle() -> void:
	_last_preview_ms.clear()


func _now_msec() -> int:
	if _time_provider.is_valid():
		return int(_time_provider.call())
	return Time.get_ticks_msec()


func get_volume(channel: int) -> int:
	var idx: int = clampi(channel, Channel.MASTER, Channel.VOICE)
	return volumes[idx]


func set_volume(channel: int, percent: int, trigger_preview: bool = true) -> int:
	var idx: int = clampi(channel, Channel.MASTER, Channel.VOICE)
	var clamped: int = clampi(percent, 0, 100)
	volumes[idx] = clamped
	if trigger_preview:
		request_preview(idx)
	return clamped


func step_volume(channel: int, delta: int, trigger_preview: bool = true) -> int:
	var idx: int = clampi(channel, Channel.MASTER, Channel.VOICE)
	return set_volume(idx, volumes[idx] + delta, trigger_preview)


func set_muted(value: bool) -> bool:
	muted = value
	return muted


func toggle_muted() -> bool:
	muted = not muted
	return muted


func effective_volume(channel: int) -> int:
	var idx: int = clampi(channel, Channel.MASTER, Channel.VOICE)
	if muted:
		return 0
	if idx == Channel.MASTER:
		return volumes[Channel.MASTER]
	return clampi(roundi(float(volumes[idx]) * float(volumes[Channel.MASTER]) / 100.0), 0, 100)


func percent_to_db(percent: int) -> float:
	var clamped: float = clampf(float(percent) / 100.0, 0.0, 1.0)
	if clamped <= 0.0:
		return MUTE_DB
	return linear_to_db(clamped)


func effective_db(channel: int) -> float:
	return percent_to_db(effective_volume(channel))


func to_legacy_mix() -> Array[int]:
	return [volumes[Channel.BGM], volumes[Channel.SFX], volumes[Channel.VOICE]]


func to_effective_mix() -> Array[int]:
	return [
		effective_volume(Channel.BGM),
		effective_volume(Channel.SFX),
		effective_volume(Channel.VOICE),
	]


func from_legacy_mix(mix_array: Array, keep_master: bool = true) -> void:
	if not keep_master:
		volumes[Channel.MASTER] = 100
	for i in range(mini(3, mix_array.size())):
		var raw = mix_array[i]
		if raw is int or raw is float:
			volumes[i + 1] = clampi(int(round(float(raw))), 0, 100)


func request_preview(channel: int, force: bool = false) -> bool:
	var idx: int = clampi(channel, Channel.MASTER, Channel.VOICE)
	var eff: int = effective_volume(idx)
	if muted or eff <= 0:
		return false
	var now: int = _now_msec()
	if not force and _last_preview_ms.has(idx):
		var elapsed: int = now - int(_last_preview_ms[idx])
		if elapsed >= 0 and elapsed < preview_throttle_ms:
			return false
	_last_preview_ms[idx] = now
	preview_count += 1
	var key: String = CHANNEL_KEYS[idx]
	last_preview_event = {
		"channel": idx,
		"key": key,
		"effective_volume": eff,
		"timestamp_ms": now,
	}
	if preview_callback.is_valid():
		preview_callback.call(key, eff)
	return true


func apply_to_audio_server() -> void:
	var master_idx: int = AudioServer.get_bus_index(BUS_NAMES[Channel.MASTER])
	if master_idx >= 0:
		var master_pct: int = 0 if muted else volumes[Channel.MASTER]
		AudioServer.set_bus_volume_db(master_idx, percent_to_db(master_pct))
		AudioServer.set_bus_mute(master_idx, muted or master_pct <= 0)
	for ch in range(Channel.BGM, Channel.VOICE + 1):
		var bus_idx: int = AudioServer.get_bus_index(BUS_NAMES[ch])
		if bus_idx >= 0:
			var pct: int = 0 if muted else volumes[ch]
			AudioServer.set_bus_volume_db(bus_idx, percent_to_db(pct))
			AudioServer.set_bus_mute(bus_idx, muted or pct <= 0)


func apply_to_combat_audio(combat_audio: Object) -> void:
	var master_idx: int = AudioServer.get_bus_index(BUS_NAMES[Channel.MASTER])
	if master_idx >= 0:
		var master_pct: int = 0 if muted else volumes[Channel.MASTER]
		AudioServer.set_bus_volume_db(master_idx, percent_to_db(master_pct))
		AudioServer.set_bus_mute(master_idx, muted or master_pct <= 0)
	if combat_audio != null and combat_audio.has_method("set_mix"):
		var track_mix: Array[int] = [0, 0, 0]
		if not muted:
			track_mix = to_legacy_mix()
		combat_audio.call("set_mix", track_mix)


func to_dict() -> Dictionary:
	return {
		"master": volumes[Channel.MASTER],
		"bgm": volumes[Channel.BGM],
		"sfx": volumes[Channel.SFX],
		"voice": volumes[Channel.VOICE],
		"muted": muted,
	}


func from_dict(data: Dictionary) -> void:
	if data.is_empty():
		return
	for idx in CHANNEL_KEYS.size():
		var key: String = CHANNEL_KEYS[idx]
		if data.has(key) and (data[key] is int or data[key] is float):
			volumes[idx] = clampi(int(round(float(data[key]))), 0, 100)
	if data.has("muted") and data["muted"] is bool:
		muted = bool(data["muted"])


func reset_defaults() -> void:
	volumes = [100, 100, 100, 100]
	muted = false
	reset_preview_throttle()
