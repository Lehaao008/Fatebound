extends RefCounted

const PROFILES=["fy","fy2","lg","lg2","lg3"]
const SLOTS=["砍1","砍2","砍3","砍4","砍5"]
const POINTS=["foot","brow","chin","shoulder_back","shoulder_front","hip","palm","temple_left","temple_right","crown"]
const STEPS=150
const EFFECT_CASES=[
	["fy","SI",285,"hit"],["fy","SI",1250,"miss"],["fy","SI",285,"guard"],
	["fy2","SI",275,"hit"],["lg","WI",335,"hit"],["lg","SI",270,"hit"],["lg3","SI",260,"hit"],
	["lg","I",210,"hit"],["fy","WI",285,"hit"],
]

var arena
var output=""
var tracing: FileAccess
var releases=[]
var sent={}
var images={}
var captures_ok=true
var bounds_cache={}

func setup(stage,profile,spec):
	var side=int(spec.get("side",0))
	arena.dispatch("training")
	arena.diagnostic_mode=true
	arena.selected_stage=stage
	arena.chosen=[0,1] if side==0 else [1,0]
	arena.chosen[side]=0 if profile.begins_with("fy") else 1
	arena.select_heroes=arena.chosen.duplicate()
	arena.training_profile=profile
	arena.training_side=side
	arena.training_camera=int(spec.get("camera",1))
	arena.training_distance=float(spec.get("distance",92))
	arena.training_dummy=int(spec.get("dummy",0))
	arena.training_qi=300
	arena.training_panel_open=spec.get("panel",true)
	arena.round_config={"hp":100,"time":99,"qi":300,"boxes":spec.get("boxes",false),"step":false,"wins":1}
	arena.stage_motion=false
	arena.dispatch("start")
	arena.core_step(10)
	var pair=[arena.fighters[side],arena.fighters[1-side]]
	if spec.get("wall",false):
		pair[1].x=arena.stage_data.right-2
		pair[0].x=pair[1].x-arena.training_distance
		arena.camera=(pair[0].x+pair[1].x)*0.5
	sent.clear()
	releases.clear()
	images.clear()
	return pair

func key(side,key_name,down,sample):
	arena.stage3b_capture_input(side,[key_name],down)
	if tracing:
		tracing.store_line(JSON.stringify({"type":"input","display":sample,"simulation":arena.trace_tick,
			"player":side+1,"key":key_name,"pressed":down}))

func tap(side,key_name,sample,hold=1):
	key(side,key_name,true,sample)
	releases.append([sample+hold,side,key_name])

func drive(sample,side,f,spec):
	for release in releases.duplicate():
		if release[0]!=sample:continue
		key(release[1],release[2],false,sample)
		releases.erase(release)
	var kind=spec.get("kind","chain")
	if sample==12:
		if kind=="air" or kind=="transform":tap(side,"jump",sample)
		if kind!="air":tap(side,"attack",sample,68 if kind=="hold" else 1)
	if kind=="air" and sample==20:tap(side,"attack",sample)
	if kind=="interrupt" and sample==9:tap(1-side,"attack",sample)
	if kind=="transform" and sample>52 and not sent.has("transformed") and f.profile_id=="lg2":
		sent["transformed"]=true
		tap(side,"attack",sample)
	if kind in ["air","transform","hold","interrupt"]:return
	var segment=SLOTS.find(f.action)
	if segment<0 or sent.has(segment):return
	var last_segment=int(spec.get("last",5))-1
	var age=int(spec.get("delay",9))
	if f.elapsed<age:return
	if segment<last_segment:
		sent[segment]=true
		tap(side,"attack",sample)
	elif segment==last_segment and spec.has("cancel") and f.normal_cancel_window():
		sent[segment]=true
		tap(side,spec.cancel,sample)

func xy(point):
	return [snappedf(point.x,0.01),snappedf(point.y,0.01)]

