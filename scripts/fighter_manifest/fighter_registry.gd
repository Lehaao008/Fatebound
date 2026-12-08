class_name FighterRegistry
extends RefCounted

const MANIFEST_SCRIPT = preload("res://scripts/fighter_manifest/fighter_manifest.gd")
const PHASE_BASE_SCRIPT = preload("res://scripts/fighter_manifest/handlers/phase_handler_base.gd")
const PHASE_REWIND_SCRIPT = preload("res://scripts/fighter_manifest/handlers/phase_rewind.gd")
const PHASE_DRAGON_SCRIPT = preload("res://scripts/fighter_manifest/handlers/phase_dragon.gd")
const PHASE_GENERIC_SCRIPT = preload("res://scripts/fighter_manifest/handlers/phase_generic.gd")
const COUNTER_BASE_SCRIPT = preload("res://scripts/fighter_manifest/handlers/counter_handler_base.gd")
const COUNTER_GENERIC_SCRIPT = preload("res://scripts/fighter_manifest/handlers/counter_generic.gd")
const COUNTER_RIVER_SCRIPT = preload("res://scripts/fighter_manifest/handlers/counter_river.gd")
const COUNTER_DRAGON_SCRIPT = preload("res://scripts/fighter_manifest/handlers/counter_dragon.gd")
const AI_TACTIC_BASE_SCRIPT = preload("res://scripts/fighter_manifest/handlers/ai_tactic_base.gd")

const DEFAULT_FIGHTERS_DIR := "res://data/fighters"

static var _shared = null

var _manifests: Dictionary = {}
var _form_to_manifest: Dictionary = {}
var _phase_handlers: Dictionary = {}
var _counter_handlers: Dictionary = {}
var _ai_handlers: Dictionary = {}
var _discovered: bool = false


func _init() -> void:
	_register_builtin_handlers()


static func shared():
	if _shared == null:
		_shared = new()
		_shared.discover_directory(DEFAULT_FIGHTERS_DIR)
	return _shared


static func reset_shared() -> void:
	_shared = null


func _register_builtin_handlers() -> void:
	_phase_handlers["phase_base"] = PHASE_BASE_SCRIPT.new()
	_phase_handlers["phase_rewind"] = PHASE_REWIND_SCRIPT.new()
	_phase_handlers["phase_dragon"] = PHASE_DRAGON_SCRIPT.new()
	_phase_handlers["phase_generic"] = PHASE_GENERIC_SCRIPT.new()
	# Alias tracker names for seamless legacy fallback.
	_phase_handlers["rewind"] = _phase_handlers["phase_rewind"]
	_phase_handlers["dragon_phase"] = _phase_handlers["phase_dragon"]
	_phase_handlers["generic_chain"] = _phase_handlers["phase_generic"]

	_counter_handlers["counter_base"] = COUNTER_BASE_SCRIPT.new()
	_counter_handlers["counter_generic"] = COUNTER_GENERIC_SCRIPT.new()
	_counter_handlers["counter_river"] = COUNTER_RIVER_SCRIPT.new()
	_counter_handlers["counter_dragon"] = COUNTER_DRAGON_SCRIPT.new()
	_counter_handlers["river"] = _counter_handlers["counter_river"]
	_counter_handlers["dragon"] = _counter_handlers["counter_dragon"]
	_counter_handlers["profile"] = _counter_handlers["counter_generic"]

	_ai_handlers["ai_tactic_base"] = AI_TACTIC_BASE_SCRIPT.new()


func discover_directory(dir_path: String = DEFAULT_FIGHTERS_DIR, include_hidden: bool = false) -> int:
	_discovered = true
	if not DirAccess.dir_exists_absolute(dir_path):
		return 0
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return 0
	var entries: Array[String] = []
	dir.list_dir_begin()
	var name := dir.get_next()
	while name != "":
		if dir.current_is_dir() and not name.begins_with("."):
			if include_hidden or not name.begins_with("_"):
				entries.append(name)
		name = dir.get_next()
	dir.list_dir_end()
	entries.sort()
	var loaded := 0
	for folder in entries:
		var manifest_path := dir_path.path_join(folder).path_join("manifest.json")
		if FileAccess.file_exists(manifest_path):
			var manifest = load_manifest_from_path(manifest_path)
			if manifest != null and manifest.is_valid():
				loaded += 1
	return loaded


