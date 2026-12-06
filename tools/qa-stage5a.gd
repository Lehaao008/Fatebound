extends SceneTree

class VFXProbe extends RefCounted:
	var casts := []
	var melee := []
	var hits := []

	func reset():
		casts.clear()
		melee.clear()
		hits.clear()

	func step(_tick):
		pass

	func on_cast_start(payload):
		casts.append(payload)

	func on_melee_swing(payload):
		melee.append(payload)

	func on_hit_confirm(payload):
		hits.append(payload)

	func on_motion(_profile, _kind, _position, _face):
		pass

	func clear_portrait():
		pass

	func draw_back(_canvas, _helpers):
		pass

	func draw_front(_canvas, _helpers):
		pass

const UNION_FRAMES = [18,24,30,38,44,50,60,68,76]
var arena
var probe := VFXProbe.new()
var errors := []

func _initialize():
	call_deferred("run")

func expect(condition, message):
	if not condition:errors.append(message)

func setup(distance=100, heroes=[0,1]):
	arena.chosen=heroes
	var fighters=arena.core_setup(distance)
	for f in fighters:f.qi=0.0
	return fighters

func run():
	arena=load("res://main.tscn").instantiate()
	root.add_child(arena)
	arena.set_physics_process(false)
	arena.diagnostic_mode=true
	arena.mode=1
	arena.impact_audio.bgm_player.stop()
	arena.impact_audio.bgm_streams.clear()
	arena.impact_audio.voice_streams.clear()
	arena.impact_audio.variants.clear()
	arena.ambience.stop()
	var real_vfx=arena.plugins.vfx
	expect(real_vfx!=null,"VFX renderer failed to load")
	arena.plugins.vfx=probe
	check_dispatch()
	check_qi()
	check_dragon_roar()
	check_tri_union()
	check_camera()
	check_choreography()
	check_e_atlases()
	if DisplayServer.get_name()!="headless" and real_vfx!=null:
		arena.plugins.vfx=real_vfx
		await check_compositor()
	arena.queue_free()
	await process_frame
	await process_frame
	for error in errors:push_error(error)
	if errors.is_empty():print("STAGE5A_GAMEPLAY_PASS")
	quit(int(not errors.is_empty()))

func check_dispatch():
	var pair=setup(470)
	var release_count=arena.release_events
	arena.test_keys(0,["dash","right"])
	expect(probe.casts.is_empty() and probe.melee.is_empty(),"L invoked a cast or swing callback")
	expect(arena.specials.any(func(effect):return effect.style=="afterimage"),"L produced no afterimage")
	arena.core_step(12)
	arena.test_keys(0,["attack"])
	arena.core_step(35)
	expect(probe.casts.is_empty() and probe.melee.size()==1 and probe.melee[0].slot=="砍1","J used incorrect VFX routing")
	expect(arena.release_events==release_count and arena.shots.is_empty(),"L or J released a projectile")
	expect(arena.front_vfx.is_empty() and arena.active_casts[0].is_empty(),"L or J produced a ranged fallback effect")
	probe.melee.clear()
	var melee=arena.MELEE_SLOTS.filter(func(slot):return pair[0].moves.has(slot))
	for slot in melee:
		pair[0].signal_fx.append(["move",slot,pair[0].moves[slot]])
	arena.effects(0)
	expect(probe.melee.map(func(event):return event.slot)==melee and probe.casts.is_empty(),"Melee callback covers every contracted slot")
	for slot in arena.SKILL_SLOTS:
		pair[0].signal_fx.append(["move",slot,pair[0].moves[slot]])
	arena.effects(0)
	expect(probe.casts.map(func(event):return event.slot)==arena.SKILL_SLOTS,"Skill callback covers every contracted slot")
	for event in probe.casts:
		for field in ["slot","style","behavior","move_id"]:
			expect(event.get(field) is String,"Missing top-level cast field "+field)

