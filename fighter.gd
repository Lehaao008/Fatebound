extends RefCounted
# 坐标使用角色原点，攻击框和受击框同取自 SWF 的显示列表。
var data: Dictionary
var forms: Array
var profiles: Dictionary
var profile_id := ""
var base_profile_id := ""
var hit_shake_ticks := 0
var hit_shake_amp := 0.0
var hit_shake_total := 0
var hurt_alternator: int = 0
const NORMAL_STANDOFF_GAP := 0.0
const NORMAL_FIRST_CONTACT_RANGE := 84.0
const NORMAL_FOLLOW_CONTACT_RANGE := 72.0
var profile: Dictionary
var base_moves: Dictionary
var route_index := -1
var route_progress := 0
var route_tick := 0
var repeat_until := {}
var chain_follow := ""
var chain_expires := 0
var river_parry_ready := 0
var dash_destination := 0.0
var dash_remaining := 0
var dash_cross_direction := 0
var dash_arrival_face := 0
var dash_target_y := INF
var dash_follow_launch := false
var fast_fall := false
var last_juggle_hit := 0
var tick := 0
var commands := {}
var training_resources: bool = false
var notice := ""
var notice_ticks := 0
var hero: int
var form := 0
var x: float
var left_edge:=0.0
var right_edge:=2047.0
var y := 0.0
var vx := 0.0
var vy := 0.0
var face := 1
var hp := 1000.0
var qi := 0.0
var hp_max:=1000.0
var moves={}
var move={}
var elapsed=0
var prior_combo={}
var weakened=0
var cooldown=0
var space_lock=0
var transformed=false
var river_frames=0
var rewound=false
var history: Array[Vector2]=[]
var tint_frames=0
var hit_color=Color.WHITE
var made_contact_at=-1
var stamina := 100.0
var support := 100.0
var assist := 0
var action := ""
var frame := 1
var last := 1
var stun := 0
var hurt_elapsed := 0
var invul := 0
var chain := 0
var combo := 0
var max_combo := 0
var damage_dealt := 0.0
var parry_count := 0
var combo_time := 0
var steel := false
var air_chain := false
var movement={}
var world_top=-365.0
var walk_distance := 0.0
var locomotion=preload("res://scripts/battle/locomotion_controller.gd").new()
var animation_step=0
const FALL_ACCEL=2.5
var jumps_used=0
var phase_frames=0
var pass_through_frames := 0
var air_dashes_used := 0
var cumulative_hurt := 0.0
var river_water := 200.0
const RIVER_MAX := 500.0
var river_parry_spent := false
var profile_parry_spent := false
var river_parry_tick := 0
var move_clean_contact := false
var ordinary_jump := false
var river_sealed := false
var fy_phase2_timer := 0
var wuzhi_hit_stacks := 0
var lg_phase := 1
var lg_berserk := 0
var lg_exhausted := false
var lg_analyze_cd := 0
var reflected_projectile := false
var clean_hit := false
var pushbox_half_width=40.0
var unpaid_cost=0.0
var cast_serial=0
var normal_hits=0
const LEGACY_NORMAL_SLOTS=["砍1","砍2","砍3","砍4","砍5"]
const NORMAL_SLOTS=LEGACY_NORMAL_SLOTS+["砍6"]
const RHYTHM_SCRIPT="res://scripts/battle/combo_rhythm_controller.gd"
var rhythm
var rhythm_id: String
var queued_normal_slot := ""
var sprint_pose: Dictionary = {}
var guard_meter := 100.0
var guard_recovery_delay := 0
var wall_bounce_spent := false
var wall_launch_direction := 0
var impact_hold := 0
const MELEE_SLOTS=NORMAL_SLOTS+["跳砍","砍技1","砍技2","背身","派生3","派生4"]
var normal_previous=""
var normal_previous_age=0
var normal_previous_shared=0
var normal_follow_press_age=-1
var normal_accept_step=-1
var normal_press_step=-1
var last_attack_press_step=-1
var normal_contact_age=-1
var normal_contact_kind=""
var jump_windup=0
var jump_age=0
var jump_direction=0
var landing_frames=0
var air_attack_hit=false
var juggle_hits=0
var flight_age=0
var bounced=false
var tech_frames=0
var backstep_cooldown=0
var backstep_origin_face=0
var backstep_charge=0
var impact_type=0
var turn_window=0
var gravity := true
var heavy_hurt := false
var next := {}
var used := {}
var pending := {}
var held := {}
var signal_fx := []
var display_name := ""
var banner := 0
var strike_branch := ""
var trigger_box := ""
var touch_branch := ""
var contact := false
var locked := false
const FREE = ["站立","走","防御","防御恢复","跳","跳中","落","落地","起身"]
const SUPER_QI_COST = {"必杀":100, "上必杀":100, "超必杀":300, "空中必杀":100}
const PASSIVE_QI_PER_TICK = 0.0
const CANCEL = {"setZhao1":"招1","setZhao2":"招2","setZhao3":"招3","setSkill1":"砍技1","setSkill2":"砍技2","setBisha":"必杀","setBishaUP":"上必杀","setBishaSUPER":"超必杀","setDash":"瞬步"}
func _init(index: int, packs: Array, start_x: float, rules: Dictionary, combat_profiles: Dictionary, base_id: String):
	base_moves=rules
	profiles=combat_profiles
	hero=index
	# The index still selects the legacy sprite/timeline pack. Profiles drive behavior.
	base_profile_id=base_id
	forms=packs
	data=forms[0]
	x=start_x
	rhythm_id=str(get_instance_id())
	if ResourceLoader.exists(RHYTHM_SCRIPT):
		rhythm=load(RHYTHM_SCRIPT).new()
	refresh_profile()
	play("站立")

func refresh_profile():
	var rule=profiles[base_profile_id].transform_rule
	var phase=lg_phase if rule.tracker=="dragon_phase" else 1+int(rewound)
	var id=str(rule.phase_profiles[phase-1])
	if id==profile_id:return
	profile_id=id
	profile=profiles.get(id,{})
	moves=base_moves.duplicate(true)
	for label in profile.get("moves",{}):
		if not moves.has(label):moves[label]={}
		moves[label].merge(profile.moves[label],true)
		moves[label].hit_frames=moves[label].hit_frames.map(func(frame_index):return int(frame_index))
		moves[label]["profile_id"]=id
	data=forms[int(profile.transform_rule.pack_index)]
	pending.clear()
	commands.clear()
	repeat_until.clear()
	chain_follow=""
	route_index=-1
	route_progress=0
	notice=""
	notice_ticks=0
	ordinary_jump=false
	signal_fx.append(["profile",id])

func backing_label(label: String) -> String:
	if label=="背身":label="砍技1"
	if data.labels.has(label):return label
	if label=="砍6" and data.labels.has("砍5"):return "砍5"
	if moves.get(label,{}).get("frames",0)>0 and data.labels.has("站立"):return "站立"
	return ""

func show_notice(message: String):
	notice=message
	notice_ticks=90
	signal_fx.append(["log","command_reject %s %s"%[profile_id,message]])

func current_route() -> Array:
	return [] if route_index<0 else profile.routes[route_index]

func open_route() -> bool:
	return route_index>=0 and route_progress<current_route().size() and tick<=route_tick

func route_for(label: String) -> String:
	if not open_route():return label
	var route=current_route()
	if route_progress>=route.size() or route[route_progress]!=label:return label
	return "派生"+str(3+route_index) if route_progress==route.size()-1 else label

func register_route_contact(slot: String):
	for i in profile.get("routes",[]).size():
		if profile.routes[i][0]!=slot:continue
		route_index=i
		route_progress=1
		route_tick=tick+8
		return
	if open_route() and route_progress>1 and current_route()[route_progress-1]==slot:route_tick=tick+50

func uses_river_parry() -> bool:
	return counter_kind()=="river"

func uses_dragon_parry() -> bool:
	return counter_kind()=="dragon"

func counter_kind() -> String:
	var policy: Dictionary=profile.counter_policy
	return str(policy.kind)

