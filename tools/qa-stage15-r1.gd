extends SceneTree
## Run headless for the combat and pose gate. Pass an output directory with -- for GL capture.

const CHAIN := "chain"
const ULT := "ult"
const RUN := "run"
const CLOSE_GAP := 65.0
const FAR_CHAIN_GAP := 240.0
const FAR_ULT_GAP := 480.0
const STOP_KEY := "stage5c/E-bnb2-move-trans"
const IDLE_KEY := "stage5c/E-bnb2-idle"
const BURIAL_CONTACT_TICKS := [82, 110, 142, 179]
const BURIAL_DAMAGE := [101.48, 95.3912, 89.3024, 133.5288]
const BURIAL_HITSTOP := [11, 14, 16, 26]
const RANGED_SHEETS := {"砍3": "bnb_ranged_j3", "砍5": "bnb_ranged_j5"}

var arena
var output := ""
var capture_mode := ""
var errors: Array[String] = []

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var args := OS.get_cmdline_user_args()
	if not args.is_empty():
		output = args[0]
		capture_mode = args[1] if args.size() > 1 else "matrix"
	arena = load("res://main.tscn").instantiate()
	root.add_child(arena)
	arena.set_physics_process(false)
	arena.diagnostic_mode = true
	arena.input_bindings.restore_defaults("all")
	arena._sync_bindings_from_controller()
	if not output.is_empty() and capture_mode != "trace":
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		root.size = Vector2i(960, 600)
		await process_frame
		await process_frame
	if capture_mode == "isolate":
		await play(CHAIN, 1, CLOSE_GAP, false, true)
		await play(ULT, 1, CLOSE_GAP, false, true)
	else:
		for face in [1, -1]:
			await play(RUN, face, 840.0, false, false)
			brake_variants(face)
			for kind in [CHAIN, ULT]:
				for gap in [CLOSE_GAP, FAR_CHAIN_GAP if kind == CHAIN else FAR_ULT_GAP]:
					for wall in [false, true]:
						var clean := await play(kind, face, gap, wall, false)
						var fx := await play(kind, face, gap, wall, true)
						check(clean == fx, "%s face=%d gap=%d wall=%s FX preserves combat trace" % [kind, face, gap, wall])
			if capture_mode != "trace":
				check_unrelated_hits(face)
	arena.queue_free()
	await process_frame
	print("STAGE15_R1 failures=", errors.size())
	quit(int(not errors.is_empty()))

func check(condition: bool, context: String) -> void:
	if not condition:
		errors.append(context)
		push_error(context)

func button(action: String, down: bool, side := 0) -> void:
	var event := InputEventKey.new()
	event.keycode = arena.bindings[side][arena.KEYS.find(action)]
	event.pressed = down
	arena._input(event)

func setup(kind: String, face: int, gap: float, wall: bool, fx: bool) -> void:
	arena.mode = 1
	arena.training = false
	arena.arcade_match = false
	arena.chosen = [arena.ids.find("bnb"), arena.ids.find("lg")]
	arena.stage_index = 0
	arena.stage_data = arena.stages[0]
	arena.round_config = {"hp": 300, "time": 99, "boxes": false, "step": false, "wins": 2}
	arena.tick = 0
	arena.trace_tick = 0
	arena.source_rng.seed = 120912
	arena.new_round()
	var actor = arena.fighters[0]
	var target = arena.fighters[1]
	target.x = 2200.0 + face * gap * 0.5
	if wall:
		target.x = target.right_edge - 20.0 if face > 0 else target.left_edge + 20.0
	actor.x = target.x - face * gap
	actor.face = face
	target.face = -face
	actor.set_form_index(int(kind != CHAIN))
	if kind == RUN:
		actor.movement = actor.movement.duplicate(true)
		actor.movement["ground_velocity_world"] = 13.68
	actor.qi = 300
	target.hp = 3000
	arena.taps = [{}, {}]
	arena.held = [{}, {}]
	arena.go("fight")
	arena.ui_router.view_enter_t = 1.0
	arena.suppress_vfx = not fx
	for i in 40:
		arena.update_camera()

