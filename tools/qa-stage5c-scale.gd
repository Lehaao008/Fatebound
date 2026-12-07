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
			var atlas_scales: Dictionary = {}
			for tick in frames:
				f.frame=tick/2
				f.elapsed=tick
				f.animation_step=tick
				f.vy=-25+tick*2.0
				f.jump_age=tick
				var sample=arena.actor_pose(f)
				var key: String = "%s/%s" % [sample.key, sample.cell]
				var head: Vector2 = sample.get("head_top", sample.get("head", Vector2.INF))
				if sample.key.begins_with("stage5c/"):
					var atlas_id: String = sample.key.trim_prefix("stage5c/")
					var ref_mark: Dictionary = arena.stage5c_loaded[atlas_id][0]
					var ref_height: float = float(ref_mark.foot_anchor[1])-float(ref_mark.head_top[1])
					var render_scale: float = sample.render_scale
					samples[key] = ref_height*render_scale
					landmark_samples[key] = true
					if not atlas_scales.has(atlas_id):atlas_scales[atlas_id]=[]
					atlas_scales[atlas_id].append(render_scale)
				elif float(sample.get("neutral_ref_height_px", 0.0)) > 0.0:
					samples[key] = float(sample.neutral_ref_height_px) * float(sample.render_scale)
					if head.is_finite():
						landmark_samples[key] = true
				elif head.is_finite() and slot!="站立":
					var foot: Vector2 = sample.get("foot_anchor", sample.foot)
					samples[key] = (foot.y - head.y) * float(sample.render_scale)
					landmark_samples[key] = true
				else:
					var image: Image = sample.texture.get_image()
					samples[key] = image.get_used_rect().size.y * float(sample.render_scale)
			for atlas_id in atlas_scales:
				var scales: Array = atlas_scales[atlas_id]
				var scale_span: float = float(scales.max())-float(scales.min())
				if not is_finite(scale_span) or scale_span>=0.0001:
					passed=false
					push_error("%s %s render scale varies by %.6f"%[profile,atlas_id,scale_span])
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
