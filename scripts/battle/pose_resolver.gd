extends RefCounted

var arena
var atlas_scales := {}
var stage5c_render_scales := {}
const LINK_BRIDGE_TICKS := 2
const E_EXTENDED_GRIDS=[Vector2i(12,1),Vector2i(6,2),Vector2i(16,1),Vector2i(8,2),Vector2i(4,4)]
const DEFAULT_SCALE_PROFILE := {
	"world_standing_height": 120.0,
	"px_to_world": 0.65,
	"v4_atlas_scale": 1.0,
	"fallback_atlas_scale": 1.25,
	"legacy_root": [64, 105],
	"idle_reference": {},
	"atlases": {},
}

func _init(owner):
	arena=owner

func _fighter_art_id(f) -> String:
	if f != null and f.has_method("get_locomotion_family"):
		var fam := str(f.get_locomotion_family())
		if fam != "":
			return fam
	if f != null and "base_profile_id" in f and str(f.base_profile_id) != "":
		return str(f.base_profile_id)
	if f != null and f.hero >= 0 and f.hero < arena.ids.size():
		return str(arena.ids[f.hero])
	return str(f.profile_id) if f != null else ""

func _fighter_art_cfg(f) -> Dictionary:
	if f != null and f.has_method("get_art_config"):
		return f.get_art_config()
	return f.profile.get("art", {}) if f != null and f.profile is Dictionary else {}

func _fighter_normal_slots(f) -> Array:
	if f != null and f.has_method("get_normal_slots"):
		return f.get_normal_slots()
	return arena.Fighter.NORMAL_SLOTS

func _fighter_scale_profile(f) -> Dictionary:
	if arena.fighter_scales.has(f.profile_id):
		return arena.fighter_scales[f.profile_id]
	var art_id := _fighter_art_id(f)
	if arena.fighter_scales.has(art_id):
		return arena.fighter_scales[art_id]
	return DEFAULT_SCALE_PROFILE

func fighter_pose(f):
	var art_cfg := _fighter_art_cfg(f)
	var anim: Dictionary = f.profile.get("animation", {})
	var normal_slots := _fighter_normal_slots(f)
	var first_normal := str(normal_slots[0]) if not normal_slots.is_empty() else "砍1"
	var modern=""
	if f.action==first_normal:modern=str(anim.get("normal_j1",""))
	elif f.action=="超必杀":modern=str(anim.get("modern_super",""))
	if modern!="" and arena.v5_poses.has(modern):
		var phase=clampi(int(float(f.elapsed)*8/maxi(1,int(f.move.get("frames",24)))),0,7)
		if f.action=="超必杀" and str(art_cfg.get("super_release_curve",""))=="charge_release" and not f.move.get("hit_frames",[]).is_empty():
			var release_start=maxi(1,int(f.move.hit_frames.front()))
			var release_end=int(f.move.hit_frames.back())
			if f.elapsed<release_start:phase=clampi(floori(5.0*f.elapsed/release_start),0,4)
			elif f.elapsed<=release_end:phase=5
			else:phase=6 if f.elapsed<release_end+3 else 7
		return modern+"-"+str(phase)
	var sequence=f.move.get("v4_pose",[])
	if not sequence.is_empty():
		var index=clampi(floori(float(f.elapsed)*sequence.size()/maxi(1,int(f.move.get("frames",1)))),0,sequence.size()-1)
		return sequence[index]
	var a=f.action
	var id=f.hero
	var art_id=_fighter_art_id(f)
	var body_group={"站立":0,"走":1,"瞬步":2,"起跳":3,"跳":3,"跳中":3,"落":3,"落地":3,"防御":4,"防御恢复":4,"被打":5,"击飞":5,"击飞_落":5,"击飞_弹":5,"击飞_倒":6,"击飞_起":7,"起身":7}
	if f.form and not a.begins_with("击飞") and a!="被打" and not a in ["砍1","砍2","砍3","砍4","跳砍","跳招","空中必杀","招3"]:
		var label_start := int(f.data.labels.get(a, 1))
		var index=clampi(floori((f.frame-label_start)*4.0/maxi(1,f.last-label_start+1)),0,3)
		if a in body_group:index=clampi(int(body_group[a])/2,0,3)
		return "form-%d-%d"%[id*2+int(a in body_group),index]
	if a in body_group:
		var label_start := int(f.data.labels.get(a, 1))
		var span=maxi(1,f.last-label_start+1)
		var phase=clampi(floori(4.0*(f.frame-label_start)/span),0,3)
		if a in ["跳","跳中","落"]:phase=clampi(floori((f.vy+23.4)/11.7),0,3)
		elif a=="落地":phase=clampi(3-floori((f.landing_frames-1)/2.0),0,3)
		if f.stun>0:phase=mini(3,f.hurt_elapsed/2)
		var body="%sbody-%d-%d"%[art_id,body_group[a],phase]
		if arena.art_v4.has("%s/%s"%[art_id,body]):return body
	if a=="走" or a=="瞬步":return "motion-%d-0"%id
	if a.begins_with("防御"):return "motion-%d-1"%id
	if a=="被打" or a.begins_with("击飞") or a=="起身":return "motion-%d-2"%id
	if a in ["跳","落","落地","跳中"]:return "motion-%d-3"%id
	if a=="站立":return "pose-%d-0"%id
	var row=0
	if a in ["招3","上必杀","砍技2","跳砍"]:row=1
	elif a in ["摔1","摔2","砍技1","跳招"]:row=2
	elif a.begins_with("招1"):row=3
	elif a.begins_with("必杀") or a.begins_with("招2"):row=4
	elif a.begins_with("超必杀") or a=="万解":row=5
	var start=int(f.data.labels.get(a, 1))
	var phase=clampi(floori(4.0*f.elapsed/maxi(1,int(f.move.get("frames",f.last-start+1)))),0,3)
	if int(f.move.get("frames",0))==0:phase=clampi(floori(4.0*(f.frame-start)/maxi(1,f.last-start+1)),0,3)
	var dedicated={"摔1":0,"摔2":1,"上必杀":2,"空中必杀":3,"跳砍":4,"跳招":5,"招2":6,"招3":7}
	if dedicated.has(a):
		var special="%sarts-%d-%d"%[art_id,dedicated[a],phase]
		if arena.art_v4.has("%s/%s"%[art_id,special]):return special
	if a in ["砍1","砍2","砍3","砍4"]:
		return "%s-atk-%d-%d"%[art_id,int(a.right(1))-1,clampi(floori(4.0*f.elapsed/maxi(1,int(f.move.get("frames",1)))),0,3)]
	var key="%s-%d-%d"%[art_id,row,phase]
	return key if arena.art_v4.has("%s/%s"%[art_id,key]) else "pose-%d-%d"%[id,1+phase%3]

func pose_index(sequence, progress):
	return sequence[clampi(floori(progress*sequence.size()),0,sequence.size()-1)]

func five_swords_cell(elapsed):
	var releases=arena.stage3a.sword_release_elapsed
	if elapsed<3:return 0
	if elapsed<6:return 1
	if elapsed<int(releases[0]):return 2
	for index in range(4,-1,-1):
		var delta=elapsed-int(releases[index])
		if delta<0:continue
		if index==4:return 5 if delta<=3 else (6 if delta<18 else 7)
		return int(arena.stage3a.sword_release_cells[index]) if delta<=2 else 3
	return 2

