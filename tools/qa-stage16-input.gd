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
		for side in 2:
			for direction in ["down", "up"]:
				for meter in [100, 300]:
					var actor = setup(side, form, meter)
					var target = arena.fighters[1-side]
					var initial: float = target.hp
					var move := ""
					var hits := 0
					var cost := 0
					for t in 285:
						if t == 5 or t == 6:
							key(side, direction, t == 5)
							key(side, "super", t == 5)
						var hp: float = target.hp
						arena.core_step(1)
						if hp > target.hp:
							hits += 1
						if move == "" and actor.action in ["超必杀", "上必杀"]:
							move = actor.move.get("effect_kind", "")
							cost = meter - roundi(actor.qi)
					var ultimate: bool = direction == "down"
					var expected: String = (["blue_coffin", "immortal_burial"] if ultimate else ["frost_cross", "mist_clones"])[form]
					var price := 300 if ultimate else 100
					var damage: float = initial - target.hp
					var ok := move == expected and cost == price if meter >= price else move == "" and hits == 0
					if ultimate and form == 1 and meter >= price:
						ok = ok and hits == 4 and damage > 400.0
					if not ok:
						failures += 1
					print("S16 ", [form, side, direction, meter, move, cost, hits, damage, ok])
	print("FAILURES ", failures)
	quit(int(failures > 0))
