extends SceneTree

const Theater = preload("res://scripts/battle/combat_theater.gd")
const Vfx = preload("res://scripts/battle/vfx_renderer.gd")
const LONG_TITLE := "【杀招 · 万我第一式 · 大手印】"

var arena
var failures := 0

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	arena = load("res://main.tscn").instantiate()
	root.add_child(arena)
	arena.set_physics_process(false)
	arena.diagnostic_mode = true
	arena.mode = 1
	check_shunpo()
	check_tactical_shunpo()
	check_launch_chase()
	check_atlases()
	check_banner()
	for failure in preload("res://tools/qa-directional.gd").new().run(arena):
		expect(false, failure)
	var args := OS.get_cmdline_user_args()
	if not args.is_empty():
		await capture(args[0])
	for player in arena.impact_audio.voices + arena.impact_audio.speech + [arena.impact_audio.bgm_player]:
		player.stop()
	arena.queue_free()
	await process_frame
	if not args.is_empty():
		await create_timer(0.15).timeout
	if failures == 0:
		print("STAGE5D_ENGINE_PASS")
	quit(int(failures > 0))

func expect(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)

func press(taps: Dictionary, held: Dictionary = {}) -> void:
	arena.taps = [taps, {}]
	arena.held = [held, {}]
	arena.core_step(1)

func check_shunpo() -> void:
	for face in [1, -1]:
		var pair: Array = arena.core_setup(1000)
		var fighter = pair[0]
		fighter.x = 1400.0
		pair[1].x = 2300.0
		var origin := float(fighter.x)
		press({"dash": true}, {"right" if face > 0 else "left": true})
		var vfx = arena.plugins.vfx
		expect(fighter.dash_remaining > 1 and not fighter.dash_cancel_open(), "Shunpo stays locked during travel")
		expect(vfx._shunpo_flashes.size() == 1 and not vfx._shunpo_flashes[0].arrival
			and is_equal_approx(vfx._shunpo_flashes[0].point.x, origin), "Departure flash uses the origin")
		var ghosts: Array = vfx._shunpo_ghosts
		expect(ghosts.size() == 3, "Shunpo must produce exactly three sampled silhouettes")
		var sample: Dictionary = arena.actor_pose(fighter)
		for i in ghosts.size():
			var ghost: Dictionary = ghosts[i]
			expect(ghost.sample.texture == sample.texture and ghost.sample.render_scale == sample.render_scale,
				"Shunpo ghost must reuse the active fighter texture and scale")
			expect(ghost.face == face and is_equal_approx(ghost.p.x, origin + 120.0 * float(face * (i + 1))),
				"Shunpo ghost must follow the actual dash vector and facing")
			expect(is_equal_approx(ghost.alpha, [0.55, 0.32, 0.15][i]), "Shunpo starting opacity")
		expect(not arena.specials.any(func(effect): return effect.style == "afterimage"), "Duplicate legacy Shunpo ghosts")
		for tick in range(1, 11):
			press({})
			expect(vfx._shunpo_ghosts.size() == (3 if tick < 10 else 0), "Shunpo lifetime at tick %d" % tick)
			if fighter.dash_remaining == 1:
				var arrival: Array = vfx._shunpo_flashes.filter(func(flash): return flash.arrival)
				expect(arrival.size() == 1 and arrival[0].point.is_equal_approx(Vector2(fighter.x, fighter.y)),
					"Arrival flash uses the landed position")
		expect(vfx._shunpo_flashes.is_empty(), "Shunpo flashes expire")
		expect(is_equal_approx(float(fighter.x) - origin, float(face) * 480.0), "Shunpo distance changed")
	print("STAGE5D_SHUNPO three real sprites / 10 ticks / 480 px, both directions")

