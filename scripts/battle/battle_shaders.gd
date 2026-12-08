extends RefCounted

var glow_shader: Shader
var fighter_shader: Shader
var owner: CanvasItem
var glow_sprites: Array[Sprite2D] = []
var fighter_sprites: Array[Sprite2D] = []
var glow_count := 0
var fighter_count := 0
var glow_boost := 0.0
var time_sec := 0.0
var last_fighter_params: Dictionary = {}
var active_fighter_params: Array[Dictionary] = []

func setup(canvas: CanvasItem) -> void:
	owner=canvas
	glow_shader=optional_shader("res://shaders/bvn_vfx_glow.gdshader")
	fighter_shader=optional_shader("res://shaders/bvn_fighter_aura.gdshader")

func optional_shader(path: String) -> Shader:
	return load(path) as Shader if ResourceLoader.exists(path,"Shader") else null

func set_time_sec(value: float) -> void:
	time_sec = maxf(0.0, value)

func set_glow_boost(value: float) -> void:
	glow_boost = clampf(value, 0.0, 1.5)

func begin_frame() -> void:
	for i in glow_count:glow_sprites[i].hide()
	for i in fighter_count:fighter_sprites[i].hide()
	glow_count=0
	fighter_count=0
	active_fighter_params.clear()
	if owner != null and "tick" in owner:
		time_sec = float(owner.get("tick")) / 60.0

func sprite_at(pool: Array[Sprite2D], index: int, shader: Shader) -> Sprite2D:
	if index==pool.size():
		var sprite:=Sprite2D.new()
		sprite.texture_filter=CanvasItem.TEXTURE_FILTER_NEAREST
		var material:=ShaderMaterial.new()
		material.shader=shader
		sprite.material=material
		pool.append(sprite)
		owner.add_child(sprite)
	return pool[index]

func place(sprite: Sprite2D, texture: Texture2D, center: Vector2, size: Vector2, face: int, alpha: float) -> void:
	sprite.texture=texture
	sprite.position=center.round()
	sprite.scale=size/texture.get_size()*Vector2(face,1)
	sprite.modulate=Color(1,1,1,alpha)
	sprite.show()

## 保持 5 参签名兼容 vfx_renderer._detect_glow_mode（>=7 参会被误判为 canvas7）。
func glow(texture: Texture2D, center: Vector2, size: Vector2, face: int, alpha: float) -> void:
	glow_ex(texture, center, size, face, alpha, Color.WHITE, 1.45, glow_boost)

func glow_ex(texture: Texture2D, center: Vector2, size: Vector2, face: int, alpha: float,
		tint_core: Color = Color.WHITE, intensity: float = 1.45, flash_boost: float = 0.0) -> void:
	if glow_shader==null:return
	var sprite:=sprite_at(glow_sprites,glow_count,glow_shader)
	glow_count+=1
	var material := sprite.material as ShaderMaterial
	if material != null:
		material.set_shader_parameter("tint_core", tint_core)
		material.set_shader_parameter("intensity", clampf(intensity, 0.0, 3.0))
		material.set_shader_parameter("flash_boost", clampf(flash_boost, 0.0, 1.5))
	place(sprite,texture,center,size,face,alpha*0.38)

func fighter(texture: Texture2D, center: Vector2, size: Vector2, face: int, color: Color,
		energy: float, hit: float, flash_color: Color = Color.WHITE, explicit_time_sec: float = -1.0) -> void:
	if fighter_shader==null:return
	var sprite:=sprite_at(fighter_sprites,fighter_count,fighter_shader)
	fighter_count+=1
	var material:=sprite.material as ShaderMaterial
	var aura_strength := clampf(energy, 0.0, 1.5)
	var flash_amount := clampf(hit, 0.0, 1.0)
	var shader_time := explicit_time_sec if explicit_time_sec >= 0.0 else (float(owner.get("tick")) / 60.0 if (owner != null and "tick" in owner) else time_sec)
	material.set_shader_parameter("aura_color", color)
	material.set_shader_parameter("aura_strength", aura_strength)
	material.set_shader_parameter("flash_amount", flash_amount)
	material.set_shader_parameter("flash_color", flash_color)
	material.set_shader_parameter("time_sec", shader_time)
	var snapshot := {
		"aura_color": color,
		"aura_strength": aura_strength,
		"flash_amount": flash_amount,
		"flash_color": flash_color,
		"time_sec": shader_time,
	}
	last_fighter_params = snapshot
	active_fighter_params.append(snapshot)
	place(sprite,texture,center,size,face,1.0)

func get_fighter_material(index: int = -1) -> ShaderMaterial:
	if fighter_count <= 0:
		return null
	var idx := (fighter_count - 1) if index < 0 else index
	if idx < 0 or idx >= fighter_count:
		return null
	return fighter_sprites[idx].material as ShaderMaterial

func apply_hit_flash(material: ShaderMaterial, flash_uniforms: Dictionary, ticks_left: int) -> Dictionary:
	var amount := 0.0
	var peak := clampf(float(flash_uniforms.get("peak", 0.75)), 0.0, 1.0)
	var hold_ticks := maxi(1, int(flash_uniforms.get("hold_ticks", 2)))
	var steps := maxi(1, int(flash_uniforms.get("steps", 4)))
	var total := maxi(hold_ticks + 1, int(flash_uniforms.get("ticks", hold_ticks + 2)))
	var color_val = flash_uniforms.get("color", Color.WHITE)
	var fcolor: Color = color_val if color_val is Color else Color(str(color_val))
	if ticks_left > 0:
		var elapsed := maxi(0, total - ticks_left)
		if elapsed < hold_ticks:
			amount = peak
		else:
			var span := maxi(1, total - hold_ticks)
			var k := float(ticks_left) / float(span)
			amount = peak * clampf(ceilf(k * float(steps)) / float(steps), 0.0, 1.0)
	if material != null:
		material.set_shader_parameter("flash_amount", amount)
		material.set_shader_parameter("flash_color", fcolor)
	return {"flash_amount": amount, "flash_color": fcolor}
