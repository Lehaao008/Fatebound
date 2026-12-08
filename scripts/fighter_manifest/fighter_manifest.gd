class_name FighterManifest
extends RefCounted

const SCHEMA_ID := "fatebound.fighter/1"
const DEFAULT_NORMAL_CHAIN := ["砍1", "砍2", "砍3", "砍4", "砍5", "砍6"]
const DEFAULT_FORM_REACH_SCALES := {"fy2": 1.12, "lg2": 1.25, "lg3": 1.48}
const DEFAULT_FORM_HEIGHT_SCALES := {"lg2": 1.12, "lg3": 1.28}

var schema: String = ""
var id: String = ""
var name: String = ""
var source_path: String = ""
var raw: Dictionary = {}
var forms: Array = []
var form_by_id: Dictionary = {}
var form_index_by_id: Dictionary = {}
var handlers: Dictionary = {}
var gauges: Array = []
var normal_chain: Array = []
var art: Dictionary = {}
var vfx: Dictionary = {}
var ai: Dictionary = {}
var combat: Dictionary = {}
var moves: Dictionary = {}
var routes: Array = []
var errors: Array[String] = []


static func load_from_path(path: String):
	var manifest = new()
	manifest.source_path = path
	if not FileAccess.file_exists(path):
		manifest.errors.append("Manifest file not found: " + path)
		return manifest
	var text := FileAccess.get_file_as_string(path)
	var parsed = JSON.parse_string(text)
	if not (parsed is Dictionary):
		manifest.errors.append("Manifest JSON must be an object: " + path)
		return manifest
	return from_dict(parsed as Dictionary, path)


static func from_dict(data: Dictionary, path: String = ""):
	var m = new()
	m.source_path = path
	m.raw = data.duplicate(true)
	m.schema = str(data.get("schema", ""))
	m.id = str(data.get("id", ""))
	m.name = str(data.get("name", m.id))
	if m.schema != SCHEMA_ID:
		m.errors.append("Unsupported manifest schema '%s' (expected '%s')" % [m.schema, SCHEMA_ID])
	if m.id.is_empty():
		m.errors.append("Manifest missing required 'id'")

	var raw_handlers = data.get("handlers", {})
	m.handlers = raw_handlers.duplicate(true) if raw_handlers is Dictionary else {}
	if not m.handlers.has("phase"):
		m.handlers["phase"] = "phase_generic"
	if not m.handlers.has("counter"):
		m.handlers["counter"] = "counter_generic"
	if not m.handlers.has("ai"):
		m.handlers["ai"] = "ai_tactic_base"

	var raw_chain = data.get("normal_chain", DEFAULT_NORMAL_CHAIN)
	m.normal_chain = _normalize_string_array(raw_chain, DEFAULT_NORMAL_CHAIN)

	var raw_gauges = data.get("gauges", [])
	m.gauges = raw_gauges.duplicate(true) if raw_gauges is Array else []

	m.art = data.get("art", {}).duplicate(true) if data.get("art") is Dictionary else {}
	if not m.art.has("locomotion_family"):
		m.art["locomotion_family"] = m.id
	if not m.art.has("peak_cell"):
		m.art["peak_cell"] = 9

	m.vfx = data.get("vfx", {}).duplicate(true) if data.get("vfx") is Dictionary else {}
	m.ai = data.get("ai", {}).duplicate(true) if data.get("ai") is Dictionary else {}
	m.combat = data.get("combat", {}).duplicate(true) if data.get("combat") is Dictionary else {}
	m.moves = data.get("moves", {}).duplicate(true) if data.get("moves") is Dictionary else {}
	m.routes = data.get("routes", []).duplicate(true) if data.get("routes") is Array else []

	var raw_forms = data.get("forms", [])
	if raw_forms is Array and not raw_forms.is_empty():
		for idx in raw_forms.size():
			var entry = raw_forms[idx]
			if not (entry is Dictionary):
				continue
			var form_dict: Dictionary = (entry as Dictionary).duplicate(true)
			var fid := str(form_dict.get("id", m.id if idx == 0 else "%s_%d" % [m.id, idx + 1]))
			form_dict["id"] = fid
			form_dict["form_index"] = idx
			if not form_dict.has("title"):
				form_dict["title"] = m.name
			if not form_dict.has("pack_index"):
				form_dict["pack_index"] = 0
			m.forms.append(form_dict)
			m.form_by_id[fid] = form_dict
			m.form_index_by_id[fid] = idx
	else:
		# Zero-form manifest: synthesize a single base form so engine lookups are uniform.
		var single := {
			"id": m.id,
			"title": m.name,
			"pack_index": 0,
			"form_index": 0,
			"normal_chain": m.normal_chain.duplicate(),
			"transform": data.get("transform", {}).duplicate(true) if data.get("transform") is Dictionary else {},
			"counter": data.get("counter", {}).duplicate(true) if data.get("counter") is Dictionary else {},
		}
		m.forms.append(single)
		m.form_by_id[m.id] = single
		m.form_index_by_id[m.id] = 0
	return m