func frame_data(f,sample,player,display):
	var landmarks={}
	for name in POINTS:
		if not sample.has(name):continue
		var world=arena.pose_world_anchor(f,sample,name)
		landmarks[name]=xy(arena.scr(world.x,world.y+22))
	var texture=sample.texture
	var key=[sample.key,sample.cell]
	if not bounds_cache.has(key):
		bounds_cache[key]=arena.battle_qa.atlas_silhouette_height(texture)
	return {"type":"frame","display":display,"simulation":arena.trace_tick,"player":player,
		"profile":f.profile_id,"action":f.action,"elapsed":f.elapsed,"atlas":sample.key,"cell":sample.cell,
		"source":sample.key.get_slice("/",0),"scale":arena.fighter_pixel_scale(f,sample),
		"zoom":arena.zoom_factor,"outline":bounds_cache[key]*arena.fighter_pixel_scale(f,sample)*arena.projection_scale(),
		"projection":arena.projection_scale(),
		"world_root":xy(Vector2(f.x,f.y)),"face":f.face,"landmarks":landmarks,
		"marks_source":"E marked" if sample.key.begins_with("stage4b/") and sample.has("brow")
			else ("A-D manually marked" if sample.has("brow") else "registration root only"),
		"contact":f.normal_contact_kind,"contact_age":f.normal_contact_age,"cancel":f.normal_cancel_window(),
		"previous":f.normal_previous,"previous_age":f.normal_previous_age,"shared_link_cells":f.normal_previous_shared,
		"buffer_preview_cells":f.normal_follow_preview_count(),"cast":f.cast_serial,
		"accepted":f.normal_accept_step,"pressed":f.normal_press_step,"hitstop":arena.freeze_ticks,
		"hp":f.hp,"guard":f.action=="防御","target_contact":arena.training_contact}

func save_frame(folder,name):
	var ok=await arena.save_stage3a_frame(folder,name)
	captures_ok=captures_ok and ok

func run_case(stage,profile,spec):
	var label="%s-%s-%s"%[["wangting","tianting"][stage],profile,spec.get("name","chain")]
	var folder=output+"/"+label
	DirAccess.make_dir_recursive_absolute(folder)
	tracing=FileAccess.open(folder+"/display.jsonl",FileAccess.WRITE)
	arena.capture_contact_events=FileAccess.open(folder+"/contact.csv",FileAccess.WRITE)
	if tracing==null or arena.capture_contact_events==null:
		captures_ok=false
		return
	arena.capture_contact_events.store_line("simulation,player,profile,action,cast,elapsed,result")
	var pair=setup(stage,profile,spec)
	var side=int(spec.get("side",0))
	var summarize=spec.get("name","chain")=="chain"
	var graphical=DisplayServer.get_name()!="headless"
	var cast_slots=[]
	var seen={}
	var profiles=[]
	for display in STEPS:
		drive(display,side,pair[0],spec)
		arena.core_step(1)
		var active=pair[0]
		var sample=arena.actor_pose(active)
		for player in 2:
			var f=arena.fighters[player]
			var body=sample if player==side else arena.actor_pose(f)
			if not body.is_empty():tracing.store_line(JSON.stringify(frame_data(f,body,player+1,display)))
		if active.normal_accept_step>=0 and not cast_slots.has(active.action):cast_slots.append(active.action)
		if not profiles.has(active.profile_id):profiles.append(active.profile_id)
		if graphical and summarize:
			var action=active.action
			var cellkey="%s-%s-%d"%[action,sample.key,sample.cell]
			if (active.action in SLOTS or display==3 or display==STEPS-2) and not seen.has(cellkey):
				seen[cellkey]=true
				var segment=SLOTS.find(action)+1
				var tag="s%d-%03d-cell%02d"%[segment,display,sample.cell]
				await save_frame(folder,tag)
		elif graphical and display in [9,24,45,68,105]:
			await save_frame(folder,"case-%03d"%display)
	tracing.close()
	tracing=null
	arena.capture_contact_events.close()
	arena.capture_contact_events=null
	print("STAGE4B_INPUT ",label," slots=",cast_slots," mask=",pair[0].normal_hits,
		" profiles=",profiles," combo=",pair[0].max_combo," target_hp=",pair[1].hp)
	if summarize and (cast_slots!=SLOTS or pair[0].normal_hits!=31 or profiles!=[profile]):
		push_error("Stage 4B 五连未完整结算 "+label)
		captures_ok=false
	if spec.get("kind","")=="transform" and (not profiles.has("lg2") or not cast_slots.has("砍1")):
		push_error("Stage 4B 变身后普攻未执行 "+label)
		captures_ok=false

