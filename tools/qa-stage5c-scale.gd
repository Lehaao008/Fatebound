extends SceneTree

const PROFILES := ["fy", "fy2", "lg", "lg2", "lg3", "bnb", "bnb2"]
const CORE_ACTIONS := ["站立", "跳", "被打", "砍1", "砍2", "砍3", "砍4", "砍5", "砍6"]
const EXTRA_ACTIONS := ["击飞", "瞬步", "防御", "跳砍", "砍技1", "砍技2", "背身"]
const CHAIN_SLOTS := ["砍1", "砍2", "砍3", "砍4", "砍5", "砍6"]
# 反自欺：连段衔接首帧若来自 link 连接表，其真实像素高不得超出站立基准 8%
#（link 表只能是压身过渡格；lg/lg2/lg3 曾在此放大到 1.13~1.19 被漏检）。
# 普攻 j 表自身的起手姿势（举臂/刀光）会让包围盒变高，不作 8% 硬卡，只报数。
const CHAIN_STARTUP_GROWTH_MAX := 1.08
# 图集第 0 格是 S1 规定的直立参考姿：它渲染出来必须与实测站立等高（±8%），
# 否则 marks[0] 的标定本身就在骗渲染缩放。
const UPRIGHT_CALIBRATION_MAX := 1.08
# 扩展动作（砍技2 / 击飞）真实身高只防灾难级放大（历史 +35% 暴涨），避免把刀光算成身体。
const EXTENDED_GROWTH_MAX := 1.30
# S6 拒签第 6 项实测：sep=1202 wpx 时 1P 被甩到屏左 -141.5 px。
const EXTREME_SEPARATION := 1202.0
const ON_SCREEN_SEPARATION := 900.0
const SCREEN_MIN := -1.0
const SCREEN_MAX := 801.0
const ALPHA_CUTOFF := 32.0 / 255.0

var _opaque_heights: Dictionary = {}
var _extended_max: Dictionary = {}
var _extended_label: Dictionary = {}
var _extended_failed: Dictionary = {}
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
		arena.chosen = [arena.ids.find("bnb") if profile.begins_with("bnb") else (0 if profile.begins_with("fy") else 1), 0]
		var f = arena.core_setup(500)[0]
		if profile == "bnb2":
			f.set_form_index(1)
		else:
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
				if slot in ["砍技2", "击飞"] and baseline > 0.0:
					check_extended_real_height(profile, slot, tick, sample, baseline)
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
	check_continuous_chain(arena)
	check_camera_edge_containment(arena)
	for key in _extended_max.keys():
		print("STAGE5C_REALHEIGHT_EXTENDED ", key, " max_ratio=",
			snappedf(float(_extended_max[key]), 0.0001), " at=", _extended_label.get(key, "?"))
	arena.queue_free()
	await process_frame
	var expected_core := PROFILES.size() * CORE_ACTIONS.size()
	var expected_extra := PROFILES.size() * EXTRA_ACTIONS.size()
	print("STAGE5C_SCALE_PASS " if core_passed == expected_core else "STAGE5C_SCALE_RESULT ",
		core_passed, "/", expected_core)
	print("STAGE5C_SCALE_EXTENDED_PASS " if extra_passed == expected_extra else "STAGE5C_SCALE_EXTENDED_RESULT ",
		extra_passed, "/", expected_extra)
	quit(int(_failures > 0))

