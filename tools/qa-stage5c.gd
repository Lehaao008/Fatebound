extends SceneTree

var arena
var failures: Array[String] = []

func _initialize():
	call_deferred("run")

func expect(condition: bool, message: String):
	if not condition:failures.append(message)

func press(keys: Dictionary, held: Dictionary = {}, side: int = 0):
	arena.taps[side]=keys
	arena.held[side]=held
	arena.core_step(1)
	arena.held[side]={}

func run():
	arena=load("res://main.tscn").instantiate()
	root.add_child(arena)
	arena.set_physics_process(false)
	arena.mode=1
	arena.diagnostic_mode=true
	arena.stage_motion=false
	check_rhythm()
	check_fist_contact_and_root_anchor()
	check_mash_rates()
	check_mobility()
	check_theater()
	check_clashes()
	check_guard_and_wall()
	check_stages()
	var failures_before_assets := failures.size()
	check_assets()
	if "--require-stage5c-assets" in OS.get_cmdline_user_args() and failures.size() == failures_before_assets:
		print("STAGE5C_ASSETS_READY")
	check_skill_pacing()
	arena.queue_free()
	await process_frame
	for message in failures:push_error(message)
	if failures.is_empty():print("STAGE5C_ENGINE_PASS")
	quit(int(not failures.is_empty()))

func check_rhythm():
	for profile in ["fy","fy2","lg","lg2","lg3"]:
		for contact in [true,false]:
			arena.chosen=[0 if profile.begins_with("fy") else 1,0]
			var pair=arena.core_setup(900)
			var a=pair[0]
			var b=pair[1]
			arena.battle_qa.test_profile(a,profile)
			a.act("砍1")
			var total=0
			for index in 6:
				var action="砍%d"%(index+1)
				if a.action!=action:
					expect(false,"%s expected %s, got %s"%[profile,action,a.action])
					break
				var hits: Array=a.move.hit_frames
				var duration := int(a.move.frames)
				var expected := duration
				if index < 5:
					expected = int(hits[0]) + 1 if contact else int(a.move.min_chain_commit_tick) + a.rhythm.WHIFF_DELAY
				for age in duration:
					if age==int(hits[0]):a.move_clean_contact=contact
					a.update_input(b,{},{"attack":true})
					a.advance(b)
					total+=1
					if a.action!=action:
						expect(age+1==expected,"%s %s contact=%s beat=%d expected=%d"%[profile,action,contact,age+1,expected])
						break
				expect(a.action == ("站立" if index == 5 else "砍%d" % (index+2)), "%s %s completes" % [profile, action])
			expect(total == (77 if contact else 137), "%s contact=%s full chain duration %d" % [profile, contact, total])
			if contact:print("STAGE5C_CHAIN ",profile," ",total," ticks")
	var pair=arena.core_setup(1000)
	var a=pair[0]
	var other=pair[1]
	a.act("砍1")
	a.elapsed=int(a.move.hit_frames[0])+1
	a.move_clean_contact=true
	for label in ["招1","招2","招3","背身","砍技2","必杀","上必杀","超必杀","瞬步","跳"]:
		a.update_move_cancels()
		expect(not a.next.has(label),"Early cancel "+label)
	a.elapsed+=1
	a.update_input(other,{},{"attack":true})
	for label in ["招1","招2","招3","背身","砍技2","必杀","上必杀","超必杀","瞬步","跳"]:
		expect(a.next.has(label),"Cancel at hit+2 "+label)
	expect(a.action=="砍1" and a.queued_normal_slot=="砍2","Early chain should only buffer")

