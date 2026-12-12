extends RefCounted
## Stage 8 · 1P/2P 10 槽位双设备输入绑定子系统（键盘 + 手柄按键 + 手柄摇杆轴）
## 内建：0.35 摇杆死区、系统/训练保留热键拦截、同玩家键位互换、跨玩家同设备冲突告警、多步 Undo 撤销栈、一键默认、可读键帽短名。

const SLOTS: Array[String] = [
	"up", "down", "left", "right", "attack", "jump", "dash", "skill", "super", "assist"
]
const SLOT_LABELS: Array[String] = [
	"向上", "防御", "向左", "向右", "普攻", "跳跃", "瞬步", "远程", "必杀", "助攻"
]
const SLOT_COUNT := 10
const PLAYER_COUNT := 2
const DEFAULT_AXIS_DEADZONE := 0.35
const MIN_AXIS_DEADZONE := 0.10
const MAX_AXIS_DEADZONE := 0.90
const AXIS_EPSILON := 0.00001
const MAX_UNDO_DEPTH := 32

const DEFAULT_KEYBOARD_BINDINGS: Array = [
	[KEY_W, KEY_S, KEY_A, KEY_D, KEY_J, KEY_K, KEY_L, KEY_U, KEY_I, KEY_O],
	[KEY_UP, KEY_DOWN, KEY_LEFT, KEY_RIGHT, KEY_KP_1, KEY_KP_2, KEY_KP_3, KEY_KP_4, KEY_KP_5, KEY_KP_6],
]

const RESERVED_KEYS: Array[int] = [
	KEY_NONE,
	KEY_ESCAPE,
	KEY_F1, KEY_F2, KEY_F3, KEY_F4, KEY_F5, KEY_F6,
	KEY_F7, KEY_F8, KEY_F9, KEY_F10, KEY_F11, KEY_F12,
	KEY_PERIOD,
	KEY_PRINT,
	KEY_PAUSE,
	KEY_META,
	KEY_6,
	KEY_KP_7,
]

const RESERVED_JOY_BUTTONS: Array[int] = [
	JOY_BUTTON_GUIDE,
]

var keyboard_bindings: Array = []
var joypad_bindings: Array = []
var axis_deadzone: float = DEFAULT_AXIS_DEADZONE
var undo_stack: Array[Dictionary] = []

var rebinding_side: int = -1
var rebinding_slot: int = -1
var rebinding_device_filter: String = "any" # "any", "keyboard", "joypad"
var last_feedback: String = ""

var _axis_active_state: Array = [{}, {}]


func _init() -> void:
	keyboard_bindings = _make_default_keyboard_bindings()
	joypad_bindings = _make_default_joypad_bindings()


static func _make_default_keyboard_bindings() -> Array:
	return [
		DEFAULT_KEYBOARD_BINDINGS[0].duplicate(),
		DEFAULT_KEYBOARD_BINDINGS[1].duplicate(),
	]


static func _make_default_joypad_for_device(device_id: int) -> Array:
	return [
		{"type": "axis", "axis": JOY_AXIS_LEFT_Y, "direction": -1, "device": device_id},
		{"type": "axis", "axis": JOY_AXIS_LEFT_Y, "direction": 1, "device": device_id},
		{"type": "axis", "axis": JOY_AXIS_LEFT_X, "direction": -1, "device": device_id},
		{"type": "axis", "axis": JOY_AXIS_LEFT_X, "direction": 1, "device": device_id},
		{"type": "button", "button": JOY_BUTTON_X, "device": device_id},
		{"type": "button", "button": JOY_BUTTON_A, "device": device_id},
		{"type": "button", "button": JOY_BUTTON_B, "device": device_id},
		{"type": "button", "button": JOY_BUTTON_Y, "device": device_id},
		{"type": "button", "button": JOY_BUTTON_RIGHT_SHOULDER, "device": device_id},
		{"type": "button", "button": JOY_BUTTON_LEFT_SHOULDER, "device": device_id},
	]


