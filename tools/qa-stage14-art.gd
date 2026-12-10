extends "res://tools/capture-stage12-proof.gd"
## Run with -- [--capture output directory] [--novel UTF-8 novel file].

const MAIN := preload("res://main.tscn")
const APPROVED := {
	"冰刃风暴": 16753, "冰川": 19433, "力道虚影巨人": 61087,
	"暗漩": 58589, "五指拳心剑": 83362, "魂压": 73375,
}
const REACH := [340, 280, 320, 260, 360, 300]
const CONTACT := [7, 7, 6, 7, 7, 9]
const DIRECTIONALS := [
	["sj", ["down", "attack"]],
	["wj", ["up", "attack"]],
	["su", ["down", "skill"]],
	["wu", ["up", "skill"]],
]

var capture_root := ""
var novel: PackedStringArray


func run() -> void:
	var args := OS.get_cmdline_user_args()
	var audit_file := args.find("--novel")
	var movie_output := args.find("--capture")
	if movie_output >= 0 and movie_output + 1 < args.size():
		capture_root = args[movie_output + 1]
	if audit_file >= 0 and audit_file + 1 < args.size():
		novel = FileAccess.get_file_as_string(args[audit_file + 1]).split("\n")
		assert_state(novel.size() > 83362, "UTF-8 novel exists and contains the cited rows")
	if not capture_root.is_empty() and DisplayServer.get_name() == "headless":
		printerr("The capture requires the OpenGL window.")
		quit(2)
		return
	arena = MAIN.instantiate()
	root.add_child(arena)
	arena.set_physics_process(false)
	bnb = arena.ids.find("bnb")
	lg = arena.ids.find("lg")
	print("STAGE14_RENDERER ", DisplayServer.get_name(), " / ", RenderingServer.get_video_adapter_name())
	start_clip("assists")
	for id in arena.move_data.assist.size():
		await assist_clip(id)
	await giant_range_and_camera()
	check_giant_range_edges()
	start_clip("directionals")
	for profile in ["fy", "lg", "bnb", "bnb2", "lg2"]:
		for entry in DIRECTIONALS:
			await directional_clip(profile, entry[0], entry[1])
	for clean in [true, false]:
		start_clip("bnb2-body" if clean else "bnb2-fx")
		arena.suppress_vfx = clean
		await white_form_clip()
	arena.suppress_vfx = false
	verify_rejected_j()
	print("STAGE14_ART_GATE assists=", arena.move_data.assist.size(), " directional=20 sword_segments=6 failures=", errors.size())
	quit(int(not errors.is_empty()))