func try_command(button: String) -> bool:
	if not commands.has(button):return false
	var entry=commands[button]
	var label=str(entry.label)
	if label=="normal":
		if uses_rhythm() and action in NORMAL_SLOTS:
			var following=next_normal_slot()
			if rhythm.buffer_normal_input(rhythm_id,elapsed,following):queued_normal_slot=following
			consume([button])
			return false
		var continuation=chain_follow if movement.get("stage4d",false) and not locked and tick<chain_expires and chain_follow!="" else "砍1"
		label=next.get("attack",continuation)
	if label=="摔1" and not entry.get("within_throw",false):return false
	if label=="超必杀" and y<0:return false
	if label in ["跳砍","跳招","空中必杀"] and y>=0:return false
	var base=label
	var route_direction=profile.transform_rule.directional_routes or entry.get("neutral",true)
	if route_direction:label=route_for(label)
	var routed=route_direction and (label!=base or (open_route() and current_route()[route_progress]==base))
	if routed:
		if route_progress==1 and tick<route_tick-6:return false
		if route_progress>1 and current_route()[route_progress-1]==move.get("slot",""):
			var strikes=move.get("hit_frames",[])
			var minimum=4 if strikes.is_empty() else int(strikes[0])
			if elapsed<minimum:return false
	if not can(label) and not routed:return false
	if movement.get("stage4d",false) and (tick<int(repeat_until.get(label,0)) or
			(label=="招2" and uses_river_parry() and tick<river_parry_ready)):
		consume([button])
		return false
	var cost=float(moves.get(label,{}).get("qi",0))
	if not can_afford(cost):
		show_notice("%s需 %d 气／当前 %d"%[moves[label].name,cost,qi])
		consume([button])
		return false
	if not act(label,-1,routed,entry.face):
		if base=="招2" and uses_river_parry() and (river_sealed or river_water<float(movement.get("river_parry_min_water",40))):consume([button])
		return false
	if routed:
		if label!=base:
			signal_fx.append(["log","route_finish %s %s"%[profile_id,move.get("move_id",label)]])
			route_index=-1
		else:
			route_progress+=1
			route_tick=tick+50
	var used_buttons=[button]
	if base=="摔1":used_buttons.append("dash")
	consume(used_buttons)
	return true

func queue_commands(other, down: Dictionary, pressed: Dictionary):
	var low=down.get("down",false) or pressed.get("down",false)
	var up=down.get("up",false) or pressed.get("up",false)
	var dir=int(down.get("right",false) or pressed.get("right",false))-int(down.get("left",false) or pressed.get("left",false))
	var air=y<0 and landing_frames==0
	var throw_reach=absf(other.y-y)<70 and absf(other.x-x)<=float(movement.get("throw_range",96))
	if pressed.get("attack",false):
		var label="normal"
		if air:label="跳砍"
		elif throw_reach and (pressed.get("dash",false) or (not dash_cancel_open() and (held.get("dash",false) or pending.has("dash")))):label="摔1"
		elif up:label="砍技2"
		elif low:label="砍技1" if dir==face else "背身"
		commands.attack={"label":label,"face":face,"within_throw":throw_reach,"neutral":dir==0 and not low and not up}
	if pressed.get("skill",false):
		commands.skill={"label":"跳招" if air else ("招2" if low else ("招3" if up else "招1")),"face":face,"neutral":dir==0 and not low and not up}
	if pressed.get("super",false):
		var landing_super=air and low and open_route() and current_route()[route_progress]=="超必杀"
		commands.super={"label":"空中必杀" if air and not landing_super else ("超必杀" if low else ("上必杀" if up else "必杀")),"face":face,"neutral":dir==0 and not low and not up}
		if landing_super:pending.super=15
func play(label: String):
	var backing=backing_label(label)
	if backing=="":return
	var stopped_running: bool = action == "走" and label == "站立" and movement.get("stage5c", false)
	if movement.get("stage5c", false) and action == "瞬步" and dash_remaining == 1:
		x = dash_destination
	action=label
	if label!="走":
		if stopped_running:
			locomotion.rest(self)
		else:
			locomotion.reset()
		sprint_pose.clear()
	queued_normal_slot=""
	if rhythm!=null:rhythm.reset(rhythm_id)
	dash_remaining=0
	dash_cross_direction=0
	dash_arrival_face=0
	dash_target_y=INF
	dash_follow_launch=false
	normal_previous=""
	normal_previous_age=0
	normal_previous_shared=0
	normal_follow_press_age=-1
	normal_accept_step=-1
	normal_press_step=-1
	normal_contact_age=-1
	normal_contact_kind=""
	animation_step=0
	unpaid_cost=0
	move=moves.get(label,{})
	elapsed=0
	if uses_rhythm() and label in NORMAL_SLOTS and not move.get("hit_frames",[]).is_empty():
		rhythm.on_normal_start(rhythm_id,label,move,int(move.hit_frames[0]))
	made_contact_at=-1
	move_clean_contact=false
	river_parry_spent=false
	river_parry_tick=0
	frame=int(data.labels[backing])
	last=data.frames.size()
	for value in data.labels.values():
		if int(value)>frame: last=mini(last,int(value)-1)
	next.clear()
	used.clear()
	steel=lg_berserk>0 and not movement.get("stage4d",false)
	contact=false
	strike_branch=""
	trigger_box=""
	touch_branch=""
	locked=not action in FREE
	gravity=true
	if move.has("name"):
		display_name=move.name
		banner=36
func row() -> Dictionary:
	return data.frames[clampi(frame-1,0,data.frames.size()-1)]
func dash_cancel_open() -> bool:
	if not movement.get("stage4d", false) or action != "瞬步" or not move.is_empty():
		return false
	if movement.get("stage5c", false):
		return dash_remaining <= 1
	return animation_step + 1 >= int(movement.dash_cancel_tick)

func can(label: String) -> bool:
	return stun==0 and not lg_exhausted and (not locked or next.has(label) or dash_cancel_open())

func can_afford(cost: float) -> bool:
	return qi>=cost if movement.get("stage5a",false) else qi+0.0001>=cost

func act(label: String, cost: float=-1.0, route_cancel: bool=false, command_face: int=0) -> bool:
	if cost<0:cost=moves.get(label,{}).get("qi",0)
	if movement.get("stage5a",false) and SUPER_QI_COST.has(label):cost=SUPER_QI_COST[label]
	var backing=backing_label(label)
	if backing=="" or stun>0 or not (route_cancel or can(label) or (label=="背身" and can(backing))) or not can_afford(cost):return false
	if command_face!=0 and not (movement.get("stage5c", false) and dash_cancel_open()):face=command_face
	if movement.get("stage4d",false) and tick<int(repeat_until.get(label,0)):return false
	if label=="招2" and uses_river_parry():
		if river_sealed or river_water<float(movement.get("river_parry_min_water",40)):
			signal_fx.append(["notice","逆流封印"])
			return false
		if movement.get("stage4d",false) and tick<river_parry_ready:return false
	if label=="背身" and (backstep_cooldown>0 or space_lock>0):return false
	if label=="背身" and moves[label].style=="profile_action":backstep_cooldown=100
	if label=="万解" and space_lock>0:return false
	var old_backstep=label=="背身" and moves[label].style!="profile_action"
	var delayed=cost>0 and moves.get(label,{}).has("startup") and not (movement.get("stage5c",false) and SUPER_QI_COST.has(label))
	if not delayed and not old_backstep:qi=maxf(0,qi-cost)
	if label=="砍1":normal_hits=0
	if moves.get(label,{}).get("style")=="five_swords":wuzhi_hit_stacks=0
	cast_serial+=1
	profile_parry_spent=false
	if locked:signal_fx.append(["log","cancel_ok %s → %s"%[action,label]])
	var previous_action=action
	var previous_age=elapsed
	var shared=normal_follow_preview_count()
	play("砍技1" if old_backstep else label)
	var segment=NORMAL_SLOTS.find(label)
	if movement.get("stage4d",false):
		var repeat_ticks=int(move.get("repeat_lock_ticks",0))
		if repeat_ticks>0:repeat_until[label]=tick+repeat_ticks
		if label=="招2" and uses_river_parry():
			river_parry_ready=tick+int(movement.get("river_parry_cooldown_ticks",0))
			river_water=maxf(0,river_water-float(movement.get("river_parry_water_cost",0)))
		chain_follow=""
	if segment>=0:
		vx=0.0
		normal_accept_step=tick+1
		normal_press_step=last_attack_press_step
		if segment>0 and previous_action==NORMAL_SLOTS[segment-1]:
			normal_previous=previous_action
			normal_previous_age=previous_age
			normal_previous_shared=shared
	if delayed and not old_backstep:unpaid_cost=cost
	if old_backstep:
		move=moves[label]
		if profile.counter_policy.dragon_armor_counter and lg_phase>=2:
			move=move.duplicate()
			move.merge(move.phase2,true)
		banner=36
		display_name=move.name
		backstep_origin_face=0
		backstep_charge=0
	if label=="瞬步" and movement.get("stage5a",false):signal_fx.append(["afterimage",x,y,face])
	signal_fx.append(["move",label,move])
	
	return true
