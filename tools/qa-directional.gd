extends RefCounted
## Exercise the same keyboard event path used by a desktop fight. Combat is stepped only after delivery.

const FORM_SLOTS := ["背身", "砍技2", "招2", "招3", "超必杀", "上必杀", "砍技1"]

var arena
var failures: Array[String] = []
var fingerprints: Dictionary = {}
var images: Dictionary = {}


func run(scene) -> Array[String]:
	arena = scene
	arena.training = false
	arena.mode = 1
	arena.arcade_match = false
	arena.round_config = {"hp":100,"time":99,"boxes":false,"step":false}
	var checked := 0
	for profile in arena.playable_profile_ids():
		for slot in FORM_SLOTS:
			var definition: Dictionary = arena.combat_profiles[profile].get("moves", {})
			if not definition.has(slot):
				continue
			exercise_direction(profile, slot, false)
			exercise_direction(profile, slot, true)
			checked += 2
		exercise_buffer(profile)
		for support in range(arena.move_data.assist.size() / 2):
			exercise_assist(profile, support, false)
			exercise_assist(profile, support, true)
	exercise_giant_bounds()
	exercise_river_recovery()
	print("STAGE14_INPUT_GATE directional=%d failures=%d" % [checked, failures.size()])
	return failures


func reset_pair(profile: String, distance: float) -> Array:
	var base: String = arena.fighter_registry.resolve_base_id(profile)
	arena.chosen = [arena.ids.find(base), 1]
	var pair: Array = arena.core_setup(distance)
	arena.go("fight")
	arena.test_profile(pair[0], profile)
	pair[1].lg_analyze_cd = 480
	return pair


func event(code: Key, down: bool) -> void:
	var input := InputEventKey.new()
	input.keycode = code
	input.physical_keycode = code
	input.pressed = down
	Input.parse_input_event(input)
	Input.flush_buffered_events()


func button(code: Key) -> void:
	event(code, true)
	arena.core_step(1)
	event(code, false)


func chord(codes: Array, lead: bool) -> void:
	for index in codes.size():
		event(codes[index], true)
		if lead and index == codes.size() - 2:
			arena.core_step(1)
	arena.core_step(1)
	for code in codes:
		event(code, false)


func keys(slot: String) -> Array:
	match slot:
		"背身": return [KEY_S, KEY_J]
		"砍技2": return [KEY_W, KEY_J]
		"砍技1": return [KEY_S, KEY_D, KEY_J]
		"招2": return [KEY_S, KEY_U]
		"招3": return [KEY_W, KEY_U]
		"超必杀": return [KEY_S, KEY_I]
		"上必杀": return [KEY_W, KEY_I]
	return []


func exercise_direction(profile: String, slot: String, lead: bool) -> void:
	var pair := reset_pair(profile, 92.0)
	var a = pair[0]
	var b = pair[1]
	var expected := str(a.moves[slot].move_id)
	var hp: float = b.hp
	chord(keys(slot), lead)
	var animated := {}
	var cast := false
	var visuals := false
	var struck := false
	var age := 0
	var counter_input := false
	for frame in 220:
		if a.move.get("move_id", "") == expected:
			cast = true
			var signature := pose_fingerprint(arena.actor_pose(a))
			if signature != 0: animated[signature] = true
			if slot != "招2" or not counter_input:
				visuals = visuals or cast_visible()
			if slot == "招2" and not counter_input:
				var window: Vector2i = a.counter_handler.parry_window(a)
				var foe_start := int(b.moves["砍1"].hit_frames[0])
				if int(a.elapsed) >= maxi(1, window.x - foe_start + 1):
					event(KEY_KP_1, true)
					counter_input = true
		struck = struck or b.hp < hp or (slot == "招2" and a.parry_count > 0)
		if cast and a.move.get("move_id", "") != expected and age > 25:
			break
		arena.core_step(1)
		if counter_input:
			event(KEY_KP_1, false)
		age += 1
	expect(cast, "%s %s lead=%s enters %s" % [profile,slot,lead,expected])
	expect(struck, "%s %s lead=%s makes contact" % [profile,slot,lead])
	expect(animated.size() >= 2, "%s %s lead=%s has distinct visible frames (got %d)" % [profile,slot,lead,animated.size()])
	expect(visuals, "%s %s lead=%s creates a drawable effect" % [profile,slot,lead])


func pose_fingerprint(sample: Dictionary) -> int:
	var texture: Texture2D = sample.get("texture")
	if texture == null:
		return 0
	var id := texture.get_instance_id()
	if fingerprints.has(id):
		return fingerprints[id]
	var pixels: Image
	if texture is AtlasTexture:
		var source := (texture as AtlasTexture).atlas
		var source_id := source.get_instance_id()
		if not images.has(source_id):
			images[source_id] = source.get_image()
		if images[source_id] != null:
			pixels = images[source_id].get_region(Rect2i((texture as AtlasTexture).region))
	else:
		pixels = texture.get_image()
	if pixels == null or pixels.is_empty():
		return 0
	var signature := hash(pixels.get_data())
	fingerprints[id] = signature
	return signature


