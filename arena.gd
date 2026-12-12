extends Node2D

const PoseResolver = preload("res://scripts/battle/pose_resolver.gd")
const ComboRhythm = preload("res://scripts/battle/combo_rhythm_controller.gd")
const CameraRig = preload("res://scripts/battle/camera_rig.gd")
const FallbackVFX = preload("res://scripts/battle/fallback_vfx.gd")
const UIRouterScript = preload("res://scripts/ui/ui_router.gd")
const SettingsStoreScript = preload("res://scripts/settings/settings_store.gd")
const DisplayControllerScript = preload("res://scripts/settings/display_controller.gd")
const AudioSettingsScript = preload("res://scripts/settings/audio_settings.gd")
const InputBindingsScript = preload("res://scripts/settings/input_bindings.gd")
const TrainingSettingsScript = preload("res://scripts/settings/training_settings.gd")
const FighterRegistryScript = preload("res://scripts/fighter_manifest/fighter_registry.gd")
var pose = PoseResolver.new(self)
var camera_rig = CameraRig.new(self)
var fallback_vfx = FallbackVFX.new(self)
var ui_router = UIRouterScript.new()
var settings_store = SettingsStoreScript.new()
var display_ctrl = DisplayControllerScript.new()
var audio_settings = AudioSettingsScript.new()
var input_bindings = InputBindingsScript.new()
var training_settings = TrainingSettingsScript.new()
var fighter_registry = null
var _battle_qa: RefCounted
var battle_qa: RefCounted:
	get:
		if _battle_qa == null:
			_battle_qa = load("res://scripts/battle/battle_qa.gd").new(self)
		return _battle_qa

const Fighter=preload("res://fighter.gd")
const BattlePlugins=preload("res://scripts/battle/battle_plugins.gd")
const SKILL_SLOTS=["招1","招2","招3","必杀","上必杀","超必杀","跳招","空中必杀"]
const MELEE_SLOTS=Fighter.MELEE_SLOTS
const TRI_UNION_HITS=[18,24,30,38,44,50,60,68,76]
var plugins=BattlePlugins.new()
var battle_shaders=preload("res://scripts/battle/battle_shaders.gd").new()
var legacy_stages: Array = []
var theater=preload("res://scripts/battle/combat_theater.gd").new()
var theater_state: Dictionary = {}
var stage5c_atlases: Dictionary = {}
var stage5c_loaded: Dictionary = {}
var stage5b_raw_atlases: Dictionary = {}
var stage5c_effects: Array[Dictionary] = []
const STAGE_NAMES=["王庭福地 · 真阳楼","天庭 · 宿命战场","真阳楼 · 飞阁仙台","随机战场"]
const ASSIST_NAMES=["白凝冰","黑楼兰","秦百胜"]
const ASSIST_IDS=["bai","hei","qin"]
const ASSIST_FLOOR_Y := 22.0
const GOLD=Color("#dcc697")
const JADE=Color("#97d6bf")
const RED=Color("#e6a78c")
const PAPER=Color("#f1eddb")
const INK=Color("#11221f")
const TITLES=["方源","龙公"]
const KEYS=["up","down","left","right","attack","jump","dash","skill","super","assist"]
const KEY_NAMES=["向上","防御","向左","向右","普攻","跳跃","瞬步","远程","必杀","助攻"]
const DEFAULT_BINDINGS=[[KEY_W,KEY_S,KEY_A,KEY_D,KEY_J,KEY_K,KEY_L,KEY_U,KEY_I,KEY_O],[KEY_UP,KEY_DOWN,KEY_LEFT,KEY_RIGHT,KEY_KP_1,KEY_KP_2,KEY_KP_3,KEY_KP_4,KEY_KP_5,KEY_KP_6]]
const DEFAULT_JOY_BINDINGS=[
	[JOY_BUTTON_DPAD_UP,JOY_BUTTON_DPAD_DOWN,JOY_BUTTON_DPAD_LEFT,JOY_BUTTON_DPAD_RIGHT,JOY_BUTTON_X,JOY_BUTTON_A,JOY_BUTTON_RIGHT_SHOULDER,JOY_BUTTON_Y,JOY_BUTTON_B,JOY_BUTTON_LEFT_SHOULDER],
	[JOY_BUTTON_DPAD_UP,JOY_BUTTON_DPAD_DOWN,JOY_BUTTON_DPAD_LEFT,JOY_BUTTON_DPAD_RIGHT,JOY_BUTTON_X,JOY_BUTTON_A,JOY_BUTTON_RIGHT_SHOULDER,JOY_BUTTON_Y,JOY_BUTTON_B,JOY_BUTTON_LEFT_SHOULDER]
]
const RESERVED_KEYS=[KEY_F2,KEY_F3,KEY_F4,KEY_F5,KEY_F6,KEY_F7,KEY_F8,KEY_F9,KEY_F10,KEY_F11,KEY_F12,KEY_PERIOD,KEY_6,KEY_KP_7]
var bindings: Array:
	get:
		return input_bindings.keyboard_bindings
	set(value):
		if value is Array and value.size() == 2:
			input_bindings.keyboard_bindings = [Array(value[0]), Array(value[1])]
var joy_bindings=DEFAULT_JOY_BINDINGS.duplicate(true)
var _joy_axis_dir=[{"x":0,"y":0},{"x":0,"y":0}]
var ui_clock_ms: int = 0
var shake_offset := Vector2.ZERO
var render_interp_alpha: float = 1.0
var held=[{},{}]
var taps=[{},{}]
var fighters=[]
var databases=[]
var ids=[]
var move_data={}
var scales={}
# An active visual owns its authored atlas and anchor data. Arena submits its
# texture between the stage and fighter layers using the shared camera projection.
class AssistVisual extends Node2D:
	var atlas: String
	var frames: Array
	var marks: Array
	var draw_size: Vector2

	func sample(cell: int) -> Dictionary:
		var anchor: Array = marks[cell].effect_anchor
		return {"atlas": atlas, "cell": cell, "texture": frames[cell], "size": draw_size,
			"anchor": Vector2(anchor[0], anchor[1])}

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
var flash_behind_fighters := false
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
var match_config=[]
var settings_from="title"
var match_from="pause"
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
var fighter_scales={}
var run_strides={}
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
const SETTINGS_CHANNELS=["bgm","sfx","voice"]
var profile_events=[]
var projectile_serial=0
var ranged_rain_locks: Array[Dictionary] = [{}, {}]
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
	for profile in combat_profiles.values():
		for move in profile.moves.values():
			if move.get("behavior", "") != "tri_union":
				continue
			if not move.get("choreography_name", false):
				move.name = "三气归来"
			move.merge({"hit_frames":TRI_UNION_HITS,"frames":106,"startup":18,"active":59,"recovery":30},true)

func apply_stage5c_rules():
	var config=read_data("res://data/config/stage5c-combat.json")
	var vfx_profiles=read_data("res://data/config/guzhenren-vfx-timeline.json").profiles
	v5_rules.merge(config.movement,true)
	for id in combat_profiles:
		var definitions: Dictionary=combat_profiles[id].moves
		var base: Dictionary=move_data.heroes[ids.find(combat_profiles[id].base_id)]
		for index in Fighter.NORMAL_SLOTS.size():
			var slot=Fighter.NORMAL_SLOTS[index]
			var move=base.get(slot,{}).merged(definitions[slot],true)
			var beat: int = ComboRhythm.NORMAL_BEATS[index]
			if int(move.get("min_chain_commit_tick", 0)) != beat:
				var hit_frame: int = ComboRhythm.NORMAL_HIT_FRAMES[index]
				var frames: int = ComboRhythm.NORMAL_FRAMES[index]
				var cancels: Array = move.get("cancel_into", []).filter(func(label): return label not in Fighter.NORMAL_SLOTS)
				if index + 1 < Fighter.NORMAL_SLOTS.size():
					cancels.append(Fighter.NORMAL_SLOTS[index + 1])
				var active: int = 5 if index == 5 else 4
				var defaults := {"frames": frames, "hit_frames": [hit_frame], "startup": hit_frame - 1, "active": active,
					"recovery": frames - hit_frame - active + 1, "cancel_window": [hit_frame + 2, frames],
					"hit_cancel_window": [hit_frame, frames], "chain_buffer_window": [hit_frame - 3, frames],
					"min_chain_commit_tick": beat, "cancel_into": cancels, "step": ComboRhythm.NORMAL_STEPS[index],
					"knockback": [[18, 0], [22, 0], [26, 0], [32, 0], [40, 0], [26, -15]][index]}
				# 不再静默覆写回 Stage 6 慢节奏 hitstop [5..14]，仅缺省补齐 BVN 节奏表。
				if not move.has("hitstop"): defaults["hitstop"] = [3, 3, 4, 4, 6, 10][index]
				if not move.has("hitstun"): defaults["hitstun"] = [20, 21, 22, 23, 26, 38][index]
				if not move.has("blockstun"): defaults["blockstun"] = [11, 11, 12, 13, 15, 18][index]
				move.merge(defaults, true)
				if index == 5:move["hitType"]=5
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
	plugins.load_optional()
	for group in move_data.heroes:
		for move in group.values():normalize_frames(move)
	for assist_move in move_data.assist:
		assist_move.hit_frames = assist_move.hit_frames.map(func(hit): return int(hit))
	plugins.apply_balance(move_data,combat_profiles,v5_rules,ids)
	apply_stage5a_rules()
	v5_rules.merge({"stage5b":true,"ground_velocity_world":13.5,"ground_back_velocity_world":10.5},true)
	var user_args: PackedStringArray = OS.get_cmdline_user_args()
	var baseline_qa="--stage5b-regression" in user_args
	if not baseline_qa:
		for id in combat_profiles:
			var definitions: Dictionary = combat_profiles[id].moves
			var base: Dictionary = move_data.heroes[ids.find(combat_profiles[id].base_id)]
			definitions["砍6"] = base["砍5"].merged(definitions["砍5"], true)
			definitions["砍6"].merge({"slot": "砍6", "move_id": id + ".j6", "name": "连斩·终式", "reach": 170.0}, true)
		plugins.merge_balance(move_data,combat_profiles,v5_rules,ids,plugins.load_json(plugins.BALANCE_CONFIG),true)
		apply_stage5c_rules()
	v5_rules["assist_cooldowns"] = move_data.assist.map(func(assist_move): return int(assist_move.cooldown_ticks))
	stage3c=read_data("res://data/config/stage3c-animation.json")
	scales=read_data("res://data/scale-table.json")
	if OS.is_debug_build() or "--log" in user_args or "--log" in OS.get_cmdline_args():
		ai_log=FileAccess.open("user://ai_60s.log",FileAccess.WRITE)
		combat_log=FileAccess.open("user://combat.log",FileAccess.WRITE)
	texture_filter=CanvasItem.TEXTURE_FILTER_NEAREST
	impact_audio=preload("res://combat_audio.gd").new()
	add_child(impact_audio)
	stages=read_data("res://data/stages.json")
	for stage_data_entry in stages:
		var surfaces: Array = []
		for surface in stage_data_entry.get("platforms", []):
			if surface is Dictionary and surface.get("one_way", false) == true and float(surface.get("x_min", INF)) < float(surface.get("x_max", -INF)) and float(surface.get("y_offset", 0)) < 0.0:
				surfaces.append(surface)
		stage_data_entry["platforms"] = surfaces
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
	register_manifest_fighters()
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
	pose.load_manifest_atlases()
	for move in move_data.assist:
		for field in ["effect_atlas", "impact_atlas"]:
			pose.load_manifest_atlas("res://assets/sprites/enhanced/", str(move.get(field, "")), "", 512, false)
		pose.load_manifest_atlas("res://assets/sprites/enhanced/", str(move.body_atlas), "", 256, false)
	var sword_cast_frames: Array = pixel_atlases.get("stage5c/E-vfx-assist-qin-five-swords", [])
	if sword_cast_frames.size() >= 3:
		# The second floating blade in R2 cell 2 has clear space on every side.
		var source: AtlasTexture = sword_cast_frames[2]
		var blade := AtlasTexture.new()
		blade.atlas = source.atlas
		blade.region = Rect2(source.region.position + Vector2(224, 44), Vector2(157, 70))
		blade.filter_clip = true
		pixel_atlases["assist/qin-flight"] = [blade]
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
	audio_settings.set_preview_callback(Callable(self, "_on_audio_preview"), AudioSettingsScript.DEFAULT_PREVIEW_THROTTLE_MS)
	source_rng.randomize()
	load_round_config()
	ui_router.setup(self)
	bind_settings_store(settings_store)
	get_window().size_changed.connect(display_ctrl.update_content_scale.bind(get_window()))
	ui_router.on_view_changed(view)
	build_menu()
	update_menu_audio()
	for arg in user_args:
		if arg.begins_with("--v4-captures="):call_deferred("capture_v4",arg.trim_prefix("--v4-captures="))
		if arg.begins_with("--v5-captures="):call_deferred("capture_v5",arg.trim_prefix("--v5-captures="))
		if arg.begins_with("--v5-perf="):call_deferred("perf_v5",arg.trim_prefix("--v5-perf="))
		if arg.begins_with("--v4-perf="):call_deferred("perf_v5",arg.trim_prefix("--v4-perf="))
	if "--self-test" in user_args or "--self-test" in OS.get_cmdline_args():call_deferred("self_test")
	if "--bench" in user_args:call_deferred("benchmark")
	for arg in user_args:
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
func register_manifest_fighters() -> void:
	fighter_registry = FighterRegistryScript.shared()
	var candidates: Array[String] = []
	for fid in fighter_registry.list_fighter_ids(false):
		if fid not in candidates:
			candidates.append(fid)
	var roster_path := "res://data/config/character-roster.json"
	if FileAccess.file_exists(roster_path):
		var parsed = read_data(roster_path)
		if parsed is Dictionary and parsed.get("characters") is Array:
			for entry in parsed["characters"]:
				if entry is Dictionary:
					var cid := str(entry.get("id", entry.get("base_id", "")))
					if not cid.is_empty() and cid not in candidates:
						candidates.append(cid)
	for fid in ids:
		var base_manifest = fighter_registry.get_manifest(str(fid))
		if base_manifest != null and base_manifest.is_valid():
			for form_dict in base_manifest.forms:
				var form_id := str(form_dict.get("id", str(fid)))
				combat_profiles[form_id] = base_manifest.build_profile_dict(form_id, combat_profiles)
	for cid in candidates:
		if cid in ids:
			continue
		var manifest = fighter_registry.get_manifest(cid)
		if manifest == null or not manifest.is_valid():
			continue
		ids.append(cid)
		var base_path := "res://data/" + cid + ".json"
		var alt_path := "res://data/" + cid + "2.json"
		if FileAccess.file_exists(base_path):
			var base = read_data(base_path)
			var alt = read_data(alt_path) if FileAccess.file_exists(alt_path) else base.duplicate(true)
			add_air_special(base, alt)
			add_v4_timeline(base)
			add_v4_timeline(alt)
			databases.append([base, alt])
		else:
			databases.append([])
		move_data.heroes.append({})
		for form_dict in manifest.forms:
			var form_id := str(form_dict.get("id", cid))
			if not combat_profiles.has(form_id):
				combat_profiles[form_id] = manifest.build_profile_dict(form_id, combat_profiles)

func _sync_bindings_from_controller() -> void:
	input_bindings.keyboard_bindings = [
		Array(input_bindings.keyboard_bindings[0]),
		Array(input_bindings.keyboard_bindings[1]),
	]
	joy_bindings = input_bindings.joypad_bindings.duplicate(true)

func load_round_config():
	var loaded: Dictionary = settings_store.load_into_subsystems(display_ctrl, audio_settings, input_bindings, training_settings)
	var round_loaded: Dictionary = loaded.get("round", {})
	for k in round_config:
		if round_loaded.has(k):
			round_config[k] = round_loaded[k]
	difficulty = clampi(int(round_loaded.get("difficulty", difficulty)), 0, 5)
	mix = Array(audio_settings.to_legacy_mix())
	_sync_bindings_from_controller()
	stage_motion = display_ctrl.stage_motion
	training_dummy = training_settings.dummy_behavior
	training_qi = training_settings.qi_start
	training_jumps = training_settings.air_jumps
	training_diagnostics = training_settings.show_hitboxes
	training_step_mode = training_settings.step_mode
	training_panel_open = training_settings.panel_open
	training_camera = training_settings.camera_preset
	training_distance = training_settings.get_distance()
	training_side = training_settings.player_side
	display_ctrl.apply(get_window())
	audio_settings.apply_to_combat_audio(impact_audio)