func uses_rhythm() -> bool:
	return movement.get("stage5c",false) and rhythm!=null

func next_normal_slot() -> String:
	var segment=NORMAL_SLOTS.find(action)
	return NORMAL_SLOTS[segment+1] if segment>=0 and segment<NORMAL_SLOTS.size()-1 else ""

func normal_follow_preview_count() -> int:
	if uses_rhythm():return 0
	if normal_follow_press_age<0 or not pending.has("attack") or action not in NORMAL_SLOTS:return 0
	var first_contact=int(move.hit_frames[0])
	var recovery=maxi(normal_follow_press_age,maxi(first_contact,normal_contact_age))
	return clampi(elapsed-recovery,0,2)

func normal_cancel_window() -> bool:
	var window=move.get("hit_cancel_window",move.get("cancel_window",[])) if move_clean_contact else move.get("cancel_window",[])
	if window.size()!=2:return false
	var first=int(window[0])-1
	if movement.get("stage4d",false) and action in NORMAL_SLOTS and not contact and not move_clean_contact and not move.hit_frames.is_empty():
		first=maxi(first,int(move.hit_frames[0]))
	return elapsed>=first and elapsed<=int(window[1])-1

func update_move_cancels():
	if uses_rhythm() and action in NORMAL_SLOTS:
		next.clear()
		var hit_frame=int(move.hit_frames[0])
		var cancel_open=elapsed>=hit_frame+2 if move_clean_contact else normal_cancel_window()
		if cancel_open:
			for label in move.get("cancel_into",[]):
				if label not in NORMAL_SLOTS and backing_label(label)!="":next[label]=true
		if move_clean_contact and elapsed>=hit_frame+2:
			next["瞬步"]=true
			next["跳"]=true
		return
	if movement.get("stage4d",false) and move.has("cancel_into"):
		next.clear()
		if not normal_cancel_window():return
		for label in move.cancel_into:
			if backing_label(label)=="" or label==action:continue
			next[label]=true
			if label in NORMAL_SLOTS:next["attack"]=label
		return
	if action not in NORMAL_SLOTS or not moves.has("砍5"):return
	next.clear()
	if not normal_cancel_window():return
	if move_clean_contact and action in ["砍3","砍4"]:next["派生"+action.right(1)]=true
	for label in ["背身","砍技1","砍技2","招1","招2","招3","必杀","上必杀"]:next[label]=true
	var following="砍"+str(int(action.right(1))+1)
	if backing_label(following)!="":
		next["attack"]=following
		next[following]=true

func consume(keys: Array):
	for key in keys:
		pending.erase(key)
		commands.erase(key)
func update_input(other, down: Dictionary, pressed: Dictionary):
	held=down
	if pressed.get("attack",false):
		last_attack_press_step=tick+1
		var modifier=["up","down","jump","dash"].any(func(key):return down.get(key,false) or pressed.get(key,false))
		if not modifier and action in NORMAL_SLOTS and not pending.has("attack"):
			normal_follow_press_age=elapsed
	if uses_river_parry() and action=="招2" and elapsed>=river_parry_duration():
		play("站立")
	update_move_cancels()
	for key in pressed:
		if pressed[key]:
			pending[key]=int(movement.get("normal_chain_buffer_ticks",5)) if key in ["attack","skill","super"] else 5
	queue_commands(other,down,pressed)
	var dir=int(down.get("right",false))-int(down.get("left",false))
	var low=down.get("down",false) or pressed.get("down",false)
	var up=down.get("up",false) or pressed.get("up",false)
	var modern=movement.get("stage4d",false)
	var stage5c=movement.get("stage5c",false)
	var a=pending.has("attack")
	var k=pending.has("jump")
	var dash=pending.has("dash")
	var follow=move.get("jump_follow_ticks",[])
	var jump_follow=move_clean_contact and not follow.is_empty() and elapsed>=int(follow[0]) and elapsed<=int(follow[1])
	if turn_window>0 and dir!=0 and stun==0 and not (stage5c and action=="瞬步" and dash_remaining==1):face=dir
	if (pending.has("assist") or pending.has("assist_alt") or pending.has("assist_sword")) and support>=100 and cooldown==0 and stun==0:
		support=0
		cooldown=720
		signal_fx.append(["assist",4 if assist==2 or pending.has("assist_sword") else assist*2+int(pending.has("assist_alt"))])
		consume(["assist","assist_alt","assist_sword"])
	if lg_exhausted:
		for button in pending.keys():consume([button])
		return
	if stun<=0:hurt_alternator=0
	if stage5c and dash and action=="防御" and space_lock==0 and try_dash(other,dir,low,up):
		consume(["dash"])
	elif stage5c and stun>0:
		if dash and qi>=100.0 and space_lock==0:
			qi-=100.0
			stun=0
			hurt_alternator=0
			impact_hold=0
			cumulative_hurt=0.0
			flight_age=0
			juggle_hits=0
			tech_frames=0
			wall_launch_direction=0
			begin_stage5c_dash(other,dir,low,false,18,true)
			consume(["dash","jump"])
	elif stun>0:
		var airborne=y<0 or tech_frames>0
		var escape_ready=cumulative_hurt>=float(movement.get("escape_hurt_threshold",360.0))
		var price=25 if escape_ready else (50 if airborne else 60)
		if (dash or (k and airborne)) and qi>=price and space_lock==0:
			qi-=price
			stun=0
			cumulative_hurt=0
			flight_age=0
			juggle_hits=0
			tech_frames=0
			if movement.get("stage5a",false):signal_fx.append(["afterimage",x,y,face])
			x=clampf(other.x-other.face*96,left_edge,right_edge)
			y=0
			vy=0
			jumps_used=0
			air_dashes_used=0
			play("瞬步")
			move={}
			invul=40
			consume(["dash","jump"])
	elif jump_windup>0 or landing_frames>0:
		pass
	elif y<0:
		var follow_launch := dash_follow_launch and dash_cancel_open()
		if (air_chain or dash_cancel_open()) and (try_command("super") or try_command("skill") or try_command("attack")):
			if follow_launch and action == "跳砍":
				vx = other.vx
				vy = other.vy
		elif dash and try_dash(other,dir,low,up):consume(["dash"])
		elif k and (not locked or dash_cancel_open() or (not modern and action=="瞬步" and animation_step>=int(movement.get("dash_cancel_tick",7)))):
			if modern and low:
				fast_fall=true
				vy=maxf(vy,float(movement.fast_fall_velocity))
				jumps_used=1+int(movement.get("max_air_jumps",1))
				play("落")
			else:start_air_jump(dir)
			consume(["jump"])
		elif modern and ordinary_jump and not locked and dir!=0:
			vx=move_toward(vx,dir*float(movement.air_steering_speed),float(movement.air_steering_accel))
	elif stage5c and k and pending.has("super") and can_afford(SUPER_QI_COST["空中必杀"]) and can("跳"):
		start_air_jump(dir)
		commands.super.label="空中必杀"
		try_command("super")
		consume(["jump"])
	elif a and k and not transformed and act("万解"):
		consume(["attack","jump"])
	elif try_command("super") or try_command("attack") or try_command("skill"):
		pass
	elif low and (not locked or dash_cancel_open()) and not dash:
		if action!="防御":play("防御")
		vx=0
	elif dash and try_dash(other,dir,low,up):
		consume(["dash"])
	elif k and (not locked or dash_cancel_open() or (not modern and action=="瞬步" and animation_step>=int(movement.get("dash_cancel_tick",7))) or next.has("attack") or next.has("跳") or jump_follow or (open_route() and current_route()[route_progress]=="K")):
		if open_route() and current_route()[route_progress]=="K":
			route_progress+=1
			route_tick=tick+50
		jump_windup=int(movement.get("jump_start_ticks",1))
		jump_age=0
		jump_direction=face if jump_follow and dir==0 else dir
		if modern and jump_direction==0 and action=="走":
			jump_direction=int(signf(vx))
		air_attack_hit=false
		vx=0
		play("起跳" if data.labels.has("起跳") else "跳")
		consume(["jump"])
	elif dir!=0 and (not locked or dash_cancel_open()):
		if action!="走":play("走")
		if stage5c:
			step_sprint(dir)
		elif movement.get("stage5b",false):
			vx=locomotion.step_legacy(dir,face,movement)
		else:vx=dir*float(movement.get("ground_velocity_world",7.2))
	elif not locked and action=="走" and movement.get("stage5b",false) and (locomotion.can_brake() if stage5c else locomotion.can_brake_legacy()):
		if stage5c:step_sprint(0)
		else:vx=locomotion.step_legacy(0,face,movement)
	elif not locked:
		if action!="站立":play("站立")
		vx=0
	for key in pending.keys():
		if key!="jump" or landing_frames==0:pending[key]-=1
		if pending[key]<=0:consume([key])
