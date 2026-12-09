extends RefCounted
## Stage 8 · 画面与窗口控制器（分辨率预设 / 窗口模式 / 2x 整数像素锐利缩放 / VSync / 场景动态 / Alt+Enter）
## 纯逻辑独立模块：Headless 模式下自动跳过所有 DisplayServer / Window 系统调用且不产生报错。

enum WindowMode {
	WINDOWED = 0,
	BORDERLESS_FULLSCREEN = 1,
	EXCLUSIVE_FULLSCREEN = 2,
}

const BASE_VIEWPORT := Vector2i(800, 600)
const DEFAULT_RESOLUTION_INDEX := 2
const DEFAULT_WINDOW_MODE := WindowMode.WINDOWED

const RESOLUTION_PRESETS: Array[Dictionary] = [
	{
		"id": "800x600",
		"size": Vector2i(800, 600),
		"label": "800×600 (1x 原生)",
		"integer_factor": 1,
		"recommended": false,
	},
	{
		"id": "1280x960",
		"size": Vector2i(1280, 960),
		"label": "1280×960 (4:3 适中)",
		"integer_factor": 0,
		"recommended": false,
	},
	{
		"id": "1600x1200",
		"size": Vector2i(1600, 1200),
		"label": "1600×1200 (2x 整数倍推荐)",
		"integer_factor": 2,
		"recommended": true,
	},
	{
		"id": "1920x1080",
		"size": Vector2i(1920, 1080),
		"label": "1920×1080 (16:9 宽屏)",
		"integer_factor": 0,
		"recommended": false,
	},
]

const WINDOW_MODE_LABELS: Array[String] = [
	"窗口化",
	"无边框全屏",
	"独占全屏",
]

var resolution_index: int = DEFAULT_RESOLUTION_INDEX
var window_mode: int = DEFAULT_WINDOW_MODE
var integer_scale: bool = false
var vsync: bool = true
var stage_motion: bool = true

var previous_fullscreen_mode: int = WindowMode.BORDERLESS_FULLSCREEN
var force_headless: bool = false
var headless_skipped_calls: int = 0
var last_applied_snapshot: Dictionary = {}


func is_headless() -> bool:
	return force_headless or DisplayServer.get_name().to_lower() == "headless"


func get_resolution_preset(index: int = -1) -> Dictionary:
	var idx: int = resolution_index if index < 0 else index
	idx = clampi(idx, 0, RESOLUTION_PRESETS.size() - 1)
	return RESOLUTION_PRESETS[idx]


func get_resolution_size(index: int = -1) -> Vector2i:
	return get_resolution_preset(index)["size"]


func get_resolution_label(index: int = -1) -> String:
	return str(get_resolution_preset(index)["label"])


func get_window_mode_label(mode_value: int = -1) -> String:
	var idx: int = window_mode if mode_value < 0 else mode_value
	idx = clampi(idx, 0, WINDOW_MODE_LABELS.size() - 1)
	return WINDOW_MODE_LABELS[idx]


func is_exact_2x_integer_sharp() -> bool:
	var preset: Dictionary = get_resolution_preset()
	return integer_scale and int(preset.get("integer_factor", 0)) == 2


func set_resolution_index(index: int, window: Window = null, apply_now: bool = true) -> int:
	resolution_index = clampi(index, 0, RESOLUTION_PRESETS.size() - 1)
	if apply_now:
		apply(window)
	return resolution_index


func cycle_resolution(step: int = 1, window: Window = null, apply_now: bool = true) -> int:
	resolution_index = posmod(resolution_index + step, RESOLUTION_PRESETS.size())
	if apply_now:
		apply(window)
	return resolution_index


func set_window_mode(mode_value: int, window: Window = null, apply_now: bool = true) -> int:
	var clamped: int = clampi(mode_value, WindowMode.WINDOWED, WindowMode.EXCLUSIVE_FULLSCREEN)
	if clamped != WindowMode.WINDOWED:
		previous_fullscreen_mode = clamped
	window_mode = clamped
	if apply_now:
		apply(window)
	return window_mode