func save_round_config():
	var values = round_config.duplicate()
	values["difficulty"] = difficulty
	display_ctrl.set_stage_motion(stage_motion)
	audio_settings.from_legacy_mix(mix, true)
	save_user_config("settings.cfg", {
		"round": values,
		"volume": audio_settings.to_dict(),
		"display": display_ctrl.to_dict(),
		"training": training_settings.to_dict(),
	})

func change_round_config(index, direction: int = 1):
	match index:
		0:
			var tiers: Array = SettingsStoreScript.ROUND_HP_TIERS
			var current: int = SettingsStoreScript.sanitize_field("round", "hp", round_config.hp)
			round_config.hp = tiers[posmod(tiers.find(current) + direction, tiers.size())]
		1:difficulty=(difficulty+1)%6
		2:round_config.time=30 if round_config.time>=180 else mini(180,round_config.time+15 if round_config.time!=99 else 105)
		4:round_config.boxes=not round_config.boxes
		5:round_config.step=not round_config.step
		6:round_config.wins=1 if round_config.get("wins",2)==2 else 2
	save_round_config()

func save_settings():
	display_ctrl.set_stage_motion(stage_motion)
	var inp: Dictionary = input_bindings.to_dict()
	save_user_config("keys.cfg", {
		"keys": inp["keys"],
		"joypad": inp["joypad"],
		"display": {"motion": stage_motion},
	})

func save_user_config(name, changes):
	var result: int = settings_store.save_user_config(str(name), changes)
	settings_pending = settings_store.pending_writes.duplicate(true)
	settings_feedback = settings_store.last_feedback
	build_menu()
	return result

func _on_audio_preview(channel_key: String, eff_vol: int) -> void:
	if DisplayServer.get_name() == "headless" or view != "settings" or eff_vol <= 0:
		return
	match channel_key:
		"bgm":
			impact_audio.play_bgm("title", false)
		"voice":
			impact_audio.play_voice("fy_phase2", 60)
		_:
			if ui_router != null:
				ui_router.play_sfx("confirm", eff_vol)

func set_volume(index,value,persist=true):
	var ch_idx: int = clampi(int(index), 0, 2)
	audio_settings.set_volume(ch_idx + 1, int(value), true)
	mix = Array(audio_settings.to_legacy_mix())
	audio_settings.apply_to_combat_audio(impact_audio)
	if persist:save_round_config()
	queue_redraw()
	if ui_router!=null:ui_router.queue_redraw()

func set_master_volume(value: int, persist: bool = true) -> void:
	audio_settings.set_volume(AudioSettingsScript.Channel.MASTER, value, true)
	audio_settings.apply_to_combat_audio(impact_audio)
	if persist:
		save_round_config()
	queue_redraw()
	if ui_router != null:
		ui_router.queue_redraw()

func toggle_audio_mute(persist: bool = true) -> void:
	audio_settings.toggle_muted()
	audio_settings.apply_to_combat_audio(impact_audio)
	if persist:
		save_round_config()
	queue_redraw()
	if ui_router != null:
		ui_router.queue_redraw()

func key_label_for(side: int, slot: int) -> String:
	return InputBindingsScript.format_key_short(int(bindings[side][slot]))

func joy_label_for(side: int, slot: int) -> String:
	var entry = input_bindings.joypad_bindings[side][slot]
	if entry is Dictionary:
		var kind := str(entry.get("type", "none"))
		if kind == "button":
			var btn := int(entry.get("button", -1))
			match btn:
				JOY_BUTTON_A: return "A"
				JOY_BUTTON_B: return "B"
				JOY_BUTTON_X: return "X"
				JOY_BUTTON_Y: return "Y"
				JOY_BUTTON_LEFT_SHOULDER: return "LB"
				JOY_BUTTON_RIGHT_SHOULDER: return "RB"
				JOY_BUTTON_DPAD_UP: return "D↑"
				JOY_BUTTON_DPAD_DOWN: return "D↓"
				JOY_BUTTON_DPAD_LEFT: return "D←"
				JOY_BUTTON_DPAD_RIGHT: return "D→"
				JOY_BUTTON_START: return "ST"
				JOY_BUTTON_BACK: return "BK"
				_: return "B%d" % btn
		elif kind == "axis":
			var ax := int(entry.get("axis", -1))
			var dir := int(entry.get("direction", 1))
			match ax:
				JOY_AXIS_LEFT_X: return "L→" if dir > 0 else "L←"
				JOY_AXIS_LEFT_Y: return "L↓" if dir > 0 else "L↑"
				JOY_AXIS_RIGHT_X: return "R→" if dir > 0 else "R←"
				JOY_AXIS_RIGHT_Y: return "R↓" if dir > 0 else "R↑"
				JOY_AXIS_TRIGGER_LEFT: return "LT"
				JOY_AXIS_TRIGGER_RIGHT: return "RT"
				_: return "A%d" % ax
		return "—"
	return InputBindingsScript.format_binding_short(entry)

func bind_settings_store(store) -> void:
	if store != null:
		settings_store = store
	if ui_router != null:
		ui_router.bind_settings_store(settings_store)

func toggle_fullscreen() -> void:
	display_ctrl.toggle_fullscreen(get_window(), true)
	save_round_config()
	if ui_router != null:
		ui_router.settings_modal.sync_from_arena(self)
		ui_router.queue_redraw()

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
	for entry in stages:
		if entry.get("preview", "") != "":cache_pixel(entry.preview)
		for key in entry.get("layers", {}).get("keys", []):cache_pixel(key)
		for platform in entry.get("platforms", []):
			if platform.get("art", "") != "":cache_pixel(platform.art)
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

func awakening_key_label(side: int) -> String:
	var labels := PackedStringArray()
	for action in ["attack", "jump"]:
		var slot: int = KEYS.find(action)
		var code: int = int(bindings[side][slot])
		var label := key_label_for(side, slot)
		labels.append(label.trim_prefix("Num") if code >= KEY_KP_0 and code <= KEY_KP_9 else label)
	return "+".join(labels)

func mugshot(id):
	return "faces/"+id if pics.has("faces/"+id) else "face_"+id

func stage_picture(index):
	var id=stages[index].id
	if stages[index].has("preview"):return stages[index].preview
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
	if settings_drag_channel>=0 or (ui_router!=null and not ui_router.settings_modal.drag_mode.is_empty()):
		settings_drag_channel=-1
		if ui_router!=null:
			ui_router.handle_mouse_release()
		else:
			save_round_config()
	view=dest
	held=[{},{}]
	Input.set_default_cursor_shape(Input.CURSOR_ARROW)
	selected=0
	rebinding=-1
	if input_bindings.is_rebinding():
		input_bindings.cancel_rebind()
	input_bindings.reset_axis_states()
	taps=[{},{}]
	step_request=false
	if ui_router!=null:ui_router.on_view_changed(dest)
	build_menu()
	update_menu_audio()
	queue_redraw()
	if ui_router!=null:ui_router.queue_redraw()
func item(label,x,y,w,h,cmd):menu.append([label,Rect2(x,y,w,h),cmd])
func build_menu():
	if ui_router != null and ui_router.arena == self:
		menu = ui_router.build_menu()
	else:
		menu = []
	if menu.is_empty():selected=0
	else:selected=clampi(selected,0,menu.size()-1)
	if ui_router != null:ui_router.queue_redraw()

func dispatch(cmd):
	var click=sounds[0]
	if ui_router != null:
		ui_router.play_sfx("back" if cmd == "back" else "confirm", mix[1])
	elif DisplayServer.get_name()!="headless" and mix[1]>0:
		click.play()
	if ui_router != null and ui_router.handle_command(cmd):
		queue_redraw()
		ui_router.queue_redraw()
		return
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
			if ui_router != null:
				ui_router.select_view.reset(self, ui_router)
			go("select")
		"start":
			held=[{},{}]
			loading_frames=10
			go("loading")
		"stage_prev","stage_next":
			selected_stage=posmod(selected_stage+(1 if cmd=="stage_next" else -1),stages.size()+1)
			build_menu()
		"settings":
			settings_from=view
			go("settings")
		"match":
			match_from=view
			go("match")
		"select":go("select")
		"motion":
			stage_motion=not stage_motion
			display_ctrl.set_stage_motion(stage_motion)
			save_settings()
			save_round_config()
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
		"resume":resume_match()
		"move_side":
			move_list_side=1-move_list_side
			build_menu()
		"move_page":
			move_list_page=(move_list_page+1)%5
			build_menu()
		"undo_keys":
			var undo_res: Dictionary = input_bindings.undo()
			_sync_bindings_from_controller()
			if undo_res.ok:
				save_settings()
				if settings_pending.is_empty():
					settings_feedback = str(undo_res.message)
			else:
				settings_feedback = str(undo_res.message)
		"default_keys":
			var def_res: Dictionary = input_bindings.restore_defaults("all")
			_sync_bindings_from_controller()
			save_settings()
			if settings_pending.is_empty():
				settings_feedback = str(def_res.message)
		"retry_settings":
			settings_store.retry_pending()
			settings_pending = settings_store.pending_writes.duplicate(true)
			settings_feedback = settings_store.last_feedback
		_:
			if cmd.begins_with("rule"):
				change_round_config(int(cmd.trim_prefix("rule")))
			elif cmd.begins_with("pick"):
				var roster_n: int = ui_router.get_roster().size() if ui_router != null else ids.size()
				select_heroes[selected_slot] = clampi(int(cmd.trim_prefix("pick")), 0, roster_n)
			elif cmd.begins_with("assist"):
				supports[selected_slot] = clampi(int(cmd.trim_prefix("assist")), 0, ASSIST_NAMES.size() - 1)
			elif cmd.begins_with("slot"):
				selected_slot = clampi(int(cmd.trim_prefix("slot")), 0, 1)
			elif cmd.begins_with("bind"):
				rebinding = clampi(int(cmd.trim_prefix("bind")), 0, KEYS.size() - 1)
				input_bindings.begin_rebind(bind_side, rebinding, "any")
				settings_feedback = input_bindings.last_feedback
				build_menu()
			elif cmd.begins_with("lower"):
				var ch := clampi(int(cmd.trim_prefix("lower")), 0, mix.size() - 1)
				set_volume(ch, mix[ch] - 10, true)
			elif cmd.begins_with("raise"):
				var ch := clampi(int(cmd.trim_prefix("raise")), 0, mix.size() - 1)
				set_volume(ch, mix[ch] + 10, true)
			build_menu()
	queue_redraw()
	if ui_router != null:ui_router.queue_redraw()

func _apply_player_input(side: int, input: String, pressed: bool) -> void:
	held[side][input]=pressed
	if pressed:
		taps[side][input]=true
		if input in ["attack","skill","super"]:
			for direction in ["up","down","left","right"]:
				if held[side].get(direction,false):taps[side][direction]=true

func _process_rebind_capture(e: InputEvent) -> bool:
	if rebinding < 0:
		return false
	if not input_bindings.is_rebinding():
		input_bindings.begin_rebind(bind_side, rebinding, "any")
	var res: Dictionary = input_bindings.handle_rebind_event(e)
	var status: String = str(res.get("status", ""))
	if status == "ignored":
		return true
	if status in ["conflict", "reserved"]:
		settings_feedback = str(res.get("message", ""))
		if ui_router != null:
			ui_router.play_sfx("error", mix[1])
		build_menu()
		queue_redraw()
		return true
	if status in ["bound", "swapped"]:
		_sync_bindings_from_controller()
		rebinding = -1
		save_settings()
		if settings_pending.is_empty():
			settings_feedback = str(res.get("message", "已保存"))
		if ui_router != null:
			ui_router.play_sfx("confirm", mix[1])
		build_menu()
		queue_redraw()
		return true
	if status in ["cancelled", "unchanged"]:
		rebinding = -1
		settings_feedback = str(res.get("message", ""))
		build_menu()
		queue_redraw()
		return true
	return true

func _handle_joypad_input(e: InputEvent) -> void:
	var side := clampi(e.device, 0, 1)
	if rebinding >= 0:
		if e is InputEventJoypadButton and e.pressed and int(e.button_index) == JOY_BUTTON_BACK:
			input_bindings.cancel_rebind()
			rebinding = -1
			settings_feedback = "已取消改键"
			build_menu()
			queue_redraw()
			return
		_process_rebind_capture(e)
		return
	if e is InputEventJoypadButton:
		var btn := int(e.button_index)
		if view == "fight":
			if e.pressed and btn == JOY_BUTTON_START:
				go("pause")
				return
			var eval_res: Dictionary = input_bindings.evaluate_event(e, held, taps)
			if not eval_res.get("matched", false):
				match btn:
					JOY_BUTTON_DPAD_UP: _apply_player_input(side, "up", e.pressed)
					JOY_BUTTON_DPAD_DOWN: _apply_player_input(side, "down", e.pressed)
					JOY_BUTTON_DPAD_LEFT: _apply_player_input(side, "left", e.pressed)
					JOY_BUTTON_DPAD_RIGHT: _apply_player_input(side, "right", e.pressed)
			return
		if not e.pressed:
			return
		if view == "select" and ui_router != null:
			var selection = ui_router.select_view
			match btn:
				JOY_BUTTON_A, JOY_BUTTON_START: selection.act(self, ui_router, side, Vector2i.ZERO, 1)
				JOY_BUTTON_B: selection.act(self, ui_router, side, Vector2i.ZERO, -1)
				JOY_BUTTON_DPAD_UP: selection.act(self, ui_router, side, Vector2i.UP)
				JOY_BUTTON_DPAD_DOWN: selection.act(self, ui_router, side, Vector2i.DOWN)
				JOY_BUTTON_DPAD_LEFT: selection.act(self, ui_router, side, Vector2i.LEFT)
				JOY_BUTTON_DPAD_RIGHT: selection.act(self, ui_router, side, Vector2i.RIGHT)
				JOY_BUTTON_BACK: dispatch("back")
				_: pass
			return
		if btn == JOY_BUTTON_LEFT_SHOULDER and ui_router != null and ui_router.handle_tab_step(-1):
			queue_redraw()
			return
		if btn == JOY_BUTTON_RIGHT_SHOULDER and ui_router != null and ui_router.handle_tab_step(1):
			queue_redraw()
			return
		if btn == JOY_BUTTON_B or (btn == JOY_BUTTON_START and view == "pause"):
			if view == "pause":resume_match()
			else:dispatch("back")
			return
		if not menu.is_empty():
			if btn == JOY_BUTTON_A or btn == JOY_BUTTON_START:
				dispatch(menu[selected][2])
			elif btn in [JOY_BUTTON_DPAD_DOWN, JOY_BUTTON_DPAD_RIGHT, JOY_BUTTON_DPAD_UP, JOY_BUTTON_DPAD_LEFT]:
				var delta := 1 if btn in [JOY_BUTTON_DPAD_DOWN, JOY_BUTTON_DPAD_RIGHT] else -1
				selected = posmod(selected + delta, menu.size())
				queue_redraw()
				if ui_router != null:ui_router.queue_redraw()
		return
	if e is InputEventJoypadMotion:
		if view == "fight":
			input_bindings.evaluate_event(e, held, taps)
			return
		var deadzone: float = input_bindings.axis_deadzone
		if e.axis == JOY_AXIS_LEFT_X:
			var nx := -1 if e.axis_value < -deadzone else (1 if e.axis_value > deadzone else 0)
			if nx == int(_joy_axis_dir[side].x):
				return
			_joy_axis_dir[side].x = nx
			if nx != 0 and view == "select" and ui_router != null:
				ui_router.select_view.act(self, ui_router, side, Vector2i(nx, 0))
				return
			if nx != 0 and not menu.is_empty():
				selected = posmod(selected + (1 if nx > 0 else -1), menu.size())
				queue_redraw()
				if ui_router != null:ui_router.queue_redraw()
		elif e.axis == JOY_AXIS_LEFT_Y:
			var ny := -1 if e.axis_value < -deadzone else (1 if e.axis_value > deadzone else 0)
			if ny == int(_joy_axis_dir[side].y):
				return
			_joy_axis_dir[side].y = ny
			if ny != 0 and view == "select" and ui_router != null:
				ui_router.select_view.act(self, ui_router, side, Vector2i(0, ny))
				return
			if ny != 0 and not menu.is_empty():
				selected = posmod(selected + (1 if ny > 0 else -1), menu.size())
				queue_redraw()
				if ui_router != null:ui_router.queue_redraw()

