extends Node2D

const PoseResolver = preload("res://scripts/battle/pose_resolver.gd")
const CameraRig = preload("res://scripts/battle/camera_rig.gd")
const FallbackVFX = preload("res://scripts/battle/fallback_vfx.gd")
const BattleQA = preload("res://scripts/battle/battle_qa.gd")
var pose = PoseResolver.new(self)
var camera_rig = CameraRig.new(self)
var fallback_vfx = FallbackVFX.new(self)
var battle_qa = BattleQA.new(self)

const Fighter=preload("res://fighter.gd")
const MatchReplay=preload("res://match_replay.gd")
const BattlePlugins=preload("res://scripts/battle/battle_plugins.gd")
const SKILL_SLOTS=["招1","招2","招3","必杀","上必杀","超必杀","跳招","空中必杀"]
const MELEE_SLOTS=Fighter.MELEE_SLOTS
const TRI_UNION_HITS=[18,24,30,38,44,50,60,68,76]
var plugins=BattlePlugins.new()
var unpatched_rules={}
var unpatched_profiles={}
var stage4d_rules=[]
var replay_v9=false
var replay_v10=false
var battle_shaders=preload("res://scripts/battle/battle_shaders.gd").new()
var stage5a_movement={}
var stage5b_rules: Array = []
var legacy_stages: Array = []
var replay_v11=false
var theater=preload("res://scripts/battle/combat_theater.gd").new()
var theater_state: Dictionary = {}
var stage5c_atlases: Dictionary = {}
var stage5c_loaded: Dictionary = {}
var stage5c_body_scale: Dictionary = {}
var stage5b_raw_atlases: Dictionary = {}
var stage5c_effects: Array[Dictionary] = []
const STAGE_NAMES=["王庭福地 · 真阳楼","天庭 · 宿命战场","随机战场"]
const ASSIST_NAMES=["白凝冰","黑楼兰","秦百胜"]
const ASSIST_IDS=["bai","hei","qin"]
const GOLD=Color("#dcc697")
const JADE=Color("#97d6bf")
const RED=Color("#e6a78c")
const PAPER=Color("#f1eddb")
const INK=Color("#11221f")
const TITLES=["方源","龙公"]
const KEYS=["up","down","left","right","attack","jump","dash","skill","super","assist"]
const KEY_NAMES=["向上","防御","向左","向右","普攻","跳跃","瞬步","远程","必杀","助攻"]
const DEFAULT_BINDINGS=[[KEY_W,KEY_S,KEY_A,KEY_D,KEY_J,KEY_K,KEY_L,KEY_U,KEY_I,KEY_O],[KEY_UP,KEY_DOWN,KEY_LEFT,KEY_RIGHT,KEY_KP_1,KEY_KP_2,KEY_KP_3,KEY_KP_4,KEY_KP_5,KEY_KP_6]]
var bindings=DEFAULT_BINDINGS.duplicate(true)
var held=[{},{}]
var taps=[{},{}]
var fighters=[]
var databases=[]
var ids=[]
var move_data={}
var scales={}
var allies=[]
var bursts=[]
var specials=[]
var shake=0.0
var release_events=0
var cinematic={}
var active_casts=[{},{}]
const SPRITE_CANVAS=Vector2(236,212)
var minimum_spacing=INF
var art_v4={}
var v5_poses={}
var warm_textures=[]
var warmed_draw=false
var vfx_v4={}
var vfx_only=false
var suppress_title=false
var fx_pool=[]
var shot_pool=[]
var afterimage_pool=[]
var suppress_vfx=false
var hide_fighters=false
var slow_frames=0
var duck_frames=0
var impact_audio
var flash_alpha=0.0
var combat_log: FileAccess
var current_time=99
var training=false
var round_config={"hp":100,"time":99,"boxes":false,"step":false,"wins":2}
var step_request=false
var hp_trails=[1000.0,1000.0]
var hp_wait=[0,0]
var hp_sample=[1000.0,1000.0]
var trace_tick=0
var stages=[]
var stage_data={}
var stage_index=0
var selected_stage=0
var select_heroes=[0,1]
var mix=[100,100,100]
var arcade_match=false
var round_wins=[0,0]
var round_index=1
var round_intro_ticks=0
var round_over_ticks=0
var round_winner=-1
var match_winner=-1
var round_timeout=false
var match_stats=[]
var match_seed=0
var replay_mode=false
var match_config=[]
var replay=MatchReplay.new()
var replay_limit=0
var last_replay={}
var replay_return={}
var settings_from="title"
var match_from="pause"
var save_feedback=""
var replay_feedback=""
var stage3a={}
var stage3b={}
var stage3b_anchors={}
var stage3b_manifest={}
var stage3b_poses={}
var combat_profiles={}
var training_profile=""
var training_jumps=4
var training_qi=300
var training_dummy=0
var training_inputs=["",""]
var stage3c={}
var stage3c_installed={}
var stage3c_body={}
var stage3c_fx={}
var stage4={}
var stage4_loaded={}
var stage4_bad=[]
var stage4_manifest={}
var stage4_panel_bounds={}
var cut_profile=""
var cut_side=-1
var suppress_dimming=true
var suppress_banner=false
var suppress_hud=false
var suppress_skill_text=false
var training_panel_open=true
var training_diagnostics=false
var training_step_mode=false
var training_trace={}
var training_contact=""
var move_list_side=0
var move_list_page=0
var binding_undo=[]
var settings_feedback=""
var settings_drag_channel=-1
var settings_pending={}
var round_profiles=[]
var result_profiles=[]
var result_portrait_key=""
var status_frames=[[0,0],[0,0]]
var legacy_stage3c=false
var legacy_stage4_geometry=false
var legacy_replay_rules=0
var fighter_scales={}
var stage4b={}
var stage4b_assets=[]
var stage4b_art={}
var stage4b_landmarks={}
var legacy_landmarks={}
var pixel_sources={}
var training_camera=0
var training_distance=160.0
var training_side=0
var training_opponent_profile=""
var capture_contact_events: FileAccess
var stage4_mask=false
var capture_pose={}
var release_log: FileAccess
const STAGE4_PROFILES=["fy","fy2","lg","lg2","lg3"]
const LEGACY_3C_SIGNATURE="68d732e8bc3589b7a91697b0887cc5cf0db104442ecf9736599e9926ef271680"
const SETTINGS_CHANNELS=["bgm","sfx","voice"]
var profile_events=[]
var projectile_serial=0
const STAGE3C_COMMANDS={"砍1":"J1","砍2":"J2","砍3":"J3","砍4":"J4","砍5":"J5","背身":"SJ",
	"砍技2":"WJ","砍技1":"S前J","招1":"U","招2":"SU","招3":"WU","必杀":"I",
	"上必杀":"WI","超必杀":"SI","跳砍":"KJ","跳招":"KU","空中必杀":"KI","摔1":"LJ","派生3":"派生甲","派生4":"派生乙"}
var stage3b_events=[]
var sword_events=[]
var diagnostic_mode=false
var v5_rules={}
var camera_y=0.0
var pics={}
var font=SystemFont.new()
var titlefont=SystemFont.new()
var view="title"
var stage_only=false
var mode=0
var chosen=[0,1]
var supports=[0,1]
var difficulty=2
var time_left=99*60
var tick=0
var camera=1005.6
var zoom_factor=1.0
var fx=[]
var front_vfx=[]
var pixel_atlases={}
var pixel_motion={}
var pixel_fallback_poses={}
var phase_scene={}
var shots=[]
var summons=[]
var menu=[]
var selected=0
var bind_side=0
var rebinding=-1
var selected_slot=0
var ambience=AudioStreamPlayer.new()
var finish=""
var pause_from="title"
var flash=0
var cut=0
var cut_name=""
var cut_hero=0
var freeze_ticks=0
var stage_motion=true
var loading_frames=0
var pressed_ai={}
var ai_hold={}
var sounds=[]
var source_rng=RandomNumberGenerator.new()
func normalize_frames(move):
	move.hit_frames=move.hit_frames.map(func(n):return int(n)*2-1)
	if move.slot=="万解":move.emitter_anchor="body_aura"
	elif move.style=="five_swords":move.emitter_anchor="overhead_fist"
	elif move.style in ["pillar","hammer","glacier"]:move.emitter_anchor="front_ground"
	else:move.emitter_anchor="right_hand"
	for field in ["frames","startup","active","recovery"]:
		if move.has(field):move[field]=int(move[field])*2
	for field in ["cancel_window","hit_cancel_window"]:
		if move.has(field):move[field]=move[field].map(func(n):return int(n)*2)
func read_data(path):
	return JSON.parse_string(FileAccess.get_file_as_string(path))

func apply_stage5a_rules():
	v5_rules["stage5a"]=true
	for group in move_data.heroes:
		for slot in Fighter.SUPER_QI_COST:
			group[slot]["qi"]=Fighter.SUPER_QI_COST[slot]
	var choreography=plugins.load_json("res://data/config/guzhenren-move-choreography.json")
	var by_move=choreography.get("moves",choreography)
	var by_profile=choreography.get("profiles",{})
	for id in combat_profiles:
		for slot in combat_profiles[id].moves:
			var move=combat_profiles[id].moves[slot]
			if Fighter.SUPER_QI_COST.has(slot):move["qi"]=Fighter.SUPER_QI_COST[slot]
			var move_id=str(move.get("move_id",""))
			var entry=choreography_entry(by_move,id,slot,move_id)
			if entry.is_empty():entry=choreography_entry(by_profile,id,slot,move_id)
			for field in ["name","melee_arc_kind"]:
				if entry.get(field) is String and not entry[field].strip_edges().is_empty():
					move[field]=entry[field]
					if field=="name":move["choreography_name"]=true
	var tri=combat_profiles["lg3"].moves["超必杀"]
	if not tri.get("choreography_name",false):tri.name="三气归来"
	tri.merge({"hit_frames":TRI_UNION_HITS,"frames":106,"startup":18,"active":59,"recovery":30},true)

func apply_stage5c_rules():
	var config=read_data("res://data/config/stage5c-combat.json")
	var vfx_profiles=read_data("res://data/config/guzhenren-vfx-timeline.json").profiles
	v5_rules.merge(config.movement,true)
	for id in combat_profiles:
		var definitions: Dictionary=combat_profiles[id].moves
		var base: Dictionary=move_data.heroes[ids.find(combat_profiles[id].base_id)]
		definitions["砍6"]=base["砍5"].merged(definitions["砍5"],true)
		definitions["砍6"].merge({"slot":"砍6","move_id":id+".j6","name":"连斩·终式","reach":170.0},true)
		for index in Fighter.NORMAL_SLOTS.size():
			var slot=Fighter.NORMAL_SLOTS[index]
			var move=base.get(slot,{}).merged(definitions[slot],true)
			var hit_frame=7 if index<3 else 8
			var cancels=move.get("cancel_into",[]).filter(func(label):return label not in Fighter.NORMAL_SLOTS)
			if index<5:cancels.append(Fighter.NORMAL_SLOTS[index+1])
			move.merge({"frames":18,"hit_frames":[hit_frame],"startup":hit_frame-1,"active":4,
				"recovery":15-hit_frame,"cancel_window":[hit_frame+3,18],"hit_cancel_window":[hit_frame+3,18],
				"chain_buffer_window":[hit_frame-2,18],"min_chain_commit_tick":hit_frame+8,
				"cancel_into":cancels,"repeat_lock_ticks":24},true)
			definitions[slot]=move
		for slot in definitions:
			var move=base.get(slot,{}).merged(definitions[slot],true)
			var vfx_entry: Dictionary=vfx_profiles.get(id,{}).get("slots",{}).get(slot,{})
			if vfx_entry.get("move_id","")==move.get("move_id",""):
				move["vfx_frame_ticks"]=int(vfx_entry.get("vfx_frame_ticks",4))
				definitions[slot]=move
			var score=config.major_moves.get(move.get("move_id",""),{})
			if not score.is_empty():
				var phases: Array=score.phases
				move.merge({"frames":phases[0]+phases[1]+phases[2],"startup":phases[0],
					"active":phases[1],"recovery":phases[2],"hit_frames":score.hits,"vfx_phases":phases,"vfx_frame_ticks":4},true)
				definitions[slot]=move
			elif config.special_windup.has(slot):
				var windup=int(config.special_windup[slot])
				var hits: Array=move.get("hit_frames",[])
				var offset=0 if hits.is_empty() else maxi(0,windup-int(hits[0]))
				if offset>0:
					move.hit_frames=hits.map(func(hit):return int(hit)+offset)
					move.frames=int(move.frames)+offset
					for key in ["cancel_window","hit_cancel_window"]:
						if move.has(key):move[key]=move[key].map(func(t):return int(t)+offset)
				move["startup"]=windup
				if slot=="招1":move["bolt_speed"]=20.0
				definitions[slot]=move

func choreography_entry(entries,id,slot,move_id):
	if entries is Array:
		for entry in entries:
			if entry is Dictionary and entry.get("move_id",entry.get("id",""))==move_id:return entry
	elif entries is Dictionary:
		var profile=entries.get(id,{})
		if profile is Dictionary:
			var profile_moves=profile.get("moves",profile)
			if profile_moves is Dictionary:
				var definition=profile_moves.get(slot,profile_moves.get(STAGE3C_COMMANDS.get(slot,""),{}))
				if definition is Dictionary and not definition.is_empty():return definition
		var entry=entries.get(move_id,{})
		if entry is Dictionary:return entry
	return {}

func _ready():
	battle_shaders.setup(self)
	font.font_names=["Microsoft YaHei UI","Noto Sans CJK SC","Microsoft YaHei"]
	titlefont.font_names=["STKaiti","KaiTi","Microsoft YaHei"]
	move_data=read_data("res://data/moves.json")
	combat_profiles=read_data("res://data/config/combat-profiles.json")
	ids=read_data("res://data/config/packs.json").fighters
	v5_rules=read_data("res://data/v5-combat.json")
	unpatched_profiles=combat_profiles.duplicate(true)
	for profile in unpatched_profiles.values():
		for key in profile.keys():
			if key not in ["title","moves","routes"]:profile.erase(key)
	unpatched_rules=v5_rules.duplicate(true)
	plugins.load_optional()
	for group in move_data.heroes:
		for move in group.values():normalize_frames(move)
	for move in move_data.assist:normalize_frames(move)
	plugins.apply_balance(move_data,combat_profiles,v5_rules,ids)
	stage4d_rules=[combat_profiles.duplicate(true),move_data.duplicate(true),v5_rules.duplicate(true)]
	apply_stage5a_rules()
	stage5a_movement=v5_rules.duplicate(true)
	v5_rules.merge({"stage5b":true,"ground_velocity_world":13.5,"ground_back_velocity_world":10.5},true)
	stage5b_rules=[combat_profiles.duplicate(true),move_data.duplicate(true),v5_rules.duplicate(true)]
	var baseline_qa="--stage5b-regression" in OS.get_cmdline_user_args()
	if not baseline_qa:
		plugins.merge_balance(move_data,combat_profiles,v5_rules,ids,plugins.load_json(plugins.BALANCE_CONFIG),true)
		apply_stage5c_rules()
	stage3c=read_data("res://data/config/stage3c-animation.json")
	scales=read_data("res://data/scale-table.json")
	ai_log=FileAccess.open("user://ai_60s.log",FileAccess.WRITE)
	combat_log=FileAccess.open("user://combat.log",FileAccess.WRITE)
	texture_filter=CanvasItem.TEXTURE_FILTER_NEAREST
	impact_audio=preload("res://combat_audio.gd").new()
	add_child(impact_audio)
	stages=read_data("res://data/stages.json")
	legacy_stages=stages.duplicate(true)
	for entry in legacy_stages:
		entry.right=2047
		entry.spawn=[[874.1,555],[1137.1,555]]
		entry.layers.pan_limit=128
	if baseline_qa:stages=legacy_stages
	stage_data=stages[0]
	for id in ids:
		var base=read_data("res://data/"+id+".json")
		var transformed=read_data("res://data/"+id+"2.json")
		add_air_special(base,transformed)
		add_v4_timeline(base)
		add_v4_timeline(transformed)
		databases.append([base,transformed])
	stage3a=read_data("res://data/config/stage3a-animation.json")
	stage3b=read_data("res://data/config/stage3b-animation.json")
	for definition in stage3b.poses:
		stage3b_poses[[definition.hero,int(definition.form),definition.slot]]=definition
	var manifest_path="res://art/pixel/stage3b/manifest.json"
	if FileAccess.file_exists(manifest_path):
		stage3b_manifest=read_data(manifest_path)
		stage3b_anchors=stage3b_manifest.get("anchors",{})
	load_pixel_atlases()
	load_stage3c_art()
	load_stage4_art()
	load_stage4b_art()
	pose.load_enhanced_atlases(not baseline_qa,not baseline_qa or "--stage5b-native-atlases" in OS.get_cmdline_user_args())
	if not validate_combat_profiles():
		get_tree().quit(3)
		return
	if not ["fy-motion","fy-combat","lg-motion","lg-combat"].all(func(key):return pixel_motion.has(key)):
		load_v4_atlases()
	add_child(ambience)
	var wind=load("res://audio/field-wind.wav")
	wind.loop_mode=AudioStreamWAV.LOOP_FORWARD
	ambience.stream=wind
	ambience.volume_db=-31
	ambience.bus="SFX"
	if DisplayServer.get_name()!="headless":ambience.play()
	var click=AudioStreamPlayer.new()
	add_child(click)
	click.stream=load("res://audio/ui.wav")
	click.volume_db=-13
	click.bus="SFX"
	sounds.append(click)
	var cfg=ConfigFile.new()
	if cfg.load("user://keys.cfg")==OK:
		for s in 2:
			var stored=cfg.get_value("keys",str(s),bindings[s])
			if stored is Array and stored.size()==KEYS.size() and stored.all(func(code):return code is int and code>0):
				bindings[s]=stored
		stage_motion=cfg.get_value("display","motion",true)
	source_rng.randomize()
	load_round_config()
	last_replay=MatchReplay.load_last()
	build_menu()
	update_menu_audio()
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--v4-captures="):call_deferred("capture_v4",arg.trim_prefix("--v4-captures="))
		if arg.begins_with("--v5-captures="):call_deferred("capture_v5",arg.trim_prefix("--v5-captures="))
		if arg.begins_with("--v5-perf="):call_deferred("perf_v5",arg.trim_prefix("--v5-perf="))
		if arg.begins_with("--v4-perf="):call_deferred("perf_v5",arg.trim_prefix("--v4-perf="))
	if "--self-test" in OS.get_cmdline_user_args() or "--self-test" in OS.get_cmdline_args():call_deferred("self_test")
	if "--bench" in OS.get_cmdline_user_args():call_deferred("benchmark")
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--stage3a-compare="):call_deferred("stage3a_compare",arg.trim_prefix("--stage3a-compare="))
		if arg.begins_with("--stage3a-captures="):call_deferred("stage3a_captures",arg.trim_prefix("--stage3a-captures="))
		if arg.begins_with("--stage3b-captures="):call_deferred("stage3b_captures",arg.trim_prefix("--stage3b-captures="))
		if arg.begins_with("--stage3c-movie="):call_deferred("stage3c_movie",arg.trim_prefix("--stage3c-movie="))
		if arg.begins_with("--stage4-audio="):call_deferred("stage4_audio_capture",arg.trim_prefix("--stage4-audio="))
		if arg.begins_with("--stage4-effects="):call_deferred("stage4_effect_captures",arg.trim_prefix("--stage4-effects="))
		if arg.begins_with("--stage4b-movie="):call_deferred("stage4b_movie",arg.trim_prefix("--stage4b-movie="))
		if arg.begins_with("--stage4b-captures="):
			call_deferred("stage4b_captures",arg.trim_prefix("--stage4b-captures="))
		if arg.begins_with("--stage4-captures="):call_deferred("stage4_captures",arg.trim_prefix("--stage4-captures="))
		if arg.begins_with("--stage3c-captures="):call_deferred("stage3c_captures",arg.trim_prefix("--stage3c-captures="))
		if arg.begins_with("--screens="):call_deferred("screens",arg.trim_prefix("--screens="))
func on_off(value):return "开" if value else "关"
func load_round_config():
	var cfg=ConfigFile.new()
	if cfg.load("user://settings.cfg")==OK:
		for k in round_config:round_config[k]=cfg.get_value("round",k,round_config[k])
		difficulty=clampi(cfg.get_value("round","difficulty",2),0,5)
		for n in mix.size():mix[n]=clampi(cfg.get_value("volume",["bgm","sfx","voice"][n],100),0,100)
	impact_audio.set_mix(mix)

func save_round_config():
	var values=round_config.duplicate()
	values["difficulty"]=difficulty
	var volume={}
	for index in mix.size():volume[SETTINGS_CHANNELS[index]]=mix[index]
	save_user_config("settings.cfg",{"round":values,"volume":volume})

func change_round_config(index):
	match index:
		0:round_config.hp=50 if round_config.hp>=200 else round_config.hp+10
		1:difficulty=(difficulty+1)%6
		2:round_config.time=30 if round_config.time>=180 else mini(180,round_config.time+15 if round_config.time!=99 else 105)
		4:round_config.boxes=not round_config.boxes
		5:round_config.step=not round_config.step
		6:round_config.wins=1 if round_config.get("wins",2)==2 else 2
	save_round_config()

func save_settings():
	save_user_config("keys.cfg",{"keys":{"0":bindings[0],"1":bindings[1]},"display":{"motion":stage_motion}})

func save_user_config(name, changes):
	settings_pending[name]=changes.duplicate(true)
	var path="user://"+name
	var cfg=ConfigFile.new()
	var result=cfg.load(path)
	if result in [OK,ERR_FILE_NOT_FOUND]:
		for section in changes:
			for key in changes[section]:
				cfg.set_value(section,key,changes[section][key])
		result=cfg.save(path+".tmp")
		if result==OK:result=DirAccess.rename_absolute(path+".tmp",path)
	if result==OK:
		settings_pending.erase(name)
		settings_feedback="已保存"
	else:settings_feedback="保存失败（%s），可重试"%error_string(result)
	build_menu()

func set_volume(index,value,persist=true):
	mix[index]=clampi(value,0,100)
	impact_audio.set_mix(mix)
	if persist:save_round_config()
	queue_redraw()

func slider_value(x):
	return roundi((x-554)*100.0/136.0)

func update_menu_audio():
	match view:
		"title":impact_audio.play_bgm("title")
		"select":impact_audio.play_bgm("select")
		"settings","match":
			if settings_from=="title" and match_from=="title":impact_audio.play_bgm("title")


func add_v4_timeline(pack):
	for label in ["砍4","砍5","派生3","派生4"]:
		if pack.labels.has(label):continue
		var start=int(pack.labels["砍3"])
		pack.labels[label]=pack.frames.size()+1
		for i in 22:
			pack.frames.append({"boxes":{"bdmn":pack.frames[start-1+mini(i,8)].boxes.get("bdmn",[-12,-20,13,23])},"events":[]})

