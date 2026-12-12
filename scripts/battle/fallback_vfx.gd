extends RefCounted

var arena

func _init(owner):
	arena=owner

func draw_battle_effects(behind):
	if arena.suppress_vfx:return
	if behind:
		if not arena.stage4_mask:draw_field_mist()
		draw_ground_effects()
	else:
		draw_projectiles()
		draw_front_effects()
	draw_stage5c_effects(behind)
	if arena.plugins.vfx==null:return
	var helpers={"scr":arena.scr,"project":arena.scr,"projection_scale":arena.projection_scale(),
		"zoom_factor":arena.zoom_factor,"pixel_atlases":arena.pixel_atlases,"tick":arena.tick,
		"render_interp_alpha":arena.render_interp_alpha,
		"suppress_dimming":arena.suppress_dimming,
		"suppress_banner":arena.suppress_banner,
		"theater_freeze_active":int(arena.theater_state.get("tier",0))>0,
		"scale":arena.projection_scale(),"ground":arena.stage_data.ground,"viewport":Rect2(0,0,800,600),
		"stage_bounds":Vector2(arena.stage_data.left,arena.stage_data.right),"draw_pixel_frame":draw_pixel_frame,
		"effect_ready":stage4b_effect_ready,"draw_atlas_effect":draw_stage4b_effect,"mask":arena.stage4_mask,
		"draw_glow":arena.battle_shaders.glow,"fighters":arena.fighters,"actor_pose":arena.actor_pose,
		"pose_world_anchor":arena.pose_world_anchor,"pixel_motion":arena.pixel_motion}
	if behind:arena.plugins.vfx.draw_back(arena,helpers)
	else:arena.plugins.vfx.draw_front(arena,helpers)
	arena.draw_set_transform(Vector2.ZERO)

func draw_pixel_frame(atlas,frame,pos,size,face=1,angle=0.0,tint=Color.WHITE):
	var frames=arena.pixel_atlases.get(atlas,[])
	if frames.is_empty():return
	arena.draw_set_transform(pos.round(),angle,Vector2(face,1))
	arena.draw_texture_rect(frames[clampi(int(frame),0,frames.size()-1)],Rect2(-size*0.5,size),false,tint)
	arena.draw_set_transform(Vector2.ZERO)

func draw_field_mist():
	for f in arena.fighters:
		if not f.profile.vfx_palette.get("field_mist", false) or (f.lg_berserk<=0 and f.move.get("style")!="pillar"):continue
		for i in 7:
			var px=fposmod(i*157.0+arena.tick*0.8,1040.0)-120.0
			draw_pixel_frame("vfx_fy_ult",3,Vector2(px,arena.stage_data.ground-26-9*(i%3)),Vector2(257,97),1,0,Color(1,1,1,0.20))
		break

func draw_ground_effects():
	for f in arena.fighters:
		var foot=arena.scr(f.x,f.y+22)
		arena.draw_set_transform(Vector2(foot.x,arena.stage_data.ground).round(),0,Vector2(1,0.19))
		arena.draw_circle(Vector2.ZERO,24*arena.zoom_factor,Color(0,0,0,0.38))
		arena.draw_set_transform(Vector2.ZERO)
	for effect in arena.specials:
		if effect.age>=effect.life:continue
		var base=arena.scr(effect.x,effect.y+22)
		match effect.style:
			"warn":
				if arena.stage4_mask:continue
				if effect.get("fx","")=="pillar" and stage4b_effect_ready("pillar"):
					draw_stage4b_effect("pillar",0,base,Vector2(151,88)*arena.projection_scale(),1,0,0.83,"ground")
				else:
					draw_pixel_frame("vfx_lg",10,base-Vector2(0,14),Vector2(151,42)*arena.zoom_factor,1,0,Color(1,1,1,0.65+0.25*sin(arena.tick*0.57)))
			"wanjiao_warn":
				draw_pixel_frame("vfx_fy_ult",0,base-Vector2(0,15),Vector2(226,58)*arena.zoom_factor)
			"dragon_gate":
				draw_pixel_frame("vfx_lg",8,base-Vector2(0,72)*arena.zoom_factor,Vector2(115,158)*arena.zoom_factor)
			"afterimage":
				draw_afterimage(effect,base)
			"air_step":
				draw_pixel_frame("vfx_common",4,base,Vector2(86,37)*arena.zoom_factor,effect.face)
			"clone":
				arena.contain("stand_fy",base,141,effect.face,Color(0.67,0.50,0.72,0.62))
	draw_world_casts(true)

func draw_afterimage(effect,position):
	var sample=effect.pose
	if sample.is_empty() or effect.age>=effect.life:return
	var opacity=0.60*(1.0-float(effect.age)/effect.life)
	arena.draw_sample(sample,position,effect.face,sample.render_scale,Color(0.6,0.73,0.82,opacity))