func _input(e):
	if e is InputEventMouse and ui_router != null:
		var offset: Vector2 = ui_router.panel_offset()
		if view == "fight":
			offset.y = 0.0
		if offset != Vector2.ZERO:
			e = e.duplicate()
			e.position -= offset
	if e is InputEventJoypadButton or e is InputEventJoypadMotion:
		_handle_joypad_input(e)
		return
	if e is InputEventMouse and rebinding>=0:return
	if settings_drag_channel>=0 or (ui_router!=null and not ui_router.settings_modal.drag_mode.is_empty()):
		if e is InputEventMouseMotion:
			if ui_router!=null and ui_router.handle_mouse_motion(e.position):
				return
			if settings_drag_channel>=0:
				set_volume(settings_drag_channel,slider_value(e.position.x),false)
			return
		if e is InputEventMouseButton and e.button_index==MOUSE_BUTTON_LEFT and not e.pressed:
			settings_drag_channel=-1
			if ui_router!=null:
				ui_router.handle_mouse_release()
			else:
				save_round_config()
			return
	if e is InputEventMouseMotion and view!="fight":
		var over: bool = ui_router != null and ui_router.is_over_interactive(e.position)
		for n in menu.size():
			if menu[n][1].has_point(e.position):
				selected=n
				over=true
				break
		Input.set_default_cursor_shape(Input.CURSOR_POINTING_HAND if over else Input.CURSOR_ARROW)
		queue_redraw()
		if ui_router != null:ui_router.queue_redraw()
	if e is InputEventMouseButton and e.button_index==MOUSE_BUTTON_LEFT and e.pressed:
		if ui_router != null and ui_router.handle_click(e.position):
			queue_redraw()
			return
		if view!="fight":
			for m in menu:
				if m[1].has_point(e.position):
					dispatch(m[2])
					break
	if e is InputEventMouseButton and e.button_index==MOUSE_BUTTON_RIGHT and e.pressed and view=="select" and ui_router != null:
		ui_router.select_view.act(self, ui_router, selected_slot, Vector2i.ZERO, -1)
		return
	if not e is InputEventKey:return
	if view == "select" and ui_router != null and ui_router.select_view.handle_direction_event(self, ui_router, e):
		return
	if e.echo:return
	var code=e.keycode
	if view=="select" and e.pressed and code==KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		dispatch("back")
		return
	if view == "select" and e.physical_keycode in [KEY_KP_1, KEY_KP_2]:
		code=e.physical_keycode
	if rebinding>=0 and e.pressed:
		_process_rebind_capture(e)
		return
	if e.pressed and (code in [KEY_ENTER, KEY_KP_ENTER] and e.alt_pressed):
		toggle_fullscreen()
		return
	if code==KEY_F11 and e.pressed and not (view=="fight" and training):
		toggle_fullscreen()
		return
	if view=="fight":
		if e.pressed and code==KEY_ESCAPE:
			if training and training_step_mode:
				resume_match()
			else:
				go("pause")
			return
		if training and e.pressed and training_key(code):return
		input_bindings.evaluate_event(e, held, taps)
		if code==KEY_6 and e.pressed:taps[0]["assist_alt"]=true
		if code==KEY_KP_7 and e.pressed:taps[1]["assist_alt"]=true
		if code==KEY_F2 and e.pressed:step_request=true
	if not e.pressed:return
	if view == "select" and ui_router != null and ui_router.select_view.handle_key(self, ui_router, code):
		return
	if code in [KEY_Q, KEY_E] and view in ["settings", "pause"] and ui_router != null:
		if ui_router.handle_tab_step(-1 if code == KEY_Q else 1):
			queue_redraw()
			return
	if code==KEY_ESCAPE:
		match view:
			"fight":go("pause")
			"pause":resume_match()
			_:dispatch("back")
	elif view!="fight" and not menu.is_empty():
		if code in [KEY_ENTER,KEY_SPACE,KEY_KP_ENTER]:dispatch(menu[selected][2])
		elif view in ["settings", "pause"] and code in [KEY_LEFT, KEY_RIGHT] and menu[selected][2] == "rule0":
			change_round_config(0, -1 if code == KEY_LEFT else 1)
			build_menu()
		elif code in [KEY_DOWN,KEY_RIGHT,KEY_UP,KEY_LEFT]:
			selected=posmod(selected+(1 if code in [KEY_DOWN,KEY_RIGHT] else -1),menu.size())
	queue_redraw()
	if ui_router != null:ui_router.queue_redraw()



func _notification(what):
	if what==NOTIFICATION_APPLICATION_FOCUS_OUT and not diagnostic_mode:
		if ui_router != null:ui_router.select_view.clear_repeat()
		held=[{},{}]
		taps=[{},{}]
		if view=="fight":go("pause")
func begin_match():
	held=[{},{}]
	taps=[{},{}]
	var seed_rng: RandomNumberGenerator = RandomNumberGenerator.new()
	seed_rng.randomize()
	match_seed=seed_rng.randi()
	var roster_count: int = ui_router.get_roster().size() if ui_router != null else ids.size()
	chosen=select_heroes.duplicate()
	var playable: Array[int] = []
	var roster: Array = ui_router.get_roster() if ui_router != null else []
	for i in roster_count:
		if ui_router == null or bool(roster[i].get("unlocked", true)):
			playable.append(i)
	for s in 2:
		var pick_idx := int(chosen[s])
		if pick_idx not in playable:
			pick_idx = playable[seed_rng.randi_range(0, playable.size() - 1)] if not playable.is_empty() else 0
		chosen[s] = ui_router.resolve_fighter_index(pick_idx) if ui_router != null else clampi(pick_idx, 0, ids.size() - 1)
	stage_index=seed_rng.randi_range(0,stages.size()-1) if selected_stage==stages.size() else selected_stage
	match_config=[1,round_config.hp,round_config.time,0,round_config.get("wins",2),mode,difficulty]
	stage_data=stages[stage_index]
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
		go("result")
	else:
		round_index+=1
		new_round([fighters[0].qi,fighters[1].qi])

func new_round(carry=[]):
	sword_events.clear()
	ranged_rain_locks = [{}, {}]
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
	var qe: Dictionary = Fighter.resolve_qi_economy(v5_rules)
	var start_qi: float = float(qe.get("start_qi", 0.0))
	var carry_ratio: float = float(qe.get("round_carry_ratio", 0.65))
	var max_qi: float = float(qe.get("max_qi", 300.0))
	for s in 2:
		var hero_index=clampi(int(chosen[s]),0,ids.size()-1)
		var f=Fighter.new(hero_index,databases[hero_index],stage_data.spawn[s][0],move_data.heroes[hero_index],combat_profiles,ids[hero_index])
		f.locomotion.run_strides=run_strides
		f.hp_max=1000.0*(match_config[1] if arcade_match else round_config.hp)/100.0
		f.hp=f.hp_max
		f.movement=v5_rules.duplicate(true)
		f.sync_guard_config(true)
		if v5_rules.get("stage5a",false):
			f.qi=clampf(maxf(start_qi,float(carry[s])*carry_ratio) if not carry.is_empty() else start_qi,0.0,max_qi)
		else:
			f.qi=float(carry[s])*0.5 if not carry.is_empty() else (float(match_config[3]) if arcade_match else 0.0)
		f.world_top=f.movement.world_top
		f.pushbox_half_width=f.movement.pushbox_half_width
		if f.movement.get("stage5c", false):
			f.pushbox_half_width = minf(f.pushbox_half_width, 28.0)
		f.left_edge=stage_data.left
		f.right_edge=stage_data.right
		f.platforms=stage_data.get("platforms", [])
		f.platform_jump_velocity=float(stage_data.get("platform_jump_velocity", -34.0))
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
	camera_rig.reset_state()
	shake=0.0
	shake_offset=Vector2.ZERO
	camera=(fighters[0].x+fighters[1].x)*0.5
	camera_y=0.0
	zoom_factor=0.94
	fx.clear()
	front_vfx.clear()
	phase_scene={}
	impact_audio.duck_ticks=0
	impact_audio.clear_events()
	impact_audio.stop_voice()
	impact_audio.play_bgm("fight",true)
	shots.clear()
	summons.clear()
	for ally in allies:
		free_assist_visuals(ally)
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
	flash_behind_fighters=false
	freeze_ticks=0
	solve_pushbox(fighters[0],fighters[1],fighters[0].x<fighters[1].x)
	for f in fighters:
		f.snapshot_prev_render_pos()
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

func ai_record(action: String) -> void:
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
func _process(_delta: float) -> void:
	if view != "fight" or fighters.is_empty() or not is_physics_processing() or DisplayServer.get_name() == "headless":
		render_interp_alpha = 1.0
		return
	var step_mode: bool = training_step_mode if training else bool(round_config.get("step", false))
	if step_mode or freeze_ticks > 0 or theater.is_freezing():
		render_interp_alpha = 1.0
		return
	render_interp_alpha = clampf(Engine.get_physics_interpolation_fraction(), 0.0, 1.0)
	queue_redraw()

func get_shot_render_pos(shot: Dictionary) -> Vector2:
	var sx: float = float(shot.get("x", 0.0))
	var sy: float = float(shot.get("y", 0.0))
	if render_interp_alpha >= 0.999 or not shot.has("prev_x"):
		return Vector2(sx, sy)
	var px: float = float(shot.get("prev_x", sx))
	var py: float = float(shot.get("prev_y", sy))
	if absf(sx - px) > 120.0 or absf(sy - py) > 120.0:
		return Vector2(sx, sy)
	return Vector2(lerpf(px, sx, render_interp_alpha), lerpf(py, sy, render_interp_alpha))

func _snapshot_render_positions() -> void:
	for f in fighters:
		f.snapshot_prev_render_pos()
	for shot in shots:
		shot["prev_x"] = float(shot.get("x", 0.0))
		shot["prev_y"] = float(shot.get("y", 0.0))

func _physics_process(_dt):
	advance_match()
	impact_audio.tick_audio(duck_frames>0)

func advance_match():
	ui_clock_ms = Time.get_ticks_msec()
	tick+=1
	if view not in ["fight", "loading"]:
		if ui_router != null:
			ui_router.step_ui(1.0 / 60.0)
		queue_redraw()
		return
	if view=="loading":
		loading_frames-=1
		if loading_frames<=0:begin_match()
	if view=="fight":
		if round_intro_ticks>0:
			round_intro_ticks-=1
			taps=[{},{}]
			_snapshot_render_positions()
			advance_visuals()
			queue_redraw()
			return
		if round_over_ticks>0:
			round_over_ticks-=1
			if round_over_ticks==0:settle_round()
			else:
				_snapshot_render_positions()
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
		var step_mode: bool = training_step_mode if training else bool(round_config.step)
		if step_mode:
			if not step_request:return
			step_request=false
		if theater.is_freezing():
			_snapshot_render_positions()
			advance_theater()
			return
		theater_state=theater.step_theater()
		if freeze_ticks>0:
			freeze_ticks-=1
			_snapshot_render_positions()
			advance_visuals(false,true)
			queue_redraw()
			return
		if slow_frames>0:
			slow_frames-=1
			if slow_frames%3!=0:
				_snapshot_render_positions()
				advance_visuals()
				queue_redraw()
				return
		_snapshot_render_positions()
		time_left-=1
		trace_tick+=1
		impact_audio.simulation_step=trace_tick
		var left_first=fighters[0].x<fighters[1].x

		var input_hold=held.duplicate()
		var input_taps=taps.duplicate()
		if mode==0 and not training:
			decide_cpu(fighters[1],fighters[0])
			input_hold[1]=ai_hold
			input_taps[1]=pressed_ai
		if training:
			update_training_dummy(input_hold, input_taps)
			for s in 2:
				if not input_taps[s].is_empty():training_inputs[s]="+".join(input_taps[s].keys())
		var super_side=-1
		var super_tier=0
		var stage5c=fighters[0].movement.get("stage5c",false)
		for s in 2:
			var f=fighters[s]
			var cast_before=f.cast_serial
			var action_before=f.action
			f.update_input(fighters[1-s],input_hold[s],input_taps[s])
			if stage5c and f.cast_serial!=cast_before and Fighter.SUPER_QI_COST.has(f.action):
				var tier=2 if (int(f.move.get("qi", 0)) >= 300 if f.get_combat_config().get("explicit_super_costs", false) else f.action == "超必杀") else 1
				if tier>super_tier:
					super_side=s
					super_tier=tier
			if training and s==training_side:trace_training_input(f,input_hold[s],input_taps[s],cast_before,action_before)
		taps=[{},{}]
		if super_side>=0:
			var caster=fighters[super_side]
			theater.trigger_super_freeze("p%d:%s"%[super_side+1,caster.profile_id],super_tier,caster.display_name, str(caster.get_vfx_config().get("cutin_style", "")))
			theater.set_freeze_focus(caster.x)
			var freeze_id := "%d:%d:freeze" % [super_side, caster.cast_serial]
			if uses_form_audio(caster):
				impact_audio.play_form_move(caster.profile_id, caster.action, caster.move, "freeze", freeze_id)
			else:
				impact_audio.play_effect("super_freeze", freeze_id)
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
			if training:
				var in_combo_or_stun: bool = f.stun > 0 or f.combo_time > 0 or fighters[1 - s].combo_time > 0 or f.elapsed > 0
				if training_settings.hp_regen_mode == TrainingSettingsScript.HpRegenMode.INSTANT_BVN and training_settings.unkillable and training_settings.qi_mode == TrainingSettingsScript.QiMode.AUTO_MAX:
					f.hp = maxf(1.0, f.hp)
					if not in_combo_or_stun:
						f.hp = minf(f.hp_max, f.hp + 45.0)
					f.replenish_training_resources()
				else:
					var res_step: Dictionary = training_settings.compute_resource_step(f.hp, f.hp_max, f.qi, 300.0, in_combo_or_stun, 60)
					f.hp = float(res_step["hp"])
					f.replenish_training_resources()
					f.qi = float(res_step["qi"])
			else:
				f.revive()
				var threshold: float = float(f.profile.transform_rule.cpu_hp_threshold if not f.get_transform_config().has("awakening_form") or f.uses_river_parry() else 0.0)
				var can_cpu_transform: bool = f.stun <= 0 and not f.is_airborne() and f.impact_hold <= 0 and f.action not in ["击飞", "击飞_落", "击飞_弹", "被打", "倒地", "击飞_倒"]
				if s==1 and mode==0 and threshold>0 and f.hp<f.hp_max*threshold and can_cpu_transform:
					f.transform_now()
					f.signal_fx.append(["cut","万解"])
			effects(s)
		solve_pushbox(fighters[0],fighters[1],facing_order)
		update_camera()
		advance_visuals(true)
		if training:
			time_left=current_time*60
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
	if not f.is_melee_slot(slot) or is_ranged_normal(f.move):return Rect2()
	var hits: Array=f.move.get("hit_frames",[])
	var near=hits.any(func(frame):return absi(int(frame)-f.elapsed-1)<=theater.CLASH_WINDOW)
	if not near:return Rect2()
	if f.is_normal_slot(slot):return normal_reach_box(f,slot)
	var reach=float(f.move.get("reach",122.0))
	var left=f.x+10.0 if f.face>0 else f.x-reach
	return Rect2(left,f.y-98.0,reach-10.0,78.0)

func melee_clash_active(f) -> bool:
	if f.is_normal_slot(f.action):return normal_box(f).has_area()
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
	var qe: Dictionary = Fighter.resolve_qi_economy(v5_rules)
	var clash_qi: float = float(qe.get("clash_qi", 24.0))
	var max_qi: float = float(qe.get("max_qi", 300.0))
	for f in fighters:
		f.x=clampf(f.x-direction*theater.CLASH_PUSHBACK,f.left_edge,f.right_edge)
		f.vx=0.0
		f.qi=minf(max_qi,f.qi+clash_qi)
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
	if not f.is_normal_slot(slot) or is_ranged_normal(f.move):return Rect2()
	if f.move.get("hit_frames",[]).is_empty():return Rect2()
	var step=int(f.move.hit_frames[0])
	if f.elapsed+1<step or f.elapsed+1>=step+normal_active_length(f):return Rect2()
	return normal_reach_box(f,slot)