func load_v4_atlases():
	var modern=read_data("res://data/v5-poses.json")
	for key in modern:
		var atlas=load("res://art/v4/"+modern[key])
		warm_textures.append(atlas)
		v5_poses[key]=true
		for index in 8:art_v4[("lg" if key=="lg-j" else "fy")+"/"+key+"-"+str(index)]=make_atlas_tile(atlas,index,4,SPRITE_CANVAS)
	var manifest=read_data("res://data/v4-atlases.json")
	for key in manifest.pose:
		var raw=manifest.pose[key]
		var atlas=load("res://art/v4/"+raw.file)
		warm_textures.append(atlas)
		for index in raw.keys.size():
			art_v4[raw.keys[index]]=make_atlas_tile(atlas,index,int(raw.cols),Vector2(raw.w,raw.h))
	for key in manifest.vfx:
		var raw=manifest.vfx[key]
		var atlas=load("res://art/v4/"+raw.file)
		warm_textures.append(atlas)
		var sequence=[]
		for index in int(raw.frames):sequence.append(make_atlas_tile(atlas,index,4,Vector2(raw.w,raw.h)))
		vfx_v4[key]=sequence

func make_atlas_tile(atlas,index,columns,size):
	var tile=AtlasTexture.new()
	tile.atlas=atlas
	tile.region=Rect2(Vector2(index%columns,floori(float(index)/columns))*size,size)
	tile.filter_clip=true
	return tile

func load_pixel_texture(name):
	var path="res://art/pixel/"+name+".png"
	if ResourceLoader.exists(path):return load(path)
	return null

func actor_atlas(name, columns=4, count=12, size=Vector2(128,112)):
	var source=load_pixel_texture(name)
	var frames=[]
	if source!=null:
		for index in count:frames.append(make_atlas_tile(source,index,columns,size))
	return frames

func load_pixel_atlases():
	for name in ["vfx_fy","vfx_fy_ult","vfx_lg","vfx_common","vfx_assists"]:
		var atlas=load_pixel_texture(name)
		if atlas==null:atlas=load_pixel_texture("fallback/"+name)
		if atlas==null:continue
		var rows=3 if name in ["vfx_fy","vfx_lg"] else 2
		pixel_atlases[name]=actor_atlas_from_texture(atlas,4,rows*4,atlas.get_size()/Vector2(4,rows))
	for id in ids:
		for kind in ["motion","combat"]:
			var key=id+"-"+kind
			var frames=actor_atlas("stage1-"+key)
			if not frames.is_empty():pixel_motion[key]=frames
		for name in ["cutin_","stand_","face_"]:
			cache_pixel(name+id)
		for name in ["big_","win_"]:
			cache_pixel("portraits/"+name+id)
		cache_pixel("faces/"+id)
	for key in ASSIST_IDS:
		cache_pixel("face_"+key)
		cache_pixel("faces/"+key)
	for key in ["random","locked","fy_phase2","lg_phase3","score_on","score_off"]:cache_pixel("faces/"+key)
	for name in ["cicada","title_bg","fallback_title","stage_wangting","stage_tianting","fallback_wangting","fallback_tianting","fallback_rail","fallback_floor","fallback_edge","ui_select_kit"]:
		cache_pixel(name)
	for name in ["hp_frame","qi_frame","river_frame","assist_hex","timer_frame","btn_normal","btn_hover","select_slot","select_p1","select_p2","select_left","select_right","modal","stage_picker"]:
		cache_pixel("ui/"+name)
	for key in ["fy-j","lg-j","fy-super"]:
		var frames=actor_atlas("pix-"+key,4,8,Vector2(118,106))
		if not frames.is_empty():pixel_fallback_poses[key]=frames
	for name in ["stage2-fy-phase2","stage2-air-throw","stage2-assists","assist_sheets"]:
		var frames=actor_atlas(name)
		if not frames.is_empty():pixel_motion[name]=frames

	for key in stage3a.actor_atlases:
		var frames=actor_atlas("stage3a/"+key,4,8,Vector2(128,112))
		if not frames.is_empty():pixel_motion["stage3a/"+key]=frames
	for key in stage3a.effect_atlases:
		var frames=actor_atlas("stage3a/"+key,4,8,Vector2(128,96))
		if not frames.is_empty():pixel_atlases["stage3a/"+key]=frames
	for key in stage3a.wangting_layers:cache_pixel("stage3a/"+key)
	for item in stage3b.sheets.values():
		var actor=item.type=="actor"
		var key="stage3b/"+item.key
		var frames=actor_atlas(key,4,8,Vector2(128,112) if actor else Vector2(128,96))
		if frames.is_empty():continue
		if actor:pixel_motion[key]=frames
		else:pixel_atlases[key]=frames

func actor_atlas_from_texture(atlas,columns,count,size):
	var frames=[]
	for index in count:frames.append(make_atlas_tile(atlas,index,columns,size))
	return frames

func cache_pixel(name):
	var texture=load_pixel_texture(name)
	if texture!=null:pics[name]=texture

func pixel_tex(name,rect,color=Color.WHITE,mirror=false):
	var image=pics.get(name)
	if image==null:return
	if mirror:
		draw_set_transform(Vector2(rect.end.x,rect.position.y),0,Vector2(-1,1))
		draw_texture_rect(image,Rect2(Vector2.ZERO,rect.size),false,color)
		draw_set_transform(Vector2.ZERO)
	else:draw_texture_rect(image,rect,false,color)

func mugshot(id):
	return "faces/"+id if pics.has("faces/"+id) else "face_"+id

func stage_picture(index):
	var id=stages[index].id
	return "stage_"+id if pics.has("stage_"+id) else "fallback_"+id

func draw_stage_plate(index,rect):
	var stage=stages[index]
	var center=(stage.left+stage.right)*0.5 if stage.right==3200 else 1005.6
	if draw_stage_layers(index,rect,center,float(stage.ground)):return
	var name=stage_picture(index)
	if pics.has(name):pixel_tex(name,rect)
	else:tex("palace",rect)



func legacy_picture(key):
	if not pics.has(key):
		var path="res://art/"+key+".png"
		if ResourceLoader.exists(path):pics[key]=load(path)
	return pics.get(key)

func add_air_special(base,alt):
	if base.labels.has("空中必杀"):return
	var first=int(alt.labels["空中必杀"])
	var last=alt.frames.size()+1
	for n in alt.labels.values():
		if int(n)>first:last=mini(last,int(n))
	base.labels["空中必杀"]=base.frames.size()+1
	for i in range(first-1,last-1):
		var row=alt.frames[i].duplicate(true)
		for key in row.boxes.keys():
			if key.ends_with("atm"):
				var id=key.trim_suffix("atm")
				if alt.defs.has(id):base.defs["air_"+id]=alt.defs[id]
				row.boxes["air_"+key]=row.boxes[key]
				row.boxes.erase(key)
		for e in row.events:
			if e[0]=="fire":
				var id=str(e[1]).split(",")[0].trim_suffix("atm")
				if alt.defs.has(id):
					base.defs["air_"+id]=alt.defs[id]
					e[1]="air_"+e[1]
		base.frames.append(row)
func go(dest):
	if settings_drag_channel>=0:
		settings_drag_channel=-1
		save_round_config()
	view=dest
	held=[{},{}]
	Input.set_default_cursor_shape(Input.CURSOR_ARROW)
	selected=0
	rebinding=-1
	taps=[{},{}]
	step_request=false
	build_menu()
	update_menu_audio()
	queue_redraw()
func item(label,x,y,w,h,cmd):menu.append([label,Rect2(x,y,w,h),cmd])
func build_menu():
	menu=[]
	match view:
		"title":
			var modes=[["人机对决","cpu"],["同屏双人","pvp"],["训练模式","training"]]
			if not last_replay.is_empty():modes.append(["精彩回放","replay"])
			modes.append(["设置与改键","settings"])
			for i in modes.size():item(modes[i][0],52,265+i*53,254,46,modes[i][1])
		"select":
			for i in 3:item([TITLES[0],TITLES[1],"随机"][i],262+i*96,126,84,84,"pick"+str(i))
			for i in 3:item(ASSIST_NAMES[i],257+i*97,264,92,82,"assist"+str(i))
			item("选择 1P",280,367,110,44,"slot0")
			item("选择 "+("人机" if mode==0 else "2P"),405,367,110,44,"slot1")
			item("‹",253,468,44,47,"stage_prev")
			item("›",503,468,44,47,"stage_next")
			item("返回",29,540,115,46,"back")
			item("对局设置",155,540,128,46,"match")
			item("入场迎战",611,532,157,53,"start")
		"settings":
			item(["1P 键位","2P 键位"][bind_side],32,104,237,44,"side")
			for i in 10:
				var cap="按下新键…" if rebinding==i else OS.get_keycode_string(bindings[bind_side][i])
				item(KEY_NAMES[i]+"  "+cap,32+(i%2)*206,161+floori(i/2.0)*57,194,48,"bind"+str(i))
			for i in mix.size():
				item("−",487,162+i*81,54,47,"lower"+str(i))
				item("+",702,162+i*81,54,47,"raise"+str(i))
			item("场景动态  "+on_off(stage_motion),487,410,269,49,"motion")
			item("返回",32,533,129,47,"back")
			item("撤销",177,533,104,47,"undo_keys")
			item("默认键位",299,533,141,47,"default_keys")
			if not settings_pending.is_empty():item("重试保存",487,533,269,47,"retry_settings")
		"match":
			var labels=["血量倍率  %d%%"%round_config.hp,"难度  %d"%(difficulty+1),"每局时间  %d 秒"%round_config.time,"判定框  "+on_off(round_config.boxes),"F2 单帧  "+on_off(round_config.step),"局制  "+("三局两胜" if round_config.get("wins",2)==2 else "一局定胜")]
			for i in labels.size():item(labels[i],98+(i%2)*304,134+floori(i/2.0)*74,294,54,"rule"+str(i if i<3 else i+1))
			item("返回",98,490,145,48,"back")
		"pause":
			item("继续对战",41,187,198,49,"resume")
			item("对局设置",41,244,198,49,"match")
			item("设置与改键",41,301,198,49,"settings")
			item("再战一局",41,358,198,49,"start")
			item("返回选人",41,415,198,49,"select")
			item("查看 %dP"%((1-move_list_side)+1),41,476,95,38,"move_side")
			item("%d / 2"%[move_list_page+1],144,476,95,38,"move_page")
		"result":
			if replay_mode:
				item("重播",428,425,151,50,"replay")
				item("退出回放",593,425,155,50,"exit_replay")
			else:
				item("再战一局",424,420,155,48,"start")
				item("保存并播放回放",592,420,176,48,"replay")
				item("返回选人",424,484,155,48,"select")
				item("返回主菜单",592,484,176,48,"back")
	if menu.is_empty():selected=0
	else:selected=clampi(selected,0,menu.size()-1)

func dispatch(cmd):
	var click=sounds[0]
	if DisplayServer.get_name()!="headless" and mix[1]>0:click.play()
	match cmd:
		"cpu","pvp","training":
			training=cmd=="training"
			training_step_mode=false
			training_diagnostics=false
			training_side=0
			training_profile=""
			training_opponent_profile=""
			mode=int(cmd!="cpu")
			selected_slot=0
			go("select")
		"start":
			held=[{},{}]
			loading_frames=10
			go("loading")
		"stage_prev","stage_next":
			selected_stage=posmod(selected_stage+(1 if cmd=="stage_next" else -1),3)
			build_menu()
		"settings":
			settings_from=view
			go("settings")
		"match":
			match_from=view
			go("match")
		"select":go("select")
		"replay":
			if view=="result" and not replay_mode and not diagnostic_mode and not last_replay.is_empty():
				save_feedback="" if MatchReplay.save(last_replay) else "回放暂存于本次运行"
			start_replay()
		"exit_replay":exit_replay()
		"motion":
			stage_motion=not stage_motion
			save_settings()
			build_menu()
		"back":
			match view:
				"settings":go(settings_from)
				"match":go(match_from)
				_:
					arcade_match=false
					impact_audio.bgm_player.stop()
					impact_audio.stop_voice()
					go("title")
		"side":
			bind_side=1-bind_side
			build_menu()
		"resume":go("fight")
		"move_side":
			move_list_side=1-move_list_side
			build_menu()
		"move_page":
			move_list_page=1-move_list_page
			build_menu()
		"undo_keys":
			if not binding_undo.is_empty():
				bindings=binding_undo.pop_back()
				save_settings()
			else:settings_feedback="暂无键位改动"
		"default_keys":
			binding_undo.append(bindings.duplicate(true))
			bindings=DEFAULT_BINDINGS.duplicate(true)
			save_settings()
		"retry_settings":
			for name in settings_pending.keys():save_user_config(name,settings_pending[name])
		_:
			var code=int(cmd.right(1))
			if cmd.begins_with("rule"):change_round_config(code)
			elif cmd.begins_with("pick"):select_heroes[selected_slot]=code
			elif cmd.begins_with("assist"):supports[selected_slot]=code
			elif cmd.begins_with("slot"):selected_slot=code
			elif cmd.begins_with("bind"):
				rebinding=code
				settings_feedback="按下新键，Esc 取消"
				build_menu()
			elif cmd.begins_with("lower") or cmd.begins_with("raise"):
				mix[code]=clampi(mix[code]+(10 if cmd.begins_with("raise") else -10),0,100)
				impact_audio.set_mix(mix)
				save_round_config()
			build_menu()
	queue_redraw()

func _input(e):
	if replay_mode and view=="fight":
		if e is InputEventKey and e.pressed and not e.echo and e.keycode==KEY_ESCAPE:exit_replay()
		return
	if e is InputEventMouse and rebinding>=0:return
	if settings_drag_channel>=0:
		if e is InputEventMouseMotion:
			set_volume(settings_drag_channel,slider_value(e.position.x),false)
			return
		if e is InputEventMouseButton and e.button_index==MOUSE_BUTTON_LEFT and not e.pressed:
			settings_drag_channel=-1
			save_round_config()
			return
	if e is InputEventMouseMotion and view!="fight":
		var over=view=="settings" and Rect2(553,145,138,245).has_point(e.position)
		for n in menu.size():
			if menu[n][1].has_point(e.position):
				selected=n
				over=true
				break
		Input.set_default_cursor_shape(Input.CURSOR_POINTING_HAND if over else Input.CURSOR_ARROW)
		queue_redraw()
	if e is InputEventMouseButton and e.button_index==MOUSE_BUTTON_LEFT and e.pressed:
		if view=="fight" and Rect2(366,56,68,29).has_point(e.position):go("pause")
		elif view=="fight" and training and Rect2(12,96,170,25).has_point(e.position):
			training_panel_open=not training_panel_open
			queue_redraw()
		elif view=="settings" and Rect2(553,145,138,245).has_point(e.position):
			var index=floori((e.position.y-145)/81.0)
			if index in range(3):
				settings_drag_channel=index
				set_volume(index,slider_value(e.position.x),false)
		elif view!="fight":
			for m in menu:
				if m[1].has_point(e.position):
					dispatch(m[2])
					break
	if not e is InputEventKey or e.echo:return
	var code=e.keycode
	if rebinding>=0 and e.pressed:
		if code==KEY_ESCAPE:
			rebinding=-1
			settings_feedback="已取消改键"
		elif code==0 or code in [KEY_F2,KEY_F3,KEY_F4,KEY_F5,KEY_F6,KEY_F7,KEY_F8,KEY_F9,KEY_F11,KEY_6,KEY_KP_7]:
			settings_feedback="该键用于固定操作，请另选一键"
		elif bindings[1-bind_side].has(code):
			settings_feedback="与另一位玩家冲突，请另选一键"
		else:
			binding_undo.append(bindings.duplicate(true))
			var prior=bindings[bind_side].find(code)
			if prior>=0:bindings[bind_side][prior]=bindings[bind_side][rebinding]
			bindings[bind_side][rebinding]=code
			rebinding=-1
			save_settings()
			if prior>=0 and settings_pending.is_empty():settings_feedback="已保存并交换同玩家键位"
		build_menu()
		queue_redraw()
		return
	if code==KEY_F11 and e.pressed:
		var window=get_window()
		window.mode=Window.MODE_WINDOWED if window.mode==Window.MODE_FULLSCREEN else Window.MODE_FULLSCREEN
		return
	if view=="fight":
		if e.pressed and code==KEY_ESCAPE:
			go("pause")
			return
		if training and e.pressed and training_key(code):return
		for s in 2:
			for j in 10:
				if code==bindings[s][j]:
					var input=KEYS[j]
					held[s][input]=e.pressed
					if e.pressed:
						taps[s][input]=true
						if input in ["attack","skill","super"]:
							for direction in ["up","down","left","right"]:
								if held[s].get(direction,false):taps[s][direction]=true
		if code==KEY_6 and e.pressed:taps[0]["assist_alt"]=true
		if code==KEY_KP_7 and e.pressed:taps[1]["assist_sword"]=true
		if code==KEY_F2 and e.pressed:step_request=true
	if not e.pressed:return
	if code==KEY_ESCAPE:
		match view:
			"fight":go("pause")
			"pause":go("fight")
			"result":
				if replay_mode:exit_replay()
				else:dispatch("back")
			_:dispatch("back")
	elif view!="fight" and not menu.is_empty():
		if code in [KEY_ENTER,KEY_SPACE,KEY_KP_ENTER]:dispatch(menu[selected][2])
		elif code in [KEY_DOWN,KEY_RIGHT,KEY_UP,KEY_LEFT]:
			selected=posmod(selected+(1 if code in [KEY_DOWN,KEY_RIGHT] else -1),menu.size())
	queue_redraw()



func _notification(what):
	if what==NOTIFICATION_APPLICATION_FOCUS_OUT and not diagnostic_mode:
		held=[{},{}]
		taps=[{},{}]
		if view=="fight" and not replay_mode:go("pause")
func begin_match(playback=false):
	var seed_rng=RandomNumberGenerator.new()
	seed_rng.randomize()
	if not playback:
		legacy_stage3c=false
		legacy_stage4_geometry=false
		legacy_replay_rules=0
		replay_v9=false
		replay_v10=false
		replay_v11=false
		match_seed=seed_rng.randi()
		chosen=select_heroes.duplicate()
		for s in 2:
			if chosen[s]==2:chosen[s]=seed_rng.randi_range(0,1)
		stage_index=seed_rng.randi_range(0,1) if selected_stage==2 else selected_stage
		match_config=[1,round_config.hp,round_config.time,0,round_config.get("wins",2),mode,difficulty]
		replay.reset()
	var archived_stage=playback and (legacy_replay_rules>0 or replay_v9 or replay_v10 or replay_v11)
	stage_data=(legacy_stages if archived_stage else stages)[stage_index]
	round_wins=[0,0]
	round_index=1
	match_winner=-1
	result_profiles=[]
	result_portrait_key=""
	match_stats=[{"combo":0,"damage":0.0,"parries":0,"ticks":0},{"combo":0,"damage":0.0,"parries":0,"ticks":0}]
	arcade_match=not training
	trace_tick=0
	profile_events.clear()
	projectile_serial=0
	new_round()

func finish_round():
	round_profiles=fighters.map(func(f):return f.profile_id)
	round_timeout=time_left<=0
	round_winner=-1
	if not is_equal_approx(fighters[0].hp,fighters[1].hp):
		round_winner=0 if fighters[0].hp>fighters[1].hp else 1
	if round_winner>=0:round_wins[round_winner]+=1
	for s in 2:
		var f=fighters[s]
		var stats=match_stats[s]
		stats.combo=maxi(stats.combo,f.max_combo)
		stats.damage+=f.damage_dealt
		stats.parries+=f.parry_count
		stats.ticks+=current_time*60-time_left
	round_over_ticks=45
	freeze_ticks=0
	slow_frames=0

func settle_round():
	var target=int(match_config[4])
	if target==1 or (round_winner>=0 and round_wins[round_winner]>=target):
		match_winner=round_winner
		result_profiles=round_profiles.duplicate()
		result_portrait_key="" if match_winner<0 else "stage4/"+result_profiles[match_winner]+"-win"
		finish="平局" if match_winner<0 else fighters[match_winner].profile.hud_theme.title+" 胜"
		if not replay_mode:
			last_replay={"rules_version":MatchReplay.RULES_VERSION,"simulation":replay_rules_hash(),
				"initial_profiles":[ids[chosen[0]],ids[chosen[1]]],"profile_events":profile_events.duplicate(true),
				"final_profiles":result_profiles.duplicate(),"winner":match_winner,"portrait":result_portrait_key,
				"stage3b_geometry":stage3b_geometry(),"seed":match_seed,"chosen":chosen.duplicate(),"supports":supports.duplicate(),"stage":stage_index,"frames":replay.packet(match_config.duplicate())}
			save_feedback="" if diagnostic_mode or MatchReplay.save(last_replay) else "回放暂存于本次运行"
		go("result")
	else:
		round_index+=1
		new_round([fighters[0].qi*0.5,fighters[1].qi*0.5])

func start_replay():
	if last_replay.is_empty():return
	var rules=int(last_replay.get("rules_version",2))
	if rules not in [5,6,7,8,9,10,11,MatchReplay.RULES_VERSION]:
		replay_feedback="规则版本 %d 的回放需使用对应版本播放。"%rules
		queue_redraw()
		return
	replay_feedback=""
	var frames=MatchReplay.decode(last_replay.frames)
	if str(last_replay.get("simulation",""))!=replay_rules_hash(rules):
		replay_feedback="该回放需要录制时使用的 Stage 3C 规则与锚点。"
		queue_redraw()
		return
	if str(last_replay.get("stage3b_geometry",stage3b_geometry()))!=stage3b_geometry():
		replay_feedback="该回放需要录制时使用的 Stage 3B 图集与锚点。"
		queue_redraw()
		return
	if frames==null:return
	if not replay_mode:
		replay_return={"mode":mode,"training":training,"supports":supports.duplicate(),"difficulty":difficulty}
	legacy_stage3c=rules==5
	legacy_stage4_geometry=rules<7
	legacy_replay_rules=rules if rules<9 else 0
	replay_v9=rules==9
	replay_v10=rules==10
	replay_v11=rules==11
	replay_mode=true
	training=false
	match_seed=int(last_replay.seed)
	stage_index=int(last_replay.stage)
	chosen=last_replay.chosen.map(func(value):return int(value))
	supports=last_replay.supports.map(func(value):return int(value))
	match_config=last_replay.frames[0].map(func(value):return int(value))
	mode=match_config[5]
	difficulty=match_config[6]
	replay_limit=int(last_replay.frames[1])
	replay.reset(frames)
	begin_match(true)

func exit_replay():
	legacy_stage3c=false
	legacy_stage4_geometry=false
	legacy_replay_rules=0
	replay_v9=false
	replay_v10=false
	replay_v11=false
	replay_mode=false
	arcade_match=false
	mode=replay_return.get("mode",0)
	training=replay_return.get("training",false)
	supports=replay_return.get("supports",[0,1])
	difficulty=replay_return.get("difficulty",2)
	held=[{},{}]
	impact_audio.stop_voice()
	impact_audio.bgm_player.stop()
	go("title")


func stage3c_rules_hash():
	var geometry={}
	for id in stage3c_installed:
		var anchors=stage3c_installed[id].get("anchors",{})
		if not anchors.is_empty():geometry[id]=anchors
	return JSON.stringify([unpatched_rules,unpatched_profiles,stage3c.actor_foot_runtime,geometry]).sha256_text()

