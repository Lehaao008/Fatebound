extends SceneTree

func _initialize():
	call_deferred("run")

func run():
	var args=OS.get_cmdline_user_args()
	if args.size()!=2:
		quit(2)
		return
	var data=JSON.parse_string(FileAccess.get_file_as_string(args[0]))
	var arena=load("res://main.tscn").instantiate()
	root.add_child(arena)
	arena.set_physics_process(false)
	arena.diagnostic_mode=true
	var failed=false
	var verified=0
	for record in data.records:
		arena.last_replay=record.replay
		arena.start_replay()
		var target=int(record.replay.frames[1])
		var digest=""
		for frame in target*6+300:
			if not arena.replay_mode or arena.trace_tick>=target:break
			var previous=int(arena.trace_tick)
			arena.core_step(1)
			if arena.trace_tick>previous:
				digest=(digest+var_to_str(arena.replay_snapshot())).sha256_text()
		if not arena.replay_mode or arena.trace_tick!=target or digest!=record.digest:
			push_error("Stage5C replay mismatch: match=%d frames=%d/%d digest=%s expected=%s"%[
				verified+1,arena.trace_tick,target,digest,record.digest])
			failed=true
			break
		verified+=1
		print("STAGE5C_REPLAY_MATCH match=",verified," simulation_ticks=",target," sha256=",digest)
		arena.exit_replay()
	if not failed and verified>0:
		var report=FileAccess.open(args[1],FileAccess.WRITE)
		data.erase("records")
		data["verified_replays"]=verified
		data["deterministic_replay_match"]=true
		report.store_string(JSON.stringify(data,"  "))
		report.close()
		print("STAGE5C_REPLAY_PASS ",verified)
	arena.queue_free()
	await process_frame
	quit(int(failed or verified==0))
