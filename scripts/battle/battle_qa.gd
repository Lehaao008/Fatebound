extends RefCounted

var arena

func _init(owner):
	arena=owner

func test_keys(side,keys):
	while arena.freeze_ticks>0 or arena.slow_frames>0:arena._physics_process(1.0/60)
	for key in keys:
		var input=InputEventKey.new()
		input.keycode=arena.bindings[side][arena.KEYS.find(key)]
		input.pressed=true
		arena._input(input)
	arena._physics_process(1.0/60)
	for key in keys:
		var input=InputEventKey.new()
		input.keycode=arena.bindings[side][arena.KEYS.find(key)]
		input.pressed=false
		arena._input(input)

func test_jump_curve(side,extra):
	arena.new_round()
	var a=arena.fighters[side]
	if extra:
		test_keys(side,["jump"])
		for n in 10:arena._physics_process(1.0/60)
	var origin=a.y
	var apex=origin
	var first=-1
	var apex_tick=0
	var landing=0
	for step in 120:
		if step==0:test_keys(side,["jump"])
		else:arena._physics_process(1.0/60)
		if a.y<origin and first<0:first=step+1
		if a.y<apex:
			apex=a.y
			apex_tick=step+1
		arena.write_log("jump_curve hero=%d side=%d extra=%s elapsed=%d x=%.2f y=%.2f vy=%.2f pose=%s"%[a.hero,side,extra,step+1,a.x,a.y,a.vy,arena.fighter_pose(a)])
		if first>0 and a.y==0:
			landing=step+1
			break
	arena.write_log("jump_summary hero=%d side=%d extra=%s input_delay_steps=%d apex_from_first_motion=%d rise=%.2f landing_from_input=%d"%[a.hero,side,extra,first,apex_tick-first,origin-apex,landing])
	return first in [1,2] and landing>0 and origin-apex>70

func core_expect(errors,condition,message):
	if not condition:errors.append(message)

func core_step(frames):
	for n in frames:arena._physics_process(1.0/60)

func core_setup(distance):
	arena.new_round()
	var a=arena.fighters[0]
	var b=arena.fighters[1]
	a.x=900
	b.x=a.x+distance
	a.qi=300.0
	b.qi=300.0
	return [a,b]

func self_test():
	arena.diagnostic_mode=true
	arena.round_config={"hp":100,"time":99,"boxes":false,"step":false}
	arena.stage_motion=false
	arena.mode=1
	var errors=[]
	var pair=core_setup(480)
	var a=pair[0]
	var b=pair[1]
	test_keys(0,["dash","right"])
	core_expect(errors,is_equal_approx(a.x,962.0) and is_equal_approx(a.stamina,100.0-float(a.movement.dash_stamina_cost)),"瞬步首帧滑行及配置的耐力消耗")
	core_step(4)
	core_expect(errors,is_equal_approx(a.x,1210.0) and a.action=="瞬步","地面瞬步五帧位移 310")
	core_step(1)
	core_expect(errors,a.action=="站立" and a.pass_through_frames==4 and a.invul==6,"瞬步六帧收招并保留穿人和无敌")
	a.stamina=10
	var old_x=a.x
	test_keys(0,["dash"])
	core_expect(errors,is_equal_approx(a.x,old_x) and a.action!="瞬步","低耐力禁止瞬步")
	core_step(22)
	test_keys(0,["jump"])
	core_step(5)
	core_expect(errors,a.y<0 and a.jumps_used==1,"地面起跳")
	test_keys(0,["jump"])
	core_expect(errors,a.jumps_used==2,"允许二段跳")
	test_keys(0,["jump"])
	core_expect(errors,a.jumps_used==3,"允许三段跳")
	test_keys(0,["jump"])
	core_expect(errors,a.jumps_used==4,"允许四段跳")
	var vy=a.vy
	test_keys(0,["jump"])
	core_expect(errors,a.jumps_used==4 and a.vy>vy,"默认拒绝第五次跳跃")
	a.stamina=100
	old_x=a.x
	test_keys(0,["dash","right"])
	test_keys(0,["dash","right"])
	core_step(3)
	core_expect(errors,a.air_dashes_used==1 and is_equal_approx(a.x,old_x+270.0),"仅允许一次空中瞬步，五帧位移 270")
	core_step(120)
	core_expect(errors,a.y==0 and a.jumps_used==0 and a.air_dashes_used==0,"落地恢复空中移动次数")
	pair=core_setup(90)
	a=pair[0]
	b=pair[1]
	var standing=arena.torso_box(b).size.y
	b.play("防御")
	core_expect(errors,arena.torso_box(b).size.y<standing,"下蹲受击框未缩小")
	var old_hp=b.hp
	b.take_hit(a,{"power":100.0,"hitType":1,"slot":"砍1"})
	core_expect(errors,is_equal_approx(b.hp,old_hp-5) and is_equal_approx(b.stamina,65) and a.combo==0,"普通防御的磨血、耐力或连击计数不正确")
	b.stamina=10
	b.invul=0
	b.take_hit(a,{"power":100.0,"hitType":2,"slot":"砍1"})
	core_expect(errors,b.stamina==0 and b.stun==int(a.moves["砍1"].hitstun) and a.combo==1,"破防采用招式的命中硬直")
	b.play("击飞_倒")
	b.invul=5
	core_expect(errors,not arena.torso_box(b).has_area(),"倒地无敌受击框应为空")
	for hero in 2:
		arena.chosen=[hero,1-hero]
		pair=core_setup(88)
		a=pair[0]
		b=pair[1]
		b.x=b.right_edge
		a.x=b.x-95
		for n in 16:test_keys(0,["right"])
		test_keys(0,["attack"])
		for segment in range(1,6):
			var slot="砍"+str(segment)
			core_expect(errors,a.action==slot,"五连段未进入第 %d 段（角色 %d）"%[segment,hero])
			var contact=int(a.moves[slot].hit_frames[0])
			while a.action==slot and a.elapsed<contact-1:core_step(1)
			if segment<5:
				test_keys(0,["attack"])
				for n in 15:
					if a.action=="砍"+str(segment+1):break
					core_step(1)
			else:core_step(5)
		core_expect(errors,arena.minimum_spacing>=84 and a.normal_hits==31 and b.flight_age>0,"墙角未保持间距或五连段未全中（角色 %d）"%hero)
		pair=core_setup(94)
		a=pair[0]
		b=pair[1]
		arena.custom_strike(0,a.moves["派生3"],0)
		core_expect(errors,absf(a.x-b.x)>=84,"突刺穿入对手推挤框")
	arena.chosen=[0,1]
	pair=core_setup(90)
	a=pair[0]
	b=pair[1]
	test_keys(0,["attack"])
	core_step(12)
	core_expect(errors,a.river_water>=218,"万我普攻命中未攒水")
	pair=core_setup(180)
	a=pair[0]
	b=pair[1]
	b.lg_analyze_cd=480
	b.x=b.right_edge
	a.x=b.x-175
	test_keys(0,["skill"])
	core_step(66)
	core_expect(errors,b.hp<b.hp_max and absf(a.x-b.x)>=84 and a.face==1,"暗奇杀版边安全穿身")
	pair=core_setup(620)
	a=pair[0]
	b=pair[1]
	var count_before=arena.release_events
	test_keys(0,["down","super"])
	core_step(68)
	core_expect(errors,a.move.get("move_id")=="fy.si" and arena.sword_events.is_empty(),"常态 SI 为大手印")
	pair=core_setup(620)
	a=pair[0]
	test_revived(arena.fighters[0])
	count_before=arena.release_events
	test_keys(0,["down","super"])
	core_step(68)
	var swords=arena.shots.filter(func(shot):return shot.get("kind","")=="palm")
	core_expect(errors,arena.release_events-count_before==5 and swords.size()==5 and swords.back().track and swords.back().def.isBreakDef,"五指拳心剑五剑及末剑追踪破防")
	pair=core_setup(180)
	a=pair[0]
	b=pair[1]
	a.take_hit(b,{"power":1500.0,"hitType":1,"slot":"砍1"})
	core_step(1)
	core_expect(errors,a.rewound and a.hp==a.hp_max*0.5 and a.fy_phase2_timer>0 and arena.freeze_ticks>0 and arena.impact_audio.current_bgm=="fy_phase2","春秋蝉半血复活和演出")
	pair=core_setup(143)
	a=pair[0]
	b=pair[1]
	test_keys(1,["skill"])
	for n in 150:
		core_step(1)
		if b.combo>=2:break
	core_expect(errors,b.combo>=2 and a.hp<a.hp_max-70,"回旋龙牙未实现去回双段")
	pair=core_setup(300)
	a=pair[0]
	b=pair[1]
	test_keys(1,["super"])
	for n in 52:
		core_step(1)
		if arena.shots.any(func(shot):return shot.get("kind","")=="ground_wave"):break
	var ground=arena.shots.filter(func(shot):return shot.get("kind","")=="ground_wave")
	core_expect(errors,ground.size()==2 and ground[0].v<0 and ground[1].v>0 and ground[0].extent==Vector2(36,34),"撼世龙锤未生成双向贴地波")
	pair=core_setup(136)
	a=pair[0]
	b=pair[1]
	test_keys(1,["up","super"])
	for n in 72:
		core_step(1)
		if a.weakened==180:break
	core_expect(errors,a.weakened==180,"龙啸波未施加 180 帧易伤")
	pair=core_setup(170)
	a=pair[0]
	b=pair[1]
	test_keys(1,["attack","jump"])
	core_step(100)
	core_expect(errors,b.lg_phase==2 and b.transformed and b.hp<b.hp_max,"龙御上宾二阶段及寿元流失")
	b.hp=b.hp_max*0.14
	core_step(1)
	core_expect(errors,b.lg_phase==3 and b.lg_berserk==int(arena.v5_rules.lg_berserk_ticks) and is_equal_approx(b.hp,b.hp_max*0.35) and arena.impact_audio.current_bgm=="lg_sanqi","三气归来锁血、倒计时和演出")
	arena.freeze_ticks=0
	b.lg_berserk=1
	core_step(1)
	core_expect(errors,b.lg_exhausted and b.hp==1 and b.stun>=89,"三气散尽后进入寿尽")
	stage2_checks(errors)
	stage3a_checks(errors)
	stage3b_checks(errors)
	stage3c_checks(errors)
	stage4_checks(errors)
	stage4b_checks(errors)
	stage4d_checks(errors)
	stage4d_scale_checks(errors)
	print("模拟频率 ",Engine.physics_ticks_per_second," Hz；逐步计数 ",arena.trace_tick)
	if arena.combat_log:arena.combat_log.flush()
	for problem in errors:push_error(problem)
	if errors.is_empty():
		print("V5_CORE_PASS 第一阶段战斗规则与第二阶段街机、回放")
		if stage3a_missing().is_empty():
			print("STAGE3A_ART_READY")
			print("STAGE3A_PASS")
		else:print("STAGE3A_PENDING ",", ".join(stage3a_missing()))
		print("STAGE3A_GAMEPLAY_PASS")
		var missing=stage3b_missing()
		if missing.is_empty() and not arena.stage3b_manifest.get("fixture",false):print("STAGE3B_PASS")
		elif missing.is_empty():print("STAGE3B_FIXTURE_ASSETS_PASS")
		else:print("STAGE3B_PENDING\n", "\n".join(missing))
		print("STAGE3B_GAMEPLAY_PASS")
		print("STAGE3C_GAMEPLAY_PASS")
		var pending_c=stage3c_missing()
		if pending_c.is_empty():print("STAGE3C_ART_READY")
		else:print("STAGE3C_ART_PENDING ",", ".join(pending_c))
		print("STAGE4_UI_PASS")
		var pending_d=[]
		for item in arena.stage4.assets:
			if not arena.stage4_loaded.has(item.id):pending_d.append(item.id)
		if pending_d.is_empty():print("STAGE4_ART_READY")
		else:print("STAGE4_ART_PENDING ",", ".join(pending_d))
		print("STAGE4B_DEVELOPMENT_PASS")
		print("STAGE4D_CORE_AND_SCALE_PASS")
		var pending_e=stage4b_pending_art()
		if pending_e.is_empty():print("STAGE4B_ART_READY")
		else:print("STAGE4B_ART_PENDING ",", ".join(pending_e))
	arena.get_tree().quit(0 if errors.is_empty() else 5)

func stage3a_missing():
	var missing=[]
	for group in [[arena.stage3a.actor_atlases,arena.pixel_motion],[arena.stage3a.effect_atlases,arena.pixel_atlases],[arena.stage3a.wangting_layers,arena.pics]]:
		for name in group[0]:
			if not group[1].has("stage3a/"+name):missing.append("art/pixel/stage3a/"+name+".png")
	if not arena.stage3a.get("reference_received",false):missing.append("A01-scale-reference.png")
	if arena.stage3a.get("palms_atlas_px",[]).size()!=8:missing.append("A08-palms.json")
	return missing

func stage3b_missing():
	var missing=[]
	var records=arena.stage3b_manifest.get("sheets",{})
	for code in arena.stage3b.sheets:
		var item=arena.stage3b.sheets[code]
		var key="stage3b/"+item.key
		var path="res://art/pixel/"+key+".png"
		var cache=arena.pixel_motion if item.type=="actor" else arena.pixel_atlases
		var record=records.get(code,{})
		if not cache.has(key) or not ResourceLoader.exists(path) or record.get("runtime","")!=path or str(record.get("source_sha256","")).length()!=64:
			missing.append("%s %s → %s"%[code,path,item.slots])
		if item.has("anchor_cells"):
			var points=arena.stage3b_anchors.get(item.key,{})
			var anchor_hash=arena.stage3b_manifest.get("anchor_sha256",{}).get(item.key,"")
			if anchor_hash.length()!=64 or not item.anchor_cells.all(func(cell):return points.get(str(int(cell)),[]).size()==2):
				missing.append("%s %s → %s"%[code,item.anchor_file,item.slots])
	return missing

func stage3b_events_named(name):
	return arena.stage3b_events.filter(func(event):return event.event==name)

