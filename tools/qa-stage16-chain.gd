extends SceneTree
## Physical key mapping -> arena input -> actual battle events, never call act() to test a shortcut.
var arena
var failures := 0

func _initialize():
	call_deferred("run")

func key(side: int, action: String, down: bool):
	var event := InputEventKey.new()
	event.keycode = arena.bindings[side][arena.KEYS.find(action)]
	event.pressed = down
	arena._input(event)

func setup(side: int, form: int, meter: int):
	arena.mode = 1
	arena.training = false
	arena.diagnostic_mode = false
	arena.arcade_match = false
	arena.chosen = [arena.ids.find("bnb"), arena.ids.find("fy")]
	if side == 1:
		arena.chosen.reverse()
	arena.stage_index = 0
	arena.stage_data = arena.stages[0]
	arena.round_config = {"hp": 300, "time": 99, "boxes": false, "step": false, "wins": 2}
	arena.source_rng.seed = 150151
	arena.new_round()
	for i in 2:
		arena.fighters[i].x = 1550.0 + 65.0 * i
		arena.fighters[i].face = 1 if i == 0 else -1
	var actor = arena.fighters[side]
	if form > 0:
		actor.set_form_index(form)
	actor.qi = float(meter)
	return actor

func run():
	arena = load("res://main.tscn").instantiate()
	root.add_child(arena)
	arena.set_physics_process(false)
	arena.input_bindings.restore_defaults("all")
	for form in 2:
		for gap in [65, 650]:
			var f = setup(0, form, 0)
			arena.fighters[1].x = f.x + gap
			var renderer = arena.plugins.vfx
			var seen := {}
			var lengths := []
			var hits := []
			var cracks := {}
			var was := ""
			var prev_key := ""
			var prev_cell := 0
			var rewinds := []
			var previous_hilt := Vector2.INF
			var saw_bridge := false
			for t in 245:
				key(0,"attack",t >= 8 and t < 155 and t % 3 == 2)
				var hp: float = arena.fighters[1].hp
				arena.core_step(1)
				var pose: Dictionary = arena.actor_pose(f)
				if hp > arena.fighters[1].hp:
					hits.append(t)
					if form == 1 and not arena.fighters[1].hit_flash_keep_body:
						print("Blade covered at tick ", t)
						failures += 1
				if f.is_normal_slot(f.action):
					if not seen.has(f.action):
						lengths.append(f.rhythm.get_beat_metrics(f.rhythm_id).chain_length)
						seen[f.action] = [t, f.move.startup, f.move.frames, f.move.min_chain_commit_tick, 0, 0]
					# Compare the last recovery samples against the bridge actually played,
					# not unused atlas cells. The old 09→10 and 15→link02 jumps exceeded 37 px.
					var sheet := str(pose.get("key", "")).get_file()
					var cell := int(pose.get("cell", -1))
					if form == 1 and ((sheet == "E-bnb2-j4" and cell >= 9) or sheet == "E-bnb2-link45"):
						var xy: Array = arena.stage5c_loaded[sheet][cell].hilt
						var current_hilt := Vector2(xy[0], xy[1])
						if previous_hilt.is_finite() and current_hilt.distance_to(previous_hilt) > 21.0:
							failures += 1
							print("J4 recovery jump at ", t)
						previous_hilt = current_hilt
						saw_bridge = saw_bridge or sheet == "E-bnb2-link45"
					var rec: Array = seen[f.action]
					var label := str(pose.get("key")) + ":" + str(pose.get("cell"))
					if prev_key == str(pose.get("key")) and int(pose.get("cell",-1)) < prev_cell:
						rewinds.append([t,prev_key,prev_cell,pose.cell])
					prev_key = str(pose.get("key"))
					prev_cell = int(pose.get("cell",-1))
					if was != label:
						rec[4] += 1
					was = label
					var trail: Dictionary = renderer.white_sword_trail_sample(f, {"actor_pose":arena.actor_pose,"pose_world_anchor":arena.pose_world_anchor})
					if not trail.is_empty() and trail.alpha > 0.5:
						rec[5] += 1
						# VFX sheets have 512px cells, twice the actor grid.
						if not is_equal_approx(trail.span.x, 512.0 * float(pose.render_scale)):
							failures += 1
				for b in renderer.stage12_bursts:
					if b.get("ground_lines",true) and (renderer.ICE_SKILL_LOOKS.has(b.kind) or b.kind == "ice_impact"):
						cracks[b.kind] = t
			print("CHAIN ",[form,gap,seen,hits,cracks])
			print("REWINDS ",rewinds," CHAIN_LENGTHS ",lengths)
			if form == 1 and not saw_bridge: failures += 1
			if lengths != [1,2,3,4,5,6]: failures += 1
			if not rewinds.is_empty(): failures += 1
			if gap == 65 and hits.size() != (11 if form == 0 else 6): failures += 1
			for slot in seen:
				var sample: Array = seen[slot]
				if sample[4] < 11 or (form == 1 and sample[5] < 8):
					failures += 1
			if seen.size()!=6 or not cracks.is_empty() or (gap == 650 and not hits.is_empty()):
				failures += 1
	print("FAILURES ",failures)
	quit(int(failures>0))