func normal_active_length(f) -> int:
	return maxi(4, int(f.move.get("active", 4))) if f.movement.get("stage5c",false) else 4

func normal_reach_box(f,slot):
	var reach_scale: float = f.get_normal_reach_scale()
	var height_scale: float = f.get_normal_height_scale()
	var segment: int = f.get_normal_slots().find(slot)
	if segment < 0:return Rect2()
	var range_idx: int = mini(segment, f.movement.normal_ranges.size() - 1)
	var base_reach: float = float(f.move.get("reach", f.movement.normal_ranges[range_idx]))
	var reach: float = base_reach * reach_scale
	if f.move.has("blade_tip_reference_x"):
		var atlas := "E-%s-j%d" % [f.profile_id, segment + 1]
		var peak := int(f.move.get("contact_cell", f.get_peak_cell(segment + 1)))
		var sample: Dictionary = pose.stage5c_sample(atlas, peak)
		if sample.has("weapon"):
			var extension: float = sample.weapon.x - float(f.move.blade_tip_reference_x)
			reach += clampf(extension * float(sample.atlas_scale), 0.0, 18.0)
	if f.movement.get("stage5c", false) and not f.move.has("blade_tip_reference_x"):
		var contact_range: float = (Fighter.NORMAL_FIRST_CONTACT_RANGE if segment == 0 else Fighter.NORMAL_FOLLOW_CONTACT_RANGE) * reach_scale
		# The strike stops at the leading side of the target's torso, scaled by form normal_reach_scale.
		reach = minf(reach, contact_range - 24.0)
	var base_top: float = float(f.move.get("normal_top", -96.0))
	var base_height: float = float(f.move.get("normal_height", 67.0))
	if height_scale > 1.0:
		base_height = maxf(67.0, base_height)
	var scaled_height: float = base_height * height_scale
	var scaled_top: float = base_top - (scaled_height - base_height) * 0.78
	var x: float = f.x + 10.0 if f.face > 0 else f.x - reach
	return Rect2(x, f.y + scaled_top, maxf(1.0, reach - 10.0), scaled_height)

func torso_box(f):
	if f.action in ["击飞_倒","起身"] and f.invul>0:return Rect2()
	if f.action=="击飞_倒":return Rect2(f.x-36,f.y-37,72,34)
	if f.action.begins_with("防御") or f.action=="砍技1":return Rect2(f.x-27,f.y-80,54,61)
	if f.is_airborne():return Rect2(f.x-25,f.y-104,50,83)
	var height=float(f.profile.hud_theme.torso_height)
	return Rect2(f.x-27,f.y-height,54,height-16)

func solve_pushbox(a,b,was_left):
	var colliding: bool = a.pass_through_frames <= 0 and b.pass_through_frames <= 0 \
		and absf(a.y-b.y) < float(v5_rules.get("pushbox_height",125))
	var width=a.pushbox_half_width+b.pushbox_half_width
	var left=a if a.x<b.x or (is_equal_approx(a.x,b.x) and was_left) else b
	var right=b if left==a else a
	if colliding and right.x-left.x<width:
		var center=(left.x+right.x)*0.5
		left.x=center-width*0.5
		right.x=center+width*0.5
		if left.x<left.left_edge:
			left.x=left.left_edge
			right.x=left.x+width
		if right.x>right.right_edge:
			right.x=right.right_edge
			left.x=right.x-width
	if not diagnostic_mode:
		var max_sep := minf(920.0, 712.0 / maxf(zoom_factor, 0.75))
		if right.x - left.x > max_sep:
			var center: float = (left.x + right.x) * 0.5
			left.x = clampf(center - max_sep * 0.5, left.left_edge, left.right_edge)
			right.x = clampf(center + max_sep * 0.5, right.left_edge, right.right_edge)
	if colliding:
		minimum_spacing=minf(minimum_spacing,absf(a.x-b.x))

func strike_hit(a,b,hit):
	hit=hit.duplicate()
	hit.audio_cast=a.cast_serial
	hit.audio_segment="melee:%d"%a.elapsed
	var slot: String = str(hit.get("slot", a.action))
	if a.movement.get("stage5c", false) and a.is_melee_slot(slot):
		var body_plane_x: float = clampf(b.x - float(a.face) * 14.0, minf(a.x, b.x), maxf(a.x, b.x))
		hit.contact_point = Vector2(body_plane_x, b.y - 58.0)
	elif not hit.has("contact_point"):
		hit.contact_point=Vector2(lerpf(a.x,b.x,0.72),b.y-58)
	if not b.take_hit(a,hit):return false
	if b.clean_hit:
		var edge_gap: float = minf(b.x-b.left_edge,b.right_edge-b.x)
		if b.movement.get("stage5c",false):
			if b.y>=0.0 and edge_gap<24.0:
				a.vx=-float(a.face)*maxf(absf(b.vx)*0.85,4.5)
		elif edge_gap<12.0:
			a.vx=-a.face*4.5
			b.vx=0
	return true

func stage3b_event(name,fields):
	var event=fields.duplicate()
	event.merge({"event":name,"tick":trace_tick})
	if diagnostic_mode:stage3b_events.append(event)
	write_log("stage3b "+JSON.stringify(event))

func is_ranged_normal(move: Dictionary) -> bool:
	return str(move.get("ranged_mode", "")) in [
		"projectile", "twin_projectile", "ground_chain", "pierce_wheel", "target_pillar", "sword_rain", "air_fan",
	]

func uses_form_audio(fighter) -> bool:
	return fighter.movement.get("stage5c", false) and impact_audio.supports_form_audio(fighter.profile_id)

func play_form_release(side: int, fighter, move: Dictionary, segment: int) -> void:
	impact_audio.play_form_move(fighter.profile_id, str(move.get("slot", fighter.action)), move, "release",
		"%d:%d:release:%d" % [side, fighter.cast_serial, segment], segment)