func stage3b_checks(errors):
	arena.mode=1
	arena.training=false
	arena.arcade_match=false
	arena.stage_index=0
	arena.stage_data=arena.stages[0]
	arena.round_config={"hp":100,"time":99,"qi":300,"boxes":false,"step":false}
	arena.chosen=[0,1]
	for side in 2:
		for slot in ["砍技1","砍技2","派生3","派生4"]:
			for outcome in ["hit","guard","miss"]:
				var pair=core_setup(380 if outcome=="miss" and slot.begins_with("砍") else 96)
				var attacker=pair[side]
				var target=pair[1-side]
				target.lg_analyze_cd=480
				var keys=["up","attack"] if slot=="砍技2" else ["down","right" if side==0 else "left","attack"]
				if slot.begins_with("派生"):
					var segment=int(slot.right(1))
					attacker.play("砍"+str(segment))
					attacker.elapsed=int(attacker.move.hit_cancel_window[0])-1
					attacker.move_clean_contact=true
					attacker.contact=true
					attacker.register_route_contact(attacker.action)
					attacker.route_tick=attacker.tick+6
					keys=["skill" if segment==3 else "super"]
					if outcome=="miss":target.x=attacker.x+attacker.face*390
				if outcome=="guard":arena.held[1-side]={"down":true}
				test_keys(side,keys)
				core_expect(errors,attacker.action==slot,"Stage 3B P%d 实际输入未启动 %s"%[side+1,slot])
				core_step(50)
				var strikes=stage3b_events_named("strike").filter(func(e):return e.slot==slot)
				var results=stage3b_events_named("melee_result")
				var times=strikes.map(func(e):return e.elapsed)
				core_expect(errors,times==([9] if slot.begins_with("砍") else [11,23]),
					"Stage 3B P%d %s 标记错误 %s"%[side+1,slot,times])
				core_expect(errors,results.size()==strikes.size() and results.all(func(e):return e.result==outcome),
					"Stage 3B P%d %s %s %s"%[side+1,slot,outcome,results])
				print("stage3b melee P%d %s %s marks=%s hp=%.2f"%[side+1,slot,outcome,times,target.hp])
		for follow in ["attack","skill"]:
			var pair=core_setup(89)
			var a=pair[side]
			var b=pair[1-side]
			b.x=b.right_edge if side==0 else b.left_edge
			a.x=b.x-89*a.face
			test_keys(side,["up","attack"])
			core_step(8)
			core_expect(errors,a.move_clean_contact and b.y<0 and b.vy<0,"P%d 上挑须真实浮空"%[side+1])
			test_keys(side,["jump"])
			core_step(2)
			var hp=b.hp
			test_keys(side,[follow])
			core_expect(errors,a.action==("跳砍" if follow=="attack" else "跳招"),"P%d 上挑需可接空中 %s"%[side+1,follow])
			var heights=Vector2(a.y,b.y)
			core_step(31)
			print("stage3b follow P%d %s y=%s hp=%.2f→%.2f"%[side+1,follow,heights,hp,b.hp])
			core_expect(errors,b.hp<hp,"P%d 上挑后空中 %s 判定未相交"%[side+1,follow])

	for scenario in ["double","guard","miss"]:
		var pair=core_setup(650 if scenario=="miss" else 143)
		if scenario=="guard":arena.held[0]={"down":true}
		test_keys(1,["skill"])
		core_step(180)
		var contacts=stage3b_events_named("fang_contact")
		var legs=contacts.map(func(e):return e.leg)
		core_expect(errors,stage3b_events_named("fang_release").size()==1 and stage3b_events_named("fang_return").size()==1
			and legs==([] if scenario=="miss" else [1,2]),"龙牙去程／回程结算 %s %s"%[scenario,legs])
		core_expect(errors,contacts.all(func(e):return e.guard==(scenario=="guard")),"龙牙格挡必须来自实际接触")
		print("stage3b fang ",scenario," legs=",legs," hp=",pair[0].hp)
	var reflected=core_setup(143)
	test_keys(1,["skill"])
	core_step(5)
	test_keys(0,["down","skill"])
	core_step(105)
	var reflections=stage3b_events_named("fang_reflect")
	core_expect(errors,reflections.size()==1 and reflections[0].side==0 and reflections[0].leg==1
		and stage3b_events_named("fang_return").is_empty() and stage3b_events_named("fang_reflected_contact").size()==1
		and reflected[0].hp==1000 and reflected[1].hp<1000,"龙牙首程弹反后仅结算新所有者的飞行")
	print("stage3b fang reflect=%s hp=%s"%[reflections,[reflected[0].hp,reflected[1].hp]])
	for outcome in ["near","far","guard","air","edge","interrupt"]:
		var pair=core_setup(300 if outcome in ["far","guard","air"] else 115)
		var a=pair[1]
		var b=pair[0]
		b.lg_analyze_cd=480
		if outcome=="edge":
			b.x=b.left_edge
			a.x=b.x+100
		if outcome=="guard":arena.held[0]={"down":true}
		test_keys(1,["super"])
		if outcome=="interrupt":
			a.hp=155
			test_keys(0,["attack"])
		elif outcome=="air":
			core_step(27)
			test_keys(0,["jump"])
		core_step(180)
		var impacts=stage3b_events_named("hammer_impact")
		var waves=stage3b_events_named("hammer_wave")
		var hits=stage3b_events_named("hammer_wave_contact")
		core_expect(errors,waves.size()==(0 if outcome=="interrupt" else 2) and impacts.size()==(0 if outcome=="interrupt" else 1),
			"龙锤 %s 必须只在 F23 生成双波"%outcome)
		if outcome=="near":core_expect(errors,not impacts.is_empty() and impacts[0].contact,"龙锤近处砸击")
		if outcome=="far":core_expect(errors,not impacts.is_empty() and not impacts[0].contact and hits.size()==1,"远处只由地波命中")
		if outcome=="guard":core_expect(errors,hits.size()==1 and hits[0].guard and b.hp>990,"地波可格挡并只扣磨血")
		if outcome=="air":core_expect(errors,b.hp==1000,"跳过龙锤地波")
		if outcome=="edge":core_expect(errors,arena.shots.is_empty(),"龙锤到版边后弹体清除")
		if outcome=="interrupt":core_expect(errors,a.lg_phase==3,"龙锤霸体期间失血触发三气归来中断")
		print("stage3b hammer %s impact=%s waves=%d wave_hits=%d hp=%.2f"%[outcome,impacts,waves.size(),hits.size(),b.hp])
	for scenario in ["hit","guard","miss"]:
		var awakened=core_setup(275 if scenario=="guard" else 380)
		if scenario=="miss":
			awakened[0].x=480
			awakened[1].x=1840
		awakened[0].hp=0
		core_step(1)
		if scenario=="guard":arena.held[1]={"down":true}
		test_keys(0,["down","super"])
		core_step(350)
		var releases=stage3b_events_named("sword_release")
		var terminal=arena.sword_events.filter(func(e):return e[3] in ["hit","guard","miss"]).map(func(e):return e[3])
		core_expect(errors,awakened[0].rewound and releases.map(func(e):return e.elapsed)==[11,19,27,35,47],"白发五剑必须依照五个释放标记")
		var expected=terminal.count("miss")==5 if scenario=="miss" else scenario in terminal
		core_expect(errors,terminal.size()==5 and expected,"白发五剑 %s 分支结算 %s"%[scenario,terminal])
		print("stage3b white five ",scenario," ",terminal," target_hp=",awakened[1].hp)
	if stage3b_missing().is_empty():stage3b_check_poses(errors)

func stage3b_check_poses(errors):
	var pair=core_setup(400)
	for definition in arena.stage3b.poses:
		var f=pair[0 if definition.hero=="fy" else 1]
		if definition.hero=="fy" and definition.slot=="超必杀" and int(definition.form)==0:continue
		if definition.hero=="fy" and definition.slot=="超必杀":test_revived(f)
		f.play(definition.slot)
		f.form=int(definition.form)
		f.stun=1 if definition.slot=="受击" else 0
		f.action="被打" if definition.slot=="受击" else definition.slot
		f.elapsed=1
		var times=definition.timeline.map(func(step):return step[0]) if definition.timeline is Array else arena.stage3a.sword_release_elapsed.map(func(t):return t+1)
		if times.is_empty():times=[1]
		for age in times:
			f.elapsed=int(age)
			var sample=arena.stage3b_pose(f)
			var key=definition.atlas if definition.atlas.begins_with("stage3a/") else "stage3b/"+definition.atlas
			core_expect(errors,sample.get("key","")==key and sample.has("texture"),"PCK 选格 %s/%s/%s F%d"%[definition.hero,definition.form,definition.slot,age])
			print("stage3b pose ",definition.hero,"/",definition.form,"/",definition.slot," F",age," ",sample.get("key","-")," #",sample.get("cell",-1))
			for anchor in ["palm","ground"]:
				if not sample.has(anchor):continue
				f.face=1
				var forward=arena.pose_world_anchor(f,sample,anchor)
				f.face=-1
				var reverse=arena.pose_world_anchor(f,sample,anchor)
				core_expect(errors,is_equal_approx(forward.x+reverse.x,2*f.x) and is_equal_approx(forward.y,reverse.y),"锚点镜像 "+key)
		core_expect(errors,arena.pixel_pose(f,true)!=arena.actor_pose(f).get("texture"),"胜利姿势优先 "+definition.atlas)
		if definition.slot=="受击":
			var reaction=int(definition.reaction_offset)
			for age in 4:
				f.action="被打" if age<2 else ("击飞" if age==2 else "击飞_落")
				f.impact_type=2 if age==1 else age
				f.hurt_elapsed=0
				f.y=-26 if age>=2 else 0
				f.vy=-10 if age==2 else 10
				var sample=arena.actor_pose(f)
				core_expect(errors,sample.get("cell",-1)==reaction+age,"PCK 受击格 "+definition.hero)
				print("stage3b reaction ",definition.hero," ",f.action," #",sample.get("cell",-1))
			f.hurt_elapsed=0
			f.y=0
		f.action="招2"
		core_expect(errors,arena.stage3b_pose(f).is_empty(),"弹反姿势优先 "+definition.atlas)

func stage3a_checks(errors):
	arena.arcade_match=false
	arena.mode=1
	arena.training=false
	arena.round_config={"hp":100,"time":99,"qi":300,"boxes":false,"step":false}
	arena.chosen=[0,1]
	var hit={"power":100.0,"hitType":1,"slot":"砍1"}
	var rules=arena.v5_rules
	var first=int(rules.river_parry_first_tick)
	var last=int(rules.river_parry_last_tick)
	var counter=float(rules.river_parry_counter_damage)+minf(100.0*rules.river_parry_reflect_multiplier,rules.river_parry_reflect_cap)
	var water_after_cast=200.0-float(rules.river_parry_water_cost)
	for frame in [first-1,first,last,last+1,121]:
		var pair=core_setup(122)
		var a=pair[0]
		var b=pair[1]
		test_keys(0,["down","skill"])
		core_step(frame-1)
		var success=frame in [first,last]
		a.take_hit(b,hit)
		var expected_water=water_after_cast+float(rules.river_parry_water_refund) if success else water_after_cast
		core_expect(errors,is_equal_approx(a.hp,1000 if success else 900) and is_equal_approx(b.hp,1000-counter if success else 1000)
			and a.parry_count==int(success) and is_equal_approx(a.river_water,expected_water),"逆流边界 F%d"%frame)
		print("parry F%d hp=%.1f attacker_hp=%.1f river=%.1f count=%d"%[frame,a.hp,b.hp,a.river_water,a.parry_count])
		if success:
			a.take_hit(b,hit)
			core_expect(errors,a.parry_count==1 and a.hp==900,"短窗只能接住一个事件")
	var threshold=int(rules.river_parry_min_water)
	for water in [threshold-1,threshold]:
		var pair=core_setup(110)
		var a=pair[0]
		a.river_water=water
		test_keys(0,["down","skill"])
		core_expect(errors,(a.action=="招2")==bool(water==threshold),"逆流河水门槛")
		if water==threshold:
			core_expect(errors,a.river_water==threshold-float(rules.river_parry_water_cost),"逆流起手耗水")
			core_step(first-1)
			a.take_hit(pair[1],hit)
			core_expect(errors,not a.river_sealed and a.river_water==float(rules.river_parry_water_refund),"逆流成功返还河水")
	var expiry=core_setup(120)[0]
	test_keys(0,["down","skill"])
	core_step(int(rules.river_parry_duration_ticks)-1)
	core_expect(errors,expiry.action=="招2" and expiry.river_water==water_after_cast,"逆流空挥持续时间及耗水")
	test_keys(0,["down","skill"])
	core_expect(errors,expiry.action!="招2","逆流收招后仍受冷却限制")
	test_keys(0,["right","jump"])
	core_expect(errors,expiry.y<0 and expiry.river_parry_state()=="","逆流收招可接方向跳")
	for miss in [false,true]:
		var pair=core_setup(118)
		var a=pair[0]
		var b=pair[1]
		test_keys(0,["down","skill"])
		core_step(3)
		arena.cast_projectile(1,Vector2(a.x+17,-58),Vector2(-22,0),Vector2(14,16),hit,"test",30)
		core_step(1)
		core_expect(errors,a.parry_count==1 and arena.shots.size()==1 and arena.shots[0].side==0 and arena.shots[0].v>0 and b.hp==1000,"飞弹应在接触时换边和反向")
		if miss:b.x=1700
		core_step(105)
		core_expect(errors,(b.hp==1000)==miss,"反射应在返程接触时结算，落空时原施法者血量不变")
		print("reflection miss=%s original_hp=%.1f defender_hp=%.1f parries=%d"%[miss,b.hp,a.hp,a.parry_count])
	var dragon_pair=core_setup(118)
	test_keys(1,["down","skill"])
	core_step(5)
	dragon_pair[1].take_hit(dragon_pair[0],hit)
	core_expect(errors,dragon_pair[1].parry_count==1 and dragon_pair[0].hp==1000-100.0*rules.river_parry_reflect_multiplier,"龙公原弹反窗口")
	for side in 2:
		for direction in [-1,1]:
			var pair=core_setup(520)
			var f=pair[side]
			var start=f.x
			arena.held[side]={"right":true} if direction==1 else {"left":true}
			core_step(60)
			arena.held[side]={}
			var speed=float(f.movement.ground_velocity_world if direction==f.face else f.movement.ground_back_velocity_world)
			core_expect(errors,is_equal_approx(f.x-start,direction*speed*29.75),"地面移动 P%d 方向%d"%[side+1,direction])
			print("run side=%d direction=%d delta=%.2f"%( [side,direction,f.x-start] ))
		var pair=core_setup(480)
		var a=pair[side]
		var start=a.x
		test_keys(side,["left","jump"] if side else ["right","jump"])
		var peak=0.0
		var landing=0
		var apex=0
		for frame in range(2,61):
			core_step(1)
			if a.y<peak:
				peak=a.y
				apex=frame
			if a.y==0:
				landing=frame
				break
		core_expect(errors,apex in [15,16,17,18,19] and landing>=27 and landing<=46 and peak<=-88 and peak>=-115
			and a.landing_frames==0 and (a.x-start)*(1 if side==0 else -1)>0,"普通方向跳高度、落地步和横向")
		print("jump side=%d apex_tick=%d height=%.2f land_tick=%d recovery_ticks=%d"%[side,apex,-peak,landing,a.landing_frames])
		for button in ["attack","jump"]:
			pair=core_setup(550)
			a=pair[side]
			test_keys(side,["dash"])
			core_step(2)
			test_keys(side,[button])
			core_expect(errors,a.action=="砍1" if button=="attack" else a.y<0,"瞬步第 4 帧应允许 "+button)
	for side in 2:
		for segment in [3,4]:
			for scenario in ["hit","early_hit","early_guard","low_qi","guard","direction","expired"]:
				var pair=core_setup(120)
				var f=pair[side]
				var other=pair[1-side]
				f.play("砍"+str(segment))
				f.elapsed=int(f.move.cancel_window[1] if scenario=="expired" else f.move.cancel_window[0])-int(scenario!="expired")
				if scenario in ["early_hit","early_guard"]:f.elapsed-=2
				if scenario in ["guard","early_guard"]:other.play("防御")
				other.take_hit(f,{"power":40.0,"hitType":1,"slot":f.action})
				if scenario=="low_qi":f.qi=0.0
				if scenario in ["hit","early_hit","low_qi","direction"]:f.route_tick=f.tick+6
				if scenario=="expired":f.route_index=-1
				var direction={"right":true} if scenario=="direction" else {}
				f.update_input(other,direction,{"skill":true} if segment==3 else {"super":true})
				var expected=scenario in ["hit","early_hit","low_qi"]
				core_expect(errors,(f.action=="派生"+str(segment))==expected,"派生 P%d J%d %s"%[side+1,segment,scenario])
				print("normal follow side=%d J%d %s -> %s"%[side,segment,scenario,f.action])
	var spacing=core_setup(120)
	var challenger=spacing[0]
	var target=spacing[1]
	challenger.play("砍1")
	challenger.elapsed=int(challenger.move.hit_frames[0])-1
	var edge=float(arena.v5_rules.normal_ranges[0])+arena.torso_box(target).size.x/2
	target.x=challenger.x+edge-0.01
	core_expect(errors,arena.normal_box(challenger).intersects(arena.torso_box(target)),"普攻边缘内应命中")
	target.x=challenger.x+edge+0.01
	core_expect(errors,not arena.normal_box(challenger).intersects(arena.torso_box(target)),"普攻边缘外应落空")
	var old_overlay=arena.last_replay
	arena.last_replay={"rules_version":2}
	arena.start_replay()
	core_expect(errors,not arena.replay_mode and arena.replay_feedback.contains("2"),"旧规则应显示版本原因")
	arena.last_replay=old_overlay
	arena.replay_feedback=""
	var interrupt_pair=core_setup(300)
	var interrupted=interrupt_pair[0]
	test_revived(interrupted)
	test_keys(0,["down","super"])
	core_step(5)
	interrupted.take_hit(interrupt_pair[1],hit)
	core_step(100)
	core_expect(errors,interrupted.qi==300.0 and arena.sword_events.is_empty(),"五剑在首次释放前遭打断应保留气")
	var guarding=core_setup(335)
	test_revived(guarding[0])
	arena.held[1]={"down":true}
	test_keys(0,["down","super"])
	core_step(11)
	core_expect(errors,guarding[0].unpaid_cost==0 and guarding[0].qi<1,"首剑发射必须实扣 300 气")
	core_step(430)
	core_expect(errors,arena.sword_events.any(func(e):return e[3]=="guard") and arena.sword_events.any(func(e):return e[2]==5 and e[3]=="hit"),"五剑普通剑可格挡，末剑仍破防")
	arena.chosen=[0,0]
	var simultaneous=core_setup(500)
	for f in simultaneous:test_revived(f)
	test_keys(0,["down","super"])
	test_keys(1,["down","super"])
	core_step(78)
	var opposing=arena.sword_events.filter(func(e):return e[3]=="release" and e[2]==1)
	core_expect(errors,opposing.size()==2 and opposing[0][0]==0 and opposing[1][0]==1 and absf(opposing[0][5].x+opposing[1][5].x-simultaneous[0].x-simultaneous[1].x)<0.01,"镜像同时施放必须独立记录且对称投影")
	arena.chosen=[0,1]
	var assistance=core_setup(490)
	assistance[0].assist=2
	var count_before=arena.release_events
	test_keys(0,["assist"])
	core_step(100)
	core_expect(errors,arena.release_events-count_before==5 and arena.sword_events.is_empty() and assistance[0].qi==300.0,"秦百胜的飞剑与角色施法独立")
	var pair=core_setup(380)
	var a=pair[0]
	test_revived(a)
	test_keys(0,["down","super"])
	core_step(430)
	var releases=arena.sword_events.filter(func(e):return e[3]=="release")
	var finishes=arena.sword_events.filter(func(e):return e[3] in ["hit","guard","miss"])
	core_expect(errors,releases.size()==5 and finishes.size()==5,"五剑需各记一次释放及结果")
	for event in arena.sword_events:print("five_swords ",event)
	if stage3a_missing().is_empty():
		a.play("超必杀")
		for elapsed in arena.stage3a.sword_release_elapsed:
			a.elapsed=int(elapsed)+1
			var sample=arena.actor_pose(a)
			core_expect(errors,sample.has("palm") and arena.pixel_pose(a)==sample.texture,"白发五剑身体与掌心共用格")
		for name in arena.stage3a.wangting_layers:
			core_expect(errors,arena.pics["stage3a/"+name].get_width()>0,"王庭可加载 "+name)