func check_qi():
	arena.new_round([180.0,220.0])
	var a=arena.fighters[0]
	var b=arena.fighters[1]
	arena.core_step(180)
	expect(a.qi==0.0 and b.qi==0.0,"Round carried qi or generated passive qi")
	arena.held[1]={"down":true}
	arena.core_step(120)
	expect(b.qi==0.0,"Idle guarding generated qi")
	var pair=setup(100,[0,0])
	a=pair[0]
	b=pair[1]
	expect(b.take_hit(a,{"slot":"砍1","hitType":0,"power":40}),"Normal hit fixture failed")
	expect(is_equal_approx(a.qi,6.9) and is_equal_approx(b.qi,4.8),"Normal/received qi formula")
	pair=setup(100,[0,0])
	a=pair[0]
	b=pair[1]
	b.play("防御")
	b.take_hit(a,{"slot":"砍1","hitType":0,"power":50})
	expect(is_equal_approx(b.qi,7.0) and a.qi==0.0,"Guard qi formula")
	pair=setup(100,[0,0])
	a=pair[0]
	b=pair[1]
	b.river_water=150.0
	b.play("招2")
	b.river_parry_tick=4
	b.parry(a,{"slot":"砍1","hitType":0,"power":40},true)
	expect(is_equal_approx(b.qi,18.0) and a.qi==0.0,"Parry qi formula")
	pair=setup(100,[0,0])
	a=pair[0]
	b=pair[1]
	a.qi=295.0
	b.qi=288.0
	b.take_hit(a,{"slot":"砍1","hitType":0,"power":250.0})
	expect(a.qi==300.0 and b.qi==300.0,"Resource cap")
	for slot in ["必杀","上必杀","超必杀","空中必杀"]:
		var cost=300 if slot=="超必杀" else 100
		pair=setup(140)
		a=pair[0]
		b=pair[1]
		if slot=="空中必杀":
			arena.test_keys(0,["jump"])
			arena.core_step(2)
		a.qi=cost-0.00005
		var keys=arena.stage3c_command_keys(slot,0)
		arena.test_keys(0,keys)
		expect(a.action!=slot and is_equal_approx(a.qi,cost-0.00005),"Insufficient qi accepted for "+slot)
		a.qi=cost
		arena.test_keys(0,keys)
		expect(a.action==slot,"Correct qi did not start "+slot)
		arena.core_step(140)
		expect(a.qi==0.0,"Wrong cost or attacker qi refunded for "+slot)
		pair=setup(100,[0,0])
		pair[1].take_hit(pair[0],{"slot":slot,"hitType":0,"power":50})
		expect(pair[0].qi==0.0 and is_equal_approx(pair[1].qi,5.5),"Super contact awarded attacker qi or omitted hurt qi for "+slot)

func check_dragon_roar():
	for id in ["lg","lg2","lg3"]:
		for side in [0,1]:
			var pair=setup(280,[1,0] if side==0 else [0,1])
			var a=pair[side]
			var b=pair[1-side]
			arena.test_profile(a,id)
			a.qi=100.0
			arena.test_keys(side,["up","super"])
			expect(a.action=="上必杀" and a.move.move_id==id+".wi","WI selected wrong move "+id)
			var beam=false
			for step in 150:
				arena.core_step(1)
				beam=beam or arena.shots.any(func(shot):return shot.get("kind","")=="dragon_roar")
			expect(beam and b.hp<b.hp_max and a.qi==0.0,"WI beam/hit/cost failed "+id)
			expect(probe.casts.size()==1 and probe.casts[0].move_id==id+".wi","WI cast notification failed "+id)
			print("WI ",id," P",side+1," damage=",b.hp_max-b.hp," qi=",a.qi)

func check_tri_union():
	for airborne in [false,true]:
		var pair=setup(185,[1,0])
		var a=pair[0]
		var b=pair[1]
		arena.test_profile(a,"lg3")
		a.qi=300.0
		if airborne:
			b.start_air_jump(0)
			arena.core_step(10)
		arena.test_keys(0,["down","super"])
		expect(a.move.get("hit_frames",[])==UNION_FRAMES,"SI strike schedule")
		var frames=[]
		var phases=[]
		var origin=b.x
		var pulled=false
		var launched=false
		for step in 400:
			var count=probe.hits.size()
			arena.core_step(1)
			for i in range(count,probe.hits.size()):
				var hit=probe.hits[i]
				if hit.get("move_id","")!="lg3.si":continue
				frames.append(a.elapsed)
				phases.append(hit.get("phase",-1))
				if hit.get("segment",0)==9:launched=b.vx>0.0 and b.vy<0.0
			if probe.hits.size() in [2,3,4,5,6,7,8] and b.x<origin-20.0:pulled=true
			if frames.size()==9:break
		expect(frames==UNION_FRAMES and phases==[0,0,0,1,1,1,2,2,2],"Nine SI contacts and phases: %s / %s"%[frames,phases])
		expect(pulled and launched and a.qi==0.0,"SI pull, final launch, or cost failed")
		expect(probe.casts.size()==10 and probe.casts[-1].get("segment",0)==9,"SI start and segment notifications")
		print("SI airborne=",airborne," frames=",frames," pulled=",pulled," launched=",launched)