func draw_projectiles():
	var plugin=arena.plugins.vfx
	if plugin!=null and plugin.has_method("draw_custom_shot"):
		var helpers={
			"scr":arena.scr, "projection_scale":arena.projection_scale,
			"zoom_factor":arena.zoom_factor, "pixel_atlases":arena.pixel_atlases,
			"draw_pixel_frame":draw_pixel_frame, "tick":arena.tick,
			"stage_bounds":Vector2(arena.stage_data.left,arena.stage_data.right),
			"draw_glow":arena.battle_shaders.glow,
			"stage5b":arena.fighters[0].movement.get("stage5b",false),
			"render_interp_alpha":arena.render_interp_alpha
		}
		for shot in arena.shots:
			if not plugin.draw_custom_shot(arena,shot,helpers):
				draw_stage5c_trail(shot)
				draw_shot(shot)
			arena.draw_set_transform(Vector2.ZERO)
	else:
		for shot in arena.shots:
			draw_stage5c_trail(shot)
			draw_shot(shot)

func draw_shot(shot):
	var rp: Vector2 = arena.get_shot_render_pos(shot)
	var pos=arena.scr(rp.x,rp.y+22)
	var owner=arena.fighters[shot.side]
	var direction=-1 if shot.v<0 else 1
	var age=int(shot.get("age",0))
	var kind=shot.get("paint_kind",shot.get("kind",""))
	if kind == "ice_shard":
		var atlas := "stage5c/E-vfx-bnb-ranged-j12-shards"
		var effect := str(shot.get("effect_kind", ""))
		var cell := posmod(age, 6) + (6 if effect == "bnb_ranged_j2" else 0)
		var diameter := 136.0
		if effect == "bnb_ranged_j4":
			atlas = "stage5c/E-vfx-bnb-ranged-j4-ice-wheel"
			cell = posmod(age, 12)
			diameter = 172.0
		if arena.pixel_atlases.has(atlas):
			draw_pixel_frame(atlas, cell, pos, Vector2.ONE * diameter * arena.projection_scale(), direction)
			return
	var ranged_atlas=shot.get("u_atlas","")
	if arena.pixel_atlases.has(ranged_atlas):
		var extent=shot.get("extent",Vector2(64,64))
		var size=Vector2(maxf(120,extent.x*2),maxf(94,extent.y*1.6))*arena.projection_scale()
		var angle=Vector2(shot.v,shot.vy).angle() if direction>0 else Vector2(-shot.v,-shot.vy).angle()
		draw_pixel_frame(ranged_atlas,(age/3)%arena.pixel_atlases[ranged_atlas].size(),pos,size,direction,angle)
		return
	if shot.get("assist", false) and shot.get("move_id", "") == "qin.assist" and arena.pixel_atlases.has("assist/qin-flight"):
		var tangent := Vector2(absf(shot.v), float(shot.vy) * direction)
		var scale: float = arena.projection_scale()
		var span := Vector2(146, 91) if shot.get("track", false) else Vector2(122, 86)
		draw_pixel_frame("assist/qin-flight", 0, pos, span * scale, direction, tangent.angle())
		return
	var art_id=stage4b_shot_art(shot)
	if kind!="palm_press" and art_id!="" and stage4b_effect_ready(art_id):
		draw_stage4b_projectile(shot,art_id,pos,direction)
		return
	var atlas=""
	var frame=0
	var angle=0.0
	var size=Vector2(106,58)
	var variant=shot.get("effect_id","")
	if kind=="palm_press":
		draw_palm_press(shot,pos,direction,age)
		return
	if arena.pixel_atlases.has("stage3c/"+variant) and not shot.has("sword_index"):
		var tangent=Vector2(shot.v,shot.vy)
		var span=Vector2(154,110) if kind=="profile_bolt" else (Vector2(430,189) if kind=="dragon_roar" else Vector2(250,164))
		if kind=="dragon_roar":
			draw_pixel_frame("stage3c/"+variant,3,pos-Vector2(direction*139,0)*arena.projection_scale(),
				Vector2(305,177)*arena.projection_scale(),direction,0,Color(1,1,1,0.48))
		draw_pixel_frame("stage3c/"+variant,arena.pose_index([2,3,4,5,6],clampf(age/25.0,0,1)),pos,span*arena.projection_scale(),direction,tangent.angle() if direction>0 else (-tangent).angle())
		return
	match kind:
		"profile_bolt":
			atlas=str(owner.profile.vfx_palette.atlas)
			frame=1
			size=shot.get("extent",Vector2(58,50))*1.46
			draw_shot_trail(shot,Color(0.83,0.92,1.0),Vector2(direction,0))
		"anqisha":
			atlas="vfx_fy"
			frame=1
		"palm":
			if shot.has("sword_index") and arena.pixel_atlases.has("stage3a/five-swords-fx"):
				var previous=shot.get("previous",Vector2(shot.x,shot.y))
				var tangent=Vector2(shot.x,shot.y)-previous
				if tangent.length_squared()<0.01:tangent=Vector2(shot.v,shot.vy)
				var unit=tangent.normalized()
				var last_sword=shot.sword_index==4
				var body=Vector2(285,144) if last_sword else Vector2(119,76)
				draw_shot_trail(shot,Color(0.83,1,0.95),unit)
				if last_sword:
					draw_pixel_frame("stage3a/five-swords-fx",4,pos-unit*102*arena.zoom_factor,Vector2(343,136)*arena.projection_scale(),1,tangent.angle(),Color(1,1,1,0.57))
				draw_pixel_frame("stage3a/five-swords-fx",2,pos-unit*(106 if last_sword else 38)*arena.zoom_factor,Vector2(307,104)*arena.projection_scale() if last_sword else Vector2(107,68)*arena.zoom_factor,1,tangent.angle(),Color(1,1,1,0.63))
				draw_pixel_frame("stage3a/five-swords-fx",5 if last_sword else 1,pos,body*arena.zoom_factor,1,tangent.angle())
				return
			atlas="vfx_fy"
			frame=int(shot.get("frame",8))
			size=Vector2(173,72) if shot.get("track",false) else Vector2(103,46)
		"sword_wave":
			if shot.has("stage"):
				draw_sword_wave(shot,pos,direction)
				return
			atlas="vfx_fy_ult"
			frame=int(shot.frame)
			size=Vector2(121,shot.height)
		"boomerang_fang":
			var imported=arena.pixel_atlases.has("stage3b/lg-fang-claw-fx")
			atlas="stage3b/lg-fang-claw-fx" if imported else "vfx_lg"
			frame=age/3%4 if imported else age/4%2
			size=Vector2(82,62)
			var tangent=Vector2(shot.x,shot.y)-shot.get("previous",Vector2(shot.x,shot.y))
			if tangent.length_squared()<0.01:tangent=Vector2(shot.v,shot.vy)
			angle=tangent.angle() if imported else age*0.28*direction
			if imported:
				draw_shot_trail(shot,Color(0.91,0.68,0.41),tangent.normalized())
				direction=1
		"air_shear":
			atlas="vfx_lg"
			frame=3
			angle=direction*0.28
		"ground_wave":
			if arena.pixel_atlases.has("stage3b/hammer-ground-fx"):
				var decay=clampf(float(shot.life)/16.0,0,1)
				draw_pixel_frame("stage3b/hammer-ground-fx",5,pos-Vector2(35*direction,0)*arena.zoom_factor,Vector2(84,36)*arena.zoom_factor, direction,0,Color(1,1,1,decay*0.68))
				draw_pixel_frame("stage3b/hammer-ground-fx",4,pos-Vector2(17*direction,0)*arena.zoom_factor,Vector2(92,45)*arena.zoom_factor,direction,0,Color(1,1,1,decay))
				draw_pixel_frame("stage3b/hammer-ground-fx",3,pos+Vector2(16*direction,0)*arena.zoom_factor,Vector2(93,49)*arena.zoom_factor,direction,0,Color(1,1,1,decay))
				return
			atlas="vfx_lg"
			frame=6
			size=Vector2(99,47)
		"dragon_roar":
			atlas="vfx_lg"
			frame=7
			var scale=0.72+minf(1.0,age/12.0)*0.52
			size=Vector2(169,130)*scale
			draw_shot_trail(shot,Color("#e8b867"),Vector2(direction,0))
			draw_pixel_frame(atlas,4,pos-Vector2(direction*80,0)*arena.zoom_factor,Vector2(206,87)*scale*arena.zoom_factor,direction,0,Color(1,1,1,0.56))
	if atlas!="":
		draw_pixel_frame(atlas,frame,pos,size*arena.zoom_factor,direction,angle)
	else:
		var slot=shot.get("def",{}).get("slot","招1")
		var id=shot.get("vfx_id",owner.moves.get(slot,{}).get("vfx",owner.moves["招1"].vfx))
		if slot=="助攻4":id=arena.move_data.assist[4].vfx
		if arena.vfx_v4.has(id):
			arena.draw_set_transform(pos.round(),0,Vector2(direction,1))
			draw_atlas_vfx(id,age%arena.vfx_v4[id].size(),Rect2(Vector2(-42,-31)*arena.zoom_factor,Vector2(84,62)*arena.zoom_factor))
			arena.draw_set_transform(Vector2.ZERO)
		else:
			var atlas_fallback=str(owner.profile.vfx_palette.atlas)
			draw_pixel_frame(atlas_fallback,int(owner.profile.vfx_palette.fallback_cell),pos,Vector2(93,61)*arena.zoom_factor,direction)

