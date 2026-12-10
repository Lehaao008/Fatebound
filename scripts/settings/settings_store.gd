extends RefCounted
## Stage 8 · 双文件配置持久化（user://settings.cfg & user://keys.cfg · Schema v8）
## 1) 正常文件做增量 section/key 合并，100% 保留未知自定义段（如 [legacy] proof="retained"）以兼容 qa-stage4.gd；
## 2) 损坏文件（cfg.load != OK）自动备份重命名为 .corrupt.bak 并重建干净配置写入，彻底根治坏档永久阻塞保存死锁；
## 3) 读写双向执行严格字段类型校验与范围裁剪。

const InputBindingsScript = preload("res://scripts/settings/input_bindings.gd")

const ROUND_HP_TIERS := [100, 200, 300, 500]
const SCHEMA_VERSION := 8
const SETTINGS_FILE := "settings.cfg"
const KEYS_FILE := "keys.cfg"
const CORRUPT_BACKUP_SUFFIX := ".corrupt.bak"

const FIELD_SPECS: Dictionary = {
	"meta": {
		"schema_version": {"type": "int", "min": 1, "max": 999, "default": SCHEMA_VERSION},
	},
	"round": {
		"hp": {"type": "int", "min": 100, "max": 500, "default": 100, "choices": ROUND_HP_TIERS},
		"time": {"type": "int", "min": 30, "max": 180, "default": 99},
		"boxes": {"type": "bool", "default": false},
		"step": {"type": "bool", "default": false},
		"wins": {"type": "int", "min": 1, "max": 5, "default": 2},
		"difficulty": {"type": "int", "min": 0, "max": 5, "default": 2},
	},
	"volume": {
		"master": {"type": "int", "min": 0, "max": 100, "default": 100},
		"bgm": {"type": "int", "min": 0, "max": 100, "default": 100},
		"sfx": {"type": "int", "min": 0, "max": 100, "default": 100},
		"voice": {"type": "int", "min": 0, "max": 100, "default": 100},
		"muted": {"type": "bool", "default": false},
	},
	"display": {
		"resolution_index": {"type": "int", "min": 0, "max": 3, "default": 2},
		"window_mode": {"type": "int", "min": 0, "max": 2, "default": 0},
		"integer_scale": {"type": "bool", "default": false},
		"integer_scale_opt_in": {"type": "bool", "default": false},
		"vsync": {"type": "bool", "default": true},
		"motion": {"type": "bool", "default": true},
	},
	"training": {
		"hp_regen": {"type": "int", "min": 0, "max": 2, "default": 0},
		"unkillable": {"type": "bool", "default": true},
		"qi_mode": {"type": "int", "min": 0, "max": 2, "default": 0},
		"qi_start": {"type": "int", "min": 0, "max": 300, "default": 300},
		"dummy_behavior": {"type": "int", "min": 0, "max": 5, "default": 0},
		"dummy_ai_difficulty": {"type": "int", "min": 0, "max": 5, "default": 2},
		"show_hitboxes": {"type": "bool", "default": false},
		"show_frame_advantage": {"type": "bool", "default": true},
		"distance_tier": {"type": "int", "min": 0, "max": 3, "default": 1},
		"camera_preset": {"type": "int", "min": 0, "max": 3, "default": 0},
		"step_mode": {"type": "bool", "default": false},
		"panel_open": {"type": "bool", "default": true},
		"air_jumps": {"type": "int", "min": 1, "max": 6, "default": 4},
		"player_side": {"type": "int", "min": 0, "max": 1, "default": 0},
	},
	"joypad": {
		"deadzone": {"type": "float", "min": 0.10, "max": 0.90, "default": 0.35},
	},
}

var base_dir: String = "user://"
var pending_writes: Dictionary = {}
var last_feedback: String = ""
var last_recovered_files: Array[String] = []
var corrupt_backups: Dictionary = {}


func _init(p_base_dir: String = "user://") -> void:
	set_base_dir(p_base_dir)