static func _make_default_joypad_bindings() -> Array:
	return [
		_make_default_joypad_for_device(0),
		_make_default_joypad_for_device(1),
	]


static func normalize_joypad_entry(raw) -> Dictionary:
	if not (raw is Dictionary):
		return {"type": "none"}
	var kind: String = str(raw.get("type", "none"))
	var dev: int = clampi(int(raw.get("device", -1)), -1, 15)
	if kind == "button":
		var btn: int = int(raw.get("button", -1))
		if btn < 0 or btn >= JOY_BUTTON_MAX:
			return {"type": "none"}
		return {"type": "button", "button": btn, "device": dev}
	if kind == "axis":
		var axis_idx: int = int(raw.get("axis", -1))
		var direction: int = 1 if int(raw.get("direction", 1)) >= 0 else -1
		if axis_idx < 0 or axis_idx >= JOY_AXIS_MAX:
			return {"type": "none"}
		return {"type": "axis", "axis": axis_idx, "direction": direction, "device": dev}
	return {"type": "none"}


static func is_reserved_key(keycode: int) -> bool:
	return keycode <= 0 or RESERVED_KEYS.has(keycode)


static func is_reserved_joypad_entry(entry: Dictionary) -> bool:
	var norm: Dictionary = normalize_joypad_entry(entry)
	if norm.get("type", "none") == "button":
		return RESERVED_JOY_BUTTONS.has(int(norm.get("button", -1)))
	return false


static func _joypad_same_device(a: Dictionary, b: Dictionary) -> bool:
	var da: int = int(a.get("device", -1))
	var db: int = int(b.get("device", -1))
	return da < 0 or db < 0 or da == db


static func _joypad_same_control(a: Dictionary, b: Dictionary) -> bool:
	var ta: String = str(a.get("type", "none"))
	var tb: String = str(b.get("type", "none"))
	if ta == "none" or ta != tb:
		return false
	if ta == "button":
		return int(a.get("button", -1)) == int(b.get("button", -1))
	if ta == "axis":
		return (
			int(a.get("axis", -1)) == int(b.get("axis", -1))
			and int(a.get("direction", 0)) == int(b.get("direction", 0))
		)
	return false


static func joypad_entries_conflict(a: Dictionary, b: Dictionary) -> bool:
	return _joypad_same_device(a, b) and _joypad_same_control(a, b)


func set_axis_deadzone(value: float) -> float:
	if is_nan(value) or is_inf(value):
		return axis_deadzone
	axis_deadzone = clampf(value, MIN_AXIS_DEADZONE, MAX_AXIS_DEADZONE)
	return axis_deadzone


func _snapshot() -> Dictionary:
	return {
		"keyboard": keyboard_bindings.duplicate(true),
		"joypad": joypad_bindings.duplicate(true),
	}


func _push_undo() -> void:
	undo_stack.append(_snapshot())
	if undo_stack.size() > MAX_UNDO_DEPTH:
		undo_stack.pop_front()


func get_undo_depth() -> int:
	return undo_stack.size()


func clear_undo() -> void:
	undo_stack.clear()


func begin_rebind(side: int, slot: int, device_filter: String = "any") -> Dictionary:
	if side < 0 or side >= PLAYER_COUNT or slot < 0 or slot >= SLOT_COUNT:
		return {"ok": false, "status": "invalid_slot", "message": "无效的键位槽位"}
	rebinding_side = side
	rebinding_slot = slot
	rebinding_device_filter = device_filter if device_filter in ["any", "keyboard", "joypad"] else "any"
	last_feedback = "按下新键或手柄按键，Esc 取消"
	return {"ok": true, "status": "listening", "side": side, "slot": slot, "message": last_feedback}


func is_rebinding() -> bool:
	return rebinding_side >= 0 and rebinding_slot >= 0


func cancel_rebind() -> Dictionary:
	rebinding_side = -1
	rebinding_slot = -1
	last_feedback = "已取消改键"
	return {"ok": true, "status": "cancelled", "message": last_feedback}


