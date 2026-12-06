extends SceneTree

const HARD = 4
const DURATION_MS = 180000
const SEED = 4042404

var arena
var controllers := []
var rngs := []
var fighters := []
var output: FileAccess
var started := 0
var match_count := 0
var steps := 0
var sim_steps := 0
var decisions := [0,0]
var casts := [0,0]
var damage_events := [0,0]
var actions := [{},{}]
var peak_shots := 0
var reported_second := -1
var records: Array = []
var state_digest := ""
var record_path := ""
func _initialize():
	call_deferred("start")

func start():
	var args := OS.get_cmdline_user_args()
	if args.size()!=2:
		quit(2)
		return
	record_path=args[1]
	output=FileAccess.open(args[0],FileAccess.WRITE)
	if output==null:
		quit(2)
		return
	arena=load("res://main.tscn").instantiate()
	root.add_child(arena)
	arena.set_physics_process(false)
	arena.diagnostic_mode=true
	arena.difficulty=HARD
	arena.mode=1
	arena.round_config={"hp":100,"time":99,"qi":100,"boxes":false,"step":false,"wins":1}
	if arena.plugins.ai==null:
		push_error("Hard vs Hard could not load the imported AI slot")
		quit(3)
		return
	for side in 2:
		controllers.append(arena.plugins.ai.get_script().new())
		var rng:=RandomNumberGenerator.new()
		rng.seed=SEED+side
		rngs.append(rng)
	start_match()
	output.store_line("wall_ms,physics_steps,simulation_steps,matches,casts_p1,casts_p2,damage_events_p1,damage_events_p2,active_shots")
	print("HARD_VS_HARD_START difficulty_index=",HARD," seed=",SEED," duration_ms=",DURATION_MS)
	started=Time.get_ticks_msec()
	physics_frame.connect(step)

func start_match():
	arena.replay.reset()
	state_digest=""
	arena.match_seed=SEED+match_count
	arena.stage_index=match_count%2
	arena.chosen=[match_count%2,1-match_count%2]
	arena.match_config=[1,100,99,100,1,1,HARD]
	arena.held=[{},{}]
	arena.taps=[{},{}]
	arena.begin_match(true)
	match_count+=1

func step():
	var elapsed:=Time.get_ticks_msec()-started
	if arena.view=="result":
		store_record()
		start_match()
	if arena.fighters!=fighters:
		fighters=arena.fighters.duplicate()
		for controller in controllers:
			controller.reset()
	var before_tick: int=arena.trace_tick
	var before_hp: Array=fighters.map(func(f): return f.hp)
	var before_cast: Array=fighters.map(func(f): return f.cast_serial)
	var can_act: bool=arena.view=="fight" and arena.round_intro_ticks==0 and arena.round_over_ticks==0 \
		and not arena.theater.is_freezing() and arena.freeze_ticks==0 and (arena.slow_frames==0 or (arena.slow_frames-1)%3==0)
	if can_act:
		for side in 2:
			var choice: Dictionary=arena.plugins.decide(before_tick+1,rngs[side],HARD,
				fighters[side],fighters[1-side],arena.shots,arena.stage_data,side,controllers[side])
			if choice.is_empty():
				push_error("Imported AI did not return input for side %d"%side)
				quit(4)
				return
			decisions[side]+=1
			arena.held[side]=choice.hold
			arena.taps[side]=choice.pressed
	arena.core_step(1)
	steps+=1
	sim_steps+=maxi(0,arena.trace_tick-before_tick)
	if arena.trace_tick>before_tick:
		state_digest=(state_digest+var_to_str(arena.replay_snapshot())).sha256_text()
	peak_shots=maxi(peak_shots,arena.shots.size())
	for side in 2:
		var fighter=fighters[side]
		if not (is_finite(fighter.x) and is_finite(fighter.y) and is_finite(fighter.hp)):
			push_error("Non-finite fighter state for side %d"%side)
			quit(5)
			return
		if fighter.cast_serial>before_cast[side]:
			casts[side]+=1
			actions[side][fighter.action]=int(actions[side].get(fighter.action,0))+1
		if fighter.hp<before_hp[side]:
			damage_events[side]+=1
	var second:=elapsed/1000
	if second!=reported_second:
		reported_second=second
		output.store_csv_line(PackedStringArray([elapsed,steps,sim_steps,match_count,
			casts[0],casts[1],damage_events[0],damage_events[1],arena.shots.size()]))
		output.flush()
	if elapsed<DURATION_MS or steps<10800:
		return
	output.close()
	store_record()
	var data=FileAccess.open(record_path,FileAccess.WRITE)
	data.store_string(JSON.stringify({"ticks":steps,"wall_ms":elapsed,"simulation_steps":sim_steps,
		"crashes":0,"difficulty":"Hard","records":records}))
	data.close()
	print("HARD_VS_HARD_RESULT wall_ms=",elapsed," physics_steps=",steps," simulation_steps=",sim_steps,
		" matches=",match_count," decisions=",decisions," casts=",casts," received_damage_events=",damage_events,
		" peak_shots=",peak_shots," actions=",actions)
	var ok: bool=steps>=10800 and sim_steps>=1000 and casts.min()>0 and damage_events.min()>0
	print("HARD_VS_HARD_PASS" if ok else "HARD_VS_HARD_FAIL")
	quit(0 if ok else 6)

func store_record():
	if arena.replay.step<1:return
	records.append({"replay":{"rules_version":preload("res://match_replay.gd").RULES_VERSION,
		"simulation":arena.replay_rules_hash(),"seed":arena.match_seed,"stage":arena.stage_index,
		"chosen":arena.chosen,"supports":arena.supports,"stage3b_geometry":arena.stage3b_geometry(),
		"frames":arena.replay.packet(arena.match_config)},"digest":state_digest})