func set_base_dir(p_base_dir: String) -> void:
	if p_base_dir.is_empty():
		base_dir = "user://"
		return
	if p_base_dir.ends_with("/") or p_base_dir.ends_with("\\"):
		base_dir = p_base_dir
	else:
		base_dir = p_base_dir + "/"


func resolve_path(file_name: String) -> String:
	if file_name.begins_with("user://") or file_name.begins_with("res://") or file_name.is_absolute_path():
		return file_name
	return base_dir + file_name


func settings_path() -> String:
	return resolve_path(SETTINGS_FILE)


func keys_path() -> String:
	return resolve_path(KEYS_FILE)


func _ensure_parent_dir(path: String) -> int:
	var abs_path: String = ProjectSettings.globalize_path(path)
	var parent: String = abs_path.get_base_dir()
	if parent.is_empty():
		return OK
	return DirAccess.make_dir_recursive_absolute(parent)


static func default_settings_sections() -> Dictionary:
	return {
		"meta": {"schema_version": SCHEMA_VERSION},
		"round": _section_defaults("round"),
		"volume": _section_defaults("volume"),
		"display": _section_defaults("display"),
		"training": _section_defaults("training"),
	}


static func default_keys_sections() -> Dictionary:
	var defaults_input := InputBindingsScript.new()
	var input_dict: Dictionary = defaults_input.to_dict()
	return {
		"meta": {"schema_version": SCHEMA_VERSION},
		"keys": input_dict["keys"],
		"joypad": input_dict["joypad"],
		"display": {"motion": true},
	}


static func _section_defaults(section: String) -> Dictionary:
	var out: Dictionary = {}
	var spec_map: Dictionary = FIELD_SPECS.get(section, {})
	for key in spec_map:
		out[key] = spec_map[key]["default"]
	return out


static func sanitize_field(section: String, key: String, value):
	if section == "keys" and (key == "0" or key == "1"):
		var side: int = int(key)
		return _sanitize_key_array(value, side)
	if section == "joypad" and (key == "0" or key == "1"):
		var side: int = int(key)
		return _sanitize_joypad_array(value, side)

	var section_spec: Dictionary = FIELD_SPECS.get(section, {})
	if not section_spec.has(key):
		return value
	var spec: Dictionary = section_spec[key]
	var kind: String = str(spec.get("type", ""))
	var fallback = spec.get("default")

	match kind:
		"int":
			if value is bool:
				return int(fallback)
			if not (value is int or value is float) or not is_finite(float(value)):
				return int(fallback)
			var bounded := clampf(float(value), float(spec["min"]), float(spec["max"]))
			var choices: Array = spec.get("choices", [])
			if choices.is_empty():
				return roundi(bounded)
			var closest: int = choices[0]
			for choice: int in choices:
				if absf(bounded - choice) < absf(bounded - closest):
					closest = choice
			return closest
		"float":
			if value is bool:
				return float(fallback)
			if value is float or value is int:
				var fval: float = float(value)
				if is_nan(fval) or is_inf(fval):
					return float(fallback)
				return clampf(fval, float(spec["min"]), float(spec["max"]))
			return float(fallback)
		"bool":
			if value is bool:
				return value
			return bool(fallback)
		_:
			return value


static func _sanitize_key_array(raw, side: int) -> Array:
	var fallback: Array = InputBindingsScript.DEFAULT_KEYBOARD_BINDINGS[clampi(side, 0, 1)].duplicate()
	if not (raw is Array) or raw.size() != InputBindingsScript.SLOT_COUNT:
		return fallback
	var out: Array = []
	for idx in InputBindingsScript.SLOT_COUNT:
		var item = raw[idx]
		if item is int and item > 0 and not InputBindingsScript.is_reserved_key(item):
			out.append(item)
		else:
			return fallback
	return out


