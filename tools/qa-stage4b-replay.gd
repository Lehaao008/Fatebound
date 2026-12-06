extends SceneTree

func _initialize():
	call_deferred("run")

func run():
	var args=OS.get_cmdline_user_args()
	if args.size()!=3:
		quit(2)
		return
	var arena=load("res://main.tscn").instantiate()
	root.add_child(arena)
	arena.set_physics_process(false)
	arena.diagnostic_mode=true
	var mode=args[0]
	var destination=args[1]
	var version=int(args[2])
	if mode in ["record","record-540"]:
		var extended=mode=="record-540"
		arena.round_config={"hp":200 if extended else 100,"time":99,"qi":300,"boxes":false,"step":false,"wins":1}
		arena.dispatch("pvp")
		arena.selected_stage=0
		arena.select_heroes=[0,1]
		arena.dispatch("start")
		arena.core_step(85)
		for step in 240:
			if step in [0,32,40,70,95,127]:arena.stage3b_capture_input(0,
				{0:["right"],32:["attack"],40:["attack"],70:["down","super"],95:["skill"],127:["jump"]}[step],true)
			if step in [27,33,41,71,96,128]:arena.stage3b_capture_input(0,
				{27:["right"],33:["attack"],41:["attack"],71:["down","super"],96:["skill"],128:["jump"]}[step],false)
			if step in [0,38,149]:arena.stage3b_capture_input(1,{0:["left"],38:["attack"],149:["up","super"]}[step],true)
			if step in [20,39,150]:arena.stage3b_capture_input(1,{20:["left"],39:["attack"],150:["up","super"]}[step],false)
			arena.core_step(1)
		if extended:
			var schedule={
				222:[0,["right","dash"]], 235:[1,["jump"]], 253:[1,["down","jump"]],
				285:[0,["super"]], 330:[1,["skill"]], 377:[0,["down","skill"]],
				425:[0,["attack"]], 433:[0,["attack"]], 457:[1,["left","dash"]],
				486:[1,["up","attack"]], 512:[0,["skill"]],
			}
			var previous=-1
			for step in 1600:
				var frame=arena.trace_tick
				if frame>=540:break
				if frame!=previous:
					if schedule.has(frame-1):
						var command=schedule[frame-1]
						arena.stage3b_capture_input(command[0],command[1],false)
					if schedule.has(frame):
						var command=schedule[frame]
						arena.stage3b_capture_input(command[0],command[1],true)
					previous=frame
				arena.core_step(1)
			if arena.trace_tick!=540 or arena.replay.step!=540:
				push_error("Expected 540 recorded simulation frames, got %d/%d"%[arena.trace_tick,arena.replay.step])
				quit(4)
				return
		var packet={"rules_version":version,"simulation":arena.stage3c_rules_hash() if version==6 else arena.replay_rules_hash(),
			"seed":arena.match_seed,"stage":arena.stage_index,"chosen":arena.chosen,"supports":arena.supports,
			"stage3b_geometry":arena.stage3b_geometry(),"frames":arena.replay.packet(arena.match_config)}
		var out=FileAccess.open(destination,FileAccess.WRITE)
		if out==null:
			quit(2)
			return
		out.store_string(JSON.stringify({"replay":packet,"end":arena.trace_tick,"snapshot":var_to_str(arena.replay_snapshot()).sha256_text()}))
		out.close()
		print("REPLAY_RECORDED v",version," simulation=",arena.trace_tick)
	else:
		var data=JSON.parse_string(FileAccess.get_file_as_string(destination))
		arena.last_replay=data.replay
		arena.start_replay()
		if not arena.replay_mode:
			push_error("Replay was rejected: "+arena.replay_feedback)
			quit(3)
			return
		for step in int(data.end)*4+180:
			if arena.trace_tick>=int(data.end):break
			arena.core_step(1)
		var actual=var_to_str(arena.replay_snapshot()).sha256_text()
		if arena.trace_tick!=int(data.end) or actual!=data.snapshot:
			push_error("Replay outcome mismatch. actual="+actual+" expected="+data.snapshot)
			quit(4)
			return
		print("REPLAY_MATCH v",version," simulation=",arena.trace_tick," state=",actual)
	quit()
