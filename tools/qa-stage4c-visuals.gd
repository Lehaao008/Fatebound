extends SceneTree

func _initialize():
	call_deferred("run")

func run():
	var args=OS.get_cmdline_user_args()
	if args.size()!=1 or DirAccess.make_dir_recursive_absolute(args[0])!=OK:
		quit(2)
		return
	var folder=args[0]
	var arena=load("res://main.tscn").instantiate()
	root.add_child(arena)
	arena.set_physics_process(false)
	arena.training=true
	arena.arcade_match=false
	arena.mode=1
	arena.chosen=[1,1]
	arena.training_profile="lg"
	arena.training_side=0
	arena.training_camera=1
	arena.training_panel_open=true
	arena.stage_motion=false
	arena.new_round()
	arena.zoom_factor=0.92
	arena.camera=1005.6
	arena.fighters[0].x=arena.camera-48
	arena.fighters[1].x=arena.camera+48
	var f=arena.fighters[0]
	var samples={}
	samples.idle=measure(arena,f)
	var ok=await capture(arena,folder+"/lg-idle.png")
	f.play("砍1")
	f.elapsed=0
	samples.j1=measure(arena,f)
	ok=(await capture(arena,folder+"/lg-j1.png")) and ok
	arena.training_panel_open=false
	for index in 2:
		arena.stage_index=index
		arena.stage_data=arena.stages[index]
		arena.camera=1395.0
		arena.fighters[0].x=arena.camera-450
		arena.fighters[1].x=arena.camera+420
		f.play("站立")
		arena.zoom_factor=0.65
		ok=(await capture(arena,folder+"/"+arena.stage_data.id+"-far.png")) and ok
		arena.zoom_factor=1.25
		arena.fighters[0].x=arena.camera-140
		arena.fighters[1].x=arena.camera+130
		ok=(await capture(arena,folder+"/"+arena.stage_data.id+"-near.png")) and ok
	var report=FileAccess.open(folder+"/scale.json",FileAccess.WRITE)
	if report==null:
		quit(2)
		return
	report.store_string(JSON.stringify(samples,"  "))
	report.close()
	print("STAGE4C_VISUALS ", "PASS" if ok else "FAIL", " ",folder)
	quit(0 if ok else 5)

func measure(arena,f):
	var sample=arena.actor_pose(f)
	if sample.is_empty():return {}
	var height=arena.battle_qa.atlas_silhouette_height(sample.texture)
	return {"atlas":sample.key,"cell":sample.cell,
		"atlas_scale":arena.fighter_pixel_scale(f,sample),"height_with_hair_horns":height,
		"projected_full_height":height*arena.fighter_pixel_scale(f,sample)*arena.projection_scale()}

func capture(arena,path):
	if DisplayServer.get_name()=="headless":
		return true
	arena.queue_redraw()
	await RenderingServer.frame_post_draw
	var image=root.get_texture().get_image()
	return image!=null and image.save_png(path)==OK