static func _sanitize_joypad_array(raw, side: int) -> Array:
	var fallback: Array = InputBindingsScript._make_default_joypad_for_device(clampi(side, 0, 1))
	if not (raw is Array) or raw.size() != InputBindingsScript.SLOT_COUNT:
		return fallback
	var out: Array = []
	for idx in InputBindingsScript.SLOT_COUNT:
		var norm: Dictionary = InputBindingsScript.normalize_joypad_entry(raw[idx])
		if InputBindingsScript.is_reserved_joypad_entry(norm):
			norm = {"type": "none"}
		out.append(norm)
	return out


static func sanitize_changes(changes: Dictionary) -> Dictionary:
	var clean: Dictionary = {}
	for section in changes:
		var sec_name: String = str(section)
		var sec_val = changes[section]
		if not (sec_val is Dictionary):
			continue
		var clean_sec: Dictionary = {}
		for key in sec_val:
			var k_name: String = str(key)
			clean_sec[k_name] = sanitize_field(sec_name, k_name, sec_val[key])
		clean[sec_name] = clean_sec
	return clean


func _backup_corrupt_file(path: String) -> Dictionary:
	var abs_src: String = ProjectSettings.globalize_path(path)
	var backup_path: String = path + CORRUPT_BACKUP_SUFFIX
	var abs_bak: String = ProjectSettings.globalize_path(backup_path)
	if FileAccess.file_exists(backup_path):
		DirAccess.remove_absolute(abs_bak)
	var rename_err: int = DirAccess.rename_absolute(abs_src, abs_bak)
	if rename_err != OK and FileAccess.file_exists(path):
		# 回退：若跨设备或句柄占用导致 rename 失败，尝试字节复制后删除原坏档
		var bytes: PackedByteArray = FileAccess.get_file_as_bytes(path)
		var out := FileAccess.open(backup_path, FileAccess.WRITE)
		if out != null:
			out.store_buffer(bytes)
			out.close()
			DirAccess.remove_absolute(abs_src)
			rename_err = OK
	if rename_err == OK:
		corrupt_backups[path] = backup_path
	return {"ok": rename_err == OK, "error": rename_err, "backup_path": backup_path}


func _write_config_atomic(cfg: ConfigFile, path: String) -> int:
	var dir_err: int = _ensure_parent_dir(path)
	if dir_err != OK:
		return dir_err
	var tmp_path: String = path + ".tmp"
	var save_err: int = cfg.save(tmp_path)
	if save_err != OK:
		return save_err
	var abs_tmp: String = ProjectSettings.globalize_path(tmp_path)
	var abs_dst: String = ProjectSettings.globalize_path(path)
	var rename_err: int = DirAccess.rename_absolute(abs_tmp, abs_dst)
	if rename_err != OK:
		# Windows 下部分文件系统要求目标不存在再重命名
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(abs_dst)
			rename_err = DirAccess.rename_absolute(abs_tmp, abs_dst)
	if rename_err != OK:
		# 兜底直接写入目标并清理 .tmp
		var direct_err: int = cfg.save(path)
		if FileAccess.file_exists(tmp_path):
			DirAccess.remove_absolute(abs_tmp)
		return direct_err
	return OK


func _populate_defaults(cfg: ConfigFile, defaults: Dictionary) -> void:
	cfg.set_value("meta", "schema_version", SCHEMA_VERSION)
	for section in defaults:
		var sec_map = defaults[section]
		if not (sec_map is Dictionary):
			continue
		for key in sec_map:
			cfg.set_value(str(section), str(key), sanitize_field(str(section), str(key), sec_map[key]))