func play(kind: String, face: int, gap: float, wall: bool, fx: bool) -> Array:
	setup(kind, face, gap, wall, fx)
	var actor = arena.fighters[0]
	var target = arena.fighters[1]
	var name := "%s-%s-%d-%s-%s" % [kind, "right" if face > 0 else "left", gap,
		"wall" if wall else "center", "on" if fx else "off"]
	var folder := output.path_join(name)
	var log: FileAccess
	if not output.is_empty():
		DirAccess.make_dir_recursive_absolute(folder)
		log = FileAccess.open(folder.path_join("ticks.jsonl"), FileAccess.WRITE)
	var direction := "right" if face > 0 else "left"
	var reverse := "left" if face > 0 else "right"
	var ticks := 270 if kind == ULT else (195 if kind == CHAIN else 132)
	var trace := []
	var contacts := []
	var stop := []
	for t in ticks:
		if kind == ULT:
			button("down", t == 5)
			button("super", t == 5)
		elif kind == CHAIN:
			button("attack", t >= 8 and t < 150 and t % 3 == 2)
		else:
			button(direction, t >= 8 and (t < 37 or (t >= 46 and t < 75)))
			button(reverse, t >= 75 and t < 111)
		var hp: float = target.hp
		arena.core_step(1)
		arena.render_interp_alpha = 1.0
		var pose: Dictionary = arena.actor_pose(actor)
		var hurt: Dictionary = arena.actor_pose(target)
		var damage: float = hp - target.hp
		if damage > 0.0:
			contacts.append([t, actor.action, actor.elapsed, damage, arena.freeze_ticks])
			if capture_mode not in ["isolate", "trace"]:
				check_contact(kind, gap, actor, target, name, t)
		var key := str(pose.get("key", ""))
		var cell := int(pose.get("cell", -1))
		if kind == RUN and t >= 37 and t <= 43:
			stop.append([key, cell, actor.face])
		var info := [t, actor.x, actor.y, actor.face, actor.action, actor.elapsed, key, cell,
			target.x, target.y, target.face, hurt.get("key", ""), hurt.get("cell", -1),
			target.hp, target.stun, target.vx, target.vy, int(target.ext.get("frozen_ticks", 0)), arena.freeze_ticks]
		trace.append(info)
		if log != null:
			var marks: Array = arena.stage5c_loaded.get(key.get_file(), [])
			var points: Dictionary = marks[cell] if cell >= 0 and cell < marks.size() else {}
			log.store_line(JSON.stringify({"state": info, "damage": damage,
				"hilt": points.get("hilt"), "tip": points.get("weapon_tip"), "root": points.get("root"),
				"bursts": arena.plugins.vfx.stage12_bursts.map(func(b): return [b.kind, b.atlas, b.age, b.life, b.get("behind_fighters", false)])}))
			if capture_mode == "isolate":
				if t in ([18, 72, 138] if kind == CHAIN else [82, 110, 142, 179, 192, 205]):
					await isolate(folder, t, kind, target)
			elif capture_mode != "trace":
				await capture(folder.path_join("f_%05d.jpg" % t))
	if kind == RUN:
		var expected := []
		for cell in range(6, 12):
			expected.append([STOP_KEY, cell, face])
		expected.append([IDLE_KEY, 0, face])
		check(stop == expected, "%s brake frames %s" % [name, stop])
		print("STOP ", name, " ", JSON.stringify(stop))
	else:
		if kind == ULT:
			check(contacts.size() == 4, name + " has four impacts")
			for index in mini(contacts.size(), BURIAL_CONTACT_TICKS.size()):
				var hit: Array = contacts[index]
				check(hit[0] == BURIAL_CONTACT_TICKS[index] and is_equal_approx(hit[3], BURIAL_DAMAGE[index])
					and hit[4] == BURIAL_HITSTOP[index], name + " preserves impact %d" % index)
			var travel: float = float(trace[231][8]) - float(trace[179][8])
			check(wall or face * travel > 10.0, name + " preserves the launch direction")
		elif gap == CLOSE_GAP:
			var frames := contacts.map(func(hit): return hit[0])
			# Stage 16 adds 2/2/1/2/2/2 startup ticks and 4/5/4/5/5 between chain starts.
			# Keep the same ten contacts, damage and pre-final-wave sampling boundary.
			check(frames == [18, 42, 51, 72, 80, 88, 110, 138, 168, 182], name + " preserves contact timing")
			check(is_equal_approx(contacts.reduce(func(total, hit): return total + hit[3], 0.0), 127.82),
				name + " preserves aggregate damage")
		print("CONTACTS ", name, " ", JSON.stringify(contacts))
	return trace

