extends SceneTree

const AIR_CASES=[["lg2","跳砍"],["lg2","跳招"],["lg2","空中必杀"],["lg3","跳招"],["lg3","空中必杀"]]
const PROFILES=["fy","fy2","lg","lg2","lg3"]
const QA_SANDBOX_DIR := "user://_qa_stage4_sandbox/"
var arena
var failures=0
var _sandbox_dir := QA_SANDBOX_DIR

func _initialize():
	call_deferred("run")

func expect(condition,label):
	if condition:return
	failures+=1
	push_error(label)

func _cleanup_sandbox(dir_path: String) -> void:
	if dir_path.is_empty() or dir_path == "user://" or dir_path == "user:":
		return
	var abs_dir: String = ProjectSettings.globalize_path(dir_path)
	var da := DirAccess.open(abs_dir)
	if da != null:
		da.list_dir_begin()
		var fname := da.get_next()
		while not fname.is_empty():
			if fname != "." and fname != "..":
				DirAccess.remove_absolute(abs_dir.path_join(fname))
			fname = da.get_next()
		da.list_dir_end()
	DirAccess.remove_absolute(abs_dir)

func run():
	# Pin the original 4:3 input contract even when the headless display reports 64×64.
	root.size = Vector2i(800, 600)
	var args=OS.get_cmdline_user_args()
	if args.is_empty():
		quit(2)
		return
	var is_restart := args.size()>1 and args[1]=="restart"
	_sandbox_dir = QA_SANDBOX_DIR
	for arg in args:
		if str(arg).begins_with("--settings-dir="):
			_sandbox_dir = str(arg).trim_prefix("--settings-dir=")
	if _sandbox_dir.is_empty() or _sandbox_dir == "user://" or _sandbox_dir == "user:":
		push_error("qa-stage4.gd refuses to touch real user:// configs; sandbox dir required")
		quit(2)
		return
	if not _sandbox_dir.ends_with("/") and not _sandbox_dir.ends_with("\\"):
		_sandbox_dir += "/"
	if not is_restart:
		_cleanup_sandbox(_sandbox_dir)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(_sandbox_dir))
	arena=load("res://main.tscn").instantiate()
	arena.settings_store.set_base_dir(_sandbox_dir)
	root.add_child(arena)
	arena.set_physics_process(false)
	arena.diagnostic_mode=true
	arena.stage_motion=false
	arena.mode=1
	arena.arcade_match=false
	arena.round_config.merge({"hp":100,"time":99,"boxes":false,"step":false,"wins":1},true)
	arena.go("fight")
	if is_restart:
		check_saved_settings()
		_cleanup_sandbox(_sandbox_dir)
		quit(int(failures>0))
		return
	var rows=FileAccess.open(args[0]+"/air-and-reactions.tsv",FileAccess.WRITE)
	if rows==null:
		quit(2)
		return
	rows.store_line("profile\tslot\tcase\tkeys\tinitial_distance\tattack_wait\ttarget_wait\tattacker_x\tattacker_y\ttarget_x\ttarget_y\ttarget_damage\tparries\tpass")
	for item in AIR_CASES:
		for band in [[2,5],[9,13]]:
			for scenario in ["contact","out_of_range"]:
				var result=[]
				for attacker_wait in band:
					for target_wait in [0,2,4,7,9,12,15]:
						for distance in ([88,106,130,155,195,225,260] if scenario=="contact" else [1475]):
							var trial=air_trial(item[0],item[1],distance,attacker_wait,target_wait)
							if trial[-1]<=0.001 and scenario=="out_of_range" or trial[-1]>0.001 and scenario=="contact":
								if result.is_empty():result=trial
				var ok=not result.is_empty()
				var label="%s %s %s F%s"%[item[0],item[1],scenario,band]
				expect(ok,label)
				if ok:
					rows.store_line("%s\t%s\t%s\t%s\t%s\t%s\t%s\t%.2f\t%.2f\t%.2f\t%.2f\t%.2f\t0\t%s"%
						[item[0],arena.STAGE3C_COMMANDS[item[1]],scenario,str(arena.stage3c_command_keys(item[1],0)),result[0],result[1],result[2],result[3],result[4],result[5],result[6],result[7],ok])
	for profile in PROFILES:
		test_reactions(profile,rows)
	rows.close()
	test_settings()
	check_anchors(args[0])
	print("STAGE4_REGRESSION failures=",failures)
	quit(int(failures>0))