func check_tactical_shunpo() -> void:
	for route in [
		{"distance": 130.0, "modifier": {}, "offset": 78.0, "face": -1, "follow": "砍1"},
		{"distance": 520.0, "modifier": {}, "offset": -58.0, "face": 1, "follow": "招1"},
		{"distance": 250.0, "modifier": {"down": true}, "offset": 135.0, "face": -1, "follow": "砍1"},
	]:
		var pair: Array = arena.core_setup(route.distance)
		var a = pair[0]
		var b = pair[1]
		var target: float = b.x + route.offset
		press({"dash": true}, route.modifier)
		press({})
		press({})
		expect(a.dash_remaining == 1 and a.dash_cancel_open() and a.face == route.face and is_equal_approx(a.x, target),
			"Tactical shunpo landing at %s" % route.offset)
		press({"skill" if route.follow == "招1" else "attack": true})
		expect(a.action == route.follow and is_equal_approx(a.x, target) and a.face == route.face,
			"Ground shunpo cancels immediately into %s" % route.follow)

	for chase in ["up", "combo", "contact"]:
		var pair: Array = arena.core_setup(220)
		var a = pair[0]
		var b = pair[1]
		b.y = -140.0
		a.combo = int(chase == "combo")
		a.combo_time = a.combo * 30
		a.move_clean_contact = chase == "contact"
		var target := Vector2(b.x - 52.0, b.y + 8.0)
		press({"dash": true}, {"up": true} if chase == "up" else {})
		press({})
		press({})
		expect(a.dash_remaining == 1 and a.air_chain and a.face == 1 and is_equal_approx(a.vy, -5.5)
			and Vector2(a.x, a.y).is_equal_approx(target), "Aerial chase using " + chase)
		press({"attack": true})
		expect(a.action == "跳砍" and is_equal_approx(a.x, target.x), "Aerial chase cancels to jump attack")

	var pair: Array = arena.core_setup(200)
	var a = pair[0]
	var b = pair[1]
	a.play("被打")
	a.stun = 25
	a.qi = 100.0
	var target: float = b.x - b.face * 96.0
	var arrival_face: int = b.face
	press({"dash": true})
	press({})
	press({})
	expect(a.stun == 0 and a.qi == 0.0 and a.face == arrival_face and is_equal_approx(a.x, target),
		"100 Qi substitution lands behind the attacker")
	print("STAGE5D_TACTICAL_SHUNPO cross-up, point blank, air chase, substitution and arrival cancels")

func check_launch_chase() -> void:
	var pair: Array = arena.core_setup(100)
	var attacker = pair[0]
	var defender = pair[1]
	expect(attacker.act("砍6"), "Could not start launch finisher")
	for tick in 24:
		press({})
		if defender.action == "击飞":
			break
	expect(defender.action == "击飞" and defender.y < 0.0 and attacker.combo == 1,
		"Finisher must launch on clean contact before pursuit")
	# The first actionable tick after hitstop must accept the dash input.
	while arena.freeze_ticks > 0:
		press({})
	press({"dash": true})
	expect(attacker.action == "瞬步" and attacker.air_chain, "Dash did not cancel the launch on contact")
	for tick in 8:
		if attacker.dash_cancel_open():
			break
		press({})
	expect(attacker.dash_cancel_open() and absf(attacker.x - defender.x) < 80.0
		and absf(attacker.y - defender.y) < 32.0, "Air chase did not arrive within striking distance")
	press({"attack": true})
	expect(attacker.action == "跳砍", "Air chase did not cancel into jump attack")
	for tick in 24:
		if attacker.combo >= 2:
			break
		press({})
	expect(attacker.combo == 2, "Jump attack did not extend the launch combo")
	if attacker.combo == 2:
		print("STAGE5D_LAUNCH_CHASE combo=2")

func check_atlases() -> void:
	var vfx = arena.plugins.vfx
	vfx._atlases = arena.pixel_atlases
	var registered_fy2: Array = arena.pixel_atlases.get("stage5c/E-cutin-fy2-hq", [])
	var expected_fy2: Array = arena.pixel_atlases.get("stage5c/E-cutin-fy-hq", []) if registered_fy2.is_empty() else registered_fy2
	expect(not expected_fy2.is_empty() and vfx._cutin_frames("E-cutin-fy2-hq") == expected_fy2, "FY2 atlas selection and FY fallback")
	var count := 0
	for profile in ["lg2", "lg3"]:
		arena.chosen = [1, 0]
		var fighter = arena.core_setup(500)[0]
		arena.battle_qa.test_profile(fighter, profile)
		for segment in range(2, 6):
			expect(fighter.act("砍%d" % segment, -1.0, true), "Could not set attack segment")
			fighter.normal_previous = "砍%d" % (segment - 1)
			fighter.elapsed = 0
			var key := "E-%s-link%d%d" % [profile, segment - 1, segment]
			expect(arena.stage5c_atlases.has(key), "Missing manifest entry: " + key)
			var strike_key := "E-%s-j%d" % [profile, segment]
			var prefer_strike: bool = arena.stage5c_atlases.get(strike_key, {}).get("prefer_strike", false)
			var marks: Array = arena.stage5c_loaded.get(key, [])
			var sample: Dictionary = arena.actor_pose(fighter)
			if prefer_strike:
				expect(marks.size() == 16, "Dedicated link must retain all 16 landmarks: " + key)
				for cell in marks.size():
					expect(marks[cell] is Dictionary and int(marks[cell].get("index", -1)) == cell,
						"Dedicated link missing landmark at cell %d: %s" % [cell, key])
				expect(sample.get("key", "") == "stage5c/" + strike_key, "Preferred strike did not win: " + strike_key)
			elif arena.stage5c_loaded.has(key):
				expect(sample.get("key", "") == "stage5c/" + key, "Registered dedicated link did not win: " + key)
			else:
				var fallback := "stage5c/" + strike_key
				expect(sample.get("key", "") == fallback, "%s should use %s, found %s" % [key, fallback, sample.get("key", "")])
			count += int(arena.stage5c_loaded.has(key))
	print("STAGE5D_ATLASES dedicated links loaded=", count, "/8, FY2 loaded=", not registered_fy2.is_empty())