func stage2_checks(errors):
	core_expect(errors,arena.pics.has("ui/hp_frame") and arena.pics.has("ui/qi_frame") and arena.pics.has("ui/river_frame") and arena.pics.has("ui/timer_frame") and arena.pics.has("face_fy") and arena.pics.has("face_lg"),"V2 HUD、气槽及头像未加载")
	for name in ["stage2-fy-phase2","stage2-air-throw","stage2-assists"]:
		core_expect(errors,ResourceLoader.exists("res://art/pixel/"+name+".png") and arena.pixel_motion.get(name,[]).size()==12,"S2 人物图集缺失 "+name)
	for name in ["vfx_assists","title_bg","stage_wangting","stage_tianting","ui_select_kit"]:
		var loaded=arena.pixel_atlases.has(name) if name=="vfx_assists" else arena.pics.has(name)
		core_expect(errors,ResourceLoader.exists("res://art/pixel/"+name+".png") and loaded,"S2 运行图集缺失 "+name)
	core_expect(errors,arena.stage_picture(0)=="stage_wangting" and arena.stage_picture(1)=="stage_tianting","S2 舞台路由")
	print("STAGE2_PACK_ASSETS_PASS")
	core_expect(errors,arena.art_v4.is_empty(),"发行路线仍同步加载旧 art/v4 图集")
	arena.chosen=[0,1]
	var pair=core_setup(130)
	var a=pair[0]
	var b=pair[1]
	var combat=arena.pixel_motion.get("fy-combat",[])
	if combat.size()==12:
		for slot in ["招1","招2","招3","必杀","上必杀","超必杀"]:
			a.play(slot)
			for i in a.move.frames:
				a.elapsed=i
				core_expect(errors,arena.pixel_pose(a)!=combat[11],"常态方源的 "+slot+" 串播魔尊帧")
		test_revived(a)
		a.play("超必杀")
		a.elapsed=int(a.move.frames*0.5)
		var white_five=arena.pixel_motion.get("stage3b/fy-awakened-five",arena.pixel_motion.get("stage2-fy-phase2",[]))
		core_expect(errors,arena.pixel_pose(a) in white_five,"二阶段超必杀须使用可用的白发图集")
	else:errors.append("V2 角色动作图集缺失")
	a.assist=2
	a.update_input(b,{},{"assist":true})
	core_expect(errors,a.signal_fx.any(func(e):return e[0]=="assist" and e[1]==4),"秦百胜未接入常规援护输入")
	arena.go("select")
	arena.selected_slot=1
	arena.dispatch("assist2")
	arena.dispatch("stage_next")
	core_expect(errors,arena.supports[1]==2 and arena.selected_stage==1,"选人界面的援护与地图命令")
	arena.round_config.wins=2
	arena.mode=1
	arena.begin_match()
	var frozen_position=arena.fighters[0].x
	arena.held[0]={"right":true}
	core_step(74)
	core_expect(errors,arena.round_intro_ticks==1 and arena.fighters[0].x==frozen_position and arena.time_left==arena.current_time*60,"开场 75 帧锁定输入和计时")
	core_step(1)
	arena.fighters[0].qi=160.0
	arena.fighters[1].qi=80.0
	arena.fighters[1].hp=0
	arena.fighters[1].lg_exhausted=true
	core_step(1)
	core_expect(errors,arena.round_wins==[1,0] and arena.round_over_ticks==45,"首局没有进入 45 帧 KO")
	core_step(45)
	core_expect(errors,arena.round_index==2 and arena.fighters[0].qi==0.0 and arena.fighters[1].qi==0.0 and arena.fighters[1].hp==arena.fighters[1].hp_max,"下一局恢复满血并从零气开始")
	core_step(75)
	arena.fighters[0].rewound=true
	arena.fighters[0].hp=0
	core_step(46)
	core_expect(errors,arena.round_index==3 and arena.round_wins==[1,1],"决胜局进入条件不正确")
	core_step(75)
	arena.fighters[1].hp=0
	arena.fighters[1].lg_exhausted=true
	core_step(46)
	core_expect(errors,arena.view=="result" and arena.match_winner==0 and arena.round_wins==[2,1],"两胜终局判定失败")
	arena.round_config.time=6
	arena.round_config.wins=1
	arena.mode=0
	arena.begin_match()
	core_step(75)
	test_keys(0,["right","assist"])
	test_keys(0,["down","super"])
	for t in 800:
		if arena.view=="result":break
		if t%38==0:test_keys(0,["attack"])
		if t%73==0 and arena.view=="fight":test_keys(0,["dash","right"])
		core_step(1)
	core_expect(errors,arena.view=="result" and not arena.last_replay.is_empty(),"一局定胜未生成复盘")
	if arena.last_replay.is_empty():return
	var expected=replay_snapshot()
	core_expect(errors,arena.projectile_serial>0 and not arena.profile_events.is_empty(),"正式回放记录形态和弹体序号")
	var serialized=JSON.stringify(arena.last_replay)
	arena.start_replay()
	core_expect(errors,arena.replay_mode and arena.stage_index==1 and arena.supports[1]==2,"回放未恢复地图和援护")
	for attempt in 2:
		for t in 2500:
			if arena.view!="fight":break
			core_step(1)
		if expected!=replay_snapshot() or arena.view!="result":
			arena.write_log("replay mismatch view=%s expected=%s actual=%s"%[arena.view,expected,replay_snapshot()])
		core_expect(errors,arena.view=="result" and expected==replay_snapshot() and JSON.stringify(arena.last_replay)==serialized,"实况与第 %d 次回放不一致"%(attempt+1))
		if attempt==0:arena.start_replay()
	arena.exit_replay()
	core_expect(errors,arena.view=="title" and not arena.replay_mode,"退出回放未返回主菜单")
	var sparse=arena.MatchReplay.new()
	for i in 180*60:
		var down=[{"right":i%90<40},{"left":i%90<35}]
		var pressed=[{"attack":i%21==0},{"jump":i%60==0}]
		sparse.record(down,pressed)
	var packet=sparse.packet([1,100,180,80,2,1,2])
	core_expect(errors,JSON.stringify(packet).to_utf8_buffer().size()<8000 and arena.MatchReplay.decode(packet)!=null,"180 秒稀疏输入回放未达体积目标")
	print("Stage 2 回放、选人、局制和 V2 动作测试完成")

func replay_snapshot():
	var state=[arena.round_wins.duplicate(),arena.match_winner,arena.trace_tick,arena.stage_index]
	for f in arena.fighters:
		state.append([f.hp,f.x,f.y,f.qi,f.stamina,f.action,f.frame,f.damage_dealt,f.max_combo,f.parry_count,f.river_water,f.support])
	state.append(arena.sword_events.duplicate(true))
	state.append(arena.stage3b_events.duplicate(true))
	state.append(arena.profile_events.duplicate(true))
	state.append(arena.projectile_serial)
	state.append(arena.shots.map(func(shot):return [shot.get("serial",-1),shot.get("profile_id",""),shot.get("move_id",""),shot.x,shot.y,shot.life]))
	return state

func measure_combo(route):
	arena.new_round()
	var a=arena.fighters[0]
	var b=arena.fighters[1]
	a.x=390
	b.x=413
	a.qi=300
	a.update_input(b,{"attack":true},{"attack":true})
	var step=0
	var inputs=[1]
	for t in 240:
		if step<route.size() and a.next.has(route[step]):
			var label=route[step]
			var buttons={"down":true,"right":true} if label=="砍技1" else ({"up":true} if label=="招3" else {})
			var key="skill" if label in ["招1","招3"] else ("super" if label=="必杀" else "attack")
			a.update_input(b,buttons,{key:true})
			inputs.append(t+1)
			step+=1
		arena.resolve_strike(a,b)
		a.advance(b)
		b.advance(a)
		arena.effects(0)
		arena.effects(1)
		arena.advance_shots()
	return {"伤害":1000-b.hp,"输入动画帧":inputs,"完整输入":step==route.size()}

func probe_slots(h):
	var commands={"J":["attack"],"SJ":["down","attack"],"WJ":["up","attack"],"U":["skill"],"SU":["down","skill"],"WU":["up","skill"],"LJ":["dash","attack"],"I":["super"],"WI":["up","super"],"SI":["down","super"],"KJ":["air","attack"],"KU":["air","skill"],"KI":["air","super"]}
	for key in commands:
		arena.new_round()
		var a=arena.fighters[0]
		var b=arena.fighters[1]
		a.x=390
		b.x=415
		a.qi=300
		var d={}
		for button in commands[key]:
			if button=="air":
				a.y=-16
				a.vy=-2
				a.air_chain=true
			else:d[button]=true
		a.update_input(b,d,d)
		var label=a.action
		var expected={"J":"砍1","SJ":"砍技1","WJ":"砍技2","U":"招1","SU":"招2","WU":"招3","LJ":"摔1","I":"必杀","WI":"上必杀","SI":"超必杀","KJ":"跳砍","KU":"跳招","KI":"空中必杀"}
		assert(label==expected[key],key+" 未触发 "+str(expected[key]))
		for t in 220:
			arena.resolve_strike(a,b)
			a.advance(b)
			b.advance(a)
			arena.effects(0)
			arena.effects(1)
			arena.advance_shots()
		print("槽位 ",arena.TITLES[h]," ",key," ",label," 近距命中伤害 ",1000-b.hp)