func draw_palm_press(shot,position,direction,age):
	var stage=int(shot.get("stage",0))
	if not arena.fighters[shot.side].movement.get("stage5b",false) and stage4b_effect_ready("palm"):
		draw_stage4b_projectile(shot,"palm",position,direction)
		return
	var gain=clampf(0.78+age*0.095,0.78,1.0)*lerpf(1.0,0.80,clampf((age-21)/32.0,0,1))*arena.projection_scale()
	var modern=arena.fighters[shot.side].movement.get("stage5b",false)
	var glow=Color("#e8c468") if modern else (Color("#b7d5c4") if stage<2 else Color("#d0efe4"))
	draw_shot_trail(shot,glow,Vector2(direction,0))
	var palm_progress=clampf(age/18.0,0,1)
	var span=Vector2([362,467,556][stage],[174,203,238][stage])*gain
	span.x*=lerpf(1.26,0.90,smoothstep(0.65,0.97,arena.zoom_factor))
	if not arena.fighters[shot.side].movement.get("stage5b",false) and arena.pixel_atlases.has("stage4/palm-parts"):
		var tile=2 if palm_progress<0.28 else (3 if palm_progress<0.68 else 4)
		var atlas="stage4/palm-parts"
		draw_pixel_frame(atlas,tile,position-Vector2(direction*span.x*0.11,0),span*Vector2(1.05,1.12),
			direction,0,Color(glow,0.59-0.20*palm_progress))
		draw_pixel_frame(atlas,tile,position,span,direction,0,Color(1,1,1,1.0-0.14*palm_progress))
		return
	if not arena.fighters[shot.side].movement.get("stage5b",false) and arena.pixel_atlases.has("stage3c/C-fy-fx-si"):
		draw_pixel_frame("stage3c/C-fy-fx-si",2+mini(2,int(age/7.0)),position,span*1.1,direction,0,Color(1,1,1,0.45))
	arena.draw_set_transform(position,0,Vector2(direction*span.x/163.0,span.y/122.0))
	var outline=PackedVector2Array([Vector2(-86,29),Vector2(-33,32),Vector2(5,19),Vector2(50,3),
		Vector2(61,-7),Vector2(52,-14),Vector2(20,-5),Vector2(77,-35),Vector2(72,-45),
		Vector2(19,-25),Vector2(63,-64),Vector2(58,-75),Vector2(1,-42),Vector2(32,-80),
		Vector2(25,-90),Vector2(-22,-46),Vector2(-26,-67),Vector2(-36,-69),
		Vector2(-45,-38),Vector2(-44,-15),Vector2(-86,4)])
	arena.draw_colored_polygon(outline,Color("#0a0b12") if modern else Color(glow,0.28))
	outline.append(outline[0])
	arena.draw_polyline(outline,Color(glow,0.86),2.0,true)
	arena.draw_line(Vector2(-80,16),Vector2(40,-14),Color(glow,0.65),2.0,true)
	arena.draw_set_transform(Vector2.ZERO)