func check_fist_contact_and_root_anchor():
	var failures_before := failures.size()
	for profile in ["fy", "fy2", "lg", "lg2", "lg3"]:
		for segment in range(1, 7):
			var id := "E-%s-j%d" % [profile, segment]
			var frames: Array = arena.pixel_motion.get("stage5c/" + id, [])
			expect(not frames.is_empty(), "Missing normal atlas " + id)
			for cell in frames.size():
				var sample: Dictionary = arena.pose.stage5c_sample(id, cell)
				expect(is_equal_approx(sample.foot.x, 128.0), "%s cell %d root drift" % [id, cell])

		arena.chosen = [0, 1] if profile.begins_with("fy") else [1, 0]
		var pair: Array = arena.core_setup(96)
		var a = pair[0]
		var b = pair[1]
		arena.battle_qa.test_profile(a, profile)
		var distances: Array[float] = []
		for i in 260:
			var before: int = a.normal_hits
			var separation: float = absf(b.x - a.x)
			var chest := Vector2(clampf(b.x - a.face * 14.0, minf(a.x, b.x), maxf(a.x, b.x)), b.y - 58.0)
			press({"attack": true})
			if a.normal_hits & ~before:
				var limit := 84.0 if a.action == "砍1" else 72.0
				expect(separation <= limit, "%s %s connected at %.2f px (limit %.0f)" % [profile, a.action, separation, limit])
				distances.append(separation)
				var bursts: Array = arena.plugins.vfx._bursts
				expect(not bursts.is_empty() and bursts.back().slot == a.action and bursts.back().p.is_equal_approx(chest),
					"%s %s spark must land on the target's chest" % [profile, a.action])
			if arena.freeze_ticks > 0 and a.action in arena.Fighter.NORMAL_SLOTS and a.normal_contact_age >= 0:
				var segment: int = int(a.action.right(1))
				var peak: int = 7 if profile == "lg2" and segment < 6 else 9
				expect(arena.actor_pose(a).cell == peak, "%s %s frozen on peak cell %d" % [profile, a.action, peak])
			if a.normal_hits == 63: break
		expect(a.normal_hits == 63 and distances.size() == 6 and b.hp < b.hp_max,
			"%s: six hits through the arena input and collision pipeline" % profile)
		print("STAGE5C_NORMAL_HITS ", profile, " mask=", a.normal_hits, " spacing=", distances)

	var pair: Array = arena.core_setup(110)
	var a = pair[0]
	var b = pair[1]
	press({"attack": true})
	arena.core_step(int(a.move.frames))
	expect(b.hp == b.hp_max, "A jab outside body contact range must whiff")
	if failures.size() == failures_before:
		print("STAGE5C_FIST_CONTACT_AND_ROOT_ANCHOR_PASS check_fist_contact_and_root_anchor")

func check_mash_rates():
	for profile in ["fy","fy2","lg","lg2","lg3"]:
		arena.chosen=[0 if profile.begins_with("fy") else 1,0]
		var results=[]
		for interval in [1,15]:
			var pair=arena.core_setup(900)
			var a=pair[0]
			var b=pair[1]
			arena.battle_qa.test_profile(a,profile)
			a.act("砍1")
			var intervals=[]
			var last=0
			for tick in range(1,260):
				var previous=a.action
				a.move_clean_contact=true
				a.update_input(b,{},{"attack":true} if tick%interval==0 else {})
				a.advance(b)
				if a.action!=previous:
					intervals.append(tick-last)
					last=tick
					if a.action=="站立":break
			results.append(intervals)
		expect(results == [[7,7,8,9,10,36],[15,15,15,15,15,36]],
			"%s chain must commit promptly at 60 Hz and keep all six segments at 4 Hz: %s" % [profile,results])
		print("STAGE5C_MASH ",profile," 60Hz=",results[0]," 4Hz=",results[1])