func stage3b_pose(f):
	var art_cfg := _fighter_art_cfg(f)
	var anim: Dictionary = f.profile.get("animation", {})
	var form=int(f.form) if bool(art_cfg.get("stage3b_use_runtime_form", false)) else int(anim.get("legacy_form", 0))
	var legacy_super := str(anim.get("legacy_super", ""))
	if legacy_super!="" and f.action=="超必杀" and f.move.get("move_id")!=legacy_super:return {}
	var slot=f.action
	if slot=="招2" or slot=="防御":return {}
	if f.stun>0 or slot.begins_with("击飞"):
		if not slot.begins_with("击飞") and slot!="被打":return {}
		slot="受击"
	var art_id := _fighter_art_id(f)
	var definition=arena.stage3b_poses.get([art_id,form,slot],{})
	if definition.is_empty() or definition.atlas.begins_with("stage3a/"):return {}
	var key="stage3b/"+definition.atlas
	var cell=0
	if slot=="受击":
		cell=int(definition.reaction_offset)
		if f.action.begins_with("击飞"):cell+=2 if f.y<0 and f.vy<0 else 3
		elif f.action=="被打" and f.y>=0 and f.movement.get("stage5c",false):cell+=clampi(f.hurt_alternator, 0, 1)
		elif f.impact_type>=2 or f.hurt_elapsed>=5:cell+=1
	elif definition.timeline is String:
		cell=five_swords_cell(maxi(0,f.elapsed-1))
	else:
		for step in definition.timeline:
			if f.elapsed<int(step[0]):break
			cell=int(step[1])
		var recovery=definition.get("recovery",[])
		if not recovery.is_empty() and f.elapsed>=int(recovery[0]):
			var common="stage3a/"+art_id+"-normal-b"
			if arena.pixel_motion.has(common):
				return {"key":common,"cell":int(recovery[1]),"texture":arena.pixel_motion[common][int(recovery[1])],"foot":Vector2(64,92)}
	if not arena.pixel_motion.has(key):return {}
	var foot=Vector2(definition.anchor_px[0],definition.anchor_px[1])
	var sample={"key":key,"cell":cell,"texture":arena.pixel_motion[key][cell],"foot":foot}
	var point=arena.stage3b_anchors.get(definition.atlas,{}).get(str(cell),[])
	if point.size()==2:sample[definition.anchor]=Vector2(point[0],point[1])
	return sample

func legacy_actor_pose(f):
	var sample=stage3c_pose(f)
	if not sample.is_empty():return sample
	sample=stage3b_pose(f)
	return stage3a_pose(f) if sample.is_empty() else sample

func actor_pose(f,victory=false,include_stage5b=true):
	var sample={}
	if not arena.capture_pose.is_empty() and arena.fighters[0]==f and not victory:sample=arena.capture_pose.duplicate()
	if sample.is_empty() and not victory and not _fighter_art_cfg(f).get("native_body", false):
		var suffix := str(f.move.get("body_pose", ""))
		if not suffix.is_empty() and f.stun == 0 and arena.round_intro_ticks <= 0:
			sample = authored_move_pose(f, suffix)
	if sample.is_empty() and _fighter_art_cfg(f).get("native_body", false):
		sample = native_manifest_pose(f, victory)
	if sample.is_empty() and not victory:sample=stage4b_pose(f,include_stage5b)
	if sample.is_empty() and not victory and f.action=="走" and f.movement.get("stage5b",false):sample=stage3a_pose(f)
	if sample.is_empty():sample=stage3c_pose(f,true) if victory else legacy_actor_pose(f)
	if sample.is_empty():
		var texture=fallback_pixel_pose(f,victory)
		if texture==null:
			var art_id := _fighter_art_id(f)
			var key="%s/%s"%[art_id,fighter_pose(f)]
			texture=arena.art_v4.get(key)
			if texture==null:return {}
			sample={"key":"v4/"+key,"cell":0,"texture":texture,"foot":Vector2(texture.get_width()*0.5,texture.get_height())}
		else:
			var source=arena.pixel_sources.get(texture.get_instance_id(),["fallback",0])
			var registered=_fighter_scale_profile(f).legacy_root
			var foot=Vector2(registered[0],registered[1]) if texture.get_height()==112 else Vector2(texture.get_width()*0.5,texture.get_height())
			sample={"key":source[0],"cell":source[1],"texture":texture,"foot":foot}
	var landmarks=arena.legacy_landmarks.get(f.profile_id,{}).get(sample.key,{}).get(str(sample.cell),{})
	for landmark in landmarks:
		var point=landmarks[landmark]
		if not sample.has(landmark):sample[landmark]=Vector2(point[0],point[1])
	sample["profile"]=f.profile_id
	var units: float = fighter_pixel_scale(f, sample)
	sample["atlas_scale"] = units
	if f.movement.get("stage5c", false) and not victory:
		units = calibrated_render_scale(f, sample, units)
	sample["render_scale"] = units
	if not victory:
		_attach_dynamic_motion_meta(f, sample)
	return sample

func _attach_dynamic_motion_meta(f, sample: Dictionary) -> void:
	var micro_scale := Vector2.ONE
	var lean_rad := 0.0
	var motion_ghost := false
	var action: String = str(f.action)
	var heavy_normals := ["砍4", "砍5", "砍6"]
	var rush_skills := ["砍技1", "砍技2", "背身", "派生3", "派生4", "招3"]
	var super_slots := ["必杀", "上必杀", "超必杀"]
	if action in heavy_normals:
		var hits: Array = f.move.get("hit_frames", [])
		var first: int = int(hits[0]) if not hits.is_empty() else 4
		var active_end: int = first + arena.normal_active_length(f) - 1
		if f.elapsed >= maxi(1, first - 1) and f.elapsed <= active_end + 2:
			var intensity := 0.035 if action == "砍4" else (0.048 if action == "砍5" else 0.062)
			var u := 1.0 - clampf(float(maxi(0, f.elapsed - first)) / float(maxi(1, active_end - first + 2)), 0.0, 1.0)
			micro_scale = Vector2(1.0 + intensity * u, 1.0 - intensity * 0.45 * u)
			lean_rad = (0.045 + intensity) * u
			motion_ghost = true
	elif action in rush_skills:
		var dur := maxi(4, int(f.move.get("frames", 14)))
		var u2 := sin(clampf(float(f.elapsed) / float(dur), 0.0, 1.0) * PI)
		if f.elapsed >= 1 and f.elapsed < dur - 2:
			micro_scale = Vector2(1.0 + 0.045 * u2, 1.0 - 0.020 * u2)
			lean_rad = 0.075 * u2
			motion_ghost = true
	elif action in super_slots:
		var dur3 := maxi(8, int(f.move.get("frames", 24)))
		if f.elapsed >= 2 and f.elapsed < dur3 - 3:
			var pulse := 0.032 * sin(float(f.elapsed) * 0.45)
			micro_scale = Vector2(1.0 + pulse, 1.0 - pulse * 0.45)
			lean_rad = 0.04
			motion_ghost = true
	elif action == "走" and absf(float(f.vx)) > 12.0:
		lean_rad = 0.042
	sample["micro_scale"] = micro_scale
	sample["lean_rad"] = lean_rad
	sample["motion_ghost"] = motion_ghost
	if motion_ghost:
		var pal = f.profile.get("vfx_palette", {}) if ("profile" in f and f.profile != null) else {}
		var tint_raw = pal.get("swing", pal.get("tint", "")) if pal is Dictionary else ""
		var tint := Color.from_string(str(tint_raw), Color("#38C4FF") if f.profile_id == "lg3" else (Color("#FFC83B") if f.profile_id.begins_with("lg") else Color("#46E0B8")))
		sample["ghost_tint"] = tint

func calibrated_render_scale(f, sample: Dictionary, units: float) -> float:
	var key: String = sample.key
	var scale_profile: Dictionary = _fighter_scale_profile(f)
	if key.begins_with("stage5c/"):
		var fixed_reference := float(scale_profile.get("native_reference_px", 0.0))
		if fixed_reference > 0.0:
			return float(scale_profile.world_standing_height) / fixed_reference
		if not stage5c_render_scales.has(key):
			var marks: Array = arena.stage5c_loaded.get(key.trim_prefix("stage5c/"), [])
			var reference: Dictionary = marks[0] if not marks.is_empty() and marks[0] is Dictionary else {}
			var foot: Array = reference.get("foot_anchor", [])
			var head: Array = reference.get("head_top", [])
			var ref_height: float = float(foot[1])-float(head[1]) if foot.size()==2 and head.size()==2 else 0.0
			stage5c_render_scales[key] = float(scale_profile.world_standing_height)/ref_height if ref_height>0.0 else units
		return stage5c_render_scales[key]
	var reference: Dictionary = scale_profile.get("idle_reference", {})
	var height := float(scale_profile.get("legacy_render_reference_px", {}).get(key, 0.0))
	if not reference.is_empty() and key == str(reference.get("atlas", "")):
		var atlas: Dictionary = scale_profile.get("atlases", {}).get(key, {})
		height = float(reference.ref_px_height) * sample.texture.get_height() / float(reference.cell_height)
		# The legacy idle atlas records the complete silhouette at the original runtime cell size.
		if atlas.has("height_with_hair_horns"):
			height = float(atlas.height_with_hair_horns) * sample.texture.get_height() / float(arena.stage4b.runtime_cell[1])
	if height > 0.0:
		sample["neutral_ref_height_px"] = height
		return float(scale_profile.world_standing_height) / height
	return units

