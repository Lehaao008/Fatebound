
extends SceneTree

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
	var command_slots: Dictionary = arena.STAGE3C_COMMANDS.duplicate()
	command_slots["砍6"] = "J6"
	for profile in arena.playable_profile_ids():
		var definitions: Dictionary = arena.combat_profiles[profile].moves
		for slot in command_slots:
			if str(slot).begins_with("派生") or not definitions.has(slot):continue
			for scenario in CASES:
				failures+=int(not exercise(arena,report,profile,slot,command_slots[slot],scenario))
				count+=1
	report.close()
	print("STAGE3C_MATRIX rows=%d input_mismatches=%d"%[count,failures])
	quit(int(failures>0))

func exercise(arena,report,profile,slot,command,scenario) -> bool:
	var side=1 if scenario=="mirrored" else 0
	var hero: int = arena.ids.find(arena.fighter_registry.resolve_base_id(profile))
	var opponent: int = 1 if hero == 0 else 0
	arena.chosen=[hero,opponent] if side==0 else [opponent,hero]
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
	var normal_follow: bool = fighter.is_normal_slot(slot) and slot != fighter.get_normal_slots()[0]
	if normal_follow:
		var index: int = fighter.get_normal_slots().find(slot)
		fighter.play(fighter.get_normal_slots()[index-1])
		fighter.elapsed=maxi(int(fighter.move.cancel_window[0])-1,int(fighter.move.hit_frames[0]))
	var input: Array = ["attack"] if normal_follow else arena.stage3c_command_keys(slot,side)
	var intended = fighter.moves[slot].move_id
	arena.test_keys(side,input)
	if normal_follow and fighter.uses_rhythm():
		var limit: int = fighter.rhythm.commit_tick(fighter.rhythm_id, fighter.move_clean_contact) + 4
		for tick in limit:
			if fighter.move.get("move_id", "") == intended:break
			arena.core_step(1)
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
		profile,command,scenario,actual,sample.get("key","legacy"),sample.get("cell",-1),strike_steps,
		fighter.max_combo,arena.projectile_serial,fighter.qi,target.hp,interrupted,matches])
	return matches

func craft_expected(slot,scenario) -> bool:
	# Long-range LJ deliberately falls through to the ordinary J input.
	return slot!="摔1" or scenario!="miss-range"