func check_contact(kind: String, gap: float, actor, target, name: String, tick: int) -> void:
	var keep_body := kind == ULT or (gap == CLOSE_GAP and RANGED_SHEETS.has(actor.action))
	var context := "%s f%d" % [name, tick]
	check(target.hit_flash_keep_body == keep_body, context + " scopes the body flash")
	var renderer = arena.plugins.vfx
	var impact: Dictionary = renderer.stage12_bursts.back()
	check(impact.kind == "ice_impact" and impact.life == 20
		and bool(impact.get("behind_fighters", false)) == keep_body, context + " routes the ice impact sheet")
	if kind == ULT:
		var shared: Dictionary = renderer._bursts.back()
		check(bool(shared.get("behind_fighters", false)), context + " routes the common hit bitmap")
		check(renderer._shine_behind_fighters, context + " routes the hit shine")
		if tick == BURIAL_CONTACT_TICKS.back():
			var layers: Array = actor.move.cast_vfx_layers
			check(layers.size() == 3 and layers[1].size == [630.0, 530.0] and layers[2].size == [660.0, 406.0]
				and int(layers[2].start) == 88 and int(layers[2].end) == 132, context + " preserves authored choreography")
	elif RANGED_SHEETS.has(actor.action):
		var expected: String = RANGED_SHEETS[actor.action]
		var tall_sheet := func(burst):
			return burst.kind == expected and bool(burst.get("behind_fighters", false)) == keep_body and burst.life > 28
		check(renderer.stage12_bursts.any(tall_sheet), context + " preserves the tall sheet clock")

func check_unrelated_hits(face: int) -> void:
	setup(CHAIN, face, CLOSE_GAP, false, true)
	var renderer = arena.plugins.vfx
	for move in ["bnb.j3", "bnb.j5"]:
		check(renderer.keeps_ice_hit_body("bnb", move, face * CLOSE_GAP), move + " protects near contact")
		check(not renderer.keeps_ice_hit_body("bnb", move, face * FAR_CHAIN_GAP), move + " preserves the distant flash")
	check(not renderer.keeps_ice_hit_body("bnb2", "bnb2.j3", face * CLOSE_GAP), "White Form normal stays out of burial routing")
	var target = arena.fighters[0]
	var hp: float = target.hp
	for t in 45:
		button("attack", t == 8, 1)
		arena.core_step(1)
		if target.hp < hp:
			check(not target.hit_flash_keep_body, "Dragon Duke keeps the usual body flash")
			check(not arena.plugins.vfx._bursts.back().get("behind_fighters", false), "Dragon Duke keeps the foreground hit layer")
			return
	check(false, "Dragon Duke lands the control hit")