func cycle_window_mode(step: int = 1, window: Window = null, apply_now: bool = true) -> int:
	return set_window_mode(posmod(window_mode + step, WINDOW_MODE_LABELS.size()), window, apply_now)


func set_integer_scale(enabled: bool, window: Window = null, apply_now: bool = true) -> bool:
	integer_scale = enabled
	if apply_now:
		apply(window)
	return integer_scale


func set_vsync(enabled: bool, window: Window = null, apply_now: bool = true) -> bool:
	vsync = enabled
	if apply_now:
		apply(window)
	return vsync


func set_stage_motion(enabled: bool) -> bool:
	stage_motion = enabled
	return stage_motion


func toggle_fullscreen(window: Window = null, apply_now: bool = true) -> int:
	if window_mode == WindowMode.WINDOWED:
		var target: int = previous_fullscreen_mode
		if target == WindowMode.WINDOWED:
			target = WindowMode.BORDERLESS_FULLSCREEN
		window_mode = clampi(target, WindowMode.BORDERLESS_FULLSCREEN, WindowMode.EXCLUSIVE_FULLSCREEN)
	else:
		previous_fullscreen_mode = window_mode
		window_mode = WindowMode.WINDOWED
	if apply_now:
		apply(window)
	return window_mode


func is_alt_enter_event(event: InputEvent) -> bool:
	if not (event is InputEventKey):
		return false
	var key_event := event as InputEventKey
	if not key_event.pressed or key_event.echo:
		return false
	if not key_event.alt_pressed:
		return false
	return key_event.keycode == KEY_ENTER or key_event.keycode == KEY_KP_ENTER


func handle_shortcut_event(event: InputEvent, window: Window = null, allow_f11: bool = true) -> bool:
	if is_alt_enter_event(event):
		toggle_fullscreen(window, true)
		return true
	if allow_f11 and event is InputEventKey:
		var key_event := event as InputEventKey
		if key_event.pressed and not key_event.echo and key_event.keycode == KEY_F11:
			toggle_fullscreen(window, true)
			return true
	return false


func compute_effective_scale(target_size: Vector2i = Vector2i.ZERO) -> float:
	var size: Vector2i = get_resolution_size() if target_size.x <= 0 or target_size.y <= 0 else target_size
	if integer_scale:
		var factor_x: int = int(floor(float(size.x) / float(BASE_VIEWPORT.x)))
		var factor_y: int = int(floor(float(size.y) / float(BASE_VIEWPORT.y)))
		return float(maxi(1, mini(factor_x, factor_y)))
	return minf(float(size.x) / float(BASE_VIEWPORT.x), float(size.y) / float(BASE_VIEWPORT.y))


