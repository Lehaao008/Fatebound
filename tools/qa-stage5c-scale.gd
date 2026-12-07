extends SceneTree

const PROFILES := ["fy", "fy2", "lg", "lg2", "lg3"]
const CORE_ACTIONS := ["站立", "跳", "被打", "砍1", "砍2", "砍3", "砍4", "砍5", "砍6"]
const EXTRA_ACTIONS := ["击飞", "瞬步", "防御", "跳砍", "砍技1", "砍技2", "背身"]
const ALPHA_CUTOFF := 32.0 / 255.0

var _opaque_heights: Dictionary = {}
var _failures := 0

func _initialize():
	call_deferred("run")

func run():
	var arena = load("res://main.tscn").instantiate()
	root.add_child(arena)
	arena.set_physics_process(false)
	arena.mode = 1
	arena.diagnostic_mode = true
	var core_passed := 0
	var extra_passed := 0
	for profile in PROFILES:
		arena.chosen = [0 if profile.begins_with("fy") else 1, 0]
		var f = arena.core_setup(500)[0]
		arena.battle_qa.test_profile(f, profile)
		var baseline := 0.0
		for slot in CORE_ACTIONS + EXTRA_ACTIONS:
			var core: bool = slot in CORE_ACTIONS
			var tolerance := 0.05 if core else 0.08
			var failures_before := _failures
			f.y = -120.0 if slot in ["跳", "击飞", "跳砍"] else 0.0
			f.stun = 12 if slot in ["被打", "击飞"] else 0
			f.play(slot)
			var frames := 80 if slot == "站立" else int(f.move.get("frames", 0))
			if frames <= 0: frames = 18
			var samples: Dictionary = {}
			var native_frames: Dictionary = {}
			var atlas_scales: Dictionary = {}
			for tick in frames:
				f.frame = tick / 2
				f.elapsed = tick
				f.animation_step = tick
				f.vy = -25.0 + tick * 2.0
				f.jump_age = tick
				f.hurt_elapsed = tick
				if slot == "瞬步":
					f.dash_remaining = maxi(0, int(f.movement.dash_travel_ticks) - tick)
				var sample: Dictionary = arena.actor_pose(f)
				if sample.is_empty():
					_fail("%s %s has no pose at tick %d" % [profile, slot, tick])
					continue
				var key := "%s/%s" % [sample.key, sample.cell]
				var reference_height := 0.0
				if str(sample.key).begins_with("stage5c/"):
					var atlas_id: String = sample.key.trim_prefix("stage5c/")
					var marks: Array = arena.stage5c_loaded.get(atlas_id, [])
					if not marks.is_empty() and marks[0].has("foot_anchor") and marks[0].has("head_top"):
						var reference: Dictionary = marks[0]
						reference_height = float(reference.foot_anchor[1]) - float(reference.head_top[1])
						native_frames[key] = true
				if reference_height <= 0.0:
					var atlas: Array = arena.pixel_motion.get(sample.key, [])
					var neutral: Texture2D = atlas[0] if not atlas.is_empty() else sample.texture
					reference_height = float(opaque_height(neutral))
				var render_scale: float = sample.render_scale
				if not atlas_scales.has(sample.key):
					atlas_scales[sample.key] = render_scale
				elif not is_equal_approx(render_scale, atlas_scales[sample.key]):
					_fail("%s %s changes render scale within %s" % [profile, slot, sample.key])
				samples[key] = reference_height * render_scale
			if samples.is_empty():
				_fail("%s %s has no measured frames" % [profile, slot])
				continue
			var heights := samples.values()
			heights.sort()
			if slot == "站立":
				baseline = heights[heights.size() / 2]
			var drift := INF
			if baseline > 0.0:
				drift = maxf(absf(heights.front() - baseline), absf(heights.back() - baseline)) / baseline
			if drift > tolerance or not is_finite(drift):
				_fail("%s %s height drift %.2f%% exceeds %.0f%%" % [profile, slot, drift * 100, tolerance * 100])
			var tag := "STAGE5C_HEIGHT " if core else "STAGE5C_HEIGHT_EXTENDED "
			print(tag, profile, " ", slot, " frames=", heights.size(), " idle=", baseline,
				" low=", heights.front(), " high=", heights.back(), " drift=", drift, " atlas=", samples.keys()[0],
				" landmark_frames=", native_frames.size())
			if _failures == failures_before:
				core_passed += int(core)
				extra_passed += int(not core)
	arena.queue_free()
	await process_frame
	if core_passed == 45:
		print("STAGE5C_SCALE_PASS 45/45")
	else:
		print("STAGE5C_SCALE_RESULT ", core_passed, "/45")
	if extra_passed == 35:
		print("STAGE5C_SCALE_EXTENDED_PASS 35/35")
	else:
		print("STAGE5C_SCALE_EXTENDED_RESULT ", extra_passed, "/35")
	quit(int(_failures > 0))

func opaque_height(texture: Texture2D) -> int:
	var id := texture.get_instance_id()
	if _opaque_heights.has(id):
		return _opaque_heights[id]
	var image := texture.get_image()
	var top := image.get_height()
	var bottom := -1
	for y in image.get_height():
		for x in image.get_width():
			if image.get_pixel(x, y).a > ALPHA_CUTOFF:
				top = mini(top, y)
				bottom = y
				break
	var height := maxi(0, bottom - top + 1)
	_opaque_heights[id] = height
	return height

func _fail(message: String) -> void:
	_failures += 1
	push_error(message)