func is_valid() -> bool:
	return errors.is_empty() and not id.is_empty() and schema == SCHEMA_ID


func form_count() -> int:
	return forms.size()


func get_form_at(index: int) -> Dictionary:
	if forms.is_empty():
		return {}
	return forms[clampi(index, 0, forms.size() - 1)]


func get_form(form_id: String) -> Dictionary:
	if form_by_id.has(form_id):
		return form_by_id[form_id]
	return get_form_at(0)


func get_form_index(form_id: String) -> int:
	return int(form_index_by_id.get(form_id, 0))


func get_form_ids() -> Array:
	var out: Array = []
	for form_dict in forms:
		out.append(str(form_dict.get("id", id)))
	return out


func get_normal_chain(form_id: String = "") -> Array:
	var f: Dictionary = get_form(form_id) if form_id != "" else get_form_at(0)
	var raw_chain = f.get("normal_chain", normal_chain)
	return _normalize_string_array(raw_chain, normal_chain if not normal_chain.is_empty() else DEFAULT_NORMAL_CHAIN)


func get_art_config(form_id: String = "") -> Dictionary:
	var merged: Dictionary = art.duplicate(true)
	var f: Dictionary = get_form(form_id) if form_id != "" else get_form_at(0)
	var form_art = f.get("art", {})
	if form_art is Dictionary:
		_deep_merge(merged, form_art)
	if not merged.has("locomotion_family") or str(merged["locomotion_family"]) == "":
		merged["locomotion_family"] = id
	return merged


func get_vfx_config(form_id: String = "") -> Dictionary:
	var merged: Dictionary = vfx.duplicate(true)
	var f: Dictionary = get_form(form_id) if form_id != "" else get_form_at(0)
	var form_vfx = f.get("vfx", {})
	if form_vfx is Dictionary:
		_deep_merge(merged, form_vfx)
	return merged


func get_combat_config(form_id: String = "") -> Dictionary:
	var merged: Dictionary = combat.duplicate(true)
	var f: Dictionary = get_form(form_id) if form_id != "" else get_form_at(0)
	var form_combat = f.get("combat", {})
	if form_combat is Dictionary:
		_deep_merge(merged, form_combat)
	return merged


func get_transform_config(form_id: String = "") -> Dictionary:
	var f: Dictionary = get_form(form_id) if form_id != "" else get_form_at(0)
	var fid := str(f.get("id", form_id if form_id != "" else id))
	var raw_tr = f.get("transform", {})
	var tr: Dictionary = raw_tr.duplicate(true) if raw_tr is Dictionary else {}
	if not tr.has("phase_profiles"):
		tr["phase_profiles"] = get_form_ids()
	if not tr.has("pack_index"):
		tr["pack_index"] = int(f.get("pack_index", 0))
	if not tr.has("phase"):
		tr["phase"] = int(f.get("form_index", 0)) + 1
	if not tr.has("damage_multiplier"):
		tr["damage_multiplier"] = 1.0
	if not tr.has("damage_taken_multiplier"):
		tr["damage_taken_multiplier"] = 1.0
	if not tr.has("normal_reach_scale"):
		tr["normal_reach_scale"] = float(DEFAULT_FORM_REACH_SCALES.get(fid, 1.0))
	if not tr.has("normal_height_scale"):
		tr["normal_height_scale"] = float(DEFAULT_FORM_HEIGHT_SCALES.get(fid, 1.0))
	if not tr.has("normal_damage_scale"):
		tr["normal_damage_scale"] = 1.0
	if not tr.has("directional_routes"):
		tr["directional_routes"] = false
	if not tr.has("cpu_hp_threshold"):
		tr["cpu_hp_threshold"] = 0.0
	if not tr.has("revive_hp_threshold"):
		tr["revive_hp_threshold"] = 0.0
	if not tr.has("revive_hp"):
		tr["revive_hp"] = 0.5
	if not tr.has("phase_drain_floor"):
		tr["phase_drain_floor"] = 0.0
	if not tr.has("phase_drain_per_second"):
		tr["phase_drain_per_second"] = 0.0
	if not tr.has("manual"):
		tr["manual"] = "advance" if forms.size() > 1 else "none"
	if not tr.has("tracker"):
		tr["tracker"] = str(handlers.get("phase", "phase_generic"))
	return tr