func step_sprint(dir: int) -> void:
	var phase: String = locomotion.move_phase
	sprint_pose=locomotion.step(self,dir,true,locked,int(movement.run_accel_ticks))
	vx=sprint_pose.world_vx
	if phase!=sprint_pose.move_phase and sprint_pose.move_phase in ["start","stop"]:
		signal_fx.append(["motion","sprint_start" if dir!=0 else "sprint_stop"])

func start_air_jump(dir):
	var modern=movement.get("stage4d",false)
	var ceiling=world_top if modern else maxf(world_top,-365.0)
	if y<0 and y<=ceiling+1.0:return
	if y<0 and jumps_used>=1+int(movement.get("max_air_jumps",1)) and not movement.get("unlimited_mobility",false):
		return
	var next_count=jumps_used+1
	play("跳")
	jumps_used=next_count
	jump_age=0
	air_chain=true
	y=minf(y,-0.001)
	ordinary_jump=true
	fast_fall=false
	vy=float(movement.get("jump_velocity_world",-28.1) if next_count==1 else movement.get("double_jump_velocity_world",-23.8))
	if modern:
		if dir!=0:vx=dir*float(movement.jump_run_velocity)
	else:vx=dir*5.5
	if dir!=0:face=dir
	signal_fx.append(["motion","jump"])
	if next_count>1:signal_fx.append(["air_step",x,y,face])

func try_dash(other,dir,low,up):
	var modern=movement.get("stage4d",false)
	if movement.get("stage5c",false):
		var guarding=action=="防御"
		var launch_chase: bool = not low and can_chase_launch(other)
		if space_lock>0 or (not guarding and not launch_chase and not can("瞬步")) or stamina<float(movement.dash_stamina_cost):
			return false
		if y<0 and air_dashes_used>=int(movement.max_air_dashes):return false
		stamina-=float(movement.dash_stamina_cost)
		if guarding:
			stun=0
			hurt_alternator=0
			impact_hold=0
		begin_stage5c_dash(other, dir, low, up, int(movement.dash_invul_ticks), false, launch_chase)
		return true
	if space_lock>0 or (locked and not (can("瞬步") if modern else (action=="瞬步" or next.has("瞬步")))):return false
	var air=y<0
	var stam_cost=float(movement.get("ghost_stamina_cost",35.0)) if low or up else float(movement.get("dash_stamina_cost",30.0))
	if stamina<stam_cost or (air and air_dashes_used>=int(movement.get("max_air_dashes",1))):return false
	stamina=maxf(0.0,stamina-stam_cost)
	if air:air_dashes_used+=1
	var direction=dir if dir!=0 else face
	var distance=movement.get("ghost_jump",118) if up else (movement.get("ghost_step",130) if low else movement.get("dash",100))
	signal_fx.append(["afterimage",x,y,direction])
	play("瞬步")
	move={}
	face=direction
	if modern:
		pass_through_frames=int(movement.dash_pass_through_ticks)
		invul=maxi(invul,int(movement.dash_invul_ticks))
		var travel=float(movement.air_dash if air else movement.dash)
		var target=x+direction*travel
		if low and absf(other.x-x)<=float(movement.ghost_step) and absf(other.y-y)<float(movement.pushbox_height):
			var toward=1 if other.x>=x else -1
			var spacing=pushbox_half_width+other.pushbox_half_width
			target=other.x+toward*spacing
			dash_cross_direction=toward
			face=toward
		dash_destination=clampf(target,left_edge,right_edge)
		dash_remaining=int(movement.dash_travel_ticks)
	else:
		pass_through_frames=8
		invul=maxi(invul,12)
		x=clampf(x+direction*float(distance),left_edge,right_edge)
	if not movement.get("stage5a",false) and profile.vfx_palette.dash_style=="blood_dash":
		signal_fx.append(["vfx_front",profile.vfx_palette.dash_style,x,y-64,face])
	vx=0
	if up:
		ordinary_jump=false
		if not air:jumps_used=1
		y=minf(y,-0.001)
		vy=-14
		air_chain=true
	signal_fx.append(["move","瞬步",moves.get("瞬步",{})])
	return true

func can_chase_launch(other) -> bool:
	return move_clean_contact and absf(other.x - x) <= 520.0 and other.stun > 0 \
		and other.y < 0.0 and other.action in ["击飞", "击飞_落", "击飞_弹"]

func begin_stage5c_dash(other, dir: int, low: bool, up: bool, immunity: int, substitution := false, launch_chase := false) -> void:
	var origin := Vector2(x, y)
	var airborne := y < 0.0
	var direction := dir if dir != 0 else face
	var travel := float(movement.ghost_step if low else (movement.air_dash if airborne else movement.dash))
	var target_x := x + direction * travel
	var target_y := INF
	var toward := 1 if other.x >= x else -1
	var arrival_face := direction
	var cross_direction := 0
	var sep := absf(other.x - x)
	var pursuing := false
	if sep <= 520.0:
		if substitution:
			target_x = other.x - other.face * 96.0
			arrival_face = other.face
			cross_direction = -other.face
		elif low:
			target_x = other.x + toward * 135.0
			arrival_face = -toward
			cross_direction = toward
		elif launch_chase or (other.y < -36.0 and (up or combo > 0 or move_clean_contact)):
			target_x = other.x - toward * 52.0
			target_y = clampf(other.y + 8.0, -360.0, -24.0)
			arrival_face = toward
			pursuing = true
		elif not airborne and (dir == 0 or dir == toward):
			if sep <= 130.0:
				target_x = other.x + toward * 78.0
				arrival_face = -toward
				cross_direction = toward
			else:
				target_x = other.x - toward * 58.0
				arrival_face = toward
	play("瞬步")
	move = {}
	dash_destination = clampf(target_x, left_edge, right_edge)
	dash_target_y = target_y
	dash_follow_launch = launch_chase
	dash_remaining = int(movement.dash_travel_ticks)
	dash_cross_direction = cross_direction
	dash_arrival_face = arrival_face
	face = int(signf(dash_destination - x)) if not is_equal_approx(dash_destination, x) else arrival_face
	vx = 0.0
	pass_through_frames = int(movement.dash_pass_through_ticks)
	invul = maxi(invul, immunity)
	if airborne or pursuing: air_dashes_used += 1
	if pursuing:
		ordinary_jump = false
		vy = 0.0
		air_chain = true
	elif up and not low and not substitution:
		ordinary_jump = false
		y = minf(y, -0.001)
		vy = -14.0
		air_chain = true
	var travel_y := target_y - origin.y if pursuing else 0.0
	if up and not low and not substitution and not pursuing:
		var steps := maxi(1, dash_remaining - 1)
		travel_y = vy * 0.5 * steps + FALL_ACCEL * 0.125 * steps * steps
		travel_y = maxf(world_top - origin.y, travel_y)
	signal_fx.append(["shunpo", origin, Vector2(dash_destination - origin.x, travel_y), face])
	signal_fx.append(["move", "瞬步", moves.get("瞬步", {})])

func river_parry_duration() -> int:
	if movement.get("stage4d",false):
		return int(movement.get("river_parry_duration_ticks",18))
	return int(movement.get("river_parry_total_ticks",20))