func pose_world_anchor(f,sample,key):
	var scale: float = sample.get("render_scale", fighter_pixel_scale(f,sample))
	var delta=(sample[key]-sample.foot)*scale
	return Vector2(f.x+delta.x*f.face,f.y+delta.y)

func simulation_actor_anchor(f,sample,key):
	var delta=(sample[key]-sample.foot)*fighter_pixel_scale(f,sample)
	return Vector2(f.x+delta.x*f.face,f.y+delta.y)

func hammer_ground_anchor(f):
	var art_cfg := _fighter_art_cfg(f)
	var key := str(art_cfg.get("hammer_anchor_atlas", ""))
	var point=arena.stage3b_anchors.get(key,{}).get("4",[]) if key != "" else []
	if key!="" and f.form==0 and arena.pixel_motion.has("stage3b/"+key) and point.size()==2:
		var sample={"key":"stage3b/"+key,"foot":Vector2(64,92),"ground":Vector2(point[0],point[1])}
		var world=simulation_actor_anchor(f,sample,"ground")
		return Vector2(world.x,0)
	return Vector2(f.x+f.face*66,0)

func stage3a_pose(f):
	var art_cfg := _fighter_art_cfg(f)
	if bool(art_cfg.get("skip_stage3a", false)) or f.stun>0:return {}
	var key=""
	var cell=0
	var id=_fighter_art_id(f)
	match f.action:
		"走":
			if is_zero_approx(f.vx):return {}
			key=id+"-run"
			cell=f.locomotion.run_cell(f, 8, f.get_walk_distance())
		"瞬步":
			key=id+"-air"
			cell=mini(3,f.animation_step/3)
		"起跳","跳","跳中","落","落地":
			key=id+"-air"
			cell=4 if f.jump_windup>0 else (7 if f.action=="落地" else (5 if f.vy<-4 else 6))
		"砍1","砍2","砍3","砍4","砍5":
			var segment=int(f.action.right(1))-1
			key=id+("-normal-a" if segment<2 else "-normal-b")
			var cells=arena.stage3a.normal_cells[segment]
			var hit=int(f.move.hit_frames[0])-1
			var index=0 if f.elapsed<hit else (1 if f.elapsed<hit+4 else 2+int(f.normal_cancel_window()))
			cell=int(cells[mini(index,cells.size()-1)])
		"超必杀":
			var five_id := str(art_cfg.get("five_swords_move_id", ""))
			var five_atlas := str(art_cfg.get("five_swords_atlas", ""))
			if five_id=="" or five_atlas=="" or f.move.get("move_id")!=five_id:return {}
			key=five_atlas
			cell=five_swords_cell(maxi(0,f.elapsed-1))
		_:return {}
	key="stage3a/"+key
	if not arena.pixel_motion.has(key):return {}
	var foot=Vector2(arena.stage3a.actor_foot_atlas_px[0],arena.stage3a.actor_foot_atlas_px[1])
	var sample={"key":key,"cell":cell,"texture":arena.pixel_motion[key][cell],"foot":foot}
	var palms=arena.stage3a.get("palms_atlas_px",[])
	var five_atlas_key := "stage3a/" + str(art_cfg.get("five_swords_atlas", ""))
	if five_atlas_key != "stage3a/" and key==five_atlas_key:
		if palms.size()!=8:return {}
		sample["palm"]=Vector2(palms[cell][0],palms[cell][1])
	return sample

func fighter_pixel_scale(f: RefCounted, sample: Dictionary) -> float:
	if sample.has("atlas_scale"):
		return float(sample.atlas_scale)
	var key: String = str(sample.get("key", ""))
	var scale: Dictionary = _fighter_scale_profile(f)
	var fallback: float = float(scale.v4_atlas_scale if key.begins_with("v4/") else scale.fallback_atlas_scale)
	return float(atlas_scales.get(f.profile_id, {}).get(key, fallback))

func pixel_pose(f,victory=false):
	return actor_pose(f,victory).get("texture")

func fallback_pixel_pose(f,victory=false):
	var art_id := _fighter_art_id(f)
	var art_cfg := _fighter_art_cfg(f)
	var motion=arena.pixel_motion.get(art_id+"-motion",[])
	var combat=arena.pixel_motion.get(art_id+"-combat",[])
	if motion.is_empty() or combat.is_empty():
		var key=fighter_pose(f)
		var sequence=arena.pixel_fallback_poses.get(key.rsplit("-",true,1)[0],[])
		if not sequence.is_empty():return sequence[int(key.get_slice("-",2))]
		return null
	var slot=str(f.move.get("slot",f.action))
	var progress=float(f.elapsed)/maxf(1,float(f.move.get("frames",1)))
	var awakened_key := str(art_cfg.get("awakened_atlas", ""))
	var awakened: Array = arena.pixel_motion.get(awakened_key, []) if awakened_key != "" else []
	var has_awakened: bool = not awakened.is_empty()
	if has_awakened:
		if victory:return awakened[0]
		if f.stun>0 or f.action.begins_with("击飞"):return awakened[11]
		if f.y<0 and slot not in ["跳砍","跳招","空中必杀"]:return awakened[1 if f.vy<0 else 0]
		if slot=="走":return awakened[2 + f.locomotion.run_cell(f, 2, f.get_walk_distance())]
		if slot=="瞬步":return awakened[2 + clampi(f.animation_step / 3, 0, 1)]
		if slot=="招2":return awakened[9]
		if slot.begins_with("防御"):return awakened[10]
		if slot.begins_with("砍") or slot.begins_with("派生"):return awakened[pose_index([4,5,6,7],progress)]
		if f.locked:return awakened[8]
		return awakened[int(f.animation_step / 12) % 2] if slot == "站立" else awakened[0]
	var air=arena.pixel_motion.get("stage2-air-throw",[])
	if not air.is_empty() and f.hero >= 0:
		var air_slots={"起跳":0,"跳":1,"跳中":1,"落":1,"跳砍":2,"跳招":2,"摔1":3,"起身":4}
		var index=5 if victory else air_slots.get(slot,-1)
		if index>=0 and not has_awakened and f.hero*6+index < air.size():return air[f.hero*6+index]
	if victory:return motion[0]
	var attack_poses: Dictionary = art_cfg.get("attack_poses", {})
	var fallback_style := str(art_cfg.get("fallback_style", f.profile.get("hud_theme", {}).get("gauge_type", "")))
	if fallback_style=="river":
		if slot=="万解":return combat[11]
		var awakened_cell := int(art_cfg.get("awakened_super_pose_cell", -1))
		if awakened_cell >= 0 and slot in ["必杀","上必杀","超必杀","空中必杀"] and progress>=0.30 and progress<0.75:return combat[awakened_cell]
		if attack_poses.has(slot):return combat[pose_index(attack_poses[slot],progress)]
	else:
		if slot=="招2":return motion[8]
		if slot=="必杀":
			var hits: Array = f.move.get("hit_frames", [])
			var first_hit: int = int(hits[0]) if not hits.is_empty() else 1
			if f.y<0 or f.elapsed+1<first_hit:return combat[9]
			return combat[10] if progress<0.73 else combat[7]
		var berserk_active: bool = f.is_berserk_active() if f.has_method("is_berserk_active") else false
		if slot in ["超必杀","万解"] or (berserk_active and (f.y<0 or arena.phase_scene.get("side",-1)>=0 and arena.fighters[arena.phase_scene.side]==f)):
			return combat[11]
		if attack_poses.has(slot):return combat[pose_index(attack_poses[slot],progress)]
	match slot:
		"站立":return motion[int(f.animation_step / 6) % 4]
		"防御恢复":return motion[3 - clampi(f.animation_step / 3, 0, 3)]
		"走":return motion[4 + f.locomotion.run_cell(f, 4, f.get_walk_distance())]
		"瞬步":return motion[4 + clampi(f.animation_step / 3, 0, 3)]
		"起跳","跳","跳中","落","落地":return motion[8 if f.vy<7 else 9]
		"防御":return motion[8]
		"被打","击飞","击飞_落","击飞_弹":return motion[10]
		"击飞_倒":return motion[11]
		"起身":return motion[9 if f.animation_step<8 else 0]
	return motion[0]