func bind_key(side: int, slot: int, keycode: int) -> Dictionary:
	if side < 0 or side >= PLAYER_COUNT or slot < 0 or slot >= SLOT_COUNT:
		return {"ok": false, "status": "invalid_slot", "message": "无效的键位槽位"}
	if is_reserved_key(keycode):
		last_feedback = "该键（%s）为系统/训练保留热键，请另选按键" % format_key_short(keycode)
		return {"ok": false, "status": "reserved", "keycode": keycode, "message": last_feedback}

	var other_side: int = 1 - side
	var conflict_slot: int = keyboard_bindings[other_side].find(keycode)
	if conflict_slot >= 0:
		last_feedback = "与 %dP 键位冲突（%s），请另选按键" % [other_side + 1, SLOT_LABELS[conflict_slot]]
		return {
			"ok": false,
			"status": "conflict",
			"device": "keyboard",
			"conflict_side": other_side,
			"conflict_slot": conflict_slot,
			"message": last_feedback,
		}

	if int(keyboard_bindings[side][slot]) == keycode:
		last_feedback = "键位未变化"
		return {"ok": true, "status": "unchanged", "side": side, "slot": slot, "message": last_feedback}

	_push_undo()
	var prior_slot: int = keyboard_bindings[side].find(keycode)
	var old_code: int = int(keyboard_bindings[side][slot])
	if prior_slot >= 0:
		keyboard_bindings[side][prior_slot] = old_code
	keyboard_bindings[side][slot] = keycode

	if prior_slot >= 0:
		last_feedback = "已保存并交换同玩家键位（%s ↔ %s）" % [SLOT_LABELS[slot], SLOT_LABELS[prior_slot]]
		return {
			"ok": true,
			"status": "swapped",
			"device": "keyboard",
			"side": side,
			"slot": slot,
			"swapped_slot": prior_slot,
			"message": last_feedback,
		}

	last_feedback = "已绑定 %s 为 %s" % [SLOT_LABELS[slot], format_key_short(keycode)]
	return {
		"ok": true,
		"status": "bound",
		"device": "keyboard",
		"side": side,
		"slot": slot,
		"keycode": keycode,
		"message": last_feedback,
	}


func bind_joypad(side: int, slot: int, raw_entry: Dictionary) -> Dictionary:
	if side < 0 or side >= PLAYER_COUNT or slot < 0 or slot >= SLOT_COUNT:
		return {"ok": false, "status": "invalid_slot", "message": "无效的手柄槽位"}
	var entry: Dictionary = normalize_joypad_entry(raw_entry)
	if entry.get("type", "none") == "none":
		return {"ok": false, "status": "invalid_entry", "message": "无效的手柄输入"}
	if is_reserved_joypad_entry(entry):
		last_feedback = "该手柄按键为系统保留键，请另选按键"
		return {"ok": false, "status": "reserved", "entry": entry, "message": last_feedback}

	var other_side: int = 1 - side
	for other_slot in SLOT_COUNT:
		var other_entry: Dictionary = joypad_bindings[other_side][other_slot]
		if joypad_entries_conflict(entry, other_entry):
			last_feedback = "与 %dP 同设备手柄键位冲突（%s），请另选按键或更换手柄" % [
				other_side + 1,
				SLOT_LABELS[other_slot],
			]
			return {
				"ok": false,
				"status": "conflict",
				"device": "joypad",
				"conflict_side": other_side,
				"conflict_slot": other_slot,
				"message": last_feedback,
			}

	var current_entry: Dictionary = joypad_bindings[side][slot]
	if _joypad_same_control(current_entry, entry) and int(current_entry.get("device", -1)) == int(entry.get("device", -1)):
		last_feedback = "手柄键位未变化"
		return {"ok": true, "status": "unchanged", "side": side, "slot": slot, "message": last_feedback}

	_push_undo()
	var prior_slot: int = -1
	for idx in SLOT_COUNT:
		if idx == slot:
			continue
		if joypad_entries_conflict(entry, joypad_bindings[side][idx]):
			prior_slot = idx
			break

	if prior_slot >= 0:
		joypad_bindings[side][prior_slot] = current_entry.duplicate(true)
	joypad_bindings[side][slot] = entry.duplicate(true)

	if prior_slot >= 0:
		last_feedback = "已保存并交换同玩家手柄键位（%s ↔ %s）" % [SLOT_LABELS[slot], SLOT_LABELS[prior_slot]]
		return {
			"ok": true,
			"status": "swapped",
			"device": "joypad",
			"side": side,
			"slot": slot,
			"swapped_slot": prior_slot,
			"message": last_feedback,
		}

	last_feedback = "已绑定 %s 为 %s" % [SLOT_LABELS[slot], format_joypad_short(entry)]
	return {
		"ok": true,
		"status": "bound",
		"device": "joypad",
		"side": side,
		"slot": slot,
		"entry": entry,
		"message": last_feedback,
	}