func replay_rules_hash(rules=MatchReplay.RULES_VERSION):
	if rules==5:return LEGACY_3C_SIGNATURE
	var previous=stage3c_rules_hash()
	if rules==6:return previous
	var geometry={}
	for key in fighter_scales:
		var scale=fighter_scales[key]
		geometry[key]=scale.replay_v7
	if rules==7:return JSON.stringify([previous,geometry]).sha256_text()
	if rules==8:
		var landmarks=stage4b_landmarks.duplicate()
		for item in stage4b_assets:
			if item.kind in ["body_16","vfx_mega"] or int(item.get("number",0))>=57:landmarks.erase(item.id)
		return JSON.stringify([previous,pose.replay_v8_scales,landmarks,plugins.replay_v8_profiles,
			plugins.replay_v8_moves,plugins.replay_v8_combat,plugins.hit_config,plugins.hit_feedback!=null]).sha256_text()
	if rules in [9,10]:
		var landmarks=stage4b_landmarks.duplicate()
		var scales=pose.atlas_scales.duplicate(true)
		for item in stage4b_assets:
			if item.kind not in ["body_16","vfx_mega"]:continue
			landmarks.erase(item.id)
			if scales.has(item.profile):scales[item.profile].erase("stage4b/"+item.id)
		var archived=stage4d_rules if rules==9 else [stage5b_rules[0],stage5b_rules[1],stage5a_movement]
		return JSON.stringify([previous,fighter_scales,scales,landmarks,archived[0],archived[1],archived[2],
			plugins.hit_config,plugins.hit_feedback!=null]).sha256_text()
	if rules==11:
		return JSON.stringify([previous,fighter_scales,pose.atlas_scales,stage4b_landmarks,stage5b_rules[0],stage5b_rules[1],stage5b_rules[2],
			plugins.hit_config,plugins.hit_feedback!=null]).sha256_text()
	return JSON.stringify([previous,stages,fighter_scales,pose.atlas_scales,stage4b_landmarks,combat_profiles,move_data,v5_rules,
		plugins.hit_config,plugins.hit_feedback!=null]).sha256_text()

func new_round(carry=[]):
	sword_events.clear()
	if not arcade_match:
		profile_events.clear()
		projectile_serial=0
	fighters=[]
	stage3b_events.clear()
	held=[{},{}]
	minimum_spacing=INF
	active_casts=[{},{}]
	theater.reset()
	theater_state={}
	stage5c_effects.clear()
	plugins.reset()
	for s in 2:
		var hero_index=int(chosen[s])
		var rules=move_data
		var profiles=combat_profiles
		var movement=v5_rules
		if legacy_replay_rules==8:
			rules=plugins.replay_v8_moves
			profiles=plugins.replay_v8_profiles
			movement=plugins.replay_v8_combat
		elif legacy_replay_rules>0:
			rules=plugins.original_moves
			profiles=plugins.original_profiles
			movement=unpatched_rules.duplicate()
		elif replay_v9:
			profiles=stage4d_rules[0]
			rules=stage4d_rules[1]
			movement=stage4d_rules[2]
		elif replay_v10 or replay_v11:
			profiles=stage5b_rules[0]
			rules=stage5b_rules[1]
			movement=stage5a_movement if replay_v10 else stage5b_rules[2]
		var f=Fighter.new(hero_index,databases[hero_index],stage_data.spawn[s][0],rules.heroes[hero_index],profiles,ids[hero_index])
		f.hp_max=1000.0*(match_config[1] if arcade_match else round_config.hp)/100.0
		f.hp=f.hp_max
		if not movement.get("stage5a",false):
			f.qi=carry[s] if not carry.is_empty() else (match_config[3] if arcade_match else 80.0)
		f.movement=movement
		if legacy_stage3c:f.movement.legacy_stage3c=true
		f.world_top=f.movement.world_top
		f.pushbox_half_width=f.movement.pushbox_half_width
		f.left_edge=stage_data.left
		f.right_edge=stage_data.right
		f.face=1 if s==0 else -1
		f.assist=supports[s]
		fighters.append(f)
	current_time=int(match_config[2] if arcade_match else round_config.time)
	time_left=current_time*60
	round_intro_ticks=75 if arcade_match else 0
	round_over_ticks=0
	round_winner=-1
	round_profiles=[]
	status_frames=[[0,0],[0,0]]
	round_timeout=false
	if arcade_match:source_rng.seed=match_seed+(round_index-1)*65537
	hp_trails=[fighters[0].hp,fighters[1].hp]
	hp_sample=hp_trails.duplicate()
	hp_wait=[0,0]
	if training:reset_stage3c_training()
	camera=(fighters[0].x+fighters[1].x)*0.5
	camera_y=0.0
	zoom_factor=1.0 if legacy_replay_rules in [5,6,7] else (0.92 if legacy_replay_rules==8 else 0.94)
	fx.clear()
	front_vfx.clear()
	phase_scene={}
	impact_audio.duck_ticks=0
	impact_audio.clear_events()
	impact_audio.stop_voice()
	impact_audio.play_bgm("fight",true)
	shots.clear()
	summons.clear()
	allies.clear()
	bursts.clear()
	specials.clear()
	cinematic={}
	slow_frames=0
	ai_hold={}
	pressed_ai={}
	ai_route=[]
	ai_due=trace_tick
	ai_wait=0
	ai_last=""
	ai_repeat=0
	ai_counts={}
	ai_previous_jump=trace_tick-100
	ai_previous_ult=trace_tick-100
	ai_previous_combo=0
	ai_combo_route_due=trace_tick
	ai_last_special=trace_tick-400
	ai_last_throw=trace_tick-400
	ai_defense_window=0
	ai_ult_threat=false
	cut=0
	flash=0
	freeze_ticks=0
	solve_pushbox(fighters[0],fighters[1],fighters[0].x<fighters[1].x)
	go("fight")
const AI_COMMANDS={"砍1":["attack"],"砍2":["attack"],"砍3":["attack"],"砍4":["attack"],"砍技2":["up","attack"],"背身":["down","attack"],"招1":["skill"],"招2":["down","skill"],"招3":["up","skill"],"必杀":["super"],"上必杀":["up","super"],"超必杀":["down","super"],"瞬步":["dash"],"摔1":["dash","attack"],"跳":["jump"],"跳砍":["attack"],"跳招":["skill"],"空中必杀":["super"]}
const AI_ROUTES=[["砍1","砍2","砍3","砍4","招1"],["砍技2","跳","跳砍","跳招"],["背身","砍1","砍2","上必杀"],["招3","跳","空中必杀"],["砍1","砍2","招2"],["瞬步","摔1","必杀"]]
var ai_route=[]
var ai_due=0
var ai_wait=0
var ai_last=""
var ai_repeat=0
var ai_counts={}
var ai_log: FileAccess
var ai_previous_jump=-100
var ai_previous_ult=-100
var ai_previous_combo=0
var ai_combo_route_due=0
var ai_last_special=-400
var ai_last_throw=-400
var ai_combos=0
var ai_defense_window=0
var ai_ult_threat=false
var ai_defense_opportunities=0
var ai_defense_responses=0
var ai_max_repeat=0

func ai_record(action):
	ai_repeat=ai_repeat+1 if ai_last==action else 1
	ai_last=action
	ai_max_repeat=maxi(ai_max_repeat,ai_repeat)
	ai_counts[action]=int(ai_counts.get(action,0))+1
	if ai_log:ai_log.store_line("%06d %s repeat=%d"%[trace_tick,action,ai_repeat])

func decide_cpu(a,b):
	if plugins.ai!=null:
		var decision=plugins.decide(trace_tick,source_rng,difficulty,a,b,shots,stage_data)
		if decision.has("hold") and decision.has("pressed"):
			ai_hold=decision.hold
			pressed_ai=decision.pressed
			return
	pressed_ai={}
	ai_hold={}
	var dist=absf(a.x-b.x)
	var toward="right" if b.x>a.x else "left"
	if a.y>=0 and dist>84:ai_hold[toward]=true
	if a.combo>=3 and ai_previous_combo<3:ai_combos+=1
	ai_previous_combo=a.combo
	if a.stun>0:
		ai_route.clear()
		ai_defense_window=0
		if a.qi>=60 and source_rng.randf()<0.09:pressed_ai.dash=true
		return
	var threat=b.action.contains("必杀") and dist<180
	if threat and not ai_ult_threat and not a.locked:
		ai_defense_opportunities+=1
		if source_rng.randf()<[0.30,0.41,0.52,0.63,0.74,0.85][difficulty]:
			ai_defense_responses+=1
			ai_defense_window=8
	ai_ult_threat=threat
	if ai_defense_window>0:
		ai_defense_window-=1
		ai_hold={"down":true}
		return
	if a.support>=100 and dist<320 and a.cooldown==0:
		pressed_ai.assist=true
	if not ai_route.is_empty():
		var action=ai_route[0]
		if a.backing_label(action)=="":
			ai_route.pop_front()
			return
		var air=action in ["跳砍","跳招","空中必杀"]
		var invalid_range=(action=="摔1" and dist>100) or (action.begins_with("砍") and dist>132 and not a.locked)
		var can_jump=action=="跳" and a.y>=0 and (not a.locked or not a.next.is_empty())
		var price=0 if action=="瞬步" else a.moves.get(action,{}).get("qi",0)
		var usable=can_jump or (action!="跳" and a.can(action) and a.qi>=price and (a.y<0)==air)
		if action=="背身" and a.backstep_cooldown>0:usable=false
		if usable and not invalid_range:
			ai_route.pop_front()
			ai_wait=0
			if action==ai_last and ai_repeat>=3:return
			if action=="背身":ai_hold.clear()
			for key in AI_COMMANDS[action]:
				if key in ["up","down"]:ai_hold[key]=true
				else:pressed_ai[key]=true
			if action=="跳":ai_hold[toward]=dist>50
			return
		ai_wait+=1
		if ai_wait>60:
			ai_route.clear()
			ai_wait=0
		return
	if a.locked or a.y<0 or trace_tick<ai_due:return
	ai_due=trace_tick+12
	if a.qi>=a.moves["超必杀"].qi and dist<360:
		ai_route=["超必杀"]
	elif a.qi>=a.moves["必杀"].qi and dist<155 and trace_tick-ai_previous_ult>120:
		ai_route=["必杀"]
		if a.qi>=a.moves["上必杀"].qi and (dist>76 or ai_counts.get("必杀",0)>ai_counts.get("上必杀",0)):ai_route=["上必杀"]
	elif dist<=100 and trace_tick-ai_last_throw>=320 and trace_tick-ai_combo_route_due>75:
		ai_route=["摔1"]
	elif a.qi>=45 and dist>=44 and dist<135 and trace_tick-ai_last_special>230:
		ai_route=AI_ROUTES[3].duplicate()
	elif dist<104 and trace_tick>=ai_combo_route_due:
		ai_route=AI_ROUTES[0].duplicate()
		ai_combo_route_due=trace_tick+120
	elif trace_tick-ai_previous_jump>86 and dist<360:
		ai_route=["跳","空中必杀" if a.qi>=100 and dist<135 else ("跳招" if dist>=58 else "跳砍")]
	elif b.locked and dist<65 and a.qi>=30 and source_rng.randf()<[0.10,0.15,0.20,0.27,0.34,0.40][difficulty]:
		ai_route=["招2"]
	else:
		var options=[0,0,1,2,4] if dist<106 else ([0,1,3,5] if dist<140 else [3,5])
		if dist>=140 and source_rng.randf()<0.25 and ai_counts.get("招1",0)*3<maxi(1,trace_tick/20):
			ai_route=["招1"]
		elif dist>260:
			ai_route=["瞬步"]
		else:
			ai_route=AI_ROUTES[options[source_rng.randi_range(0,options.size()-1)]].duplicate()
		if ai_route[0]=="背身" and (a.qi<35 or a.backstep_cooldown>0):ai_route=AI_ROUTES[0].duplicate()
func _physics_process(_dt):
	advance_match()
	impact_audio.tick_audio(duck_frames>0)

func advance_match():
	tick+=1
	if view=="loading":
		loading_frames-=1
		if loading_frames<=0:begin_match()
	if view=="fight":
		if round_intro_ticks>0:
			round_intro_ticks-=1
			taps=[{},{}]
			advance_visuals()
			queue_redraw()
			return
		if round_over_ticks>0:
			round_over_ticks-=1
			if round_over_ticks==0:settle_round()
			else:
				if round_over_ticks%3==0:
					for f in fighters:
						f.frame=mini(f.last,f.frame+1)
						f.animation_step+=1
					if not round_timeout and round_winner>=0:
						var deficit=fighters[1-round_winner]
						if deficit.y<0:
							deficit.y=minf(0,deficit.y+7.0)
							if deficit.y==0:deficit.play("击飞_倒")
				advance_visuals()
			queue_redraw()
			return
		if (round_config.step or (training and training_step_mode)) and not replay_mode:
			if not step_request:return
			step_request=false
		if theater.is_freezing():
			advance_theater()
			return
		theater_state=theater.step_theater()
		if freeze_ticks>0:
			freeze_ticks-=1
			advance_visuals(false,true)
			queue_redraw()
			return
		if slow_frames>0:
			slow_frames-=1
			if slow_frames%3!=0:
				advance_visuals()
				queue_redraw()
				return
		time_left-=1
		trace_tick+=1
		impact_audio.simulation_step=trace_tick
		var left_first=fighters[0].x<fighters[1].x

		var input_hold=held.duplicate()
		var input_taps=taps.duplicate()
		if replay_mode:
			if replay.step>=replay_limit:
				exit_replay()
				return
			var input=replay.consume()
			input_hold=input[0]
			input_taps=input[1]
		elif mode==0 and not training:
			decide_cpu(fighters[1],fighters[0])
			input_hold[1]=ai_hold
			input_taps[1]=pressed_ai
		if arcade_match and not replay_mode:replay.record(input_hold,input_taps)
		if training:
			if training_dummy==1:input_hold[1-training_side]={"down":true}
			elif training_dummy==2 and trace_tick%100==15:
				var dummy=fighters[1-training_side]
				cast_projectile(1-training_side,Vector2(dummy.x,-13),Vector2(dummy.face*22,0),Vector2(36,34),
					{"power":45,"hitType":2,"slot":"训练低波"},"ground_wave",34)
				impact_audio.play_effect("dash")
			elif training_dummy==3 and trace_tick%75==1:input_taps[1-training_side]={"attack":true}
			for s in 2:
				if not input_taps[s].is_empty():training_inputs[s]="+".join(input_taps[s].keys())
		var super_side=-1
		var super_tier=0
		var stage5c=fighters[0].movement.get("stage5c",false)
		for s in 2:
			fighters[s].screen_top=screen_ceiling(fighters[s])
			var f=fighters[s]
			var cast_before=f.cast_serial
			var action_before=f.action
			f.update_input(fighters[1-s],input_hold[s],input_taps[s])
			if stage5c and f.cast_serial!=cast_before and Fighter.SUPER_QI_COST.has(f.action):
				var tier=2 if f.action=="超必杀" else 1
				if tier>super_tier:
					super_side=s
					super_tier=tier
			if training and s==training_side:trace_training_input(f,input_hold[s],input_taps[s],cast_before,action_before)
		taps=[{},{}]
		if super_side>=0:
			var caster=fighters[super_side]
			theater.trigger_super_freeze("p%d:%s"%[super_side+1,caster.profile_id],super_tier,caster.display_name)
			theater.set_freeze_focus(caster.x)
			impact_audio.play_effect("super_freeze","%d:%d:freeze"%[super_side,caster.cast_serial])
			advance_theater()
			return
		for f in fighters:f.begin_combat_tick()
		solve_pushbox(fighters[0],fighters[1],left_first)
		var facing_order=fighters[0].x<fighters[1].x
		if stage5c and check_stage5c_clash():
			advance_theater()
			return
		for s in 2:resolve_strike(fighters[s],fighters[1-s])
		for s in 2:fighters[s].advance(fighters[1-s])
		solve_pushbox(fighters[0],fighters[1],facing_order)
		for s in 2:
			effects(s)
			pull_tri_union(s)
			solve_pushbox(fighters[0],fighters[1],facing_order)
		advance_shots()
		solve_pushbox(fighters[0],fighters[1],facing_order)
		advance_allies()
		for s in 2:
			var f=fighters[s]
			f.revive()
			var threshold=float(f.profile.transform_rule.cpu_hp_threshold)
			if s==1 and mode==0 and not training and threshold>0 and f.hp<f.hp_max*threshold:
				f.transform_now()
				f.signal_fx.append(["cut","万解"])
			effects(s)
		solve_pushbox(fighters[0],fighters[1],facing_order)
		update_camera()
		advance_visuals(true)
		if training:
			time_left=current_time*60
			for f in fighters:
				if f.hp<=0:f.hp=f.hp_max
		elif time_left<=0 or fighters[0].hp<=0 or fighters[1].hp<=0:
			if arcade_match:finish_round()
			else:
				finish="平局" if fighters[0].hp==fighters[1].hp else fighters[0 if fighters[0].hp>fighters[1].hp else 1].profile.hud_theme.title+" 胜"
				go("result")
	queue_redraw()
func advance_theater():
	theater_state=theater.step_theater()
	update_camera()
	advance_visuals(false,true)
	queue_redraw()

func melee_clash_box(f) -> Rect2:
	if f.stun>0 or f.contact or f.impact_hold>0 or f.move.is_empty():return Rect2()
	var slot=str(f.move.get("slot",""))
	if slot not in MELEE_SLOTS:return Rect2()
	var hits: Array=f.move.get("hit_frames",[])
	var near=hits.any(func(frame):return absi(int(frame)-f.elapsed-1)<=theater.CLASH_WINDOW)
	if not near:return Rect2()
	if slot in Fighter.NORMAL_SLOTS:return normal_reach_box(f,slot)
	var reach=float(f.move.get("reach",122.0))
	var left=f.x+10.0 if f.face>0 else f.x-reach
	return Rect2(left,f.y-98.0,reach-10.0,78.0)

func melee_clash_active(f) -> bool:
	if f.action in Fighter.NORMAL_SLOTS:return normal_box(f).has_area()
	return f.move.get("hit_frames",[]).has(f.elapsed+1)

func melee_clash_in_sync(a,b) -> bool:
	var first_hits: Array=a.move.get("hit_frames",[])
	var second_hits: Array=b.move.get("hit_frames",[])
	for first in first_hits:
		var first_offset=int(first)-a.elapsed-1
		if absi(first_offset)>theater.CLASH_WINDOW:continue
		for second in second_hits:
			var second_offset=int(second)-b.elapsed-1
			if absi(second_offset)<=theater.CLASH_WINDOW and absi(first_offset-second_offset)<=theater.CLASH_WINDOW:
				return true
	return false

func projectile_clash_contact(a: Dictionary,b: Dictionary) -> bool:
	var a_extent:Vector2=a.get("extent",Vector2(10,10))
	var b_extent:Vector2=b.get("extent",Vector2(10,10))
	var extent=(a_extent+b_extent)*0.5
	var offset=Vector2(a.x-b.x,a.y-b.y)
	var delta=Vector2(a.v-b.v,a.vy-b.v)*0.5
	var bounds=Rect2(-extent,extent*2.0)
	if bounds.has_point(offset) or bounds.has_point(offset+delta):return true
	for edge in [[bounds.position,Vector2(bounds.end.x,bounds.position.y)],
		[Vector2(bounds.end.x,bounds.position.y),bounds.end],[bounds.end,Vector2(bounds.position.x,bounds.end.y)],
		[Vector2(bounds.position.x,bounds.end.y),bounds.position]]:
		if Geometry2D.segment_intersects_segment(offset,offset+delta,edge[0],edge[1])!=null:return true
	return false

func check_stage5c_clash() -> bool:
	var a=fighters[0]
	var b=fighters[1]
	if (melee_clash_active(a) or melee_clash_active(b)) and melee_clash_in_sync(a,b):
		var clash=theater.check_clash(a,b,melee_clash_box(a),melee_clash_box(b),false)
		if clash.clashed:
			for side in 2:
				var f=fighters[side]
				f.signal_fx.clear()
				f.play("站立" if f.y>=0.0 else "落")
				active_casts[side]={}
			commit_stage5c_clash(clash.point,"melee")
			return true
	for i in shots.size():
		var first: Dictionary=shots[i]
		if first.life<=0 or is_zero_approx(first.v) or first.assist:continue
		for j in range(i+1,shots.size()):
			var second: Dictionary=shots[j]
			if first.side==second.side or second.life<=0 or is_zero_approx(second.v) or second.assist:continue
			if not projectile_clash_contact(first,second):continue
			first.life=0
			second.life=0
			var point=Vector2((first.x+second.x)*0.5,(first.y+second.y)*0.5)
			recycle_expired(shots,shot_pool,false)
			commit_stage5c_clash(point,"projectile")
			return true
	return false

func commit_stage5c_clash(point: Vector2, kind: String):
	var direction=1 if fighters[0].x<=fighters[1].x else -1
	for f in fighters:
		f.x=clampf(f.x-direction*theater.CLASH_PUSHBACK,f.left_edge,f.right_edge)
		f.vx=0.0
		f.qi=minf(300.0,f.qi+theater.CLASH_QI)
		direction=-direction
	if plugins.vfx!=null and plugins.vfx.has_method("on_clash"):plugins.vfx.on_clash(point)
	add_stage5c_effect("E-vfx-clash-shockwave",point,Vector2(300,300),1,24)
	impact_audio.play_effect("clash")
	theater.trigger_clash(point)
	write_log("clash kind=%s freeze=%d"%[kind,theater.CLASH_FREEZE])

func add_stage5c_effect(id: String, point: Vector2, size: Vector2, face: int, life: int, side: int=-1):
	if stage5c_effects.size()>=48:stage5c_effects.pop_front()
	stage5c_effects.append({"id":id,"point":point,"size":size,"face":face,"age":0,"life":life,"side":side,
		"cast":fighters[side].cast_serial if side>=0 else -1})

func update_camera():
	return camera_rig.update_camera()

func normal_box(f):
	var slot=str(f.move.get("slot",""))
	if slot not in Fighter.NORMAL_SLOTS:return Rect2()
	if f.move.get("hit_frames",[]).is_empty():return Rect2()
	var step=int(f.move.hit_frames[0])
	if f.elapsed+1<step or f.elapsed+1>=step+4:return Rect2()
	return normal_reach_box(f,slot)

func normal_reach_box(f,slot):
	var reach=float(f.move.get("reach",f.movement.normal_ranges[int(slot.right(1))-1]))
	var x=f.x+10 if f.face>0 else f.x-reach
	return Rect2(x,f.y+float(f.move.get("normal_top",-96)),reach-10,float(f.move.get("normal_height",67)))

func torso_box(f):
	if f.action in ["击飞_倒","起身"] and f.invul>0:return Rect2()
	if f.action=="击飞_倒":return Rect2(f.x-36,f.y-37,72,34)
	if f.action.begins_with("防御") or f.action=="砍技1":return Rect2(f.x-27,f.y-80,54,61)
	if f.y<0:return Rect2(f.x-25,f.y-104,50,83)
	var height=float(f.profile.hud_theme.torso_height)
	return Rect2(f.x-27,f.y-height,54,height-16)

func solve_pushbox(a,b,was_left):
	if a.pass_through_frames>0 or b.pass_through_frames>0:return
	if absf(a.y-b.y)>=float(v5_rules.get("pushbox_height",125)):return
	var width=a.pushbox_half_width+b.pushbox_half_width
	var left=a if a.x<b.x or (is_equal_approx(a.x,b.x) and was_left) else b
	var right=b if left==a else a
	if right.x-left.x<width:
		var center=(left.x+right.x)*0.5
		left.x=center-width*0.5
		right.x=center+width*0.5
		if left.x<left.left_edge:
			left.x=left.left_edge
			right.x=left.x+width
		if right.x>right.right_edge:
			right.x=right.right_edge
			left.x=right.x-width
	minimum_spacing=minf(minimum_spacing,absf(a.x-b.x))