func load_stage3c_art():
	var path="res://art/pixel/stage3c/manifest.json"
	if FileAccess.file_exists(path):
		var manifest=arena.read_data(path)
		if manifest.get("actor_cell_runtime",[])==arena.stage3c.actor_cell_runtime:
			arena.stage3c_installed=manifest.get("assets",{})
	var cell=Vector2(arena.stage3c.actor_cell_runtime[0],arena.stage3c.actor_cell_runtime[1])
	for item in arena.stage3c.assets:
		var key="stage3c/"+item.id
		var count=12 if item.layout=="4x3" else 8
		var size=cell if item.kind=="body" else (Vector2(64,64) if item.kind=="icon" else Vector2(128,128))
		if arena.stage3c_installed.has(item.id):
			var cells=arena.actor_atlas(key,4,count,size)
			if not cells.is_empty():
				if item.kind=="body":arena.pixel_motion[key]=cells
				else:arena.pixel_atlases[key]=cells
		for i in item.slots.split("/").size():
			var slot=item.slots.split("/")[i]
			if item.kind=="body":arena.stage3c_body[[item.who,slot]]=[item.id,i,item.slots.split("/").size()]
			elif item.kind=="effect":arena.stage3c_fx[[item.who,slot]]=item.id

func load_stage4b_art():
	var scales=arena.read_data("res://data/config/fighter-scale.json")
	arena.fighter_scales=scales.profiles
	for id in arena.fighter_scales:
		if arena.fighter_scales[id].has("run_stride_world"):
			arena.run_strides[id]=float(arena.fighter_scales[id].run_stride_world)
		atlas_scales[id]={}
		for key in arena.fighter_scales[id].atlases:
			atlas_scales[id][key]=float(arena.fighter_scales[id].atlases[key].atlas_scale)
	arena.stage4b=arena.read_data("res://data/config/stage4b-animation.json")
	arena.stage4b_assets=arena.read_data("res://data/config/stage4b-assets.json")
	arena.legacy_landmarks=arena.read_data("res://data/config/stage4b-landmarks.json").profiles
	for group in [arena.pixel_motion,arena.pixel_fallback_poses]:
		for key in group:
			for cell in group[key].size():
				arena.pixel_sources[group[key][cell].get_instance_id()]=[key,cell]
	var path="res://art/pixel/stage4b/manifest.json"
	if not FileAccess.file_exists(path):return
	var manifest=arena.read_data(path)
	if manifest.get("version")!=1:return
	var marks_path="res://art/pixel/stage4b/landmarks.json"
	if FileAccess.file_exists(marks_path):arena.stage4b_landmarks=arena.read_data(marks_path)
	for item in arena.stage4b_assets:
		if not manifest.assets.has(item.id):continue
		var key="stage4b/"+item.id
		var source=arena.load_pixel_texture(key)
		var record=manifest.assets[item.id]
		var layout=Vector2i(int(record.get("columns",item.columns)),int(record.get("rows",item.rows)))
		if layout!=Vector2i(int(item.columns),int(item.rows)) and layout not in E_EXTENDED_GRIDS:continue
		var native=item.kind in ["body_16","vfx_mega"]
		if native and layout!=Vector2i(int(item.columns),int(item.rows)):continue
		var size=record.get("runtime_cell",arena.stage4b.runtime_cell)
		if not size is Array or size.size()!=2:continue
		var cell=Vector2(size[0],size[1])
		if native and cell!=Vector2(item.cell[0],item.cell[1]):continue
		if not native and (cell.x<128 or float(cell.y) not in [128.0,256.0]):continue
		if source==null or source.get_size()!=cell*Vector2(layout):continue
		var count=layout.x*layout.y
		var frames=arena.actor_atlas_from_texture(source,layout.x,count,cell)
		if item.kind in ["fx","vfx_mega"]:arena.pixel_atlases[key]=frames
		else:
			arena.pixel_motion[key]=frames
			register_stage4b_scale(key, item, cell.y)
		arena.warm_textures.append(source)
		arena.stage4b_art[item.id]=record
		if str(record.get("landmark_sha256",""))=="" or arena.stage4b_landmarks.get(item.id,[]).size()!=count:
			arena.stage4b_landmarks.erase(item.id)

func load_manifest_atlases() -> void:
	var folder := "res://assets/sprites/enhanced/"
	for profile in arena.playable_profile_ids():
		var manifest = arena.fighter_registry.get_manifest_for_profile(profile)
		var art: Dictionary = manifest.get_art_config(profile)
		var prefix := "E-%s-" % profile
		if not art.get("native_body", false):
			for move in arena.combat_profiles[profile].get("moves", {}).values():
				var suffix := str(move.get("body_pose", ""))
				if not suffix.is_empty():
					load_manifest_atlas(folder, prefix + suffix, profile, 256, true)
					load_manifest_atlas(folder, prefix + suffix + "-body", profile, 256, true)
			continue
		var suffixes := {"idle": true, "run": true, "move-trans": true, "air": true, "hit": true, "guard": true, "win": true, "intro": true}
		var moves: Dictionary = manifest.get_moves_for_form(profile)
		for move in moves.values():
			var body := str(move.get("body_pose", ""))
			if body != "":
				suffixes[body] = true
			load_manifest_atlas(folder, str(move.get("effect_atlas", "")), profile, int(art.get("effect_cell", 256)), false)
		for segment in range(1, manifest.get_normal_chain(profile).size()):
			suffixes["link%d%d" % [segment, segment + 1]] = true
		for suffix in suffixes:
			var id: String = prefix + str(suffix)
			load_manifest_atlas(folder, id, profile, 256, true)
			if not arena.stage5c_loaded.has(id):
				load_manifest_atlas(folder, id + "-body", profile, 256, true)
		load_manifest_atlas(folder, str(art.get("cutin", "")), profile, 512, false)
		for field in ["mugshot", "select", "victory"]:
			var key := str(art.get(field, ""))
			if not key.is_empty():
				arena.cache_pixel(key)
	for id in ["E-vfx-lg2-dragon-pillar", "E-vfx-bnb-ice-coffin"]:
		load_manifest_atlas(folder, id, "", 512, false)

func load_manifest_atlas(folder: String, id: String, profile: String, cell: int, body: bool) -> void:
	if id.is_empty() or arena.stage5c_loaded.has(id):
		return
	var path := folder.path_join(id + ".png")
	if not ResourceLoader.exists(path):
		return
	var texture = load(path)
	if not texture is Texture2D:
		return
	var size: Vector2i = Vector2i(texture.get_size())
	if size.x % cell != 0 or size.y % cell != 0:
		if body:
			push_warning("图集像素单元尺寸无效 " + path)
			return
		cell = size.x
	var cols := maxi(1, size.x / cell)
	var rows := maxi(1, size.y / cell)
	var frame_size := Vector2.ONE * cell if body or size.y % cell == 0 else Vector2(cell, size.y)
	var key := "stage5c/" + id
	var target: Dictionary = arena.pixel_motion if body else arena.pixel_atlases
	target[key] = arena.actor_atlas_from_texture(texture, cols, cols * rows, frame_size)
	arena.warm_textures.append(texture)
	var path_marks := "res://data/landmarks/" + id + ".json"
	var marks: Array = []
	if FileAccess.file_exists(path_marks):
		var record = arena.read_data(path_marks)
		if record is Dictionary and record.get("landmarks", []) is Array:
			marks = record.get("landmarks", [])
			if marks.is_empty() and record.get("measurements", []) is Array:
				for point in record.get("measurements", []):
					var bounds: Array = point.get("bbox", [])
					if bounds.size() != 4:
						break
					marks.append({"foot_anchor": [cell / 2, bounds[3] - 1], "head_top": [cell / 2, bounds[1]]})
	arena.stage5c_loaded[id] = marks if marks.size() == cols * rows else []
	arena.stage5c_atlases[id] = {"profile": profile, "kind": "body" if body else "vfx"}