## 反自欺核心：连续 6 连斩按真实帧序推进（携带 normal_previous 触发连接桥接帧），
## 逐 tick 用「当前格真实不透明像素高 × 当前渲染缩放」度量世界身高，
## 不再用 marks[0].foot_anchor[1] - marks[0].head_top[1] 乘自身推导出的缩放做恒等式自证。
func check_continuous_chain(arena) -> void:
	var passed := 0
	for profile in PROFILES:
		arena.chosen = [arena.ids.find("bnb") if profile.begins_with("bnb") else (0 if profile.begins_with("fy") else 1), 0]
		var f = arena.core_setup(500)[0]
		if profile == "bnb2":
			f.set_form_index(1)
		else:
			arena.battle_qa.test_profile(f, profile)
		var standing := measure_standing(arena, f, profile)
		var baseline: float = standing.get("world", 0.0)
		if baseline <= 0.0:
			_fail("%s 连续六连斩无法取得站立基准高" % profile)
			continue
		var failures_before := _failures
		check_upright_calibration(arena, f, profile, baseline)
		var previous := ""
		var startup_max := 0.0
		var startup_label := "none"
		var chain_max := 0.0
		var chain_label := "none"
		var total_frames := 0
		for segment in CHAIN_SLOTS.size():
			var slot: String = CHAIN_SLOTS[segment]
			f.y = 0.0
			f.stun = 0
			f.play(slot)
			if segment > 0:
				f.normal_previous = previous
			var frames := int(f.move.get("frames", 0))
			if frames <= 0:
				_fail("%s 连续六连斩 %s 无 frames" % [profile, slot])
				continue
			var hit_frame := 1
			var hits: Array = f.move.get("hit_frames", [])
			if not hits.is_empty():
				hit_frame = maxi(1, int(hits[0]))
			for tick in frames:
				drive_tick(f, tick)
				var sample: Dictionary = arena.actor_pose(f)
				if sample.is_empty():
					_fail("%s 连续六连斩 %s tick=%d 无姿态" % [profile, slot, tick])
					continue
				var world_height: float = float(opaque_height(sample.texture)) * float(sample.render_scale)
				var ratio := world_height / baseline
				var label := "%s/tick%d/cell%d/%s" % [slot, tick, int(sample.cell), sample.key]
				total_frames += 1
				if ratio > chain_max:
					chain_max = ratio
					chain_label = label
				if segment > 0 and tick < mini(2, hit_frame):
					if ratio > startup_max:
						startup_max = ratio
						startup_label = label
					# 身高硬线只对连接表生效：连段衔接必须是从压身过渡格淡入，
					# 不允许借 link 表把直立帧放大后塞进起手（lg/lg2/lg3 的 1.13~1.19 暴涨就是这一类）。
					# 普攻 j 表自身的起手帧（如 E-lg-j5 cell3 举臂抡拳）是合法姿势，
					# 刀光/举臂会把包围盒顶高，不适合用 8% 硬卡，另有 cell 直立格禁令与第 0 格标定负责。
					if ratio > CHAIN_STARTUP_GROWTH_MAX and str(sample.key).contains("-link"):
						_fail("%s 连续六连斩 %s 衔接首帧 tick=%d 真实像素高 %.1f = 站立基准 %.1f 的 %.1f%% > %.0f%%（atlas=%s cell=%d）"
							% [profile, slot, tick, world_height, baseline, ratio * 100.0,
							CHAIN_STARTUP_GROWTH_MAX * 100.0, sample.key, int(sample.cell)])
					check_chained_startup_cell(profile, slot, tick, sample)
			previous = slot
		if _failures == failures_before:
			passed += 1
		print("STAGE5C_REALHEIGHT ", profile, " chain_frames=", total_frames,
			" standing_atlas=", standing.get("atlas", "?"), " standing_px=", standing.get("raw_px", 0),
			" baseline=", snappedf(baseline, 0.01), " startup_max=", snappedf(startup_max, 0.0001),
			" at=", startup_label, " chain_max=", snappedf(chain_max, 0.0001), " at=", chain_label)
	if passed == PROFILES.size():
		print("STAGE5C_REALHEIGHT_PASS ", passed, "/", PROFILES.size())
	else:
		print("STAGE5C_REALHEIGHT_RESULT ", passed, "/", PROFILES.size())