func check_mobility():
	var pair=arena.core_setup(1050)
	var a=pair[0]
	var start=float(a.x)
	press({},{"left":true})
	expect(a.face==-1 and a.action=="走" and is_equal_approx(start-a.x,10.56),"Left sprint turns and starts")
	press({},{"left":true})
	expect(is_equal_approx(start-a.x,22.56),"Full sprint is 12 world px per tick")
	press({},{"right":true})
	expect(a.face==1 and a.vx>0 and a.sprint_pose.move_phase=="start","Right reversal starts immediately")
	arena.core_step(1)
	expect(a.sprint_pose.move_phase=="stop","First brake frame")
	press({"jump":true})
	expect(a.y<0 or a.jump_windup>0,"Jump cancels brake")
	for action in ["dash","down"]:
		pair=arena.core_setup(1100)
		a=pair[0]
		press({},{"right":true})
		press({action:true},{action:true})
		expect(a.action==("瞬步" if action=="dash" else "防御"),"First-tick sprint cancel "+action)
	pair=arena.core_setup(1150)
	a=pair[0]
	start=a.x
	press({"dash":true})
	arena.core_step(3)
	expect(is_equal_approx(a.x-start,480.0) and a.stamina==80.0 and a.invul==10,"480 px dash, four ticks, cost and immunity")
	pair=arena.core_setup(1150)
	a=pair[0]
	a.y=-160
	start=a.x
	press({"dash":true})
	arena.core_step(3)
	expect(is_equal_approx(a.x-start,440.0),"440 px air dash")
	pair=arena.core_setup(1150)
	a=pair[0]
	start=a.x
	press({"dash":true},{"down":true})
	arena.core_step(3)
	expect(is_equal_approx(a.x-start,500.0),"500 px ghost step")
	pair=arena.core_setup(250)
	a=pair[0]
	var b=pair[1]
	press({"dash":true},{"down":true})
	arena.core_step(3)
	expect(is_equal_approx(a.x,b.x+135.0),"Cross-up lands 135 px behind")
	pair=arena.core_setup(1150)
	a=pair[0]
	press({"down":true},{"down":true})
	a.stun=8
	press({"dash":true})
	expect(a.action=="瞬步" and a.stun==0 and a.stamina==80.0,"Guard-dash during blockstun")
	pair=arena.core_setup(1150)
	a=pair[0]
	a.play("被打")
	a.stun=25
	a.qi=99.99
	press({"dash":true})
	expect(a.stun>0 and a.qi<100.0,"Escape rejects insufficient Qi")
	a.qi=100.0
	press({"dash":true})
	expect(a.qi==0.0 and a.stun==0 and a.invul==17 and a.action=="瞬步","Hitstun escape 100 Qi and 18 ticks")

func check_theater():
	var cases=[[{"super":true},{}, "必杀",28,100.0],
		[{"super":true},{"up":true},"上必杀",28,100.0],
		[{"super":true,"jump":true}, {}, "空中必杀",28,100.0],
		[{"super":true},{"down":true},"超必杀",46,300.0]]
	for test in cases:
		var pair=arena.core_setup(350)
		var a=pair[0]
		var b=pair[1]
		var before=int(b.tick)
		press(test[0],test[1])
		expect(a.action==test[2] and a.qi==300.0-test[4],"Super command and Qi "+test[2])
		expect(arena.theater_state.get("duration",0)==test[3],"Theater duration "+test[2])
		arena.core_step(9)
		expect(is_equal_approx(arena.theater_state.get("dim_alpha",0.0),0.84 if test[3]==46 else 0.65),"Theater peak dim")
		expect(is_equal_approx(arena.theater_state.get("camera_zoom_boost",0.0),1.04 if test[3]==46 else 1.02),"Theater peak zoom")
		print("STAGE5C_FREEZE ",test[4]," Qi ",test[3]," ticks")
		arena.core_step(test[3]-10)
		expect(a.elapsed==0 and b.tick==before,"No simulation during "+test[2])
		arena.core_step(1)
		expect(a.elapsed==1,"Simulation resumes after "+test[2])

