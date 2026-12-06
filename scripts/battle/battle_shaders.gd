extends RefCounted

var glow_shader: Shader
var fighter_shader: Shader
var owner: CanvasItem
var glow_sprites: Array[Sprite2D] = []
var fighter_sprites: Array[Sprite2D] = []
var glow_count := 0
var fighter_count := 0

func setup(canvas: CanvasItem) -> void:
	owner=canvas
	glow_shader=optional_shader("res://shaders/bvn_vfx_glow.gdshader")
	fighter_shader=optional_shader("res://shaders/bvn_fighter_aura.gdshader")

func optional_shader(path: String) -> Shader:
	return load(path) as Shader if ResourceLoader.exists(path,"Shader") else null

func begin_frame() -> void:
	for i in glow_count:glow_sprites[i].hide()
	for i in fighter_count:fighter_sprites[i].hide()
	glow_count=0
	fighter_count=0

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

func glow(texture: Texture2D, center: Vector2, size: Vector2, face: int, alpha: float) -> void:
	if glow_shader==null:return
	var sprite:=sprite_at(glow_sprites,glow_count,glow_shader)
	glow_count+=1
	place(sprite,texture,center,size,face,alpha*0.38)

func fighter(texture: Texture2D, center: Vector2, size: Vector2, face: int, color: Color, energy: float, hit: float) -> void:
	if fighter_shader==null:return
	var sprite:=sprite_at(fighter_sprites,fighter_count,fighter_shader)
	fighter_count+=1
	var material:=sprite.material as ShaderMaterial
	material.set_shader_parameter("aura_color",color)
	material.set_shader_parameter("awakening",energy)
	material.set_shader_parameter("hit_flash",hit)
	place(sprite,texture,center,size,face,1.0)