func strike_hit(a,b,hit):
	hit=hit.duplicate()
	hit.audio_cast=a.cast_serial
	hit.audio_segment="melee:%d"%a.elapsed
	if not hit.has("contact_point"):hit.contact_point=Vector2(lerpf(a.x,b.x,0.72),b.y-58)
	if not b.take_hit(a,hit):return false
	if b.clean_hit and not b.movement.get("stage5c",false) and minf(b.x-b.left_edge,b.right_edge-b.x)<12:
		a.vx=-a.face*4.5
		b.vx=0
	return true

func stage3b_geometry():
	var landmarks={}
	for key in ["fy-awakened-five","lg-fang-cast","lg-hammer"]:
		if pixel_motion.has("stage3b/"+key):landmarks[key]=stage3b_anchors.get(key,{})
	return JSON.stringify(landmarks).sha256_text()

func stage3b_event(name,fields):
	var event=fields.duplicate()
	event.merge({"event":name,"tick":trace_tick})
	if diagnostic_mode or replay_mode:stage3b_events.append(event)
	write_log("stage3b "+JSON.stringify(event))

func resolve_strike(a,b):
	if a.stun>0:return
	var slot=str(a.move.get("slot",""))
	if slot in Fighter.NORMAL_SLOTS:
		var strike=normal_box(a)
		if a.contact or not strike.has_area():return
		if not strike.intersects(torso_box(b)):
			if a.elapsed+1==int(a.move.hit_frames[0])+3:stage4b_normal_contact(a,"whiff")
			return
		var final_slot="砍6" if a.movement.get("stage5c",false) else "砍5"
		var finisher=slot==final_slot and a.normal_hits==(1<<(int(final_slot.right(1))-1))-1
		var hit={"power":a.move.damage,"hitType":a.move.hitType,"slot":slot,"finisher":finisher,"hurtType":int(finisher),
			"contact_point":strike.intersection(torso_box(b)).get_center(),"combo_peak":slot==final_slot}
		var before=a.parry_count+b.parry_count
		if strike_hit(a,b,hit):
			var parried=a.parry_count+b.parry_count>before
			stage4b_normal_contact(a,"parry" if parried else ("hit" if b.clean_hit else "guard"))
			if parried:a.contact=true
			elif b.clean_hit:
				write_log("normal slot=%s pose=%s attacker=%s target=%s atk=%s hurt=%s"%[slot,fighter_pose(a),Vector2(a.x,a.y),Vector2(b.x,b.y),strike,torso_box(b)])
				a.normal_hits|=1<<(int(slot.right(1))-1)
				if finisher:write_log("combo%s knockdown=true hurtType=1"%final_slot.right(1))
		elif a.elapsed+1==int(a.move.hit_frames[0])+3:
			stage4b_normal_contact(a,"whiff")
		return

	if a.stun>0 or not a.move.get("hit_frames",[]).is_empty() or a.action=="招2":return
	var attack={}
	for id in a.row().boxes:
		var original=a.rect(a.row().boxes[id])
		attack[id]=Rect2(original.position+Vector2(a.face*18,-58),original.size*Vector2(1.8,1.8))
	var hurt=torso_box(b)
	if not hurt.has_area():return
	for event in a.row().events:
		if event[0]=="setHitTarget":
			var pair=str(event[1]).split(",")
			if pair.size()==2:a.trigger_box=pair[0];a.strike_branch=pair[1]
	for key in attack:
		if not key.ends_with("atm") or a.used.has(key):continue
		if key==a.trigger_box and a.strike_branch!="" and attack[key].intersects(hurt):
			a.play(a.strike_branch)
			return
		var id=key.trim_suffix("atm")
		if a.data.defs.has(id) and attack[key].intersects(hurt):
			var hit=a.data.defs[id]
			if a.move.get("damage",0)>0:hit={"power":a.move.damage,"hitType":a.move.hitType,"slot":a.action}
			if strike_hit(a,b,hit):
				a.used[key]=true
func stage4b_normal_contact(f,result):
	f.normal_contact_kind=result
	if result!="whiff":f.normal_contact_age=f.elapsed+1
	if capture_contact_events:
		capture_contact_events.store_line("%d,%d,%s,%s,%d,%d,%s"%[
			trace_tick,fighters.find(f)+1,f.profile_id,f.action,f.cast_serial,f.elapsed+1,result])

func effects(side):
	var a=fighters[side]
	for e in a.signal_fx:
		match e[0]:
			"log":write_log(e[1])
			"strike":custom_strike(side,e[1],e[2])
			"counter":
				var skill=e[1]
				var opponent=fighters[1-side]
				var icon_id="C-"+a.profile_id+"-fx-su"
				var root=emitter(a,skill)
				var policy: Dictionary=a.profile.counter_policy
				if policy.followup=="bolt":
					cast_projectile(side,root,Vector2(a.face*40,0),Vector2(45,32),
						{"power":policy.followup_power,"hitType":2,"slot":"招2"},"profile_bolt",24,{"effect_id":icon_id})
				elif policy.followup=="area":
					var width=float(policy.followup_width)
					var box=Rect2(a.x-width*0.5,a.y-122,width,117)
					stage3c_impact(icon_id,a.profile.vfx_palette.atlas,9,box.get_center(),box.size,16,a.face)
					if box.intersects(torso_box(opponent)):
						strike_hit(a,opponent,{"power":policy.followup_power,"hitType":2,"slot":"招2"})
			"profile":
				profile_events.append([trace_tick,side,e[1]])
				active_casts[side]={}
				if cinematic.get("side",-1)==side:cinematic={}
				for effect in specials:
					if effect.get("bound_side",-1)==side:effect.life=effect.age
				write_log("profile side=%d id=%s"%[side,e[1]])
			"vfx_front":
				if e[1]=="blood_dash":
					add_front("vfx_common",4,2,e[2],e[3],Vector2(144,74),12,e[4])
				else:
					add_front("vfx_lg",9,1,e[2],e[3],Vector2(270,142),16,e[4])
			"notice":
				fx.append({"x":a.x,"y":a.y,"life":42,"note":e[1],"dir":a.face})
			"fy_cicada_phase2","lg_sanqi_phase3":
				var cicada=e[0]=="fy_cicada_phase2"
				if cicada and plugins.vfx!=null and plugins.vfx.has_method("on_awakening"):
					plugins.vfx.on_awakening(Vector2(a.x,a.y),a.face)
				var length=45 if cicada else 54
				var track="fy_phase2" if cicada else "lg_sanqi"
				phase_scene={"side":side,"age":0,"life":length,"cicada":cicada}
				cut_name=a.display_name
				cut_profile=a.profile_id
				cut_side=side
				cut_hero=a.hero
				cut=18
				freeze_ticks=maxi(freeze_ticks,length)
				impact_audio.play_bgm(track)
				impact_audio.play_voice(track,243 if cicada else 466)
				write_log(track)

			"air_step":spawn_pooled(specials,afterimage_pool,64,{"style":"air_step","x":e[1],"y":e[2],"face":e[3],"hero":a.hero,"age":0,"life":7})
			"interrupt":
				if cinematic.get("side",-1)==side and cinematic.get("cast",-1)==e[1]:cinematic={}
				if active_casts[side].get("cast",-1)==e[1]:active_casts[side]={}
				for effect in specials:
					if effect.get("bound_side",-1)==side and effect.get("bound_cast",-1)==e[1]:effect.life=effect.age
				write_log("interrupted side=%d slot=%s saved_qi=%.0f"%[side,e[2],e[3]])
			"wall_bounce":add_stage5c_effect("E-vfx-wall-bounce-crack",Vector2(e[1],e[2]-61),Vector2(180,260),e[3],24)
			"shunpo":
				var dash_pose=actor_pose(a)
				if plugins.vfx!=null:
					plugins.vfx.on_shunpo(a.profile_id,e[1],e[2],e[3],dash_pose)
			"afterimage":
				spawn_pooled(specials,afterimage_pool,64,{"style":"afterimage","x":e[1],"y":e[2],
					"face":e[3],"pose":actor_pose(a),"age":0,"life":6})
			"move":
				var sample=actor_pose(a)
				var normal=e[1] in Fighter.NORMAL_SLOTS
				var slot=str(e[1])
				if a.movement.get("stage5c",false) and slot in ["招1","招2","招3","背身","砍技1","砍技2"]:
					var sigil="E-vfx-fy-cast-sigil" if a.base_profile_id=="fy" else "E-vfx-lg-cast-draconic-aura"
					add_stage5c_effect(sigil,Vector2(a.x,0),Vector2(230,118),a.face,int(e[2].get("startup",16)),side)
				if slot in SKILL_SLOTS and e[2].get("style")!="hammer":notify_cast(side,slot,e[2])
				elif slot in MELEE_SLOTS:notify_melee(side,slot,e[2])
				if normal:
					a.display_name=stage4b_move_name(a,e[1])
					var swing="blade_swing" if a.movement.get("stage5c",false) else "sword_swing"
					impact_audio.play_effect(swing,"%d:%d:normal-swing"%[side,a.cast_serial])
				write_log("move side=%d profile=%s id=%s slot=%s qi=%.2f atlas=%s cell=%d"%[side,a.profile_id,e[2].get("move_id",e[1]),e[1],a.qi,sample.get("key","legacy"),sample.get("cell",-1)])
				if side==1 and mode==0:
					ai_record(e[1])
					if e[1]=="招3":ai_last_special=trace_tick
					if e[1]=="摔1":ai_last_throw=trace_tick
					if e[1].contains("必杀"):ai_previous_ult=trace_tick
				if e[1]=="瞬步":
					if plugins.vfx!=null and a.movement.get("stage5b",false) and not a.movement.get("stage5c",false):
						plugins.vfx.on_motion(a.profile_id,"瞬步",Vector2(a.x,a.y),a.face)
					impact_audio.play_effect("dash_whoosh" if a.movement.get("stage5c",false) else a.profile.vfx_palette.dash_sfx)
					if not a.movement.get("stage5a",false) and a.profile.vfx_palette.dash_style=="dragon_trail":
						add_front("vfx_common",4,2,a.x,a.y-45,Vector2(130,70),10,a.face)
					continue
				var budget=int(e[2].get("vfx_budget",0))
				if budget>0 and slot not in MELEE_SLOTS:
					cinematic={"move":e[2],"side":side,"age":0,"cast":a.cast_serial}
					active_casts[side]=cinematic
					impact_audio.play_effect(e[2].sfx[0])
				if e[2].get("style")=="anqisha":
					add_front("vfx_fy",0,1,a.x+a.face*36,a.y-96,Vector2(120,68),10,a.face)
				if e[2].get("style")=="wanjiao_zone":
					var target_x=fighters[1-side].x
					a.set_meta("wanjiao_x",target_x)
					specials.append({"style":"wanjiao_warn","x":target_x,"y":0,"age":0,"life":18,"bound_side":side,"bound_cast":a.cast_serial})
				if e[2].get("style")=="hammer":
					a.vy=-13
					a.y=minf(a.y,-0.001)
					a.vx=a.face*8
					var aim=hammer_ground_anchor(a).x+a.face*79
					var impact=Vector2(clampf(aim,a.left_edge,a.right_edge),0)
					a.set_meta("hammer_impact",impact)
					notify_cast(side,slot,e[2],{"target":impact})
				if e[2].get("style")=="palm_press" or e[2].get("behavior","") in ["tri_union","gate_crush","sky_zone","earth_sky"]:
					a.set_meta("profile_target",fighters[1-side].x)
					spawn_pooled(specials,afterimage_pool,64,{"style":"warn","x":fighters[1-side].x,"y":0,"age":0,
						"life":int(e[2].hit_frames[0]),"hero":a.hero,"face":a.face,"bound_side":side,"bound_cast":a.cast_serial})
				if e[2].get("style")=="pillar":
					var center=fighters[1-side].x
					for i in 4:
						var origin=center+([-76,82,42,0][i])
						a.set_meta("pillar_"+str(i),origin)
						spawn_pooled(specials,afterimage_pool,64,{"style":"warn","x":origin,"y":0,"age":0,"life":int(e[2].hit_frames[i]),"fx":"pillar","hero":1,"face":a.face,"bound_side":side,"bound_cast":a.cast_serial})
				if budget>0:
					
					write_log("vfx %s budget=%d"%[e[1],budget])
			"river_parry":
				if pixel_atlases.has("stage3a/river-parry-fx"):
					add_front("stage3a/river-parry-fx",4,4,a.x+a.face*21,a.y-65,Vector2(126,105),20,a.face)
			"motion":
				if a.movement.get("stage5c",false) and e[1] in ["sprint_start","sprint_stop","land"]:
					add_stage5c_effect("E-vfx-ground-dash-dust",Vector2(a.x-a.face*18,0),Vector2(155,83),a.face,16)
				if plugins.vfx!=null and plugins.vfx.has_method("on_motion") and a.movement.get("stage5b",false):
					plugins.vfx.on_motion(a.profile_id,e[1],Vector2(a.x,a.y),a.face)
				impact_audio.play_effect(e[1])
				if e[1]=="jump" or e[1]=="land":add_front("vfx_common",5,1,a.x,a.y-5,Vector2(76,47),10,a.face)
				if side==1 and mode==0 and e[1]=="jump":
					ai_previous_jump=trace_tick
					ai_record("跳")
			"assist":
				var assist_move=move_data.assist[e[1]]
				cinematic={"move":assist_move,"side":side,"age":0}
				impact_audio.play_effect(assist_move.sfx[0])
				if side==1 and mode==0:
					ai_record("助攻")
				allies.append({"side":side,"id":int(e[1]),"age":0,"x":a.x+a.face*26,"face":a.face,"blink":0})
				bursts.append({"x":a.x,"y":0,"side":side,"budget":32,"life":50,"age":0})
				write_log("assist "+str(move_data.assist[e[1]].name)+" budget=32")
			"cut":
				if a.movement.get("stage5c",false) and Fighter.SUPER_QI_COST.has(e[1]):continue
				freeze_ticks=maxi(freeze_ticks,18)
				impact_audio.play_effect("ult_charge")
				if a.move.get("style")!="five_swords":
					cut_name=a.display_name
					cut_profile=a.profile_id
					cut_side=side
					cut_hero=a.hero
					cut=18
					flash=3
			"projectile":
				release_events+=1
				var assist=false
				var id=str(e[1])
				if not assist and a.data.get("helpers",{}).has(id):
					var clip=a.data.helpers[id]
					var matrix=clip.get("placement",[1,1,0,0,0,0])
					var at=fighters[1-side].x if id in a.profile.summon_pool.enemy_placed else a.x+matrix[4]*a.face
					summons.append({"clip":clip,"frame":0,"side":side,"x":at,"y":a.y+matrix[5],"face":a.face,"used":{},"name":id})
					continue
				if not a.data.defs.has(id):
					id=a.profile.summon_pool.aliases.get(id,a.profile.summon_pool.default)
				var sword=a.action in a.profile.summon_pool.sword_slots and not assist
				var px=a.x+a.face*16
				if a.action in a.profile.summon_pool.enemy_slots:px=fighters[1-side].x
				var params=e[2] if e.size()>2 else {}
				var horizontal=params.get("x",10 if assist else 15)
				var vertical=params.get("y",0)
				var speed=horizontal.get("start",15) if horizontal is Dictionary else horizontal
				var fall=vertical.get("start",0) if vertical is Dictionary else vertical
				var shot={"x":px,"y":a.y-3,"v":a.face*float(speed),"vy":float(fall),"ax":horizontal.get("add",0) if horizontal is Dictionary else 0,"ay":vertical.get("add",0) if vertical is Dictionary else 0,"life":70,"side":side,"id":id,"assist":assist,"sword":sword,"hits":0}
				if a.movement.get("stage5a",false):
					var source_hit=a.data.defs.get(id,a.data.defs.get("k1",{})).duplicate()
					source_hit.merge({"slot":a.action,"move_id":a.move.get("move_id","")},true)
					shot["def"]=source_hit
				spawn_pooled(shots,shot_pool,96,shot)
			"hit":
				var tier=e[2]
				if e[1] in ["逆流","九龙","护印"]:status_frames[side][0]=50
				if e[1]=="破防":status_frames[side][1]=50
				if training:
					training_contact="%dP %s  %s  %.1f"%[side+1,"受击" if e[1]=="" else e[1],a.action,e[3]]
				var contact=e[4] if e.size()>4 else {}
				contact["tier"]=tier
				var response=plugins.hit_response(tier,e[1]=="防御",e[1] in ["逆流","九龙","护印"],contact,stage3b.feedback,legacy_replay_rules)
				freeze_ticks=maxi(freeze_ticks,response.freeze_ticks)
				shake=maxf(shake,response.shake)
				flash=maxi(flash,response.flash_ticks)
				flash_alpha=maxf(flash_alpha,response.flash_alpha)
				a.tint_frames=int(response.tint_frames)
				a.hit_shake_ticks=a.tint_frames+int(response.freeze_ticks) if response.hit_shake_target>0 else 0
				a.hit_shake_amp=float(response.hit_shake_target)
				slow_frames=maxi(slow_frames,response.slow_frames)
				var frame=2 if e[1] in ["逆流","九龙","护印","防御"] else (3 if e[1]=="破防" else int(tier[0]>=8))
				var point=contact.get("contact_point",Vector2(a.x,a.y-58))
				if a.movement.get("stage5c",false):
					if e[1]=="破防":
						add_stage5c_effect("E-vfx-guard-crush",point,Vector2(198,198),-a.face,26)
						impact_audio.play_effect("guard_crush")
					elif e[1]=="" and tier[0]>=8:
						a.impact_hold=maxi(a.impact_hold,2)
						impact_audio.play_effect("heavy_hit")
				notify_hit(side,e[1],contact,point,e[3])
				if stage4b_effect_ready("aftermath") and e[1]=="":
					stage4b_effect_event("aftermath",3,3,point,Vector2(145,145),-a.face,12,"target")
				elif pixel_atlases.has("stage3b/impact-common") and contact.has("contact_point"):
					var first=6 if e[1]=="防御" else (4 if tier[0]>=8 else (2 if tier[0]>=5 else 0))
					add_front("stage3b/impact-common",first,2,point.x,point.y,Vector2(76,57)+Vector2(8,6)*first,12,-a.face)
				else:add_front("vfx_common",frame,1,point.x,point.y,Vector2(104,89),12,-a.face)
				var effect=contact.get("contact_atlas","")
				if pixel_atlases.has(effect):
					var cell=int(contact.contact_cell)
					add_front(effect,cell,int(contact.get("contact_count",1)),point.x,point.y,Vector2(95,74),11,-a.face)
				if e[1]!="":fx.append({"x":a.x,"y":a.y,"life":18,"note":e[1],"dir":-a.face})
				write_log("hit side=%d damage=%.2f hitstop=%d shake=%d flash=%d stun=%d"%[side,e[3],response.freeze_ticks,response.shake,response.flash_ticks,a.stun])
				var id="parry" if e[1] in ["逆流","九龙","护印"] else ("guard" if e[1]=="防御" else {3:"hit_light",5:"hit_mid",8:"hit_heavy",12:"hit_launch",18:"hit_break",24:"hit_break"}.get(tier[0],"hit_heavy"))
				var identity=""
				if contact.has("audio_segment"):
					identity="%d:%d:%s:%s"%[1-side,contact.get("audio_cast",-1),str(contact.audio_segment),id]
				impact_audio.play_effect(id,identity)
				var palette: Dictionary=fighters[1-side].profile.vfx_palette
				if e[1]=="" and tier[0] in palette.get("hit_sfx_tiers",[]):
					impact_audio.play_effect(palette.hit_sfx,identity+":layer" if identity!="" else "")
				duck_frames=6
	a.signal_fx.clear()
func cast_payload(side,slot,move):
	var f=fighters[side]
	var origin=emitter(f,move)
	return {"tick":tick,"simulation_tick":trace_tick,"side":side,
		"cast":f.cast_serial,"profile_id":f.profile_id,"slot":slot,"move_id":str(move.get("move_id",slot)),
		"style":str(move.get("style","")),"behavior":str(move.get("behavior","")),
		"move":move.duplicate(true),"x":f.x,"y":f.y,"face":f.face,"origin":origin,
		"palm":origin,"startup":int(move.get("startup",1)),"active":int(move.get("active",4)),
		"recovery":int(move.get("recovery",4)),
		"target":Vector2(fighters[1-side].x,fighters[1-side].y),
		"palette":f.profile.vfx_palette.duplicate(true),"stage5b":f.movement.get("stage5b",false),
		"stage5c":f.movement.get("stage5c",false),"skip_freeze":f.movement.get("stage5c",false)}

func major_cast_rendered(caster,style):
	return caster.movement.get("stage5b",false) and plugins.vfx!=null and plugins.vfx.has_method("owns_major_cast") and plugins.vfx.owns_major_cast(style)

func notify_cast(side,slot,move,segment={}):
	if plugins.vfx==null or slot not in SKILL_SLOTS:return
	var payload=cast_payload(side,slot,move)
	payload.merge(segment,true)
	plugins.vfx.on_cast_start(payload)

func notify_melee(side,slot,move):
	if plugins.vfx==null or not plugins.vfx.has_method("on_melee_swing"):return
	var payload=cast_payload(side,slot,move)
	payload["melee_arc_kind"]=str(move.get("melee_arc_kind",""))
	plugins.vfx.on_melee_swing(payload)

func notify_hit(side,result,hit,point,damage):
	if plugins.vfx==null:return
	var target=fighters[side]
	var source=fighters[1-side]
	var data=hit.duplicate(true)
	data.merge({"tick":tick,"simulation_tick":trace_tick,"side":1-side,"target_side":side,
		"profile_id":source.profile_id,"target_profile_id":target.profile_id,"result":result,
		"slot":hit.get("slot",source.move.get("slot",source.action)),
		"move_id":hit.get("move_id",source.move.get("move_id","")),
		"contact_point":point,"position":point,"damage":damage,"face":source.face,"ko":target.hp<=0,
		"is_guard":result=="防御","is_parry":result in ["逆流","九龙","护印"],
		"combo_peak":bool(hit.get("combo_peak",false)),"stage5b":source.movement.get("stage5b",false),
		"target":Vector2(target.x,target.y),"palette":source.profile.vfx_palette.duplicate(true)})
	plugins.vfx.on_hit_confirm(data)

func draw_battle_effects(behind):
	return fallback_vfx.draw_battle_effects(behind)

func add_front(atlas,frame,count,x,y,size,life,face=1,opacity=1.0):
	var effect={"atlas":atlas,"frame":frame,"count":count,"x":x,"y":y,"size":size,"age":0,"life":life,"face":face,"opacity":opacity}
	front_vfx.append(effect)
	return effect