func unbind_joypad(side: int, slot: int) -> Dictionary:
	if side < 0 or side >= PLAYER_COUNT or slot < 0 or slot >= SLOT_COUNT:
		return {"ok": false, "status": "invalid_slot", "message": "无效的手柄槽位"}
	if str(joypad_bindings[side][slot].get("type", "none")) == "none":
		return {"ok": true, "status": "unchanged", "message": "手柄槽位已为空"}
	_push_undo()
	joypad_bindings[side][slot] = {"type": "none"}
	last_feedback = "已清空 %dP %s 手柄绑定" % [side + 1, SLOT_LABELS[slot]]
	return {"ok": true, "status": "unbound", "side": side, "slot": slot, "message": last_feedback}


func capture_event(side: int, slot: int, event: InputEvent, device_filter: String = "any") -> Dictionary:
	if event is InputEventKey:
		var key_ev := event as InputEventKey
		if not key_ev.pressed or key_ev.echo:
			return {"ok": false, "status": "ignored", "reason": "not_pressed"}
		if key_ev.keycode == KEY_ESCAPE:
			return cancel_rebind()
		if device_filter == "joypad":
			return {"ok": false, "status": "ignored", "reason": "device_filtered"}
		return bind_key(side, slot, key_ev.keycode)

	if event is InputEventJoypadButton:
		var btn_ev := event as InputEventJoypadButton
		if not btn_ev.pressed:
			return {"ok": false, "status": "ignored", "reason": "not_pressed"}
		if device_filter == "keyboard":
			return {"ok": false, "status": "ignored", "reason": "device_filtered"}
		return bind_joypad(side, slot, {
			"type": "button",
			"button": btn_ev.button_index,
			"device": btn_ev.device,
		})

	if event is InputEventJoypadMotion:
		var axis_ev := event as InputEventJoypadMotion
		if device_filter == "keyboard":
			return {"ok": false, "status": "ignored", "reason": "device_filtered"}
		if absf(axis_ev.axis_value) + AXIS_EPSILON < axis_deadzone:
			return {"ok": false, "status": "ignored", "reason": "below_deadzone"}
		var direction: int = 1 if axis_ev.axis_value > 0.0 else -1
		return bind_joypad(side, slot, {
			"type": "axis",
			"axis": axis_ev.axis,
			"direction": direction,
			"device": axis_ev.device,
		})

	return {"ok": false, "status": "ignored", "reason": "unsupported_event"}


func handle_rebind_event(event: InputEvent) -> Dictionary:
	if not is_rebinding():
		return {"ok": false, "status": "idle", "message": "未处于改键状态"}
	var result: Dictionary = capture_event(rebinding_side, rebinding_slot, event, rebinding_device_filter)
	var status: String = str(result.get("status", ""))
	if status in ["bound", "swapped", "unchanged", "cancelled"]:
		rebinding_side = -1
		rebinding_slot = -1
	return result


func undo() -> Dictionary:
	if undo_stack.is_empty():
		last_feedback = "暂无键位改动"
		return {"ok": false, "status": "empty", "remaining": 0, "message": last_feedback}
	var prev: Dictionary = undo_stack.pop_back()
	keyboard_bindings = prev["keyboard"].duplicate(true)
	joypad_bindings = prev["joypad"].duplicate(true)
	last_feedback = "已撤销上一步键位修改"
	return {
		"ok": true,
		"status": "undone",
		"remaining": undo_stack.size(),
		"message": last_feedback,
	}