func draw_sword_wave(shot,position,face):
	var stage=int(shot.stage)
	var age=float(shot.age)
	var wake=smoothstep(0.0,7.0,age)
	var fade=smoothstep(0.0,13.0,float(shot.life))
	var height=float(shot.height)*lerpf(0.68,1.12,wake)*arena.projection_scale()
	var width=(59.0+stage*23.0)*arena.projection_scale()
	draw_shot_trail(shot,Color(0.55,0.89,1.0),Vector2(face,0))
	for layer in range(3):
		var crest=PackedVector2Array()
		var tail=PackedVector2Array()
		for i in range(12):
			var t=float(i)/11.0
			var bulge=sin(t*PI)
			var y=(t-0.5)*height
			var x=(bulge*width-layer*width*0.26+sin(age*0.19+t*5.0)*bulge*5.0)*face
			crest.append(position+Vector2(x,y))
			if i>0 and i<11:
				tail.append(position+Vector2(x-face*bulge*width*(0.32+layer*0.10),y))
		tail.reverse()
		crest.append_array(tail)
		var color=[Color(0.84,0.98,1.0,0.92),Color(0.30,0.71,0.91,0.55),Color(0.17,0.43,0.70,0.41)][layer]
		color.a*=fade
		arena.draw_colored_polygon(crest,color)

func stage4b_shot_art(shot):
	match shot.get("paint_kind",shot.get("kind","")):
		"palm_press":return "palm"
		"palm":
			if shot.get("sword_index",-1)==4:return "sword"
		"dragon_roar":return "roar"
	return ""

func stage4b_effect_ready(name):
	var part=arena.stage4b.effect_parts.get(name,{})
	return not part.is_empty() and arena.pixel_atlases.has("stage4b/"+part.id)

func draw_stage4b_effect(name,cell,position,span,face,angle,opacity,marker):
	var data=arena.stage4b.effect_parts[name]
	var atlas="stage4b/"+data.id
	var texture=arena.pixel_atlases[atlas][cell]
	var marks=arena.stage4b_landmarks.get(data.id,[])
	var anchor=Vector2(128,128)
	if not marks.is_empty():
		var points=marks[cell]
		var value=points[marker]
		anchor=Vector2(value[0],value[1])
		if marker=="origin":
			var axis=Vector2(points.direction[0]-points.origin[0],points.direction[1]-points.origin[1])
			angle-=axis.angle()*face
	elif marker=="ground":
		anchor=Vector2(128,218)
	arena.draw_set_transform(position.round(),angle,Vector2(face,1))
	arena.draw_texture_rect(texture,Rect2(-anchor/256.0*span,span),false,Color(1,1,1,opacity))
	arena.draw_set_transform(Vector2.ZERO)