## 连段起手期禁止直立闪回：link 连接表的 cell 0..1 与普攻表的 cell 0/15 都是直立参考姿，
## 出现在第二段起的起手帧里就是 S6 拒签的「立正抽搐」。
func check_chained_startup_cell(profile: String, slot: String, tick: int, sample: Dictionary) -> void:
	var key := str(sample.key)
	if not key.begins_with("stage5c/"):
		return
	var atlas_id := key.trim_prefix("stage5c/")
	var cell := int(sample.cell)
	if atlas_id.contains("-link"):
		if cell <= 1:
			_fail("%s 连续六连斩 %s 起手 tick=%d 仍回放连接表直立桥接格 %s cell=%d" %
				[profile, slot, tick, atlas_id, cell])
	elif cell == 0 or cell == 15:
		_fail("%s 连续六连斩 %s 起手 tick=%d 落入直立参考格 %s cell=%d" %
			[profile, slot, tick, atlas_id, cell])

## 扩展复核：砍技2 / 击飞 的真实渲染身高（旧门禁只量 atlas[0]，看不到逐帧漂移）。
func check_extended_real_height(profile: String, slot: String, tick: int, sample: Dictionary, baseline: float) -> void:
	var world_height: float = float(opaque_height(sample.texture)) * float(sample.render_scale)
	var ratio := world_height / baseline
	var key := "%s/%s" % [profile, slot]
	if ratio > float(_extended_max.get(key, 0.0)):
		_extended_max[key] = ratio
		_extended_label[key] = "tick%d/cell%d/%s" % [tick, int(sample.cell), sample.key]
	if ratio > EXTENDED_GROWTH_MAX and not _extended_failed.has(key):
		_extended_failed[key] = true
		_fail("%s %s tick=%d 真实像素高 %.1f = 站立基准 %.1f 的 %.1f%% > %.0f%%（atlas=%s cell=%d）"
			% [profile, slot, tick, world_height, baseline, ratio * 100.0,
			EXTENDED_GROWTH_MAX * 100.0, sample.key, int(sample.cell)])

## 图集直立参考格标定：S1 规定普攻表第 0 格是标准直立参考姿，
## 它的真实像素高 × 渲染缩放必须与实测站立等高；否则 marks[0] 一歪，
## pose_resolver 的校准缩放就会把整张表画大/画小（S6 拒签第 2 项根因）。
func check_upright_calibration(arena, f, profile: String, baseline: float) -> void:
	for segment in CHAIN_SLOTS.size():
		var slot: String = CHAIN_SLOTS[segment]
		f.y = 0.0
		f.stun = 0
		f.play(slot)
		f.normal_previous = ""
		drive_tick(f, 0)
		var sample: Dictionary = arena.actor_pose(f)
		if sample.is_empty():
			_fail("%s %s 第 0 格无姿态" % [profile, slot])
			continue
		var world_height: float = float(opaque_height(sample.texture)) * float(sample.render_scale)
		var ratio := world_height / baseline
		if ratio > UPRIGHT_CALIBRATION_MAX or ratio < 1.0 / UPRIGHT_CALIBRATION_MAX:
			_fail("%s %s 直立参考格 cell=%d 真实像素高 %.1f 与站立基准 %.1f 相差 %.1f%%（> ±%.0f%%，atlas=%s）"
				% [profile, slot, int(sample.cell), world_height, baseline, absf(ratio - 1.0) * 100.0,
				(UPRIGHT_CALIBRATION_MAX - 1.0) * 100.0, sample.key])

## 站立基准：同样按真实像素测，保证「基准」本身也不是配置里抄来的常数；
## 同时与 fighter-scale.json 的 world_standing_height 交叉核对（> 3% 即说明站立图集标定漂移）。
func measure_standing(arena, f, profile: String) -> Dictionary:
	f.y = 0.0
	f.stun = 0
	f.play("站立")
	var heights: Array = []
	var raw_px := 0
	var atlas := "?"
	for tick in 80:
		drive_tick(f, tick)
		var sample: Dictionary = arena.actor_pose(f)
		if sample.is_empty():
			continue
		var px := opaque_height(sample.texture)
		raw_px = maxi(raw_px, px)
		atlas = "%s/%s" % [sample.key, sample.cell]
		heights.append(float(px) * float(sample.render_scale))
	if heights.is_empty():
		return {}
	heights.sort()
	var world := float(heights[heights.size() / 2])
	var canonical := float(arena.fighter_scales[profile].world_standing_height)
	if absf(world - canonical) > canonical * 0.03:
		_fail("%s 站立真实身高 %.2f 偏离 world_standing_height %.0f 超过 3%%（atlas=%s）"
			% [profile, world, canonical, atlas])
	return {"world": world, "raw_px": raw_px, "atlas": atlas}