func resolve_strike(a,b):
	if a.stun>0:return
	if is_ranged_normal(a.move):
		spawn_ranged_normal(fighters.find(a), a, b)
		return
	var slot=str(a.move.get("slot",""))
	var chain: Array = a.get_normal_slots()
	var segment := chain.find(slot)
	if segment >= 0:
		var strike=normal_box(a)
		var echo_ticks: Array = a.move.get("echo_hit_ticks", [])
		var echo_hit: bool = a.elapsed + 1 in echo_ticks
		var hit_frames: Array = a.move.get("hit_frames", [])
		if uses_form_audio(a) and (echo_hit or (not hit_frames.is_empty() and a.elapsed + 1 == int(hit_frames[0]))):
			play_form_release(fighters.find(a), a, a.move, a.elapsed + 1)
		if echo_hit:
			var echo_face: int = -a.face
			var echo_x: float = b.x - echo_face * 57.0
			spawn_pooled(specials,afterimage_pool,64,{"style":"afterimage","x":echo_x,"y":a.y,"face":echo_face,"pose":actor_pose(a),"age":0,"life":12})
			strike = normal_reach_box(a, slot)
		if (a.contact and not echo_hit) or not strike.has_area():return
		var last_active: int = int(a.move.hit_frames[0])+normal_active_length(a)-1
		var reach_scale: float = a.get_normal_reach_scale()
		var contact_range: float = (Fighter.NORMAL_FIRST_CONTACT_RANGE if segment == 0 else Fighter.NORMAL_FOLLOW_CONTACT_RANGE) * reach_scale
		var out_of_range: bool = a.movement.get("stage5c", false) and not a.move.has("blade_tip_reference_x") and absf(b.x - a.x) > contact_range
		if out_of_range or not strike.intersects(torso_box(b)):
			if a.elapsed+1==last_active:stage4b_normal_contact(a,"whiff")
			return
		var count := chain.size() if a.movement.get("stage5c",false) else mini(5,chain.size())
		var final_slot: String = chain[count - 1]
		var finisher: bool = slot == final_slot and a.normal_hits == (1 << segment) - 1
		var hit={"power":a.move.damage * (0.55 if echo_hit else 1.0),"hitType":a.move.hitType,"slot":slot,"finisher":finisher,"hurtType":int(finisher),
			"hit_index":segment,"contact_point":strike.intersection(torso_box(b)).get_center(),"combo_peak":slot==final_slot}
		if a.movement.get("stage5c", false):
			hit["move_id"] = str(a.move.get("move_id", ""))
			hit["knockback"] = a.move.get("knockback", null)
			if a.move.has("hitstop"):hit["hitstop"] = int(a.move.hitstop)
		var before=a.parry_count+b.parry_count
		if strike_hit(a,b,hit):
			var parried=a.parry_count+b.parry_count>before
			stage4b_normal_contact(a,"parry" if parried else ("hit" if b.clean_hit else "guard"))
			if parried:a.contact=true
			elif b.clean_hit:
				write_log("normal slot=%s pose=%s attacker=%s target=%s atk=%s hurt=%s"%[slot,fighter_pose(a),Vector2(a.x,a.y),Vector2(b.x,b.y),strike,torso_box(b)])
				a.normal_hits |= 1 << segment
				if finisher:write_log("combo%s knockdown=true hurtType=1"%final_slot.right(1))
		elif a.elapsed+1==last_active:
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
	var form_audio := uses_form_audio(a)
	for e in a.signal_fx:
		match e[0]:
			"log":write_log(e[1])
			"strike":
				if not is_ranged_normal(e[1]):
					if form_audio:
						play_form_release(side, a, e[1], int(e[2]))
					custom_strike(side,e[1],e[2])
			"frost_freeze", "frost_shatter":
				var shattered: bool = e[0] == "frost_shatter"
				if plugins.vfx != null:
					plugins.vfx.on_frost_state(a, str(e[1]), shattered, bool(e[2]) if e.size() > 2 else true,
						str(e[3]) if e.size() > 3 else "")
				impact_audio.play_effect("ice_shatter" if shattered else "ice_freeze")
				if shattered:
					freeze_ticks = maxi(freeze_ticks, 8)
					shake = maxf(shake, 12.0)
			"awakening_charge":
				impact_audio.play_effect("awakening_charge")
			"awakening_burst":
				var style: String = e[1]
				if plugins.vfx != null:
					var awakening_atlas := {"dragon": "E-vfx-lg2-dragon-pillar", "frost": "E-vfx-bnb2-dragon-breath"}
					plugins.vfx.on_stage12_burst(Vector2(a.x, a.y), style, a.face, awakening_atlas.get(style, ""))
				theater.trigger_super_freeze("p%d:%s" % [side + 1, a.profile_id], 2, "【觉醒 · %s】" % a.display_name, style)
				theater.set_freeze_focus(a.x)
				impact_audio.play_awakening(style, "%d:%d:awakening" % [side, trace_tick])
				shake = maxf(shake, 19.0)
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
			"shunpo_arrival":
				if form_audio:
					impact_audio.play_form_move(a.profile_id, "瞬步", {}, "arrival", "%d:%d:arrival" % [side, trace_tick])
				if plugins.vfx != null:
					plugins.vfx.on_shunpo_arrival(a.profile_id, Vector2(a.x, a.y), e[1])
			"afterimage":
				spawn_pooled(specials,afterimage_pool,64,{"style":"afterimage","x":e[1],"y":e[2],
					"face":e[3],"pose":actor_pose(a),"age":0,"life":6})
			"move":
				if form_audio:
					impact_audio.play_form_move(a.profile_id, str(e[1]), e[2], "start",
						"%d:%d:start" % [side, a.cast_serial])
				else:
					var cue: String = str(e[2].get("sfx_cue", ""))
					if cue != "":
						impact_audio.play_effect(cue, "%d:%d:cast" % [side, a.cast_serial])
				var kind: String = str(e[2].get("effect_kind", ""))
				var normal: bool = a.is_normal_slot(str(e[1]))
				var baked_normal: bool = normal and a.profile_id not in ["bnb", "bnb2"] and not is_ranged_normal(e[2]) and a.get_art_config().get("normal_fx_baked", false)
				if not kind.is_empty() and kind != "blue_coffin" and not e[2].has("cast_vfx_layers") and not baked_normal and plugins.vfx != null:
					plugins.vfx.on_stage12_burst(Vector2(a.x, a.y), kind, a.face,
						str(e[2].get("effect_atlas", "")), a, Vector2(fighters[1-side].x, fighters[1-side].y))
				var sample=actor_pose(a)
				var slot=str(e[1])
				var canon_ward: bool = slot == "招2" and plugins.vfx != null and plugins.vfx.defense_style(a.profile_id).has("guard_style")
				if a.movement.get("stage5c",false) and slot in ["招1","招2","招3","背身","砍技1","砍技2"]:
					var sigil := str(a.get_vfx_config().get("cast_sigil", ""))
					var life := maxi(8, int(e[2].get("startup", 16)))
					if not sigil.is_empty() and not canon_ward:
						add_stage5c_effect(sigil,Vector2(a.x,0),Vector2(230,118),a.face,life,side)
					elif plugins.vfx != null and kind.is_empty() and not (slot == "招2" and a.uses_river_parry()):
						plugins.vfx.on_cast_sigil(a.x, a.y, a.face, a.profile_id, life)
				if kind.is_empty():
					if normal and a.get_vfx_config().get("ambient_style", "") == "dragon" and plugins.vfx != null:
						plugins.vfx.on_stage12_burst(Vector2(a.x, a.y), "dragon_claw", a.face)
					if slot in SKILL_SLOTS and e[2].get("style") != "hammer":
						notify_cast(side, slot, e[2])
					elif a.is_melee_slot(slot):
						notify_melee(side, slot, e[2])
				if normal:
					a.display_name=stage4b_move_name(a,e[1])
					if not form_audio:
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
					if form_audio:
						impact_audio.play_form_move(a.profile_id, "瞬步", {}, "vanish", "%d:%d:vanish" % [side, trace_tick])
					else:
						impact_audio.play_effect("dash_whoosh" if a.movement.get("stage5c",false) else a.profile.vfx_palette.dash_sfx)
					if not a.movement.get("stage5a",false) and a.profile.vfx_palette.dash_style=="dragon_trail":
						add_front("vfx_common",4,2,a.x,a.y-45,Vector2(130,70),10,a.face)
					continue
				var budget=int(e[2].get("vfx_budget",0))
				if budget>0 and not a.is_melee_slot(slot):
					cinematic={"move":e[2],"side":side,"age":0,"cast":a.cast_serial}
					active_casts[side]=cinematic
					if not form_audio:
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
			"counter_cast":
				if pixel_atlases.has("stage3a/river-parry-fx"):
					var veil = add_front("stage3a/river-parry-fx",0,4,a.x+a.face*14,a.y-67,Vector2(178,142),a.river_parry_duration(),a.face,0.9)
					veil.fade = true
				elif plugins.vfx != null:
					plugins.vfx.on_stage12_burst(Vector2(a.x, a.y), "river", a.face)
				write_log("counter_cast side=%d profile=%s window=%s water=%.2f" % [side, a.profile_id, a.counter_handler.parry_window(a), a.river_water])
			"river_parry":
				if pixel_atlases.has("stage3a/river-parry-fx"):
					add_front("stage3a/river-parry-fx",4,4,a.x+a.face*21,a.y-65,Vector2(126,105),20,a.face)
			"motion":
				if a.movement.get("stage5c",false) and e[1] in ["sprint_start","sprint_stop","land"]:
					add_stage5c_effect("E-vfx-ground-dash-dust",Vector2(a.x-a.face*18,0),Vector2(155,83),a.face,16)
				if plugins.vfx!=null and plugins.vfx.has_method("on_motion") and a.movement.get("stage5b",false):
					plugins.vfx.on_motion(a.profile_id,e[1],Vector2(a.x,a.y),a.face)
				if not form_audio or e[1] in ["jump", "land", "sprint_start", "sprint_stop"]:
					impact_audio.play_effect(e[1])
				if e[1]=="jump" or e[1]=="land":add_front("vfx_common",5,1,a.x,a.y-5,Vector2(76,47),10,a.face)
				if side==1 and mode==0 and e[1]=="jump":
					ai_previous_jump=trace_tick
					ai_record("跳")
			"assist":
				var assist_move: Dictionary = move_data.assist[e[1]]
				impact_audio.play_effect(assist_move.sfx[0])
				if side==1 and mode==0:
					ai_record("助攻")
				var effect := str(assist_move.effect_atlas)
				allies.append({"side":side,"id":int(e[1]),"age":0,"x":clampf(a.x+a.face*26, a.left_edge, a.right_edge),
					"face":a.face,"effect":"stage5c/" + effect,"blink":0,"pull_until":0,
					"visual": make_assist_visual(effect, assist_move.effect_size),
					"impact": make_assist_visual(str(assist_move.get("impact_atlas", "")), assist_move.get("impact_size", []))})
				write_log("assist %s side=%d x=%.1f cooldown=%d effect=%s" % [assist_move.name, side, allies.back().x, a.cooldown, effect])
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
				if form_audio and not a.move.is_empty() and a.move.get("hit_frames", []).is_empty():
					play_form_release(side, a, a.move, a.elapsed)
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
				var shot={"x":px,"y":a.y-3,"prev_x":px,"prev_y":a.y-3,"v":a.face*float(speed),"vy":float(fall),"ax":horizontal.get("add",0) if horizontal is Dictionary else 0,"ay":vertical.get("add",0) if vertical is Dictionary else 0,"life":70,"side":side,"id":id,"assist":assist,"sword":sword,"hits":0}
				if a.movement.get("stage5a",false):
					var source_hit=a.data.defs.get(id,a.data.defs.get("k1",{})).duplicate()
					source_hit.merge({"slot":a.action,"move_id":a.move.get("move_id","")},true)
					shot["def"]=source_hit
				shot["audio_profile"] = a.profile_id
				spawn_pooled(shots,shot_pool,96,shot)
			"guard_crush":
				if plugins.vfx != null and plugins.vfx.has_method("on_guard_crush"):
					plugins.vfx.on_guard_crush(float(e[1]), float(e[2]), int(e[3]), a.profile_id)
				write_log("guard_crush side=%d profile=%s" % [side, a.profile_id])
			"hit":
				var tier=e[2]
				if e[1] in ["逆流","九龙","护印"]:status_frames[side][0]=50
				if e[1]=="破防":status_frames[side][1]=50
				if training:
					training_contact="%dP %s  %s  %.1f"%[side+1,"受击" if e[1]=="" else e[1],a.action,e[3]]
					var atk_f = fighters[1 - side]
					var atk_rem: int = maxi(0, int(atk_f.move.get("frames", 0)) - atk_f.elapsed) if not atk_f.move.is_empty() else 0
					training_settings.record_contact_frame_advantage(atk_rem, maxi(0, a.stun), e[1] == "防御", str(atk_f.move.get("slot", atk_f.action)))
				var contact=e[4].duplicate(true) if e.size()>4 and e[4] is Dictionary else {}
				contact["tier"]=tier
				if not contact.has("hit_index"):
					contact["hit_index"] = int(contact.get("segment", 0)) - 1 if contact.has("segment") else -1
				var attacker_f = fighters[1 - side]
				var source_profile := str(contact.get("audio_profile", contact.get("profile_id", attacker_f.profile_id)))
				var segment := str(contact.get("audio_segment", ""))
				var form_contact: bool = form_audio and impact_audio.supports_form_audio(source_profile) and not segment.begins_with("assist:")
				var raw_kb = contact.get("knockback", null)
				var kb_vec := Vector2.ZERO
				if raw_kb is Vector2:
					kb_vec = raw_kb
				elif raw_kb is Array and raw_kb.size() >= 2:
					kb_vec = Vector2(float(raw_kb[0]) * float(attacker_f.face), float(raw_kb[1]))
				elif raw_kb is float or raw_kb is int:
					kb_vec = Vector2(float(raw_kb) * float(attacker_f.face), 0.0)
				else:
					kb_vec = Vector2(float(a.vx), float(a.vy))
				contact["knockback"] = kb_vec
				a.hit_flash_keep_body = false
				if e[1] == "" and plugins.vfx != null:
					var move_id := str(contact.get("move_id", ""))
					var ice_wall: int = plugins.vfx.ice_hit_wall(move_id, a.x, a.left_edge, a.right_edge)
					if ice_wall != 0:
						contact["ice_wall_side"] = ice_wall
					# Keep the blade visible through the stop. Never inherit the new swing on an older projectile.
					var blade_hit: bool = attacker_f.move.has("blade_tip_reference_x") and not move_id.is_empty() and move_id == attacker_f.move.get("move_id", "")
					a.hit_flash_keep_body = blade_hit or ice_wall != 0 or plugins.vfx.keeps_ice_hit_body(
						str(contact.get("profile_id", attacker_f.profile_id)), move_id, a.x - attacker_f.x)
				if a.hit_flash_keep_body:
					contact["keep_ice_body"] = true
				var response=plugins.hit_response(tier,e[1]=="防御",e[1] in ["逆流","九龙","护印"],contact,stage3b.feedback)
				var stage5c: bool = a.movement.get("stage5c",false)
				var normal_index: int = attacker_f.get_normal_slots().find(str(contact.get("slot",""))) if stage5c else -1
				var normal_clean: bool = normal_index>=0 and e[1]==""
				if e[1] == "" and contact.has("hitstop"):
					response.freeze_ticks = int(contact.hitstop)
				if normal_clean:
					response.hit_shake_target=maxi(int(response.hit_shake_target),[5,6,7,8,9,11][mini(normal_index,5)])
				freeze_ticks=maxi(freeze_ticks,response.freeze_ticks)
				shake=maxf(shake,response.shake)
				if camera_rig != null and camera_rig.has_method("trigger_impact"):
					camera_rig.trigger_impact(response)
				if response.flash_ticks > 0:
					flash_behind_fighters = a.hit_flash_keep_body and (flash == 0 or flash_behind_fighters)
				flash=maxi(flash,response.flash_ticks)
				flash_alpha=maxf(flash_alpha,response.flash_alpha)
				a.tint_frames=int(response.tint_frames)
				var fu = response.get("flash_uniforms", {})
				if fu is Dictionary and not fu.is_empty():
					var f_ticks: int = maxi(2, int(fu.get("ticks", a.tint_frames)))
					a.hit_flash_total = f_ticks
					a.hit_flash_ticks = f_ticks
					a.hit_flash_peak = clampf(float(fu.get("peak", 0.75)), 0.0, 1.0)
					var fc = fu.get("color", Color.WHITE)
					a.hit_flash_color = fc if fc is Color else Color(str(fc))
				else:
					if e[1] == "防御":
						a.hit_flash_total = 3
						a.hit_flash_ticks = 3
						a.hit_flash_peak = 0.35
						a.hit_flash_color = Color("#9FD8FF")
					elif e[1] in ["逆流", "九龙", "护印"]:
						a.hit_flash_total = 4
						a.hit_flash_ticks = 4
						a.hit_flash_peak = 0.80
						a.hit_flash_color = Color("#FFD25A")
					elif e[1] == "破防":
						a.hit_flash_total = 6
						a.hit_flash_ticks = 6
						a.hit_flash_peak = 1.0
						a.hit_flash_color = Color("#FFE6B0")
					else:
						var ft: int = maxi(3, int(response.get("tint_frames", 4)))
						a.hit_flash_total = ft
						a.hit_flash_ticks = ft
						a.hit_flash_peak = clampf(0.55 + float(tier[0]) * 0.04, 0.65, 1.0)
						a.hit_flash_color = Color.WHITE
				var axis = response.get("hit_shake_axis", null)
				if axis is Vector2 and axis.length_squared() > 0.0001:
					a.hit_shake_axis = axis.normalized()
				elif kb_vec.length_squared() > 0.0001:
					a.hit_shake_axis = kb_vec.normalized()
				else:
					a.hit_shake_axis = Vector2.RIGHT
				a.hit_shake_total=int(response.freeze_ticks) if stage5c else a.tint_frames+int(response.freeze_ticks)
				a.hit_shake_ticks=a.hit_shake_total if response.hit_shake_target>0 else 0
				a.hit_shake_amp=float(response.hit_shake_target)
				if stage5c and freeze_ticks>0:fighters[1-side].hit_shake_ticks=0
				slow_frames=maxi(slow_frames,response.slow_frames)
				var frame=2 if e[1] in ["逆流","九龙","护印","防御"] else (3 if e[1]=="破防" else int(tier[0]>=8))
				var point=contact.get("contact_point",Vector2(a.x,a.y-58))
				if a.movement.get("stage5c",false):
					if e[1]=="破防":
						if plugins.vfx == null or str(plugins.vfx.defense_style(a.profile_id).get("guard_style", "")).is_empty():
							add_stage5c_effect("E-vfx-guard-crush",point,Vector2(198,198),-a.face,26)
						if not form_contact:
							impact_audio.play_effect("guard_crush")
					elif e[1]=="防御" and not bool(contact.get("is_projectile",false)):
						if plugins.vfx != null and plugins.vfx.has_method("on_guard_impact"):
							plugins.vfx.on_guard_impact(point, a.face, a.profile_id, a.guard_meter / maxf(1.0, a.guard_meter_max), false)
					elif e[1]=="" and (tier[0]>=8 or normal_index==5):
						a.impact_hold=maxi(a.impact_hold,2)
						if not form_contact and (not normal_clean or normal_index==5):
							impact_audio.play_effect("heavy_hit")
				notify_hit(side,e[1],contact,point,e[3])
				if not stage5c or plugins.vfx==null:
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
				if normal_clean:
					id=["hit_light","hit_light","hit_mid","hit_mid","hit_heavy","hit_launch"][normal_index]
				var identity := ""
				if not segment.is_empty() and not segment.begins_with("assist:") and not contact.get("audio_unkeyed", false):
					identity = "%d:%d:%s" % [1-side, contact.get("audio_cast", -1), segment]
				if form_contact:
					var contact_cue: String = "guard_crush" if e[1] == "破防" else id
					impact_audio.play_form_contact(source_profile, a.profile_id, contact_cue, identity)
				else:
					if not identity.is_empty():
						identity += ":" + id
					impact_audio.play_effect(id,identity)
					if id == "parry" and plugins.vfx != null:
						var counter_sound := str(plugins.vfx.defense_style(a.profile_id).get("parry_sfx", ""))
						if not counter_sound.is_empty():
							impact_audio.play_effect(counter_sound,identity+":counter" if identity!="" else "")
					var palette: Dictionary = fighters[1-side].profile.vfx_palette
					var layer_cue: String = str(palette.get("hit_sfx", ""))
					var layer_tiers: Array = palette.get("hit_sfx_tiers", [])
					var tier_cue: String = "S1_light" if tier[0] < 5 else ("S2_mid" if tier[0] < 8 else "S3_heavy")
					if e[1] in ["", "破防"] and not layer_cue.is_empty() and (tier[0] in layer_tiers or tier_cue in layer_tiers):
						impact_audio.play_effect(layer_cue, identity + ":layer" if identity != "" else "")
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
		"stage5c":source.movement.get("stage5c",false),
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
	if str(hit.get("slot",""))==owner.move.get("slot",""):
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
	var fields={"profile_id":hit.profile_id,"move_id":extra.get("move_id",owner.move.get("move_id","")),"serial":projectile_serial,"vfx_id":owner.move.get("vfx",""),"x":origin.x,"y":origin.y,"prev_x":origin.x,"prev_y":origin.y,"v":velocity.x,"vy":velocity.y,"extent":extent,"def":hit,"kind":kind,"life":life,"side":side,"id":"","assist":false,"sword":false,"hits":0,"ax":0,"ay":0,"age":0}
	fields.merge(extra,true)
	var art: Dictionary = owner.get_art_config()
	if str(fields.move_id) == "%s.u" % fields.profile_id and art.has("projectile_atlas"):
		fields["u_atlas"] = str(art.projectile_atlas)
	if owner.movement.get("stage5c", false) and art.get("projectile_skill_trail", false) and hit.get("slot", "") == "招1":
		fields["stage5c_trail"] = true
	if kind=="palm_press":fields["release_origin"]=origin
	if spawn_pooled(shots,shot_pool,96,fields):
		release_events+=1

func ranged_box(raw: Variant, fallback: Vector2) -> Vector2:
	if raw is Array and raw.size() >= 2:
		return Vector2(maxf(1.0, float(raw[0])), maxf(1.0, float(raw[1])))
	return fallback