func draw_stage4b_projectile(shot,name,position,face):
	var definition=arena.stage4b.effect_parts[name]
	var age=float(shot.age)
	var gain=lerpf(0.55,1.0,clampf(age/10.0,0,1))*arena.projection_scale()
	var span=Vector2(definition.span[0],definition.span[1])*gain
	var tangent=Vector2(shot.v,shot.vy)
	var angle=(tangent if face>0 else -tangent).angle()
	var axis=Vector2(face,0).rotated(angle)
	var fade=smoothstep(0.0,12.0,float(shot.life))
	draw_stage4b_effect(name,7,position-axis*span.x*0.39,span*Vector2(0.61,0.72),face,angle,fade*0.48,"origin")
	draw_stage4b_effect(name,4,position-axis*span.x*0.22,span*Vector2(0.76,0.89),face,angle,fade*0.81,"origin")
	draw_stage4b_effect(name,2 if age<6 else 3,position,span,face,angle,fade,"target")

func stage4b_effect_event(name,cell,count,position,span,face,life,marker):
	var atlas="stage4b/"+arena.stage4b.effect_parts[name].id
	var effect=arena.add_front(atlas,cell,count,position.x,position.y,span,life,face)
	effect.merge({"stage4b_fx":name,"marker":marker,"fade":true})
	return effect

func draw_shot_trail(shot,tint,tangent):
	var trail=shot.get("trail",[])
	var end=Vector2(shot.x,shot.y)
	for index in range(trail.size()-1,-1,-1):
		var start=trail[index]
		var delta=end-start
		if delta.length_squared()<0.01:continue
		if delta.normalized().dot(tangent)<0.45:break
		var strength=float(index+1)/trail.size()
		arena.draw_line(arena.scr(start.x,start.y+22),arena.scr(end.x,end.y+22),Color(tint,strength*0.76),maxf(1,4*strength*arena.zoom_factor),true)
		end=start

func draw_front_effects():
	if arena.suppress_vfx:return
	draw_world_casts(false)
	if stage4b_effect_ready("melee"):draw_melee_atlas()
	for ally in arena.allies:
		var move=arena.move_data.assist[ally.id]
		if not move.hit_frames.any(func(t):return absi(t-ally.age)<9):continue
		var id=mini(2,int(ally.id)/2)
		var position=arena.scr(ally.x+ally.face*56,-66)
		if arena.pixel_atlases.has("vfx_assists"):
			draw_pixel_frame("vfx_assists",[0,4,6][id]+(ally.age/4)%2,position,Vector2(194,133),ally.face)
		else:
			var atlas=["vfx_fy_ult","vfx_lg","vfx_fy"][id]
			draw_pixel_frame(atlas,[1,5,10][id],position,Vector2(164,112),ally.face,0,Color(1,1,1,0.78))
	for f in arena.fighters:
		var parry_state=f.river_parry_state()
		if parry_state in ["起手","可弹反","收招"] and f.river_parry_tick>0:
			var frame=0 if parry_state=="起手" else (3 if parry_state=="收招" else (1 if f.river_parry_tick<=6 else 2))
			var imported=arena.pixel_atlases.has("stage3a/river-parry-fx")
			draw_pixel_frame("stage3a/river-parry-fx" if imported else "vfx_fy",frame if imported else frame+4,arena.scr(f.x,f.y-51),Vector2(145,121)*arena.zoom_factor,f.face,0,Color(1,1,1,0.76))
		if f.move.get("style")=="five_swords" and arena.pixel_atlases.has("stage3a/five-swords-fx") and arena.stage3a.sword_release_elapsed.any(func(t):return int(t)-maxi(0,f.elapsed-1) in [1,2,3]):
			var palm=arena.emitter(f,f.move)
			if stage4b_effect_ready("sword"):
				var next_release=arena.stage3a.sword_release_elapsed.filter(func(t):return int(t)>=maxi(0,f.elapsed-1)).front()
				var cell=1 if int(next_release)-maxi(0,f.elapsed-1)==1 else 0
				draw_stage4b_effect("sword",cell,arena.scr(palm.x,palm.y+22),Vector2(96,88)*arena.projection_scale(),f.face,0,0.96,"origin")
			else:
				draw_pixel_frame("stage3a/five-swords-fx",0,arena.scr(palm.x,palm.y+22),Vector2(79,67)*arena.zoom_factor,f.face)
		if f.move.get("style")=="hammer" and f.elapsed<int(f.move.hit_frames[0]) and arena.pixel_atlases.has("stage3b/hammer-ground-fx"):
			var aim=f.get_meta("hammer_impact",Vector2(f.x,0))
			draw_pixel_frame("stage3b/hammer-ground-fx",0,arena.scr(aim.x,aim.y+10),Vector2(134,57)*arena.zoom_factor,f.face)
	for effect in arena.front_vfx:
		var idx=effect.frame+mini(effect.count-1,floori(float(effect.age)*effect.count/effect.life))
		var offset=Vector2.ZERO
		var angle=0.0
		if effect.get("sweep",false):
			offset=Vector2(effect.face*effect.age*25.0,sin(effect.age*0.17)*48)
			angle=effect.face*cos(effect.age*0.17)*0.16
		var decay=float(effect.age)/effect.life if effect.get("fade",false) or effect.atlas=="stage3b/hammer-ground-fx" else 0.0
		var position=arena.scr(effect.x+offset.x,effect.y+offset.y+22)
		var span=effect.size*arena.projection_scale()*lerpf(1,0.6,decay)
		if effect.has("stage4b_fx"):
			draw_stage4b_effect(effect.stage4b_fx,idx,position,span,effect.face,angle,effect.opacity*(1-decay),effect.marker)
		else:
			draw_pixel_frame(effect.atlas,idx,position,span,effect.face,angle,Color(effect.get("tint",Color.WHITE),effect.opacity*(1-decay)))
	for event in arena.fx:
		if not arena.stage4_mask and event.note!="":arena.txt(event.note,arena.scr(event.x,event.y-126)-Vector2(95,0),16,arena.GOLD,HORIZONTAL_ALIGNMENT_CENTER,190,true)