func begin_combat_tick():
	if uses_river_parry() and action=="招2":river_parry_tick=elapsed+1

func river_parry_state() -> String:
	if not uses_river_parry() or action!="招2" or stun>0 or hp<=0:return ""
	if river_parry_spent:return "成功"
	if river_parry_tick<int(movement.get("river_parry_first_tick",4)):return "起手"
	if river_parry_tick<=mini(river_parry_duration(),int(movement.get("river_parry_last_tick",12))):return "可弹反"
	return "收招"

func parry_window() -> Vector2i:
	if uses_river_parry():
		return Vector2i(movement.get("river_parry_first_tick",4),movement.get("river_parry_last_tick",12))
	if uses_dragon_parry():return Vector2i(4,18)
	var skill=moves.get("招2",{})
	var start=int(skill.get("startup",4))
	return Vector2i(start,start+int(skill.get("active",10))-1)

func parry_open() -> bool:
	if uses_river_parry():return river_parry_state()=="可弹反"
	if action!="招2" or stun>0:return false
	if uses_dragon_parry():
		return elapsed in range(15,30) if movement.get("stage5c",false) else elapsed>=4 and elapsed<=18
	var window=parry_window()
	return not profile_parry_spent and elapsed+1>=window.x and elapsed+1<=window.y
func parry(source,hit: Dictionary,projectile: bool):
	var previous_water=river_water
	var previous_hp=source.hp
	parry_count+=1
	qi=minf(300,qi+(18.0 if movement.get("stage5a",false) else 20.0))
	hit_color=Color.GOLD
	if uses_river_parry():
		river_parry_spent=true
		if movement.get("stage4d",false):
			river_water=minf(RIVER_MAX,river_water+float(movement.get("river_parry_water_refund",0)))
		else:river_water=maxf(0,river_water-float(hit.power)*float(movement.get("river_parry_water_per_damage",0.85)))
		if river_water==0:river_sealed=true
		signal_fx.append(["river_parry"])
	else:
		profile_parry_spent=true
		invul=4
		next["招1"]=true
		next["砍1"]=true
	signal_fx.append(["hit","逆流" if uses_river_parry() else ("九龙" if uses_dragon_parry() else "护印"),[14,10,6,0.30,6,32],0,hit])
	
	reflected_projectile=projectile
	if profile.counter_policy.dragon_armor_counter and lg_phase>=2 and profile.counter_policy.followup=="":nine_dragon_counter(source)
	if profile.counter_policy.followup!="":
		signal_fx.append(["counter",move.duplicate(true)])
	if not projectile and profile.counter_policy.reflects_melee:
		var counter=float(hit.power)*float(movement.get("river_parry_reflect_multiplier",1.5))
		if movement.get("stage4d",false) and uses_river_parry():
			counter=minf(counter,float(movement.get("river_parry_reflect_cap",130)))+float(movement.get("river_parry_counter_damage",14))
		source.gain_hurt_qi(damage_target(source,counter))
		source.vx=40*face*0.26
		source.stun=maxi(source.stun,36)
		if source.locked and not source.move.is_empty():
			source.signal_fx.append(["interrupt",source.cast_serial,source.move.slot,source.unpaid_cost])
		source.jump_windup=0
		source.landing_frames=0
		source.play("被打")
	signal_fx.append(["log","parry_success cast=%d tick=%d projectile=%s incoming_hp=%.2f->%.2f water=%.2f->%.2f"%[cast_serial,river_parry_tick if uses_river_parry() else elapsed+1,projectile,previous_hp,source.hp,previous_water,river_water]])

func advance_move(other):
	var duration=int(move.get("frames",0))
	if duration==0:return false
	if uses_river_parry() and action=="招2":
		if elapsed>=river_parry_duration():
			play("站立")
		else:
			elapsed+=1
			if elapsed%2==0:frame=mini(last,frame+1)
		return true
	if action=="招2" and elapsed>=20 and (uses_dragon_parry() or uses_river_parry()):
		next["砍1"]=true
		next["招1"]=true
	var normal=action in NORMAL_SLOTS
	for event in row().events:
		if normal and not moves.has("砍5") and event[0]=="setAttack":
			var following=str(event[1])
			if data.labels.has(following):
				next["attack"]=following
				next[following]=true
	var window=move.get("cancel_window",[])
	update_move_cancels()
	if (not movement.get("stage4d",false) or not move.has("cancel_into")) and window.size()==2 and elapsed>=int(window[0])-1 and elapsed<=int(window[1])-1:
		if move.get("slot")=="背身":next["砍1"]=true
		elif action=="砍技1" or action=="砍技2":next["招3"]=true
		if action=="招1":next["必杀"]=true
		if action=="摔1":next["必杀"]=true
		if action=="瞬步":
			for label in moves:next[label]=true
		if action=="招3":next["砍1"]=true
		if action=="跳砍":next["跳招"]=true
	if move.get("slot")=="背身" and move.style!="profile_action":
		backstep_charge+=1
		if elapsed==24 and held.get("attack",false) and backstep_charge<48:return true
		if elapsed==24:
			pass_through_frames=4
			qi=maxf(0,qi-35)
			backstep_cooldown=180
			signal_fx.append(["afterimage",x,y,face])
			signal_fx.append(["log","sj_commit cooldown=90"])
		if elapsed==26:
			backstep_origin_face=other.face
			other.turn_window=16
			if move.style!="dragon_gate":
				x=clampf(other.x-other.face*96,left_edge,right_edge)
				face=1 if x<other.x else -1
	var commit_tick=int(move.get("startup",0))
	if move.get("style")=="five_swords":commit_tick=mini(commit_tick,int(move.hit_frames[0]))
	if unpaid_cost>0 and elapsed+1>=commit_tick:
		var spend=unpaid_cost
		if move.style=="five_swords":signal_fx.append(["log","wuzhi_cost cast=%d qi=%.2f"%[cast_serial,spend]])
		qi=maxf(0,qi-spend)
		unpaid_cost=0
		if move.style in ["five_swords","sword_waves","pillar","palm_press"] or (move.style=="profile_action" and action in ["上必杀","超必杀"]) or (profile.transform_rule.manual=="dragon" and action=="万解"):signal_fx.append(["cut",action])
	if normal and not move.hit_frames.is_empty():
		advance_normal_step(other, int(move.hit_frames[0]))
	var hit_frame=elapsed if move.get("slot")=="背身" and move.style!="profile_action" else elapsed+1
	if not normal and move.hit_frames.has(hit_frame):
		signal_fx.append(["strike",move,move.hit_frames.find(hit_frame)])
	elapsed+=1
	if normal and uses_rhythm():
		var following=rhythm.try_consume_chain(rhythm_id,elapsed,move_clean_contact)
		if following!="" and act(following,0,true):return true
	if elapsed>=duration:
		if not move.get("sfx",[]).is_empty() and action in ["跳招","空中必杀"]:signal_fx.append(["motion",move.sfx[2]])
		if movement.get("stage4d",false) and normal and contact:
			var following=NORMAL_SLOTS.find(action)+1
			if not uses_rhythm() and following<NORMAL_SLOTS.size() and NORMAL_SLOTS[following] in move.get("cancel_into",[]):
				chain_follow=NORMAL_SLOTS[following]
				chain_expires=tick+int(movement.get("normal_chain_reset_ticks",0))
		if action=="万解":transform_now()
		else:play("落" if y<0 else "站立")
	else:
		if elapsed%2==0:frame=mini(last,frame+1)
	return true