func spawn_ranged_normal(side: int, a, b) -> void:
	var move: Dictionary = a.move
	var mode_id: String = str(move.ranged_mode)
	var ticks: Array = move.get("spawn_ticks", move.get("hit_frames", []))
	# A wheel is one body; later authored ticks open subsequent contacts.
	var index := -1
	for i in ticks.size():
		if int(ticks[i]) == a.elapsed + 1:
			index = i
			break
	if index < 0 or (mode_id == "pierce_wheel" and index > 0):
		return
	if uses_form_audio(a):
		play_form_release(side, a, move, index)
	var direction: int = a.face
	var point_blank: bool = mode_id != "air_fan" and absf(b.x - a.x) <= float(move.get("reach", 0.0))
	if point_blank and (b.x - a.x) * direction < 0.0:
		direction = -direction
	var reach: float = float(move.get("projectile_range", move.get("reach", 240.0)))
	var speed: float = maxf(1.0, absf(float(move.get("projectile_speed", 52.0))))
	var extent := ranged_box(move.get("projectile_box", move.get("projectile_extent")), Vector2(46, 30))
	var origin := Vector2(a.x + 24.0 * direction, a.y - 58.0)
	var velocity := Vector2(speed * direction, 0.0)
	# Legacy shots integrate at half scale. Authored ranged speeds are world units per tick.
	var life := maxi(1, ceili(maxf(0.0, reach - 24.0) / speed))
	var slot: String = str(move.slot)
	var hit := {
		"slot": slot, "move_id": move.get("move_id", slot),
		"power": float(move.damage), "hitType": int(move.hitType),
		"hitstun": int(move.get("hitstun", 15)), "blockstun": int(move.get("blockstun", 5)),
		"hitstop": int(move.get("hitstop", 4)), "knockback": move.get("knockback", [1.5, 0.0]),
		"hit_index": a.get_normal_slots().find(slot), "frost_stacks": int(move.get("frost_stacks", 0)),
		"freeze_ticks": int(move.get("freeze_ticks", 0)),
	}
	if a.is_normal_slot(slot) and move.has("attack_qi_scale"):
		hit["attack_qi_scale"] = float(move.attack_qi_scale)
	var kind: String = str(move.get("effect_kind", ""))
	var atlas: String = str(move.get("effect_atlas", ""))
	var extra := {
		"cast": a.cast_serial, "ranged_normal": true, "effect_atlas": atlas,
		"effect_kind": kind, "cast_face": direction, "max_hits": 1,
		"travel_limit": reach, "cast_x": a.x,
	}
	if a.is_normal_slot(slot):
		extra["target_range"] = float(move.get("max_lock_range", reach))
	var gap: float = (b.x - a.x) * direction
	if point_blank:
		# At point-blank the frost starts inside the caster's guard, before the forward emitter.
		origin.x = a.x
	match mode_id:
		"ground_chain":
			var offsets: Array = move.get("chain_offsets", [180, 260, 340])
			if index >= offsets.size():
				return
			extent = ranged_box(move.get("zone_box"), Vector2(44, 70))
			var distance: float = float(offsets[index])
			# Spikes retain their staggered positions and can catch a nearby opponent.
			distance = clampf(gap, maxf(0.0, distance - 110.0), minf(reach, distance + 45.0))
			origin = Vector2(a.x + distance * direction, -extent.y * 0.5)
			velocity = Vector2.ZERO
			life = maxi(1, int(move.get("zone_active_ticks", 4)))
		"target_pillar", "sword_rain":
			var min_range := float(move.get("min_lock_range", 0.0))
			var max_range := float(move.get("max_lock_range", reach))
			var target_x: float = b.x
			if mode_id == "sword_rain":
				if index == 0:
					ranged_rain_locks[side] = {"cast": a.cast_serial, "x": b.x} if point_blank or (gap >= min_range and gap <= max_range) else {}
				var lock: Dictionary = ranged_rain_locks[side]
				if lock.get("cast", -1) != a.cast_serial:
					return
				target_x = float(lock.x)
			elif not point_blank and (gap < min_range or gap > max_range):
				return
			extent = ranged_box(move.get("zone_box"), Vector2(50, 110) if mode_id == "target_pillar" else Vector2(90, 60))
			origin = Vector2(target_x, b.y - extent.y * 0.5)
			velocity = Vector2.ZERO
			life = maxi(1, int(move.get("zone_active_ticks", 4)))
			if mode_id == "target_pillar":
				var launch := float(move.get("launch_vy", -13.0))
				hit["launch"] = launch
				hit["knockback"] = [1.5, launch]
			elif index < ticks.size() - 1:
				# Reserve the heavy hit type's native shatter for the last wave.
				hit.hitType = mini(2, int(hit.hitType))
			else:
				hit["ranged_shatter_finisher"] = bool(move.get("shatter_finisher", false))
				hit["combo_peak"] = true
		"pierce_wheel":
			extra["max_hits"] = maxi(1, int(move.get("max_hits", 2)))
			extra["rehit_delay"] = maxi(1, int(move.get("hit_interval", 5)))
			# Leave enough lifetime for the second edge of the wheel after contact.
			life += int(extra.rehit_delay)
		"air_fan":
			velocity.y = float(move.get("projectile_vy", 16.0))
			for offset: float in [-5.0, 0.0, 5.0]:
				var ray := Vector2(velocity.x, velocity.y + offset)
				cast_projectile(side, origin, ray * 2.0, extent, hit, "ice_shard", life, extra)
			return
	if velocity.is_zero_approx():
		extra.erase("travel_limit")
	cast_projectile(side, origin, velocity * 2.0, extent, hit, "ice_shard", life, extra)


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
		var ranged: bool = shot.get("ranged_normal", false)
		if ranged and shot.age < int(shot.get("next_hit_age", 0)):
			continue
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
		shot["prev_x"]=old
		shot["prev_y"]=old_y
		if shot.age>1 or not shot.has("release_origin"):
			shot.x+=shot.v*0.5
			shot.y+=shot.vy*0.5
		if ranged and shot.has("travel_limit") and absf(float(shot.x) - float(shot.cast_x)) > float(shot.travel_limit) and shot.hits == 0:
			shot.x = float(shot.cast_x) + float(shot.cast_face) * float(shot.travel_limit)
			shot.life = 0
		if kind=="ground_wave" and (shot.x<a.left_edge-18 or shot.x>a.right_edge+18):
			shot.life=0
			stage3b_event("hammer_wave_edge",{"side":shot.side,"x":shot.x})
			continue
		if shot.has("trail"):
			if shot.trail.size()>=8:shot.trail.pop_front()
			shot.trail.append(Vector2(old,old_y))
		if shot.ax!=0:shot.v=clampf(shot.v+signf(shot.v)*shot.ax*0.5,-30,30)
		if not ranged or shot.ay != 0:
			shot.vy=clampf(shot.vy+shot.ay*0.5,-30,30)
		var hurt=torso_box(b)
		var extent=shot.get("extent",Vector2(10,10))
		var swept=Rect2(Vector2(minf(old,shot.x),minf(old_y,shot.y))-extent/2,Vector2(absf(old-shot.x),absf(old_y-shot.y))+extent)
		if not hurt.has_area() or not swept.intersects(hurt):continue
		if shot.has("target_range") and absf(b.x - float(shot.cast_x)) > float(shot.target_range):
			continue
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
		hit["is_projectile"]=true
		hit.audio_cast=shot.get("cast",shot.get("serial",-1))
		hit.audio_segment="shot:%s:%d:%d"%[str(shot.get("serial",shot.get("id","old"))),leg,shot.hits]
		if shot.has("audio_profile"):
			hit["audio_profile"] = shot.audio_profile
			# Legacy projectiles reuse definition IDs across casts.
			hit["audio_unkeyed"] = true
		if kind in ["boomerang_fang","ground_wave","sword_wave"] or (kind=="dragon_roar" and a.movement.get("stage5a",false)) or shot.has("sword_index") or shot.get("paint_kind","")=="boomerang_fang":
			hit=hit.duplicate()
			hit.contact_point=point
			if kind=="boomerang_fang" or shot.get("paint_kind","")=="boomerang_fang":
				hit.contact_atlas="stage3b/lg-fang-claw-fx"
				hit.contact_cell=6
			if shot.has("sword_index"):hit.combo_peak=shot.sword_index==4
		var same_cast: bool = not ranged or (a.cast_serial == hit.get("cast", -1) and a.move.get("slot", "") == hit.slot and a.profile_id == hit.profile_id)
		var original_contact: Array = [a.contact, a.made_contact_at, a.air_attack_hit] if not same_cast else []
		var shatter_mark: bool = ranged and hit.get("ranged_shatter_finisher", false) and int(b.ext.get("frost_stacks", 0)) > 0 and int(b.ext.get("frozen_ticks", 0)) <= 0
		if ranged:
			hit.contact_point = point
			if hit.get("ranged_shatter_finisher", false):
				hit.shatter = true
			# The finisher converts a frost mark into the engine's existing shatter.
			# take_hit consumes it only on clean contact and preserves base-power Qi accounting.
			if shatter_mark:
				b.ext["frozen_ticks"] = 1
		var landed: bool = b.take_hit(a,hit,true)
		if shatter_mark and int(b.ext.get("frozen_ticks", 0)) == 1:
			b.ext.erase("frozen_ticks")
		if not same_cast:
			a.contact = original_contact[0]
			a.made_contact_at = original_contact[1]
			a.air_attack_hit = original_contact[2]
		if not landed:continue
		if ranged:
			if same_cast:
				stage4b_normal_contact(a, "hit" if b.clean_hit else "guard")
				if b.clean_hit and int(hit.hit_index) >= 0:
					a.normal_hits |= 1 << int(hit.hit_index)
			if plugins.vfx != null:
				if not b.clean_hit:
					plugins.vfx.on_stage12_burst(Vector2(point.x, b.y), "shatter", int(shot.cast_face), "E-vfx-bnb-hit-shatter")
				if str(shot.profile_id) != "bnb":
					plugins.vfx.on_stage12_burst(Vector2(point.x, 0.0), "frost_columns", int(shot.cast_face))
			write_log("ranged normal serial=%d slot=%s result=%s" % [shot.serial, hit.slot, "hit" if b.clean_hit else "guard"])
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
			shot["prev_x"]=shot.x
			shot["prev_y"]=shot.y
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
		if not b.clean_hit:
			if kind=="boomerang_fang":
				shot.hits|=leg
				stage3b_event("fang_contact",{"side":shot.side,"leg":leg,"hp":b.hp,"guard":true})
			elif kind=="ground_wave":
				stage3b_event("hammer_wave_contact",{"side":shot.side,"hp":b.hp,"guard":true})
			elif kind=="sword_wave":
				shot.wave_hits[shot.side]=true
			var push_dir: float = float(signf(shot.v)) if not is_zero_approx(float(shot.v)) else float(a.face)
			b.vx = push_dir * maxf(absf(b.vx), 4.2)
			if plugins.vfx != null and plugins.vfx.has_method("on_guard_impact"):
				plugins.vfx.on_guard_impact(point, b.face, b.profile_id, b.guard_meter / maxf(1.0, b.guard_meter_max), true)
			shot.life = 0
			continue
		if ranged:
			shot.hits += 1
			if shot.hits >= int(shot.max_hits):
				shot.life = 0
			else:
				shot.next_hit_age = shot.age + int(shot.rehit_delay)
				# Anchor the second cutting edge to the first contact, without following the target.
				shot.x = point.x
				shot.y = point.y
				shot.v = 0.0
				shot.vy = 0.0
				shot.life = maxi(int(shot.life), int(shot.rehit_delay) + 1)
			continue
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

func spawn_pooled(active,pool,limit,fields) -> bool:
	if active.size()>=limit:
		# 满池时优先回收最老的普通投射物/特效，防止静默吞弹扣气；若全是高优先级物件则安全返回 false。
		var evict_index := -1
		if active == shots:
			for idx in active.size():
				var entry = active[idx]
				if entry is Dictionary and not entry.has("sword_index") and not bool(entry.get("assist", false)) and str(entry.get("kind", "")) not in ["palm_press", "dragon_roar", "sword_wave"]:
					evict_index = idx
					break
		else:
			evict_index = 0
		if evict_index < 0:
			return false
		var evicted = active[evict_index]
		active.remove_at(evict_index)
		if evicted is Dictionary:
			evicted.clear()
			pool.append(evicted)
	var record={} if pool.is_empty() else pool.pop_back()
	record.assign(fields)
	if fields.has("v") and fields.has("side"):
		record.life=int(record.life)*2
		record.age=0
	active.append(record)
	return true

func recycle_expired(active,pool,counts_up):
	for index in range(active.size()-1,-1,-1):
		var record=active[index]
		if (record.age>=record.life if counts_up else record.life<=0):
			active.remove_at(index)
			record.clear()
			pool.append(record)

func write_log(message: String) -> void:
	if combat_log == null:
		return
	combat_log.store_line("%06d %s"%[trace_tick,message])
func advance_visuals(simulated=false, contact_frozen=false):
	var stage5c=not fighters.is_empty() and fighters[0].movement.get("stage5c",false)
	if plugins.vfx!=null and (not stage5c or not contact_frozen):plugins.vfx.step(tick)
	for visual in stage5c_effects:
		if visual.side<0 or not contact_frozen:visual.age+=1
	stage5c_effects=stage5c_effects.filter(func(visual):return visual.age<visual.life and (visual.side<0 or fighters[visual.side].cast_serial==visual.cast and fighters[visual.side].stun==0))
	if not stage5c or contact_frozen:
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
		for f in fighters:
			f.tint_frames=maxi(0,f.tint_frames-1)
			f.hit_flash_ticks=maxi(0,f.hit_flash_ticks-1)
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
func configured_strike(side: int, move: Dictionary, index: int) -> void:
	var a = fighters[side]
	var b = fighters[1 - side]
	var direction: int = a.face
	var hit := {"power": move.damage, "hitType": move.hitType, "slot": move.slot,
		"move_id": move.move_id, "hitstun": move.hitstun, "blockstun": move.blockstun,
		"knockback": move.knockback, "hit_index": index}
	var segments: Array = move.get("strike_segments", [])
	if index < segments.size():
		hit.merge(segments[index], true)
	if move.has("launch"):
		hit["launch"] = move.launch
	var speed := float(move.get("projectile_speed", 0.0))
	if speed > 0.0 and (not move.get("projectile_first_only", false) or index == 0):
		var origin := Vector2(a.x + direction * 35.0, a.y - 72.0 + float(index % 3 - 1) * 14.0)
		cast_projectile(side, origin, Vector2(direction * speed, float(index % 3 - 1) * 1.6), Vector2(41.0, 46.0), hit, "ice_shard", ceili(float(move.reach) / speed * 2.0), {"effect_kind": move.effect_kind})
		return
	var reach := float(move.reach)
	if move.has("cross_distance") and index == 0 and absf(b.y - a.y) < float(move.height):
		var distance := float(move.cross_distance)
		if absf(b.x - a.x) <= distance:
			a.x = clampf(b.x + direction * 64.0, a.left_edge, a.right_edge)
			a.face = -direction
		else:
			a.x = clampf(a.x + direction * distance, a.left_edge, a.right_edge)
		a.pass_through_frames = maxi(a.pass_through_frames, 6)
		if move.get("effect_kind", "") == "serpent_mist":
			a.invul = maxi(a.invul, 8)
	var signed_gap: float = (b.x - a.x) * a.face
	if move.has("cast_vfx_layers") and index == move.hit_frames.size() - 1:
		var impact_x: float = a.x + clampf(b.x - a.x, -reach, reach)
		a.set_meta("cast_vfx_impact", {"cast": a.cast_serial, "point": Vector2(impact_x, b.y)})
	if (not move.get("omnidirectional", false) and signed_gap < -26.0) or absf(signed_gap) > reach or absf(b.y - a.y) > float(move.height):
		return
	if int(move.get("freeze_ticks", 0)) > 0 and index > 0:
		if move.get("shatter_requires_freeze", false) and int(b.ext.get("frozen_ticks", 0)) <= 0:
			return
		hit["frost_stacks"] = 0
		hit["shatter"] = true
	if move.get("omnidirectional", false):
		a.face = 1 if b.x >= a.x else -1
	strike_hit(a, b, hit)

func custom_strike(side,move,index):
	var a=fighters[side]
	var b=fighters[1-side]
	var power=move.damage
	var style=move.style
	if move.has("effect_kind"):
		configured_strike(side, move, index)
		return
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
	var hit={"power":power,"hitType":move.hitType,"slot":move.slot,"move_id":move.get("move_id",""),"hit_index":index}
	for field in ["hitstun","blockstun","knockback"]:
		if move.has(field):hit[field]=move[field]
	if style=="profile_action":
		profile_strike(side,move,index,hit)
		return
	if style=="palm_press":
		var palm=emitter(a,move)
		var height=125+index*21
		var velocity=Vector2(a.face*(27+index*3),0)
		if not cast_anchor_sample(a).has("palm"):palm.y=a.y-76
		hit.hitType=2 if index<2 else 6
		cast_projectile(side,palm,velocity,Vector2(104,height),hit,"palm_press",35,{"effect_id":"C-fy-fx-si","stage":index,"trail":[],"origin_side":side})
		if not uses_form_audio(a):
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
			var height=113.0+index*41
			var origin=Vector2(root.x,a.y-height*0.48)
			hit.power+=index*25
			cast_projectile(side,origin,Vector2(a.face*(17+index*4),0),Vector2(72+index*15,height),
				hit,"sword_wave",46,{"stage":index,"wave_hits":{},"height":height,"trail":[]})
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
			if not uses_form_audio(a):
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
			if not uses_form_audio(a):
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
func assist_effect_bounds(ally: Dictionary, atlas: String, cell: int, size: Vector2) -> Rect2:
	var frames: Array = stage5c_loaded.get(atlas, [])
	if cell < 0 or cell >= frames.size():
		return Rect2()
	var mark: Dictionary = frames[cell]
	var bbox: Array = mark.bbox
	var anchor := Vector2(mark.effect_anchor[0], mark.effect_anchor[1])
	var scale := size / 512.0
	var left := (float(bbox[0]) - anchor.x) * scale.x
	var right := (float(bbox[2]) - anchor.x) * scale.x
	var top := ASSIST_FLOOR_Y + (float(bbox[1]) - anchor.y) * scale.y
	var bottom := ASSIST_FLOOR_Y + (float(bbox[3]) - anchor.y) * scale.y
	if int(ally.face) < 0:
		var reflected := -left
		left = -right
		right = reflected
	return Rect2(float(ally.x) + left, top, right - left, bottom - top)

func assist_hitbox(ally: Dictionary, move: Dictionary, segment: int = 0) -> Rect2:
	var reach := float(move.assist_reach)
	var height := float(move.assist_height)
	var contact := Rect2(float(ally.x) - reach, -height, reach * 2.0, height + 20.0)
	var size := ranged_box(move.effect_size, Vector2.ZERO)
	var drawn := assist_effect_bounds(ally, str(move.effect_atlas), int(move.effect_hit_cells[segment]), size)
	# The swords have their own swept boxes and are released inside this staging area.
	return contact.intersection(drawn)

func assist_effect_cell(move: Dictionary, age: int, count: int) -> int:
	var tick_start := 0
	var cell_start := 0
	for segment in move.hit_frames.size():
		var tick_end := int(move.hit_frames[segment])
		var cell_end := int(move.effect_hit_cells[segment])
		if age <= tick_end:
			return roundi(lerpf(cell_start, cell_end, float(age - tick_start) / maxi(1, tick_end - tick_start)))
		tick_start = tick_end
		cell_start = cell_end
	var tail := float(age - tick_start) / maxi(1, int(move.frames) - 1 - tick_start)
	return clampi(roundi(lerpf(cell_start, count - 1, tail)), 0, count - 1)

func assist_camera_span(left: float, right: float) -> Vector2:
	var span := Vector2(left, right)
	for ally in allies:
		var move: Dictionary = move_data.assist[ally.id]
		if move.style != "giant":
			continue
		var half_width := ranged_box(move.effect_size, Vector2.ZERO).x * 0.5
		span.x = minf(span.x, float(ally.x) - half_width)
		span.y = maxf(span.y, float(ally.x) + half_width)
	return span