func restore_defaults(scope: String = "all") -> Dictionary:
	_push_undo()
	if scope in ["all", "keyboard"]:
		keyboard_bindings = _make_default_keyboard_bindings()
	if scope in ["all", "joypad"]:
		joypad_bindings = _make_default_joypad_bindings()
	last_feedback = "已恢复默认键位"
	return {"ok": true, "status": "restored", "scope": scope, "message": last_feedback}


func reset_axis_states() -> void:
	_axis_active_state = [{}, {}]


# Windows can send navigation keycodes for numeric keypad scan codes.
# Prefer a configured keypad binding only for its matching navigation alias.
const KEYPAD_NAVIGATION := {
	KEY_KP_1: KEY_END, KEY_KP_2: KEY_DOWN, KEY_KP_3: KEY_PAGEDOWN,
	KEY_KP_4: KEY_LEFT, KEY_KP_5: KEY_CLEAR, KEY_KP_6: KEY_RIGHT,
	KEY_KP_7: KEY_HOME, KEY_KP_8: KEY_UP, KEY_KP_9: KEY_PAGEUP,
	KEY_KP_0: KEY_INSERT, KEY_KP_PERIOD: KEY_DELETE,
}

func evaluate_event(event: InputEvent, held: Array, taps: Array) -> Dictionary:
	var matched: Array[Dictionary] = []
	if event is InputEventKey:
		var key_ev := event as InputEventKey
		if key_ev.echo:
			return {"matched": false, "events": matched}
		var code := key_ev.keycode
		var physical := key_ev.physical_keycode
		if code != physical and KEYPAD_NAVIGATION.has(physical) and code not in [KEY_1, KEY_2]:
			var alias: bool = code == KEYPAD_NAVIGATION[physical]
			if (alias or not keyboard_bindings.any(func(keys): return keys.has(code))) and keyboard_bindings.any(func(keys): return keys.has(physical)):
				code = physical
		# Main-row 1/2 alias P2's default keypad controls when they are unbound.
		if code in [KEY_1, KEY_2] and not keyboard_bindings.any(func(keys): return keys.has(code)):
			code = KEY_KP_1 if code == KEY_1 else KEY_KP_2
		for s in PLAYER_COUNT:
			for slot in SLOT_COUNT:
				if int(keyboard_bindings[s][slot]) == code:
					var action_name: String = SLOTS[slot]
					held[s][action_name] = key_ev.pressed
					if key_ev.pressed:
						taps[s][action_name] = true
						_propagate_direction_taps(held, taps, s, action_name)
					matched.append({"side": s, "slot": slot, "action": action_name, "pressed": key_ev.pressed, "device": "keyboard"})
		return {"matched": not matched.is_empty(), "events": matched}

	if event is InputEventJoypadButton:
		var btn_ev := event as InputEventJoypadButton
		for s in PLAYER_COUNT:
			for slot in SLOT_COUNT:
				var entry: Dictionary = joypad_bindings[s][slot]
				if str(entry.get("type", "none")) != "button":
					continue
				var dev: int = int(entry.get("device", -1))
				if dev >= 0 and dev != btn_ev.device:
					continue
				if int(entry.get("button", -1)) == btn_ev.button_index:
					var action_name: String = SLOTS[slot]
					held[s][action_name] = btn_ev.pressed
					if btn_ev.pressed:
						taps[s][action_name] = true
						_propagate_direction_taps(held, taps, s, action_name)
					matched.append({"side": s, "slot": slot, "action": action_name, "pressed": btn_ev.pressed, "device": "joypad_button"})
		return {"matched": not matched.is_empty(), "events": matched}

	if event is InputEventJoypadMotion:
		var axis_ev := event as InputEventJoypadMotion
		for s in PLAYER_COUNT:
			for slot in SLOT_COUNT:
				var entry: Dictionary = joypad_bindings[s][slot]
				if str(entry.get("type", "none")) != "axis":
					continue
				var dev: int = int(entry.get("device", -1))
				if dev >= 0 and dev != axis_ev.device:
					continue
				if int(entry.get("axis", -1)) != axis_ev.axis:
					continue
				var direction: int = int(entry.get("direction", 1))
				var action_name: String = SLOTS[slot]
				var is_active: bool = (axis_ev.axis_value * float(direction)) + AXIS_EPSILON >= axis_deadzone
				var prev_active: bool = bool(_axis_active_state[s].get(slot, false))
				_axis_active_state[s][slot] = is_active
				held[s][action_name] = is_active
				if is_active and not prev_active:
					taps[s][action_name] = true
					_propagate_direction_taps(held, taps, s, action_name)
				if is_active != prev_active or is_active:
					matched.append({
						"side": s,
						"slot": slot,
						"action": action_name,
						"pressed": is_active,
						"edge_pressed": is_active and not prev_active,
						"device": "joypad_axis",
					})
		return {"matched": not matched.is_empty(), "events": matched}

	return {"matched": false, "events": matched}