func cast_projectile(side,origin,velocity,extent,hit,kind,life,extra={}):
	projectile_serial+=1
	var owner=fighters[side]
	hit=hit.duplicate(true)
	hit["cast"]=extra.get("cast",owner.cast_serial)
	hit["profile_id"]=extra.get("profile_id",owner.profile_id)
	if legacy_replay_rules==0 and str(hit.get("slot",""))==owner.move.get("slot",""):
		for field in ["hitstun","blockstun"]:
			if owner.move.has(field) and not hit.has(field):hit[field]=owner.move[field]
	if release_log:
		var pose=cast_anchor_sample(owner)
		if pose.has("palm"):
			var foot=scr(owner.x,owner.y+22).round()
			var local=(pose_world_anchor(owner,pose,"palm")-Vector2(owner.x,owner.y))*projection_scale()
			var birth=scr(origin.x,origin.y+22)
			var drift=(foot+local).distance_to(birth)
			release_log.store_line("%d,%s,%s,%s,%d,%d,%.2f,%.3f"%[trace_tick,owner.profile_id,kind,pose.key,pose.cell,owner.face,zoom_factor,drift])
	var fields={"profile_id":hit.profile_id,"move_id":extra.get("move_id",owner.move.get("move_id","")),"serial":projectile_serial,"vfx_id":owner.move.get("vfx",""),"x":origin.x,"y":origin.y,"v":velocity.x,"vy":velocity.y,"extent":extent,"def":hit,"kind":kind,"life":life,"side":side,"id":"","assist":false,"sword":false,"hits":0,"ax":0,"ay":0,"age":0}
	fields.merge(extra,true)
	if legacy_replay_rules==0 and str(fields.move_id) in ["fy.u","fy2.u","lg.u","lg2.u","lg3.u"]:
		fields["u_atlas"]="stage4b/E-fx-%s-u"%owner.base_profile_id
	if owner.movement.get("stage5c",false) and str(fields.move_id).begins_with("fy") and hit.get("slot","")=="招1":
		fields["stage5c_trail"]=true
	if not legacy_stage3c and kind=="palm_press":fields["release_origin"]=origin
	spawn_pooled(shots,shot_pool,96,fields)
	release_events+=1

func advance_shots():
	for helper in summons:
		var owner=fighters[helper.side]
		var opponent=fighters[1-helper.side]
		var row=helper.clip.frames[helper.frame]
		var body=opponent.row().boxes.get("bdmn")
		for prior in helper.used.keys():
			if not row.boxes.has(prior):helper.used.erase(prior)
		for key in row.boxes:
			var id=key.trim_suffix("atm")
			if body==null or helper.used.has(key) or not owner.data.defs.has(id):continue
			var raw=row.boxes[key]
			var left=helper.x+(raw[0] if helper.face==1 else -raw[2])
			if Rect2(left,helper.y+raw[1],raw[2]-raw[0],raw[3]-raw[1]).intersects(opponent.rect(body)):
				if opponent.take_hit(owner,owner.data.defs[id]):helper.used[key]=true
		helper.frame+=1
	summons=summons.filter(func(h):return h.frame<h.clip.frames.size())
	for shot in shots:
		shot.life-=1
		shot.age=int(shot.get("age",0))+1
		var a=fighters[shot.side]
		var b=fighters[1-shot.side]
		if shot.assist:
			var guard_box=Rect2(shot.x-10,shot.y-18,20,35)
			for key in b.row().boxes:
				if key.ends_with("atm") and b.rect(b.row().boxes[key]).intersects(guard_box):
					shot.life=0
					spawn_pooled(fx,fx_pool,64,{"x":shot.x,"y":shot.y,"life":9,"note":"截援","dir":b.face})
					break
			if shot.life==0:continue
		var kind=shot.get("kind","")
		if kind=="boomerang_fang":
			if shot.age<=22:
				shot.vy=move_toward(shot.vy,clampf((b.y-84-shot.y)*0.16,-8,8),1.0)
			else:
				if shot.age==23:stage3b_event("fang_return",{"side":shot.side,"leg":2,"hp":b.hp})
				shot.v=move_toward(shot.v,clampf((a.x-shot.x)*0.42,-37,37),5.5)
				shot.vy=move_toward(shot.vy,clampf((a.y-84-shot.y)*0.28,-18,18),2.2)
				if shot.age>30 and absf(shot.x-a.x)<24 and absf(shot.y-a.y+84)<24:
					shot.life=0
					continue
		elif kind=="palm" and shot.get("track",false):
			shot.vy=move_toward(shot.vy,clampf((b.y-86-shot.y)*0.23,-25,25),2.0)
			shot.v=move_toward(shot.v,clampf((b.x-shot.x)*0.55,-28,28),3.1)
		var old=shot.x
		var old_y=shot.y
		shot.previous=Vector2(old,old_y)
		if shot.age>1 or not shot.has("release_origin"):
			shot.x+=shot.v*0.5
			shot.y+=shot.vy*0.5
		if kind=="ground_wave" and (shot.x<a.left_edge-18 or shot.x>a.right_edge+18):
			shot.life=0
			stage3b_event("hammer_wave_edge",{"side":shot.side,"x":shot.x})
			continue
		if shot.has("trail"):
			if shot.trail.size()>=8:shot.trail.pop_front()
			shot.trail.append(Vector2(old,old_y))
		if shot.ax!=0:shot.v=clampf(shot.v+signf(shot.v)*shot.ax*0.5,-30,30)
		shot.vy=clampf(shot.vy+shot.ay*0.5,-30,30)
		var hurt=torso_box(b)
		var extent=shot.get("extent",Vector2(10,10))
		var swept=Rect2(Vector2(minf(old,shot.x),minf(old_y,shot.y))-extent/2,Vector2(absf(old-shot.x),absf(old_y-shot.y))+extent)
		if not hurt.has_area() or not swept.intersects(hurt):continue
		var leg=2 if kind=="boomerang_fang" and shot.age>22 else 1
		if kind=="boomerang_fang" and shot.hits & leg:continue
		if kind=="sword_wave" and shot.get("wave_hits",{}).has(shot.side):continue
		var hit=shot.get("def",a.data.defs.get(shot.id,a.data.defs.get("k1",{})))
		if kind=="palm" and shot.get("cast",-1)==a.cast_serial and shot.profile_id==a.profile_id:
			hit=hit.duplicate()
			hit.power+=a.wuzhi_hit_stacks*22
		if shot.get("reflected",false):
			hit=hit.duplicate()
			hit["already_reflected"]=true
		var point=swept.intersection(hurt).get_center()
		hit=hit.duplicate()
		hit.audio_cast=shot.get("cast",shot.get("serial",-1))
		hit.audio_segment="shot:%s:%d:%d"%[str(shot.get("serial",shot.get("id","old"))),leg,shot.hits]
		if kind in ["boomerang_fang","ground_wave","sword_wave"] or (kind=="dragon_roar" and a.movement.get("stage5a",false)) or shot.has("sword_index") or shot.get("paint_kind","")=="boomerang_fang":
			hit=hit.duplicate()
			hit.contact_point=point
			if kind=="boomerang_fang" or shot.get("paint_kind","")=="boomerang_fang":
				hit.contact_atlas="stage3b/lg-fang-claw-fx"
				hit.contact_cell=6
			if shot.has("sword_index"):hit.combo_peak=shot.sword_index==4
		if not b.take_hit(a,hit,true):continue
		if b.reflected_projectile:
			if shot.has("sword_index"):record_sword(shot,"reflect")
			write_log("reflection original=%d reflector=%d cast=%d sword=%d"%[shot.side,1-shot.side,shot.get("cast",-1),shot.get("sword_index",-1)])
			shot["reflected"]=true
			shot.side=1-shot.side
			shot.v=-shot.v
			shot.vy=-shot.vy
			shot.def=hit
			shot.sword=false
			shot.paint_kind=shot.get("paint_kind",kind)
			shot.kind="reflected"
			shot.hits=0
			if shot.has("trail"):shot.trail.clear()
			shot.x+=signf(shot.v)*24
			if kind=="boomerang_fang":stage3b_event("fang_reflect",{"side":shot.side,"leg":leg,"hp":b.hp})
			continue
		if shot.has("sword_index"):
			record_sword(shot,"hit" if b.clean_hit else "guard")
			if shot.sword_index==4 and stage4b_effect_ready("sword"):
				stage4b_effect_event("sword",5,3,point,Vector2(193,128),a.face,15,"target")
			elif pixel_atlases.has("stage3a/five-swords-fx"):
				var last_sword=shot.sword_index==4
				add_front("stage3a/five-swords-fx",6 if last_sword else 3,1,point.x,point.y,Vector2(128,96) if last_sword else Vector2(76,58),15,a.face)
		if shot.get("reflected",false):
			write_log("reflection_contact owner=%d target=%d hp=%.2f result=%s"%[shot.side,1-shot.side,b.hp,"hit" if b.clean_hit else "guard"])
			if shot.get("paint_kind","")=="boomerang_fang":
				stage3b_event("fang_reflected_contact",{"side":shot.side,"leg":0,"hp":b.hp})
		if b.clean_hit:
			if shot.get("paint_kind",kind)=="palm_press":
				var atlas="stage4/palm-parts" if stage4_loaded.has("D11") else "stage3c/C-fy-fx-si"
				if a.movement.get("stage5b",false):
					if plugins.vfx!=null and plugins.vfx.has_method("on_ground_impact"):
						plugins.vfx.on_ground_impact(shot.get("origin_side",shot.side),shot.get("cast",-1),Vector2(point.x,0))
				elif stage4b_effect_ready("palm"):
					stage4b_effect_event("palm",5,3,point,Vector2(428,193),a.face,19,"target")
				elif pixel_atlases.has(atlas):
					var imprint=add_front(atlas,5,3,point.x,point.y,Vector2(428,193),19,a.face,0.87)
					imprint.fade=true
			if kind=="dragon_roar" and stage4b_effect_ready("roar"):
				stage4b_effect_event("roar",5,3,point,Vector2(281,156),a.face,17,"target")
			match kind:
				"anqisha":
					add_front("vfx_fy",2,2,b.x,b.y-83,Vector2(192,120),15,a.face)
					a.invul=maxi(a.invul,12)
					var landing=b.x+a.face*96
					if landing<a.left_edge or landing>a.right_edge:landing=b.x-a.face*96
					a.x=clampf(landing,a.left_edge,a.right_edge)
					a.face=1 if a.x<b.x else -1
					a.vx=0
					solve_pushbox(a,b,a.x<b.x)
				"palm":
					if shot.get("cast",-1)==a.cast_serial:a.wuzhi_hit_stacks+=1
				"dragon_roar":
					if shot.get("weakens",true):b.weakened=180
			if kind in ["palm_press","profile_bolt"] or shot.has("effect_id"):
				add_front("vfx_common",0,2,shot.x,shot.y,Vector2(134,95),12,1 if shot.v>=0 else -1)
		if kind=="palm_press" or shot.has("effect_id"):
			write_log("projectile serial=%d profile=%s move=%s result=%s"%[shot.serial,shot.profile_id,shot.move_id,"hit" if b.clean_hit else "guard"])
		if kind=="boomerang_fang":
			shot.hits|=leg
			stage3b_event("fang_contact",{"side":shot.side,"leg":leg,"hp":b.hp,"guard":not b.clean_hit})
			continue
		if kind=="ground_wave":stage3b_event("hammer_wave_contact",{"side":shot.side,"hp":b.hp,"guard":not b.clean_hit})
		if kind=="sword_wave":
			shot.wave_hits[shot.side]=true
			continue
		if shot.sword and shot.hits<2:
			shot.hits+=1
			shot.id=["zh1","zh2","zh3"][shot.hits]
			shot.x=b.x
			shot.v=a.face*0.35
		else:
			shot.life=0
	for shot in shots:
		if shot.life<=0 and shot.get("paint_kind",shot.get("kind",""))=="boomerang_fang":
			stage3b_event("fang_end",{"side":shot.side,"mask":shot.hits,"reflected":shot.get("reflected",false)})
			if pixel_atlases.has("stage3b/lg-fang-claw-fx"):
				add_front("stage3b/lg-fang-claw-fx",7,1,shot.x,shot.y,Vector2(82,61),9,1)
		if shot.life<=0 and shot.has("sword_index") and not shot.get("resolved",false):
			record_sword(shot,"miss")
			if pixel_atlases.has("stage3a/five-swords-fx"):
				add_front("stage3a/five-swords-fx",7,1,shot.x,shot.y,Vector2(88,64),12,1 if shot.v>=0 else -1)
	recycle_expired(shots,shot_pool,false)

func spawn_pooled(active,pool,limit,fields):
	if active.size()>=limit:return
	var record={} if pool.is_empty() else pool.pop_back()
	record.assign(fields)
	if fields.has("v") and fields.has("side"):
		record.life=int(record.life)*2
		record.age=0
	active.append(record)

func recycle_expired(active,pool,counts_up):
	for index in range(active.size()-1,-1,-1):
		var record=active[index]
		if (record.age>=record.life if counts_up else record.life<=0):
			active.remove_at(index)
			record.clear()
			pool.append(record)

func write_log(message):
	if combat_log:combat_log.store_line("%06d %s"%[trace_tick,message])
func advance_visuals(simulated=false, contact_frozen=false):
	var stage5c=not fighters.is_empty() and fighters[0].movement.get("stage5c",false)
	if plugins.vfx!=null and (not stage5c or not contact_frozen):plugins.vfx.step(tick)
	for visual in stage5c_effects:
		if visual.side<0 or not contact_frozen:visual.age+=1
	stage5c_effects=stage5c_effects.filter(func(visual):return visual.age<visual.life and (visual.side<0 or fighters[visual.side].cast_serial==visual.cast and fighters[visual.side].stun==0))
	for f in fighters:f.hit_shake_ticks=maxi(0,f.hit_shake_ticks-1)
	for e in front_vfx:
		if not contact_frozen and (simulated or not (e.atlas.begins_with("stage3a/") or e.atlas.begins_with("stage3b/"))):e.age+=1
	front_vfx=front_vfx.filter(func(e):return e.age<e.life)
	if not phase_scene.is_empty():
		phase_scene.age+=1
		if phase_scene.age>=phase_scene.life:phase_scene={}
	for e in fx:e.life-=1
	recycle_expired(fx,fx_pool,false)
	for e in bursts:e.age+=1
	bursts=bursts.filter(func(e):return e.age<e.life)
	for e in specials:e.age+=1
	recycle_expired(specials,afterimage_pool,true)
	if not contact_frozen:
		for f in fighters:f.tint_frames=maxi(0,f.tint_frames-1)
	for side in fighters.size():
		for index in 2:status_frames[side][index]=maxi(0,status_frames[side][index]-1)
		var hp=fighters[side].hp
		if hp<hp_sample[side]-1.0:
			hp_trails[side]=maxf(hp_trails[side],hp_sample[side])
			hp_wait[side]=20
		hp_sample[side]=hp
		if hp>=hp_trails[side]:
			hp_trails[side]=hp
			hp_wait[side]=0
		elif hp_wait[side]>0:hp_wait[side]-=1
		else:hp_trails[side]=move_toward(hp_trails[side],hp,12.0)
	camera_rig.decay_impact()
	for side in 2:
		var cast=active_casts[side]
		if cast.is_empty():continue
		if not stage5c or not contact_frozen:cast.age+=1
		if cast.age>=maxi(20,int(cast.move.frames)):active_casts[side]={}
	if not cinematic.is_empty() and cinematic.get("cast",-1)==-1:
		cinematic.age+=1
		if cinematic.age>=24:cinematic={}
	duck_frames=maxi(0,duck_frames-1)
	flash=maxi(0,flash-1)
	if flash==0:flash_alpha=0
	cut=maxi(0,cut-1)
func custom_strike(side,move,index):
	var a=fighters[side]
	var b=fighters[1-side]
	var power=move.damage
	var style=move.style
	if style=="backstep":
		if absf(a.x-b.x)>110:return
		if b.action=="防御" and b.face==-a.face:
			if strike_hit(a,b,{"power":power,"hitType":1,"slot":"背身"}):a.stun=48
		elif b.face!=a.backstep_origin_face:
			a.stun=4
			b.stun=4
			write_log("sj_turn stun=4/4")
		else:strike_hit(a,b,{"power":power,"hitType":6,"slot":"背身"})
		return
	var hit={"power":power,"hitType":move.hitType,"slot":move.slot,"move_id":move.get("move_id","")}
	if legacy_replay_rules==0:
		for field in ["hitstun","blockstun"]:
			if move.has(field):hit[field]=move[field]
	if style=="profile_action":
		profile_strike(side,move,index,hit)
		return
	if style=="palm_press":
		var palm=emitter(a,move)
		var height=125+index*21
		var velocity=Vector2(a.face*(27+index*3),0)
		if legacy_stage3c or not cast_anchor_sample(a).has("palm"):palm.y=a.y-76
		hit.hitType=2 if index<2 else 6
		cast_projectile(side,palm,velocity,Vector2(104,height),hit,"palm_press",35,{"effect_id":"C-fy-fx-si","stage":index,"trail":[],"origin_side":side})
		impact_audio.play_effect("ult_charge" if index==0 else "sword_fly")
		return
	var slot=str(move.slot)
	var stage3b_melee=slot in ["砍技1","砍技2","派生3","派生4"]
	if stage3b_melee or style in ["boomerang_fang","hammer"]:
		var event_key="stage3b:%s:%d:%d"%[slot,a.cast_serial,index]
		if a.used.has(event_key):return
		a.used[event_key]=true
		var pose=actor_pose(a)
		stage3b_event("strike",{"side":side,"hero":ids[a.hero],"slot":slot,"cast":a.cast_serial,
			"elapsed":a.elapsed,"index":index,"atlas":pose.get("key","legacy"),"cell":pose.get("cell",-1),"attacker_y":a.y,"target_y":b.y})
	var root=emitter(a,move)
	match style:
		"five_swords":
			var sample=actor_pose(a)
			stage3b_event("sword_release",{"side":side,"cast":a.cast_serial,"sword":index+1,"elapsed":a.elapsed,
				"atlas":sample.get("key","legacy"),"cell":sample.get("cell",-1),"origin":[root.x,root.y]})
			spawn_sword(side,root.x,root.y,a.face,index,move)
			return
		"anqisha":
			var speed=float(move.get("bolt_speed",20.0)) if a.movement.get("stage5c",false) else 43.0
			var life=85 if a.movement.get("stage5c",false) else 23
			cast_projectile(side,root,Vector2(a.face*speed,0),Vector2(34,26),hit,style,life)
			return
		"wanjiao_zone":
			var ox=float(a.get_meta("wanjiao_x",b.x))
			if not major_cast_rendered(a,style):
				for offset in [-61,0,61]:
					add_front("vfx_fy_ult",1,3,ox+offset,-134,Vector2(129,271),19,a.face,0.75)
			hit.launch=-16
			if Rect2(ox-119,-260,238,260).intersects(torso_box(b)):strike_hit(a,b,hit)
			return
		"sword_waves":
			if legacy_replay_rules==0:
				var height=113.0+index*41
				var origin=Vector2(root.x,a.y-height*0.48)
				hit.power+=index*25
				cast_projectile(side,origin,Vector2(a.face*(17+index*4),0),Vector2(72+index*15,height),
					hit,"sword_wave",46,{"stage":index,"wave_hits":{},"height":height,"trail":[]})
				return
			if index==0:
				var dragon=add_front("vfx_fy_ult",4,2,a.x-a.face*150,a.y-158,Vector2(355,174),40,a.face)
				dragon.sweep=true
			for wave in index+1:
				var height=113+index*41
				var origin=Vector2(root.x-a.face*wave*113,-height*0.48)
				var wave_hit=hit.duplicate()
				wave_hit.power+=index*25+wave*7
				cast_projectile(side,origin,Vector2(a.face*(17+index*4),0),Vector2(72,height),wave_hit,"sword_wave",46,{"wave_hits":{},"height":height,"frame":6+index%2})
			return
		"boomerang_fang":
			if index==0:
				cast_projectile(side,root,Vector2(a.face*35,0),Vector2(63,46),hit,style,35,{"trail":[]})
				stage3b_event("fang_release",{"side":side,"elapsed":a.elapsed,"origin":[root.x,root.y]})
			return
		"air_shear":
			a.vx=a.face*16
			a.vy=maxf(a.vy,7)
			cast_projectile(side,root,Vector2(a.face*22,19),Vector2(47,54),hit,style,26)
			return
		"dragon_roar_wave":
			cast_projectile(side,root,Vector2(a.face*24,0),Vector2(68,108),hit,"dragon_roar",38,{"effect_id":"C-lg-fx-wi","stage":index,"trail":[]})
			impact_audio.play_effect("sword_fly")
			return
		"dragon_gate":
			var gate_x=clampf(b.x-a.face*92,a.left_edge,a.right_edge)
			if absf(gate_x-b.x)<88:gate_x=clampf(b.x+a.face*92,a.left_edge,a.right_edge)
			for origin in [a.x,gate_x]:
				specials.append({"style":"dragon_gate","x":origin,"y":0,"age":0,"life":24})
			add_front("vfx_lg",6,1,(gate_x+b.x)*0.5,-78,Vector2(177,112),13,1 if gate_x<b.x else -1)
			if absf(b.y)<94:strike_hit(a,b,hit)
			return
		"pillar":
			var ox=float(a.get_meta("pillar_"+str(index),b.x))
			var width=[124,176,218,264][index]
			var height=[190,242,294,340][index]
			var visible_height=height*1.2
			var contact=Rect2(ox-width*0.5,-height,width,height).intersects(torso_box(b)) and strike_hit(a,b,hit)
			if not major_cast_rendered(a,style):
				if stage4b_effect_ready("pillar"):
					stage4b_effect_event("pillar",1,4,Vector2(ox,0),Vector2(width*1.14,visible_height),a.face,25,"ground")
					if contact:stage4b_effect_event("pillar",5,3,Vector2(ox,0),Vector2(width,visible_height*0.6),a.face,19,"ground")
				else:
					stage3c_impact("C-lg-fx-si","vfx_lg",11,Vector2(ox,-visible_height*0.5),Vector2(width*1.12,visible_height),28,a.face)
			impact_audio.play_effect("sword_fly")
			write_log("pillar stage=%d x=%.1f hit=%s hp=%.1f"%[index,ox,contact,b.hp])
			return
		"hammer":
			if index==0:
				a.y=0
				a.vy=0
				a.jumps_used=0
				a.air_dashes_used=0
				var strike_center=a.x+a.face*66
				var ground=hammer_ground_anchor(a)
				var impact_x=ground.x
				a.set_meta("hammer_impact",ground)
				if plugins.vfx!=null and plugins.vfx.has_method("on_ground_impact"):
					plugins.vfx.on_ground_impact(side,a.cast_serial,ground)
				if pixel_atlases.has("stage3b/hammer-ground-fx"):
					add_front("stage3b/hammer-ground-fx",1,2,impact_x,-38,Vector2(234,160),12,a.face)
					add_front("stage3b/hammer-ground-fx",6,2,impact_x,-17,Vector2(175,94),26,a.face,0.75)
				else:
					add_front("vfx_lg",4,1,impact_x,-65,Vector2(216,138),20,a.face,0.88)
					add_front("vfx_lg",5,1,impact_x,-38,Vector2(188,108),15,a.face)
				var impact=Rect2(strike_center-70,-110,140,110).intersection(torso_box(b))
				var contacted=false
				if impact.has_area():
					hit.contact_point=impact.get_center()
					contacted=strike_hit(a,b,hit)
				stage3b_event("hammer_impact",{"side":side,"elapsed":a.elapsed,"x":impact_x,"strike_center":strike_center,"hp":b.hp,"contact":contacted})
				hit=hit.duplicate()
				hit.erase("contact_point")
				hit.power=45
				hit.hitType=2
				for direction in [-1,1]:
					cast_projectile(side,Vector2(impact_x,-26),Vector2(direction*23,0),Vector2(36,34),hit,"ground_wave",30)
					stage3b_event("hammer_wave",{"side":side,"direction":direction,"x":impact_x})
			return
	if style=="air_dive":
		a.vx=a.face*16
		a.vy=maxf(a.vy,7)
		hit.dive=true
	if move.slot=="招3":
		hit.launch=-14
		if a.profile.combat_traits.soften_multihit and index<move.hit_frames.size()-1:hit.hitType=1
	if style in ["bolt","air_bolt","wave","dragon_wave"]:
		var speed=float(move.get("bolt_speed",20.0)) if a.movement.get("stage5c",false) else 15.0
		var life=85 if a.movement.get("stage5c",false) and move.slot=="招1" else 42
		cast_projectile(side,root,Vector2(a.face*speed,15 if style=="air_bolt" else 0),Vector2(18,44),hit,"",life)
		return
	var reach=122.0
	if style=="lunge":
		var before=a.x<b.x
		var stop=b.x-a.face*(a.pushbox_half_width+b.pushbox_half_width)
		var target=a.x+a.face*40
		if (b.x-a.x)*a.face>0:
			target=minf(target,stop) if a.face>0 else maxf(target,stop)
		a.x=clampf(target,a.left_edge,a.right_edge)
		solve_pushbox(a,b,before)
		reach=135
	elif style=="clone":
		var offset=[-65,0,65][index]
		spawn_pooled(specials,afterimage_pool,64,{"style":style,"x":a.x+offset,"y":a.y,"age":0,"life":90,"hero":0,"face":a.face})
		reach=380
	elif style=="storm":reach=380
	if stage3b_melee:
		var atlas=str(a.profile.vfx_palette.sweep_atlas)
		var rising=slot in ["砍技2","派生4"]
		if slot!="砍技1" and pixel_atlases.has(atlas):
			var sweep_cell=int(a.profile.vfx_palette.sweep_cells[int(rising)])
			add_front(atlas,sweep_cell,int(a.profile.vfx_palette.sweep_count),a.x+a.face*65,a.y-66,Vector2(156,110),9,a.face,0.75)
		var body=torso_box(b)
		hit.contact_point=Vector2(clampf(a.x+a.face*reach,body.position.x,body.end.x),clampf(a.y-72,body.position.y,body.end.y))
		hit.combo_peak=not slot.begins_with("派生") or index==1
		if a.profile.combat_traits.branch_afterimage and slot!="砍技1":
			hit.contact_atlas=atlas
			hit.contact_cell=6 if rising else 2
			hit.contact_count=2
		var result="miss"
		var parries=a.parry_count+b.parry_count
		if absf(a.x-b.x)<=reach and absf(a.y-b.y)<76 and strike_hit(a,b,hit):
			result="parry" if a.parry_count+b.parry_count>parries else ("hit" if b.clean_hit else "guard")
		stage3b_event("melee_result",{"side":side,"slot":slot,"cast":a.cast_serial,"elapsed":a.elapsed,"index":index,
			"result":result,"hp":b.hp,"y":b.y,"vy":b.vy,"stun":b.stun,"spacing":absf(a.x-b.x)})
		return
	if absf(a.x-b.x)<=reach and (style in ["clone","storm","pillar"] or absf(a.y-b.y)<76):
		if strike_hit(a,b,hit) and b.clean_hit and move.slot=="跳招":a.hp=minf(a.hp_max,a.hp+float(a.profile.combat_traits.air_skill_heal))