func get_counter_config(form_id: String = "") -> Dictionary:
	var f: Dictionary = get_form(form_id) if form_id != "" else get_form_at(0)
	var raw_c = f.get("counter", {})
	var c: Dictionary = raw_c.duplicate(true) if raw_c is Dictionary else {}
	if not c.has("handler"):
		c["handler"] = str(handlers.get("counter", "counter_generic"))
	if not c.has("kind"):
		c["kind"] = "profile"
	if not c.has("legacy_kind"):
		c["legacy_kind"] = str(c["kind"])
	if not c.has("reflects_melee"):
		c["reflects_melee"] = false
	if not c.has("dragon_armor_counter"):
		c["dragon_armor_counter"] = false
	if not c.has("analyze_special"):
		c["analyze_special"] = false
	if not c.has("followup"):
		c["followup"] = ""
	if not c.has("followup_width"):
		c["followup_width"] = 0
	if not c.has("followup_power"):
		c["followup_power"] = 0
	if not c.has("hit_label"):
		c["hit_label"] = "护印"
	return c


func get_ai_config(form_id: String = "") -> Dictionary:
	var base_tags: Array = []
	var raw_base_tags = ai.get("tags", [])
	if raw_base_tags is Array:
		for t in raw_base_tags:
			var s := str(t)
			if s != "" and s not in base_tags:
				base_tags.append(s)
	var params: Dictionary = ai.get("params", {}).duplicate(true) if ai.get("params") is Dictionary else {}
	var tactic_handler := str(ai.get("tactic_handler", handlers.get("ai", "ai_tactic_base")))

	var f: Dictionary = get_form(form_id) if form_id != "" else get_form_at(0)
	var form_ai = f.get("ai", {})
	if form_ai is Dictionary:
		if form_ai.has("tactic_handler"):
			tactic_handler = str(form_ai["tactic_handler"])
		if form_ai.has("tags") and form_ai["tags"] is Array:
			# Form tags replace base tags when specified so form-specific flags stay exact.
			base_tags = []
			for t in form_ai["tags"]:
				var s := str(t)
				if s != "" and s not in base_tags:
					base_tags.append(s)
		if form_ai.has("params") and form_ai["params"] is Dictionary:
			_deep_merge(params, form_ai["params"])
	return {
		"tactic_handler": tactic_handler,
		"tags": base_tags,
		"params": params,
	}


func get_gauges(form_id: String = "") -> Array:
	var out: Array = gauges.duplicate(true)
	var f: Dictionary = get_form(form_id) if form_id != "" else get_form_at(0)
	var extra = f.get("gauges", [])
	if extra is Array and not extra.is_empty():
		out.append_array(extra.duplicate(true))
	return out


func get_peak_cell(form_id: String, segment: int, chain_length: int = 6) -> int:
	var art_cfg := get_art_config(form_id)
	var spec = art_cfg.get("peak_cell", 9)
	if spec is int or spec is float:
		return int(spec)
	if spec is Dictionary:
		var d: Dictionary = spec
		var seg_key := str(segment)
		if d.has(seg_key):
			return int(d[seg_key])
		if segment < chain_length and d.has("non_finisher"):
			return int(d["non_finisher"])
		if segment >= chain_length and d.has("finisher"):
			return int(d["finisher"])
		return int(d.get("default", 9))
	return 9


func get_moves_for_form(form_id: String) -> Dictionary:
	var merged: Dictionary = moves.duplicate(true)
	var f: Dictionary = get_form(form_id)
	var form_moves = f.get("moves", {})
	if form_moves is Dictionary:
		_deep_merge(merged, form_moves)
	return merged