func authored_move_pose(f, suffix: String) -> Dictionary:
	var id := "E-%s-%s" % [f.profile_id, suffix]
	if arena.pixel_motion.has("stage5c/" + id + "-body"):
		id += "-body"
	var atlas: Array = arena.pixel_motion.get("stage5c/" + id, [])
	if atlas.is_empty():
		return {}
	var duration := maxi(1, int(f.move.get("frames", 1)) - 1)
	if f.action == "招2" and f.uses_river_parry():
		duration = maxi(1, f.river_parry_duration() - 1)
	return stage5c_sample(id, clampi(roundi(float(f.elapsed) * (atlas.size() - 1) / duration), 0, atlas.size() - 1))

func native_manifest_pose(f, victory: bool) -> Dictionary:
	var suffix := str(f.move.get("body_pose", "idle"))
	var prefix := "E-%s-" % f.profile_id
	var own_strike_atlas: bool = (arena.pixel_motion.has("stage5c/" + prefix + suffix) or arena.pixel_motion.has("stage5c/" + prefix + suffix + "-body")) and suffix != "idle" and not f.is_normal_slot(str(f.action))
	if not victory and arena.round_intro_ticks <= 0 and not own_strike_atlas:
		var action_sample := stage5c_pose(f)
		if not action_sample.is_empty():
			return action_sample
		if f.action == "走":
			suffix = "run"
	if victory:
		suffix = "win"
	elif arena.round_intro_ticks > 0:
		suffix = "intro"
	elif str(f.action).begins_with("防御"):
		suffix = "guard"
	var id := prefix + suffix
	if arena.pixel_motion.has("stage5c/" + id + "-body"):
		id += "-body"
	if not arena.pixel_motion.has("stage5c/" + id):
		if not victory and f.action not in ["站立", "走"] and arena.round_intro_ticks <= 0:
			return {}
		id = prefix + "idle"
	var atlas: Array = arena.pixel_motion.get("stage5c/" + id, [])
	if atlas.is_empty():
		return {}
	# Only idle, ground travel and explicitly authored looping skills can wrap.
	var cell := 0
	match suffix:
		"idle":
			cell = int(f.animation_step / 6) % atlas.size()
		"run":
			cell = f.locomotion.run_cell(f, atlas.size(), f.get_walk_distance())
		"guard":
			if f.action == "防御恢复":
				cell = clampi(f.guard_release_cell - int(f.animation_step / 3), 0, mini(3, atlas.size() - 1))
			elif f.action == "防御":
				cell = mini(int(f.animation_step / 4), mini(3, atlas.size() - 1))
			else:
				cell = mini(int(f.animation_step / 4), atlas.size() - 1)
		"intro":
			cell = clampi(int((75 - arena.round_intro_ticks) * atlas.size() / 75.0), 0, atlas.size() - 1)
		"win":
			var age: int = 19 - arena.round_over_ticks if arena.round_over_ticks > 0 else 19
			cell = clampi(floori(float(age) * (atlas.size() - 1) / 18.0), 0, atlas.size() - 1)
		_:
			var last := atlas.size() - 1
			var hits: Array = f.move.get("hit_frames", [])
			var peak := int(f.move.get("contact_cell", -1))
			if f.move.get("body_loop", false):
				cell = posmod(int(f.animation_step / 6), atlas.size())
			elif peak >= 0 and not hits.is_empty():
				peak = mini(last, peak)
				var contact := int(hits[0])
				var duration := int(f.move.frames)
				if arena.freeze_ticks > 0 and f.elapsed == f.normal_contact_age:
					cell = peak
				elif f.elapsed <= contact:
					cell = clampi(floori(float(f.elapsed) * peak / maxi(1, contact)), 0, peak)
				else:
					cell = clampi(peak + ceili(float(f.elapsed - contact) * (last - peak) / maxi(1, duration - 1 - contact)), peak, last)
			else:
				var duration := maxi(1, int(f.move.get("frames", 1)) - 1)
				cell = clampi(floori(float(f.elapsed) * last / duration), 0, last)
	return stage5c_sample(id, cell)

func load_enhanced_atlases(enable_stage5c: bool, enable_stage5b: bool):
	var manifest=arena.read_data("res://data/config/stage5c-atlases.json")
	for item in manifest.sheets:arena.stage5c_atlases[item.id]=item
	if not enable_stage5b:return
	for item in arena.stage4b_assets:
		if item.kind not in ["body_16","vfx_mega"]:continue
		var key="stage4b/"+item.id
		var atlases=arena.pixel_motion if item.kind=="body_16" else arena.pixel_atlases
		if atlases.has(key):continue
		var folder="stage5b" if item.id.ends_with("-run") or item.id.ends_with("-move-trans") else "enhanced"
		var path="res://assets/sprites/"+folder+"/"+item.file
		var cell=Vector2(item.cell[0],item.cell[1])
		var frames=enhanced_frames(path,int(item.columns),int(item.rows),cell)
		if not frames.is_empty():
			atlases[key]=frames
			if item.kind == "body_16":
				arena.stage5b_raw_atlases[item.id] = raw_body_scale(item.profile, cell.y)
	if not enable_stage5c:return
	for item in manifest.sheets:
		var path="res://assets/sprites/enhanced/"+item.file
		var frames=enhanced_frames(path,int(item.columns),int(item.rows),Vector2.ONE*float(item.cell))
		if frames.is_empty():continue
		var key="stage5c/"+item.id
		var atlases=arena.pixel_motion if item.kind=="body" else arena.pixel_atlases
		atlases[key]=frames
		var landmark_path="res://"+item.landmarks
		var landmarks=[]
		if FileAccess.file_exists(landmark_path):
			var record=arena.read_data(landmark_path)
			var candidate=record.get("landmarks",[])
			if candidate is Array and candidate.size()==frames.size():landmarks=candidate
		arena.stage5c_loaded[item.id]=landmarks
		var older_key: String = "stage4b/" + item.id
		if item.kind == "body" and arena.stage4b_art.has(item.id) and arena.pixel_motion.has(older_key):
			var older_frames: Array = arena.pixel_motion[older_key]
			var older_texture: Texture2D = older_frames[0]
			atlas_scales[item.profile][older_key] = raw_body_scale(item.profile, older_texture.get_height())

func raw_body_scale(profile_id: String, cell_height: float) -> float:
	var px_to_world: float = float(arena.fighter_scales[profile_id].px_to_world)
	return px_to_world * 256.0 / cell_height

func enhanced_frames(path: String, columns: int, rows: int, cell: Vector2) -> Array:
	if not ResourceLoader.exists(path):return []
	var texture=load(path)
	if not texture is Texture2D or texture.get_size()!=cell*Vector2(columns,rows):
		push_warning("图集尺寸无效 "+path)
		return []
	arena.warm_textures.append(texture)
	return arena.actor_atlas_from_texture(texture,columns,columns*rows,cell)