func draw_melee_atlas():
	for f in arena.fighters:
		if f.movement.get("stage5c",false):continue
		var segment=arena.Fighter.NORMAL_SLOTS.find(f.action)
		if segment<0 or f.move.get("hit_frames",[]).is_empty():continue
		var age=int(f.elapsed)-int(f.move.hit_frames[0])
		if age< -1 or age>3:continue
		var origin=arena.emitter(f,f.move)
		var screen=arena.scr(origin.x,origin.y+22)
		var span=Vector2(140,122)*arena.projection_scale()
		var melee_cells: Array = f.profile.vfx_palette.get("melee_cells", [])
		if segment >= melee_cells.size():
			continue
		var cell := int(melee_cells[segment])
		draw_stage4b_effect("melee",cell,screen,span,f.face,0.0,1.0-float(age+1)*0.15,"origin")

func draw_phase_scene():
	if arena.phase_scene.is_empty():return
	var p := float(arena.phase_scene.age) / float(arena.phase_scene.life)
	if not arena.suppress_dimming:arena.draw_rect(Rect2(0,0,800,600),Color(0.008,0.012,0.023,0.72*sin(p*PI)))
	if arena.phase_scene.cicada:
		var fighter = arena.fighters[arena.phase_scene.side]
		var focus: Vector2 = arena.scr(fighter.x, fighter.y - 68)
		var atlas := "stage5c/E-vfx-fy-cicada-rebirth"
		var opacity := sin(clampf(p * 1.12, 0.0, 1.0) * PI)
		var cell := mini(11, int(p * 12.0))
		draw_pixel_frame(atlas, cell, focus, Vector2(640, 554), fighter.face, -0.16 * p, Color("#8fbd89", opacity * 0.32))
		draw_pixel_frame(atlas, cell, focus, Vector2(412, 412), fighter.face, 0.0, Color(1, 1, 1, 1.0 - smoothstep(0.74, 1.0, p)))
		for i in 32:
			var angle := i * 2.399963 + p * TAU * 1.15
			var radius := (238.0 - 172.0 * p) * (0.42 + float(i % 5) * 0.14)
			var at := focus + Vector2(cos(angle), sin(angle) * 0.76) * radius
			var color := Color("#c8a24b") if i % 4 == 0 else Color("#a4da99")
			var size := Vector2(3 + i % 4 * 2, 2 + i % 3)
			arena.draw_rect(Rect2(at.round(), size), Color(color, opacity * (0.34 + i % 3 * 0.22)))
	else:
		var f=arena.fighters[arena.phase_scene.side]
		var chest=arena.scr(f.x,f.y-66)
		for i in 24:
			var direction=Vector2.from_angle(i*TAU/24+0.2*p)
			var radius=pow(1.0-p,1.6)*(480+float(i%3)*89)
			var spot=chest+direction*radius
			draw_pixel_frame("vfx_fy_ult",3,spot,Vector2(139,63)*(1.0-p*0.55),1,direction.angle(),Color(1,1,1,0.54))

func draw_cutin():
	if arena.cut<=0 or arena.vfx_only:return
	var caster=arena.fighters[arena.cut_side] if arena.cut_side>=0 and arena.cut_side<arena.fighters.size() else null
	if caster!=null and arena.phase_scene.is_empty() and caster.elapsed+1>=int(caster.move.get("startup",999)):return
	var opacity=clampf(arena.cut/5.0,0,1)
	if arena.suppress_title or arena.suppress_banner:return
	var rect=Rect2(239,86,322,44)
	var tone=Color(1,1,1,opacity)
	arena.draw_rect(rect,Color(0.055,0.032,0.041,opacity*0.88))
	var edges="stage4/cutin-edges"
	if arena.pixel_atlases.has(edges):
		var advanced=4 if arena.cut_profile in ["fy2","lg2","lg3"] else 0
		for index in 3:
			var piece=Rect2(rect.position+Vector2([0,43,279][index],0),Vector2([44,236,43][index],44))
			arena.draw_texture_rect(arena.pixel_atlases[edges][advanced+index],piece,false,tone)
		if arena.cut<6:
			draw_pixel_frame(edges,advanced+3,rect.get_center()+Vector2(152,0),Vector2(42,42),1,0,tone)
	else:arena.draw_rect(rect,Color(arena.GOLD,opacity),false,1)
	var portrait=arena.pics.get("stage4/"+arena.cut_profile+"-select")
	if portrait!=null:
		arena.draw_texture_rect(portrait,Rect2(rect.position,Vector2(rect.size.y,rect.size.y)),false,tone)
	else:
		var mug=arena.pics.get(arena.profile_face(arena.cut_profile))
		if mug!=null:arena.draw_texture_rect(mug,Rect2(rect.position+Vector2(7,4),Vector2(36,36)),false,tone)
	if not arena.suppress_skill_text:arena.txt(arena.cut_name,Vector2(284,115),18,Color(arena.GOLD,opacity),HORIZONTAL_ALIGNMENT_CENTER,255,true)