func calibration():
	var path=output+"/scale.jsonl"
	var out=FileAccess.open(path,FileAccess.WRITE)
	if out==null:
		captures_ok=false
		return
	for stage in 2:
		for profile in PROFILES:
			for camera in [1,2,3]:
				var pair=setup(stage,profile,{"camera":camera})
				var f=pair[0]
				for display in 39:
					if display==5:tap(0,"right",display,2)
					if display==15:tap(0,"attack",display)
					drive_release(display)
					arena.core_step(1)
					var pose=arena.actor_pose(f)
					var data=frame_data(f,pose,1,display)
					data.merge({"stage":stage,"camera_preset":camera,
						"pct_canvas":data.outline/6.0,"pct_fight_band":data.outline/4.56})
					out.store_line(JSON.stringify(data))
					if DisplayServer.get_name()!="headless" and display in [3,6,12,15,21]:
						await save_frame(output,"scale-%s-%s-%s-%02d"%[stage,profile,camera,display])
	out.close()

func drive_release(display):
	for release in releases.duplicate():
		if release[0]!=display:continue
		key(release[1],release[2],false,display)
		releases.erase(release)

func render_benchmark():
	if DisplayServer.get_name()=="headless":return
	var out=FileAccess.open(output+"/render-timing.csv",FileAccess.WRITE)
	if out==null:
		captures_ok=false
		return
	out.store_line("profile,pass,samples,p95_frame_ms,p99_frame_ms")
	var prior=DisplayServer.window_get_vsync_mode()
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	for profile in PROFILES:
		for run_id in [1,2]:
			var pair=setup(0,profile,{})
			var times=[]
			for display in 108:
				var start=Time.get_ticks_usec()
				drive(display,0,pair[0],{})
				arena.core_step(1)
				await RenderingServer.frame_post_draw
				if display>=12:times.append((Time.get_ticks_usec()-start)/1000.0)
			times.sort()
			out.store_line("%s,%d,%d,%.3f,%.3f"%[profile,run_id,times.size(),
				times[ceili(times.size()*0.95)-1],times[ceili(times.size()*0.99)-1]])
	DisplayServer.window_set_vsync_mode(prior)
	out.close()

func run(parent,folder):
	arena=parent
	output=folder
	if DirAccess.make_dir_recursive_absolute(output)!=OK:
		arena.get_tree().quit(7)
		return
	arena.set_physics_process(false)
	arena.impact_audio.configure_trace(output+"/audio.csv")
	for stage in 2:
		for profile in PROFILES:
			await run_case(stage,profile,{"name":"chain"})
		var cases=[
			{"name":"two","last":2},
			{"name":"late","delay":18},
			{"name":"hold","kind":"hold"},
			{"name":"idle-to-j1","last":1},
			{"name":"whiff","distance":320,"delay":11},
			{"name":"guard","dummy":1,"delay":11},
			{"name":"wall","wall":true,"boxes":true},
			{"name":"mirror","side":1,"boxes":true},
			{"name":"air","kind":"air"},
			{"name":"interrupt","kind":"interrupt"},
			{"name":"three-to-u","last":3,"cancel":"skill"},
			{"name":"four-to-i","last":4,"cancel":"super"},
			{"name":"two-to-jump","last":2,"cancel":"jump"}
		]
		for segment in range(2,6):
			cases.append({"name":"solo-j%d-recovery"%segment,"last":segment})
		for spec in cases:
			await run_case(stage,"fy",spec)
		await run_case(stage,"lg",{"name":"transform","kind":"transform"})
	await calibration()
	await render_benchmark()
	print("STAGE4B_CAPTURES ", "PASS" if captures_ok else "FAIL")
	arena.get_tree().quit(0 if captures_ok else 7)

func movie(parent,options):
	arena=parent
	arena.set_physics_process(false)
	var parts=options.split(",")
	if parts.size()!=4:
		arena.get_tree().quit(7)
		return
	var spec={"boxes":int(parts[1])>0,"camera":int(parts[2]),"panel":false}
	var pair=setup(int(parts[0]),"fy",spec)
	var repeat=clampi(int(parts[3]),1,2)
	for display in 124:
		drive(display,0,pair[0],spec)
		arena.core_step(1)
		for i in repeat:
			arena.queue_redraw()
			await RenderingServer.frame_post_draw
	arena.get_tree().quit()
