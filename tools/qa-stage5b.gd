extends SceneTree

var arena
var failures: Array[String] = []

func _initialize():
	call_deferred("run")

func expect(condition: bool, message: String):
	if not condition:failures.append(message)

func run():
	arena=load("res://main.tscn").instantiate()
	root.add_child(arena)
	arena.set_physics_process(false)
	arena.diagnostic_mode=true
	arena.stage_motion=false
	arena.mode=1
	arena.go("fight")
	check_movement()
	check_atlases(OS.get_cmdline_user_args().has("--require-stage5b-assets"))
	expect(arena.plugins.vfx!=null,"VFX renderer failed to load")
	expect(arena.battle_shaders.glow_shader!=null and arena.battle_shaders.fighter_shader!=null,"Battle shaders failed to load")
	arena.queue_free()
	await process_frame
	for message in failures:push_error(message)
	if failures.is_empty():print("STAGE5B_ENGINE_PASS")
	quit(int(not failures.is_empty()))

func check_movement():
	for side in 2:
		for sign_relative in [1,-1]:
			var pair=arena.core_setup(520)
			var fighter=pair[side]
			var face=int(fighter.face)
			var direction=face*sign_relative
			var speed=13.5 if sign_relative>0 else 10.5
			var start=float(fighter.x)
			arena.held[side]={"right":true} if direction>0 else {"left":true}
			arena.core_step(1)
			expect(is_equal_approx((fighter.x-start)*direction,speed*0.25),"First movement tick")
			arena.core_step(1)
			expect(is_equal_approx((fighter.x-start)*direction,speed*0.75),"Second movement tick")
			arena.core_step(38)
			expect(fighter.locomotion.age==39,"Walk animation restarted while input was held")
			var braking_start=float(fighter.x)
			arena.held[side]={}
			for i in 4:
				arena.core_step(1)
				expect(fighter.locomotion.atlas_frame(face)==["move-trans",4+i],"Skid frame %d"%i)
			expect(is_equal_approx((fighter.x-braking_start)*direction,speed*0.25),"Braking distance")
			arena.core_step(1)
			expect(fighter.action=="站立","Skid must return to idle")

func check_atlases(required: bool):
	const BODY_SLOTS={"si":"超必杀","wi":"上必杀","i":"必杀","guard":"防御"}
	var count=0
	for item in arena.stage4b_assets:
		var kind=str(item.kind)
		if kind not in ["body_16","vfx_mega"]:continue
		var key="stage4b/"+str(item.id)
		var atlases: Dictionary=arena.pixel_motion if kind=="body_16" else arena.pixel_atlases
		if not atlases.has(key):
			expect(not required,"Missing "+key)
			continue
		count+=1
		var frames: Array=atlases[key]
		var size=Vector2(item.cell[0],item.cell[1])
		expect(frames.size()==int(item.rows)*int(item.columns),"Frame count "+key)
		for frame in frames:expect(frame.get_size()==size,"Native cell size "+key)
		if kind!="body_16":continue
		arena.chosen=[0 if str(item.profile).begins_with("fy") else 1,0]
		var fighter=arena.core_setup(480)[0]
		arena.battle_qa.test_profile(fighter,item.profile)
		var suffix=str(item.id).trim_prefix("E-%s-"%item.profile)
		var age=0
		if suffix in ["run","move-trans"]:
			fighter.play("走")
			fighter.locomotion.direction=fighter.face
			age=4 if suffix=="run" else 0
			fighter.locomotion.age=age
		else:
			fighter.play(BODY_SLOTS[suffix.trim_suffix("-body")])
		var pose=arena.actor_pose(fighter)
		expect(pose.get("key","")==key,"Pose did not select "+key)
		expect(pose.get("foot",Vector2.ZERO)==Vector2(128,216),"Native foot registration "+key)
	print("STAGE5B_NATIVE_ATLASES ",count,"/48")