func check_clashes():
	var pair=arena.core_setup(96)
	var a=pair[0]
	var b=pair[1]
	a.qi=0.0
	b.qi=0.0
	a.act("砍1")
	b.act("砍1")
	a.elapsed=int(a.move.hit_frames[0])-1
	b.elapsed=int(b.move.hit_frames[0])-4
	var ax=float(a.x)
	var bx=float(b.x)
	arena.core_step(1)
	var expected_clash_qi: float = float(arena.Fighter.resolve_qi_economy(arena.v5_rules).get("clash_qi", 24.0))
	expect(arena.theater_state.get("duration",0)==10 and a.x==ax-96 and b.x==bx+96,"Melee clash within three ticks")
	expect(is_equal_approx(a.qi, expected_clash_qi) and is_equal_approx(b.qi, expected_clash_qi) and a.hp==a.hp_max and b.hp==b.hp_max,"Melee clash Qi without damage")
	arena.core_step(9)
	expect(not arena.theater.is_freezing(),"Ten ticks of clash freeze")
	pair=arena.core_setup(800)
	a=pair[0]
	b=pair[1]
	a.qi=0.0
	b.qi=0.0
	for side in 2:
		var direction=1 if side==0 else -1
		arena.cast_projectile(side,Vector2(1300+side*50,-60),Vector2(direction*65,0),Vector2(20,22),
			{"power":40,"hitType":1,"slot":"招1"},"test",35)
	arena.core_step(1)
	expect(arena.shots.is_empty() and is_equal_approx(a.qi, expected_clash_qi) and is_equal_approx(b.qi, expected_clash_qi),"Swept projectile clash")

func check_guard_and_wall():
	var pair=arena.core_setup(120)
	var a=pair[0]
	var b=pair[1]
	expect(is_equal_approx(b.guard_meter_max, 180.0) and is_equal_approx(b.guard_meter, 180.0), "Stage 9 guard meter max defaults to 180")
	var hit={"power":50,"hitType":1,"slot":"砍1"}
	var expected_drain: float = b.compute_guard_drain(a, "砍1", 50.0, 1, false)
	expect(expected_drain >= 8.0 and expected_drain <= 15.0, "Normal guard drain capped in 8..15")
	var hits_needed: int = int(ceil(b.guard_meter_max / expected_drain))
	for index in hits_needed:
		var prev_meter: float = b.guard_meter
		var prev_hp: float = b.hp
		b.play("防御")
		b.invul=0
		b.take_hit(a,hit)
		var is_crush: bool = index == hits_needed - 1
		if not is_crush:
			expect(is_equal_approx(b.guard_meter, maxf(0.0, prev_meter - expected_drain)), "Guard meter hit "+str(index))
			expect(is_equal_approx(b.hp, prev_hp) and not b.clean_hit, "Zero chip damage while guard holds "+str(index))
		else:
			expect(is_equal_approx(b.guard_meter, 0.0), "Guard meter depleted on crush")
	expect(b.stun==42 and b.clean_hit,"Guard crush has 42 ticks of stun")
	for _t in 42:
		b.advance(a)
	expect(b.stun==0 and is_equal_approx(b.guard_meter, b.guard_meter_max), "Guard meter refills to max after crush recovery")
	pair=arena.core_setup(120)
	a=pair[0]
	b=pair[1]
	var right_wall: float = float(arena.stage_data.right) - 120.0
	a.x=right_wall-140.0
	b.x=right_wall-5.0
	a.face=1
	b.take_hit(a,{"power":50,"hitType":5,"slot":"砍1","knockback":24})
	b.advance(a)
	expect(a.wall_bounce_spent and is_equal_approx(b.x, right_wall) and b.vy==-15.0 and b.vx==-8.0,"Right corner wall bounce")
	b.x=right_wall-5.0
	b.invul=0
	b.take_hit(a,{"power":50,"hitType":5,"slot":"砍1","knockback":24})
	b.advance(a)
	expect(b.vx>0.0,"Wall bounce only once per combo")
	a.combo_time=0
	a.advance(b)
	b.x=125.0
	a.x=260.0
	a.face=-1
	b.invul=0
	b.take_hit(a,{"power":50,"hitType":5,"slot":"砍1","knockback":24})
	b.advance(a)
	expect(a.wall_bounce_spent and b.x==120.0 and b.vy==-15.0 and b.vx==8.0,"Left corner wall bounce")

