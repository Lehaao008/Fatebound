
extends SceneTree

func _initialize():
	call_deferred("run")

func run():
	var arena=load("res://main.tscn").instantiate()
	root.add_child(arena)
	arena.set_physics_process(false)
	arena.diagnostic_mode=true
	arena.mode=1
	arena.arcade_match=false
	arena.round_config={"hp":100,"time":99,"boxes":false,"step":false}
	arena.go("fight")
	var failures=0
	for speed in [7.2,9.0,10.0]:
		var actor=arena.core_setup(850)[0]
		actor.movement=arena.v5_rules.duplicate()
		actor.movement.stage5b=false
		actor.movement.ground_velocity_world=speed
		var start=actor.x
		var first=[0.0]
		arena.held[0]={"right":true}
		for step in 60:
			arena.core_step(1)
			if step<3:first.append(actor.x-start)
		var span=actor.x-start
		print("run speed=%.1f world_displacement_60=%.1f world_displacement_first_steps=%s"%[speed,span,first])
		failures+=int(not is_equal_approx(span,speed*30.0))
	for distance in [120,270,310]:
		for button in ["attack","jump"]:
			var actor=arena.core_setup(850)[0]
			actor.movement=arena.v5_rules.duplicate()
			actor.movement.dash=distance
			var start=actor.x
			var projected=arena.scr(start+distance,22).x-arena.scr(start,22).x
			arena.test_keys(0,["right","dash"])
			arena.core_step(4)
			var span=actor.x-start
			arena.test_keys(0,[button])
			print("dash setup=%d world=%.0f static_screen=%.0f stamina=%.1f follow=%s state=%s"
				%[distance,span,projected,actor.stamina,button,actor.action])
			failures+=int(not is_equal_approx(span,float(distance)) or (actor.action!="砍1" if button=="attack" else actor.y>=0))
	for late in [false,true]:
		var pair=arena.core_setup(160)
		var actor=pair[0]
		var dummy=pair[1]
		arena.cast_projectile(1,Vector2(dummy.x,-13),Vector2(-22,0),Vector2(36,34),
			{"power":45,"hitType":2,"slot":"训练低波"},"ground_wave",34)
		if late:arena.core_step(12)
		arena.test_keys(0,["jump"])
		arena.core_step(42)
		print("low wave jump_input_simulation_step=%d remaining_hp=%.1f"%[13 if late else 1,actor.hp])
		failures+=int((actor.hp<1000)!=late)
	var pair=arena.core_setup(160)
	var jumper=pair[0]
	arena.test_keys(0,["jump"])
	var smallest_head=600.0
	var passed_initial_camera_limit=false
	var initial_camera_limit=arena.screen_ceiling(jumper)
	for step in 53:
		if step in [12,25,38,45]:arena.test_keys(0,["jump"])
		else:arena.core_step(1)
		var camera_limit=arena.screen_ceiling(jumper)
		if jumper.y<initial_camera_limit:passed_initial_camera_limit=true
		smallest_head=minf(smallest_head,arena.scr(jumper.x,jumper.y-float(arena.v5_rules.actor_headroom_world)+22).y)
		print("ceiling step=%d y=%.2f vy=%.2f count=%d limit=%.2f"%[step,jumper.y,jumper.vy,jumper.jumps_used,camera_limit])
	jumper.y=jumper.world_top+2.0
	jumper.vy=-30.0
	arena.core_step(1)
	var ceiling_hit=jumper.y==jumper.world_top and jumper.vy==0
	arena.core_step(160)
	print("ceiling collision=%s smallest_projected_head=%.2f after_landing_jumps=%d"%[ceiling_hit,smallest_head,jumper.jumps_used])
	failures+=int(not ceiling_hit or not passed_initial_camera_limit or smallest_head<float(arena.v5_rules.screen_top)-0.01 or jumper.jumps_used!=0)
	for duration in [360,480,540]:
		arena.chosen=[1,0]
		var ruler=arena.core_setup(230)
		var dragon=ruler[0]
		var target=ruler[1]
		dragon.movement=arena.v5_rules.duplicate()
		dragon.movement.lg_berserk_ticks=duration
		dragon.hp=dragon.hp_max*0.14
		dragon.revive()
		dragon.signal_fx.clear()
		var before=arena.trace_tick
		arena.test_keys(0,["down","super"])
		while not dragon.lg_exhausted and arena.trace_tick-before<=duration:
			arena.core_step(1)
		var effective=arena.trace_tick-before
		failures+=int(effective!=duration)
		print("lg3 configured_steps=%d observed_steps=%d seconds=%.1f scripted_si_damage=%.2f"
			%[duration,effective,effective/60.0,1000-target.hp])
	print("STAGE3C_MOBILITY failures=%d"%failures)
	quit(int(failures>0))