func stage5c_sample(id:String,cell:int) -> Dictionary:
	var key="stage5c/"+id
	if not arena.pixel_motion.has(key):return {}
	var frames: Array=arena.pixel_motion[key]
	cell=clampi(cell,0,frames.size()-1)
	var profile_id: String = arena.stage5c_atlases[id].profile
	var sample={"key":key,"cell":cell,"texture":frames[cell],
		"atlas_scale":float(arena.fighter_scales.get(profile_id, DEFAULT_SCALE_PROFILE).px_to_world)}
	var marks: Array=arena.stage5c_loaded.get(id,[])
	if not marks.is_empty() and marks[cell] is Dictionary:
		var points: Dictionary=marks[cell]
		for pair in [["foot_anchor", "foot_anchor"], ["head", "head_top"], ["anatomical_head", "head"], ["root", "root"], ["palm", "palm"], ["weapon", "weapon_tip"]]:
			var xy=points.get(pair[1],[])
			if xy is Array and xy.size()==2:sample[pair[0]]=Vector2(xy[0],xy[1])
	var root: Vector2 = sample.get("root", Vector2(128, 240))
	var reference: Dictionary = marks[0] if not marks.is_empty() and marks[0] is Dictionary else {}
	var foot: Array = reference.get("foot_anchor", [])
	var ground_y := float(foot[1]) if foot.size() == 2 else 240.0
	sample["foot"] = Vector2(root.x, ground_y)
	return sample

func stage5c_pose(f) -> Dictionary:
	var hit_id: String = "E-%s-hit" % f.profile_id
	if arena.stage5c_loaded.has(hit_id):
		match f.action:
			"被打":
				return stage5c_sample(hit_id, clampi(f.hurt_elapsed / 2, 0, 5))
			"击飞_倒", "倒地":
				return stage5c_sample(hit_id, 13 + int(f.animation_step >= 3))
			"击飞_起", "起身":
				return stage5c_sample(hit_id, 15)
			"击飞", "击飞_落", "击飞_弹":
				var cell := 6 + mini(6, floori(float(f.hurt_elapsed) * 0.65))
				if f.action == "击飞_落": cell = maxi(9, cell)
				if f.action == "击飞_弹": cell = 12
				return stage5c_sample(hit_id, cell)
	var air_id: String = "E-%s-air" % f.profile_id
	if arena.stage5c_loaded.has(air_id) and f.stun == 0:
		match f.action:
			"起跳", "跳", "跳中", "落":
				var cell: int
				if f.jump_windup > 0 or f.action == "起跳":
					cell = int(f.animation_step > 1)
				elif f.vy < -8.0:
					cell = 2 + mini(2, f.jump_age / 3)
				elif f.vy <= 8.0:
					cell = 5 + int(f.vy >= 0.0)
				else:
					cell = 7 + mini(2, floori((f.vy - 8.0) / 5.0))
				return stage5c_sample(air_id, cell)
			"落地":
				return stage5c_sample(air_id, 10 + int(f.animation_step > 2))
			"瞬步":
				return stage5c_sample(air_id, 12 + int(f.dash_remaining <= 1))
			"跳砍":
				var hits: Array = f.move.get("hit_frames", [])
				var striking: bool = f.elapsed >= int(hits[0]) if not hits.is_empty() else f.animation_step >= 6
				return stage5c_sample(air_id, 14 + int(striking))
	if f.stun>0:return {}
	if f.action=="走" and not f.sprint_pose.is_empty():
		var id: String = f.sprint_pose.atlas_id
		var frames: Array = arena.pixel_motion.get("stage5c/" + id, [])
		if not frames.is_empty():
			var cell: int = int(f.sprint_pose.cell)
			if f.sprint_pose.atlas_kind == "run":
				cell = f.locomotion.run_cell(f, frames.size(), f.get_walk_distance())
			return stage5c_sample(id, cell)
	var normal_slots := _fighter_normal_slots(f)
	if f.action not in normal_slots or f.move.get("hit_frames",[]).is_empty():return {}
	var seg_idx: int = normal_slots.find(f.action)
	var segment: int = seg_idx + 1
	var first=int(f.move.hit_frames[0])
	var id: String = "E-%s-j%d" % [f.profile_id, segment]
	var pose_end: int = maxi(1, int(f.move.get("frames", 1)))
	var prev_slot: String = str(normal_slots[seg_idx - 1]) if seg_idx > 0 else ""
	var chained: bool = seg_idx > 0 and f.normal_previous == prev_slot
	var atlas: Dictionary = arena.stage5c_atlases.get(id, {})
	var bridge_ticks := 0
	var prefer_strike := bool(atlas.get("prefer_strike", _fighter_art_cfg(f).get("prefer_strike", false)))
	if not prefer_strike and chained:
		var link="E-%s-link%d%d"%[f.profile_id,segment-1,segment]
		if arena.pixel_motion.has("stage5c/"+link):
			bridge_ticks=mini(LINK_BRIDGE_TICKS,first-1)
			if f.elapsed<bridge_ticks:return stage5c_sample(link, 2 + f.elapsed)
	var peak_cell: int = int(f.move.get("contact_cell", f.get_peak_cell(segment)))
	if f.profile_id == "bnb2":
		return white_form_sword_sample(f, id, seg_idx, normal_slots.size(), first, peak_cell, bridge_ticks)
	if f.profile_id == "bnb" and arena.is_ranged_normal(f.move):
		return ranged_normal_sample(f, id, first, peak_cell, chained)
	if arena.freeze_ticks > 0 and f.normal_contact_age >= 0 and f.elapsed == f.normal_contact_age:
		return stage5c_sample(id, peak_cell)
	var active_end: int = first+arena.normal_active_length(f)-2
	var follow_cell: int = mini(12, peak_cell + 2)
	var cell := peak_cell
	if f.elapsed<first-1:
		var start_cell := 2 if chained else 0
		var progress: float = float(f.elapsed-bridge_ticks)/maxi(1,first-2-bridge_ticks)
		cell=roundi(lerpf(start_cell,peak_cell-1,clampf(progress, 0.0, 1.0)))
	elif f.elapsed == first - 1 and f.elapsed != f.normal_contact_age:
		cell = maxi(2 if chained else 0, peak_cell - 1)
	elif f.elapsed > first and f.elapsed <= active_end and f.elapsed != f.normal_contact_age:
		var active_u := clampf(float(f.elapsed - first) / float(maxi(1, active_end - first)), 0.0, 1.0)
		cell = roundi(lerpf(float(peak_cell), float(follow_cell), active_u))
	elif f.elapsed>active_end and f.elapsed!=f.normal_contact_age:
		var rec_start := follow_cell if active_end > first else peak_cell
		cell=rec_start+ceili(float(f.elapsed-active_end)*(15-rec_start)/maxi(1,pose_end-1-active_end))
		if f.uses_rhythm() and f.rhythm.has_queued(f.rhythm_id):
			cell = mini(cell, 12)
	return stage5c_sample(id,cell)

func ranged_normal_sample(f, id: String, first: int, peak: int, chained: bool) -> Dictionary:
	var age: int = f.elapsed
	if age == f.normal_contact_age and arena.freeze_ticks > 0:
		return stage5c_sample(id, peak)
	if age < first:
		var start := 2 if chained else 0
		var windup := float(age) / maxi(1, first - 1)
		return stage5c_sample(id, roundi(lerpf(float(start), float(peak - 1), windup)))
	var last: int = int(f.move.hit_frames.back())
	if age <= last:
		var release := float(age - first) / maxi(1, last - first)
		return stage5c_sample(id, roundi(lerpf(float(peak), 10.0, release)))
	var end: int = int(f.move.frames) - 1
	if f.uses_rhythm() and f.rhythm.has_queued(f.rhythm_id):
		end = mini(end, int(f.move.get("min_chain_commit_tick", end)))
	var follow := clampf(float(age - last) / maxi(1, end - last), 0.0, 1.0)
	var recovery_start := 10.0 if last > first else float(peak)
	return stage5c_sample(id, roundi(lerpf(recovery_start, 15.0, follow)))