func _propagate_direction_taps(held: Array, taps: Array, side: int, action_name: String) -> void:
	if action_name in ["attack", "skill", "super"]:
		for direction in ["up", "down", "left", "right"]:
			if bool(held[side].get(direction, false)):
				taps[side][direction] = true


static func format_key_short(keycode: int) -> String:
	if keycode <= 0:
		return "—"
	match keycode:
		KEY_SPACE: return "Space"
		KEY_ENTER: return "Enter"
		KEY_KP_ENTER: return "Num↵"
		KEY_BACKSPACE: return "Bksp"
		KEY_TAB: return "Tab"
		KEY_ESCAPE: return "Esc"
		KEY_SHIFT: return "Shift"
		KEY_CTRL: return "Ctrl"
		KEY_ALT: return "Alt"
		KEY_UP: return "↑"
		KEY_DOWN: return "↓"
		KEY_LEFT: return "←"
		KEY_RIGHT: return "→"
		KEY_KP_0: return "Num0"
		KEY_KP_1: return "Num1"
		KEY_KP_2: return "Num2"
		KEY_KP_3: return "Num3"
		KEY_KP_4: return "Num4"
		KEY_KP_5: return "Num5"
		KEY_KP_6: return "Num6"
		KEY_KP_7: return "Num7"
		KEY_KP_8: return "Num8"
		KEY_KP_9: return "Num9"
		KEY_KP_ADD: return "Num+"
		KEY_KP_SUBTRACT: return "Num-"
		KEY_KP_MULTIPLY: return "Num*"
		KEY_KP_DIVIDE: return "Num/"
		KEY_KP_PERIOD: return "Num."
		KEY_COMMA: return ","
		KEY_PERIOD: return "."
		KEY_SLASH: return "/"
		KEY_SEMICOLON: return ";"
		KEY_APOSTROPHE: return "'"
		KEY_BRACKETLEFT: return "["
		KEY_BRACKETRIGHT: return "]"
		KEY_MINUS: return "-"
		KEY_EQUAL: return "="
		KEY_BACKSLASH: return "\\"
		KEY_QUOTELEFT: return "`"
		_:
			var text: String = OS.get_keycode_string(keycode)
			return text if not text.is_empty() else "Key%d" % keycode