func drive_tick(f, tick: int) -> void:
	f.frame = tick / 2
	f.elapsed = tick
	f.animation_step = tick
	f.vy = -25.0 + tick * 2.0
	f.jump_age = tick
	f.hurt_elapsed = tick

## S6 拒签第 6 项回归：镜头在 1202 wpx 极端间距下不得把 1P 甩出屏幕。
## 原缺陷为 camera_rig._clamp_camera_x 连续两句 clampf（先 a 后 b），2P 的夹取覆盖 1P 保护。
func check_camera_edge_containment(arena) -> void:
	var pair: Array = arena.core_setup(300)
	var a = pair[0]
	var b = pair[1]
	var failures_before := _failures
	a.x = 1200.0
	b.x = a.x + ON_SCREEN_SEPARATION
	for _i in 180:
		arena.update_camera()
	var left: float = arena.camera_rig.scr(a.x, a.y).x
	var right: float = arena.camera_rig.scr(b.x, b.y).x
	if left < SCREEN_MIN or left > SCREEN_MAX or right < SCREEN_MIN or right > SCREEN_MAX:
		_fail("镜头 %.0f wpx 间距下双人未同屏：1P scr_x=%.1f 2P scr_x=%.1f zoom=%.3f"
			% [ON_SCREEN_SEPARATION, left, right, arena.zoom_factor])
	a.x = 400.0
	b.x = a.x + EXTREME_SEPARATION
	for _i in 180:
		arena.update_camera()
	var mid: float = (a.x + b.x) * 0.5
	var left_x: float = arena.camera_rig.scr(a.x, a.y).x
	var right_x: float = arena.camera_rig.scr(b.x, b.y).x
	var centered: bool = absf(float(arena.camera) - mid) <= 2.0
	var both_visible: bool = left_x >= SCREEN_MIN and left_x <= SCREEN_MAX \
		and right_x >= SCREEN_MIN and right_x <= SCREEN_MAX
	if not (centered or both_visible):
		_fail("镜头 %.0f wpx 极端间距下非对称：camera=%.1f 中点=%.1f 偏差=%.1f（1P scr_x=%.1f 2P scr_x=%.1f）"
			% [EXTREME_SEPARATION, arena.camera, mid, absf(float(arena.camera) - mid), left_x, right_x])
	if _failures == failures_before:
		print("STAGE5C_CAMERA_EDGE_PASS sep900_scr=", snappedf(left, 0.1), "/", snappedf(right, 0.1),
			" sep1202_dev=", snappedf(absf(float(arena.camera) - mid), 0.1),
			" zoom=", snappedf(arena.zoom_factor, 0.001))
	else:
		print("STAGE5C_CAMERA_EDGE_FAIL sep900_scr=", snappedf(left, 0.1), "/", snappedf(right, 0.1),
			" sep1202_dev=", snappedf(absf(float(arena.camera) - mid), 0.1))

func opaque_height(texture: Texture2D) -> int:
	var id := texture.get_instance_id()
	if _opaque_heights.has(id):
		return _opaque_heights[id]
	var image := texture.get_image()
	var used := image.get_used_rect()
	var top := image.get_height()
	var bottom := -1
	for y in range(used.position.y, used.end.y):
		for x in range(used.position.x, used.end.x):
			if image.get_pixel(x, y).a > ALPHA_CUTOFF:
				if y < top:
					top = y
				bottom = y
				break
	var height := maxi(0, bottom - top + 1)
	_opaque_heights[id] = height
	return height

func _fail(message: String) -> void:
	_failures += 1
	push_error(message)