func cast_visible() -> bool:
	var vfx = arena.plugins.vfx
	return not arena.front_vfx.is_empty() or not arena.stage5c_effects.is_empty() or not arena.shots.is_empty() \
		or not vfx._casts.is_empty() or not vfx._sigils.is_empty() or not vfx.stage12_bursts.is_empty()


func exercise_buffer(profile: String) -> void:
	var pair := reset_pair(profile, 75.0)
	var a = pair[0]
	var first: String = a.get_normal_slots()[0]
	var second: String = a.get_normal_slots()[1]
	button(KEY_J)
	button(KEY_J)
	for frame in 80:
		if a.action == second:
			break
		arena.core_step(1)
	var beat: Dictionary = a.rhythm.get_beat_metrics(a.rhythm_id)
	expect(a.action == second and int(beat.rejected_presses) == 0,
		"%s %s buffers an early J and commits into %s" % [profile,first,second])

	pair = reset_pair(profile, 75.0)
	a = pair[0]
	button(KEY_J)
	var normal_hit: int = int(a.move.hit_frames[0])
	for frame in 75:
		if a.move_clean_contact and a.elapsed >= maxi(normal_hit + 2, a.ComboRhythm.last_spawn_tick(a.move) + 1):
			break
		arena.core_step(1)
	var backstep := str(a.moves["背身"].move_id)
	chord([KEY_S, KEY_J], false)
	for frame in 10:
		if a.move.get("move_id", "") == backstep:
			break
		arena.core_step(1)
	expect(a.move.get("move_id", "") == backstep, "%s J1 can cancel into S+J" % profile)


func exercise_assist(profile: String, support: int, alternate: bool) -> void:
	var id := support * 2 + int(alternate)
	var definition: Dictionary = arena.move_data.assist[id]
	var pair := reset_pair(profile, 290.0 if definition.style in ["giant","soul_pressure"] else 130.0)
	var a = pair[0]
	var b = pair[1]
	a.assist = support
	if definition.style == "soul_pressure":
		event(KEY_DOWN, true)
		arena.core_step(1)
	var hp := float(b.hp)
	button(KEY_6 if alternate else KEY_O)
	expect(arena.allies.size() == 1 and int(arena.allies[0].id) == id,
		"%s assist %s activates by keyboard" % [profile,definition.name])
	if not arena.allies.is_empty():
		var ally: Dictionary = arena.allies[0]
		expect(not str(ally.effect).is_empty() and arena.assist_hitbox(ally, definition).has_area(),
			"%s has a draw source and a strike region" % definition.name)
	var did_hit := false
	for frame in 115:
		if definition.style == "soul_pressure":
			did_hit = did_hit or (b.stun > 0 and b.space_lock > 0 and b.hp == hp)
		else:
			did_hit = did_hit or b.hp < hp
		arena.core_step(1)
	expect(did_hit, "%s assist %s makes contact at its audited distance" % [profile,definition.name])
	expect(a.cooldown > 0 and a.support < 100.0, "%s starts an assist cooldown" % definition.name)
	event(KEY_DOWN,false)


func exercise_giant_bounds() -> void:
	for direction in [1, -1]:
		for distance in [319.0, 321.0]:
			var pair := reset_pair("fy", 360.0)
			var fighter = pair[0]
			var target = pair[1]
			fighter.assist = 1
			fighter.face = direction
			target.x = fighter.x + direction * (distance + 26.0)
			var hp: float = target.hp
			button(KEY_O)
			arena.core_step(38)
			expect((target.hp < hp) == (distance < 320.0),
				"Hei giant range is bounded at 320px (direction %d, distance %.0f)" % [direction,distance])


func exercise_river_recovery() -> void:
	var pair := reset_pair("fy", 75.0)
	var a = pair[0]
	a.river_water = 0.0
	a.river_sealed = true
	chord([KEY_S, KEY_U], false)
	expect(a.action != "招2", "FY cannot cast the depleted seal")
	for index in 9:
		pair[0].x = 900.0
		pair[1].x = 975.0
		button(KEY_J)
		arena.core_step(48)
		if not a.river_sealed:
			break
	expect(not a.river_sealed and a.river_water >= 120.0 and a.river_water < a.RIVER_MAX,
		"FY recovers the seal from actual clean normal contacts before full river water")
	chord([KEY_S, KEY_U], false)
	expect(a.action == "招2" and cast_visible(), "FY visibly recasts after recovering water")


func expect(ok: bool, message: String) -> void:
	if not ok:
		failures.append(message)
		print("STAGE14_INPUT_FAIL ", message)