func stage3a_compare(folder):
	if DirAccess.make_dir_recursive_absolute(folder)!=OK:
		arena.get_tree().quit(7)
		return
	arena.set_physics_process(false)
	arena.diagnostic_mode=true
	arena.arcade_match=false
	arena.mode=1
	arena.chosen=[0,1]
	arena.stage_motion=false
	arena.round_config={"hp":100,"time":99,"qi":300,"boxes":false,"step":false}
	var ok=true
	for scene in ["mobility","parry","five-swords","normals"]:
		var pair=core_setup(380 if scene=="five-swords" else (110 if scene=="normals" else (96 if scene=="parry" else 700)))
		var a=pair[0]
		var origin=a.x
		var max_height=0.0
		var frames=300 if scene=="five-swords" else 120
		var motion_stats={}
		for frame in frames:
			if scene=="mobility":
				if frame==0:arena.held[0]={"right":true}
				if frame==60:
					motion_stats.run=a.x-origin
					arena.held[0]={}
					var before=a.x
					test_keys(0,["right","dash"])
					motion_stats.dash=a.x-before
					motion_stats.stamina=a.stamina
				if frame==75:test_keys(0,["jump"])
			elif scene=="parry":
				if frame==0:test_keys(1,["attack"])
				if frame==2:test_keys(0,["down","skill"])
			elif scene=="five-swords":
				if frame==0:test_keys(0,["down","super"])
			elif frame in [0,20,42,65,88]:
				test_keys(0,["attack"])
			core_step(1)
			max_height=maxf(max_height,-a.y)
			if frame%2==0:ok=(await save_stage3a_frame(folder,scene+"-%03d"%frame)) and ok
		print("comparison %s motion=%s height=%.2f hp=[%.1f,%.1f] water=%.2f qi=%.2f parries=%d"%[scene,motion_stats,max_height,a.hp,pair[1].hp,a.river_water,a.qi,a.parry_count])
		ok=arena.view=="fight" and ok
	if arena.combat_log:arena.combat_log.flush()
	arena.get_tree().quit(0 if ok else 7)

func save_stage3a_frame(folder,name):
	arena.queue_redraw()
	await RenderingServer.frame_post_draw
	return arena.get_viewport().get_texture().get_image().save_png(folder+"/"+name+".png")==OK

func stage3b_capture_input(side,keys,pressed):
	for key in keys:
		var event=InputEventKey.new()
		event.keycode=arena.bindings[side][arena.KEYS.find(key)]
		event.pressed=pressed
		arena._input(event)

func stage3b_captures(folder):
	if DirAccess.make_dir_recursive_absolute(folder)!=OK:
		arena.get_tree().quit(7)
		return
	arena.set_physics_process(false)
	arena.diagnostic_mode=true
	arena.arcade_match=false
	arena.mode=1
	arena.stage_index=0
	arena.stage_data=arena.stages[0]
	arena.chosen=[0,1]
	arena.select_heroes=[0,1]
	arena.stage_motion=false
	arena.round_config={"hp":100,"time":99,"qi":300,"boxes":false,"step":false}
	var playback={}
	var capture_scene=""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--stage3b-capture-scene="):capture_scene=arg.trim_prefix("--stage3b-capture-scene=")
		if arg.begins_with("--stage3b-capture-inputs="):
			playback=arena.read_data(arg.trim_prefix("--stage3b-capture-inputs="))
			if not playback is Dictionary or playback.is_empty():
				push_error("Stage 3B 拍摄输入文件无效")
				arena.get_tree().quit(7)
				return
	var recording={}
	var ok=true
	arena.go("title")
	ok=(await save_stage3a_frame(folder,"title")) and ok
	arena.dispatch("training")
	ok=(await save_stage3a_frame(folder,"select")) and ok
	arena.selected_stage=0
	arena.dispatch("start")
	core_step(12)
	ok=arena.view=="fight" and (await save_stage3a_frame(folder,"training")) and ok
	arena.training=false
	arena.arcade_match=false
	var scenes=["fy-j5","lg-j5","fy-low","lg-low","fy-launch-j","fy-launch-u","lg-launch-j","lg-launch-u",
		"fy-branch3","lg-branch3","fy-branch4","lg-branch4","white-five","white-five-guard","white-five-miss",
		"fang","fang-guard","fang-miss","hammer-near","hammer","hammer-guard","hammer-miss",
		"parry-f03","parry-f04","parry-f12","parry-f13","white-five-boxes","fang-boxes","hammer-boxes"]
	var selected_scenes=capture_scene.split(",",false)
	for name in selected_scenes:
		if name not in scenes:
			push_error("Stage 3B 拍摄用例不存在 "+name)
			arena.get_tree().quit(7)
			return
	for scene in scenes:
		if not selected_scenes.is_empty() and scene not in selected_scenes:continue
		var base=scene.trim_suffix("-guard").trim_suffix("-miss").trim_suffix("-boxes")
		var side=int(scene.begins_with("lg") or scene.begins_with("fang") or scene.begins_with("hammer"))
		var distance=96
		if base=="white-five":distance=275 if scene.ends_with("-guard") else 380
		if base=="fang":distance=143
		if base=="hammer":distance=300
		if scene.ends_with("-miss"):distance=920
		var pair=core_setup(distance)
		var a=pair[side]
		var b=pair[1-side]
		arena.round_config.boxes=scene.ends_with("-boxes")
		if base=="white-five":
			if scene.ends_with("-miss"):
				a.x=480
				b.x=1840
			a.hp=0
			core_step(1)
		elif scene.ends_with("j5") or scene.contains("branch") or scene.contains("launch"):
			b.x=b.right_edge if side==0 else b.left_edge
			a.x=b.x-a.face*96
		b.lg_analyze_cd=480
		var route=["砍1","砍2","砍3","砍4","砍5"]
		if scene.contains("branch"):
			route.resize(int(scene.right(1)))
			route.append("派生"+scene.right(1))
		elif scene.contains("launch"):route=["砍技2","起跳","跳招" if scene.ends_with("u") else "跳砍"]
		elif scene.ends_with("low"):route=["砍技1"]
		elif base=="white-five":route=["超必杀"]
		elif scene.begins_with("fang"):route=["招1"]
		elif scene.begins_with("hammer"):route=["必杀"]
		elif scene.begins_with("parry"):route=["招2"]
		var elapsed=0
		var recorded={}
		if scene.ends_with("-guard"):stage3b_capture_input(1-side,["down"],true)
		var total=252 if base=="white-five" else (72 if scene.begins_with("parry") else 142)
		for frame in total:
			var keys=[]
			if not playback.is_empty():
				keys=playback.get(scene,{}).get(str(frame),[])
			elif elapsed<route.size() and arena.freeze_ticks==0 and arena.slow_frames==0:
				var slot=route[elapsed]
				if elapsed==0 or (a.action.begins_with("砍") and a.elapsed>=14 and a.action!="砍技2"):
					if slot=="砍技1":keys=["down","right" if side==0 else "left","attack"]
					elif slot=="派生3":keys=["skill"]
					elif slot=="派生4":keys=["super"]
					else:keys=arena.AI_COMMANDS.get(slot,["attack"])
				elif slot=="起跳" and a.elapsed>=9:keys=["jump"]
				elif slot in ["跳砍","跳招"] and a.y<0:keys=arena.AI_COMMANDS[slot]
			if not keys.is_empty():
				stage3b_capture_input(side,keys,true)
				recorded[str(frame)]=keys
				elapsed+=1
			core_step(1)
			if scene.begins_with("parry") and frame+1==int(scene.right(2)):
				a.take_hit(b,{"power":100.0,"hitType":1,"slot":"砍1"})
			if not keys.is_empty():stage3b_capture_input(side,keys,false)
			if frame%2==0:ok=(await save_stage3a_frame(folder,scene+"-%03d"%frame)) and ok
		print("stage3b capture ",scene," inputs ",elapsed,"/",route.size()," hp ",[pair[0].hp,pair[1].hp]," pos ",[pair[0].x,pair[1].x]," hits ",[pair[0].max_combo,pair[1].max_combo])
		ok=ok and elapsed==route.size()
		recording[scene]=recorded
	var input_file=FileAccess.open(folder+"/inputs.json",FileAccess.WRITE)
	if input_file==null:ok=false
	else:input_file.store_string(JSON.stringify(recording,"  ")+"\n")
	if arena.combat_log:arena.combat_log.flush()
	arena.get_tree().quit(0 if ok else 7)

func stage3a_captures(folder):
	if not folder.is_absolute_path() or DirAccess.make_dir_recursive_absolute(folder)!=OK:
		push_error("截图需要可写的绝对路径")
		arena.get_tree().quit(7)
		return
	arena.set_physics_process(false)
	arena.diagnostic_mode=true
	arena.mode=1
	arena.chosen=[0,1]
	arena.select_heroes=[0,1]
	arena.round_config={"hp":100,"time":99,"qi":300,"boxes":false,"step":false}
	var ok=true
	arena.go("title")
	ok=(await save_stage3a_frame(folder,"title")) and ok
	arena.go("select")
	ok=(await save_stage3a_frame(folder,"select")) and ok
	var pair=core_setup(190)
	ok=(await save_stage3a_frame(folder,"wangting")) and ok
	pair[0].hp=0
	core_step(1)
	ok=(await save_stage3a_frame(folder,"fang-yuan-revival")) and ok
	for index in 3:
		pair=core_setup(220)
		pair[0].assist=index
		test_keys(0,["assist"])
		core_step(20)
		ok=(await save_stage3a_frame(folder,"assist-"+arena.ASSIST_IDS[index])) and ok
	arena.stage_index=1
	arena.stage_data=arena.stages[1]
	pair=core_setup(180)
	ok=(await save_stage3a_frame(folder,"tianting")) and ok
	arena.stage_index=0
	arena.stage_data=arena.stages[0]
	pair=core_setup(95)
	test_keys(1,["attack"])
	core_step(1)
	test_keys(0,["down","skill"])
	core_step(3)
	ok=(await save_stage3a_frame(folder,"parry-open")) and ok
	core_step(1)
	ok=(await save_stage3a_frame(folder,"parry-success")) and ok
	core_step(105)
	ok=(await save_stage3a_frame(folder,"parry-ended")) and ok
	pair=core_setup(380)
	arena.round_config.boxes=true
	test_keys(0,["down","super"])
	for frame in range(1,351):
		if frame>1:core_step(1)
		ok=(await save_stage3a_frame(folder,"swords-%03d"%frame)) and ok
	arena.go("pause")
	ok=(await save_stage3a_frame(folder,"pause")) and ok
	arena.round_config.boxes=false
	arena.round_config.time=3
	arena.round_config.wins=1
	arena.selected_stage=0
	arena.begin_match()
	core_step(75)
	test_keys(0,["dash","right"])
	core_step(15)
	arena.held[0]={"right":true}
	core_step(20)
	arena.held[0]={}
	test_keys(0,["attack"])
	core_step(380)
	ok=arena.view=="result" and ok
	ok=(await save_stage3a_frame(folder,"result")) and ok
	arena.dispatch("replay")
	ok=arena.replay_mode and ok
	core_step(128)
	ok=(await save_stage3a_frame(folder,"replay")) and ok
	arena.exit_replay()
	arena.dispatch("training")
	arena.begin_match()
	core_step(1)
	ok=(await save_stage3a_frame(folder,"training")) and ok
	if arena.combat_log:arena.combat_log.flush()
	arena.get_tree().quit(0 if ok else 7)

func screens(folder):
	DirAccess.make_dir_recursive_absolute(folder)
	arena.diagnostic_mode=true
	arena.round_config={"hp":100,"time":99,"qi":100,"boxes":false,"step":false,"wins":2}
	arena.mode=1
	arena.chosen=[0,1]
	arena.select_heroes=[0,1]
	arena.supports=[0,2]
	arena.stage_index=0
	arena.stage_data=arena.stages[arena.stage_index]
	for screen in ["title","select","fight","pause_movelist","result","training"]:
		match screen:
			"title","select":arena.go(screen)
			"fight":
				arena.arcade_match=false
				arena.training=false
				arena.new_round()
				arena.fighters[0].x=arena.camera-98
				arena.fighters[1].x=arena.camera+98
				test_keys(0,["down","skill"])
				core_step(5)
			"pause_movelist":arena.go("pause")
			"result":
				arena.training=false
				arena.round_config.time=3
				arena.begin_match()
				for n in 2:
					core_step(75)
					arena.fighters[0].x=arena.camera-47
					arena.fighters[1].x=arena.camera+47
					test_keys(0,["attack"])
					core_step(24)
					arena.time_left=1
					core_step(1)
					core_step(45)
			"training":
				arena.arcade_match=false
				arena.training=true
				arena.round_config.time=99
				arena.stage_index=1
				arena.stage_data=arena.stages[1]
				arena.new_round()
				arena.fighters[0].x=arena.camera-102
				arena.fighters[1].x=arena.camera+102
				test_keys(0,["up","super"])
				core_step(23)
		arena.queue_redraw()
		await RenderingServer.frame_post_draw
		var status=arena.get_viewport().get_texture().get_image().save_png(folder+"/"+screen+".png")
		if status!=OK:
			push_error("实机截图写入失败："+screen)
			arena.get_tree().quit(7)
			return
	arena.get_tree().quit()

func benchmark():
	arena.source_rng.seed=20261126
	arena.new_round()
	var times=[]
	var start=Time.get_ticks_usec()
	var last_clock=start
	var objects=Performance.get_monitor(Performance.OBJECT_COUNT)
	while Time.get_ticks_usec()-start<60000000:
		await arena.get_tree().process_frame
		var now=Time.get_ticks_usec()
		if now-start>2000000:times.append(float(now-last_clock)/1000)
		last_clock=now
		if arena.view!="fight":arena.new_round()
		if arena.fighters[0].hp<500:arena.fighters[0].hp=1000
	times.sort()
	print("图形运行 60 秒。采样帧 ",times.size(),"；中位帧时 ms ",times[times.size()/2],"；P95 ms ",times[int(times.size()*0.95)],"；对象数变化 ",Performance.get_monitor(Performance.OBJECT_COUNT)-objects)
	arena.get_tree().quit()