func load_config_safe(path: String, defaults: Dictionary) -> Dictionary:
	var cfg := ConfigFile.new()
	var err: int = cfg.load(path)
	if err == OK:
		return {
			"ok": true,
			"error": OK,
			"recovered": false,
			"backup_path": "",
			"config": cfg,
		}
	if err == ERR_FILE_NOT_FOUND:
		var fresh := ConfigFile.new()
		_populate_defaults(fresh, defaults)
		return {
			"ok": true,
			"error": ERR_FILE_NOT_FOUND,
			"recovered": false,
			"backup_path": "",
			"config": fresh,
		}

	# 坏档自愈：备份原文件为 .corrupt.bak，并立即重建干净配置写入磁盘
	var backup_info: Dictionary = _backup_corrupt_file(path)
	var rebuilt := ConfigFile.new()
	_populate_defaults(rebuilt, defaults)
	var write_err: int = _write_config_atomic(rebuilt, path)
	if not last_recovered_files.has(path):
		last_recovered_files.append(path)
	last_feedback = "检测到损坏配置，已备份为 %s 并重建干净配置" % str(backup_info["backup_path"])
	return {
		"ok": write_err == OK,
		"error": write_err,
		"recovered": true,
		"backup_path": str(backup_info["backup_path"]),
		"config": rebuilt,
	}


func _defaults_for_file(file_name: String) -> Dictionary:
	if file_name.ends_with(KEYS_FILE):
		return default_keys_sections()
	return default_settings_sections()


func save_user_config(file_name: String, changes: Dictionary) -> int:
	var sanitized: Dictionary = sanitize_changes(changes)
	pending_writes[file_name] = sanitized.duplicate(true)
	var path: String = resolve_path(file_name)
	var defaults: Dictionary = _defaults_for_file(file_name)

	var cfg := ConfigFile.new()
	var load_err: int = cfg.load(path)
	var recovered := false
	if load_err == ERR_FILE_NOT_FOUND:
		cfg = ConfigFile.new()
		cfg.set_value("meta", "schema_version", SCHEMA_VERSION)
	elif load_err != OK:
		# 根治坏档阻塞保存死锁：先备份 .corrupt.bak，再以干净默认 + 本次变更重建写入
		var backup_info: Dictionary = _backup_corrupt_file(path)
		cfg = ConfigFile.new()
		_populate_defaults(cfg, defaults)
		recovered = true
		if not last_recovered_files.has(path):
			last_recovered_files.append(path)
		corrupt_backups[path] = str(backup_info["backup_path"])
	else:
		# 正常文件增量合并：保留所有未知 section/key（如 [legacy] proof="retained"）
		cfg.set_value("meta", "schema_version", SCHEMA_VERSION)

	for section in sanitized:
		for key in sanitized[section]:
			cfg.set_value(section, key, sanitized[section][key])

	var write_err: int = _write_config_atomic(cfg, path)
	if write_err == OK:
		pending_writes.erase(file_name)
		last_feedback = "坏档已备份并重建保存" if recovered else "已保存"
	else:
		last_feedback = "保存失败（%s），可重试" % error_string(write_err)
	return write_err


func save_settings(changes: Dictionary) -> int:
	return save_user_config(SETTINGS_FILE, changes)


func save_keys(changes: Dictionary) -> int:
	return save_user_config(KEYS_FILE, changes)


func retry_pending() -> int:
	var final_err: int = OK
	for file_name in pending_writes.keys():
		var err: int = save_user_config(file_name, pending_writes[file_name])
		if err != OK:
			final_err = err
	return final_err