func draw_atlas_vfx(id,frame,rect,modulate=Color.WHITE):
	var sequence=arena.vfx_v4.get(id,[])
	if sequence.is_empty():return
	arena.draw_texture_rect(sequence[clampi(int(frame),0,sequence.size()-1)],rect,false,modulate)

func draw_world_casts(behind):
	if arena.suppress_vfx:return
	var casts=arena.active_casts
	if casts.all(func(c):return c.is_empty()) and not arena.cinematic.is_empty():casts=[arena.cinematic]
	for cast in casts:
		if cast.is_empty():continue
		var move=cast.move
		var caster=arena.fighters[int(cast.side)]
		var c_style=move.get("style","")
		var slot_code=arena.STAGE3C_COMMANDS.get(move.slot,"")
		var effect_id=arena.stage3c_fx.get([caster.profile_id,slot_code],"")
		var key="stage3c/"+effect_id
		var startup=int(move.get("startup",0))
		var charging=cast.has("cast") and caster.elapsed<startup
		if caster.movement.get("stage5b",false) and c_style=="palm_press":continue
		if arena.major_cast_rendered(caster,c_style):continue
		var e_art={"palm_press":"palm","dragon_roar_wave":"roar"}.get(c_style,"")
		if charging and e_art!="" and stage4b_effect_ready(e_art):
			if not behind:
				var origin=arena.emitter(caster,move)
				draw_stage4b_effect(e_art,int(caster.elapsed*2>=startup),arena.scr(origin.x,origin.y+22),
					Vector2(150,141)*arena.projection_scale(),caster.face,0,0.96,"origin")
			continue
		if c_style=="palm_press" and charging and arena.pixel_atlases.has("stage4/palm-parts"):
			if not behind:
				var palm=arena.emitter(caster,move)
				draw_pixel_frame("stage4/palm-parts",int(caster.elapsed*2>=startup),arena.scr(palm.x,palm.y+22),Vector2(144,133)*arena.zoom_factor,caster.face)
			continue
		if arena.pixel_atlases.has(key) and charging:
			if not behind:
				var origin=arena.emitter(caster,move)
				var warm_cell=0 if caster.elapsed*2<startup else 1
				draw_pixel_frame(key,warm_cell,arena.scr(origin.x,origin.y+22),Vector2(120,108)*arena.zoom_factor,caster.face)
			continue
		if c_style in ["palm_press","pillar","dragon_roar_wave","profile_action","five_swords"] and charging and startup>0:
			if not behind:
				var origin=arena.emitter(caster,move)
				var center=arena.scr(origin.x,origin.y+22)
				var gain=clampf(float(caster.elapsed)/startup,0,1)
				var color=Color(caster.profile.vfx_palette.cast)
				arena.draw_arc(center,10+gain*24,0,TAU,28,Color(color,0.54),1.7,true)
				arena.draw_circle(center,4+gain*9,Color(color,0.65),true,-1,true)
			continue
		if move.style in ["palm_press","profile_action","anqisha","wanjiao_zone","sword_waves","five_swords","pillar","hammer","air_shear","boomerang_fang","dragon_roar_wave","dragon_gate"]:continue
		if caster.profile.vfx_palette.omit_guard_cast and move.slot=="招2":continue
		var anchor=str(move.get("emitter_anchor","right_hand"))
		var aura=anchor=="body_aura"
		var warmup=cast.has("cast") and caster.elapsed<int(move.get("startup",8))
		if behind!=(aura or warmup):continue
		if move.style=="five_swords" and not warmup and cast.has("cast"):continue
		var origin=arena.emitter(caster,move)
		var phase=int(cast.age)
		if cast.has("cast"):
			phase=caster.elapsed
		var pixels=Vector2(116,98) if warmup else (Vector2(268,218) if move.banner_size>=88 else Vector2(160,112))
		var size=pixels*arena.zoom_factor
		var point=arena.scr(origin.x,origin.y+22)
		var frames=arena.vfx_v4.get(move.vfx,[])
		if frames.is_empty():
			if not behind and move.get("damage",0)>0:
				var hit_frame=move.hit_frames.find(caster.elapsed)
				if hit_frame>=0 or move.hit_frames.any(func(n):return absi(int(n)-caster.elapsed)<4):
					var pixel=str(caster.profile.vfx_palette.atlas)
					draw_pixel_frame(pixel,int(caster.profile.vfx_palette.cast_cell),point+Vector2(caster.face*27,0),Vector2(133,94)*arena.zoom_factor,caster.face,0,Color(1,1,1,0.86))
			continue
		var idx=clampi(phase,0,frames.size()-1)
		arena.draw_set_transform(Vector2(point.x,point.y),0,Vector2(caster.face,1))
		arena.draw_texture_rect(frames[idx],Rect2(-size.x*0.5 if aura or warmup else 0,-size.y*0.5,size.x,size.y),false,Color(1,1,1,0.53 if behind else 0.80))
		arena.draw_set_transform(Vector2.ZERO)

