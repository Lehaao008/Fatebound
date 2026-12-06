extends Node2D
# 每个标签一条 30 Hz 动画。判定节点保留 SWF 实例名与世界矩形。
var player=AnimationPlayer.new()
var hurt=Area2D.new()
var zones={}
var source={}
var cache={}
var current_form=-1
var stamp=-1
var current_action=""
var current_face=0
func _init():
	add_child(player)
	hurt.name="bdmn"
	add_child(hurt)
	shape_for(hurt)
func shape_for(area):
	var c=CollisionShape2D.new()
	c.shape=RectangleShape2D.new()
	area.add_child(c)
	c.disabled=true
	return c
func load_form(f):
	current_form=f.form
	source=f.data
	var lib=AnimationLibrary.new()
	for label in source.labels:
		var first=int(source.labels[label])
		var end=source.frames.size()+1
		for n in source.labels.values():
			if int(n)>first:end=mini(end,int(n))
		var anim=Animation.new()
		anim.length=(end-first)/30.0
		anim.step=1.0/30.0
		# 调用轨保留帧索引，供编辑器按标签预览和运行时采样。
		var track=anim.add_track(Animation.TYPE_METHOD)
		anim.track_set_path(track,NodePath("."))
		for i in range(first,end):
			anim.track_insert_key(track,(i-first)/30.0,{"method":&"mark","args":[i]})
		lib.add_animation(label,anim)
	player.stop()
	if player.has_animation_library(""):player.remove_animation_library("")
	player.add_animation_library("",lib)
	stamp=-1
	current_action=""
func mark(_absolute_frame):
	pass
func position_area(area,raw,f):
	var c=area.get_child(0)
	var rect=f.rect(raw)
	c.disabled=false
	c.position=rect.get_center()
	c.shape.size=rect.size
	return rect
func sample(f):
	if current_form!=f.form:load_form(f)
	if current_action!=f.action:
		player.play(f.action)
		current_action=f.action
		player.pause()
	var offset=f.frame-int(source.labels[f.action])
	player.seek(offset/30.0,true,true)
	var anim=player.get_animation(f.action)
	var key=anim.track_find_key(0,player.current_animation_position,Animation.FIND_MODE_APPROX)
	var absolute=f.frame if key<0 else int(anim.track_get_key_value(0,key).args[0])
	cache={}
	for area in zones.values():area.get_child(0).disabled=true
	hurt.get_child(0).disabled=true
	var boxes=source.frames[absolute-1].boxes
	for id in boxes:
		if id=="bdmn":
			cache[id]=position_area(hurt,boxes[id],f)
		else:
			if not zones.has(id):
				var area=Area2D.new()
				area.name=id
				add_child(area)
				shape_for(area)
				zones[id]=area
			cache[id]=position_area(zones[id],boxes[id],f)
	return cache