func white_form_sword_sample(f, id: String, index: int, count: int, contact: int, peak: int, bridge_ticks: int) -> Dictionary:
	# Animate through the authored beat even when a continuation is queued.
	# The simulation owns contact and cancel timing.
	var age: int = f.elapsed
	if age == f.normal_contact_age:
		return stage5c_sample(id, peak)
	if age < contact:
		var windup_tick := maxi(0, age - bridge_ticks)
		var windup_cells: Array = f.move.get("chained_windup_cells", [])
		if bridge_ticks > 0 and windup_cells.size() == contact - bridge_ticks:
			# Keep the rising inbetween that uniform sampling skips.
			return stage5c_sample(id, int(windup_cells[windup_tick]))
		var windup := float(windup_tick) / maxi(1, contact - bridge_ticks)
		return stage5c_sample(id, mini(peak - 1, roundi(lerpf(0, peak, windup))))
	var end := int(f.move.frames) - 1
	if index + 1 < count:
		end = mini(end, int(f.move.get("min_chain_commit_tick", end)) - 1)
	var release := clampf(float(age - contact) / maxi(1, end - contact), 0.0, 1.0)
	return stage5c_sample(id, roundi(lerpf(peak, 15, release)))

func register_stage4b_scale(key: String, item: Dictionary, cell_height: float) -> void:
	var profile_id: String = item.profile
	var scales: Dictionary = atlas_scales[profile_id]
	if cell_height == 256.0 or not scales.has(key):
		scales[key] = raw_body_scale(profile_id, cell_height)
		return
	var calibration_cell_height: float = float(arena.stage4b.runtime_cell[1])
	scales[key] = float(scales[key]) * calibration_cell_height / cell_height

func stage4b_move_name(f,slot):
	var move=f.moves.get(slot,{})
	if move.get("choreography_name",false):return move.name
	var entry=arena.stage4b.profiles.get(f.profile_id,{}).get("strikes",{}).get(slot,{})
	return entry.get("name",move.get("name",slot))

func stage4b_sample(definition,cell):
	var key="stage4b/"+definition.id
	var root=definition.source_root
	var record=arena.stage4b_art.get(definition.id,{})
	var root_x=float(root[0])+float(record.get("root_x_offset",0))
	var source_height=256.0
	var default_size=[256,256] if arena.stage5b_raw_atlases.has(definition.id) else arena.stage4b.runtime_cell
	var runtime=record.get("runtime_cell",default_size)
	var units=float(runtime[1])/source_height
	var result={"key":key,"cell":cell,"texture":arena.pixel_motion[key][cell],"foot":Vector2(root_x,root[1])*units}
	if arena.stage5b_raw_atlases.has(definition.id):result["atlas_scale"]=arena.stage5b_raw_atlases[definition.id]
	var frames=arena.stage4b_landmarks.get(definition.id,[])
	if not frames.is_empty():
		for landmark in frames[cell]:
			var point=frames[cell][landmark]
			result[landmark]=Vector2(point[0],point[1])*units
	if result.has("crown") and not result.has("head"):result["head"]=result["crown"]
	return result

func stage4b_link_cell(definition,index):
	var atlas=arena.pixel_motion["stage4b/"+definition.id]
	return roundi(float(definition.cells[index])*(atlas.size()-1)/7.0)

func stage4b_strike_cell(age,first_contact,duration,contact_cell,actual_contact=-1,count=10):
	contact_cell=roundi(float(contact_cell)*(count-1)/9.0)
	if actual_contact==age:return contact_cell
	if age<=first_contact:
		return clampi(floori(float(age-1)*contact_cell/maxi(1,first_contact-1)),0,contact_cell)
	var recovery=maxi(first_contact,actual_contact)
	var recovery_cells=3 if count==10 else count-1-contact_cell
	return clampi(contact_cell+ceili(float(age-recovery)*recovery_cells/maxi(1,duration-1-recovery)),contact_cell+1,count-1)

func stage4d_pose(f):
	var suffix=""
	if f.action=="击飞_倒" or f.action=="起身" or f.action=="被打" or f.action.begins_with("击飞"):
		suffix="hit"
	elif f.action in ["起跳","跳","跳中","落","落地"]:
		suffix="air"
	elif f.action in ["招1","必杀"]:
		suffix="u" if f.action=="招1" else "i"
	var id="E-%s-%s"%[f.profile_id,suffix]
	var key="stage4b/"+id
	if suffix=="" or not arena.pixel_motion.has(key):return {}
	var count=arena.pixel_motion[key].size()
	var cell=0
	if suffix=="hit":
		var ground_end=roundi(2.0*(count-1)/7.0)
		var fall_end=count-3
		if f.action=="击飞_倒":cell=count-2
		elif f.action=="起身":cell=count-1
		elif f.y<0:cell=mini(fall_end,ground_end+1+f.hurt_elapsed/(5 if count==8 else 2))
		elif f.action=="被打" and f.movement.get("stage5c",false):cell=clampi(f.hurt_alternator, 0, mini(ground_end, 1))
		else:cell=mini(ground_end,f.hurt_elapsed/(4 if count==8 else 2))
	elif suffix=="air":
		if f.y>=0:cell=0 if f.jump_windup>0 else count-2+int(f.animation_step>1)
		elif count==8:
			if f.vy< -4.0:cell=1+mini(2,f.jump_age/4)
			else:cell=4 if f.vy<4.0 else 5
		else:
			var apex=count/2
			if f.vy< -4.0:
				var launch=absf(float(f.movement.get("jump_velocity_world",-25.5)))
				cell=clampi(1+floori((launch+f.vy)/maxf(1.0,launch-4.0)*(apex-1)),1,apex-1)
			elif f.vy<4.0:cell=apex
			else:cell=clampi(apex+1+floori((f.vy-4.0)/18.0*(count-3-apex)),apex+1,count-3)
	else:
		var duration=maxi(1,int(f.move.get("frames",1)))
		var hits=f.move.get("hit_frames",[])
		var contact=clampi(int(hits[0]) if not hits.is_empty() else duration/2,1,duration)
		var age=f.elapsed+1
		var contact_cell=roundi(4.0*(count-1)/7.0)
		cell=clampi(floori(float(age-1)*contact_cell/maxi(1,contact-1)),0,contact_cell) if age<=contact else mini(count-1,contact_cell+ceili(float(count-1-contact_cell)*(age-contact)/maxi(1,duration-contact)))
	return stage4b_sample({"id":id,"source_root":[128,216]},cell)

func stage5b_body_pose(f):
	if f.stun>0:return {}
	var suffix=""
	var cell=0
	if f.action=="走":
		var frame=[f.sprint_pose.atlas_kind,f.sprint_pose.cell] if not f.sprint_pose.is_empty() else f.locomotion.atlas_frame_legacy(f.face)
		suffix=frame[0]
		cell=frame[1]
		if suffix=="move-trans" and cell<4 and not arena.pixel_motion.has("stage4b/E-%s-move-trans"%f.profile_id):
			suffix="run"
	else:
		match f.action:
			"超必杀":suffix="si-body"
			"上必杀":suffix="wi-body"
			"必杀":suffix="i-body"
			"防御","防御恢复","招2":suffix="guard-body"
		if suffix=="guard-body":
			if f.action=="防御":
				# Guard body cells above three belong to the parry cast.
				cell=clampi(f.animation_step / 4, 0, 3)
			elif f.action=="防御恢复":
				cell=clampi(f.guard_release_cell - int(f.animation_step / 3), 0, 3)
			else:
				var duration := maxi(1, int(f.river_parry_duration()) if f.uses_river_parry() else int(f.move.get("frames",16)))
				cell=mini(15,4+floori(12.0*float(f.elapsed)/duration))
				var spent: bool = f.is_parry_spent() if f.has_method("is_parry_spent") else false
				if spent:cell=maxi(cell,12)
		elif suffix!="":
			var duration=maxi(2,int(f.move.get("frames",16)))
			var art_cfg := _fighter_art_cfg(f)
			var contact_cells: Dictionary = art_cfg.get("stage5b_contact_cells", {})
			var hits=f.move.get("hit_frames",[])
			var contact=clampi(int(hits[0]) if not hits.is_empty() else duration/2,1,duration-1)
			var contact_cell=int(f.move.get("contact_cell", contact_cells.get(f.move.get("move_id",""),7)))
			var age=clampi(f.elapsed,0,duration-1)
			if age<=contact:
				var u_in := clampf(float(age) / float(maxi(1, contact)), 0.0, 1.0)
				cell = roundi(lerpf(0.0, float(contact_cell), pow(u_in, 0.85)))
			else:
				var u_out := clampf(float(age - contact) / float(maxi(1, duration - 1 - contact)), 0.0, 1.0)
				cell = mini(15, roundi(lerpf(float(contact_cell), 15.0, pow(u_out, 0.92))))
	if suffix=="":return {}
	var id="E-%s-%s"%[f.profile_id,suffix]
	if not arena.pixel_motion.has("stage4b/"+id):return {}
	if suffix == "run":
		cell = f.locomotion.run_cell(f, arena.pixel_motion["stage4b/" + id].size(), f.get_walk_distance())
	return stage4b_sample({"id":id,"source_root":[128,216]},cell)