func load_manifest_from_path(path: String):
	var manifest = MANIFEST_SCRIPT.load_from_path(path)
	if manifest.is_valid():
		register_manifest(manifest)
	return manifest


func register_manifest(manifest) -> bool:
	if manifest == null or not manifest.is_valid():
		return false
	_manifests[manifest.id] = manifest
	_form_to_manifest[manifest.id] = manifest
	for form_dict in manifest.forms:
		var fid := str(form_dict.get("id", ""))
		if fid != "":
			_form_to_manifest[fid] = manifest
	return true


func list_fighter_ids(include_hidden: bool = false) -> Array[String]:
	if not _discovered:
		discover_directory(DEFAULT_FIGHTERS_DIR)
	var out: Array[String] = []
	for key in _manifests.keys():
		var s := str(key)
		if include_hidden or not s.begins_with("_"):
			out.append(s)
	out.sort()
	return out


func get_manifest(base_id: String):
	if base_id == "":
		return null
	if _manifests.has(base_id):
		return _manifests[base_id]
	if _form_to_manifest.has(base_id):
		return _form_to_manifest[base_id]
	if not _discovered:
		discover_directory(DEFAULT_FIGHTERS_DIR)
		if _manifests.has(base_id):
			return _manifests[base_id]
		if _form_to_manifest.has(base_id):
			return _form_to_manifest[base_id]
	# Lazy on-demand load for explicit/test fighters (e.g. data/fighters/_archetype_test/manifest.json).
	var candidate := DEFAULT_FIGHTERS_DIR.path_join(base_id).path_join("manifest.json")
	if FileAccess.file_exists(candidate):
		var loaded = load_manifest_from_path(candidate)
		if loaded != null and loaded.is_valid():
			return loaded
	return null


func get_manifest_for_profile(profile_id: String):
	if profile_id == "":
		return null
	if _form_to_manifest.has(profile_id):
		return _form_to_manifest[profile_id]
	return get_manifest(profile_id)


func get_form(profile_id: String) -> Dictionary:
	var m = get_manifest_for_profile(profile_id)
	return m.get_form(profile_id) if m != null else {}


func resolve_base_id(profile_id: String) -> String:
	var m = get_manifest_for_profile(profile_id)
	if m != null:
		return str(m.id)
	return profile_id


func resolve_locomotion_family(profile_id: String) -> String:
	var m = get_manifest_for_profile(profile_id)
	if m != null:
		return str(m.get_art_config(profile_id).get("locomotion_family", m.id))
	return profile_id


func resolve_peak_cell(profile_id: String, segment: int, chain_length: int = 6) -> int:
	var m = get_manifest_for_profile(profile_id)
	if m != null:
		return m.get_peak_cell(profile_id, segment, chain_length)
	return 9


func register_phase_handler(handler_id: String, handler: RefCounted) -> void:
	if handler_id != "" and handler != null:
		_phase_handlers[handler_id] = handler


func register_counter_handler(handler_id: String, handler: RefCounted) -> void:
	if handler_id != "" and handler != null:
		_counter_handlers[handler_id] = handler


func register_ai_handler(handler_id: String, handler: RefCounted) -> void:
	if handler_id != "" and handler != null:
		_ai_handlers[handler_id] = handler


func get_phase_handler(handler_id: String) -> RefCounted:
	if _phase_handlers.has(handler_id):
		return _phase_handlers[handler_id]
	return _phase_handlers["phase_generic"]


func get_counter_handler(handler_id: String) -> RefCounted:
	if _counter_handlers.has(handler_id):
		return _counter_handlers[handler_id]
	return _counter_handlers["counter_generic"]


func get_ai_handler(handler_id: String) -> RefCounted:
	if _ai_handlers.has(handler_id):
		return _ai_handlers[handler_id]
	return _ai_handlers["ai_tactic_base"]