func build_profile_dict(form_id: String, legacy_profiles: Dictionary = {}) -> Dictionary:
	var f: Dictionary = get_form(form_id)
	var fid := str(f.get("id", form_id))
	var profile_dict: Dictionary = {}
	if legacy_profiles.has(fid) and legacy_profiles[fid] is Dictionary:
		profile_dict = (legacy_profiles[fid] as Dictionary).duplicate(true)

	if not profile_dict.has("title"):
		profile_dict["title"] = str(f.get("title", name))
	if not profile_dict.has("base_id"):
		profile_dict["base_id"] = id

	# Merge manifest inline moves without clobbering Stage 5C/5D patched legacy moves unless manifest overrides.
	var manifest_moves := get_moves_for_form(fid)
	if not profile_dict.has("moves") or not (profile_dict["moves"] is Dictionary):
		profile_dict["moves"] = manifest_moves
	elif not manifest_moves.is_empty():
		var pm: Dictionary = profile_dict["moves"]
		for slot in manifest_moves:
			if not pm.has(slot):
				pm[slot] = manifest_moves[slot].duplicate(true)
			elif pm[slot] is Dictionary and manifest_moves[slot] is Dictionary:
				_deep_merge(pm[slot], manifest_moves[slot])

	if not profile_dict.has("routes"):
		var f_routes = f.get("routes", routes)
		profile_dict["routes"] = f_routes.duplicate(true) if f_routes is Array else []

	# Merge transform_rule (preserving legacy fields, ensuring unified manifest defaults,
	# and allowing manifest-declared scaling tokens to override stale legacy combat-profiles).
	var raw_tr = f.get("transform", {})
	var tr_manifest := get_transform_config(fid)
	if not profile_dict.has("transform_rule") or not (profile_dict["transform_rule"] is Dictionary):
		profile_dict["transform_rule"] = tr_manifest
	else:
		var tr_existing: Dictionary = profile_dict["transform_rule"]
		for k in tr_manifest:
			if not tr_existing.has(k):
				tr_existing[k] = tr_manifest[k]
		if raw_tr is Dictionary:
			for k in ["normal_reach_scale", "normal_height_scale", "normal_damage_scale", "damage_multiplier"]:
				if raw_tr.has(k):
					tr_existing[k] = raw_tr[k]

	# Merge counter_policy.
	var cp_manifest := get_counter_config(fid)
	if not profile_dict.has("counter_policy") or not (profile_dict["counter_policy"] is Dictionary):
		profile_dict["counter_policy"] = cp_manifest
	else:
		var cp_existing: Dictionary = profile_dict["counter_policy"]
		for k in cp_manifest:
			if not cp_existing.has(k):
				cp_existing[k] = cp_manifest[k]

	# Merge vfx_palette.
	var vfx_manifest := get_vfx_config(fid)
	if not profile_dict.has("vfx_palette") or not (profile_dict["vfx_palette"] is Dictionary):
		profile_dict["vfx_palette"] = vfx_manifest
	else:
		var vp: Dictionary = profile_dict["vfx_palette"]
		for k in vfx_manifest:
			if not vp.has(k):
				vp[k] = vfx_manifest[k]

	if not profile_dict.has("hud_theme") or not (profile_dict["hud_theme"] is Dictionary):
		var f_hud = f.get("hud_theme", {})
		var hud: Dictionary = f_hud.duplicate(true) if f_hud is Dictionary else {}
		if not hud.has("title"):
			hud["title"] = str(profile_dict["title"])
		if not hud.has("gauge_type"):
			hud["gauge_type"] = "custom"
		if not hud.has("portrait"):
			hud["portrait"] = str(get_art_config(fid).get("mugshot", ""))
		if not hud.has("torso_height"):
			hud["torso_height"] = 112
		if not hud.has("quote"):
			hud["quote"] = ""
		profile_dict["hud_theme"] = hud

	if not profile_dict.has("summon_pool") or not (profile_dict["summon_pool"] is Dictionary):
		profile_dict["summon_pool"] = {
			"aliases": {},
			"default": "",
			"enemy_placed": [],
			"sword_slots": [],
			"enemy_slots": [],
		}

	if not profile_dict.has("animation") or not (profile_dict["animation"] is Dictionary):
		profile_dict["animation"] = {
			"normal_j1": "",
			"modern_super": "",
			"legacy_style": "generic",
			"legacy_super": "",
			"legacy_form": int(f.get("form_index", 0)),
			"use_legacy_variant": false,
		}

	if not profile_dict.has("combat_traits") or not (profile_dict["combat_traits"] is Dictionary):
		profile_dict["combat_traits"] = {
			"soften_multihit": false,
			"branch_afterimage": false,
			"air_skill_heal": 0,
		}

	# Attach L1 manifest extensions directly on runtime profile.
	profile_dict["manifest_id"] = id
	profile_dict["form_index"] = int(f.get("form_index", 0))
	profile_dict["normal_chain"] = get_normal_chain(fid)
	profile_dict["art"] = get_art_config(fid)
	profile_dict["vfx"] = vfx_manifest
	profile_dict["ai"] = get_ai_config(fid)
	profile_dict["gauges"] = get_gauges(fid)
	profile_dict["combat"] = get_combat_config(fid)
	profile_dict["handlers"] = handlers.duplicate(true)
	return profile_dict


static func _normalize_string_array(raw_arr, fallback: Array) -> Array:
	var out: Array = []
	if raw_arr is Array:
		for item in raw_arr:
			var s := str(item)
			if s != "":
				out.append(s)
	return out if not out.is_empty() else fallback.duplicate()


static func _deep_merge(target: Dictionary, patch: Dictionary) -> void:
	for key in patch:
		if target.get(key) is Dictionary and patch[key] is Dictionary:
			_deep_merge(target[key], patch[key])
		elif patch[key] is Dictionary:
			target[key] = (patch[key] as Dictionary).duplicate(true)
		elif patch[key] is Array:
			target[key] = (patch[key] as Array).duplicate(true)
		else:
			target[key] = patch[key]