func stage4b_pose(f,include_stage5b=true):
	if f.movement.get("stage5c",false):
		var stage5c_sample=stage5c_pose(f)
		if not stage5c_sample.is_empty():return stage5c_sample
	if include_stage5b and f.movement.get("stage5b",false):
		var stage5b_pose=stage5b_body_pose(f)
		if not stage5b_pose.is_empty():return stage5b_pose
	var new_art: Dictionary = stage4d_pose(f)
	if not new_art.is_empty():return new_art
	if f.stun>0 or f.y<0:return {}
	var profile=arena.stage4b.profiles.get(f.profile_id,{})
	if profile.is_empty():
		return native_manifest_pose(f, false) if _fighter_art_cfg(f).get("native_body", false) else {}
	if f.action=="站立":
		var idle=profile.idle
		if arena.pixel_motion.has("stage4b/"+idle.id):
			return stage4b_sample(idle,int(f.animation_step/6)%arena.pixel_motion["stage4b/"+idle.id].size())
		var fallback=idle.fallback
		var fallback_key=str(fallback[0])
		if not arena.pixel_motion.has(fallback_key):return {}
		var c_art=fallback_key.begins_with("stage3c/")
		var count=1 if c_art else (2 if fallback_key=="stage2-fy-phase2" else 4)
		var frame=int(fallback[1])+f.animation_step/6%count
		var root=arena.stage3c.actor_foot_runtime if c_art else arena.fighter_scales[f.profile_id].legacy_root
		return {"key":fallback_key,"cell":frame,"texture":arena.pixel_motion[fallback_key][frame],
			"foot":Vector2(root[0],root[1])}
	var normal_slots := _fighter_normal_slots(f)
	var strike=profile.strikes.get(f.action, profile.strikes.get("砍5", {}) if f.action in normal_slots else {})
	if strike.is_empty() or f.move.get("hit_frames",[]).is_empty():return {}
	var first=int(f.move.hit_frames[0])
	var age=int(f.elapsed)
	var segment=normal_slots.find(f.action)
	var shared=f.normal_follow_preview_count()
	if arena.round_over_ticks==0 and shared>0 and segment>=0 and segment<normal_slots.size()-1:
		var next_slot := str(normal_slots[segment+1])
		var outgoing=profile.links.get(next_slot, {})
		if not outgoing.is_empty() and arena.pixel_motion.has("stage4b/"+outgoing.id):
			# The first two connection poses only recover the outgoing limb. The next cast is still pending.
			return stage4b_sample(outgoing,stage4b_link_cell(outgoing,shared-1))
	var link=profile.links.get(f.action,{})
	if arena.round_over_ticks==0 and age<first and not link.is_empty() and f.normal_previous==link.previous and arena.pixel_motion.has("stage4b/"+link.id):
		var last_age=first-1
		var start=f.normal_previous_shared
		var first_cell=stage4b_link_cell(link,start)
		var last_cell=stage4b_link_cell(link,link.cells.size()-1)
		var progress=clampf(float(age-1)/maxi(1,last_age-1),0.0,1.0)
		var cell=roundi(lerpf(first_cell,last_cell,progress))
		if arena.pixel_motion["stage4b/"+link.id].size()==8:
			var index=roundi(lerpf(start,link.cells.size()-1,progress))
			cell=int(link.cells[index])
		return stage4b_sample(link,cell)
	if arena.pixel_motion.has("stage4b/"+strike.id):
		var count=arena.pixel_motion["stage4b/"+strike.id].size()
		var cell=stage4b_strike_cell(age,first,int(f.move.frames),int(strike.contact_cell),f.normal_contact_age,count)
		return stage4b_sample(strike,cell)
	var fallback_key=str(strike.fallback)
	if not arena.pixel_motion.has(fallback_key):return {}
	var contact=maxi(first,f.normal_contact_age)
	var source_frame=clampi(floori(float(age-1)*4/maxi(1,first-1)),0,4)
	if age>first and age!=f.normal_contact_age:
		source_frame=5+int(age>=contact+3)+int(age>=contact+7)
	return {"key":fallback_key,"cell":source_frame,"texture":arena.pixel_motion[fallback_key][source_frame],
		"foot":Vector2(arena.stage3c.actor_foot_runtime[0],arena.stage3c.actor_foot_runtime[1])}

func stage3c_pose(f,victory=false,profile=""):
	var state=f.action
	var tick=f.elapsed+1
	var code=arena.STAGE3C_COMMANDS.get(state,state)
	var desired=-1
	if victory:
		code="胜利"
		desired=7
	elif state=="击飞_倒":
		code="倒地"
		desired=4
	elif state=="起身":
		code="起身"
		desired=5 if f.animation_step<9 else 6
	elif f.stun>0 or state.begins_with("击飞"):
		code="受击"
		desired=3 if state.begins_with("击飞") else (2 if f.impact_type>=2 else 1)
		if state=="被打" and f.y>=0 and f.movement.get("stage5c",false):desired=1+clampi(f.hurt_alternator, 0, 1)
	elif state.begins_with("防御"):
		code="防守"
		desired=0
	elif state=="走":
		code="走"
		desired=f.locomotion.run_cell(f, 8, f.get_walk_distance())
	elif state=="瞬步":
		code="L"
		desired=8+mini(3,f.animation_step/3)
	elif state in ["起跳","跳","跳中","落","落地"]:
		code="K"
		desired=6+int(f.animation_step>=3) if state=="落地" else (0 if f.jump_windup>0 else (mini(3,1+f.jump_age/3) if f.vy<-4 else (4 if f.vy<4 else 5)))
	var art_cfg := _fighter_art_cfg(f)
	var override_move := str(art_cfg.get("stage3b_super_override_move", ""))
	var override_atlas := str(art_cfg.get("stage3b_super_override_atlas", ""))
	if not victory and state=="超必杀" and override_move!="" and f.move.get("move_id")==override_move and arena.pixel_motion.has(override_atlas):
		return {}
	var spec=arena.stage3c_body.get([f.profile_id if profile=="" else profile,code],[])
	if spec.is_empty():return {}
	var key="stage3c/"+spec[0]
	if not arena.pixel_motion.has(key):return {}
	var cell=desired
	if cell<0:
		var hits=f.move.get("hit_frames",[])
		var contact=int(hits[0]) if not hits.is_empty() else maxi(4,int(f.move.get("frames",16))/2)
		var duration=maxi(contact+4,int(f.move.get("frames",16)))
		var times=[1,maxi(2,contact/3),maxi(3,contact/2),maxi(4,contact-2),contact,contact+2,
			maxi(contact+3,roundi(lerpf(contact,duration,0.55))),maxi(contact+4,duration-3)]
		cell=0
		for i in times.size():
			if tick>=times[i]:cell=i
		if spec[2]==2:cell=int(spec[1])*4+cell/2
		elif str(spec[0]).ends_with("-s8"):cell=[0,4,1,5,2,6,3,7][cell]
	var sample={"key":key,"cell":cell,"texture":arena.pixel_motion[key][cell],"foot":Vector2(arena.stage3c.actor_foot_runtime[0],arena.stage3c.actor_foot_runtime[1])}
	var anchors=arena.stage3c_installed.get(spec[0],{}).get("anchors",{})
	var point=anchors.get(str(cell),[])
	if point.size()==2:sample["palm"]=Vector2(point[0],point[1])
	return sample
