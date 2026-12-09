extends SceneTree

const ASSETS := "res://assets/portraits/feng_jiuge/"
const REVIEWED_ART := {
	"feng_jiuge_avatar_128.png": "8fa1917ba05423105ddf35d72c63fee4d48ee0d68de8d735cfbbbadced440967",
	"feng_jiuge_idle_stance_256.png": "2eaeddaf022993c011238ad6ecec611dfa057df85ccd63adc5369684625b0923",
	"feng_jiuge_portrait_512.png": "10ac1ea023e2cb5dd3467b7f9cb19af5070d663f23b15c812f12f8ed198b990f",
}
var arena
var selection
var failures := 0
var capture_dir := ""

func _initialize() -> void:
	call_deferred("run")

func expect(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		push_error("STAGE10 " + label)

func key(code: int, shift := false, physical := 0) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = physical
	event.shift_pressed = shift
	event.pressed = true
	arena._input(event)
	event.pressed = false
	arena._input(event)

func mouse(rect: Rect2, click: bool) -> void:
	if click:
		var button := InputEventMouseButton.new()
		button.button_index = MOUSE_BUTTON_LEFT
		button.pressed = true
		button.position = rect.get_center()
		arena._input(button)
	else:
		var motion := InputEventMouseMotion.new()
		motion.position = rect.get_center()
		arena._input(motion)

func pad(side: int, code: int) -> void:
	var event := InputEventJoypadButton.new()
	event.device = side
	event.button_index = code
	event.pressed = true
	arena._input(event)

func screenshot(name: String) -> void:
	if capture_dir.is_empty():
		return
	arena.queue_redraw()
	arena.ui_router.queue_redraw()
	await process_frame
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	expect(img != null and img.get_size() == Vector2i(1600, 1200), name + " viewport 1600x1200")
	if img != null:
		expect(img.save_png(capture_dir.path_join(name + ".png")) == OK, name + " PNG")

func run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--capture="):
			capture_dir = arg.trim_prefix("--capture=")
	if not capture_dir.is_empty() and DisplayServer.get_name() == "headless":
		expect(false, "capture requires OpenGL display")
		quit(1)
		return
	root.size = Vector2i(1600, 1200)
	arena = load("res://main.tscn").instantiate()
	arena.settings_store.set_base_dir("user://_qa_stage10/")
	root.add_child(arena)
	arena.set_physics_process(false)
	arena.diagnostic_mode = true
	arena.stage_motion = false
	arena.mix[1] = 0
	selection = arena.ui_router.select_view
	await selection_checks()
	asset_checks()
	for profile in ["lg", "fy"]:
		await defense_check(profile)
	print("STAGE10_BVN_CANON_%s failures=%d" % ["PASS" if failures == 0 else "FAIL", failures])
	quit(int(failures != 0))

func selection_checks() -> void:
	arena.select_heroes = [0, 1]
	arena.dispatch("pvp")
	expect(arena.menu.size() >= 24 and selection.cursors == [0, 1], "24-slot layout and defaults")
	var locked: Rect2 = arena.menu[5][1]
	expect(str(arena.menu[5][2]).begins_with("locked"), "empty sealed slot")
	mouse(locked, false)
	mouse(locked, true)
	expect(selection.cursors == [0, 1] and selection.phases == [0, 0], "hover/click leaves both sides on valid slots")
	await screenshot("02_bvn_24slot_select_1p_2p_cursors")
	for i in 50:
		key(KEY_D)
		expect(selection.cursors == [1, 1], "D moves only P1")
		key(KEY_DOWN)
		expect(selection.cursors == [1, 7], "down moves only P2")
		key(KEY_S)
		expect(selection.cursors == [7, 7], "S moves only P1")
		key(KEY_UP)
		key(KEY_W)
		expect(selection.cursors == [1, 1], "both vertical paths skip empty rows")
		key(KEY_A)
		key(KEY_LEFT)
		expect(selection.cursors == [0, 0], "both horizontal paths")
		key(KEY_RIGHT)
		expect(selection.cursors == [0, 1], "P2 recovers independently")
	var p1_hold := InputEventKey.new()
	p1_hold.keycode = KEY_D
	p1_hold.pressed = true
	var p2_hold := InputEventKey.new()
	p2_hold.keycode = KEY_DOWN
	p2_hold.pressed = true
	arena._input(p1_hold)
	arena._input(p2_hold)
	var roster_size: int = arena.ui_router.get_roster().size()
	var rightmost := 2 if roster_size >= 3 else 1
	var separate := true
	for frame in 3600:
		arena.ui_router.step_ui(1.0 / 60.0)
		separate = separate and selection.cursors[0] in [1, rightmost] and selection.cursors[1] == 7
	expect(separate and selection.cursors[0] == rightmost, "both held directions resolve independently for 60 simulated seconds")
	p1_hold.pressed = false
	p2_hold.pressed = false
	arena._input(p1_hold)
	arena._input(p2_hold)
	key(KEY_UP)
	if rightmost > 1:
		key(KEY_A)
	key(KEY_D, true)
	expect(selection.form_preview[0] == 1 and selection.cursors[0] == 1, "form preview stays in cell")
	await screenshot("select-shared")
	var default_basic: int = arena.input_bindings.keyboard_bindings[0][4]
	expect(default_basic == KEY_J, "default combat attack remains J")
	arena.input_bindings.keyboard_bindings[0][4] = KEY_H
	key(KEY_J)
	arena.input_bindings.keyboard_bindings[0][4] = default_basic
	expect(arena.select_heroes[0] == 1 and selection.phases == [1, 0], "J locks base fighter")
	await screenshot("select-single-lock")
	key(KEY_LEFT)
	key(KEY_1)
	expect(arena.select_heroes[1] == 0 and selection.phases == [1, 1], "top-row 1 locks only P2")
	key(KEY_KP_2)
	key(KEY_RIGHT)
	key(KEY_END, false, KEY_KP_1)
	expect(arena.select_heroes[1] == 1 and selection.phases == [1, 1], "physical KP1 accepted with alternate logical code")
	key(KEY_KP_2)
	key(KEY_LEFT)
	key(KEY_KP_1)
	expect(arena.select_heroes[1] == 0 and selection.phases == [1, 1], "KP1 locks only P2")
	key(KEY_K)
	expect(selection.phases == [0, 1], "K cancels one 1P phase")
	key(KEY_J)
	key(KEY_J)
	key(KEY_KP_1)
	expect(selection.both_ready(), "both players ready independently")
	key(KEY_K)
	expect(selection.phases == [1, 2], "K steps back to P1 assist")
	key(KEY_KP_2)
	expect(selection.phases == [1, 1], "KP2 steps back to P2 assist")
	key(KEY_ESCAPE)
	expect(arena.view == "title" and arena.menu[0][2] == "cpu", "Esc restores complete title")
	arena.select_heroes = [0, 1]
	arena.dispatch("pvp")
	pad(0, JOY_BUTTON_DPAD_RIGHT)
	pad(1, JOY_BUTTON_DPAD_DOWN)
	expect(selection.cursors == [1, 7], "two controllers use separate seats")
	pad(0, JOY_BUTTON_A)
	pad(1, JOY_BUTTON_A)
	expect(selection.phases == [1, 1], "two controller confirmations")
	arena.select_heroes = [0, 1]
	arena.dispatch("cpu")
	key(KEY_J)
	key(KEY_J)
	key(KEY_A)
	key(KEY_J)
	expect(selection.phases == [2, 1] and arena.select_heroes[1] == 0 and arena.mode == 0, "CPU seat delegated to 1P")
	arena.dispatch("cpu")
	key(KEY_RIGHT)
	key(KEY_1)
	key(KEY_J)
	key(KEY_J)
	key(KEY_J)
	expect(selection.phases == [2, 1] and arena.mode == 0, "P2 seat uses one input owner and keeps CPU mode")
	arena.select_heroes = [0, 1]
	arena.dispatch("training")
	key(KEY_J)
	key(KEY_J)
	key(KEY_DOWN)
	key(KEY_KP_1)
	expect(selection.phases == [2, 1] and arena.select_heroes[1] == roster_size, "training P2 can confirm random")
	arena.dispatch("pvp")
	arena.select_heroes = [roster_size, 1]
	arena.round_config["wins"] = 2
	arena.held[0]["attack"] = true
	arena.taps[0]["attack"] = true
	arena.begin_match()
	expect(arena.held[0].is_empty() and arena.taps[0].is_empty(), "match entry clears selection input")
	var resolved: Array = arena.chosen.duplicate()
	expect(resolved[0] in range(roster_size) and arena.select_heroes[0] == roster_size, "random remains unresolved until match entry")
	for winner in [0, 1]:
		arena.round_winner = winner
		arena.round_wins[winner] += 1
		arena.settle_round()
		expect(arena.chosen == resolved, "random choice persists into next round")
	expect(arena.round_index == 3, "three rounds checked")

func asset_checks() -> void:
	var files := {"feng_jiuge_portrait_512.png": 512, "feng_jiuge_avatar_128.png": 128, "feng_jiuge_idle_stance_256.png": 256}
	for file: String in files:
		expect(FileAccess.get_sha256(ASSETS.path_join(file)) == REVIEWED_ART.get(file), file + " matches inspected watermark-free artwork")
		var texture := load(ASSETS.path_join(file)) as Texture2D
		var img := texture.get_image() if texture != null else null
		if img == null or img.is_empty():
			expect(false, file + " loaded")
			continue
		expect(img.get_size() == Vector2i(files[file], files[file]), file + " dimensions")
		expect(img.get_format() == Image.FORMAT_RGBA8 and img.detect_alpha() != Image.ALPHA_NONE, file + " RGBA alpha")
		var rect := img.get_used_rect()
		if int(files[file]) == 256:
			expect(rect.end.y == 216 and rect.size.y == 176, "stance feet y216 and height 176")
			expect(not img.get_pixel(0, 0).a > 0.0 and img.get_pixel(0, 255).a == 0.0, "stance margins free of overlays")

func defense_check(profile: String) -> void:
	arena.chosen = [1 if profile == "lg" else 0, 0 if profile == "lg" else 1]
	arena.arcade_match = false
	arena.round_index = 1
	var pair: Array = arena.core_setup(90)
	arena.round_intro_ticks = 0
	frame_pair(pair)
	var defender = pair[0]
	var attacker = pair[1]
	var fx = arena.plugins.vfx
	var parry := "dragon_scale_qi_wall" if profile == "lg" else "reverse_flow_water_veil"
	var guard := "dragon_qi_barrier" if profile == "lg" else "river_water_veil"
	expect(fx.defense_style(profile).get("parry_style") == parry and fx.defense_style(profile).get("guard_style") == guard, profile + " manifest defense paths")
	defender.play("防御")
	expect(defender.action == "防御", profile + " actual guard state")
	await screenshot(profile + "-guard")
	var guard_before: float = defender.guard_meter
	arena.strike_hit(attacker, defender, {"power": 18.0, "hitType": 1, "slot": "砍1"})
	expect(defender.guard_meter < guard_before, profile + " actual guard consumes meter")
	arena.core_step(1)
	await screenshot(profile + "-guard-impact")
	pair = arena.core_setup(90)
	frame_pair(pair)
	defender = pair[0]
	attacker = pair[1]
	fx = arena.plugins.vfx
	defender.play("站立")
	defender.lg_analyze_cd = 480
	var window: Vector2i = defender.parry_window()
	arena.test_keys(0, ["down", "skill"])
	defender.elapsed = window.x if profile == "lg" else window.x - 1
	defender.begin_combat_tick()
	var old: int = defender.parry_count
	arena.strike_hit(attacker, defender, {"power": 34.0, "hitType": 1, "slot": "砍1"})
	arena.core_step(1)
	expect(defender.parry_count > old, profile + " actual combat parry")
	var has_event := false
	for event: Dictionary in fx._events:
		if event.get("kind") == "canon_parry":
			has_event = event["defense"].get("parry_style") == parry
	expect(has_event, profile + " rendered event carries canonical style")
	await screenshot(profile + "-parry-start")
	fx.step(2)
	fx.step(3)
	fx.step(4)
	fx.step(5)
	fx.step(6)
	await screenshot(profile + "-parry-release")
	if profile == "lg":
		pair = arena.core_setup(90)
		frame_pair(pair)
		defender = pair[0]
		attacker = pair[1]
		defender.play("防御")
		defender.guard_meter = 1.0
		arena.strike_hit(attacker, defender, {"power": 90.0, "hitType": 1, "slot": "砍1"})
		expect(defender.guard_meter <= 0.0 and defender.stun > 0, "Dragon actual guard break")
		arena.core_step(1)
		fx.step(6)
		await screenshot("lg-guard-break")

func frame_pair(pair: Array) -> void:
	arena.camera = (pair[0].x + pair[1].x) * 0.5
	arena.zoom_factor = 1.08
	for fighter in pair:
		fighter.prev_x = fighter.x
		fighter.prev_y = fighter.y