func advance_allies():
	for ally in allies:
		var move=move_data.assist[ally.id]
		var a=fighters[ally.side]
		var b=fighters[1-ally.side]
		if ally.age>=48 and ally.age<104:
			var box=Rect2(ally.x-15,-23,30,48)
			for key in b.row().boxes:
				if key.ends_with("atm") and b.rect(b.row().boxes[key]).intersects(box):ally.blink=4
		if ally.id==4 and move.hit_frames.has(ally.age):
			spawn_sword(ally.side,ally.x+ally.face*37,-86,ally.face,move.hit_frames.find(ally.age),move)
		elif move.hit_frames.has(ally.age) and absf(b.x-ally.x)<(320 if ally.id==0 else 160):
			if ally.id==2:
				b.x=move_toward(b.x,ally.x,40)
				b.space_lock=12
			b.take_hit(a,{"power":move.damage,"hitType":move.hitType,"slot":move.name})
		ally.age+=1
		ally.blink=maxi(0,ally.blink-1)
	allies=allies.filter(func(a):return a.age<124)
func record_sword(shot,event):
	var row=[shot.get("origin_side",shot.side),shot.cast,shot.sword_index+1,event,trace_tick,Vector2(shot.x,shot.y),shot.side]
	if diagnostic_mode or replay_mode:sword_events.append(row)
	write_log("wuzhi side=%d cast=%d sword=%d event=%s tick=%d world=%s owner=%d"%row)
	if event in ["hit","guard","miss"]:shot["resolved"]=true

func spawn_sword(side,x,y,direction,index,move):
	var player_cast=move.get("move_id","")=="fy2.si"
	var breaker=index==4
	var hit={"power":move.damage,"hitType":6 if breaker else 3,"slot":move.slot,"isBreakDef":breaker}
	var origin=Vector2(x,y)
	var extra={"track":breaker,"cast":fighters[side].cast_serial if player_cast else -1,"frame":10 if breaker else 8+index%2,"release_origin":origin,"profile_id":fighters[side].profile_id if player_cast else "assist","move_id":"fy2.si" if player_cast else "qin.si","effect_id":"C-fy2-fx-si" if player_cast else ""}
	if player_cast:
		extra.merge({"sword_index":index,"origin_side":side,"resolved":false,"trail":[]})
		var event=extra.duplicate()
		event.merge({"side":side,"x":x,"y":y})
		record_sword(event,"release")
		if breaker and not stage4b_effect_ready("sword") and pixel_atlases.has("stage3a/five-swords-fx"):
			var flourish=add_front("stage3a/five-swords-fx",4,1,x+direction*160,y,Vector2(608,124),15,direction,0.82)
			flourish.fade=true
	cast_projectile(side,origin,Vector2(direction*(29 if breaker else 22),(index-2)*0.65),Vector2(35,72) if breaker else Vector2(20,54),hit,"palm",40,extra)
	impact_audio.play_effect("sword_fly")

func txt(s,pos,size,color=PAPER,align=HORIZONTAL_ALIGNMENT_LEFT,width=-1,display=false):
	draw_string(titlefont if display else font,pos,str(s),align,width,size,color)
func tex(key,rect,color=Color.WHITE):
	var texture=legacy_picture(key)
	if texture!=null:draw_texture_rect(texture,rect,false,color)
func contain(key,center,height,dir=1,tint=Color.WHITE,width_mode=false):
	var texture=legacy_picture(key)
	if texture==null:return
	var w=height*texture.get_width()/float(texture.get_height())
	if width_mode:
		w=height
		height=w*texture.get_height()/float(texture.get_width())
	draw_set_transform(center,0,Vector2(dir,1))
	draw_texture_rect(texture,Rect2(-w/2,-height,w,height),false,tint)
	draw_set_transform(Vector2.ZERO)
func projection_scale():
	return camera_rig.projection_scale()

func scr(x,y):
	return camera_rig.scr(x,y)

func layer(key,ratio):
	var shift=fposmod((camera-400)*ratio,800)
	for start in [-shift,800-shift]:tex(key,Rect2(start,stage_data.ground-554.15,800,600))
func stage():
	var pan=clampf((camera-1005.6)*stage_data.parallax.palace,-85,85)
	if draw_stage_layers(stage_index,Rect2(0,0,800,600),camera,scr(camera,22).y,projection_scale()):pass
	elif pics.has("stage_"+stage_data.id):
		draw_stage_plate(stage_index,Rect2(-90-pan,-22,980,600))
	else:
		draw_stage_plate(stage_index,Rect2(-96-pan,-35,992,515))
		for key in ["rail","floor","edge"]:
			var ratio=stage_data.parallax[key]
			var shift=fposmod(camera*ratio,800.0)
			for start in [-shift,800-shift]:pixel_tex("fallback_"+key,Rect2(start,stage_data.ground-554.15,800,600),Color(0.93,0.87,0.96) if stage_index==1 else Color(1.14,1.12,1.06))
		draw_rect(Rect2(0,0,800,285),Color(0.01,0.015,0.03,0.23))
	if stage_motion:
		for j in 12:
			var x=fposmod(j*81+tick*0.23,800)
			var y=110+fposmod(j*31+tick*0.085,267)
			draw_rect(Rect2(x,y,2,1),Color(0.9,0.81,0.5,0.46))

func draw_stage_layers(index, destination, stage_camera, ground, projection=1.0):
	return camera_rig.draw_stage_layers(index,destination,stage_camera,ground,projection)

func fighter_pose(f):
	return pose.fighter_pose(f)

func pose_index(sequence, progress):
	return pose.pose_index(sequence,progress)

func five_swords_cell(elapsed):
	return pose.five_swords_cell(elapsed)

func stage3b_pose(f):
	return pose.stage3b_pose(f)

func legacy_actor_pose(f):
	return pose.legacy_actor_pose(f)

func actor_pose(f,victory=false):
	return pose.actor_pose(f,victory)

func pose_world_anchor(f,sample,key):
	return pose.pose_world_anchor(f,sample,key)

func simulation_actor_anchor(f,sample,key):
	return pose.simulation_actor_anchor(f,sample,key)

func hammer_ground_anchor(f):
	return pose.hammer_ground_anchor(f)

func fighter_pixel_scale(f,sample):
	return pose.fighter_pixel_scale(f,sample)

func pixel_pose(f,victory=false):
	return pose.pixel_pose(f,victory)

func draw_fighter(f):
	var winner=round_over_ticks>0 and round_over_ticks<20 and round_winner>=0 and fighters[round_winner]==f
	var sample=actor_pose(f,winner)
	if sample.is_empty():return
	var foot=scr(f.x,f.y+22)
	foot.y+=float(sample.get("stride_bob",0.0))*projection_scale()
	var tint=Color.WHITE
	var color=Color(f.profile.vfx_palette.tint)
	if f.hit_shake_ticks>0:foot.x+=f.hit_shake_amp*(1 if tick%2==0 else -1)
	if f.tint_frames>=2:tint=Color(1.65,1.65,1.65)
	elif f.tint_frames==1:tint=f.hit_color if f.hit_color!=Color.WHITE else color.lightened(0.36)
	if f.invul>0 and tick%4<2:tint=Color(1.45,1.45,1.4,0.82)
	var scale=float(sample.render_scale)
	draw_sample(sample,foot,f.face,scale,tint)
	var energy=0.5 if f.phase_frames>0 else (0.18 if f.profile_id in ["fy2","lg2","lg3"] else 0.0)
	var hit=clampf(float(f.tint_frames)/5.0,0.0,0.7)
	if not suppress_vfx and (energy>0.0 or hit>0.0):
		var size=sample.texture.get_size()
		var center=foot+(size*0.5-sample.foot)*scale*projection_scale()*Vector2(f.face,1)
		battle_shaders.fighter(sample.texture,center,size*scale*projection_scale(),f.face,color,energy,hit)

func draw_sample(sample,foot,face,world_scale,tint):
	var texture=sample.texture
	var scale=world_scale*projection_scale()
	var rect=Rect2(-sample.foot*scale,texture.get_size()*scale)
	draw_set_transform(foot.round(),float(sample.get("lean",0.0))*face,Vector2(face,1))
	draw_texture_rect(texture,rect,false,tint)
	draw_set_transform(Vector2.ZERO)

func draw_collision_boxes(f):
	var foot=scr(f.x,f.y+22)
	draw_cross(foot,GOLD)
	var sample=actor_pose(f)
	if sample.has("palm"):
		var palm=pose_world_anchor(f,sample,"palm")
		var pixel=scr(palm.x,palm.y+22)
		draw_cross(pixel,Color.YELLOW)
		draw_line(pixel,pixel+Vector2(43*f.face,0),Color(1,0.83,0.31,0.55),1.0)
	if sample.has("ground"):
		var ground=pose_world_anchor(f,sample,"ground")
		draw_cross(scr(ground.x,ground.y+22),Color.YELLOW)
		var impact=f.get_meta("hammer_impact",ground)
		draw_cross(scr(impact.x,impact.y+22),Color.CYAN)
		var strike_x=f.x+f.face*66
		draw_rect(Rect2(scr(strike_x-70,-88),Vector2(140,110)*zoom_factor),RED,false,1)
	if f.profile.hud_theme.gauge_type=="river":
		for shot in shots:
			if shot.has("sword_index") and shot.age<=3 and shot.origin_side==fighters.find(f):
				draw_cross(scr(shot.release_origin.x,shot.release_origin.y+22),Color.CYAN)
	var side=fighters.find(f)
	var name=sample.key.get_file()+"/"+str(sample.cell)+" @"+str(sample.foot) if not sample.is_empty() else "S2 / Stage 1"
	txt("%s  %s  F%d  %s"%[ids[f.hero],f.action,f.elapsed,name],Vector2(20+side*400,156),11,JADE)
	for pair in [[torso_box(f),JADE],[normal_box(f),RED]]:
		var rect=pair[0]
		if rect.has_area():
			draw_rect(Rect2(scr(rect.position.x,rect.position.y+22),rect.size*projection_scale()),pair[1],false,1)
	for shot in shots:
		if shot.side!=side or not shot.has("extent"):continue
		var center=Vector2(shot.x,shot.y+22)
		draw_rect(Rect2(scr(center.x-shot.extent.x/2,center.y-shot.extent.y/2),shot.extent*zoom_factor),Color.CYAN,false,1)
		if shot.has("release_origin") and shot.age<=3:
			draw_cross(scr(shot.release_origin.x,shot.release_origin.y+22),Color.CYAN)

func draw_cross(point,color):
	draw_line(point-Vector2(5,0),point+Vector2(5,0),color)
	draw_line(point-Vector2(0,5),point+Vector2(0,5),color)

func bar(x,y,w,h,ratio,col,reverse=false):
	draw_rect(Rect2(x,y,w,h),Color("#14221f"))
	var width=clampf(ratio,0,1)*(w-4)
	draw_rect(Rect2(x+2+(w-4-width if reverse else 0),y+2,width,h-4),col)
	draw_rect(Rect2(x,y,w,h),Color("#a99e77"),false,1)
func draw_pixel_frame(atlas,frame,pos,size,face=1,angle=0.0,tint=Color.WHITE):
	return fallback_vfx.draw_pixel_frame(atlas,frame,pos,size,face,angle,tint)

func stage4b_effect_ready(name):
	return fallback_vfx.stage4b_effect_ready(name)

func stage4b_effect_event(name,cell,count,position,span,face,life,marker):
	return fallback_vfx.stage4b_effect_event(name,cell,count,position,span,face,life,marker)

func draw_phase_scene():
	return fallback_vfx.draw_phase_scene()

func draw_cutin():
	return fallback_vfx.draw_cutin()

func slanted_hp(x,y,width,height,current,delayed,color,reverse):
	var direction=-1.0 if reverse else 1.0
	var start=x+width if reverse else x
	for fill in [[1.0,Color("#0b1617"),0.0],[clampf(delayed,0,1),Color("#efd4ba"),2.0],[clampf(current,0,1),color,2.0]]:
		var inset=float(fill[2])
		var length=maxf(0.0,(width-18-2*inset)*fill[0])
		if length<=0:continue
		var edge=start+direction*inset
		var top=y+inset
		var bottom=y+height-inset
		var end=edge+direction*length
		draw_colored_polygon(PackedVector2Array([Vector2(edge,top),Vector2(end+direction*14,top),Vector2(end,bottom),Vector2(edge,bottom)]),fill[1])

func battle():
	if stage4_mask:
		draw_rect(Rect2(0,0,800,600),Color.BLACK)
		draw_battle_effects(true)
		draw_battle_effects(false)
		return
	stage()
	var super_freeze=int(theater_state.get("tier",0))>0
	if not super_freeze and not suppress_dimming and cut>0 and not suppress_vfx:
		draw_rect(Rect2(0,0,800,600),Color(0.01,0.02,0.026,0.22*clampf(cut/5.0,0,1)))
	draw_battle_effects(true)
	for ally in allies:
		var frames=pixel_motion.get("stage2-assists",pixel_motion.get("assist_sheets",[]))
		if frames.is_empty():continue
		var phase=0 if ally.age<22 else (1 if ally.age<46 else (2 if ally.age<91 else 3))
		var base=scr(ally.x,22).round()
		var size=Vector2(145,127)*zoom_factor
		draw_set_transform(base,0,Vector2(ally.face,1))
		draw_texture_rect(frames[mini(2,int(ally.id)/2)*4+phase],Rect2(-size.x*0.5,-size.y*0.95,size.x,size.y),false,Color(1.6,1.6,1.6) if ally.blink>0 else Color.WHITE)
		draw_set_transform(Vector2.ZERO)
	if not hide_fighters:
		for f in fighters:draw_fighter(f)
	draw_battle_effects(false)
	if round_config.boxes or (training and training_diagnostics):
		for f in fighters:draw_collision_boxes(f)
	if not suppress_vfx:
		if flash>0 and not suppress_dimming:draw_rect(Rect2(0,0,800,600),Color(1,0.95,0.8,flash_alpha))
		draw_phase_scene()
		if super_freeze:
			var viewport=Rect2(0,0,800,600)
			theater.draw_front(self,viewport,titlefont,not suppress_banner,not suppress_skill_text)
			if not suppress_banner and plugins.vfx!=null:
				plugins.vfx.draw_super_portrait(self,viewport,theater_state,pixel_atlases)
		else:draw_cutin()
		var cast={}
		for candidate in active_casts:
			if not candidate.is_empty() and candidate.move.slot in ["必杀","上必杀","超必杀","空中必杀","万解"] and (cast.is_empty() or candidate.age<cast.age):
				cast=candidate
		if cast.is_empty() and cinematic.get("cast",-1)==-1:cast=cinematic
		if not cast.is_empty():draw_cinematic(cast)
	if not suppress_hud:fight_hud()

func hud_fill(rect,ratio,color,mirror=false):
	var full=rect.size.x*clampf(ratio,0,1)
	draw_rect(Rect2(rect.position+Vector2(rect.size.x-full if mirror else 0,0),Vector2(full,rect.size.y)),color)

func score_emblem(center,lit):
	var key="faces/score_on" if lit else "faces/score_off"
	if pics.has(key):
		pixel_tex(key,Rect2(center-Vector2(8,8),Vector2(16,16)))
		return
	var points=PackedVector2Array([center+Vector2(0,-7),center+Vector2(8,0),center+Vector2(0,7),center+Vector2(-8,0)])
	draw_colored_polygon(points,Color("#a34226") if lit else Color("#222029"))
	var border=PackedVector2Array([points[0],points[1],points[2],points[3],points[0]])
	draw_polyline(border,GOLD if lit else Color("#6b5b52"),2)
	if lit:
		draw_line(center+Vector2(-2,0),center+Vector2(2,0),Color("#ffe3a5"),2)
		draw_line(center+Vector2(0,-2),center+Vector2(0,2),Color("#ffe3a5"),2)

func round_banner(label,detail=""):
	draw_rect(Rect2(0,203,800,132),Color(0.04,0.025,0.027,0.82))
	draw_line(Vector2(0,206),Vector2(800,206),Color("#8c6442"),2)
	draw_line(Vector2(0,331),Vector2(800,331),Color("#8c6442"),2)
	titlefont.draw_string_outline(get_canvas_item(),Vector2(0,280),label,HORIZONTAL_ALIGNMENT_CENTER,800,58,5,Color("#391716"))
	txt(label,Vector2(0,280),58,GOLD,HORIZONTAL_ALIGNMENT_CENTER,800,true)
	if detail!="":txt(detail,Vector2(0,311),16,PAPER,HORIZONTAL_ALIGNMENT_CENTER,800)

func fight_hud():
	draw_rect(Rect2(0,0,800,94),Color(0.055,0.044,0.052,0.93))
	draw_rect(Rect2(0,550,800,50),Color(0.045,0.038,0.050,0.92))
	for side in 2:
		var f=fighters[side]
		var mirror=side==1
		var col=Color("#b9443d") if side==0 else Color("#a782c6")
		var align=HORIZONTAL_ALIGNMENT_RIGHT if mirror else HORIZONTAL_ALIGNMENT_LEFT
		var hp_x=448 if mirror else 66
		var hp_rect=Rect2(hp_x,28,284,16)
		slanted_hp(hp_rect.position.x,hp_rect.position.y,hp_rect.size.x,hp_rect.size.y,f.hp/f.hp_max,hp_trails[side]/f.hp_max,col,mirror)
		var frame=Rect2(445 if mirror else 11,16,344,43)
		pixel_tex("ui/hp_frame",frame,Color.WHITE,mirror)
		var portrait=mugshot(ids[f.hero])
		if pics.has(f.profile.hud_theme.portrait):portrait=f.profile.hud_theme.portrait
		pixel_tex(portrait,Rect2(750 if mirror else 19,23,32,30))
		var marker="" if status_frames[side][0]==0 else "parry"
		if status_frames[side][1]>0:marker="break"
		elif f.lg_exhausted or f.lg_berserk in range(1,61):marker="expiry"
		stage4_marker(f.profile_id,Vector2(767 if mirror else 35,61),21)
		if marker!="":stage4_marker(marker,Vector2(767 if mirror else 35,84),21)
		txt(f.profile.hud_theme.title,Vector2(453 if mirror else 68,20),16,PAPER,align,279,true)
		if f.movement.get("stage5c",false):
			var guard=Rect2(453 if mirror else 68,51,278,3)
			draw_rect(guard,Color("#273e38"))
			hud_fill(guard,f.guard_meter/100.0,JADE,mirror)
		var stamina=Rect2(453 if mirror else 68,58,278,5)
		draw_rect(stamina,Color("#3f3326"))
		hud_fill(stamina,f.stamina/100,GOLD,mirror)
		if f.profile.hud_theme.gauge_type=="river":
			var river=Rect2(596 if mirror else 68,70,135,13)
			var hue=Color("#a9505a") if f.river_sealed else Color("#6ebbe0")
			hud_fill(Rect2(river.position+Vector2(22,4),Vector2(92,5)),f.river_water/f.RIVER_MAX,hue,mirror)
			pixel_tex("ui/river_frame",river,Color.WHITE,mirror)
			var state=f.river_parry_state()
			var label="逆流河水" if state=="" else "逆流·"+state
			if f.river_sealed:label+=" / 封" if state!="" else "·封"
			if state=="可弹反":hue=Color("#b4e7ff")
			txt(label,Vector2(479 if mirror else 208,81),12,hue,align,112)
		elif f.lg_phase>=2:
			var label="寿尽" if f.lg_exhausted else ("三气归来 %.1fs"%(f.lg_berserk/60.0) if f.lg_phase==3 else "龙御上宾")
			txt(label,Vector2(451 if mirror else 68,81),13,RED if f.lg_berserk in range(1,61) else GOLD,align,280)
		for i in 2:
			var x=454+i*19 if mirror else 346-i*19
			score_emblem(Vector2(x,79),arcade_match and round_wins[side]>i)
		var qi_x=566 if mirror else 39
		for j in 3:
			var opening=[31,76,121][j]
			var inside=Rect2(qi_x+(195-opening-40 if mirror else opening),565,40,13)
			hud_fill(inside,(f.qi-j*100)/100,col.lightened(0.18),mirror)
		pixel_tex("ui/qi_frame",Rect2(qi_x,560,195,23),Color.WHITE,mirror)
		txt("气 %d"%f.qi,Vector2(493 if mirror else 244,577),17,PAPER)
		var assist=Rect2(752 if mirror else 8,555,40,39)
		pixel_tex("ui/assist_hex",assist)
		pixel_tex(mugshot(ASSIST_IDS[f.assist]),Rect2(assist.position+Vector2(9,7),Vector2(22,23)))
		hud_fill(Rect2(qi_x+11,589,173,3),f.support/100,JADE,mirror)
		var notification_offset=24 if training and mirror else 0
		if f.notice_ticks>0:txt(f.notice,Vector2(438 if mirror else 21,120+notification_offset),15,GOLD,align,341)
		if f.combo>=2:txt("%d 连击"%f.combo,Vector2(450 if mirror else 21,146+notification_offset),24,col,align,329,true)
		var has_cinematic=int(theater_state.get("tier",0))>0 or cut>0 or active_casts.any(func(c):return not c.is_empty() and c.age<25 and c.move.slot in ["必杀","上必杀","超必杀","空中必杀","万解"])
		if f.banner>0 and f.notice_ticks==0 and not has_cinematic and f.river_parry_state()=="":
			txt(f.display_name,Vector2(450 if mirror else 21,116+notification_offset),14,PAPER,align,329,true)
	pixel_tex("ui/timer_frame",Rect2(340,15,120,39))
	txt(str(ceili(time_left/60.0)),Vector2(340,44),26,RED if time_left<=600 else GOLD,HORIZONTAL_ALIGNMENT_CENTER,120)
	txt("回放 · Esc 退出" if replay_mode else "暂停 Ⅱ",Vector2(340,73),12,PAPER,HORIZONTAL_ALIGNMENT_CENTER,120)
	if training:draw_training_panel()
	if view=="fight" and round_intro_ticks>0:
		var label=["第 一 局","第 二 局","决 胜 局"][mini(2,round_index-1)]
		if round_intro_ticks<=30:label="开 战 ！"
		round_banner(label,stage_data.name if round_intro_ticks>30 else "")
	elif view=="fight" and round_over_ticks>0:
		var label="时间到" if round_timeout else "KO"
		round_banner(label,"平局" if round_winner<0 else fighters[round_winner].profile.hud_theme.title+" 取得胜点")



