extends SceneTree

func _initialize():
	call_deferred("run")

func run():
	var arena=load("res://main.tscn").instantiate()
	root.add_child(arena)
	arena.set_physics_process(false)
	arena.mode=1
	arena.diagnostic_mode=true
	var passed=true
	for profile in ["fy","fy2","lg","lg2","lg3"]:
		arena.chosen=[0 if profile.begins_with("fy") else 1,0]
		var f=arena.core_setup(500)[0]
		arena.battle_qa.test_profile(f,profile)
		var baseline=0.0
		for slot in ["站立","跳","被打","砍1","砍2","砍3","砍4","砍5","砍6"]:
			f.y=-120 if slot=="跳" else 0
			f.stun=12 if slot=="被打" else 0
			f.play(slot)
			var samples={}
			var frames: int = 80 if slot == "站立" else int(f.move.get("frames", 18))
			var landmark_samples: Dictionary = {}
			for tick in frames:
				f.frame=tick/2
				f.elapsed=tick
				f.animation_step=tick
				f.vy=-25+tick*2.0
				f.jump_age=tick
				var sample=arena.actor_pose(f)
				var key: String = "%s/%s" % [sample.key, sample.cell]
				var head: Vector2 = sample.get("head_top", sample.get("head", Vector2.INF))
				if head.is_finite():
					var foot: Vector2 = sample.get("foot_anchor", sample.foot)
					samples[key] = (foot.y - head.y) * float(sample.render_scale)
					landmark_samples[key] = true
				else:
					var image: Image = sample.texture.get_image()
					samples[key] = image.get_used_rect().size.y * float(sample.render_scale)
			var heights=samples.values()
			heights.sort()
			var median=float(heights[heights.size()/2])
			if slot=="站立":baseline=median
			var drift=maxf(absf(heights.front()-baseline),absf(heights.back()-baseline))/baseline
			if drift>0.05 or not is_finite(drift):
				passed=false
				push_error("%s %s height drift %.2f%% exceeds 5%%"%[profile,slot,drift*100])
			print("STAGE5C_HEIGHT ",profile," ",slot," frames=",heights.size()," idle=",baseline,
				" low=",heights.front()," high=",heights.back()," drift=",drift," atlas=",samples.keys()[0],
				" landmark_frames=", landmark_samples.size())
	arena.queue_free()
	await process_frame
	if passed:print("STAGE5C_SCALE_PASS 45/45")
	quit(int(not passed))