func check_stages():
	for index in 2:
		var stage:Dictionary=arena.stages[index]
		var wide_stage: bool = stage.right == 4400
		var expected_pan := 1800 if wide_stage else 1200
		expect(stage.left == 0 and (wide_stage or stage.right == 3200) and stage.layers.pan_limit == expected_pan
			and stage.layers.ground_parallax == 1.0, "Wide stage " + stage.id)
		var first_spawn := Vector2(stage.spawn[0][0], stage.spawn[0][1])
		var second_spawn := Vector2(stage.spawn[1][0], stage.spawn[1][1])
		if wide_stage:
			expect(stage.left < first_spawn.x and first_spawn.x < second_spawn.x and second_spawn.x < stage.right,
				"Stage spawn " + stage.id)
		else:
			expect(first_spawn == Vector2(1380, 555) and second_spawn == Vector2(1820, 555), "Stage spawn " + stage.id)
	var pair=arena.core_setup(519)
	for i in 90:arena.update_camera()
	var first=float(arena.zoom_factor)
	pair[1].x+=2.0
	arena.update_camera()
	expect(absf(first-arena.zoom_factor)<0.001,"No zoom cliff at 520 px")
	pair[0].x=0.0
	pair[1].x=float(arena.stage_data.right)
	for i in 140:arena.update_camera()
	expect(is_equal_approx(arena.zoom_factor, arena.camera_rig.ZOOM_FAR), "Wide zoom limit")

func check_assets():
	if "--require-stage4b-art" in OS.get_cmdline_user_args():
		var pending: Array = arena.battle_qa.stage4b_pending_art(true)
		expect(pending.is_empty(), "Stage 4B release coverage: " + ", ".join(pending))
		if pending.is_empty():
			print("STAGE4B_ART_READY")
	var pack_counts=[0,0]
	var stage5c_native=0
	for item in arena.stage5c_atlases.values():
		if int(item.get("pack", 0)) not in [3,4]:
			continue
		if item.kind == "body" and (item.id.ends_with("-air") or item.id.ends_with("-hit")):
			continue
		pack_counts[int(item.pack)-3]+=1
		if arena.stage5c_loaded.has(item.id):stage5c_native+=1
	expect(pack_counts==[28,26],"Stage 5C atlas manifest counts")
	var count=0
	for item in arena.stage4b_assets:
		if item.kind not in ["body_16","vfx_mega"]:continue
		var atlases:Dictionary=arena.pixel_motion if item.kind=="body_16" else arena.pixel_atlases
		if atlases.has("stage4b/"+item.id):count+=1
	expect(count==48,"All 48 Stage 5B sheets are usable")
	if "--require-stage5c-assets" in OS.get_cmdline_user_args():
		expect(stage5c_native==54,"All 54 Stage 5C PNGs required")
		for id in arena.stage5c_loaded:
			if arena.stage5c_atlases[id].has("pack"):
				expect(not arena.stage5c_loaded[id].is_empty(),"Missing per-frame anchors "+id)
		for profile in ["fy","fy2","lg"]:
			for segment in range(1,6):
				var id := "E-%s-j%d" % [profile,segment]
				expect(arena.stage5c_loaded.get(id,[]).size()==16,"Missing W2 atlas or anchors "+id)
		for profile in ["fy","fy2","lg","lg2","lg3"]:
			arena.chosen=[0 if profile.begins_with("fy") else 1,0]
			var fighter=arena.core_setup(1000)[0]
			arena.battle_qa.test_profile(fighter,profile)
			fighter.act("砍6")
			var strike_id := "E-%s-j6" % profile
			var link_id := "E-%s-link56" % profile
			var strike_key := "stage5c/" + strike_id
			var link_key := "stage5c/" + link_id
			var sample: Dictionary = arena.actor_pose(fighter)
			expect(sample.get("key", "") == strike_key, "Dedicated J6 " + profile)
			fighter.normal_previous = "砍5"
			var prefer_strike: bool = arena.stage5c_atlases.get(strike_id, {}).get("prefer_strike", false)
			if prefer_strike:
				expect(arena.stage5c_atlases.has(link_id), "Missing link56 registration " + profile)
				var marks: Array = arena.stage5c_loaded.get(link_id, [])
				expect(marks.size() == 16, "Missing link56 landmarks " + profile)
				for cell in marks.size():
					expect(marks[cell] is Dictionary and int(marks[cell].get("index", -1)) == cell,
						"Missing link56 landmark at cell %d for %s" % [cell, profile])
			# The 12-tick J6 windup rounds the preferred route to cells 2, 3, 3.
			var keys := [strike_key, strike_key, strike_key] if prefer_strike else [link_key, link_key, strike_key]
			var cells := [2, 3, 3] if prefer_strike else [2, 3, 2]
			for tick in cells.size():
				fighter.elapsed = tick
				sample = arena.actor_pose(fighter)
				expect(sample.get("key", "") == keys[tick] and sample.get("cell", -1) == cells[tick],
					"J6 transition %s tick %d expected %s cell %d, got %s cell %d" %
					[profile, tick, keys[tick], cells[tick], sample.get("key", ""), sample.get("cell", -1)])
			fighter.elapsed=int(fighter.move.hit_frames[0])+3
			expect(arena.normal_box(fighter).has_area(),"J6 fifth active tick "+profile)
			fighter.elapsed+=1
			expect(not arena.normal_box(fighter).has_area(),"J6 ends after five active ticks "+profile)
			var target=arena.fighters[1]
			expect(target.take_hit(fighter,{"power":fighter.move.damage,"hitType":fighter.move.hitType,
				"slot":"砍6","knockback":fighter.move.knockback}) and target.flight_age==1 and target.vy<=-15.0,
				"Single J6 launches "+profile)
		arena.chosen=[0,1]
	print("STAGE5C_ATLAS_SLOTS 102/102, STAGE5B_NATIVE ",count,"/48, STAGE5C_NATIVE ",stage5c_native,"/54")
	var a=arena.core_setup(1000)[0]
	a.act("砍6")
	expect(not arena.actor_pose(a).is_empty(),"Missing J6 keeps a valid pose")
	for cue in ["clash","heavy_hit","blade_swing","super_freeze","guard_crush","dash_whoosh"]:
		var stream=arena.impact_audio.variants[cue][0]
		expect(stream is AudioStreamWAV and stream.data.size()>1000,"Synthesized "+cue)