func draw_cinematic(cast):
	if arena.vfx_only or arena.suppress_title or arena.suppress_skill_text:return
	var move=cast.move
	if move.slot not in ["必杀","上必杀","超必杀","空中必杀","万解"]:return
	var caster=arena.fighters[int(cast.side)]
	if arena.cut>0 and caster.elapsed+1<int(move.get("startup",999)) and not arena.suppress_banner:return
	var opacity=clampf(1.0-(float(cast.age)-9.0)/12.0,0,1)
	if opacity<=0:return
	var color=Color(caster.profile.vfx_palette.cinematic)
	var name=str(move.name)
	arena.titlefont.draw_string_outline(arena.get_canvas_item(),Vector2(0,551),name,HORIZONTAL_ALIGNMENT_CENTER,800,17,4,Color(Color("#0b1410"),opacity))
	arena.txt(name,Vector2(0,551),17,Color(color,opacity),HORIZONTAL_ALIGNMENT_CENTER,800,true)

func draw_stage5c_effects(behind: bool) -> void:
	for effect in arena.stage5c_effects:
		var id:=str(effect.id)
		var ground:bool=effect.side>=0 or id=="E-vfx-ground-dash-dust" or id=="E-vfx-teleport-afterimage"
		if ground!=behind:continue
		var point:Vector2=effect.point
		if effect.side>=0:point.x=arena.fighters[effect.side].x
		var position:Vector2=arena.scr(point.x,point.y+22.0)
		var size:Vector2=effect.size*arena.zoom_factor
		var age:=int(effect.age)
		var progress:=float(age)/float(effect.life)
		var key:="stage5c/"+id
		var fade:=1.0-smoothstep(0.52,1.0,progress)
		if arena.pixel_atlases.has(key):
			draw_pixel_frame(key,mini(11,floori(progress*12.0)),position,size,effect.face,0.0,Color(1,1,1,fade))
			continue
		var gold:=Color(0.96,0.77,0.43,fade)
		var cyan:=Color(0.64,0.93,0.84,fade)
		var radius:=maxf(1.0,size.x*(0.13+0.31*progress))
		match id:
			"E-vfx-teleport-afterimage":
				pass
			"E-vfx-fy-cast-sigil","E-vfx-lg-cast-draconic-aura","E-vfx-ground-dash-dust":
				var color:=Color(0.75,0.29,0.24,fade) if id=="E-vfx-fy-cast-sigil" else gold
				var foot:=position-Vector2(0,6)
				arena.draw_set_transform(foot,0.0,Vector2(1.0,0.30))
				arena.draw_arc(Vector2.ZERO,radius,0,TAU,32,color,2.0,true)
				arena.draw_arc(Vector2.ZERO,radius*0.74,0,TAU,24,Color(color,fade*0.52),1.5,true)
				arena.draw_set_transform(Vector2.ZERO)
			"E-vfx-clash-shockwave":
				arena.draw_arc(position,radius,0,TAU,36,gold,3,true)
				for direction in [Vector2(1,0.69),Vector2(1,-0.69)]:
					arena.draw_line(position-direction*radius,position+direction*radius,Color(1,0.96,0.79,fade),5.0*fade+1.0,true)
			"E-vfx-wall-bounce-crack":
				var vertical:=Vector2(0,65.0+radius*0.64)
				arena.draw_line(position-vertical,position+vertical,gold,3,true)
				for i in 5:
					var origin:=position+Vector2(0,(i-2)*27.0)
					arena.draw_line(origin,origin+Vector2(effect.face*radius,(i-2)*13.0),gold,2,true)
			_:
				arena.draw_arc(position,radius,0,TAU,6,cyan if id=="E-vfx-guard-crush" else gold,3,true)
				arena.draw_arc(position,radius*0.78,0,TAU,24,Color(gold,fade*0.48),1.5,true)

func draw_stage5c_trail(shot: Dictionary) -> void:
	if not shot.get("stage5c_trail",false):return
	var point:Vector2=arena.scr(shot.x,shot.y+22)
	var face:=1 if shot.v>=0.0 else -1
	var key:="stage5c/E-vfx-fy-u-trail"
	if arena.pixel_atlases.has(key):
		draw_pixel_frame(key,(int(shot.age)/4)%12,point-Vector2(face*42,0)*arena.zoom_factor,Vector2(161,114)*arena.zoom_factor,face)
	else:
		for n in 3:
			var fade:=0.53-0.14*n
			var start: Vector2=point-Vector2(face*(30+n*17),0)*arena.zoom_factor
			arena.draw_line(start,point-Vector2(face*6,0),Color(0.89,0.54,0.38,fade),4.0-n,true)