func advance_normal_step(other: RefCounted, hit_frame: int) -> void:
	var ticks: int = mini(clampi(hit_frame - 3, 6, 8), hit_frame - 2)
	var step_tick: int = elapsed - 2
	if step_tick < 0 or step_tick >= ticks:
		return
	# Difference of the quadratic ease-out at the two ends of this tick.
	var dx: float = maxf(0.0, float(move.get("step", 5))) * (2.0 * (ticks - step_tick) - 1.0) / (ticks * ticks)
	var edge: float = right_edge if face > 0 else left_edge
	dx = minf(dx, maxf(0.0, (edge - x) * face))
	var separation: float = (other.x - x) * face
	var pushbox_height: float = float(movement.get("pushbox_height", 125.0))
	if separation >= 0.0 and absf(y - other.y) < pushbox_height and pass_through_frames == 0 and other.pass_through_frames == 0:
		var is_5c: bool = movement.get("stage5c", false)
		var standoff: float = NORMAL_STANDOFF_GAP if is_5c else 0.0
		var push_ratio: float = 0.35 if is_5c else 0.5
		var gap: float = maxf(0.0, separation - pushbox_half_width - other.pushbox_half_width - standoff)
		var free: float = minf(dx, gap)
		var push: float = (dx - free) * push_ratio
		if y < 0.0 or other.y < 0.0 or other.action in ["击飞_倒", "起身"]:
			push = 0.0
		var other_edge: float = other.right_edge if face > 0 else other.left_edge
		push = minf(push, maxf(0.0, (other_edge - other.x) * face))
		other.x += face * push
		dx = free + push
	x += face * dx

func replenish_training_resources() -> void:
	qi = minf(300.0, qi + 8.0)
	stamina = 100.0
	guard_meter = 100.0
	guard_recovery_delay = 0
	river_water = RIVER_MAX
	river_sealed = false
	support = 100.0
	cooldown = 0

func transform_now():
	if form!=0:return
	form=1
	transformed=true
	var manual=str(profile.transform_rule.manual)
	if manual=="dragon":
		lg_phase=2
		refresh_profile()
	elif manual=="river":river_frames=360
	play("站立")
	if manual=="dragon":
		display_name=profile.title
		banner=36

func advance_phase():
	lg_analyze_cd=maxi(0,lg_analyze_cd-1)
	if training_resources:
		return
	fy_phase2_timer=maxi(0,fy_phase2_timer-1)
	if profile.hud_theme.gauge_type=="river":
		if river_water>=RIVER_MAX:river_sealed=false
	elif profile.transform_rule.phase_drain_per_second>0 and hp>hp_max*profile.transform_rule.phase_drain_floor:
		hp=maxf(hp_max*profile.transform_rule.phase_drain_floor,hp-hp_max*profile.transform_rule.phase_drain_per_second/60.0)
	elif lg_phase==3 and not lg_exhausted:
		lg_berserk=maxi(0,lg_berserk-1)
		if lg_berserk==0:
			lg_exhausted=true
			hp=1.0
			invul=0
			play("被打")
			stun=90
			signal_fx.append(["notice","三气散尽 · 寿尽"])

func advance(other):
	if impact_hold>0:
		impact_hold-=1
		return
	tick+=1
	notice_ticks=maxi(0,notice_ticks-1)
	advance_phase()
	pass_through_frames=maxi(0,pass_through_frames-1)
	phase_frames=maxi(0,phase_frames-1)
	animation_step+=1
	backstep_cooldown=maxi(0,backstep_cooldown-1)
	turn_window=maxi(0,turn_window-1)
	tech_frames=maxi(0,tech_frames-1)
	banner=maxi(0,banner-1)
	invul=maxi(0,invul-1)
	combo_time=maxi(0,combo_time-1)
	if combo_time==0:
		combo=0
		prior_combo.clear()
		wall_bounce_spent=false
	if movement.get("stage5c",false):
		guard_recovery_delay=maxi(0,guard_recovery_delay-1)
		if guard_recovery_delay==0 and action!="防御":guard_meter=minf(100.0,guard_meter+0.85)
	river_frames=maxi(0,river_frames-1)
	cooldown=maxi(0,cooldown-1)
	space_lock=maxi(0,space_lock-1)
	weakened=maxi(0,weakened-1)
	if not training_resources:
		var passive_qi_per_tick=PASSIVE_QI_PER_TICK
		if not movement.get("stage5a",false):
			passive_qi_per_tick=0.5*(1.0 if action=="防御" else (0.5 if locked and stun==0 else 0.35))
		qi=minf(300.0,qi+passive_qi_per_tick)
	support=minf(100,support+100.0/720)
	history.append(Vector2(x,y))
	if history.size()>180:history.pop_front()
	if pass_through_frames==0:
		stamina=minf(100,stamina+0.5*(0.8 if action=="防御" else (1.1 if locked else 2.0)))
	if not locked and stun==0 and turn_window==0 and not (movement.get("stage5c",false) and action=="走"):
		face=1 if x<other.x else -1
	var modern=movement.get("stage4d",false)
	var prior_x=x
	var stage5c_dash: bool = movement.get("stage5c", false) and dash_remaining > 0
	if stage5c_dash and dash_remaining > 1 and dash_follow_launch:
		dash_destination = clampf(other.x - dash_arrival_face * 52.0, left_edge, right_edge)
		dash_target_y = clampf(other.y + 8.0, -360.0, -24.0)
	var steer_dash_height := stage5c_dash and dash_remaining > 1 and is_finite(dash_target_y)
	if dash_remaining>0:
		var arrival_tick := 1 if stage5c_dash else 0
		var progress := 1.0 / maxi(1, dash_remaining - arrival_tick)
		x=lerpf(x,dash_destination,progress)
		if steer_dash_height:
			y = lerpf(y, dash_target_y, progress)
		dash_remaining-=1
		if dash_remaining == arrival_tick:
			if dash_cross_direction != 0:
				var edge := right_edge if dash_cross_direction > 0 else left_edge
				if x == edge and other.x == edge:
					other.x = edge - dash_cross_direction
			if stage5c_dash:
				face = dash_arrival_face
				if steer_dash_height: vy = -5.5
				signal_fx.append(["shunpo_arrival", face])
		if not stage5c_dash and animation_step<=mini(3,int(movement.dash_travel_ticks)-1):
			signal_fx.append(["afterimage",x,y,face])
	else:
		var jump_steering=modern and ordinary_jump and y<0 and not locked and stun==0
		x=clampf(x+vx*0.5,left_edge,right_edge)
		if wall_launch_direction!=0 and not other.wall_bounce_spent:
			var wall=left_edge+120.0 if wall_launch_direction<0 else right_edge-120.0
			if (x-wall)*wall_launch_direction>=0:
				other.wall_bounce_spent=true
				x=wall
				vx=-wall_launch_direction*8.0
				vy=-15.0
				y=minf(y,-0.1)
				wall_launch_direction=0
				signal_fx.append(["wall_bounce",x,y,int(signf(vx))])
				return
		if not jump_steering and not (movement.get("stage5b",false) and action=="走"):
			vx=move_toward(vx,0,0.065 if y<0 else 0.6)
	if action=="走":walk_distance+=(x-prior_x)*face
	if jump_windup>0:
		jump_windup-=1
		if jump_windup==0:
			start_air_jump(jump_direction)
		else:return
	if landing_frames>0:
		landing_frames-=1
		if landing_frames==0 and stun==0:play("站立")
		return
	if not steer_dash_height and (y<0 or vy!=0):
		jump_age+=1
		if flight_age>0:flight_age+=1
		if modern and flight_age>0 and tick-last_juggle_hit>=int(movement.get("juggle_reset_ticks",40)) and stun==0:
			flight_age=0
			juggle_hits=0
		var jump_physics=ordinary_jump and action in ["跳","跳中","落","落地","瞬步","跳砍","跳招","空中必杀"]
		var accel=1.0 if flight_age>0 else (float(movement.get("jump_gravity_world",3.6)) if jump_physics else FALL_ACCEL)
		if modern:
			if flight_age>0:
				accel*=minf(float(movement.get("juggle_gravity_cap",1.6)),float(movement.get("juggle_gravity_scale",1.08))*pow(float(movement.get("juggle_gravity_step",1.08)),juggle_hits))
			elif jump_physics:
				accel=2.0*float(movement.jump_descent_accel if fast_fall or vy>4.0 else (movement.jump_ascent_accel if vy< -4.0 else movement.jump_apex_accel))
		y+=vy*0.5+(accel*0.125 if gravity else 0.0)
		if gravity:vy+=accel*0.5
		var ceiling=world_top if modern else maxf(world_top,-365.0)
		if y<ceiling:
			y=ceiling
			vy=maxf(vy,0)
		if y>=-0.002 and vy>0:
			ordinary_jump=false
			fast_fall=false
			wall_launch_direction=0
			y=0
			vy=0
			jumps_used=0
			air_dashes_used=0
			if flight_age>0:
				signal_fx.append(["log","juggle_ground frames=%d bounce=%s"%[flight_age,not bounced]])
				tech_frames=int(movement.get("air_recovery_ticks",12)) if modern else 24
				if not bounced:
					bounced=true
					vy=-6
					y=-0.001
					play("击飞_弹")
				else:
					flight_age=0
					juggle_hits=0
					play("击飞_倒")
					stun=maxi(24,stun)
				invul=maxi(invul,stun)
			elif move.get("style")=="hammer":pass
			elif touch_branch!="":play(touch_branch)
			else:
				play("落地")
				landing_frames=int(movement.get("hit_landing_recovery_ticks",10) if air_attack_hit else movement.get("landing_recovery_ticks",6))
			air_chain=false
			signal_fx.append(["motion","land"])
		elif not locked and stun==0:
			var pose="跳" if jump_age<=12 else ("跳中" if vy<3 else "落")
			if action!=pose:play(pose)
	if stun>0:
		stun-=1
		hurt_elapsed+=1
		if y<0 and vy>0 and action=="击飞":play("击飞_落")
		if stun==0 and flight_age>0 and not modern:stun=1
		if stun==0:
			hurt_alternator=0
			cumulative_hurt=0.0
			if modern and y<0:
				play("落")
				air_chain=true
			elif action.begins_with("击飞"):
				play("起身")
				invul=40
			else:play("站立")
		return
	if movement.get("stage5b",false) and action=="走":return
	if action=="瞬步" and move.is_empty():
		if not modern and animation_step>=int(movement.get("dash_cancel_tick",7)):
			for label in ["砍1","跳砍"]:next[label]=true
		if animation_step>=int(movement.get("dash_total_ticks",12)):play("落" if y<0 else "站立")
		return
	if advance_move(other):
		return
	if animation_step%2!=0:return
	if y<0 and not locked:
		frame=mini(last,frame+1)
		return
	for e in row().events:
		var method=e[0]
		var arg=str(e[1])
		var ps=arg.split(",")
		match method:
			"setAttack":
				next["attack"]=arg
				next[arg]=true
			"addQi":
				if not movement.get("stage5a",false) and float(arg)>0:qi=clampf(qi+float(arg),0,300)
			"movePercent":
				vx=float(ps[0])*6*face
				if ps.size()>1 and float(ps[1])!=0:vy=float(ps[1])*6
			"stopMove","dashStop":vx=0
			"isApplyG":gravity=arg=="true"
			"move":
				vx=float(ps[0])*face
				if ps.size()>1:vy=float(ps[1])
			"moveOnce":
				x=clampf(x+float(ps[0])*face,left_edge,right_edge)
				if ps.size()>1:y=minf(0,y+float(ps[1]))
			"moveToTarget":
				x=clampf(other.x+float(ps[0])*face,left_edge,right_edge)
			"setSkillAIR":next["跳招"]=true
			"setBishaAIR":next["空中必杀"]=true
			"justHitToPlay":
				if contact and ps.size()>1 and data.labels.has(ps[1]):
					play(ps[1])
					return
			"setSteelBody":steel=ps[0]=="true"
			"setTouchFloor":touch_branch=ps[0]
			"setHitTarget":
				if ps.size()>1:
					trigger_box=ps[0]
					strike_branch=ps[1]
			"fire","addAttacker":
				if not movement.get("stage5a",false) or (action!="瞬步" and action not in MELEE_SLOTS):
					signal_fx.append(["projectile",ps[0].trim_suffix("atm"),e[2] if e.size()>2 else {}])
			"doWanKai":
				transform_now()
				return
			"idle","endAct":
				if locked and action!="万解":
					play("落" if y<0 else "站立")
					return
			_:
				if CANCEL.has(method):next[CANCEL[method]]=true
	if frame>=last:
		if action=="万解":transform_now()
		elif action=="必杀" and data.labels.has("必杀1"):play("必杀1" if contact else "必杀0")
		elif action=="超必杀" and data.labels.has("超必杀2"):
			var landing=touch_branch
			play("超必杀2")
			touch_branch=landing
		elif action=="防御" and held.get("down",false):frame=int(data.labels[action])
		else:play("落" if y<0 else "站立")
	else:frame+=1