func apply(window: Window = null) -> Dictionary:
	var target_size: Vector2i = get_resolution_size()
	var effective_scale: float = compute_effective_scale(target_size)
	var snapshot: Dictionary = {
		"resolution_index": resolution_index,
		"resolution_id": str(get_resolution_preset()["id"]),
		"resolution": target_size,
		"window_mode": window_mode,
		"integer_scale": integer_scale,
		"effective_scale": effective_scale,
		"vsync": vsync,
		"stage_motion": stage_motion,
		"headless": is_headless(),
		"applied_os": false,
	}

	if is_headless():
		headless_skipped_calls += 1
		last_applied_snapshot = snapshot
		return snapshot

	var ds_mode: DisplayServer.WindowMode = DisplayServer.WINDOW_MODE_WINDOWED
	match window_mode:
		WindowMode.BORDERLESS_FULLSCREEN:
			ds_mode = DisplayServer.WINDOW_MODE_FULLSCREEN
		WindowMode.EXCLUSIVE_FULLSCREEN:
			ds_mode = DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN
		_:
			ds_mode = DisplayServer.WINDOW_MODE_WINDOWED

	if window_mode == WindowMode.WINDOWED:
		DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, false)
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
		DisplayServer.window_set_size(target_size)
		var screen_id: int = DisplayServer.window_get_current_screen()
		var usable: Rect2i = DisplayServer.screen_get_usable_rect(screen_id)
		if usable.size.x > 0 and usable.size.y > 0:
			var centered := usable.position + (usable.size - target_size) / 2
			centered.x = maxi(usable.position.x, centered.x)
			centered.y = maxi(usable.position.y, centered.y)
			DisplayServer.window_set_position(centered)
	else:
		DisplayServer.window_set_mode(ds_mode)

	DisplayServer.window_set_vsync_mode(
		DisplayServer.VSYNC_ENABLED if vsync else DisplayServer.VSYNC_DISABLED
	)

	if window != null:
		update_content_scale(window)
		window.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
		window.content_scale_aspect = (Window.CONTENT_SCALE_ASPECT_KEEP if integer_scale else Window.CONTENT_SCALE_ASPECT_EXPAND)
		window.content_scale_stretch = (
			Window.CONTENT_SCALE_STRETCH_INTEGER
			if integer_scale
			else Window.CONTENT_SCALE_STRETCH_FRACTIONAL
		)
		window.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_NEAREST

	snapshot["applied_os"] = true
	last_applied_snapshot = snapshot
	return snapshot


func update_content_scale(window: Window) -> void:
	var logical := BASE_VIEWPORT
	var pixels := window.size
	if not integer_scale and pixels.y > 0:
		# Canvas Items truncates expanded logical dimensions to integers. Match
		# the exact monitor ratio when a nearby integer size exists.
		var wider := pixels.x * BASE_VIEWPORT.y >= pixels.y * BASE_VIEWPORT.x
		for extra in range(9):
			var height := BASE_VIEWPORT.y + extra
			var width := BASE_VIEWPORT.x + extra
			if wider and (height * pixels.x) % pixels.y == 0:
				logical = Vector2i(height * pixels.x / pixels.y, height)
				break
			if not wider and pixels.x > 0 and (width * pixels.y) % pixels.x == 0:
				logical = Vector2i(width, width * pixels.y / pixels.x)
				break
	if window.content_scale_size != logical:
		window.content_scale_size = logical


func to_dict() -> Dictionary:
	return {
		"resolution_index": resolution_index,
		"window_mode": window_mode,
		"integer_scale": integer_scale,
		"integer_scale_opt_in": integer_scale,
		"vsync": vsync,
		"motion": stage_motion,
	}


func from_dict(data: Dictionary) -> void:
	if data.is_empty():
		return
	if data.has("resolution_index") and (data["resolution_index"] is int or data["resolution_index"] is float):
		resolution_index = clampi(int(data["resolution_index"]), 0, RESOLUTION_PRESETS.size() - 1)
	if data.has("window_mode") and (data["window_mode"] is int or data["window_mode"] is float):
		var loaded_mode: int = clampi(int(data["window_mode"]), WindowMode.WINDOWED, WindowMode.EXCLUSIVE_FULLSCREEN)
		window_mode = loaded_mode
		if loaded_mode != WindowMode.WINDOWED:
			previous_fullscreen_mode = loaded_mode
	if data.has("integer_scale") and data["integer_scale"] is bool:
		integer_scale = bool(data["integer_scale"])
	if data.has("vsync") and data["vsync"] is bool:
		vsync = bool(data["vsync"])
	if data.has("motion") and data["motion"] is bool:
		stage_motion = bool(data["motion"])


func reset_defaults() -> void:
	resolution_index = DEFAULT_RESOLUTION_INDEX
	window_mode = DEFAULT_WINDOW_MODE
	previous_fullscreen_mode = WindowMode.BORDERLESS_FULLSCREEN
	integer_scale = false
	vsync = true
	stage_motion = true
