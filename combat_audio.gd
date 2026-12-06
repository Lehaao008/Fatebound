extends Node

const CombatSfxSynthScript = preload("res://scripts/battle/combat_sfx_synth.gd")
const CHANNELS=["Battle","SFX","Voice"]
const MONITORS=["Battle Post","SFX Post","Voice Post"]
const MUTE_DB=-80.0
const VOICE_DB=-6.0

## Tactile procedural layer accent map when playing legacy manifest cues
const PUNCH_ACCENT_LAYERS := {
	"sword_swing": ["blade_swing", -12.5],
	"sword_fly": ["blade_swing", -13.0],
	"hit_heavy": ["heavy_hit", -11.0],
	"hit_launch": ["heavy_hit", -10.5],
	"hit_break": ["guard_crush_shatter", -9.5],
	"parry": ["parry_gong", -10.0],
	"ult_charge": ["super_freeze_boom", -10.0],
	"blood_dash": ["dash_whoosh", -11.5],
}

var sfx_synth = CombatSfxSynthScript.new()
var synth_bank: Dictionary = {}
var external_ids: Dictionary = {}
var variants={}
var voices=[]
var bgm_streams={}
var voice_streams={}
var cues={}
var bgm_player: AudioStreamPlayer
var speech=[]
var current_bgm=""
var target_bgm_db=-10.0
var duck_ticks=0
var mix_db=[0.0,0.0,0.0]
var mix_gain=[0.0,0.0,0.0]
var channel_indices=[]
var rng=RandomNumberGenerator.new()
var simulation_step=0
var trace: FileAccess
var trace_start=0
var recent={}
var recent_order=[]

func ensure_bus(title: String, parent: String) -> int:
	var index=AudioServer.get_bus_index(title)
	if index==-1:
		index=AudioServer.bus_count
		AudioServer.add_bus()
		AudioServer.set_bus_name(index,title)
		AudioServer.set_bus_send(index,parent)
	return index

func _ready():
	var combat=ensure_bus("Combat","Master")
	var compressor=AudioEffectCompressor.new()
	compressor.threshold=-18
	compressor.ratio=3
	AudioServer.add_bus_effect(combat,compressor)
	var limiter=AudioEffectLimiter.new()
	limiter.ceiling_db=-1
	AudioServer.add_bus_effect(0,limiter)
	for index in MONITORS.size():
		ensure_bus(MONITORS[index],"Master" if index==0 else "Combat")
	for index in CHANNELS.size():
		channel_indices.append(ensure_bus(CHANNELS[index],MONITORS[index]))
	if FileAccess.file_exists("res://data/audio-manifest.json"):
		var manifest=JSON.parse_string(FileAccess.get_file_as_string("res://data/audio-manifest.json"))
		if manifest is Dictionary:
			cues=manifest.get("music",{})
			for entry in manifest.get("effects",[]):
				var samples=[]
				for variant in entry.variants:
					var path="res://audio/v3/"+variant.file
					if ResourceLoader.exists(path):samples.append(load(path))
				if not samples.is_empty():
					variants[entry.id]=samples
					external_ids[entry.id]=true
			for cue in cues.values():
				var key=cue[0]
				var path="res://audio/bgm/"+key+".mp3"
				if not bgm_streams.has(key) and ResourceLoader.exists(path):
					var stream=load(path)
					if stream is AudioStreamMP3:stream.loop=true
					bgm_streams[key]=stream
			for key in manifest.get("voice",[]):
				var path="res://audio/voice/"+key+".mp3"
				if ResourceLoader.exists(path):voice_streams[key]=load(path)

	# Wire Stage 5C deterministic procedural SFX synthesizer (`combat_sfx_synth.gd`)
	synth_bank=sfx_synth.integrate_combat_audio(self)

	rng.randomize()
	for index in 18:
		var player=AudioStreamPlayer.new()
		add_child(player)
		player.bus="SFX"
		voices.append(player)
	bgm_player=AudioStreamPlayer.new()
	bgm_player.bus="Battle"
	bgm_player.volume_db=-10.0
	add_child(bgm_player)
	for index in 2:
		var speaker=AudioStreamPlayer.new()
		speaker.bus="Voice"
		speaker.volume_db=VOICE_DB
		add_child(speaker)
		speech.append(speaker)

func has_effect(id: String) -> bool:
	return variants.has(id) or synth_bank.has(id)

func get_synth_stream(id: String) -> AudioStreamWAV:
	return synth_bank.get(id, null)