func button(side: int, action: String, down: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = KEY_6 if action == "assist_alt" else arena.bindings[side][arena.KEYS.find(action)]
	event.physical_keycode = event.keycode
	event.pressed = down
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func start_clip(group: String) -> void:
	if capture_root.is_empty():
		return
	destination = capture_root.path_join("stills")
	video_dir = capture_root.path_join(group)
	video_frame = 0
	DirAccess.make_dir_recursive_absolute(destination)
	DirAccess.make_dir_recursive_absolute(video_dir)


func record_frame(name := "") -> void:
	if not video_dir.is_empty():
		await capture(name, true)


func lead_in(distance: float, left: int, right: int) -> void:
	setup(left, right, 0, distance)
	arena.fighters[0].qi = 300.0
	arena.fighters[1].lg_analyze_cd = 480
	for tick in 8:
		arena.core_step(1)
		await record_frame()


func assist_clip(id: int) -> void:
	var move: Dictionary = arena.move_data.assist[id]
	var name := str(move.name)
	assert_state(APPROVED.get(name, -1) == int(move.novel_line), name + " uses a canonical name and citation")
	if not novel.is_empty() and int(move.novel_line) > 0 and int(move.novel_line) <= novel.size():
		var cited := novel[int(move.novel_line) - 1]
		assert_state(cited.contains(name) and cited.contains(str(move.novel_quote).trim_suffix("。")),
			name + " matches the UTF-8 source")
	await lead_in(290.0 if id in [2, 5] else 155.0, 0, lg)
	var actor = arena.fighters[0]
	var target = arena.fighters[1]
	actor.assist = id / 2
	if move.style == "soul_pressure":
		button(1, "down", true)
		arena.core_step(1)
	assert_state(move.style != "soul_pressure" or str(target.action).begins_with("防御"), "Soul pressure target is guarding")
	var hp: float = target.hp
	var activation := "assist_alt" if id % 2 else "assist"
	button(0, activation, true)
	arena.core_step(1)
	button(0, activation, false)
	var poses := {}
	var art_frames := {}
	var contacts := {}
	var sword_segments := {}
	var hit := false
	var hits_on_hp := 0
	var last_hp: float = hp
	var impact := false
	var data_frames := int(move.frames)
	for tick in data_frames + 55:
		var still := ""
		for shot in arena.shots:
			if shot.get("move_id", "") == "qin.assist":
				var index := int(shot.def.hit_index)
				sword_segments[index] = true
				assert_state(shot.extent == Vector2(30, 84) and bool(shot.def.isBreakDef) == (index == 4),
					"Qin sword %d uses the swept blade box and correct breaker flag" % index)
		if not arena.allies.is_empty():
			var ally: Dictionary = arena.allies[0]
			if int(ally.id) != id:
				assert_state(false, name + " activates through its selected key")
				break
			var body: Dictionary = arena.assist_actor_sample(ally)
			var effect: Dictionary = arena.assist_effect_sample(ally)
			if not body.is_empty():
				var mark: Dictionary = arena.stage5c_loaded[move.body_atlas][body.cell]
				poses[mark.sha256] = true
				assert_state(body.texture.get_size() == Vector2(256, 256), name + " uses a native 256px frame")
			if not effect.is_empty():
				art_frames[effect.cell] = true
			var age := int(ally.age) - 1
			var segment: int = move.hit_frames.find(age)
			if segment >= 0 and not contacts.has(segment):
				contacts[segment] = true
				var rect: Rect2 = arena.assist_hitbox(ally, move, segment)
				var drawn := visible_effect_bounds(ally, effect)
				assert_state(rect.size.x >= float(REACH[id]) * 1.94 and rect.has_area() and drawn.encloses(rect.grow(-0.01)),
					"%s contact %d spans %.2fx%.2f and fits its drawn frame" % [name, segment, rect.size.x, rect.size.y])
				assert_state(is_instance_valid(ally.visual) and ally.visual.is_inside_tree()
					and effect.get("texture") is AtlasTexture and int(effect.cell) == int(move.effect_hit_cells[segment]),
					"%s has a live VFX node and draws its authored contact cell %d" % [name, segment])
				var overlay: Dictionary = arena.assist_effect_sample(ally, true)
				if not overlay.is_empty():
					impact = is_instance_valid(ally.impact) and ally.impact.is_inside_tree() and overlay.texture is AtlasTexture and int(overlay.cell) == int(move.impact_hit_cell)
				print("ASSIST_CONTACT ", name, " tick=", age, " cell=", effect.get("cell"), " hitbox=", rect, " art=", drawn)
				still = "assist-%d-contact-%d" % [id, segment]
		if target.hp < last_hp:
			hits_on_hp += 1
		last_hp = target.hp
		if move.style == "soul_pressure":
			hit = hit or (target.stun >= 23 and target.space_lock > 0 and target.hp == hp)
		else:
			hit = hit or target.hp < hp
		await record_frame(still)
		arena.core_step(1)
	button(1, "down", false)
	assert_state(poses.size() == 12 and art_frames.size() >= 9, "%s shows %d actor and %d effect frames" % [name, poses.size(), art_frames.size()])
	assert_state(contacts.size() == move.hit_frames.size() and hit, name + " resolves against the opponent")
	assert_state(move.style != "five_swords" or sword_segments.size() == 5, "Qin releases five swept sword boxes")
	assert_state(actor.cooldown > 0 and actor.assist_recharge_ticks == int(move.cooldown_ticks), name + " has the configured recharge")
	assert_state(not move.has("impact_atlas") or impact, name + " draws the axe impact on the final strike")
	if move.style == "giant":
		assert_state(hits_on_hp == 2 and not impact and not move.has("impact_atlas"),
			"The giant's fist and heel each connect from the main atlas")
		print("ASSIST_GIANT_CONTACTS clean_hits=", hits_on_hp, " single_atlas=", not move.has("impact_atlas"))
	print("ASSIST ", name, " body_cells=", poses.size(), " effect_cells=", art_frames.size(), " hit=", hit,
		" hp_delta=", hp - target.hp, " cooldown=", actor.assist_recharge_ticks, " impact=", impact)


func visible_effect_bounds(ally: Dictionary, sample: Dictionary) -> Rect2:
	var texture := sample.get("texture") as AtlasTexture
	if texture == null:
		return Rect2()
	var pixels := texture.get_image()
	if pixels == null:
		return Rect2()
	if pixels.is_compressed():
		pixels.decompress()
	var used := pixels.get_used_rect()
	var scale: Vector2 = sample.size / Vector2(pixels.get_size())
	var top_left := (Vector2(used.position) - Vector2(sample.anchor)) * scale
	var size := Vector2(used.size) * scale
	if int(ally.face) < 0:
		top_left.x = -top_left.x - size.x
	return Rect2(Vector2(ally.x, 22.0) + top_left, size)


func giant_range_and_camera() -> void:
	var move: Dictionary = arena.move_data.assist[2]
	for face in [1, -1]:
		setup(0, lg, 0, 920.0)
		var a = arena.fighters[0]
		var b = arena.fighters[1]
		a.x = 2200.0 - face * 460.0
		b.x = 2200.0 + face * 460.0
		a.assist = 1
		button(0, "assist", true)
		arena.core_step(1)
		button(0, "assist", false)
		for tick in 64:
			if not arena.allies.is_empty():
				var ally: Dictionary = arena.allies[0]
				for impact in [false, true]:
					var sample: Dictionary = arena.assist_effect_sample(ally, impact)
					if sample.is_empty():
						continue
					var bounds := visible_effect_bounds(ally, sample)
					var first: Vector2 = arena.scr(bounds.position.x, bounds.position.y)
					var last: Vector2 = arena.scr(bounds.end.x, bounds.end.y)
					assert_state(first.x >= 0.0 and last.x <= root.get_visible_rect().size.x and first.y >= 0 and last.y <= root.get_visible_rect().size.y,
						"Giant VFX stays within the viewport at maximum separation facing %d" % face)
				assert_state(b.hp == b.hp_max, "Maximum separation visually fits and remains outside the damage range")
				var at_peak: bool = int(ally.age) - 1 in move.hit_frames
				await record_frame("giant-920-%s-t%d" % ["right" if face > 0 else "left", ally.age] if at_peak else "")
			arena.core_step(1)
		print("ASSIST_CAMERA separation=920 facing=", face, " verified")


func check_giant_range_edges() -> void:
	var move: Dictionary = arena.move_data.assist[2]
	for face in [-1, 1]:
		for segment in [0, 1]:
			for offset in [319.0, 321.0]:
				setup(0, lg, 0, 600.0)
				var a = arena.fighters[0]
				var b = arena.fighters[1]
				a.x = 2200.0
				b.x = a.x + face * 600.0
				a.assist = 1
				button(0, "assist", true)
				arena.core_step(1)
				button(0, "assist", false)
				for tick in range(1, int(move.hit_frames[segment])):
					arena.core_step(1)
				assert_state(not arena.allies.is_empty(), "Giant remains active for range probe")
				if arena.allies.is_empty():
					continue
				var ally: Dictionary = arena.allies[0]
				assert_state(int(ally.age) == int(move.hit_frames[segment]), "Range probe reaches the actual contact tick")
				b.x = float(ally.x) + face * offset
				var hp: float = b.hp
				arena.core_step(1)
				assert_state(bool(b.hp < hp) == bool(offset == 319.0),
					"Giant %d face %d at %dpx must obey the expected range" % [segment, face, offset])
				print("ASSIST_GIANT_RANGE segment=", segment, " face=", face, " distance=", offset, " hit=", b.hp < hp)


func directional_clip(profile: String, suffix: String, keys: Array) -> void:
	var base := profile.trim_suffix("2")
	var id: int = arena.ids.find(base)
	await lead_in(105.0, id, bnb)
	var actor = arena.fighters[0]
	if profile.ends_with("2"):
		actor.set_form_index(1)
	var poses := {}
	var atlas := "stage5c/E-%s-%s" % [profile, suffix]
	buttons(0, keys, true)
	arena.core_step(1)
	buttons(0, keys, false)
	var actual := str(actor.move.get("move_id", ""))
	var still_written := false
	for tick in 75:
		var sample: Dictionary = arena.actor_pose(actor)
		var still := ""
		if sample.get("key", "") == atlas:
			var cell := int(sample.cell)
			poses[atlas_frame_hash(atlas, cell)] = true
			if cell >= 7 and not still_written:
				still = "%s-%s" % [profile, suffix]
				still_written = true
		await record_frame(still)
		arena.core_step(1)
	assert_state(actual == "%s.%s" % [profile, suffix] and poses.size() >= 10,
		"%s %s activated %s and shows %d native cells" % [profile, suffix, actual, poses.size()])
	print("DIRECTIONAL_ART ", actual, " visible_cells=", poses.size())


func white_form_clip() -> void:
	await lead_in(65.0, bnb, lg)
	var actor = arena.fighters[0]
	var target = arena.fighters[1]
	actor.set_form_index(1)
	var poses := {}
	var links := {}
	var hits := {}
	for frame in 190:
		button(0, "attack", frame % 4 == 0)
		var hp: float = target.hp
		arena.core_step(1)
		var index: int = actor.get_normal_slots().find(actor.action)
		var still := ""
		if index >= 0:
			var sample: Dictionary = arena.actor_pose(actor)
			var key := str(sample.get("key", ""))
			var cell := int(sample.get("cell", -1))
			if not poses.has(index):
				poses[index] = {}
			if key == "stage5c/E-bnb2-j%d" % (index + 1):
				var marks: Array = arena.stage5c_loaded[key.trim_prefix("stage5c/")]
				var digest := str(marks[cell].get("body_mask_sha256", ""))
				assert_state(not digest.is_empty(), "White Form strike has a reviewed body mask")
				if not digest.is_empty():
					poses[index][digest] = true
			if key.contains("-link"):
				links[index] = true
			if target.hp < hp and not hits.has(index):
				hits[index] = int(actor.elapsed)
				assert_state(cell == CONTACT[index] and key.ends_with("-j%d" % (index + 1)),
					"BNB2 J%d puts the strike cell on actual contact: %s %d at %d" % [index + 1, key, cell, actor.elapsed])
				still = "bnb2-%s-j%d" % ["body" if arena.suppress_vfx else "fx", index + 1]
		await record_frame(still)
	button(0, "attack", false)
	for index in 6:
		var distinct: int = poses.get(index, {}).size()
		assert_state(hits.has(index) and distinct >= 12 and (index == 0 or links.has(index)),
			"BNB2 J%d samples %d poses and contacts at %s" % [index + 1, distinct, hits.get(index, "missing")])
		print("BNB2_SWORD j=", index + 1, " hit_tick=", hits.get(index, -1), " poses=", distinct,
			" link=", links.has(index), " effect=", not arena.suppress_vfx)

func atlas_frame_hash(key: String, cell: int) -> String:
	var marks: Array = arena.stage5c_loaded[key.trim_prefix("stage5c/")]
	return str(marks[cell].sha256)


func verify_rejected_j() -> void:
	setup(bnb, lg, 0, 100.0)
	var actor = arena.fighters[0]
	# J4 is a real 12-tick start. Inject J at tick 0, before its buffer opens.
	actor.play(actor.get_normal_slots()[3])
	button(0, "attack", true)
	arena.core_step(1)
	button(0, "attack", false)
	var previous: Dictionary = actor.rhythm.get_beat_metrics(actor.rhythm_id)
	var retained: bool = int(previous.rejected_presses) > 0 and actor.pending.has("attack") and actor.commands.has("attack")
	assert_state(retained, "J rejected before the buffer opens remains pending")
	arena.core_step(4)
	var retried: bool = actor.rhythm.has_queued(actor.rhythm_id)
	assert_state(retried and not actor.pending.has("attack"), "The same J is accepted when the window opens")
	print("J_BUFFER rejected=", previous.rejected_presses, " retained=", retained, " retried=", retried)