func advance_allies() -> void:
	for ally in allies:
		var move: Dictionary = move_data.assist[ally.id]
		var a = fighters[ally.side]
		var b = fighters[1-ally.side]
		var segment: int = move.hit_frames.find(ally.age)
		var strike := assist_hitbox(ally, move, maxi(0, segment))
		if ally.age >= int(move.hit_frames[0]):
			var body := Rect2(ally.x - 28, -102, 56, 106)
			for key in b.row().boxes:
				if key.ends_with("atm") and b.rect(b.row().boxes[key]).intersects(body):
					ally.blink = 4
					break
		var inside: bool = strike.has_area() and b.x >= strike.position.x and b.x <= strike.end.x and strike.intersects(torso_box(b))
		if inside and ally.age < int(ally.pull_until) and b.clean_hit and b.invul <= 4:
			var separation: float = a.pushbox_half_width + b.pushbox_half_width
			var direction := float(ally.face) if is_equal_approx(a.x, b.x) else signf(b.x - a.x)
			var target_x: float = a.x + direction * maxf(absf(ally.x - a.x), separation)
			b.x = clampf(move_toward(b.x, target_x, float(move.pull_distance) / float(move.pull_ticks)), b.left_edge, b.right_edge)
		if segment >= 0:
			if move.style == "five_swords":
				spawn_assist_sword(ally, move, segment)
			elif inside:
				resolve_assist_strike(ally, move, segment, a, b)
		ally.age += 1
		ally.blink = maxi(0, ally.blink - 1)
	for index in range(allies.size() - 1, -1, -1):
		var ally: Dictionary = allies[index]
		if int(ally.age) >= int(move_data.assist[ally.id].frames):
			free_assist_visuals(ally)
			allies.remove_at(index)

func resolve_assist_strike(ally: Dictionary, move: Dictionary, segment: int, a, b) -> void:
	if move.style == "soul_pressure":
		if b.apply_soul_pressure(int(move.hitstun)):
			write_log("assist hit %s id=%d segment=%d damage=0 stun=%d" % [move.name, ally.id, segment, b.stun])
		return
	var type := int(move.get("hit_types", [move.hitType])[segment]) if move.has("hit_types") else int(move.hitType)
	var hit := {"power":move.damage,"hitType":type,"slot":move.slot,
		"hitstun":int(move.hitstun),"blockstun":int(move.blockstun),"hitstop":int(move.hitstop),
		"guard_pressure_scale":float(move.get("guard_pressure_scale",1.0)),
		"knockback":move.get("knockback", [0,0]),"audio_cast":-1,"audio_segment":"assist:%d:%d" % [ally.id,segment],
		"frost_stacks":int(move.get("frost_stacks",0)) if segment == 0 else 0}
	if segment == move.hit_frames.size()-1:
		hit["assist_freeze_ticks"] = int(move.get("freeze_ticks",0))
		if move.has("launch"):hit["launch"] = float(move.launch)
	var hp: float = b.hp
	if not b.take_hit(a, hit):
		return
	if b.clean_hit:
		b.space_lock = maxi(b.space_lock,int(move.get("space_lock",0)))
		if move.has("pull_ticks"):ally.pull_until = ally.age + int(move.pull_ticks)
	write_log("assist hit %s id=%d segment=%d damage=%.2f stun=%d" % [move.name, ally.id, segment, hp-b.hp, b.stun])

func spawn_assist_sword(ally: Dictionary, move: Dictionary, index: int) -> void:
	var breaker: bool = index == move.hit_frames.size() - 1
	var origin := Vector2(ally.x, -85.0 + float(move.projectile_lanes[index]) * 0.32)
	var speed := 48.0 if breaker else 40.0
	var hit := {"power":move.damage,"hitType":6 if breaker else 2,"slot":move.slot,"isBreakDef":breaker,
		"hitstun":int(move.hitstun),"blockstun":int(move.blockstun),"hitstop":int(move.hitstop),"hit_index":index}
	var extra := {"cast":-1,"profile_id":"assist","move_id":"qin.assist","assist":true,
		"frame":10 if breaker else 8+index%2,"track":breaker,"release_origin":origin}
	cast_projectile(ally.side, origin, Vector2(ally.face*speed, 0), ranged_box(move.projectile_box, Vector2(30,84)),
		hit, "palm", ceili(float(move.assist_reach)*2.0/speed), extra)
	impact_audio.play_effect("sword_fly")

func record_sword(shot,event):
	var row=[shot.get("origin_side",shot.side),shot.cast,shot.sword_index+1,event,trace_tick,Vector2(shot.x,shot.y),shot.side]
	if diagnostic_mode:sword_events.append(row)
	write_log("wuzhi side=%d cast=%d sword=%d event=%s tick=%d world=%s owner=%d"%row)
	if event in ["hit","guard","miss"]:shot["resolved"]=true

func spawn_sword(side,x,y,direction,index,move):
	var player_cast: bool = str(move.get("move_id", "")) == str(fighters[side].profile.animation.get("legacy_super", "")) and str(move.get("slot", "")) == "超必杀"
	var breaker=index==4
	var hit={"power":move.damage,"hitType":6 if breaker else 3,"slot":move.slot,"isBreakDef":breaker,"hit_index":index}
	var origin=Vector2(x,y)
	var extra={"track":breaker,"cast":fighters[side].cast_serial if player_cast else -1,"frame":10 if breaker else 8+index%2,"release_origin":origin,"profile_id":fighters[side].profile_id if player_cast else "assist","move_id":str(move.get("move_id", "")) if player_cast else "qin.si","effect_id":str(fighters[side].get_art_config().get("legacy_super_effect", "")) if player_cast else ""}
	if player_cast:
		extra.merge({"sword_index":index,"origin_side":side,"resolved":false,"trail":[]})
		var event=extra.duplicate()
		event.merge({"side":side,"x":x,"y":y})
		record_sword(event,"release")
		if breaker and not stage4b_effect_ready("sword") and pixel_atlases.has("stage3a/five-swords-fx"):
			var flourish=add_front("stage3a/five-swords-fx",4,1,x+direction*160,y,Vector2(608,124),15,direction,0.82)
			flourish.fade=true
	cast_projectile(side,origin,Vector2(direction*(29 if breaker else 22),(index-2)*0.65),Vector2(35,72) if breaker else Vector2(20,54),hit,"palm",40,extra)
	if not uses_form_audio(fighters[side]):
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
	var ground_y: float = scr(camera, 22).y
	if stage_data.get("layers", {}).has("pixel_layer_anchors"):
		ground_y -= camera_rig.get_impact_offset().y
	if draw_stage_layers(stage_index,get_viewport_rect(),camera,ground_y,projection_scale()):pass
	elif pics.has("stage_"+stage_data.id):
		draw_stage_plate(stage_index,Rect2(-90-pan,-22,980,600))
	else:
		draw_stage_plate(stage_index,Rect2(-96-pan,-35,992,515))
		for key in ["rail","floor","edge"]:
			var ratio=stage_data.parallax[key]
			var shift=fposmod(camera*ratio,800.0)
			for start in [-shift,800-shift]:pixel_tex("fallback_"+key,Rect2(start,stage_data.ground-554.15,800,600),Color(0.93,0.87,0.96) if stage_index==1 else Color(1.14,1.12,1.06))
		draw_rect(Rect2(0,0,800,285),Color(0.01,0.015,0.03,0.23))
	for platform in stage_data.get("platforms", []):
		var left: Vector2 = scr(float(platform.x_min), float(platform.y_offset) + 22.0)
		var width: float = float(platform.x_max - platform.x_min) * projection_scale()
		var height: float = float(platform.get("art_height", 42.0)) * projection_scale()
		var lip := Rect2(left, Vector2(width, height))
		if pics.has(platform.get("art", "")):
			if stage_data.layers.has("pixel_layer_anchors"):
				var texture: Texture2D = pics[platform.art]
				var source := camera_rig.platform_pixel_source(texture, lip.size / projection_scale())
				draw_texture_rect_region(texture, lip, source)
			else:
				pixel_tex(platform.art, lip)
		else:
			draw_rect(lip, Color("#364554"))
			draw_rect(Rect2(left, Vector2(width, 2.0)), Color("#d1bd8c"))
	if stage_motion:
		for j in 12:
			var x=fposmod(j*81+tick*0.23,get_viewport_rect().size.x)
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
	var shunpo: bool = f.movement.get("stage5c", false) and f.action == "瞬步"
	if shunpo and f.dash_remaining > 1:
		return
	var arrival_flash: bool = shunpo and f.dash_remaining == 1
	var winner=round_over_ticks>0 and round_over_ticks<20 and round_winner>=0 and fighters[round_winner]==f
	var sample=actor_pose(f,winner)
	if sample.is_empty():return
	var rpos: Vector2 = f.render_pos(render_interp_alpha)
	var foot=scr(rpos.x,rpos.y+22)
	if not f.platforms.is_empty():
		var surface: float = f.shadow_floor(rpos)
		var shadow: Vector2 = scr(rpos.x, surface + 22.0)
		var strength := clampf(1.0 - (surface - rpos.y) / 240.0, 0.22, 1.0)
		draw_set_transform(shadow + Vector2(0.0, 2.0), 0.0, Vector2(2.8, 0.45) * strength * projection_scale())
		draw_circle(Vector2.ZERO, 10.0, Color(0.04, 0.035, 0.06, 0.55 * strength))
		draw_set_transform(Vector2.ZERO)
	var side := fighters.find(f)
	var canon_counter: bool = side >= 0 and int(status_frames[side][0]) >= 46 and plugins.vfx != null and plugins.vfx.defense_style(f.profile_id).has("parry_style")
	var tint=Color.WHITE
	var color=Color(f.profile.vfx_palette.tint)
	var keep_hit_body: bool = f.hit_flash_keep_body and (f.hit_flash_ticks > 0 or f.tint_frames > 0)
	if f.hit_shake_ticks>0:
		var amplitude: float = f.hit_shake_amp
		if f.movement.get("stage5c",false):
			var ratio: float = float(f.hit_shake_ticks)/maxi(1,f.hit_shake_total)
			amplitude=roundf(amplitude*ratio)
		var dir_sign: float = 1.0 if tick % 2 == 0 else -1.0
		var axis: Vector2 = f.hit_shake_axis if f.hit_shake_axis.length_squared() > 0.0001 else Vector2.RIGHT
		foot += (axis * amplitude * dir_sign).round()
	if not keep_hit_body:
		if f.tint_frames>=2:tint=Color(1.65,1.65,1.65)
		elif f.tint_frames==1:tint=f.hit_color if f.hit_color!=Color.WHITE else color.lightened(0.36)
	if f.invul>0 and tick%4<2:tint=Color(1.45,1.45,1.4,0.82)
	if canon_counter:tint=Color(1.12,1.06,1.15,1.0)
	var scale=float(sample.render_scale)
	draw_sample(sample,foot,f.face,scale,tint)
	var energy: float = 0.0
	if arrival_flash:
		energy = 1.0
	elif f.phase_frames > 0:
		energy = 0.75
	elif f.is_berserk_active():
		energy = 0.95
	elif f.transformed or f.form_index > 0:
		energy = float(f.get_vfx_config().get("idle_aura_strength", 0.42))
	var hit_flash_val: float = 0.0
	if arrival_flash:
		hit_flash_val = 0.65
	elif f.hit_flash_ticks > 0 and f.hit_flash_total > 0:
		var flash_ratio: float = float(f.hit_flash_ticks) / float(maxi(1, f.hit_flash_total))
		hit_flash_val = f.hit_flash_peak * clampf(ceilf(flash_ratio * 4.0) / 4.0, 0.0, 1.0)
	elif f.tint_frames > 0:
		hit_flash_val = clampf(float(f.tint_frames) / 5.0, 0.0, 0.85)
	if canon_counter:hit_flash_val=minf(hit_flash_val,0.23)
	if not suppress_vfx and battle_shaders.fighter_shader != null and (arrival_flash or energy>0.0 or hit_flash_val>0.0):
		var size=sample.texture.get_size()
		var pixel_scale: Vector2 = screen_pixel_aspect() * scale * float(projection_scale())
		var center=foot+(size*0.5-sample.foot)*pixel_scale*Vector2(f.face,1)
		var aura_tint: Color = Color.WHITE if arrival_flash else (f.hit_flash_color if hit_flash_val > 0.0 and energy <= 0.0 else color)
		battle_shaders.fighter(sample.texture,center,size*pixel_scale,f.face,aura_tint,energy,hit_flash_val)
		var material := battle_shaders.fighter_sprites[battle_shaders.fighter_count - 1].material as ShaderMaterial
		if material != null:
			material.set_shader_parameter("aura_color", aura_tint)
			material.set_shader_parameter("aura_strength", energy)
			material.set_shader_parameter("flash_amount", hit_flash_val)
			material.set_shader_parameter("flash_body_scale", 0.22 if keep_hit_body and not arrival_flash else 1.0)
			material.set_shader_parameter("time_sec", float(trace_tick) / 60.0)

func screen_pixel_aspect() -> Vector2:
	var fit := get_viewport().get_stretch_transform()
	# Resizable windows can have an irreducible aspect with integer logical sizes.
	# Correct the horizontal sprite footprint before the engine scales the canvas.
	return Vector2(fit.y.length() / maxf(fit.x.length(), 0.001), 1.0)

func draw_sample(sample,foot,face,world_scale,tint):
	var texture=sample.texture
	var scale := screen_pixel_aspect() * float(world_scale) * float(projection_scale())
	var direction := Vector2(face, 1)
	var origin: Vector2 = (foot - sample.foot * scale * direction).round()
	var rect := Rect2(Vector2.ZERO, texture.get_size() * scale)
	draw_set_transform(origin, 0.0, direction)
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

func assist_actor_sample(ally: Dictionary) -> Dictionary:
	var move: Dictionary = move_data.assist[ally.id]
	var frames: Array = pixel_atlases.get("stage5c/" + str(move.body_atlas), [])
	if frames.is_empty():
		return {}
	var age := maxi(0, int(ally.age) - 1)
	var cell := mini(frames.size() - 1, age * frames.size() / int(move.frames))
	var mark: Dictionary = stage5c_loaded[move.body_atlas][cell]
	var anchor: Array = mark.root
	return {"cell": cell, "texture": frames[cell], "anchor": Vector2(anchor[0], anchor[1])}

func make_assist_visual(atlas: String, size: Array) -> AssistVisual:
	var frames: Array = pixel_atlases.get("stage5c/" + atlas, [])
	var marks: Array = stage5c_loaded.get(atlas, [])
	if frames.is_empty() or marks.size() != frames.size():
		return null
	var visual := AssistVisual.new()
	visual.name = atlas
	visual.atlas = atlas
	visual.frames = frames
	visual.marks = marks
	visual.draw_size = ranged_box(size, Vector2.ZERO)
	add_child(visual, true)
	return visual

func free_assist_visuals(ally: Dictionary) -> void:
	for key in ["visual", "impact"]:
		var visual: AssistVisual = ally.get(key)
		if is_instance_valid(visual):
			visual.queue_free()

func assist_effect_sample(ally: Dictionary, impact: bool = false) -> Dictionary:
	var visual: AssistVisual = ally.impact if impact else ally.visual
	if not is_instance_valid(visual):
		return {}
	var move: Dictionary = move_data.assist[ally.id]
	var age := maxi(0, int(ally.age) - 1)
	if not impact:
		return visual.sample(assist_effect_cell(move, age, visual.frames.size()))
	var elapsed := age - int(move.hit_frames.back())
	var cell := int(move.impact_hit_cell) + elapsed / 3
	return visual.sample(cell) if elapsed >= 0 and cell < visual.frames.size() else {}

func draw_assist_actor(ally: Dictionary) -> void:
	var sample := assist_actor_sample(ally)
	if sample.is_empty():
		return
	var tint := Color(1.6, 1.6, 1.6) if ally.blink > 0 else Color.WHITE
	draw_assist_texture(ally, sample.texture, Vector2(256, 256), sample.anchor / 256.0, tint)