func check_banner() -> void:
	expect(Theater.SLASH_Z == 90 and Vfx.PORTRAIT_Z == 91 and Theater.BANNER_Z == 92, "Cut-in z order")
	arena.chosen = [0, 1]
	var fighter = arena.core_setup(340)[0]
	check_title_layout(LONG_TITLE, 2)
	for profile in ["fy", "fy2", "lg", "lg2", "lg3"]:
		arena.battle_qa.test_profile(fighter, profile)
		for slot in ["必杀", "上必杀", "空中必杀", "超必杀"]:
			var title := Theater.format_banner(str(fighter.moves.get(slot, {}).get("name", "")))
			if not title.is_empty():
				check_title_layout(title, 2 if slot == "超必杀" else 1)
		var key := Theater.cutin_key_for("p1:" + profile)
		var expected := "E-cutin-%s-hq" % ("lg" if profile.begins_with("lg") else profile)
		expect(key == expected, "Cut-in routing for " + profile)
	press({"super": true}, {"down": true})
	expect(arena.theater_state.get("tier", 0) == 2 and not str(arena.theater_state.get("cutin_key", "")).is_empty(),
		"Cut-in not reached by the SI input path")
	print("STAGE5D_CUTIN_PASS z=90/91/92, 480/800/1280 px, centered glyph bounds with outline")

func check_title_layout(title: String, tier: int) -> void:
	var font: Font = arena.titlefont
	for width in [480.0, 800.0, 1280.0]:
		var viewport := Rect2(7.0, 11.0, width, 600.0)
		for slide in [0.0, 0.5, 1.0]:
			var layout := Theater.banner_layout(viewport, font, title, tier, slide)
			var band: Rect2 = layout.rect
			var advance: float = layout.text_width
			var baseline: Vector2 = layout.baseline
			var size: int = layout.font_size
			var bounds := Rect2(baseline - Vector2(5.0, font.get_ascent(size) + 5.0),
				Vector2(advance + 10.0, font.get_height(size) + 10.0))
			expect(viewport.encloses(band) and band.encloses(bounds)
				and band.size.x >= advance + 96.0 and is_equal_approx(band.get_center().x, viewport.get_center().x),
				"Cut-in title or outline would clip: " + title)

func capture(folder: String) -> void:
	DirAccess.make_dir_recursive_absolute(folder)
	arena.chosen = [0, 1]
	arena.core_setup(550)
	press({"dash": true}, {"right": true})
	for tick in 2:
		press({})
	await save_frame(folder.path_join("01-shunpo.png"))
	for profile in ["fy", "fy2", "lg"]:
		arena.chosen = [1, 0] if profile == "lg" else [0, 1]
		var pair: Array = arena.core_setup(300)
		arena.battle_qa.test_profile(pair[0], profile)
		press({"super": true}, {"down": true})
		for tick in 16:
			press({})
		await save_frame(folder.path_join("cutin-" + profile + ".png"))
		if profile == "fy":
			arena.theater_state.dim_alpha = 0.0
			await save_frame(folder.path_join("cutin-fy-no-dim.png"))

func save_frame(path: String) -> void:
	arena.queue_redraw()
	await process_frame
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	expect(image != null and image.save_png(path) == OK, "Could not save screenshot: " + path)