func brake_variants(face: int) -> void:
	var forward := "right" if face > 0 else "left"
	var backward := "left" if face > 0 else "right"
	for speed in [0.7, 1.0, 1.25]:
		for lead in [8, 27, 49]:
			for cancel in ["", "attack", "jump", backward, forward]:
				setup(RUN, face, 1100.0, false, false)
				var f = arena.fighters[0]
				f.movement["ground_velocity_world"] = 13.68 * speed
				for i in lead:
					arena.core_step(1)
				var natural_idle: Dictionary = arena.actor_pose(f)
				# Start from distinct idle samples even when the natural stand loop restarted on cell 00.
				f.animation_step = lead
				var idle_before: Dictionary = arena.actor_pose(f)
				check(int(idle_before.get("cell", -1)) == lead / 6, "Samples a distinct starting idle cell")
				button(forward, true)
				for i in 23 + lead % 6:
					arena.core_step(1)
				button(forward, false)
				var seen := []
				var cancel_at: int = [1, 3, 5][[8, 27, 49].find(lead)]
				for elapsed in 7 if cancel.is_empty() else cancel_at + 2:
					if not cancel.is_empty() and elapsed == cancel_at:
						button(cancel, true)
					arena.core_step(1)
					var sample: Dictionary = arena.actor_pose(f)
					seen.append([sample.get("key", ""), sample.get("cell", -1), f.face])
				var label := "face=%d speed=%.2f natural_idle=%s seeded_idle=%s cancel=%s stop_tick=%d" % [face, speed,
					natural_idle.get("cell", -1), idle_before.get("cell", -1), cancel, cancel_at]
				var prefix: int = 6 if cancel.is_empty() else cancel_at
				for elapsed in prefix:
					check(seen[elapsed] == [STOP_KEY, 6 + elapsed, face], label + " follows brake cells in order")
				if cancel.is_empty():
					check(seen[6] == [IDLE_KEY, 0, face], label + " enters idle at cell 00")
				else:
					for row in seen.slice(cancel_at):
						check(row[0] != STOP_KEY or row[1] < 6 or row[1] >= 12,
							label + " cancels the remaining brake cells")
				print("BRAKE ", label, " ", JSON.stringify(seen))

func capture(path: String) -> void:
	arena.queue_redraw()
	arena.ui_router.queue_redraw()
	await RenderingServer.frame_post_draw
	check(root.get_texture().get_image().save_jpg(path, 0.94) == OK, "Save " + path)

func isolate(folder: String, tick: int, kind: String, target) -> void:
	var renderer = arena.plugins.vfx
	var labels := ["full", "off", "no-body-flash", "no-ranged-sheet", "no-break-sheet",
		"no-freeze", "no-shatter", "no-ice-impact", "no-shared", "no-screen-flash"]
	for label in labels:
		var stage12: Array[Dictionary] = renderer.stage12_bursts.duplicate()
		var shared: Array = renderer._bursts.duplicate()
		var pris := int(target.ext.get("frozen_ticks", 0))
		var flash: int = target.hit_flash_ticks
		var tint: int = target.tint_frames
		var screen_flash: float = arena.flash_alpha
		var shine: float = renderer._shine_alpha
		var layers: Array = arena.fighters[0].move.get("cast_vfx_layers", [])
		match label:
			"off": arena.suppress_vfx = true
			"no-body-flash":
				target.tint_frames = 0
				target.hit_flash_ticks = 0
			"no-ranged-sheet":
				if kind != CHAIN: continue
				renderer.stage12_bursts = stage12.filter(func(b): return b.kind not in ["bnb_ranged_j3", "bnb_ranged_j5"])
			"no-break-sheet":
				if kind != ULT: continue
				arena.fighters[0].move.cast_vfx_layers = layers.filter(func(layer): return not layer.get("front", false))
			"no-freeze":
				renderer.stage12_bursts = stage12.filter(func(b): return b.kind != "freeze")
				target.ext.erase("frozen_ticks")
			"no-shatter": renderer.stage12_bursts = stage12.filter(func(b): return b.kind != "shatter")
			"no-ice-impact": renderer.stage12_bursts = stage12.filter(func(b): return b.kind != "ice_impact")
			"no-shared": renderer._bursts.clear()
			"no-screen-flash":
				arena.flash_alpha = 0.0
				renderer._shine_alpha = 0.0
		await capture(folder.path_join("%03d-%s.jpg" % [tick, label]))
		arena.suppress_vfx = false
		renderer.stage12_bursts = stage12
		renderer._bursts = shared
		if pris > 0: target.ext["frozen_ticks"] = pris
		target.hit_flash_ticks = flash
		target.tint_frames = tint
		arena.flash_alpha = screen_flash
		renderer._shine_alpha = shine
		if kind == ULT: arena.fighters[0].move.cast_vfx_layers = layers
