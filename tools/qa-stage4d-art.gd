extends SceneTree

class ShotProbe extends RefCounted:
	var calls := {}
	var valid := true

	func draw_back(_canvas, _helpers):
		pass

	func draw_front(_canvas, _helpers):
		pass

	func draw_custom_shot(canvas, shot, helpers) -> bool:
		valid=valid and helpers.scr is Callable and helpers.projection_scale is Callable \
			and helpers.draw_pixel_frame is Callable and helpers.stage_bounds is Vector2 \
			and helpers.tick==canvas.tick and is_equal_approx(helpers.projection_scale.call(),canvas.zoom_factor)
		calls[shot.move_id]=true
		return shot.move_id=="fy.u"

func _initialize():
	call_deferred("run")

func run():
	var arena=load("res://main.tscn").instantiate()
	root.add_child(arena)
	arena.set_physics_process(false)
	arena.diagnostic_mode=true
	var checked=0
	for item in arena.stage4b_assets:
		if int(item.get("number",0))<57:continue
		var key="stage4b/"+item.id
		if item.kind=="fx":
			if not arena.pixel_atlases.has(key) or arena.pixel_atlases[key].size()!=8:
				fail("Missing ranged atlas "+key)
				return
		else:
			var fighter=arena.stage4_case(item.profile,600)[0]
			match item.kind:
				"air":
					fighter.play("跳")
					fighter.y=-50.0
				"hit":
					fighter.play("被打")
					fighter.stun=10
				"cast":
					fighter.play("招1" if item.id.ends_with("-u") else "必杀")
			var sample=arena.actor_pose(fighter)
			if sample.get("key","")!=key or arena.fighter_pixel_scale(fighter,sample)<=0:
				fail("Actor atlas not selected: "+key)
				return
			var scale=arena.fighter_pixel_scale(fighter,sample)
			fighter.elapsed=12
			fighter.hurt_elapsed=5
			fighter.jump_age=6
			fighter.vy=-8.0
			sample=arena.actor_pose(fighter)
			if sample.get("key","")!=key or not is_equal_approx(arena.fighter_pixel_scale(fighter,sample),scale):
				fail("Actor scale changed between frames: "+key)
				return
		checked+=1
	var pair=arena.stage4_case("fy",600)
	var fighter=pair[0]
	fighter.play("招1")
	arena.custom_strike(0,fighter.move,0)
	fighter.play("必杀")
	arena.custom_strike(0,fighter.move,0)
	var probe=ShotProbe.new()
	arena.plugins.vfx=probe
	arena.go("fight")
	arena.queue_redraw()
	await process_frame
	await process_frame
	if not probe.valid or not probe.calls.has("fy.u") or not probe.calls.has("fy.i"):
		fail("Shot delegation did not receive both U and sword_wave with valid helpers")
		return
	print("STAGE4D_ART_AND_SHOT_CONTRACT_PASS slots=",checked," delegated_moves=",probe.calls.keys())
	quit()

func fail(message):
	push_error(message)
	quit(5)