func air_trial(profile,slot,distance,attacker_wait,target_wait):
	arena.chosen=[1,0]
	var pair=arena.core_setup(distance)
	var a=pair[0]
	var b=pair[1]
	arena.test_profile(a,profile)
	var lead=maxi(attacker_wait,target_wait)
	for elapsed in lead:
		if elapsed==lead-attacker_wait:arena.taps[0]={"jump":true}
		if target_wait>0 and elapsed==lead-target_wait:arena.taps[1]={"jump":true}
		arena.core_step(1)
	if distance>1100:
		a.x=210
		b.x=a.x+distance
	if slot=="跳砍":a.face=-1
	if a.y>=0:return [distance,attacker_wait,target_wait,a.x,a.y,b.x,b.y,-1000.0]
	var coords=[a.x,a.y,b.x,b.y]
	var initial_hp=b.hp
	arena.test_keys(0,arena.stage3c_command_keys(slot,0))
	if a.move.get("move_id")!=a.moves[slot].move_id:return [distance,attacker_wait,target_wait,a.x,a.y,b.x,b.y,-1000.0]
	arena.core_step(110)
	return [distance,attacker_wait,target_wait]+coords+[initial_hp-b.hp]

func test_reactions(profile,rows):
	for scenario in ["open","late","guard"]:
		arena.chosen=[0 if profile.begins_with("fy") else 1,0]
		var pair=arena.core_setup(145 if profile=="fy2" else 90)
		var a=pair[0]
		var b=pair[1]
		arena.test_profile(a,profile)
		a.lg_analyze_cd=480
		var window=a.parry_window()
		if scenario=="guard":
			a.play("防御")
		else:
			arena.test_keys(0,["down","skill"])
			a.elapsed=(window.x if profile=="lg" else window.x-1) if scenario=="open" else window.y+2
			a.begin_combat_tick()
		var initial_hp=a.hp
		var measured_frame=a.elapsed+1
		var case_range=b.x-a.x
		if profile=="fy2" and scenario=="open":
			b.y=-42.0
			b.play("跳")
		var past=a.parry_count
		var source_damage=b.damage_dealt
		arena.strike_hit(b,a,{"power":34.0,"hitType":1,"slot":"砍1"})
		var parries=a.parry_count-past
		var damage=initial_hp-a.hp
		var ok=false
		if scenario=="open":
			ok=parries==1 and is_zero_approx(damage)
		elif scenario=="guard":
			ok=parries==0 and is_zero_approx(damage) and a.guard_meter<a.guard_meter_max and is_equal_approx(source_damage,b.damage_dealt)
		else:
			ok=parries==0 and damage>0
		expect(ok,profile+" SU "+scenario)
		rows.store_line("%s\tSU\t%s\t%s\t%.0f\t%d\t0\t%.2f\t%.2f\t%.2f\t%.2f\t%.2f\t%d\t%s"%
			[profile,scenario,"down+skill / injected J" if scenario!="guard" else "down / injected J",case_range,measured_frame,a.x,a.y,b.x,b.y,damage,parries,ok])
		arena.effects(0)
		if scenario=="open" and profile in ["fy2","lg2","lg3"]:
			var dispatched=not arena.shots.is_empty() if profile=="fy2" else not arena.front_vfx.is_empty()
			expect(dispatched,profile+" SU counter follow-up dispatched")

func key(code,pressed=true):
	var event=InputEventKey.new()
	event.keycode=code
	event.pressed=pressed
	arena._input(event)