func cast_anchor_sample(caster):
	if legacy_stage4_geometry:return legacy_actor_pose(caster)
	var sample=actor_pose(caster)
	var asset=str(sample.get("key","")).get_file()
	if not sample.has("palm") and (asset.ends_with("-body") or asset.ends_with("-run") or asset.ends_with("-move-trans")):
		return pose.actor_pose(caster,false,false)
	return sample

func emitter(caster,move):
	var sample=cast_anchor_sample(caster)
	if sample.has("palm"):return simulation_actor_anchor(caster,sample,"palm")
	if move.get("move_id")=="fy2.si":
		# The fallback offset follows the same stance timing while the A08 landmarks are pending.
		var palms=[[29,-59],[40,-63],[-12,-102],[-3,-114],[0,-115],[49,-95],[-16,-101],[27,-55]]
		var palm=palms[five_swords_cell(maxi(0,caster.elapsed-1))]
		return Vector2(caster.x+palm[0]*caster.face,caster.y+palm[1])
	var anchors=move.get("emitter_positions",[[32,-88],[43,-95],[55,-90]])
	match move.get("emitter_anchor","right_hand"):
		"overhead_fist":anchors=[[22,-132],[36,-144],[53,-101]]
		"body_aura":anchors=[[0,-74],[0,-74],[0,-74]]
		"front_ground":anchors=[[48,-8],[71,-8],[93,-8]]
	var moment=0 if caster.elapsed<int(move.get("startup",8)) else (2 if caster.elapsed>=int(move.get("startup",8))+int(move.get("active",8)) else 1)
	var local=anchors[moment]
	return Vector2(caster.x+float(local[0])*caster.face,caster.y+float(local[1]))

func draw_cinematic(cast):
	return fallback_vfx.draw_cinematic(cast)

func ui_panel(rect,asset="ui/modal"):
	draw_rect(rect,Color("#18141d"))
	draw_rect(rect,Color("#503a36"),false,2)
	draw_rect(rect.grow(-5),Color("#835d43"),false,1)
	if pics.has(asset):pixel_tex(asset,rect)

func ui_button(rect,label,active,size=17):
	draw_rect(rect.grow(-3),Color("#3f211f") if active else Color("#24212a"))
	if not stage4_frame(rect,"focus" if active else "panel"):
		pixel_tex("ui/btn_hover" if active else "ui/btn_normal",rect)
	if active:draw_rect(rect.grow(2),Color("#e9b76c"),false,1)
	var font_size=fit_label(label,size,rect.size.x-14)
	txt(label,rect.position+Vector2(0,rect.size.y*0.5+font_size*0.35),font_size,PAPER,HORIZONTAL_ALIGNMENT_CENTER,rect.size.x)

func fit_label(label,size,width):
	var font_size=int(size)
	while font_size>10 and font.get_string_size(label,HORIZONTAL_ALIGNMENT_LEFT,-1,font_size).x>width:
		font_size-=1
	return font_size

func face_badge(id,rect,active=false):
	draw_rect(rect,Color("#29212b"))
	draw_rect(rect,Color("#bd8455") if active else Color("#554449"),false,2)
	var key=mugshot(id)
	if pics.has(key):pixel_tex(key,rect.grow(-4))
	else:txt("?" if id=="random" else "·",rect.position+Vector2(0,rect.size.y*0.72),31,GOLD,HORIZONTAL_ALIGNMENT_CENTER,rect.size.x,true)

func select_portrait(side):
	var id=select_heroes[side]
	var x=24 if side==0 else 561
	var rect=Rect2(x,123,215,325)
	ui_panel(rect,"ui/select_left" if side==0 else "ui/select_right")
	var on=side==selected_slot
	var tint=Color("#d0a15d") if on else Color("#7e665c")
	draw_line(Vector2(x+14,155),Vector2(x+201,155),tint,2)
	txt("1P" if side==0 else ("CPU" if mode==0 else "2P"),Vector2(x+14,148),16,tint)
	if id==2:
		txt("?",Vector2(x,326),105,tint,HORIZONTAL_ALIGNMENT_CENTER,215,true)
		txt("随机选人",Vector2(x,395),28,PAPER,HORIZONTAL_ALIGNMENT_CENTER,215,true)
		return
	var key=profile_select(ids[id])
	contain(key if pics.has(key) else "stand_"+ids[id],Vector2(x+108,363),208,1 if side==0 else -1)
	draw_rect(Rect2(x+8,369,199,69),Color(0.08,0.055,0.08,0.92))
	txt(TITLES[id],Vector2(x+14,391),24,PAPER,HORIZONTAL_ALIGNMENT_LEFT,-1,true)
	txt(["万我 · 魔道","气道 · 天庭"][id],Vector2(x+15,412),13,GOLD)
	txt(["春秋蝉复生 · 逆流河攒水","四眼免控 · 三气归来"][id],Vector2(x+15,431),12,PAPER)

func select_shell():
	draw_stage_plate(0,Rect2(0,0,800,600))
	draw_rect(Rect2(0,0,800,600),Color(0.05,0.039,0.06,0.92))
	txt("选择出战蛊仙",Vector2(0,64),39,PAPER,HORIZONTAL_ALIGNMENT_CENTER,800,true)
	txt("训练模式" if training else ("人机对决" if mode==0 else "同屏双人"),Vector2(0,96),14,GOLD,HORIZONTAL_ALIGNMENT_CENTER,800)
	select_portrait(0)
	select_portrait(1)
	txt("出战角色",Vector2(0,118),12,GOLD,HORIZONTAL_ALIGNMENT_CENTER,800)
	for side in 2:
		var x=175 if side==0 else 568
		var assist=ASSIST_NAMES[supports[side]]
		txt(assist,Vector2(x-33,467),13,GOLD,HORIZONTAL_ALIGNMENT_CENTER,90)
	for px in [250,531]:
		var reserve=Rect2(px,218,19,19)
		draw_rect(reserve,Color("#211a24"))
		draw_rect(reserve,Color("#40323c"),false)
		pixel_tex("faces/locked",reserve)
	txt("选择援护",Vector2(0,250),13,GOLD,HORIZONTAL_ALIGNMENT_CENTER,800)
	txt("战斗舞台",Vector2(0,447),12,GOLD,HORIZONTAL_ALIGNMENT_CENTER,800)
	ui_panel(Rect2(305,454,190,75),"ui/stage_picker")
	if selected_stage<2:
		draw_stage_plate(selected_stage,Rect2(311,459,178,43))
		draw_rect(Rect2(311,459,178,43),Color(0.05,0.02,0.06,0.17))
	else:txt("?",Vector2(305,487),24,GOLD,HORIZONTAL_ALIGNMENT_CENTER,190,true)
	txt(STAGE_NAMES[selected_stage],Vector2(305,518),13,PAPER,HORIZONTAL_ALIGNMENT_CENTER,190)

func draw_select_item(m,active):
	var rect=m[1]
	var code=str(m[2])
	var index=int(code.right(1))
	if code.begins_with("pick"):
		var chosen_here=select_heroes[selected_slot]==index
		var slot_asset="ui/select_slot"
		if chosen_here:slot_asset="ui/select_p1" if selected_slot==0 else "ui/select_p2"
		face_badge(ids[index] if index<2 else "random",rect.grow(-4),active or chosen_here)
		pixel_tex(slot_asset,rect)
		var left=select_heroes[0]==index
		var right=select_heroes[1]==index
		draw_rect(Rect2(rect.position+Vector2(5,5),Vector2(29,14)),Color("#241c26"))
		txt(["2+","3+","?"][index],rect.position+Vector2(9,16),11,GOLD)
		if left or right:
			var marker=("1P" if left else "")+(" · " if left and right else "")+(("CPU" if mode==0 else "2P") if right else "")
			draw_rect(Rect2(rect.position+Vector2(4,63),Vector2(76,15)),Color("#281b23"))
			txt(marker,rect.position+Vector2(0,74),10,GOLD,HORIZONTAL_ALIGNMENT_CENTER,rect.size.x)
		txt(m[0],rect.position+Vector2(0,104),14,PAPER,HORIZONTAL_ALIGNMENT_CENTER,rect.size.x)
	elif code.begins_with("assist"):
		var chosen_here=supports[selected_slot]==index
		var badge=Rect2(rect.position+Vector2(18,0),Vector2(56,53))
		pixel_tex("ui/assist_hex",badge,Color.WHITE if chosen_here or active else Color("#979093"))
		pixel_tex(mugshot(ASSIST_IDS[index]),Rect2(badge.position+Vector2(11,8),Vector2(35,35)))
		txt(m[0],rect.position+Vector2(0,67),14,GOLD if chosen_here else PAPER,HORIZONTAL_ALIGNMENT_CENTER,rect.size.x)
		txt(["冰封","真武","拳心剑"][index],rect.position+Vector2(0,83),11,PAPER,HORIZONTAL_ALIGNMENT_CENTER,rect.size.x)
		if chosen_here:draw_rect(Rect2(rect.position+Vector2(16,52),Vector2(60,2)),GOLD)
	else:
		ui_button(rect,m[0],active or (code.begins_with("slot") and selected_slot==index))
		return
	if active:draw_rect(rect.grow(2),GOLD,false,1)

func settings_shell():
	draw_stage_plate(0,Rect2(0,0,800,600))
	draw_rect(Rect2(0,0,800,600),Color("#131019e9"))
	txt("设置与改键",Vector2(33,63),38,PAPER,HORIZONTAL_ALIGNMENT_LEFT,-1,true)
	ui_panel(Rect2(458,101,318,392))
	txt("音量",Vector2(484,130),21,GOLD)
	for i in mix.size():
		var center=181+i*81
		var asset="stage4/menu-audio"
		var icon=3 if mix[i]==0 else i
		if pixel_atlases.has(asset):
			draw_pixel_frame(asset,icon,Vector2(557,center-12),Vector2(21,21))
		txt(["战斗音乐","战斗音效","角色配音"][i],Vector2(569,center-5),14,PAPER)
		var track=Rect2(554,center+8,136,7)
		var thumb=Vector2(track.position.x+track.size.x*mix[i]/100.0,track.get_center().y)
		draw_rect(track,Color("#58404a"))
		hud_fill(track,mix[i]/100.0,GOLD)
		if pixel_atlases.has(asset):
			draw_pixel_frame(asset,4,track.get_center(),track.size+Vector2(0,5))
			draw_pixel_frame(asset,5,thumb,Vector2(17,17))
		else:draw_circle(thumb,4,GOLD)
		txt("%d%%"%mix[i],Vector2(554,center+33),13,GOLD,HORIZONTAL_ALIGNMENT_CENTER,136)
	var feedback="↑ ↓ 移动焦点 · Enter 确认 · Esc 返回" if settings_feedback=="" else settings_feedback
	txt(feedback,Vector2(32,495),15,GOLD)

func move_list_shell():
	draw_rect(Rect2(0,0,800,600),Color(0.04,0.03,0.05,0.78))
	txt("暂停",Vector2(41,123),47,PAPER,HORIZONTAL_ALIGNMENT_LEFT,-1,true)
	txt(stage_data.name,Vector2(45,156),15,GOLD)
	ui_panel(Rect2(267,30,500,530),"")
	stage4_frame(Rect2(267,30,500,530),"pause")
	var fighter=fighters[move_list_side]
	var portrait=profile_select(fighter.profile_id)
	if not pics.has(portrait):portrait=profile_face(fighter.profile_id)
	if pics.has(portrait):pixel_tex(portrait,Rect2(701,43,45,45))
	stage4_marker(fighter.profile_id,Vector2(680,60),27)
	txt("%dP · %s · 出招表"%[move_list_side+1,fighter.profile.title],Vector2(290,68),22,GOLD,HORIZONTAL_ALIGNMENT_LEFT,-1,true)
	var rows=move_list_rows(fighter,move_list_side)
	var start=0 if move_list_page==0 else 11
	var finish_index=11 if move_list_page==0 else rows.size()
	for i in range(start,finish_index):
		var row=rows[i]
		var y=101+(i-start)*34
		if (i-start)%2==0:draw_rect(Rect2(283,y-16,466,31),Color("#29222d"))
		txt(row[0],Vector2(291,y),fit_label(row[0],13,148),GOLD)
		stage3c_icon(fighter,row[1],Vector2(453,y-1),21)
		txt(row[2],Vector2(470,y),fit_label(row[2],15,270),PAPER)
		if row[3]!="":txt(row[3],Vector2(470,y+12),fit_label(row[3],10,270),Color("#dfbd9a"))
	var route_y=506
	for route in fighter.profile.routes:
		var names=route.map(func(slot):return fighter.moves.get(slot,{}).get("name",slot))
		var label="命中派生  "+" → ".join(names)
		txt(label,Vector2(290,route_y),fit_label(label,12,455),GOLD)
		route_y+=21

func move_list_rows(f,side):
	var keys=bindings[side].map(func(code):return OS.get_keycode_string(code))
	var command=[[keys[4],"砍1"],[keys[4],"砍2"],[keys[4],"砍3"],[keys[4],"砍4"],[keys[4],"砍5"],
		[keys[6],"瞬步"],[keys[1]+"+前+"+keys[4],"砍技1"],[keys[0]+"+"+keys[4],"砍技2"],
		[keys[1]+"+"+keys[4],"背身"],[keys[6]+"+"+keys[4],"摔1"],[keys[4]+"+"+keys[5],"万解"],
		[keys[7],"招1"],[keys[1]+"+"+keys[7],"招2"],[keys[0]+"+"+keys[7],"招3"],
		[keys[8],"必杀"],[keys[0]+"+"+keys[8],"上必杀"],[keys[1]+"+"+keys[8],"超必杀"],
		[keys[5]+" 后 "+keys[4],"跳砍"],[keys[5]+" 后 "+keys[7],"跳招"],[keys[5]+" 后 "+keys[8],"空中必杀"]]
	if f.movement.get("stage5c",false):command.insert(5,[keys[4],"砍6"])
	var rows=[]
	for row in command:
		var slot=row[1]
		var move=f.moves.get(slot,{})
		rows.append([row[0],slot,stage4b_move_name(f,slot),move_requirement(f,slot,move)])
	return rows

func move_requirement(f,slot,move):
	if slot=="瞬步":return "%d 耐力 · 带上下方向 %d"%[v5_rules.dash_stamina_cost,v5_rules.ghost_stamina_cost]
	if f.profile_id=="fy" and slot=="招2":
		return "≥%d 水 · F%d–%d"%[v5_rules.river_parry_min_water,v5_rules.river_parry_first_tick,v5_rules.river_parry_last_tick]
	if slot=="招2":
		var window=f.parry_window()
		return "受击触发 · F%d–%d"%[window.x,window.y]
	if slot=="万解":return "仅未觉醒时"
	if slot=="摔1":return "贴身 / 空中均可"
	var cost=int(move.get("qi",0))
	if cost>0:return "%d 气%s"%[cost," · 当前不足" if f.qi<cost else ""]
	if slot in ["砍2","砍3","砍4","砍5"]:return "连按第 %s 段"%slot.right(1)
	return ""

func result_portrait(profile):
	var key="stage4/"+profile+"-win"
	if pics.has(key):return key
	return {"fy":"portraits/big_fy","fy2":"portraits/win_fy","lg":"portraits/big_lg","lg3":"portraits/win_lg"}.get(profile,"")

func result_shell():
	draw_stage_plate(stage_index,Rect2(0,0,800,600))
	draw_rect(Rect2(0,0,800,600),Color(0.05,0.038,0.06,0.88))
	ui_panel(Rect2(26,44,362,508),"")
	ui_panel(Rect2(403,44,373,508),"")
	var summary=match_stats if match_stats.size()==2 else [{"combo":0,"damage":0.0,"parries":0,"ticks":0},{"combo":0,"damage":0.0,"parries":0,"ticks":0}]
	if match_winner>=0:
		var f=fighters[match_winner]
		var id=ids[f.hero]
		var profile=result_profiles[match_winner] if result_profiles.size()==2 else f.profile_id
		var portrait=result_portrait(profile)
		var texture=pics.get(portrait)
		if texture==null:
			var winner_pose=stage3c_pose(f,true,profile)
			texture=winner_pose.texture if not winner_pose.is_empty() else (pixel_motion["lg-combat"][11] if f.profile.animation.use_legacy_variant and pixel_motion.has("lg-combat") else pixel_pose(f,true))
		if texture==null:texture=pics.get("stand_"+id)
		if texture!=null:
			var size=texture.get_size()*minf(288.0/texture.get_height(),306.0/texture.get_width())
			draw_texture_rect(texture,Rect2(Vector2(207-size.x*0.5,430-size.y),size),false)
		txt(f.profile.hud_theme.quote,Vector2(35,492),17,GOLD,HORIZONTAL_ALIGNMENT_CENTER,345,true)
	txt(finish,Vector2(35,106),42,PAPER,HORIZONTAL_ALIGNMENT_CENTER,345,true)
	txt("%d   :   %d"%[round_wins[0],round_wins[1]],Vector2(35,535),23,GOLD,HORIZONTAL_ALIGNMENT_CENTER,345)
	txt("对局战绩",Vector2(429,95),31,PAPER,HORIZONTAL_ALIGNMENT_LEFT,-1,true)
	txt("1P",Vector2(604,134),13,GOLD,HORIZONTAL_ALIGNMENT_CENTER,59)
	txt("2P",Vector2(681,134),13,GOLD,HORIZONTAL_ALIGNMENT_CENTER,59)
	for i in 4:
		var y=177+i*48
		draw_rect(Rect2(426,y-26,324,38),Color("#27202c"))
		txt(["最大连击","总伤害","成功弹反 / 护印","实际战斗用时"][i],Vector2(439,y),15,PAPER)
		for s in 2:
			var stats=summary[s]
			var values=[str(stats.combo),str(roundi(stats.damage)),str(stats.parries),"%.1f 秒"%(stats.ticks/60.0)]
			txt(values[i],Vector2(594+s*77,y),16,GOLD,HORIZONTAL_ALIGNMENT_CENTER,82)
	if not replay_mode and (replay_feedback!="" or save_feedback!=""):txt(replay_feedback if replay_feedback!="" else save_feedback,Vector2(428,389),12,PAPER)

func _draw():
	theater.clear_overlay()
	if plugins.vfx!=null:plugins.vfx.clear_portrait()
	battle_shaders.begin_frame()
	if not warmed_draw:
		warmed_draw=true
		for atlas in warm_textures:draw_texture_rect(atlas,Rect2(0,0,2,2),false)
	if stage_only:
		stage()
		return
	match view:
		"title":
			var background="title_bg" if pics.has("title_bg") else "fallback_title"
			if pics.has(background):pixel_tex(background,Rect2(0,0,800,600))
			else:tex("poster",Rect2(0,0,800,600))
			for x in range(0,470,2):
				draw_rect(Rect2(x,0,2,600),Color(0.045,0.023,0.04,0.90-0.0018*x))
			txt("蛊 真 人",Vector2(55,91),17,GOLD)
			txt("宿命决战",Vector2(46,170),62,PAPER,HORIZONTAL_ALIGNMENT_LEFT,-1,true)
			txt("王 庭 之 役",Vector2(55,219),24,GOLD,HORIZONTAL_ALIGNMENT_LEFT,-1,true)
			if replay_feedback!="":txt(replay_feedback,Vector2(55,562),14,GOLD)
		"select":select_shell()
		"settings":settings_shell()
		"fight":
			if not fighters.is_empty():battle()
		"pause":
			if not fighters.is_empty():
				battle()
				move_list_shell()
		"result":result_shell()
		"match":
			draw_stage_plate(0,Rect2(0,0,800,600))
			draw_rect(Rect2(0,0,800,600),Color("#130f18e8"))
			txt("对局设置",Vector2(96,88),41,PAPER,HORIZONTAL_ALIGNMENT_LEFT,-1,true)
			txt("局制、血量与起始气在下一场对局生效",Vector2(100,454),15,GOLD)
		"loading":
			draw_stage_plate(stage_index,Rect2(0,0,800,600))
			round_banner("入场中")
	for i in menu.size():
		var m=menu[i]
		if view=="select":draw_select_item(m,i==selected)
		elif view=="settings" and m[2].begins_with("bind") and pixel_atlases.has("stage4/menu-audio"):
			var pending=rebinding==int(m[2].right(1))
			var cap=pixel_atlases["stage4/menu-audio"][7 if pending else 6]
			draw_rect(m[1],Color("#301f2a"))
			draw_texture_rect(cap,m[1],false)
			if i==selected or pending:draw_rect(m[1],GOLD,false,1)
			txt(m[0],m[1].position+Vector2(4,30),fit_label(m[0],16,m[1].size.x-10),PAPER,HORIZONTAL_ALIGNMENT_CENTER,m[1].size.x-8)
		else:ui_button(m[1],m[0],i==selected)



func test_keys(side,keys):
	return battle_qa.test_keys(side,keys)

func core_step(frames):
	return battle_qa.core_step(frames)

func core_setup(distance):
	return battle_qa.core_setup(distance)

func self_test():
	return battle_qa.self_test()

func replay_snapshot():
	return battle_qa.replay_snapshot()

func stage3a_compare(folder):
	return await battle_qa.stage3a_compare(folder)