func rect(raw: Array) -> Rect2:
	var left=x+(raw[0] if face==1 else -raw[2])
	return Rect2(left,y+raw[1],raw[2]-raw[0],raw[3]-raw[1])
func damage_taken_multiplier() -> float:
	if not movement.get("stage4d",false):return 1.0
	if profile_id=="lg3" and lg_berserk<=0:return 1.0
	return float(profile.transform_rule.get("damage_taken_multiplier",1.0))

func damage_target(target, power: float, tally: bool=true) -> float:
	var damage=maxf(0.0,power*target.damage_taken_multiplier())
	var hp_floor: float = 1.0 if target.training_resources else 0.0
	var loss=minf(maxf(0.0,target.hp-hp_floor),damage)
	target.hp-=loss
	if tally:damage_dealt+=loss
	return damage

func nine_dragon_counter(source):
	signal_fx.append(["vfx_front","nine_dragon_burst",x,y-70,face])
	if absf(source.x-x)<=135 and absf(source.y-y)<100:
		source.gain_hurt_qi(damage_target(source,45))
		source.vx=10.0*(-1 if source.x<x else 1)

func gain_hurt_qi(damage: float):
	if movement.get("stage5a",false):
		qi=minf(300.0,qi+minf(14.0,2.0+damage*0.07))