func draw_assist_effect(ally: Dictionary) -> void:
	var sample := assist_effect_sample(ally)
	if sample.is_empty():
		return
	var move: Dictionary = move_data.assist[ally.id]
	var tail := float(int(ally.age) - 1 - int(move.hit_frames.back())) / maxf(1, float(move.frames - move.hit_frames.back()))
	var fade := 1.0 - smoothstep(0.30, 1.0, tail)
	draw_assist_texture(ally, sample.texture, sample.size, sample.anchor / 512.0, Color(1, 1, 1, fade))
	var impact := assist_effect_sample(ally, true)
	if not impact.is_empty():
		draw_assist_texture(ally, impact.texture, impact.size, impact.anchor / 512.0, Color.WHITE)

func draw_assist_texture(ally: Dictionary, texture: Texture2D, size: Vector2, anchor: Vector2, tint: Color) -> void:
	var base: Vector2 = scr(ally.x, ASSIST_FLOOR_Y).round()
	var scaled: Vector2 = size * projection_scale()
	draw_set_transform(base, 0, Vector2(ally.face, 1))
	draw_texture_rect(texture, Rect2(-scaled * anchor, scaled), false, tint)
	draw_set_transform(Vector2.ZERO)

func battle():
	if stage4_mask:
		draw_rect(get_viewport_rect(),Color.BLACK)
		draw_battle_effects(true)
		draw_battle_effects(false)
		return
	stage()
	var super_freeze=int(theater_state.get("tier",0))>0
	if not super_freeze and not suppress_dimming and cut>0 and not suppress_vfx:
		draw_rect(get_viewport_rect(),Color(0.01,0.02,0.026,0.22*clampf(cut/5.0,0,1)))
	draw_battle_effects(true)
	if flash_behind_fighters:
		draw_battle_flash()
	for ally in allies:
		if not suppress_vfx:draw_assist_effect(ally)
		if not hide_fighters:draw_assist_actor(ally)
	if not hide_fighters:
		for f in fighters:draw_fighter(f)
	draw_battle_effects(false)
	if round_config.boxes or (training and training_diagnostics):
		for f in fighters:draw_collision_boxes(f)
	if not suppress_vfx:
		if not flash_behind_fighters:
			draw_battle_flash()
		draw_phase_scene()
		if super_freeze:
			var viewport=get_viewport_rect()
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

func draw_battle_flash():
	if not suppress_vfx and flash>0 and flash_alpha>0.001:
		draw_rect(get_viewport_rect(),Color(1,0.96,0.86,minf(flash_alpha,0.35)))

func cast_anchor_sample(caster):
	var sample=actor_pose(caster)
	var asset=str(sample.get("key","")).get_file()
	if not sample.has("palm") and (asset.ends_with("-body") or asset.ends_with("-run") or asset.ends_with("-move-trans")):
		return pose.actor_pose(caster,false,false)
	return sample

func emitter(caster,move):
	var sample=cast_anchor_sample(caster)
	if sample.has("palm"):return simulation_actor_anchor(caster,sample,"palm")
	if move.get("move_id", "") == caster.profile.animation.get("legacy_super", "") and caster.get_art_config().has("legacy_super_palms"):
		var palms: Array = caster.get_art_config().legacy_super_palms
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

func fit_label(label,size,width):
	var font_size=int(size)
	while font_size>10 and font.get_string_size(label,HORIZONTAL_ALIGNMENT_LEFT,-1,font_size).x>width:
		font_size-=1
	return font_size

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
		if slot == "万解" and int(f.get_transform_config().get("awakening_form", -1)) >= 0:
			rows.append(["长按 " + awakening_key_label(side), slot, "主动觉醒", move_requirement(f, slot, move)])
			var special_chord := str(f.get_transform_config().get("special_transform_chord", ""))
			var chord_slot: int = KEYS.find(special_chord)
			if chord_slot >= 0:
				var special_key := "%s+%s" % [key_label_for(side, KEYS.find("attack")), key_label_for(side, chord_slot)]
				rows.append([special_key, "专属觉醒", str(move.get("name", "变身")), "%d 气" % int(move.get("qi", 0))])
		elif not move.is_empty() or slot == "瞬步":
			rows.append([row[0],slot,stage4b_move_name(f,slot),move_requirement(f,slot,move)])
	return rows

func move_requirement(f,slot,move):
	if slot=="瞬步":return "%d 耐力 · 带上下方向 %d"%[v5_rules.dash_stamina_cost,v5_rules.ghost_stamina_cost]
	if f.uses_river_parry() and str(f.get_counter_config().get("kind", "")) == "river" and slot=="招2":
		return "≥%d 水 · F%d–%d" % [f.movement.river_parry_min_water, f.movement.river_parry_first_tick, f.movement.river_parry_last_tick]
	if slot=="招2":
		var window=f.parry_window()
		return "受击触发 · F%d–%d"%[window.x,window.y]
	if slot=="万解":return "满 3 格气 · 长按 18 帧"
	if slot=="摔1":return "贴身 / 空中均可"
	var cost=int(move.get("qi",0))
	if cost>0:return "%d 气%s"%[cost," · 当前不足" if f.qi<cost else ""]
	if slot in ["砍2","砍3","砍4","砍5"]:return "连按第 %s 段"%slot.right(1)
	return ""

func result_portrait(profile):
	var key="stage4/"+profile+"-win"
	if pics.has(key):return key
	var manifest = fighter_registry.get_manifest_for_profile(profile)
	if manifest == null:
		return ""
	return str(manifest.get_art_config(profile).get("victory", ""))

func viewport_cover(texture: Texture2D, rect: Rect2) -> void:
	var texture_size := texture.get_size()
	var factor := maxf(rect.size.x / texture_size.x, rect.size.y / texture_size.y)
	var region := rect.size / factor
	draw_texture_rect_region(texture, rect, Rect2((texture_size - region) * 0.5, region))

func _draw():
	theater.clear_overlay()
	if plugins.vfx!=null:plugins.vfx.clear_portrait()
	battle_shaders.begin_frame()
	if not warmed_draw:
		warmed_draw=true
		for atlas in warm_textures:draw_texture_rect(atlas,Rect2(0,0,2,2),false)
	if stage_only:
		stage()
		if ui_router != null:ui_router.sync_layers()
		return
	match view:
		"title":
			var background="title_bg" if pics.has("title_bg") else "fallback_title"
			var art: Texture2D = pics.get(background, pics.get("poster"))
			if art != null:viewport_cover(art, get_viewport_rect())
		"select","settings","match":
			draw_stage_plate(0,get_viewport_rect())
		"fight":
			if not fighters.is_empty():battle()
		"pause":
			if not fighters.is_empty():battle()
		"result":
			draw_stage_plate(stage_index,get_viewport_rect())
		"loading":
			draw_stage_plate(stage_index,get_viewport_rect())
	if ui_router != null:
		ui_router.sync_layers()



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

func playable_profile_ids() -> Array[String]:
	var out: Array[String] = []
	for id in ids:
		var manifest = fighter_registry.get_manifest(str(id))
		if manifest != null:
			for form_id in manifest.get_form_ids():
				out.append(str(form_id))
	return out

func validate_combat_profiles():
	for id in playable_profile_ids():
		var spec=combat_profiles.get(id,{})
		var definitions=spec.get("moves",{})
		var hero=ids.find(spec.get("base_id",""))
		if hero<0:return false
		if move_data.heroes[hero].is_empty():
			for slot in spec.get("normal_chain", []):
				if not definitions.has(slot) or definitions[slot].get("hit_frames", []).is_empty():
					push_error("角色普攻配置缺项 %s/%s" % [id, slot])
					return false
			continue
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

func resume_match() -> void:
	training_step_mode = false
	step_request = false
	go("fight")

func apply_training_profile(f: RefCounted, id: String) -> void:
	var current: String = f.profile_id if id.is_empty() else id
	var selected_manifest = fighter_registry.get_manifest_for_profile(current)
	if selected_manifest == null:
		return
	var hero_index: int = ids.find(selected_manifest.id)
	if hero_index < 0:
		return
	if not f.move.is_empty():
		f.signal_fx.append(["interrupt", f.cast_serial, f.move.slot, f.unpaid_cost])
	f.hero = hero_index
	f.base_profile_id = ids[hero_index]
	f.forms = databases[hero_index]
	f.base_moves = move_data.heroes[hero_index]
	f.ext.clear()
	f._sync_handlers_for_base(true)
	if f.forms.is_empty():
		f.forms = [f._build_fallback_pack()]
	f.set_form_index(selected_manifest.get_form_index(current))
	f.phase_handler.on_training_form_selected(f)
	f.stun = 0
	f.impact_hold = 0
	f.flight_age = 0
	f.juggle_hits = 0
	f.jump_windup = 0
	f.landing_frames = 0
	f.wall_launch_direction = 0
	f.vx = 0.0
	f.play("站立" if f.y >= 0.0 else "落")

func reset_stage3c_training() -> void:
	fighters[0].x = stage_data.spawn[0][0]
	fighters[1].x = fighters[0].x + training_distance
	for side in 2:
		var f: RefCounted = fighters[side]
		f.training_resources = true
		f.movement = v5_rules.duplicate()
		f.replenish_training_resources()
		f.qi = float(training_qi) if side == training_side else 300.0
		f.movement.max_air_jumps = training_jumps - 1 if side == training_side else v5_rules.max_air_jumps
		apply_training_profile(f, training_profile if side == training_side else training_opponent_profile)
		f.snapshot_prev_render_pos()
	training_inputs = ["", ""]
	training_trace = {}
	training_contact = ""

func update_training_dummy(input_hold: Array, input_taps: Array) -> void:
	var side: int = 1 - training_side
	var dummy: RefCounted = fighters[side]
	var player: RefCounted = fighters[training_side]
	var hit_frames: Array = player.move.get("hit_frames", [])
	match training_dummy:
		1:
			input_hold[side] = {"down": true}
		2:
			if trace_tick % 100 == 15:
				cast_projectile(side, Vector2(dummy.x, -13), Vector2(dummy.face * 22, 0), Vector2(36, 34),
					{"power": 45, "hitType": 2, "slot": "训练低波"}, "ground_wave", 34)
				impact_audio.play_effect("dash")
		3:
			if dummy.stun == 0 and not dummy.locked and player.locked and not hit_frames.is_empty() \
					and player.elapsed > int(hit_frames.back()) and absf(player.x - dummy.x) <= float(dummy.movement.normal_ranges[0]):
				input_taps[side] = {"attack": true}
		4:
			var incoming: bool = not hit_frames.is_empty() and absf(player.x - dummy.x) <= float(player.move.get("reach", 170.0)) + 30.0
			incoming = incoming or shots.any(func(shot: Dictionary) -> bool:
				return int(shot.side) != side and absf(float(shot.x) - dummy.x) < 160.0)
			input_hold[side] = {"down": incoming}
		5:
			var prev_diff: int = difficulty
			difficulty = training_settings.dummy_ai_difficulty
			decide_cpu(dummy, player)
			difficulty = prev_diff
			input_hold[side] = ai_hold
			input_taps[side] = pressed_ai

func set_training_distance_tier(tier: int) -> void:
	training_settings.set_distance_tier(tier)
	training_distance = training_settings.get_distance()
	var repos: Dictionary = training_settings.compute_reposition(float(stage_data.left), float(stage_data.right), float(stage_data.spawn[0][0]), "spawn")
	if fighters.size() >= 2:
		fighters[0].x = float(repos["p1_x"])
		fighters[1].x = float(repos["p2_x"])
		fighters[0].y = 0.0
		fighters[1].y = 0.0
		fighters[0].vx = 0.0
		fighters[1].vx = 0.0
		fighters[0].face = int(repos["p1_face"])
		fighters[1].face = int(repos["p2_face"])
		fighters[0].snapshot_prev_render_pos()
		fighters[1].snapshot_prev_render_pos()
		update_camera()
	queue_redraw()

func training_key(code: Key) -> bool:
	var f: RefCounted = fighters[training_side]
	match code:
		KEY_F2:
			training_step_mode = not training_step_mode
			training_settings.step_mode = training_step_mode
			step_request = false
		KEY_PERIOD:
			if not training_step_mode:
				return false
			step_request = true
		KEY_F3:
			var profiles := playable_profile_ids()
			training_profile = profiles[(profiles.find(f.profile_id) + 1) % profiles.size()]
			chosen[training_side] = ids.find(fighter_registry.resolve_base_id(training_profile))
			apply_training_profile(f, training_profile)
		KEY_F4:
			new_round()
			taps = [{}, {}]
		KEY_F5:
			training_jumps = 6 if training_jumps == 4 else 4
			training_settings.air_jumps = training_jumps
			f.movement.max_air_jumps = training_jumps - 1
		KEY_F6:
			training_qi = training_settings.cycle_qi_preset()
			f.qi = float(training_qi)
		KEY_F7:
			training_dummy = training_settings.cycle_dummy_behavior(true)
		KEY_F8:
			training_panel_open = not training_panel_open
			training_settings.panel_open = training_panel_open
		KEY_F9:
			training_diagnostics = training_settings.toggle_hitboxes()
		KEY_F10:
			training_camera = (training_camera + 1) % 4
			training_settings.camera_preset = training_camera
			camera = (fighters[0].x + fighters[1].x) * 0.5
			update_camera()
		KEY_F11:
			set_training_distance_tier(training_settings.cycle_distance_tier())
		KEY_F12:
			training_opponent_profile = f.profile_id
			f.movement.max_air_jumps = v5_rules.max_air_jumps
			training_side = 1 - training_side
			training_settings.player_side = training_side
			training_profile = fighters[training_side].profile_id
			fighters[training_side].movement.max_air_jumps = training_jumps - 1
		_:
			return false
	queue_redraw()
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
	var motion := float(move.step) * float(a.get_combat_config().get("move_speed_scale", 1.0))
	var height_scale: float = a.get_normal_height_scale() if a.get_combat_config().get("scale_skill_bounds", false) else 1.0
	if a.movement.get("stage5a",false):
		if behavior=="tri_union":
			tri_union_strike(side,move,index,hit)
			return
		if move.slot=="上必杀" and behavior in ["pierce","tri_breath"]:
			cast_projectile(side,origin,Vector2(a.face*(42 if behavior=="pierce" else 33),0),Vector2(reach,109.0 * height_scale),hit,
				"dragon_roar",38,{"effect_id":id,"stage":index,"trail":[],"weakens":false})
			if not uses_form_audio(a):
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
		var extent=Vector2(reach,(62.0 if behavior not in ["tri_breath","pierce"] else 109.0) * height_scale)
		for bolt in range(int(pattern[2])):
			var vertical=float(pattern[1])+spread+(bolt-1)*7.0 if pattern[2]>1 else float(pattern[1])+spread
			var speed=float(move.get("bolt_speed",pattern[0])) if a.movement.get("stage5c",false) else float(pattern[0])
			var life=85 if a.movement.get("stage5c",false) and move.slot=="招1" else 38
			cast_projectile(side,origin,Vector2(a.face*speed,vertical),extent,hit,projectile_kind,life,{"effect_id":id,"stage":index,"trail":[]})
		if not uses_form_audio(a):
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
			var left=a.x-22 if a.face>0 else a.x-reach
			area=Rect2(left,a.y-22,reach+22,185)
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
	var bottom: float = area.end.y
	area.size.y *= height_scale
	area.position.y = bottom - area.size.y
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
	var tall: float = 300.0 * a.get_normal_height_scale()
	var area := Rect2(aim-float(move.reach)*0.5,-tall,float(move.reach),tall)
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
			"tri_union":true,"tri_union_link":linked,"hit_index":index,"segment":index+1,"phase":phase,"hitType":5 if final else 2,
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
	var manifest = fighter_registry.get_manifest_for_profile(profile)
	if manifest == null:
		return mugshot(profile)
	var art: Dictionary = manifest.get_art_config(profile)
	var faces: Dictionary = art.get("phase_faces", {})
	return str(faces.get(profile, art.get("mugshot", mugshot(manifest.id))))

func profile_select(profile):
	var key="stage4/"+profile+"-select"
	if pics.has(key):
		return key
	var manifest = fighter_registry.get_manifest_for_profile(profile)
	if manifest != null:
		var art: Dictionary = manifest.get_art_config(profile)
		var select := str(art.get("select", "portraits/big_" + profile))
		if pics.has(select):
			return select
	return profile_face(profile)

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
	elif label not in playable_profile_ids():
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
	var index := int(f.get_art_config().get("move_icons", {}).get(slot, -1))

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