func test_settings():
	expect(arena.DEFAULT_BINDINGS[0][4]==KEY_J,"1P default attack is KEY_J (74)")
	expect(arena.bindings[0][4]==KEY_J,"fresh 1P attack starts at KEY_J (74)")
	arena.go("settings")
	var old=ConfigFile.new()
	old.set_value("legacy","proof","retained")
	expect(old.save(_sandbox_dir+"keys.cfg")==OK,"settings old keys fixture")
	expect(old.save(_sandbox_dir+"settings.cfg")==OK,"settings old mix fixture")
	key(KEY_DOWN)
	key(KEY_ENTER)
	expect(arena.rebinding>=0,"keyboard focus activates binding")
	key(KEY_ESCAPE)
	expect(arena.rebinding==-1,"Esc cancels binding")
	arena.dispatch("bind4")
	key(arena.bindings[1][4])
	expect(arena.rebinding==4 and arena.settings_feedback.contains("冲突"),"cross-player conflict")
	key(KEY_H)
	expect(arena.bindings[0][4]==KEY_H,"1P change persisted")
	arena.dispatch("side")
	arena.dispatch("bind7")
	key(KEY_P)
	expect(arena.bindings[1][7]==KEY_P,"2P change persisted")
	arena.dispatch("undo_keys")
	expect(arena.bindings[1][7]==KEY_KP_4,"undo last change")
	arena.dispatch("default_keys")
	expect(arena.bindings==arena.DEFAULT_BINDINGS,"defaults")
	arena.dispatch("undo_keys")
	expect(arena.bindings[0][4]==KEY_H,"undo defaults")
	var mouse=InputEventMouseButton.new()
	mouse.position=Vector2(638,183)
	mouse.button_index=MOUSE_BUTTON_LEFT
	mouse.pressed=true
	arena._input(mouse)
	mouse.pressed=false
	arena._input(mouse)
	arena.set_volume(1,30)
	arena.set_volume(2,0)
	check_saved_settings()
	arena.go("fight")
	expect(arena.taps==[{},{}] and arena.held==[{},{}],"game input edge cleared")

func check_saved_settings():
	expect(arena.bindings[0][4]==KEY_H and arena.bindings[1][7]==KEY_KP_4,"saved key at startup")
	expect(arena.mix==[62,30,0],"saved volumes at startup "+str(arena.mix))
	for name in ["keys.cfg","settings.cfg"]:
		var config=ConfigFile.new()
		expect(config.load(_sandbox_dir+name)==OK and config.get_value("legacy","proof","")=="retained","retains old section "+name)
	print("STAGE4_SETTINGS_RECORD ",arena.bindings[0][4]," ",arena.mix)

func check_anchors(folder):
	var path=FileAccess.open(folder+"/c-anchor-projection.tsv",FileAccess.WRITE)
	if path==null:
		expect(false,"anchor TSV open")
		return
	path.store_line("atlas\tframe\tface\tzoom\tanchor_x\tanchor_y\tscreen_x\tscreen_y\tdifference_px")
	var calibration=arena.read_data("res://data/config/fighter-scale.json")
	var count=0
	var actors={}
	for atlas in arena.stage3c_installed:
		if arena.stage3c_installed[atlas].anchors.is_empty():continue
		var profile=atlas.get_slice("-",1)
		if not actors.has(profile):actors[profile]=arena.stage4_case(profile,160)[0]
		var a=actors[profile]
		var profile_scale=calibration.profiles[profile]
		for frame in arena.stage3c_installed[atlas].anchors:
			var coords=arena.stage3c_installed[atlas].anchors[frame]
			var anchor=Vector2(coords[0],coords[1])
			var foot=Vector2(arena.stage3c.actor_foot_runtime[0],arena.stage3c.actor_foot_runtime[1])
			var key="stage3c/"+atlas
			var sample={"key":key,"cell":int(frame),"foot":foot,"palm":anchor}
			var expected_scale=float(profile_scale.atlases[key].atlas_scale)
			count+=1
			for face in [-1,1]:
				a.face=face
				for zoom in [0.72,1.24]:
					arena.zoom_factor=zoom
					var origin=arena.pose_world_anchor(a,sample,"palm")
					var rendered=arena.scr(a.x,a.y+22).round()+(anchor-foot)*Vector2(face,1)*expected_scale*zoom
					var mapped=arena.scr(origin.x,origin.y+22)
					var delta=rendered.distance_to(mapped)
					expect(delta<=3.0,"anchor drift "+atlas+" "+frame)
					path.store_line("%s\t%s\t%d\t%.2f\t%.1f\t%.1f\t%.2f\t%.2f\t%.3f"%[atlas,frame,face,zoom,anchor.x,anchor.y,mapped.x,mapped.y,delta])
	path.close()
	expect(count==136,"anchor count "+str(count))