func _read_section_sanitized(cfg: ConfigFile, section: String, defaults: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	for key in defaults:
		var k_name: String = str(key)
		var raw = cfg.get_value(section, k_name, defaults[key])
		out[k_name] = sanitize_field(section, k_name, raw)
	return out


func load_all() -> Dictionary:
	last_recovered_files.clear()
	var s_defaults: Dictionary = default_settings_sections()
	var k_defaults: Dictionary = default_keys_sections()
	var s_res: Dictionary = load_config_safe(settings_path(), s_defaults)
	var k_res: Dictionary = load_config_safe(keys_path(), k_defaults)
	var s_cfg: ConfigFile = s_res["config"]
	var k_cfg: ConfigFile = k_res["config"]

	var display_data: Dictionary = _read_section_sanitized(s_cfg, "display", s_defaults["display"])
	# The old true value was written by default, without recording an opt-in.
	if not display_data.integer_scale_opt_in:
		display_data["integer_scale"] = false
	var settings_has_motion: bool = int(s_res["error"]) == OK and s_cfg.has_section_key("display", "motion")
	if not settings_has_motion and int(k_res["error"]) == OK and k_cfg.has_section_key("display", "motion"):
		display_data["motion"] = sanitize_field("display", "motion", k_cfg.get_value("display", "motion", true))

	var keys_data: Dictionary = _read_section_sanitized(k_cfg, "keys", k_defaults["keys"])
	var joypad_data: Dictionary = _read_section_sanitized(k_cfg, "joypad", k_defaults["joypad"])

	return {
		"meta": {
			"schema_version": SCHEMA_VERSION,
			"settings_schema": sanitize_field("meta", "schema_version", s_cfg.get_value("meta", "schema_version", SCHEMA_VERSION)),
			"keys_schema": sanitize_field("meta", "schema_version", k_cfg.get_value("meta", "schema_version", SCHEMA_VERSION)),
		},
		"round": _read_section_sanitized(s_cfg, "round", s_defaults["round"]),
		"volume": _read_section_sanitized(s_cfg, "volume", s_defaults["volume"]),
		"display": display_data,
		"training": _read_section_sanitized(s_cfg, "training", s_defaults["training"]),
		"keys": keys_data,
		"joypad": joypad_data,
		"recovered": last_recovered_files.duplicate(),
		"backups": corrupt_backups.duplicate(true),
	}


func load_into_subsystems(
	display_ctrl = null,
	audio_ctrl = null,
	input_ctrl = null,
	training_ctrl = null
) -> Dictionary:
	var loaded: Dictionary = load_all()
	if display_ctrl != null and display_ctrl.has_method("from_dict"):
		display_ctrl.from_dict(loaded["display"])
	if audio_ctrl != null and audio_ctrl.has_method("from_dict"):
		audio_ctrl.from_dict(loaded["volume"])
	if input_ctrl != null and input_ctrl.has_method("from_dict"):
		input_ctrl.from_dict({"keys": loaded["keys"], "joypad": loaded["joypad"]})
	if training_ctrl != null and training_ctrl.has_method("from_dict"):
		training_ctrl.from_dict(loaded["training"])
	return loaded


func save_from_subsystems(
	display_ctrl = null,
	audio_ctrl = null,
	input_ctrl = null,
	training_ctrl = null,
	round_values: Dictionary = {}
) -> Dictionary:
	var settings_changes: Dictionary = {}
	var keys_changes: Dictionary = {}

	if not round_values.is_empty():
		settings_changes["round"] = round_values
	if audio_ctrl != null and audio_ctrl.has_method("to_dict"):
		settings_changes["volume"] = audio_ctrl.to_dict()
	if display_ctrl != null and display_ctrl.has_method("to_dict"):
		var disp: Dictionary = display_ctrl.to_dict()
		settings_changes["display"] = disp
		keys_changes["display"] = {"motion": bool(disp.get("motion", true))}
	if training_ctrl != null and training_ctrl.has_method("to_dict"):
		settings_changes["training"] = training_ctrl.to_dict()
	if input_ctrl != null and input_ctrl.has_method("to_dict"):
		var inp: Dictionary = input_ctrl.to_dict()
		if inp.has("keys"):
			keys_changes["keys"] = inp["keys"]
		if inp.has("joypad"):
			keys_changes["joypad"] = inp["joypad"]

	var settings_err: int = OK
	var keys_err: int = OK
	if not settings_changes.is_empty():
		settings_err = save_settings(settings_changes)
	if not keys_changes.is_empty():
		keys_err = save_keys(keys_changes)
	return {
		"ok": settings_err == OK and keys_err == OK,
		"settings_error": settings_err,
		"keys_error": keys_err,
	}