func configure_trace(path: String):
	trace=FileAccess.open(path,FileAccess.WRITE)
	trace_start=Time.get_ticks_usec()
	if trace:trace.store_line("simulation_step,elapsed_ms,channel,event,identity")

func log_audio(channel: String, event: String, identity: String):
	if trace:
		trace.store_line("%d,%.3f,%s,%s,%s"%[simulation_step,(Time.get_ticks_usec()-trace_start)/1000.0,channel,event,identity])
		trace.flush()

func clear_events():
	recent.clear()
	recent_order.clear()

func _acquire_voice() -> AudioStreamPlayer:
	var voice=voices[0]
	for candidate in voices:
		if not candidate.playing:
			voice=candidate
			break
	return voice

func play_effect(id, identity: String=""):
	var cue_id := str(id)
	if DisplayServer.get_name()=="headless":return
	if not variants.has(cue_id) and synth_bank.has(cue_id):
		variants[cue_id]=[synth_bank[cue_id]]
	if not variants.has(cue_id):return
	if identity!="":
		if recent.has(identity):return
		recent[identity]=true
		recent_order.append(identity)
		if recent_order.size()>192:recent.erase(recent_order.pop_front())
	var voice=_acquire_voice()
	var samples=variants[cue_id]
	voice.stream=samples[rng.randi_range(0,samples.size()-1)]
	voice.pitch_scale=rng.randf_range(0.96,1.04) if cue_id in ["parry","parry_gong","parry_counter","super_freeze","super_freeze_boom"] else rng.randf_range(0.92,1.08)
	voice.volume_db=(-6.2 if synth_bank.has(cue_id) else -7.0)+rng.randf_range(-1.2,1.2)
	voice.play()
	if external_ids.has(cue_id) and PUNCH_ACCENT_LAYERS.has(cue_id):
		var accent: Array = PUNCH_ACCENT_LAYERS[cue_id]
		var accent_id := str(accent[0])
		if synth_bank.has(accent_id):
			var layer_voice=_acquire_voice()
			if layer_voice!=voice and not layer_voice.playing:
				layer_voice.stream=synth_bank[accent_id]
				layer_voice.pitch_scale=rng.randf_range(0.96,1.04)
				layer_voice.volume_db=float(accent[1])
				layer_voice.play()
	log_audio("SFX",cue_id,identity)

func play_bgm(cue: String, restart: bool=false):
	if not cues.has(cue):return
	var entry=cues[cue]
	target_bgm_db=entry[1]
	if current_bgm==cue and not restart and bgm_player.playing:return
	current_bgm=cue
	if DisplayServer.get_name()=="headless" or not bgm_streams.has(entry[0]):return
	bgm_player.stream=bgm_streams[entry[0]]
	bgm_player.volume_db=MUTE_DB
	bgm_player.play(entry[2])
	log_audio("BGM",cue,entry[0])

func play_voice(id: String, duck_frames_count: int=180):
	if DisplayServer.get_name()=="headless" or not voice_streams.has(id):return
	duck_ticks=maxi(duck_ticks,duck_frames_count)
	var active=speech[0]
	for speaker in speech:
		if not speaker.playing:
			active=speaker
			break
	active.stream=voice_streams[id]
	active.play()
	log_audio("Voice",id,"")

func stop_voice():
	duck_ticks=0
	for speaker in speech:speaker.stop()

func set_mix(percentages: Array):
	for index in mix_db.size():
		var value=clampf(float(percentages[index])/100.0,0,1)
		mix_db[index]=MUTE_DB if value==0.0 else linear_to_db(value)
		var bus=channel_indices[index]
		if value==0.0:
			mix_gain[index]=MUTE_DB
			AudioServer.set_bus_volume_db(bus,MUTE_DB)
		AudioServer.set_bus_mute(bus,value==0.0)

func tick_audio(extra_duck: bool=false):
	for index in mix_db.size():
		mix_gain[index]=move_toward(mix_gain[index],mix_db[index],4.0)
		AudioServer.set_bus_volume_db(channel_indices[index],mix_gain[index])
	if duck_ticks>0:duck_ticks-=1
	if bgm_player.playing:
		var drop=7.0 if duck_ticks>0 or speech.any(func(speaker):return speaker.playing) else (3.0 if extra_duck else 0.0)
		bgm_player.volume_db=lerpf(bgm_player.volume_db,target_bgm_db-drop,0.15)