func check_camera():
	var pair=setup(520)
	arena.zoom_factor=0.77
	pair[0].y=-250.0
	arena.update_camera()
	expect(is_equal_approx(arena.zoom_factor,0.94),"Camera did not lock at the 520 px boundary")
	pair[0].y=0.0
	arena.update_camera()
	expect(is_equal_approx(arena.zoom_factor,0.94),"Camera zoom changed when the fighter landed")
	var a=pair[0]
	var image=Image.create(128,128,false,Image.FORMAT_RGBA8)
	image.fill_rect(Rect2i(44,64,40,35),Color.WHITE)
	var sample={"texture":ImageTexture.create_from_image(image),"foot":Vector2(64,108),"atlas_scale":1.0}
	arena.pose.lock_fallback_jump_height(a,sample)
	var reference=float(arena.fighter_scales[a.profile_id].world_standing_height)
	expect(is_equal_approx(35.0*sample.atlas_scale,reference),"Legacy jump sprite kept its undersized height")

func check_choreography():
	var expected=OS.get_cmdline_user_args()
	if expected.size()!=2:return
	var a=setup()[0]
	expect(a.moves["砍1"].get("name","")==expected[0] and a.moves["砍1"].get("melee_arc_kind","")==expected[1],"Optional choreography did not override move fields")
	arena.test_keys(0,["attack"])
	expect(a.display_name==expected[0] and probe.melee.size()==1 and probe.melee[0].melee_arc_kind==expected[1],"Choreography did not reach the banner and melee callback")

func check_e_atlases():
	var extended=0
	for id in ["fy","fy2","lg","lg2","lg3"]:
		var asset="E-%s-air"%id
		var record=arena.stage4b_art.get(asset,{})
		if not record.has("columns"):continue
		var count=int(record.columns)*int(record.rows)
		var a=setup(200,[0,1] if id.begins_with("fy") else [1,0])[0]
		arena.test_profile(a,id)
		a.play("落")
		a.y=-25.0
		a.vy=22.0
		var sample=arena.actor_pose(a)
		expect(sample.key=="stage4b/"+asset and sample.cell==count-3,"Extended air frames are unavailable to the pose resolver: "+asset)
		expect(sample.texture.get_size()==Vector2(record.runtime_cell[0],record.runtime_cell[1]),"Padded cell layout was not loaded: "+asset)
		extended+=1
	if extended>0:print("STAGE5A_E_RUNTIME_ATLASES ",extended)

func viewport_frame() -> Image:
	arena.queue_redraw()
	await RenderingServer.frame_post_draw
	return root.get_texture().get_image()

func check_compositor():
	setup(280)
	arena.stage4_mask=true
	var baseline=await viewport_frame()
	arena.add_front("vfx_common",0,1,arena.camera,-135,Vector2(160,130),12)
	var foreground=await viewport_frame()
	expect(foreground.get_data()!=baseline.get_data(),"Enabled plugin swallowed the engine foreground")
	arena.front_vfx.clear()
	arena.specials.append({"style":"wanjiao_warn","x":arena.camera,"y":0,"age":0,"life":20})
	var background=await viewport_frame()
	expect(background.get_data()!=baseline.get_data(),"Enabled plugin swallowed the engine ground layer")
	arena.specials.clear()
	arena.cast_projectile(0,Vector2(arena.camera,-135),Vector2(24,0),Vector2(68,108),
		{"power":84,"hitType":2,"slot":"上必杀"},"dragon_roar",38,{"effect_id":"C-lg-fx-wi","trail":[]})
	var beam=await viewport_frame()
	expect(beam.get_data()!=baseline.get_data(),"Enabled plugin swallowed the engine projectile layer")
	if errors.is_empty():print("STAGE5A_RENDER_LAYERS_PASS")