func v2_checks():
	arena.mode=1
	arena.chosen=[0,1]
	arena.new_round()
	var a=arena.fighters[0]
	var b=arena.fighters[1]
	a.x=390
	b.x=413
	a.update_input(b,{"right":true},{"attack":true})
	if a.action!="砍1":return false
	for hero in ["fy","lg"]:
		var hashes={}
		for row in 4:
			for col in 4:
				var key="%s-atk-%d-%d"%[hero,row,col]
				if not arena.pics.has(key):return false
				var digest=hash(arena.pics[key].get_image().get_data())
				if hashes.has(digest):return false
				hashes[digest]=true
	print("A2 双方普攻各 16 帧图像均不同")
	a.play("站立")
	a.update_input(b,{"dash":true},{"attack":true})
	if a.action!="摔1":return false
	print("A1 方向＋J=砍1，L＋J=摔1")
	for trial in 20:
		arena.new_round()
		a=arena.fighters[0]
		b=arena.fighters[1]
		a.x=390
		b.x=411
		var seen=[]
		for t in 80:
			var tap=t in [0,4,11,18]
			a.update_input(b,{},{"attack":tap})
			if a.action.begins_with("砍") and not seen.has(a.action):seen.append(a.action)
			arena.resolve_strike(a,b)
			a.advance(b)
			b.advance(a)
		if seen!=["砍1","砍2","砍3","砍4"] or b.hp>=850:
			push_error("四段连击 %s HP=%s"%[seen,b.hp])
			return false
	print("A3 四段缓存连击通过 20/20")
	arena.new_round()
	a=arena.fighters[0]
	b=arena.fighters[1]
	a.x=390
	b.x=413
	var hit={"power":40,"hitType":0,"slot":"砍1"}
	a.play("招2")
	a.elapsed=2
	if not a.take_hit(b,hit) or a.hp!=1000 or b.hp!=940:return false
	arena.effects(0)
	a.invul=0
	a.play("招2")
	a.elapsed=1
	b.combo=0
	if not a.take_hit(b,hit) or not is_equal_approx(a.hp,952) or a.stun!=16:return false
	arena.effects(0)
	a.invul=0
	a.stun=0
	a.play("招2")
	a.elapsed=9
	arena.shots=[{"x":a.x+25,"y":-8,"v":-15,"vy":0,"ax":0,"ay":0,"side":1,"life":40,"id":"","def":hit,"assist":false,"sword":false,"hits":0}]
	arena.advance_shots()
	arena.effects(0)
	if arena.shots.size()!=1 or arena.shots[0].side!=0 or not is_equal_approx(arena.shots[0].v,21):return false
	print("A11 近战窗口、窗口外惩罚、飞行道具反向归属通过")
	arena.new_round()
	a=arena.fighters[0]
	b=arena.fighters[1]
	for t in 58:a.advance(b)
	a.update_input(b,{},{"super":true})
	if a.action=="必杀" or a.qi!=0.0:return false
	a.qi=100.0
	a.update_input(b,{},{"super":true})
	if a.action!="必杀":return false
	arena.effects(0)
	print("A5 起始零气、58 帧无被动回复、100 气释放必杀")
	for slot in 4:
		arena.new_round()
		a=arena.fighters[0]
		a.assist=slot/2
		a.update_input(arena.fighters[1],{},{"assist" if slot%2==0 else "assist_alt":true})
		arena.effects(0)
		if arena.allies.size()!=1 or arena.allies[0].id!=slot:return false
	print("A10 四种助攻均生成独立实体")
	var prior=arena.round_config.duplicate()
	arena.round_config.hp=150
	arena.round_config.time=60
	arena.new_round()
	if arena.fighters[0].hp_max!=1500.0 or arena.fighters[0].qi!=0.0 or arena.time_left!=3600:return false
	arena.round_config=prior
	print("A8 下一局设置倍率 150%、60 秒、零气开局生效")
	return true

func v3_checks():
	arena.mode=1
	arena.chosen=[0,1]
	arena.new_round()
	var a=arena.fighters[0]
	var b=arena.fighters[1]
	a.update_input(b,{},{"jump":true})
	var peak=0.0
	var frames=0
	for t in 38:
		var before=a.y
		a.advance(b)
		if before<0:frames+=1
		peak=maxf(peak,-a.y)
		if a.y<0 and a.action=="站立":return false
	if frames<22 or frames>25 or peak<105:return false
	print("A19 平地跳 %d 帧，顶点 %.2f"%[frames,peak])
	for button in ["attack","skill","super"]:
		arena.new_round()
		a=arena.fighters[0]
		b=arena.fighters[1]
		a.qi=300
		a.update_input(b,{},{"jump":true})
		for t in 8:a.advance(b)
		a.update_input(b,{}, {button:true})
		if a.action!={"attack":"跳砍","skill":"跳招","super":"空中必杀"}[button]:return false
	print("A19 平地跳后 J/U/I 均触发")
	if not probe_wu_ku():return false
	arena.new_round()
	a=arena.fighters[0]
	b=arena.fighters[1]
	b.take_hit(a,{"power":10,"hitType":3})
	var airborne=0
	var bounces=0
	peak=0
	for t in 100:
		if b.y<0:airborne+=1
		b.advance(a)
		peak=maxf(peak,-b.y)
		for e in b.signal_fx:
			if e.size()>1 and str(e[1]).contains("bounce=true"):bounces+=1
		arena.effects(1)
	if airborne<20 or peak<120 or bounces!=1:return false
	print("A20 击飞 %d 帧，顶点 %.2f，反弹 %d 次"%[airborne,peak,bounces])
	arena.new_round()
	a=arena.fighters[0]
	b=arena.fighters[1]
	a.x=390
	b.x=450
	a.update_input(b,{"down":true},{"attack":true})
	for n in 15:
		a.advance(b)
		if n==13:
			b.face=-a.face
			b.play("防御")
		arena.effects(0)
	if a.backstep_cooldown<88 or b.stun!=6 or a.stun!=24 or not is_equal_approx(b.hp,b.hp_max-17.5):
		push_error("SJ guard cooldown=%d stun=%d/%d hp=%f"%[a.backstep_cooldown,a.stun,b.stun,b.hp])
		return false
	print("A25 SJ 防住后 17.5 伤害，冷却从 90 帧开始")
	arena.new_round()
	a=arena.fighters[0]
	b=arena.fighters[1]
	a.update_input(b,{"down":true,"attack":true},{"attack":true})
	for n in 23:a.advance(b)
	if a.backstep_cooldown!=0:return false
	a.advance(b)
	if a.backstep_cooldown!=90:return false
	print("A25 长按 24 帧自动承诺")
	arena.new_round()
	a=arena.fighters[0]
	b=arena.fighters[1]
	a.qi=300
	a.update_input(b,{"down":true},{"super":true})
	for n in 64:
		a.advance(b)
		arena.effects(0)
	if arena.shots.size()!=5 or arena.shots[4].def.isBreakDef!=true:return false
	arena.new_round()
	a=arena.fighters[0]
	a.update_input(arena.fighters[1],{},{"assist_sword":true})
	arena.effects(0)
	if arena.allies.size()!=1 or arena.allies[0].id!=4:return false
	print("A28/A29 五指拳心剑五道判定，秦百胜 C 位通过")
	return true

func capture_v5(destination):
	DirAccess.make_dir_recursive_absolute(destination)
	arena.set_physics_process(false)
	arena.stage_motion=false
	arena.round_config={"hp":100,"time":99,"boxes":false,"step":false}
	arena.mode=1
	arena.combat_log=FileAccess.open(destination+"/combat-check-v5.log",FileAccess.WRITE)
	var animation=FileAccess.open(destination+"/anim-check-v5.log",FileAccess.WRITE)
	animation.store_line("source=Windows export; 60 Hz; timestamps are simulation ticks")
	var failed=false
	for variant in ["fy-j-whiff","fy-j-hit","lg-j-hit","fy-super-right","fy-super-left"]:
		var is_super=variant.begins_with("fy-super")
		var right=not variant.ends_with("left")
		var ghost=variant.ends_with("whiff")
		arena.chosen=[1,0] if variant.begins_with("lg") else [0,1]
		arena.new_round()
		var a=arena.fighters[0]
		var b=arena.fighters[1]
		a.x=860 if right else 1120
		b.x=a.x+(1 if right else -1)*(250 if is_super or ghost else 83)
		a.face=1 if right else -1
		b.face=-a.face
		a.qi=300
		var captures=destination+"/"+variant
		DirAccess.make_dir_recursive_absolute(captures)
		var release_base=arena.release_events
		var count=0
		var distinct={}
		var slot="超必杀" if is_super else "砍1"
		test_keys(0,["down","super"] if is_super else ["attack"])
		for frame in 210:
			if a.action!=slot:break
			var pose=arena.fighter_pose(a)
			var changed=not distinct.has(pose)
			var released=arena.release_events!=release_base+count
			if released:count=arena.release_events-release_base
			distinct[pose]=true
			animation.store_line("%s tick=%d time_ms=%.3f elapsed=%d pose=%s x=%.2f y=%.2f target_hp=%.2f release_count=%d"%[variant,arena.trace_tick,frame*1000.0/60,a.elapsed,pose,a.x,a.y,b.hp,count])
			arena.queue_redraw()
			await RenderingServer.frame_post_draw
			var frame_name="%s/%03d"%[captures,frame]
			if changed or released or not is_super:
				arena.get_viewport().get_texture().get_image().save_png(frame_name+".png")
			if changed or released:
				arena.round_config.boxes=true
				arena.queue_redraw()
				await RenderingServer.frame_post_draw
				arena.get_viewport().get_texture().get_image().save_png(frame_name+"-boxes.png")
				arena.round_config.boxes=false
			if released:
				arena.suppress_title=true
				arena.queue_redraw()
				await RenderingServer.frame_post_draw
				arena.get_viewport().get_texture().get_image().save_png(frame_name+"-no-title.png")
				arena.suppress_title=false
			arena._physics_process(1.0/60)
		var passed=distinct.size()>=8 and (not is_super or count==5)
		failed=failed or not passed
		animation.store_line("%s distinct=%d releases=%d %s"%[variant,distinct.size(),count,"PASS" if passed else "FAIL"])
	animation.flush()
	arena.combat_log.flush()
	arena.get_tree().quit(5 if failed else 0)

func capture_v4(destination):
	arena.vfx_only=true
	DirAccess.make_dir_recursive_absolute(destination)
	arena.set_physics_process(false)
	arena.mode=1
	arena.chosen=[0,1]
	arena.new_round()
	arena.fighters[0].x=arena.camera-130
	arena.fighters[1].x=arena.camera+130
	arena.zoom_factor=1.0
	arena.queue_redraw()
	await RenderingServer.frame_post_draw
	var standing=arena.get_viewport().get_texture().get_image()
	standing.save_png(destination+"/standing.png")
	for index in 2:
		var screen_x=270+260*index
		var height=155 if index==0 else 172
		for y in range(502-height,503):
			standing.set_pixel(screen_x-65,y,Color.GOLD)
			if y%10==0:
				for x in range(screen_x-65,screen_x-55):standing.set_pixel(x,y,Color.GOLD)
	standing.save_png(destination+"/ruler.png")
	arena.hide_fighters=true
	arena.queue_redraw()
	await RenderingServer.frame_post_draw
	arena.get_viewport().get_texture().get_image().save_png(destination+"/standing-base.png")
	arena.hide_fighters=false
	for side in 2:
		for slot in ["招1","招2","招3","背身","必杀","上必杀","超必杀","空中必杀","跳招","万解"]:
			var m=arena.move_data.heroes[side][slot]
			arena.fighters[side].play("砍技1" if slot=="背身" else slot)
			var name=arena.ids[side]+"-"+slot
			arena.suppress_vfx=true
			arena.queue_redraw()
			await RenderingServer.frame_post_draw
			arena.get_viewport().get_texture().get_image().save_png(destination+"/"+name+"-base.png")
			arena.suppress_vfx=false
			for age in [0,2,4,6,7]:
				arena.cinematic={"move":m,"side":side,"age":age}
				arena.queue_redraw()
				await RenderingServer.frame_post_draw
				arena.get_viewport().get_texture().get_image().save_png(destination+"/"+name+"-"+str(age)+".png")
			arena.fighters[side].play("站立")
	arena.vfx_only=false
	arena.suppress_vfx=true
	arena.cinematic={}
	for f in arena.fighters:f.banner=0
	for pose in ["击飞","击飞_落","击飞_弹","击飞_倒","起身"]:
		arena.fighters[0].play(pose)
		arena.fighters[0].y=-95 if pose in ["击飞","击飞_落","击飞_弹"] else 0
		arena.zoom_factor=1.35
		arena.queue_redraw()
		await RenderingServer.frame_post_draw
		arena.get_viewport().get_texture().get_image().save_png(destination+"/方源-"+pose+".png")
	arena.fighters[0].play("站立")
	arena.fighters[0].y=0
	arena.zoom_factor=1.0
	arena.suppress_vfx=false
	arena.cinematic={"move":arena.move_data.heroes[0]["超必杀"],"side":0,"age":4}
	arena.queue_redraw()
	await RenderingServer.frame_post_draw
	arena.get_viewport().get_texture().get_image().save_png(destination+"/五指拳心剑.png")
	arena.get_tree().quit()

func probe_ai_defense():
	var trials=80
	var decisions=0
	var original_difficulty=arena.difficulty
	arena.difficulty=2
	arena.source_rng.seed=1431
	for n in trials:
		arena.new_round()
		var a=arena.fighters[1]
		var b=arena.fighters[0]
		a.x=445
		b.x=365
		b.play("必杀")
		a.support=0
		arena.ai_ult_threat=false
		arena.ai_defense_window=0
		arena.decide_cpu(a,b)
		if arena.ai_hold.get("down",false):decisions+=1
	arena.new_round()
	var a=arena.fighters[1]
	a.qi=300
	a.x=445
	arena.fighters[0].x=365
	arena.ai_due=arena.trace_tick
	arena.decide_cpu(a,arena.fighters[0])
	var full_meter=arena.ai_route==["超必杀"]
	var message="A30 独立情景 普通难度防御 %d/%d；满气选择超必杀 %s"%[decisions,trials,full_meter]
	print(message)
	if arena.ai_log:arena.ai_log.store_line(message)
	arena.difficulty=original_difficulty

func probe_wu_ku():
	for hero in 2:
		arena.chosen=[hero,1-hero]
		arena.new_round()
		var a=arena.fighters[0]
		var b=arena.fighters[1]
		a.qi=300
		a.x=390
		b.x=454
		a.update_input(b,{"up":true},{"skill":true})
		if a.action!="招3":return false
		var ground_pose=arena.fighter_pose(a)
		var m=a.move
		var n=m.hit_frames.size()-1
		arena.custom_strike(0,m,n)
		if b.vy!=-14:return false
		arena.new_round()
		a=arena.fighters[0]
		b=arena.fighters[1]
		a.qi=300
		a.x=390
		b.x=420
		a.update_input(b,{},{"jump":true})
		for j in 3:a.advance(b)
		a.update_input(b,{},{"skill":true})
		if a.action!="跳招" or arena.fighter_pose(a)==ground_pose:return false
		arena.custom_strike(0,a.move,0)
		if a.vy<7 or b.vy<8:return false
	arena.chosen=[0,1]
	print("A26 双方 WU 上挑、KU 俯冲与独立画格通过")
	return true

