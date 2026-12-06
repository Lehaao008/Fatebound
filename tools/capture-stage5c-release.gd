extends SceneTree

const STILLS={
	30:"01-title", 134:"02-right-sprint", 197:"03-left-sprint", 269:"04-dash-trail",
	511:"06-clash", 644:"07-wangting-left", 725:"08-tianting-right",
	810:"09-cast-sigil", 949:"10-100-qi-freeze", 1070:"11-300-qi-hq-cutin",
	1140:"12-myriad-palms", 1370:"13-five-swords", 1680:"14-hard-ai-match",
	2050:"15-guard-crush", 2164:"16-wall-bounce",
}
var arena
var frame:=0
var destination: String
var pair: Array
var controller: Array=[]
var rngs: Array=[]
var failures:=0
var six_hits_captured:=false

func _initialize():
	call_deferred("run")

func run():
	var args=OS.get_cmdline_user_args()
	if args.size()!=1:
		quit(2)
		return
	destination=args[0]
	DirAccess.make_dir_recursive_absolute(destination)
	arena=load("res://main.tscn").instantiate()
	root.add_child(arena)
	arena.set_physics_process(false)
	arena.diagnostic_mode=true
	arena.mode=1
	for side in 2:
		controller.append(arena.plugins.ai.get_script().new())
		var rng=RandomNumberGenerator.new()
		rng.seed=503200+side
		rngs.append(rng)
	physics_frame.connect(step)

func setup(stage: int, x: float, distance: float, left_hero: int=0):
	arena.stage_index=stage
	arena.stage_data=arena.stages[stage]
	arena.chosen=[left_hero,1-left_hero]
	pair=arena.core_setup(distance)
	pair[0].x=x
	pair[1].x=x+distance
	arena.camera=x+distance/2
	arena.shake=0
	for i in 60:arena.update_camera()

func step():
	frame+=1
	arena.held=[{},{}]
	arena.taps=[{},{}]
	match frame:
		80:setup(0,820,550)
		262:setup(0,890,850)
		264:arena.taps[0]={"dash":true}
		326:setup(0,1280,96)
		500:
			setup(0,1420,146)
			pair[0].act("砍1")
			pair[1].act("砍1")
			pair[0].elapsed=6
			pair[1].elapsed=5
			pair[0].qi=0.0
			pair[1].qi=0.0
		606:setup(0,142,280)
		684:setup(1,2790,250,1)
		796:setup(0,1300,540)
		805:arena.taps[0]={"skill":true}
		921:setup(1,1430,180,1)
		932:arena.taps[0]={"super":true}
		1035:setup(0,1390,155)
		1048:
			arena.held[0]={"down":true}
			arena.taps[0]={"super":true}
		1265:
			setup(1,1380,220)
			arena.battle_qa.test_profile(pair[0],"fy2")
		1275:
			arena.held[0]={"down":true}
			arena.taps[0]={"super":true}
		1460:setup(1,1380,450,1)
		1985:setup(0,1470,90)
		2040:
			for i in 5:
				pair[1].play("防御")
				pair[1].invul=0
				pair[1].take_hit(pair[0],{"power":50,"hitType":1,"slot":"砍1"})
			arena.effects(1)
			print("STAGE5C_SCENE guard_stun=",pair[1].stun)
		2142:setup(1,2940,135)
		2158:
			pair[1].take_hit(pair[0],{"power":50,"hitType":5,"slot":"砍1","knockback":24})
	if frame in range(107,151):arena.held[0]={"right":true}
	if frame in range(174,217):arena.held[0]={"left":true}
	if frame in range(327,499):arena.taps[0]={"attack":true}
	if frame in range(1460,1985) and not arena.theater.is_freezing() and arena.freeze_ticks==0:
		for side in 2:
			var input=arena.plugins.decide(arena.trace_tick+1,rngs[side],4,pair[side],pair[1-side],
				arena.shots,arena.stage_data,side,controller[side])
			arena.held[side]=input.hold
			arena.taps[side]=input.pressed
	arena.core_step(1)
	if frame in range(327,499) and not six_hits_captured and pair[0].normal_hits==63:
		six_hits_captured=true
		capture("05-six-hit-finisher")
	if STILLS.has(frame):capture(STILLS[frame])
	if frame==2280:
		if not six_hits_captured:failures+=1
		print("STAGE5C_MOVIE ",frame," frames, captures failures=",failures)
		quit(int(failures>0))

func capture(name: String):
	await RenderingServer.frame_post_draw
	var image=root.get_texture().get_image()
	var status=image.save_png(destination.path_join(name+".png"))
	if status!=OK:failures+=1
	print("STAGE5C_CAPTURE ",name," ",image.get_size()," status=",status)
