extends SceneTree

const PROOF_DIR := "res://handoff/S11/visual-proof/raw/"
var arena
var capture := false
var passed := 0
var failures := 0

func _initialize() -> void:
	call_deferred("run")

func check(condition: bool, label: String) -> void:
	print("%s %s" % ["PASS" if condition else "FAIL", label])
	if condition:
		passed += 1
	else:
		failures += 1

func key(code: int, down := true) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.pressed = down
	arena._input(event)

func tap(code: int) -> void:
	key(code)
	key(code, false)

func step(count: int) -> void:
	for _i in count:
		arena.advance_match()

func frame(name: String) -> Image:
	if not capture:
		return null
	arena.render_interp_alpha = 1.0
	arena.queue_redraw()
	arena.ui_router.queue_redraw()
	await process_frame
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	if img == null or img.is_empty() or img.save_png(PROOF_DIR + name + ".png") != OK:
		check(false, name + " OpenGL capture")
	return img

func check_viewport(physical: Vector2i, logical: Vector2, mode: int) -> void:
	var vp: Vector2 = arena.get_viewport_rect().size
	var transform: Transform2D = root.get_stretch_transform()
	var router = arena.ui_router
	check(vp.distance_to(logical) <= 7.0 and root.size == physical, "render dimensions %s logical=%s window_mode=%s" % [physical, vp, mode])
	check(router.overlay_root.size == vp and router.hud_root.size == vp and router.overlay_backdrop.size == vp, "overlay and HUD reach all viewport edges")
	print("STRETCH ", transform)
	check(is_equal_approx(transform.x.length() * arena.screen_pixel_aspect().x, transform.y.length()) and (vp * transform.x.length()).distance_to(Vector2(physical)) < 3.0 and transform.origin.length() < 1.0, "equal axis scale and zero letterbox transform")

func selection_and_escape(prefix: String) -> void:
	arena.dispatch("pvp")
	tap(KEY_J)
	check(arena.view == "select" and arena.ui_router.select_view.phases[0] == 1, "1P hero locks into assist")
	tap(KEY_K)
	check(arena.view == "select" and arena.ui_router.select_view.phases[0] == 0, "K backs up one selection step")
	tap(KEY_ESCAPE)
	check(arena.view == "title", "Esc from unlocked lobby returns to title")
	arena.dispatch("pvp")
	tap(KEY_J)
	await frame(prefix + "_esc_before")
	tap(KEY_ESCAPE)
	check(arena.view == "title" and arena.menu.size() == 4 and arena.menu[0][2] == "cpu" and arena.ui_router.overlay_root.visible and arena.ui_router.overlay_canvas.visible, "Esc from assist immediately restores title and menu")
	await frame(prefix + "_esc_after")
	await frame(prefix + "_esc_following")
	arena.dispatch("pvp")
	tap(KEY_J)
	tap(KEY_J)
	tap(KEY_1)
	tap(KEY_1)
	tap(KEY_RIGHT)
	tap(KEY_RIGHT)
	check(arena.stages[arena.selected_stage].id == "zhenyang_feige", "dual ready lobby selects Feige with arrow keys")
	await frame(prefix + "_select")
	tap(KEY_ESCAPE)
	check(arena.view == "title" and arena.menu[0][2] == "cpu", "Esc from both-ready restores title in one event")

func run() -> void:
	capture = "--capture" in OS.get_cmdline_user_args()
	var sandbox := OS.get_environment("APPDATA").replace("\\", "/")
	check(OS.get_user_data_dir().begins_with(sandbox), "user data is under the temporary APPDATA")
	if capture:
		if DisplayServer.get_name() == "headless":
			quit(1)
			return
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(PROOF_DIR))
	arena = load("res://main.tscn").instantiate()
	root.add_child(arena)
	arena.set_physics_process(false)
	arena.diagnostic_mode = true
	arena.stage_motion = false
	arena.mix[1] = 0
	if not capture:
		root.size = Vector2i(800, 600)
		arena.go("settings")
		var mouse := InputEventMouseButton.new()
		mouse.button_index = MOUSE_BUTTON_LEFT
		mouse.position = Vector2(638, 183)
		mouse.pressed = true
		arena._input(mouse)
		mouse.pressed = false
		arena._input(mouse)
		check(arena.mix[0] == 62, "800×600 Stage 4 quick-mixer coordinate")
		arena.go("title")
	check(arena.bindings[0][arena.KEYS.find("attack")] == KEY_J and not arena.display_ctrl.integer_scale, "default J attack and fractional expansion")
	if capture:
		var desktop := DisplayServer.screen_get_size()
		print("DESKTOP ", desktop, " active_renderer=", RenderingServer.get_current_rendering_method())
		for size in [Vector2i(1920, 1080), Vector2i(2560, 1600)]:
			if "--native-only" in OS.get_cmdline_user_args() and desktop != size:
				continue
			if desktop == size:
				tap(KEY_F11)
			else:
				root.mode = Window.MODE_WINDOWED
				root.borderless = true
				root.size = size
			await process_frame
			await process_frame
			var prefix := "%dx%d" % [size.x, size.y]
			check_viewport(size, Vector2(600.0 * size.aspect(), 600.0), root.mode)
			arena.go("title")
			await frame(prefix + "_title")
			await selection_and_escape(prefix)
			arena.begin_match()
			arena.round_intro_ticks = 0
			await frame(prefix + "_hud")
			arena.selected_stage = 0
	else:
		await selection_and_escape("headless")
	arena.selected_stage = 2
	arena.begin_match()
	await platform_checks()
	print("STAGE11_QA passed=%d failures=%d" % [passed, failures])
	var exit_code := int(failures > 0)
	arena.free()
	await process_frame
	quit(exit_code)