func take_hit(source, h: Dictionary, projectile: bool=false):
	reflected_projectile=false
	clean_hit=false
	if invul>0 or phase_frames>0:return false
	var modern=movement.get("stage4d",false)
	if flight_age>0 and juggle_hits>=int(movement.get("juggle_max_hits",6) if modern else 3) and not h.get("tri_union_link",false):return false
	var type=int(h.get("hitType",0))
	var power=float(h.get("power",0))
	var qi_power=power
	if parry_open() and not h.get("already_reflected",false):
		parry(source,h,projectile)
		return true
	impact_type=type
	var failed=action=="招2" and uses_river_parry()
	var guard=action=="防御" and type!=11
	var broken=guard and (h.get("isBreakDef",false) or type in [5,6])
	var stage5c=movement.get("stage5c",false)
	if stage5c and guard:
		guard_meter=maxf(0.0,guard_meter-maxf(8.0,power*0.4))
		guard_recovery_delay=84
		broken=broken or guard_meter<=0.0
		if broken:guard_meter=0.0
	elif guard and not broken:
		stamina=maxf(0.0,stamina-power*float(movement.get("defense_stamina_rate",0.35)))
		broken=stamina<=0
	if flight_age>0 and not modern:power*=pow(0.85,juggle_hits+1)
	var slot=str(h.get("slot",source.action))
	var attacker_profile=profiles.get(h.get("profile_id",source.profile_id),source.profile)
	var improved=float(attacker_profile.transform_rule.damage_multiplier)
	var cast_move=attacker_profile.moves.get(slot,source.base_moves.get(slot,{}))
	var raw_kb = h.get("knockback", cast_move.get("knockback", null)) if stage5c else null
	var analyze=profile.counter_policy.analyze_special and lg_phase==1 and lg_analyze_cd==0 and not slot.begins_with("砍") and not guard
	var armor=((steel and elapsed<8) or move.get("super_armor",false) and elapsed<int(move.get("armor_frames",999)) or (uses_dragon_parry() and action=="招2")) and not broken
	var scaling=1.0 if guard and not broken else maxf(0.35,pow(0.92,source.combo))
	if modern and (not guard or broken):
		scaling=1.0-float(movement.get("combo_scaling_step",0.06))*source.combo
		if int(source.prior_combo.get(slot,0))>source.tick and not source.contact:scaling*=0.85
		scaling=maxf(float(movement.get("combo_scaling_floor",0.4)),scaling)
	elif not guard and source.prior_combo.has(slot) and not source.contact:scaling*=0.85
	var factor=float(movement.get("defense_hp_chip_rate",0.05)) if guard and not broken else (float(movement.get("steel_hurt_rate",0.65)) if armor else 1.0)
	var damage=source.damage_target(self,power*factor*scaling*improved*(1.35 if weakened>0 else 1.0),
		not guard or broken)
	clean_hit=not guard or broken
	if clean_hit:hurt_alternator=(hurt_alternator if stun>0 else 0)+1
	if movement.get("stage5a",false):
		if clean_hit:
			gain_hurt_qi(damage)
			if not SUPER_QI_COST.has(slot):
				source.qi=minf(300.0,source.qi+minf(10.0,2.5+qi_power*0.11))
		else:
			qi=minf(300.0,qi+minf(9.0,3.0+qi_power*0.08))
	else:
		qi=minf(300,qi+4+0.08*damage)
		source.qi=minf(300,source.qi+6+0.12*damage)
	if clean_hit:
		if str(h.get("slot",""))==source.move.get("slot","") and (not projectile or h.get("cast",-1)==source.cast_serial):
			source.move_clean_contact=true
			if not guard:source.register_route_contact(slot)
		source.combo+=1
		source.max_combo=maxi(source.max_combo,source.combo)
		source.prior_combo[slot]=source.tick+int(movement.get("same_move_lock_ticks",45)) if modern else true
		if source.profile.hud_theme.gauge_type=="river":
			source.river_water=minf(RIVER_MAX,source.river_water+(18.0 if slot.begins_with("砍") else 24.0))
			if source.river_water>=RIVER_MAX:source.river_sealed=false
		if not armor and not analyze:cumulative_hurt+=damage
	source.contact=true
	if source.y<0:
		source.air_attack_hit=true
		source.vx*=0.8
	source.made_contact_at=source.elapsed
	invul=4
	var tier={0:[3,2,2,0.10,2,12],1:[5,4,3,0.14,2,16],2:[8,6,4,0.20,2,24],3:[12,8,5,0.26,2,32],5:[18,12,6,0.34,2,48],6:[24,12,8,0.38,2,48],11:[12,6,3,0.18,2,24]}.get(type,[5,4,3,0.14,2,16])
	if slot.contains("必杀"):tier=[12,8,5,0.26,5,16]
	if slot=="超必杀":tier=[18,12,8,0.34,6,16]
	if h.get("tri_union",false) and not h.get("finisher",false):tier=[5,4,3,0.14,2,10]
	if guard and not broken:tier=[4,2,2,0.08,2,4]
	hit_color=Color("#92c7ff") if guard and not broken else Color.WHITE
	signal_fx.append(["hit","破防" if broken else ("防御" if guard else ""),tier,damage,h])
	if failed:signal_fx.append(["log","parry_fail frame=%d"%river_parry_tick])
	if broken:weakened=90
	if analyze:
		lg_analyze_cd=480
		signal_fx.append(["notice","四眼·解析"])
	if profile.counter_policy.dragon_armor_counter and lg_phase>=2 and armor:nine_dragon_counter(source)
	if (armor and not failed and not broken) or analyze:
		source.combo_time=maxi(source.combo_time,int(movement.get("combo_scaling_reset_ticks",90)) if modern else 24)
		return true
	hurt_elapsed=0
	heavy_hurt=type>=2
	var old=stun
	var launches: bool = type in [3, 5]
	# Stage 5C normals author their launch in the vertical knockback. Hit type still controls impact feedback.
	if stage5c and slot in NORMAL_SLOTS and raw_kb is Array and raw_kb.size() >= 2:
		launches = float(raw_kb[1]) < 0.0 and clean_hit
	var fly: bool = launches or y < 0 or h.get("dive", false) or (h.get("finisher", false) and not guard)
	var push={0:6,1:10,2:18,3:0,5:40,6:24,11:0}.get(type,10)
	var duration={0:8,1:12,2:18,3:22,5:26,6:42,11:30}.get(type,12)
	if guard and not broken:duration=5
	else:
		if locked and not move.is_empty():
			signal_fx.append(["interrupt",cast_serial,move.slot,unpaid_cost])
		jump_windup=0
		landing_frames=0
		route_index=-1
		chain_follow=""
		play("击飞" if fly else "被打")
	if modern:
		var field="blockstun" if guard and not broken else "hitstun"
		duration=int(h.get(field,cast_move.get(field,42 if broken else duration)))
		if fly and not h.get("tri_union",false):
			duration=roundi(duration*float(movement.get("air_hitstun_scale",1.0)))
			if flight_age>0:
				duration=maxi(int(movement.get("juggle_hitstun_floor",8)),roundi(duration*pow(float(movement.get("juggle_hitstun_decay",0.82)),juggle_hits+1)))
		stun=42 if stage5c and broken else maxi(old,duration)
		if stun==0 and not (guard and not broken):play("落" if y<0 else "站立")
		source.combo_time=int(movement.get("combo_scaling_reset_ticks",90))
	else:
		if failed:duration+=8
		duration*=2
		stun=42 if broken else (old+maxi(12,roundi(duration*0.8)) if old>0 else duration)
		source.combo_time=stun+24
	vx=0 if fly else float(push)*0.26*source.face
	if fly:
		last_juggle_hit=tick
		if flight_age==0:
			flight_age=1
			bounced=false
			juggle_hits=0
			vy=float(h.get("launch",-18 if type==5 else -16))
		else:
			juggle_hits+=1
			var launch_scale=pow(float(movement.get("juggle_launch_decay",0.9)),juggle_hits) if modern else 1.0
			vy=minf(vy,0)-8*launch_scale
		if h.get("dive",false):vy=maxf(8,vy+16)
		y=minf(y,-0.1)
	if stage5c:
		var kb_x: float = 0.0
		var kb_y: float = 0.0
		if raw_kb is Array and raw_kb.size()>=2:
			kb_x=absf(float(raw_kb[0]))
			kb_y=float(raw_kb[1])
		elif raw_kb is Vector2:
			kb_x=absf(raw_kb.x)
			kb_y=raw_kb.y
		elif raw_kb is float or raw_kb is int:
			kb_x=absf(float(raw_kb))
		if kb_x>0.0:
			if fly:
				vx=kb_x*(float(source.face) if is_equal_approx(x,source.x) else (1.0 if x>source.x else -1.0))
				if kb_x>22.0:wall_launch_direction=int(signf(vx))
				if clean_hit and kb_y< -8.0 and flight_age==1:vy=minf(vy,kb_y)
			else:
				var slide_px: float = kb_x if clean_hit else kb_x*0.65
				var follow_index := NORMAL_SLOTS.find(slot) + 1
				if clean_hit and y >= 0.0 and source.y >= 0.0 and follow_index > 0 and follow_index < NORMAL_SLOTS.size():
					# Reserve travel for the last windup step and the per-tick recoil integration.
					var follow_move: Dictionary = source.moves.get(NORMAL_SLOTS[follow_index], {})
					var follow_step := float(follow_move.get("step", 0.0))
					var room := NORMAL_FOLLOW_CONTACT_RANGE + follow_step * 0.9 - absf(x - source.x)
					slide_px = minf(slide_px, maxf(0.0, room - 3.0))
				vx=float(source.face)*sqrt(2.4*slide_px)
	return true
func revive():
	var rule: Dictionary=profile.transform_rule
	if rule.tracker=="dragon_phase":
		if lg_phase<rule.phase_profiles.size() and not lg_exhausted and hp<=hp_max*rule.revive_hp_threshold:
			lg_phase=3
			lg_berserk=int(movement.get("lg_berserk_ticks",360))
			form=1
			transformed=true
			refresh_profile()
			recover_phase(float(rule.revive_hp),75,profile.title)
			signal_fx.append(["lg_sanqi_phase3"])
		return
	if rule.tracker!="rewind" or hp>hp_max*rule.revive_hp_threshold or rewound:return
	rewound=true
	form=1
	transformed=true
	refresh_profile()
	river_water=maxf(river_water,300.0)
	fy_phase2_timer=1620
	recover_phase(float(rule.revive_hp),60,"春秋蝉")
	signal_fx.append(["fy_cicada_phase2"])

func recover_phase(ratio: float, immunity: int, title: String):
	if locked and not move.is_empty():
		signal_fx.append(["interrupt",cast_serial,move.slot,unpaid_cost])
	hp=hp_max*ratio
	stun=0
	hurt_alternator=0
	vx=0
	vy=0
	flight_age=0
	juggle_hits=0
	tech_frames=0
	jump_windup=0
	landing_frames=0
	cumulative_hurt=0
	invul=immunity
	play("站立" if y>=0 else "落")
	display_name=title
	banner=36