func check_skill_pacing():
	var score=arena.read_data("res://data/config/stage5c-combat.json").major_moves
	for profile in arena.combat_profiles:
		for move in arena.combat_profiles[profile].moves.values():
			if not score.has(move.move_id):continue
			var spec:Dictionary=score[move.move_id]
			expect(move.vfx_phases==spec.phases and move.hit_frames==spec.hits,"Three-phase score "+move.move_id)
	arena.chosen=[0,1]
	var a=arena.core_setup(1000)[0]
	press({"skill":true})
	expect(a.move.startup==16 and a.move.bolt_speed==20.0,"U windup and bolt speed")
	var release=int(a.move.hit_frames[0])
	expect(release in range(16,23),"U release within readable 16–22 tick range")
	arena.core_step(release-2)
	expect(arena.shots.is_empty(),"U remains in windup")
	arena.core_step(1)
	expect(arena.shots.size()==1 and absf(arena.shots[0].v)==20.0,"Readable U projectile release: elapsed=%d hits=%s style=%s shots=%s transition=%s"%[a.elapsed,a.move.hit_frames,a.move.style,arena.shots,arena.theater_state])

	a=arena.core_setup(1300)[0]
	arena.battle_qa.test_profile(a,"fy2")
	press({"super":true},{"down":true})
	arena.core_step(160)
	var releases=arena.stage3b_events.filter(func(event):return event.get("event","")=="sword_release")
	var schedule=releases.map(func(event):return int(event.elapsed))
	expect(schedule==[20,34,48,62,76],"Five distinct sword releases at 14-tick intervals: "+str(schedule))
	print("STAGE5C_FIVE_SWORDS ",schedule)