func save_stage3a_frame(folder,name):
	return await battle_qa.save_stage3a_frame(folder,name)

func stage3b_capture_input(side,keys,pressed):
	return battle_qa.stage3b_capture_input(side,keys,pressed)

func stage3b_captures(folder):
	return await battle_qa.stage3b_captures(folder)

func stage3a_captures(folder):
	return await battle_qa.stage3a_captures(folder)

func screens(folder):
	return await battle_qa.screens(folder)

func benchmark():
	return await battle_qa.benchmark()

func capture_v5(destination):
	return await battle_qa.capture_v5(destination)

func capture_v4(destination):
	return await battle_qa.capture_v4(destination)

func perf_v5(destination):
	return await battle_qa.perf_v5(destination)

func screen_ceiling(f):
	return camera_rig.screen_ceiling(f)

func validate_combat_profiles():
	for id in ["fy","fy2","lg","lg2","lg3"]:
		var spec=combat_profiles.get(id,{})
		var definitions=spec.get("moves",{})
		var hero=ids.find(spec.get("base_id",""))
		if hero<0:return false
		for slot in STAGE3C_COMMANDS:
			var entry=definitions.get(slot,{})
			if not move_data.heroes[hero].has(slot) or str(entry.get("name","")).is_empty() or not str(entry.get("move_id","")).begins_with(id+"."):
				push_error("Stage 3C 招式配置缺项 %s/%s"%[id,slot])
				return false
		var routes=spec.get("routes",[])
		if routes.size()!=2 or routes.any(func(route):return route.size()<2 or not route.all(func(slot):return slot=="K" or definitions.has(slot))):
			push_error("Stage 3C 派生配置错误 "+id)
			return false
	return true

func apply_training_profile(f,id):
	match id:
		"fy2":
			f.rewound=true
			f.form=1
			f.transformed=true
			f.fy_phase2_timer=1620
		"lg2","lg3":
			f.lg_phase=3 if id=="lg3" else 2
			f.lg_berserk=int(v5_rules.lg_berserk_ticks) if f.lg_phase==3 else 0
			f.form=1
			f.transformed=true
	f.refresh_profile()
	f.play("站立")

func reset_stage3c_training():
	var f=fighters[training_side]
	var other=fighters[1-training_side]
	fighters[0].x=stage_data.spawn[0][0]
	fighters[1].x=fighters[0].x+training_distance
	f.qi=float(training_qi)
	other.qi=300.0
	f.movement=v5_rules.duplicate()
	f.movement.max_air_jumps=training_jumps-1
	f.movement.training_fixed_qi=true
	training_inputs=["",""]
	training_trace={}
	training_contact=""
	apply_training_profile(f,training_profile)
	apply_training_profile(other,training_opponent_profile)

func training_key(code):
	match code:
		KEY_F2:
			training_step_mode=true
			training_diagnostics=true
			step_request=true
			return true
		KEY_F8:
			training_panel_open=not training_panel_open
			queue_redraw()
			return true
		KEY_F9:
			training_diagnostics=not training_diagnostics
			if not training_diagnostics:training_step_mode=false
			queue_redraw()
			return true
		KEY_F3:
			var options=STAGE4_PROFILES
			var current=fighters[training_side].profile_id
			training_profile=options[(options.find(current)+1)%options.size()]
			chosen[training_side]=0 if training_profile.begins_with("fy") else 1
		KEY_F10:
			training_camera=(training_camera+1)%4
			camera=(fighters[0].x+fighters[1].x)*0.5
			update_camera()
			queue_redraw()
			return true
		KEY_F11:
			var distances=[92.0,160.0,320.0,650.0]
			training_distance=distances[(distances.find(training_distance)+1)%distances.size()]
		KEY_F12:
			var previous_profile=fighters[training_side].profile_id
			training_side=1-training_side
			training_profile=fighters[training_side].profile_id
			training_opponent_profile=previous_profile
		KEY_F4:pass
		KEY_F5:training_jumps=6 if training_jumps==4 else 4
		KEY_F6:
			var quantities=[300,299,120,119,0]
			training_qi=quantities[(quantities.find(training_qi)+1)%quantities.size()]
		KEY_F7:training_dummy=(training_dummy+1)%4
		_:return false
	new_round()
	taps=[{},{}]
	return true

func stage3c_impact(id, fallback, frame, center, size, life, direction):
	var atlas="stage3c/"+id
	var imported=pixel_atlases.has(atlas)
	var effect=add_front(atlas if imported else fallback,3 if imported else frame,5 if imported else 1,
		center.x,center.y,size,life,direction)
	effect.fade=true
	return effect

func profile_strike(side,move,index,hit):
	var a=fighters[side]
	var b=fighters[1-side]
	var behavior=str(move.behavior)
	var origin=emitter(a,move)
	var id=stage3c_fx.get([a.profile_id,STAGE3C_COMMANDS[move.slot]],"")
	var fallback=str(a.profile.vfx_palette.ultimate)
	var reach=float(move.reach)
	var motion=float(move.step)
	if a.movement.get("stage5a",false):
		if behavior=="tri_union":
			tri_union_strike(side,move,index,hit)
			return
		if move.slot=="上必杀" and behavior in ["pierce","tri_breath"]:
			cast_projectile(side,origin,Vector2(a.face*(42 if behavior=="pierce" else 33),0),Vector2(reach,109),hit,
				"dragon_roar",38,{"effect_id":id,"stage":index,"trail":[],"weakens":false})
			impact_audio.play_effect("sword_fly")
			return
	var bolts={
		"needle":[42,0,1],"silk":[32,-9,1],"drop_line":[29,19,1],"fan":[32,0,3],
		"twin_fang":[37,5,1],"pierce":[42,0,1],"rock_fan":[25,0,3],
		"cross":[30,11,1],"triple_fang":[35,0,1],"tri_breath":[33,0,1],"turn_jet":[30,8,1]
	}
	if bolts.has(behavior):
		var pattern=bolts[behavior]
		if behavior=="drop_line":a.vy=0
		if behavior=="turn_jet" and index==1:a.face=-a.face
		if motion!=0:a.vx=motion*a.face
		var spread=float(index-1)*5.0 if behavior in ["triple_fang","twin_fang","cross"] else 0.0
		var projectile_kind="boomerang_fang" if behavior in ["triple_fang","twin_fang"] else "profile_bolt"
		var extent=Vector2(reach,62 if behavior not in ["tri_breath","pierce"] else 109)
		for bolt in range(int(pattern[2])):
			var vertical=float(pattern[1])+spread+(bolt-1)*7.0 if pattern[2]>1 else float(pattern[1])+spread
			var speed=float(move.get("bolt_speed",pattern[0])) if a.movement.get("stage5c",false) else float(pattern[0])
			var life=85 if a.movement.get("stage5c",false) and move.slot=="招1" else 38
			cast_projectile(side,origin,Vector2(a.face*speed,vertical),extent,hit,projectile_kind,life,{"effect_id":id,"stage":index,"trail":[]})
		impact_audio.play_effect("sword_fly")
		if behavior=="needle":a.next["砍1"]=true
		return
	var area=Rect2()
	var target_x=float(a.get_meta("profile_target",b.x))
	match behavior:
		"converge","gate_crush","tri_union":
			var offsets=[-120,120,0]
			var cx=target_x+offsets[index]*a.face
			var width=reach*(0.92+index*0.28)
			area=Rect2(cx-width*0.5,-180,width,180)
		"sky_zone","earth_sky","sky_stairs":
			var cx=target_x if behavior!="sky_stairs" else a.x+a.face*(80+index*93)
			var height=140+index*64
			area=Rect2(cx-reach*0.5,-height,reach,height)
			hit.launch=-15-index*3
		"plunge":
			a.vy=18
			a.vx=a.face*motion
			var left=a.x-reach*0.5 if legacy_stage3c else (a.x-22 if a.face>0 else a.x-reach)
			area=Rect2(left,a.y-22,reach if legacy_stage3c else reach+22,185)
			hit.dive=true
		"air_union":
			area=Rect2(a.x-reach*0.5,a.y-157,reach,173)
		"gate_claw":
			if absf(a.x-b.x)<reach+40 and absf(a.y-b.y)<82:
				a.pass_through_frames=4
				a.x=clampf(b.x+a.face*92,a.left_edge,a.right_edge)
				a.face=1 if a.x<b.x else -1
		"draw_in","pull_elbow","pull_low":
			if absf(a.x-b.x)<reach and absf(a.y-b.y)<100 and b.action!="防御" and b.invul<=0:
				b.x=move_toward(b.x,a.x,minf(44,maxf(0.0,absf(a.x-b.x)-88)))
		"retreat":
			a.x=clampf(a.x+a.face*motion,a.left_edge,a.right_edge)
			motion=0.0
		"lift":hit.launch=-20.0
		"earth_trip":hit.launch=-9.0
		"swap_throw","ground_throw","repel_throw":
			hit.hitType=11
			hit.finisher=true
			hit.launch=-16 if behavior=="repel_throw" else -9
		_:pass
	if motion!=0:a.vx=a.face*motion
	if not area.has_area():
		var low=behavior in ["low","earth_trip","pull_low"]
		var direction=-a.face if behavior=="reverse_arc" else a.face
		var left=a.x-22 if direction>0 else a.x-reach
		var top=a.y-(61 if low else 113)
		area=Rect2(left,top,reach+22,62 if low else 125)
	var center=area.get_center()
	var large=behavior in ["tri_union","gate_crush","earth_sky","sky_zone"]
	var paint_size=area.size*1.19
	if large:paint_size.x=maxf(580.0 if behavior=="tri_union" else 340.0,paint_size.x)
	if large and a.profile.vfx_palette.pillar and stage4b_effect_ready("pillar"):
		stage4b_effect_event("pillar",1,4,Vector2(center.x,area.end.y),paint_size,a.face,22,"ground")
	else:
		stage3c_impact(id,fallback,int(a.profile.vfx_palette.impact_cell),center,paint_size,22 if large else 10,a.face)
	var result="miss"
	if area.intersects(torso_box(b)):
		var parried=b.parry_count
		hit.contact_point=area.intersection(torso_box(b)).get_center()
		if strike_hit(a,b,hit):
			result="parry" if b.parry_count>parried else ("hit" if b.clean_hit else "guard")
			if large and a.profile.vfx_palette.pillar and stage4b_effect_ready("pillar"):
				stage4b_effect_event("pillar",5,3,hit.contact_point,paint_size*0.59,a.face,16,"target")
			if b.clean_hit and behavior=="swap_throw":
				var original_face=a.face
				a.x=clampf(b.x+original_face*92,a.left_edge,a.right_edge)
				a.face=-original_face
			if b.clean_hit and behavior=="repel_throw":b.vx=16*a.face
	write_log("strike profile=%s id=%s tick=%d index=%d result=%s qi=%.2f hp=%.2f"%[a.profile_id,move.move_id,a.elapsed,index,result,a.qi,b.hp])

func tri_union_strike(side,move,index,hit):
	var a=fighters[side]
	var b=fighters[1-side]
	var chain: Dictionary=a.get_meta("tri_union",{})
	if chain.get("cast",-1)!=a.cast_serial:chain={}
	var linked=not chain.is_empty() and b.stun>0 and b.invul<=0 and b.phase_frames<=0
	var phase=int(index/3)
	var final=index==move.hit_frames.size()-1
	var aim=float(a.get_meta("profile_target",b.x))
	var area=Rect2(aim-float(move.reach)*0.5,-300,float(move.reach),300)
	var visual=Vector2(b.x if linked else aim,b.y-65 if linked else -78)
	notify_cast(side,"超必杀",move,{"segment":index+1,"phase":phase,"segment_point":visual,"finisher":final})
	var fx_id=stage3c_fx.get([a.profile_id,"SI"],"")
	var tint=[Color("#f4b273"),Color("#e98842"),Color("#fff0ae")][phase]
	var effect=stage3c_impact(fx_id,str(a.profile.vfx_palette.atlas),int(a.profile.vfx_palette.impact_cell),
		visual,Vector2(240+phase*75,160+phase*40)*(1.35 if final else 1.0),17 if final else 11,a.face)
	effect["tint"]=tint
	var result="miss"
	var hurt=torso_box(b)
	if linked or area.intersects(hurt):
		# Redistribute the original three strikes' base damage across the nine contacts.
		var light_power=floorf(float(move.damage)*0.27)
		hit.merge({"power":float(move.damage)*3.0-light_power*8.0 if final else light_power,
			"tri_union":true,"tri_union_link":linked,"segment":index+1,"phase":phase,"hitType":5 if final else 2,
			"finisher":final,"launch":-24.0,"hitstun":26 if final else 12,
			"contact_point":hurt.get_center() if linked else area.intersection(hurt).get_center()},true)
		var parried=b.parry_count
		if strike_hit(a,b,hit):
			result="parry" if b.parry_count>parried else ("hit" if b.clean_hit else "guard")
			if b.clean_hit and final:
				b.vx=24.0*(1 if b.x>=a.x else -1)
				b.vy=-24.0
			elif b.clean_hit and b.stun>0:
				var direction=1 if b.x>=a.x else -1
				var spacing=a.pushbox_half_width+b.pushbox_half_width+4.0
				var distance=maxf(spacing,minf(absf(b.x-a.x),float(move.reach)*0.55))
				a.set_meta("tri_union",{"cast":a.cast_serial,"x":clampf(a.x+direction*distance,b.left_edge,b.right_edge),"y":b.y})
				b.vx=0.0
				b.vy=0.0
	if final or result!="hit":a.remove_meta("tri_union")
	write_log("strike profile=%s id=%s frame=%d segment=%d phase=%d result=%s qi=%.2f hp=%.2f"%[
		a.profile_id,move.move_id,move.hit_frames[index],index+1,phase+1,result,a.qi,b.hp])

func pull_tri_union(side):
	var a=fighters[side]
	if not a.has_meta("tri_union"):return
	var b=fighters[1-side]
	var chain: Dictionary=a.get_meta("tri_union")
	if a.stun>0 or a.move.get("behavior","")!="tri_union" or a.cast_serial!=chain.cast or b.stun<=0 or b.invul>4 or b.phase_frames>0:
		a.remove_meta("tri_union")
		return
	b.x=move_toward(b.x,float(chain.x),14.0)
	b.y=move_toward(b.y,float(chain.y),12.0)
	b.vx=0.0
	b.vy=0.0

func profile_face(profile):
	match profile:
		"fy2":return "faces/fy_phase2"
		"lg3":return "faces/lg_phase3"
	return mugshot("lg" if profile.begins_with("lg") else "fy")

func profile_select(profile):
	var key="stage4/"+profile+"-select"
	return key if pics.has(key) else ("portraits/big_"+profile if profile in ["fy","lg"] else profile_face(profile))

func load_stage4_art():
	stage4=read_data("res://data/config/stage4-assets.json")
	var directory="res://art/pixel/stage4/"
	if FileAccess.file_exists(directory+"manifest.json"):
		stage4_manifest=read_data(directory+"manifest.json")
	var records=stage4_manifest.get("assets",{})
	for item in stage4.assets:
		var selected_art=item.id in records
		var hashes=records.get(item.id,{}).get("runtime_sha256",{})
		if not selected_art:continue
		var ok=stage4_manifest.get("version") == stage4.version and hashes.size()==item.outputs.size()
		for output in item.outputs:
			var key="stage4/"+output
			var path=directory+output+".png"
			if str(hashes.get(output,"")).length()!=64 or not ResourceLoader.exists(path):
				ok=false
				continue
			var texture=load(path)
			var dimensions=item.outputs[output]
			if texture==null or texture.get_size()!=Vector2(dimensions[2],dimensions[3]):
				ok=false
				continue
			pics[key]=texture
			if item.has("grid"):
				pixel_atlases[key]=actor_atlas_from_texture(texture,int(item.grid[0]),int(item.grid[0]*item.grid[1]),Vector2(item.cell[0],item.cell[1]))
		if ok:
			stage4_loaded[item.id]=item
		else:
			stage4_bad.append(item.id)
			for output in item.outputs:
				pics.erase("stage4/"+output)
				pixel_atlases.erase("stage4/"+output)

func stage4_marker(label,position,size):
	if stage4_loaded.has("D10"):
		var index=int(stage4_loaded.D10.indices.get(label,-1))
		if index>=0:draw_pixel_frame("stage4/hud-markers",index,position,Vector2(size,size))
	elif label not in STAGE4_PROFILES:
		txt({"parry":"反","break":"破","expiry":"寿"}.get(label,""),position+Vector2(-8,5),12,GOLD)

func stage4_frame(rect,label):
	if not stage4_loaded.has("D09"):return false
	var cfg=stage4_loaded.D09
	var edge=minf(10,minf(rect.size.x*0.5,rect.size.y*0.5))
	var index=int(cfg.indices[label])
	var tile=pixel_atlases["stage4/training-panel"][index]
	if not stage4_panel_bounds.has(index):stage4_panel_bounds[index]=tile.get_image().get_used_rect()
	var bounds=stage4_panel_bounds[index]
	var margin=minf(float(cfg.slice[0]),minf(bounds.size.x,bounds.size.y)/3.0)
	var sx=[bounds.position.x,bounds.position.x+margin,bounds.end.x-margin,bounds.end.x]
	var sy=[bounds.position.y,bounds.position.y+margin,bounds.end.y-margin,bounds.end.y]
	var x=[rect.position.x,rect.position.x+edge,rect.end.x-edge,rect.end.x]
	var y=[rect.position.y,rect.position.y+edge,rect.end.y-edge,rect.end.y]
	for row in 3:
		for col in 3:
			draw_texture_rect_region(tile,Rect2(x[col],y[row],x[col+1]-x[col],y[row+1]-y[row]),
				Rect2(sx[col],sy[row],sx[col+1]-sx[col],sy[row+1]-sy[row]))
	return true

func trace_training_input(f,down,pressed,previous_cast,previous_action):
	var buttons=pressed.keys().filter(func(key):return key not in ["up","down","left","right"])
	var arrows=""
	for pair in [["up","↑"],["down","↓"],["left","←"],["right","→"]]:
		if down.get(pair[0],false) or pressed.get(pair[0],false):arrows+=pair[1]
	training_trace["direction"]=arrows if arrows!="" else "中立"
	if buttons.is_empty():
		if training_trace.get("status","")=="缓冲":
			if f.cast_serial!=previous_cast or f.action!=previous_action:training_trace.status="接受"
			elif f.pending.is_empty():training_trace.status="拒绝"
		return
	var labels=[]
	for button in buttons:
		var index=KEYS.find(button)
		labels.append(OS.get_keycode_string(bindings[training_side][index]) if index>=0 else button)
	training_trace["input"]="+".join(labels)
	var slot=""
	if "super" in buttons:slot="空中必杀" if f.y<0 else ("超必杀" if down.get("down",false) else ("上必杀" if down.get("up",false) else "必杀"))
	elif "skill" in buttons:slot="跳招" if f.y<0 else ("招2" if down.get("down",false) else ("招3" if down.get("up",false) else "招1"))
	training_trace["required"]=int(f.moves.get(slot,{}).get("qi",0))
	training_trace["status"]="接受" if f.cast_serial!=previous_cast or f.action!=previous_action else ("缓冲" if buttons.any(func(button):return f.pending.has(button)) else "拒绝")

func draw_training_panel():
	var header=Rect2(655,100,133,23)
	draw_rect(header,Color("#211a25"))
	draw_rect(header,Color("#79634d"),false,1)
	txt("训练 %s · F8"%("−" if training_panel_open else "+"),Vector2(655,116),13,GOLD,HORIZONTAL_ALIGNMENT_CENTER,133)
	if not training_panel_open:return
	var f=fighters[training_side]
	var panel=Rect2(12,154,292,154)
	draw_rect(panel,Color("#17121be8"))
	stage4_frame(panel,"panel")
	var portrait=profile_select(f.profile_id)
	if pics.has(portrait):pixel_tex(portrait,Rect2(21,164,39,39))
	else:stage4_marker(f.profile_id,Vector2(41,183),34)
	txt(f.profile.title+" · "+stage4b_move_name(f,f.action),Vector2(66,178),14,PAPER)
	txt("动作 F%d · 气 %d / 需求 %d"%[f.elapsed+1,f.qi,training_trace.get("required",0)],Vector2(66,198),13,GOLD)
	var status=training_trace.get("status","—")
	var tag=Rect2(19,208,62,21)
	stage4_frame(tag,{"接受":"accept","缓冲":"neutral","拒绝":"reject"}.get(status,"neutral"))
	txt(status,Vector2(20,223),12,GOLD,HORIZONTAL_ALIGNMENT_CENTER,61)
	var command=training_trace.get("direction","中立")+"  "+training_trace.get("input","—")
	txt(command,Vector2(90,223),fit_label(command,13,201),PAPER)
	var contact=training_contact if training_contact!="" else "—"
	if "防御" in contact:stage4_frame(Rect2(18,229,274,20),"guard")
	txt("上次命中  "+contact,Vector2(22,244),fit_label(contact,12,220),PAPER)
	txt("F3 形态  F4 重置  F5 %d跳  F6 %d气"%[training_jumps,training_qi],Vector2(22,265),12,GOLD)
	if round_config.step or training_step_mode:stage4_frame(Rect2(21,270,59,19),"step")
	txt("F2 步进  F7 %s  F9 判定"%[["静止","防御","低波","攻击"][training_dummy]],Vector2(22,283),12,GOLD)
	txt("F10 %s  F11 %d距  F12 %dP"%[["自动","近","中","远"][training_camera],training_distance,training_side+1],Vector2(22,301),12,GOLD)

func load_stage3c_art():
	return pose.load_stage3c_art()

func load_stage4b_art():
	return pose.load_stage4b_art()

func stage4b_move_name(f,slot):
	return pose.stage4b_move_name(f,slot)

func stage4b_strike_cell(age,first_contact,duration,contact_cell,actual_contact=-1):
	return pose.stage4b_strike_cell(age,first_contact,duration,contact_cell,actual_contact)

func stage3c_pose(f,victory=false,profile=""):
	return pose.stage3c_pose(f,victory,profile)

func stage3c_icon(f,slot,pos,span):
	if not pixel_atlases.has("stage3c/C-icons"):return
	var index=-1
	match f.profile_id:
		"fy":index=0 if slot=="招1" else (1 if slot=="超必杀" else -1)
		"fy2":index=2 if slot=="超必杀" else -1
		"lg":index={"招1":3,"上必杀":4,"超必杀":5}.get(slot,-1)

	if index>=0:draw_pixel_frame("stage3c/C-icons",index,pos,Vector2(span,span))

func stage3c_captures(folder):
	return await battle_qa.stage3c_captures(folder)

func test_profile(f,id):
	return battle_qa.test_profile(f,id)

func stage3c_command_keys(slot,side):
	return battle_qa.stage3c_command_keys(slot,side)

func stage3c_movie(setting):
	return await battle_qa.stage3c_movie(setting)

func stage4_captures(folder):
	return await battle_qa.stage4_captures(folder)

func stage4_case(profile,distance):
	return battle_qa.stage4_case(profile,distance)

func stage4_effect_captures(folder):
	return await battle_qa.stage4_effect_captures(folder)

func stage4_audio_capture(folder):
	return await battle_qa.stage4_audio_capture(folder)

func stage4b_captures(folder):
	return await battle_qa.stage4b_captures(folder)

func stage4b_movie(options):
	return await battle_qa.stage4b_movie(options)