static func format_joypad_short(entry: Dictionary) -> String:
	var norm: Dictionary = normalize_joypad_entry(entry)
	var kind: String = str(norm.get("type", "none"))
	if kind == "none":
		return "—"
	if kind == "button":
		var btn: int = int(norm.get("button", -1))
		match btn:
			JOY_BUTTON_A: return "Pad A"
			JOY_BUTTON_B: return "Pad B"
			JOY_BUTTON_X: return "Pad X"
			JOY_BUTTON_Y: return "Pad Y"
			JOY_BUTTON_LEFT_SHOULDER: return "Pad LB"
			JOY_BUTTON_RIGHT_SHOULDER: return "Pad RB"
			JOY_BUTTON_LEFT_STICK: return "Pad L3"
			JOY_BUTTON_RIGHT_STICK: return "Pad R3"
			JOY_BUTTON_BACK: return "Pad Back"
			JOY_BUTTON_START: return "Pad Start"
			JOY_BUTTON_GUIDE: return "Pad Guide"
			JOY_BUTTON_DPAD_UP: return "D-Pad ↑"
			JOY_BUTTON_DPAD_DOWN: return "D-Pad ↓"
			JOY_BUTTON_DPAD_LEFT: return "D-Pad ←"
			JOY_BUTTON_DPAD_RIGHT: return "D-Pad →"
			_: return "Pad B%d" % btn
	if kind == "axis":
		var axis_idx: int = int(norm.get("axis", -1))
		var direction: int = int(norm.get("direction", 1))
		match axis_idx:
			JOY_AXIS_LEFT_X:
				return "L-Stick →" if direction > 0 else "L-Stick ←"
			JOY_AXIS_LEFT_Y:
				return "L-Stick ↓" if direction > 0 else "L-Stick ↑"
			JOY_AXIS_RIGHT_X:
				return "R-Stick →" if direction > 0 else "R-Stick ←"
			JOY_AXIS_RIGHT_Y:
				return "R-Stick ↓" if direction > 0 else "R-Stick ↑"
			JOY_AXIS_TRIGGER_LEFT:
				return "Pad LT"
			JOY_AXIS_TRIGGER_RIGHT:
				return "Pad RT"
			_:
				return "Axis%d %s" % [axis_idx, "+" if direction > 0 else "-"]
	return "—"


static func format_binding_short(binding) -> String:
	if binding is int:
		return format_key_short(binding)
	if binding is Dictionary:
		return format_joypad_short(binding)
	return "—"


func format_slot_summary(side: int, slot: int) -> String:
	if side < 0 or side >= PLAYER_COUNT or slot < 0 or slot >= SLOT_COUNT:
		return "—"
	var key_cap: String = format_key_short(int(keyboard_bindings[side][slot]))
	var pad_cap: String = format_joypad_short(joypad_bindings[side][slot])
	if pad_cap == "—":
		return key_cap
	return "%s / %s" % [key_cap, pad_cap]


func to_dict() -> Dictionary:
	return {
		"keys": {
			"0": keyboard_bindings[0].duplicate(),
			"1": keyboard_bindings[1].duplicate(),
		},
		"joypad": {
			"0": joypad_bindings[0].duplicate(true),
			"1": joypad_bindings[1].duplicate(true),
			"deadzone": axis_deadzone,
		},
	}


func from_dict(data: Dictionary) -> void:
	if data.is_empty():
		return
	var keys_section = data.get("keys", {})
	if keys_section is Dictionary:
		for s in PLAYER_COUNT:
			var stored = keys_section.get(str(s), null)
			if stored is Array and stored.size() == SLOT_COUNT:
				var valid_arr: Array[int] = []
				var all_valid := true
				for item in stored:
					if item is int and item > 0 and not is_reserved_key(item):
						valid_arr.append(item)
					else:
						all_valid = false
						break
				if all_valid:
					keyboard_bindings[s] = valid_arr

	var pad_section = data.get("joypad", {})
	if pad_section is Dictionary:
		if pad_section.has("deadzone") and (pad_section["deadzone"] is float or pad_section["deadzone"] is int):
			set_axis_deadzone(float(pad_section["deadzone"]))
		for s in PLAYER_COUNT:
			var stored_pad = pad_section.get(str(s), null)
			if stored_pad is Array and stored_pad.size() == SLOT_COUNT:
				var cleaned: Array = []
				for item in stored_pad:
					var norm: Dictionary = normalize_joypad_entry(item)
					if is_reserved_joypad_entry(norm):
						norm = {"type": "none"}
					cleaned.append(norm)
				joypad_bindings[s] = cleaned
	reset_axis_states()