func combat_v4_checks():
	arena.mode=1
	arena.chosen=[0,1]
	arena.new_round()
	var a=arena.fighters[0]
	var b=arena.fighters[1]
	for sample in 180:
		a.x=a.left_edge+(sample%90)*6
		b.x=a.x+float(sample%24)-12
		arena.solve_pushbox(a,b,sample%2==0)
		if absf(a.x-b.x)<26 or a.x<a.left_edge or b.x<b.left_edge:return false
	print("V4 Pushbox 180 次最小间距 ",arena.minimum_spacing)
	for hero in 2:
		arena.chosen=[hero,1-hero]
		arena.new_round()
		a=arena.fighters[0]
		b=arena.fighters[1]
		a.x=390
		b.x=419
		for segment in range(1,6):
			a.update_input(b,{},{"attack":true})
			if a.action!="砍"+str(segment):return false
			for t in 7:
				arena.resolve_strike(a,b)
				a.advance(b)
				b.advance(a)
		if a.normal_hits!=31 or not b.action.begins_with("击飞"):return false
		for segment in [3,4]:
			arena.new_round()
			a=arena.fighters[0]
			b=arena.fighters[1]
			a.x=390
			b.x=419
			a.play("砍"+str(segment))
			for t in 7:
				arena.resolve_strike(a,b)
				a.advance(b)
				b.advance(a)
			a.update_input(b,{},{"super" if segment==4 else "skill":true})
			if a.action!="派生"+str(segment):return false
	print("V4 双方五段全中击飞；3J/4J 派生通过")
	arena.new_round()
	a=arena.fighters[0]
	b=arena.fighters[1]
	a.qi=140
	a.update_input(b,{},{"super":true})
	arena.effects(0)
	if not a.take_hit(b,{"power":20,"hitType":1,"slot":"招1"},true):return false
	arena.effects(0)
	if a.action!="被打" or a.qi<140 or not arena.cinematic.is_empty():return false
	arena.new_round()
	a=arena.fighters[0]
	b=arena.fighters[1]
	a.qi=140
	a.update_input(b,{},{"super":true})
	b.combo=2
	if not a.take_hit(b,{"power":20,"hitType":1,"slot":"砍3"}):return false
	if a.action!="被打" or a.qi<140:return false
	print("V4 前摇被远程或连段中断，未扣必杀气")
	arena.new_round()
	a=arena.fighters[0]
	b=arena.fighters[1]
	a.update_input(b,{},{"jump":true})
	for j in 3:a.advance(b)
	a.update_input(b,{},{"jump":true})
	a.advance(b)
	a.update_input(b,{},{"jump":true})
	a.advance(b)
	var height=a.y
	a.update_input(b,{},{"jump":true})
	if a.jumps_used!=3 or a.y!=height:return false
	for j in 45:a.advance(b)
	if a.jumps_used!=0:return false
	arena.new_round()
	a=arena.fighters[0]
	b=arena.fighters[1]
	var origin=a.x
	for j in 3:
		a.update_input(b,{"right":true},{"dash":true})
		a.advance(b)
	a.update_input(b,{"right":true},{"dash":true})
	if a.x-origin<132:return false
	print("V4 三段跳落地重置；连续三段 L 和第四段限制通过")
	return true

func perf_v5(destination):
	arena.mode=1
	arena.chosen=[0,1]
	arena.new_round()
	var samples=[]
	var start=Time.get_ticks_usec()
	var prior=start
	var last_cycle=-1
	var seconds_buckets={}
	var casts=0
	var starting_releases=arena.release_events
	while Time.get_ticks_usec()-start<60000000:
		await arena.get_tree().process_frame
		var now=Time.get_ticks_usec()
		var seconds=float(now-start)/1000000
		if seconds>1:
			samples.append((now-prior)/1000.0)
			var key=int(seconds)
			seconds_buckets[key]=int(seconds_buckets.get(key,0))+1
		prior=now
		if arena.view!="fight":arena.new_round()
		var cycle=int(seconds*3)
		if cycle==last_cycle:continue
		last_cycle=cycle
		for side in 2:
			var f=arena.fighters[side]
			var target=arena.fighters[1-side]
			var buttons={}
			var keys={}
			if cycle%15==0:
				f.qi=300
				buttons.down=true
				keys.super=true
				keys.assist_sword=side==1
				casts+=1
			elif cycle%7==0:
				buttons.up=true
				keys.skill=true
			elif cycle%4==0:keys.dash=true
			else:keys.attack=true
			var direction="right" if f.x<target.x else "left"
			if absf(f.x-target.x)>34:buttons[direction]=true
			arena.held[side]=buttons
			arena.taps[side].merge(keys,true)
	samples.sort()
	var whole=[]
	for second in range(2,60):
		if seconds_buckets.has(second):whole.append(seconds_buckets[second])
	var fps=float(samples.size())/59.0
	var p99=samples[clampi(ceili(samples.size()*0.99)-1,0,samples.size()-1)]
	var status="PASS" if fps>=58 and whole.min()>=50 else "GAP"
	var message="seconds=60 viewport=%s window=%s renderer=%s gpu=%s cpu=%s frames=%d min_fps=%d avg_fps=%.2f p99_frame_time_ms=%.3f ult_inputs=%d releases=%d %s"%[arena.get_viewport_rect().size,DisplayServer.window_get_size(),RenderingServer.get_current_rendering_method(),RenderingServer.get_video_adapter_name(),OS.get_processor_name(),samples.size(),whole.min(),fps,p99,casts,arena.release_events-starting_releases,status]
	print(message)
	var output=FileAccess.open(destination,FileAccess.WRITE)
	if output:output.store_line(message)
	arena.get_tree().quit(0 if status=="PASS" and arena.release_events>starting_releases else 5)

func stage4b_pending_art():
	var missing=[]
	for item in arena.stage4b_assets:
		if item.get("optional",false):continue
		if not arena.stage4b_art.has(item.id):missing.append(item.id)
		elif not arena.stage4b_landmarks.has(item.id):missing.append(item.id+"-anchors.json")
	return missing

func stage4b_checks(errors):
	for id in arena.STAGE4_PROFILES:
		core_expect(errors,arena.fighter_scales.has(id) and arena.stage4b.profiles.has(id),"Stage 4B 缺少标定 "+id)
		var pair=stage4_case(id,94)
		var f=pair[0]
		var standing=arena.actor_pose(f)
		core_expect(errors,not standing.is_empty() and arena.fighter_pixel_scale(f,standing)>0,"Stage 4B 缺少待机 "+id)
		for slot in arena.Fighter.LEGACY_NORMAL_SLOTS:
			f.play(slot)
			var sample=arena.actor_pose(f)
			core_expect(errors,not sample.is_empty() and sample.profile==id,"Stage 4B 缺少普攻 "+id+" "+slot)
	var cells=[]
	for age in range(1,24):
		var cell=arena.stage4b_strike_cell(age,7,24,6)
		if cell not in cells:cells.append(cell)
	core_expect(errors,cells==range(10),"Stage 4B 无法逐格覆盖单击")

func atlas_silhouette_height(texture) -> float:
	var image=texture.atlas.get_image().get_region(Rect2i(texture.region)) if texture is AtlasTexture else texture.get_image()
	var top=image.get_height()
	var bottom=-1
	for y in image.get_height():
		for x in image.get_width():
			if image.get_pixel(x,y).a>=128.0/255.0:
				top=mini(top,y)
				bottom=maxi(bottom,y)
	return float(bottom-top+1)

func stage4d_scale_checks(errors):
	for id in arena.STAGE4_PROFILES:
		var f=stage4_case(id,94)[0]
		arena.zoom_factor=0.94
		var idle=arena.actor_pose(f)
		var standing=atlas_silhouette_height(idle.texture)*arena.fighter_pixel_scale(f,idle)*arena.projection_scale()*1.2
		core_expect(errors,standing>=720*0.185 and standing<=720*0.195,"Stage 4D 完整待机轮廓 "+id)
		var c_key="stage3c/C-%s-j1"%id
		var c_frames=arena.pixel_motion.get(c_key,[])
		var difference=0.0
		if not c_frames.is_empty():
			var c_height=atlas_silhouette_height(c_frames[0])*arena.fighter_pixel_scale(f,{"key":c_key})*arena.projection_scale()*1.2
			difference=absf(c_height/standing-1.0)
			core_expect(errors,difference<=0.05,"Stage 4D E/C 站姿完整轮廓 "+id)
		var observed={}
		var checked=0
		var air_slots=["跳","跳砍","跳招","空中必杀"]
		var slots=["走","瞬步","被打","击飞","防御","砍技1","砍技2","背身","摔1","招1","招2","招3","必杀",
			"上必杀","超必杀","派生3","派生4"]+arena.Fighter.LEGACY_NORMAL_SLOTS+air_slots
		for slot in slots:
			if f.backing_label(slot).is_empty():continue
			f.play(slot)
			f.y=-60.0 if slot in air_slots or slot=="击飞" else 0.0
			f.stun=10 if slot in ["被打","击飞"] else 0
			for age in maxi(8,int(f.move.get("frames",0))):
				f.elapsed=age
				f.animation_step=age
				f.hurt_elapsed=age
				f.walk_distance=age*12.0
				var sample=arena.actor_pose(f)
				core_expect(errors,not sample.is_empty(),"Stage 4D 缺少动作姿势 %s/%s F%d"%[id,slot,age])
				if sample.is_empty():continue
				var scale=arena.fighter_pixel_scale(f,sample)
				core_expect(errors,is_equal_approx(observed.get(sample.key,scale),scale) and scale>0.0,
					"Stage 4D 图集内部缩放变化 %s/%s F%d"%[id,sample.key,age])
				observed[sample.key]=scale
				checked+=1
		print("STAGE4D_SCALE %s frames=%d atlases=%d standing_720p=%.2f E_C_delta=%.3f%%"%
			[id,checked,observed.size(),standing,difference*100.0])

func stage4d_checks(errors):
	arena.chosen=[0,1]
	var pair=core_setup(310)
	var a=pair[0]
	var b=pair[1]
	test_keys(0,["down","dash"])
	core_step(4)
	core_expect(errors,a.x>b.x and is_equal_approx(a.x,b.x+a.pushbox_half_width+b.pushbox_half_width)
		and a.pass_through_frames==5 and a.invul==7,"S+L 在 310 世界像素内穿到背后")
	core_expect(errors,arena.specials.filter(func(effect):return effect.style=="afterimage").size()==4,"L 连刷四个残影")
	pair=core_setup(200)
	a=pair[0]
	b=pair[1]
	b.x=b.right_edge
	a.x=b.x-200
	test_keys(0,["down","dash"])
	core_step(4)
	core_expect(errors,a.x==a.right_edge and a.x>b.x,"S+L 在版边完成穿身")
	var cancels=[[["right"],"走"],[["down"],"防御"],[["skill"],"招1"],[["down","skill"],"招2"],
		[["up","skill"],"招3"],[["super"],"必杀"]]
	for cancel in cancels:
		a=core_setup(600)[0]
		test_keys(0,["dash"])
		core_step(2)
		test_keys(0,cancel[0])
		var expected=cancel[1]
		core_expect(errors,a.action==expected,"L 第四帧取消至 "+expected)
	pair=core_setup(770)
	a=pair[0]
	b=pair[1]
	arena.held[0]={"right":true}
	core_step(3)
	test_keys(0,["jump"])
	core_expect(errors,a.y<0 and is_equal_approx(a.vx,8.8),"K 保留奔跑水平惯性")
	arena.held[0]={"left":true}
	core_step(1)
	core_expect(errors,is_equal_approx(a.vx,7.95),"K 空中方向微调")
	test_keys(0,["down","jump"])
	core_expect(errors,a.fast_fall and a.vy>20.0,"S+K 主动快落")
	arena.held[0]={}
	for tick in 60:
		if a.y==0.0:break
		core_step(1)
	core_expect(errors,a.y==0.0 and a.landing_frames==0,"K 落地零僵直")
	test_keys(0,["attack"])
	core_expect(errors,a.action=="砍1","零僵直落地接普攻")
	pair=core_setup(200)
	a=pair[0]
	b=pair[1]
	a.y=-500.0
	b.y=0.0
	arena.update_camera()
	core_expect(errors,is_equal_approx(arena.projection_scale(),0.94) and a.y==-500.0,"跳跃高度不拉远相机或修改物理坐标")
	arena.shake=15.0
	core_expect(errors,is_equal_approx(arena.projection_scale(),0.94),"命中震屏不改变投影比例")
	b.x=a.x+900.0
	arena.update_camera()
	core_expect(errors,is_equal_approx(arena.zoom_factor,lerpf(0.94,635.0/900.0,0.04)),"宽间距缩放须经过单次平滑阻尼")
	pair=core_setup(160)
	a=pair[0]
	b=pair[1]
	for slot in arena.Fighter.LEGACY_NORMAL_SLOTS:
		a.play(slot)
		var start=a.x
		for tick in int(a.move.frames):a.advance(b)
		core_expect(errors,a.x>=start and a.x-start<=(3.2 if slot=="砍5" else 2.2)+0.001,"方源普攻前移上限 "+slot)
	a.play("砍5")
	a.elapsed=int(a.move.hit_cancel_window[0])-1
	a.move_clean_contact=true
	a.update_input(b,{},{"skill":true})
	core_expect(errors,a.action=="招1","J5 → U 取消表")
	a.play("砍5")
	a.elapsed=int(a.move.hit_cancel_window[0])-1
	a.move_clean_contact=true
	a.update_input(b,{},{"super":true})
	core_expect(errors,a.action=="必杀","J5 → I 取消表")
	pair=core_setup(160)
	a=pair[0]
	b=pair[1]
	var hit={"power":100.0,"hitType":1,"slot":"砍1"}
	b.play("防御")
	b.take_hit(a,hit)
	core_expect(errors,b.stun==int(a.moves["砍1"].blockstun),"防御读取真实 blockstun")
	b.invul=0
	b.play("站立")
	b.take_hit(a,hit)
	var stun=b.stun
	b.invul=0
	b.take_hit(a,hit)
	core_expect(errors,b.stun==stun and stun==int(a.moves["砍1"].hitstun),"真实 hitstun 不随连击累加")
	pair=core_setup(160)
	a=pair[0]
	b=pair[1]
	a.combo=2
	b.take_hit(a,hit)
	core_expect(errors,is_equal_approx(b.hp,912.0),"连段伤害使用每击 0.06 衰减")
	pair=core_setup(160)
	a=pair[0]
	b=pair[1]
	test_revived(a)
	test_revived(b)
	core_expect(errors,a.profile_id=="fy2" and a.hp==a.hp_max*0.50 and b.profile_id=="lg3" and b.lg_berserk==480,
		"一次重生恰好半血，三气归来为 480 帧")
	a.play("砍1")
	var hp=a.hp
	a.take_hit(b,hit)
	core_expect(errors,is_equal_approx(hp-a.hp,160.0),"龙公 1.28 输出及方源二阶段 1.25 承伤")
	hp=b.hp
	b.take_hit(a,hit)
	core_expect(errors,is_equal_approx(hp-b.hp,91.0),"方源二阶段 1.30 输出及三气期间 0.70 承伤")
	pair=core_setup(700)
	a=pair[0]
	a.play("必杀")
	for index in a.move.hit_frames.size():arena.custom_strike(0,a.move,index)
	var waves=arena.shots.filter(func(shot):return shot.kind=="sword_wave")
	core_expect(errors,waves.size()==3 and waves.map(func(shot):return shot.stage)==[0,1,2]
		and waves[0].height<waves[1].height and waves[1].height<waves[2].height,"剑浪三叠每个标记只释放一道递增剑浪")
	for id in arena.STAGE4_PROFILES:
		pair=stage4_case(id,720)
		a=pair[0]
		a.play("招1")
		arena.custom_strike(0,a.move,0)
		core_expect(errors,arena.shots.any(func(shot):return shot.move_id==id+".u" and shot.get("u_atlas","")=="stage4b/E-fx-"+a.base_profile_id+"-u"),
			"统一 U 投射物接口 "+id)

