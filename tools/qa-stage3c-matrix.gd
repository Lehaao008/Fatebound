
extends SceneTree

const PROFILES = ["fy","fy2","lg","lg2","lg3"]
const CASES = ["hit-range","guard","miss-range","interrupt","mirrored","edge"]

func _initialize():
	call_deferred("run")

func run():
	var args=OS.get_cmdline_user_args()
	args.erase("--stage5b-regression")
	if args.size()!=1:
		printerr("Pass the TSV output path after --")
		quit(2)
		return
	var report=FileAccess.open(args[0],FileAccess.WRITE)
	if report==null:
		printerr(FileAccess.get_open_error())
		quit(2)
		return
	var arena=load("res://main.tscn").instantiate()
	root.add_child(arena)
	arena.set_physics_process(false)
	arena.diagnostic_mode=true
	arena.stage_motion=false
	arena.mode=1
	arena.arcade_match=false
	arena.round_config={"hp":100,"time":99,"boxes":false,"step":false}
	arena.go("fight")
	report.store_line("profile\tcommand\tcase\tmove_id\tasset\tcell\tstrike_steps\tdamage_events\tprojectiles\tattacker_qi\ttarget_hp\tinterrupted\tinput_match")
	var failures=0
	var count=0
	for profile in PROFILES:
		for slot in arena.STAGE3C_COMMANDS:
			if str(slot).begins_with("派生"):continue
			for scenario in CASES:
				failures+=int(not exercise(arena,report,profile,slot,scenario))
				count+=1
	report.close()
	print("STAGE3C_MATRIX rows=%d input_mismatches=%d"%[count,failures])
	quit(int(failures>0))

func exercise(arena,report,profile,slot,scenario) -> bool:
	var side=1 if scenario=="mirrored" else 0
	var hero=0 if profile.begins_with("fy") else 1
	arena.chosen=[hero,1-hero] if side==0 else [1-hero,hero]
	var distance=900 if scenario=="miss-range" else 92
	var pair=arena.core_setup(distance)
	var fighter=pair[side]
	var target=pair[1-side]
	arena.test_profile(fighter,profile)
	target.lg_analyze_cd=480
	if scenario=="edge":
		target.x=target.right_edge
		fighter.x=target.x-distance
	if scenario=="guard":arena.held[1-side]={"down":true}
	if slot in ["跳砍","跳招","空中必杀"]:
		arena.test_keys(side,["jump"])
		arena.core_step(3)
	if slot in ["砍2","砍3","砍4","砍5"]:
		fighter.play("砍"+str(int(slot.right(1))-1))
		fighter.elapsed=maxi(int(fighter.move.cancel_window[0])-1,int(fighter.move.hit_frames[0]))
	var input=arena.stage3c_command_keys(slot,side)
	arena.test_keys(side,input)
	var intended=fighter.moves[slot].move_id
	var actual=fighter.move.get("move_id","")
	var sample=arena.actor_pose(fighter)
	var strike_steps=fighter.move.get("hit_frames",[])
	var interrupted=false
	if scenario=="interrupt" and actual==intended:
		fighter.invul=0
		fighter.phase_frames=0
		fighter.steel=false
		fighter.lg_analyze_cd=480
		var start_action=fighter.action
		fighter.take_hit(target,{"power":25,"hitType":11,"isBreakDef":true,"slot":"砍1"})
		interrupted=fighter.action!=start_action
	arena.core_step(160)
	var matches=craft_expected(slot,scenario)==(intended==actual)
	report.store_line("%s\t%s\t%s\t%s\t%s\t%d\t%s\t%d\t%d\t%.2f\t%.2f\t%s\t%s"%[
		profile,arena.STAGE3C_COMMANDS[slot],scenario,actual,sample.get("key","legacy"),sample.get("cell",-1),strike_steps,
		fighter.max_combo,arena.projectile_serial,fighter.qi,target.hp,interrupted,matches])
	return matches

func craft_expected(slot,scenario) -> bool:
	# Long-range LJ deliberately falls through to the ordinary J input.
	return slot!="摔1" or scenario!="miss-range"