func platform_checks() -> void:
	arena.round_intro_ticks = 0
	var a = arena.fighters[0]
	var b = arena.fighters[1]
	var surface: Dictionary = arena.stage_data.platforms[0]
	var plane: float = surface.y_offset
	var center: float = (float(surface.x_min) + float(surface.x_max)) * 0.5
	a.x = center - 100.0
	b.x = center + 190.0
	step(2)
	tap(KEY_K)
	var crossed := false
	var landed := false
	var apex := 0.0
	for i in 90:
		step(1)
		apex = minf(apex, a.y)
		if not crossed and a.y < plane and a.vy < 0.0:
			crossed = true
			await frame("platform_01_pass_up")
		if a.y == plane and not a.is_airborne():
			landed = true
			break
	check(crossed and landed, "jump passes upward through deck and lands at y=-152")
	if not landed:
		print("jump apex ", apex, " final ", a.x, " ", a.y, " ", a.vy, " ", a.action)
		return
	await frame("platform_02_land")
	var before: float = a.x
	key(KEY_D)
	step(5)
	key(KEY_D, false)
	check(a.x > before and a.y == plane and not a.is_airborne(), "movement preserves upper support")
	tap(KEY_2)
	step(70)
	check(not b.is_airborne() and b.y == plane, "main-row 2 jumps P2 onto the deck")
	b.x = a.x + 95.0
	var target_hp: float = b.hp
	tap(KEY_J)
	step(3)
	check(a.is_normal_slot(a.action) and a.y == plane, "J starts a grounded normal on the platform")
	step(6)
	check(b.hp < target_hp and b.y == plane, "upper normal hits a second grounded fighter")
	await frame("platform_03_normal")
	step(60)
	b.x = a.x + 95.0
	var guard_before: float = a.guard_meter
	key(KEY_S)
	step(4)
	tap(KEY_1)
	step(9)
	check(a.guard_meter < guard_before and a.y == plane and a.platform_drop_ticks == 0, "S blocks a real upper-deck hit without dropping")
	await frame("platform_04_guard")
	step(20)
	tap(KEY_K)
	step(1)
	check(a.y > plane and a.y < 0.0 and a.platform_drop_ticks > 0, "S+K detaches and enables drop-through countdown")
	key(KEY_S, false)
	step(8)
	await frame("platform_05_drop")
	step(45)
	check(a.y == 0.0 and not a.is_airborne(), "drop-through lands on the floor")
	a.x = float(surface.x_max) - 16.0
	b.x = float(surface.x_min) + 150.0
	b.y = 0.0
	b.support_platform = {}
	tap(KEY_K)
	step(80)
	var edge_landed: bool = a.y == plane and not a.is_airborne()
	key(KEY_D)
	step(30)
	key(KEY_D, false)
	step(45)
	check(edge_landed and a.x > float(surface.x_max) and a.y == 0.0, "walking off lip falls naturally")
	a.x = center - 90.0
	b.x = center + 110.0
	tap(KEY_K)
	step(70)
	await frame("platform_06_levels")
	check(a.y == plane and b.y == 0.0, "both elevations visible in live combat")
	arena.mode = 0
	var climbed := false
	for i in 180:
		step(1)
		if not b.is_airborne() and b.y == plane:
			climbed = true
			break
	check(climbed, "CPU reads upper opponent elevation and lands on deck")
	arena.mode = 1
	arena.new_round()
	arena.round_intro_ticks = 0
	a = arena.fighters[0]
	b = arena.fighters[1]
	a.x = center - 48.0
	b.x = center + 48.0
	tap(KEY_K)
	tap(KEY_2)
	step(70)
	for i in 260:
		tap(KEY_J)
		step(1)
		if a.normal_hits == 63:
			break
	check(a.normal_hits == 63 and a.y == plane, "all six grounded normals connect from the upper deck")