func stage3c_captures(folder):
	DirAccess.make_dir_recursive_absolute(folder)
	arena.diagnostic_mode=true
	arena.mode=1
	arena.arcade_match=false
	arena.training=true
	arena.go("fight")
	var ok=true
	arena.set_physics_process(false)
	for id in ["fy","fy2","lg","lg2","lg3"]:
		arena.training_profile=id
		arena.chosen=[0 if id.begins_with("fy") else 1,0]
		arena.new_round()
		ok=(await save_stage3a_frame(folder,id+"-training")) and ok
		for slot in ["WI","SI"]:
			arena.new_round()
			test_keys(0,["up" if slot=="WI" else "down","super"])
			var previous=0
			for instant in [5,15,25,35,47,59,75]:
				core_step(instant-previous)
				previous=instant
				ok=(await save_stage3a_frame(folder,"%s-%s-%02d"%[id,slot,instant])) and ok
	arena.get_tree().quit(0 if ok else 1)

func test_revived(f):
	f.hp=0
	f.revive()
	f.signal_fx.clear()
	f.invul=0
	f.qi=300

func stage3c_missing():
	var pending=[]
	for item in arena.stage3c.assets:
		var key="stage3c/"+item.id
		if not arena.pixel_motion.has(key) and not arena.pixel_atlases.has(key):
			pending.append(item.id)
			continue
		var landmark=arena.stage3c_installed[item.id].get("anchors",{})
		if not item.get("anchor_cells",[]).all(func(cell):return landmark.get(str(int(cell)),[]).size()==2):
			pending.append(item.id+"-anchors.json")
	return pending

func test_profile(f,id):
	match id:
		"fy2":test_revived(f)
		"lg2":f.transform_now()
		"lg3":
			f.hp=f.hp_max*0.14
			f.revive()
			f.invul=0
	f.signal_fx.clear()

func stage3c_command_keys(slot,side):
	var front="right" if side==0 else "left"
	return {
		"砍1":["attack"],"砍2":["attack"],"砍3":["attack"],"砍4":["attack"],"砍5":["attack"],
		"背身":["down","attack"],"砍技1":["down",front,"attack"],"砍技2":["up","attack"],
		"招1":["skill"],"招2":["down","skill"],"招3":["up","skill"],"必杀":["super"],
		"上必杀":["up","super"],"超必杀":["down","super"],"跳砍":["attack"],"跳招":["skill"],
		"空中必杀":["super"],"摔1":["dash","attack"]
	}[slot]

func stage3c_combat_steps(count):
	var goal=arena.trace_tick+count
	for unused in range(count+90):
		if arena.trace_tick>=goal:return
		core_step(1)

func stage3c_checks(errors):
	arena.mode=1
	arena.arcade_match=false
	arena.training=false
	arena.go("fight")
	arena.round_config={"hp":100,"time":99,"qi":300,"boxes":false,"step":false}
	for side in 2:
		arena.chosen=[1,1]
		for command in ["up","down"]:
			var threshold=100 if command=="up" else 300
			var samples=[threshold-1,threshold] if command=="up" else [120,299,300]
			for qi in samples:
				var pair=core_setup(160)
				var f=pair[side]
				var target=pair[1-side]
				target.lg_analyze_cd=480
				f.qi=qi
				test_keys(side,[command,"super"])
				var expected="上必杀" if command=="up" else "超必杀"
				var valid=qi==threshold
				var failure=f.notice
				core_expect(errors,(f.action==expected)==valid,"P%d %s+I " % [side+1,command]+str(qi))
				core_expect(errors,valid or ((not f.commands.has("super")) and f.notice.contains(str(threshold))),"气不足消费整条指令且提示")
				core_step(130)
				core_expect(errors,(target.hp<target.hp_max)==valid,"P%d %s 真正结算而非普通 I"%[side+1,command])
				core_expect(errors,valid or arena.projectile_serial==0,"失败禁止产生弹体")
				print("stage3c command side=%d %s cost=%d hp=%.2f projectiles=%d notice=%s"%[side+1,command,qi,target.hp,arena.projectile_serial,failure])
		for delay in range(1,5):
			var pair=core_setup(160)
			var f=pair[side]
			f.qi=300
			f.stun=delay
			stage3b_capture_input(side,["down","super"],true)
			stage3b_capture_input(side,["down","super"],false)
			core_step(delay+1)
			core_expect(errors,f.action=="超必杀","P%d SI 缓冲 %d 步及同帧松键"%[side+1,delay])
		for release_order in [["down","super"],["super","down"]]:
			var pair=core_setup(160)
			var f=pair[side]
			f.stun=3
			stage3b_capture_input(side,["down"],true)
			core_step(1)
			stage3b_capture_input(side,["super"],true)
			stage3b_capture_input(side,release_order,false)
			core_step(3)
			core_expect(errors,f.action=="超必杀","先按 S 后按 I 及松键次序 %s"%[release_order])
	for id in ["fy","fy2","lg","lg2","lg3"]:
		var hero=0 if id.begins_with("fy") else 1
		arena.chosen=[hero,1-hero]
		var pair=core_setup(92)
		test_profile(pair[0],id)
		var f=pair[0]
		core_expect(errors,f.profile_id==id,"形态入口 "+id)
		for slot in arena.STAGE3C_COMMANDS:
			core_expect(errors,f.moves.has(slot) and f.backing_label(slot)!="" and f.moves[slot].move_id.begins_with(id+"."),"配置完整 "+id+"."+slot)
			if slot.begins_with("派生"):continue
			pair=core_setup(92)
			f=pair[0]
			var target=pair[1]
			test_profile(f,id)
			target.lg_analyze_cd=480
			if slot in ["跳砍","跳招","空中必杀"]:
				test_keys(0,["jump"])
				core_step(3)
			if slot in ["砍2","砍3","砍4","砍5"]:
				f.play("砍"+str(int(slot.right(1))-1))
				f.elapsed=maxi(int(f.move.cancel_window[0])-1,int(f.move.hit_frames[0]))
			test_keys(0,stage3c_command_keys(slot,0))
			var actual=f.move.get("move_id","")
			var pose=arena.actor_pose(f)
			core_expect(errors,actual==f.moves[slot].move_id,"按键/数据动作 %s %s 实际 %s"%[id,slot,actual])
			var frames=f.move.get("hit_frames",[])
			core_step(120)
			if actual in ["fy.si","lg3.si"]:core_expect(errors,target.hp<target.hp_max,"大型必杀真实命中 "+actual)
			print("stage3c move %s action=%s source=%s cell=%d strikes=%s qi=%.2f target_hp=%.2f"%[id,actual,pose.get("key","legacy"),pose.get("cell",-1),frames,f.qi,target.hp])
		for index in f.profile.routes.size():
			pair=core_setup(100)
			f=pair[0]
			var enemy=pair[1]
			test_profile(f,id)
			enemy.lg_analyze_cd=480
			var route=f.profile.routes[index]
			var sequence=[]
			f.play(route[0])
			var hit_at=int(f.move.hit_frames[0])
			f.elapsed=hit_at-1
			f.begin_combat_tick()
			if route[0].begins_with("砍") and route[0].length()==2:arena.resolve_strike(f,enemy)
			else:arena.custom_strike(0,f.move,0)
			core_expect(errors,f.route_index==index,"派生首段真实命中 "+id+" "+route[0])
			arena.freeze_ticks=0
			for step in range(1,route.size()):
				var next=str(route[step])
				if next=="K":
					test_keys(0,["jump"])
					sequence.append("K" if f.y<0 else f.action)
					core_step(2)
					continue
				if next=="超必杀":
					var landed=0
					while f.y<0 and landed<120:
						core_step(1)
						landed+=1
					core_step(f.landing_frames)
				if step==1:stage3c_combat_steps(2)
				elif next!="超必杀" and stage3c_command_keys(next,0)!=["jump"]:
					var hits=f.move.get("hit_frames",[])
					var minimum=4 if hits.is_empty() else int(hits[0])
					if f.locked and f.elapsed<minimum:stage3c_combat_steps(minimum-f.elapsed)
				f.qi=300
				test_keys(0,stage3c_command_keys(next,0))
				sequence.append(f.move.get("move_id",""))
			var expected=f.moves["派生"+str(3+index)].move_id
			core_expect(errors,sequence[-1]==expected,"派生收尾 %s 实际 %s"%[expected,sequence])
			print("stage3c route %s %s -> %s"%[id,route,sequence])
	arena.chosen=[0,1]
	var pair=core_setup(880)
	test_revived(pair[0])
	test_keys(0,["jump"])
	var airborne=arena.pixel_pose(pair[0])
	pair[0].stun=1
	pair[0].play("击飞")
	core_expect(errors,airborne!=arena.pixel_pose(pair[0]),"白发正常起跳与击飞姿势不同")
	pair=core_setup(850)
	var jumper=pair[0]
	test_keys(0,["jump"])
	for n in 8:
		core_step(7)
		test_keys(0,["jump"])
		var head=arena.scr(jumper.x,jumper.y-float(arena.v5_rules.actor_headroom_world)+22).y
		core_expect(errors,head>=float(arena.v5_rules.screen_top)-0.01,"镜头安全线跨跳")
	core_expect(errors,jumper.jumps_used<=4,"贴顶不可突破资源跳数")
	print("stage3c ceiling y=%.2f vy=%.2f head=%.2f jumps=%d"%[jumper.y,jumper.vy,arena.scr(jumper.x,jumper.y-118).y,jumper.jumps_used])
	pair=core_setup(620)
	var lg=pair[1]
	lg.hp=140
	core_step(1)
	core_expect(errors,lg.profile_id=="lg3" and lg.lg_berserk==int(arena.v5_rules.lg_berserk_ticks),"真实三气触发")
	core_step(30)
	core_expect(errors,lg.lg_berserk==int(arena.v5_rules.lg_berserk_ticks),"三气触发顿帧不消耗时长")
	arena.freeze_ticks=0
	core_step(int(arena.v5_rules.lg_berserk_ticks))
	core_expect(errors,lg.lg_exhausted and lg.profile_id=="lg3" and lg.hp==1,"三气按有效步退出")
	arena.new_round()
	core_expect(errors,arena.fighters[1].profile_id=="lg" and arena.fighters[1].lg_berserk==0,"新回合初始形态")

func stage3c_movie(setting):
	var options=setting.split(",")
	var id=options[0]
	var key=options[1] if options.size()>1 else "SI"
	var distance=float(options[2]) if options.size()>2 else 320.0
	var presentation=options[3] if options.size()>3 else "normal"
	var padding=480.0
	arena.stage_motion=false
	arena.set_physics_process(false)
	arena.diagnostic_mode=true
	arena.mode=1
	arena.arcade_match=false
	arena.training=false
	arena.suppress_title=presentation=="no-cut"
	arena.round_config={"hp":100,"time":99,"qi":300,"boxes":presentation=="boxes","step":false}
	arena.chosen=[0 if id.begins_with("fy") else 1,0]
	arena.stage_index=0
	arena.stage_data=arena.stages[0]
	arena.go("fight")
	arena.new_round()
	arena.fighters[0].x=padding
	arena.fighters[1].x=padding+distance
	test_profile(arena.fighters[0],id)
	arena.fighters[0].qi=300
	arena.camera=padding+distance*0.5
	var original_hp=arena.fighters[1].hp
	if presentation=="guard":arena.held[1]={"down":true}
	var input_set=["down","super"] if key=="SI" else ["up","super"]
	var recovered=-1
	for step in 900:
		if step==16:stage3b_capture_input(0,input_set,true)
		if step==17:stage3b_capture_input(0,input_set,false)
		if presentation=="no-cut":arena.cut=0
		core_step(1)
		if presentation=="no-cut":arena.cut=0
		arena.queue_redraw()
		await RenderingServer.frame_post_draw
		if presentation=="slow" and step>=16 and step<149:
			arena.queue_redraw()
			await RenderingServer.frame_post_draw
		if step>=100 and not arena.fighters[0].locked and arena.shots.is_empty() and recovered<0:recovered=step
		if recovered>=0 and step>=recovered+24:break
	print("stage3c movie ",setting," hp ",original_hp," → ",arena.fighters[1].hp," qi ",arena.fighters[0].qi,
		" state ",arena.fighters[0].action," controllable_frame ",recovered)
	arena.get_tree().quit(0 if recovered>=0 else 1)

func stage4_checks(errors):
	core_expect(errors,arena.stage4_bad.is_empty(),"Stage 4 PCK 装入纹理失败 "+str(arena.stage4_bad))
	core_expect(errors,arena.stage4.assets.size()==13,"Stage 4 D 清单数量错误")
	for code in arena.stage4_loaded:
		var entry=arena.stage4_loaded[code]
		for key in entry.outputs:print("STAGE4_D_KEY ",code," stage4/",key," ",arena.pics["stage4/"+key].get_size())
	for item in arena.stage3c.assets:
		var key="stage3c/"+item.id
		var bank=arena.pixel_motion if item.kind=="body" else arena.pixel_atlases
		if bank.has(key):
			var dimensions=bank[key][0].get_size()
			print("STAGE4_C_KEY ",key," ",dimensions)
			if item.kind=="body":core_expect(errors,dimensions==Vector2(128,128),"Stage 4 身体格错误 "+key)
	var saved_bindings=arena.bindings.duplicate(true)
	var saved_feedback=arena.settings_feedback
	var saved_view=arena.view
	var saved_training=arena.training
	var saved_mode=arena.mode
	var saved_profile=arena.training_profile
	var saved_chosen=arena.chosen.duplicate()
	var saved_settings=arena.round_config.duplicate()
	var saved_mix=arena.mix.duplicate()
	var saved_stage=arena.stage_data
	var saved_index=arena.stage_index
	arena.training=false
	arena.mode=1
	for profile in arena.STAGE4_PROFILES:
		arena.chosen=[0 if profile.begins_with("fy") else 1,1]
		arena.new_round()
		test_profile(arena.fighters[0],profile)
		var actor=arena.fighters[0]
		var rows=arena.move_list_rows(actor,0)
		for row in rows:
			core_expect(errors,not str(row[2]).is_empty(),"Stage 4 名称为空 "+profile+"/"+row[1])
		core_expect(errors,rows[12][3].contains("水")== (profile=="fy"),"Stage 4 SU 说明错误 "+profile)
		core_expect(errors,arena.result_portrait(profile)!="" or not arena.stage3c_pose(actor,true,profile).is_empty(),"Stage 4 缺少结算形态 "+profile)
		core_expect(errors,arena.move_list_rows(arena.fighters[1],1)[0][0]==OS.get_keycode_string(arena.bindings[1][4]),"Stage 4 2P 出招表改键")
	var zero=[0,0,0]
	arena.impact_audio.set_mix(zero)
	for channel in arena.impact_audio.channel_indices:
		core_expect(errors,AudioServer.is_bus_mute(channel),"Stage 4 0% 音量未静音")
	arena.impact_audio.set_mix(saved_mix)
	arena.stage_data=saved_stage
	arena.stage_index=saved_index
	arena.bindings=saved_bindings
	arena.settings_feedback=saved_feedback
	arena.round_config=saved_settings
	arena.training=saved_training
	arena.training_profile=saved_profile
	arena.chosen=saved_chosen
	arena.mode=saved_mode
	arena.go(saved_view)

func stage4_captures(folder):
	if DirAccess.make_dir_recursive_absolute(folder)!=OK:
		arena.get_tree().quit(7)
		return
	arena.diagnostic_mode=true
	arena.set_physics_process(false)
	arena.stage_motion=false
	arena.round_config={"hp":100,"time":99,"qi":300,"boxes":false,"step":false,"wins":1}
	arena.mode=1
	var ok=true
	arena.go("title")
	ok=(await save_stage3a_frame(folder,"title")) and ok
	arena.go("select")
	ok=(await save_stage3a_frame(folder,"select-wangting")) and ok
	arena.selected_stage=1
	ok=(await save_stage3a_frame(folder,"select-tianting")) and ok
	arena.go("settings")
	ok=(await save_stage3a_frame(folder,"settings")) and ok
	arena.dispatch("bind4")
	ok=(await save_stage3a_frame(folder,"settings-pending")) and ok
	arena.rebinding=-1
	for stage_slot in 2:
		arena.stage_index=stage_slot
		arena.stage_data=arena.stages[stage_slot]
		for index in 3:
			arena.training=false
			arena.arcade_match=false
			arena.go("fight")
			arena.new_round()
			if index!=0:
				var span=200.0 if index==1 else float(arena.stage_data.right)-200.0
				arena.fighters[0].x=span-60
				arena.fighters[1].x=span+60
				arena.camera=span
			ok=(await save_stage3a_frame(folder,"%s-%s"%[arena.stage_data.id,["center","left","right"][index]])) and ok
	arena.stage_index=0
	arena.stage_data=arena.stages[0]
	for profile in arena.STAGE4_PROFILES:
		arena.chosen=[0 if profile.begins_with("fy") else 1,1]
		arena.training=true
		arena.training_profile=profile
		arena.go("fight")
		arena.new_round()
		arena.training_diagnostics=true
		ok=(await save_stage3a_frame(folder,"training-"+profile)) and ok
		arena.go("pause")
		for page in 2:
			arena.move_list_page=page
			arena.build_menu()
			ok=(await save_stage3a_frame(folder,"pause-%s-%d"%[profile,page+1])) and ok
		arena.training=false
		arena.training_diagnostics=false
		arena.match_config=[1,100,99,300,1,1,2]
		arena.match_stats=[{"combo":0,"damage":0.0,"parries":0,"ticks":0},{"combo":0,"damage":0.0,"parries":0,"ticks":0}]
		arena.round_wins=[0,0]
		arena.fighters[1].hp=0.0
		arena.finish_round()
		arena.settle_round()
		ok=(await save_stage3a_frame(folder,"result-simulated-"+profile)) and ok
	for resolution in [Vector2i(1280,720),Vector2i(1920,1080)]:
		arena.get_window().size=resolution
		await arena.get_tree().process_frame
		arena.go("settings")
		ok=(await save_stage3a_frame(folder,"window-request-%dx%d"%[resolution.x,resolution.y])) and ok
		print("STAGE4_WINDOW requested=",resolution," actual=",arena.get_window().size," viewport=",arena.get_viewport_rect().size)
		await arena.get_tree().create_timer(1.3).timeout
	var fullscreen=InputEventKey.new()
	fullscreen.keycode=KEY_F11
	fullscreen.pressed=true
	arena._input(fullscreen)
	await arena.get_tree().process_frame
	ok=(await save_stage3a_frame(folder,"window-fullscreen")) and ok
	print("STAGE4_WINDOW fullscreen=",arena.get_window().mode," actual=",arena.get_window().size," viewport=",arena.get_viewport_rect().size)
	await arena.get_tree().create_timer(1.3).timeout
	arena._input(fullscreen)
	await arena.get_tree().process_frame
	print("STAGE4_WINDOW restored=",arena.get_window().mode," actual=",arena.get_window().size)
	arena.arcade_match=false
	arena.training=false
	arena.go("fight")
	arena.round_config.boxes=true
	arena.chosen=[0,1]
	arena.new_round()
	for pair in [["C-fy2-air",[2,3,4]],["C-lg2-s1",[6,7]],["C-lg3-s6",[5,6]]]:
		var key="stage3c/"+pair[0]
		for cell in pair[1]:
			var foot=Vector2(arena.stage3c.actor_foot_runtime[0],arena.stage3c.actor_foot_runtime[1])
			arena.capture_pose={"key":key,"cell":cell,"texture":arena.pixel_motion[key][cell],"foot":foot}
			var anchor=arena.stage3c_installed[pair[0]].anchors.get(str(cell),[])
			if anchor.size()==2:arena.capture_pose.palm=Vector2(anchor[0],anchor[1])
			arena.fighters[0].face=1
			arena.fighters[0].y=-75.0 if pair[0].ends_with("air") else 0.0
			ok=(await save_stage3a_frame(folder,"%s-%02d-overlay"%[pair[0],cell])) and ok
			arena.fighters[0].face=-1
			ok=(await save_stage3a_frame(folder,"%s-%02d-overlay-left"%[pair[0],cell])) and ok
	arena.capture_pose={}
	arena.round_config.boxes=false
	ok=(await stage4_real_result(folder)) and ok
	arena.get_tree().quit(0 if ok else 7)

func stage4_real_result(folder):
	arena.select_heroes=[1,0]
	arena.selected_stage=0
	arena.round_config.time=5
	arena.round_config.wins=1
	arena.training=false
	arena.mode=1
	arena.go("fight")
	arena.begin_match()
	core_step(75)
	test_keys(0,["attack","jump"])
	core_step(64)
	arena.held[0]={"right":true}
	core_step(40)
	arena.held[0]={}
	test_keys(0,["attack"])
	core_step(20)
	test_keys(0,["skill"])
	for step in 350:
		if arena.view!="fight":break
		core_step(1)
	if arena.view!="result" or arena.result_profiles[0]!="lg2" or arena.match_winner!=0:
		push_error("Stage4 实战龙御上宾胜利未复现 "+str(arena.result_profiles)+" "+str(arena.match_winner))
		return false
	var ok=await save_stage3a_frame(folder,"result-live-lg2")
	var snapshot=replay_snapshot()
	var winning_portrait=arena.result_portrait_key
	var saved=FileAccess.open(folder+"/stage4-match-replay.json",FileAccess.WRITE)
	if saved:
		saved.store_string(JSON.stringify(arena.last_replay))
		saved.close()
	arena.dispatch("replay")
	for step in 520:
		if arena.view!="fight":break
		core_step(1)
	if arena.view!="result" or snapshot!=replay_snapshot() or arena.result_portrait_key!=winning_portrait:
		push_error("Stage4 实战回放结算未复现")
		return false
	ok=(await save_stage3a_frame(folder,"result-replay-lg2")) and ok
	arena.exit_replay()
	arena.dispatch("start")
	core_step(10)
	ok=(await save_stage3a_frame(folder,"rematch-initial-profile")) and ok
	print("STAGE4_LIVE_RESULT winner=lg2 profile_key=",winning_portrait," replay_identical=true rematch=",arena.fighters[0].profile_id)
	return ok

func stage4_case(profile,distance):
	arena.training=false
	arena.arcade_match=false
	arena.mode=1
	arena.chosen=[0 if profile.begins_with("fy") else 1,0]
	arena.new_round()
	var a=arena.fighters[0]
	var b=arena.fighters[1]
	a.x=420
	b.x=a.x+distance
	a.face=1
	b.face=-1
	test_profile(a,profile)
	arena.zoom_factor=clampf(1.2-distance/1100.0,0.70,1.19)
	arena.camera=clampf((a.x+b.x)*0.5,400,arena.stage_data.right-400)
	return [a,b]

func stage4_effect_captures(folder):
	if DirAccess.make_dir_recursive_absolute(folder)!=OK:
		arena.get_tree().quit(7)
		return
	arena.diagnostic_mode=true
	arena.stage_motion=false
	arena.round_config={"hp":100,"time":99,"qi":300,"boxes":false,"step":false,"wins":1}
	arena.set_physics_process(false)
	arena.release_log=FileAccess.open(folder+"/actual-release.csv",FileAccess.WRITE)
	if arena.release_log:arena.release_log.store_line("step,profile,kind,key,cell,face,zoom,offset_px")
	arena.go("fight")
	var ok=true
	for scenario in preload("res://stage4b_capture.gd").EFFECT_CASES:
		var pair=stage4_case(scenario[0],scenario[2])
		var label="%s-%s-%s"%[scenario[0],scenario[1],scenario[3]]
		pair[0].qi=300.0
		var inputs=["super"]
		if scenario[1]=="SI":inputs.push_front("down")
		elif scenario[1]=="WI":inputs.push_front("up")
		if scenario[3]=="guard":arena.held[1]={"down":true}
		for step in 240:
			if step==3:stage3b_capture_input(0,inputs,true)
			if step==4:stage3b_capture_input(0,inputs,false)
			core_step(1)
			if step%3==0:
				arena.stage4_mask=true
				ok=(await save_stage3a_frame(folder,"%s-mask-%03d"%[label,step])) and ok
				arena.stage4_mask=false
				if step in [6,15,27,45,63,87,105,123,153,183,213,237]:
					ok=(await save_stage3a_frame(folder,"%s-scene-%03d"%[label,step])) and ok
				if step==6 and scenario[3]=="hit":
					arena.suppress_banner=true
					ok=(await save_stage3a_frame(folder,label+"-banner-off")) and ok
					arena.suppress_banner=false
					arena.suppress_hud=true
					ok=(await save_stage3a_frame(folder,label+"-hud-off")) and ok
					arena.suppress_hud=false
					arena.suppress_dimming=false
					ok=(await save_stage3a_frame(folder,label+"-dimming-on")) and ok
					arena.suppress_dimming=true
					arena.suppress_skill_text=true
					ok=(await save_stage3a_frame(folder,label+"-skill-text-off")) and ok
					arena.suppress_skill_text=false
		var exercised=pair[0].cast_serial>0
		if not exercised:push_error("Stage 4 effects capture did not start "+label)
		ok=ok and exercised
		print("STAGE4_EFFECT ",label," target_hp=",pair[1].hp," combo=",pair[0].max_combo," cast=",pair[0].cast_serial)
	if arena.release_log:
		for release_case in [["fy","超必杀"],["fy2","超必杀"],["lg2","招1"],["lg3","招1"]]:
			for distance in [240,965]:
				var pair=stage4_case(release_case[0],distance)
				pair[0].qi=300.0
				pair[0].x=arena.stage_data.right-420
				pair[1].x=pair[0].x-distance
				pair[0].face=-1
				pair[1].face=1
				test_keys(0,stage3c_command_keys(release_case[1],0))
				core_step(200)
		arena.release_log.close()
		arena.release_log=null
	arena.get_tree().quit(0 if ok else 7)

func stage4_audio_capture(folder):
	if DirAccess.make_dir_recursive_absolute(folder)!=OK:
		arena.get_tree().quit(7)
		return
	arena.diagnostic_mode=true
	arena.stage_motion=false
	arena.set_physics_process(false)
	arena.impact_audio.configure_trace(folder+"/events.csv")
	var channels=["Master","Battle","SFX","Voice"]
	var buses=["Master","Battle Post","SFX Post","Voice Post"]
	var recorders=[]
	for channel in buses:
		var recorder=AudioEffectRecord.new()
		recorder.format=AudioStreamWAV.FORMAT_16_BITS
		AudioServer.add_bus_effect(AudioServer.get_bus_index(channel),recorder)
		recorder.set_recording_active(true)
		recorders.append(recorder)
	print("STAGE4_AUDIO_DEVICE ",AudioServer.get_output_device()," mix_rate=",AudioServer.get_mix_rate())
	arena.round_config={"hp":100,"time":99,"qi":300,"boxes":false,"step":false,"wins":1}
	arena.impact_audio.set_mix([100,100,100])
	arena.go("fight")
	for scenario in [["normal_hit","fy",100,["attack"],100],["normal_whiff","fy",340,["attack"],72],
		["guard","fy",100,["attack"],75],["parry","fy",88,["down","skill"],85],
		["fang","lg",190,["skill"],110],["five_swords","fy2",275,["down","super"],185],
		["palm","fy",255,["down","super"],165],["sanqi","lg",170,[],125]]:
		arena.impact_audio.log_audio("QA",scenario[0],"")
		var pair=stage4_case(scenario[1],scenario[2])
		if scenario[0]=="guard":arena.held[1]={"down":true}
		if scenario[0]=="sanqi":pair[0].hp=pair[0].hp_max*0.14
		for step in int(scenario[4]):
			if step==3:stage3b_capture_input(0,scenario[3],true)
			if step==4:stage3b_capture_input(0,scenario[3],false)
			if scenario[0]=="parry":
				if step==7:arena.strike_hit(pair[1],pair[0],{"power":31.0,"hitType":1,"slot":"砍1"})
			core_step(1)
			await arena.get_tree().physics_frame
		arena.impact_audio.log_audio("QA",scenario[0]+"_end","")
	for mode_index in 4:
		var label=["mute_bgm","mute_sfx","mute_voice","mute"][mode_index]
		var levels=[100,100,100]
		if mode_index==3:levels=[0,0,0]
		else:levels[mode_index]=0
		arena.impact_audio.set_mix([100,100,100])
		arena.impact_audio.play_voice("lg_sanqi")
		for elapsed in 30:
			arena.impact_audio.tick_audio()
			await arena.get_tree().physics_frame
		arena.impact_audio.log_audio("QA",label+"_start","")
		arena.impact_audio.set_mix(levels)
		for elapsed in 60:
			if elapsed%12==0:arena.impact_audio.play_effect("sword_swing")
			arena.impact_audio.tick_audio()
			await arena.get_tree().physics_frame
		arena.impact_audio.log_audio("QA",label+"_end","")
	arena.impact_audio.set_mix([100,100,100])
	for elapsed in 35:
		arena.impact_audio.tick_audio()
		await arena.get_tree().physics_frame
	var ok=true
	for index in channels.size():
		var recorder=recorders[index]
		recorder.set_recording_active(false)
		var result=recorder.get_recording()
		ok=result!=null and result.save_to_wav(folder+"/"+channels[index].to_lower()+".wav")==OK and ok
	arena.get_tree().quit(0 if ok else 7)

func stage4b_captures(folder):
	var capture=load("res://stage4b_capture.gd").new()
	await capture.run(arena,folder)

func stage4b_movie(options):
	var capture=load("res://stage4b_capture.gd").new()
	await capture.movie(arena,options)
