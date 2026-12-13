extends RefCounted
## Biblioteca de efeitos mágicos reutilizável, montada a partir das texturas
## dos packs em res://assets/efeitos (Arcane, Tidebone, TinyLanternGlow).
## Todas as texturas são carregadas em runtime e ficam em cache.

const TEX_PATHS := {
	"magic_circle": "res://assets/packs/efeitos/arcane/textures/VFX_Mask_19_Magic_Circle_1K.png",
	"star": "res://assets/packs/efeitos/arcane/textures/VFX_Mask_07_Star_4_1K.png",
	"orb_sheet": "res://assets/packs/efeitos/arcane/textures/VFX_Flipbook_09_Energy_Orb_LOOP_8x8_2K.png",
	"rune_ring": "res://assets/packs/efeitos/stylized/textures/rune_ring.png",
	"ring": "res://assets/packs/efeitos/stylized/textures/ring.png",
	"glow": "res://assets/packs/efeitos/stylized/textures/glow.png",
	"spark": "res://assets/packs/efeitos/stylized/textures/spark.png",
	"noise_streak": "res://assets/packs/efeitos/stylized/textures/noise_streak.png",
	"hex": "res://assets/packs/efeitos/buff_shield/textures/HW_Hex.png",
	"chevron": "res://assets/packs/efeitos/buff_shield/textures/BS_Chevron.png",
	"heal_ring": "res://assets/packs/efeitos/healing/textures/TE_Ring.png",
	"heal_glow": "res://assets/packs/efeitos/healing/textures/TE_Glow.png",
}

static var _textures: Dictionary = {}

static func texture(key: String) -> Texture2D:
	if _textures.has(key):
		return _textures[key]
	var tex: Texture2D = null
	var path: String = TEX_PATHS.get(key, "")
	if path != "" and ResourceLoader.exists(path):
		tex = load(path)
	elif path != "" and FileAccess.file_exists(path):
		var img := Image.load_from_file(path)
		if img != null:
			tex = ImageTexture.create_from_image(img)
	_textures[key] = tex
	return tex

static func additive_material(tex: Texture2D, color: Color, billboard := false) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.albedo_texture = tex
	m.albedo_color = color
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED if billboard else BaseMaterial3D.BILLBOARD_DISABLED
	m.emission_enabled = true
	m.emission = color
	m.emission_energy_multiplier = 1.6
	return m

## Selo mágico no chão que se expande e gira até sumir.
static func ground_rune(parent: Node3D, at: Vector3, tex_key: String, color: Color,
		radius: float, duration: float) -> void:
	var tex := texture(tex_key)
	if tex == null or parent == null:
		return
	var plane := PlaneMesh.new()
	plane.size = Vector2(radius * 2.0, radius * 2.0)
	var mi := MeshInstance3D.new()
	mi.mesh = plane
	var mat := additive_material(tex, color)
	mi.material_override = mat
	mi.position = at
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	var tween := parent.create_tween()
	tween.set_parallel(true)
	tween.tween_property(mi, "scale", Vector3(1.7, 1.0, 1.7), duration)
	tween.tween_property(mi, "rotation:y", mi.rotation.y + PI * 0.8, duration)
	tween.tween_property(mat, "albedo_color:a", 0.0, duration)
	tween.chain().tween_callback(mi.queue_free)

## Brilho billboard que surge, sobe e desaparece.
static func glow_sprite(parent: Node3D, at: Vector3, tex_key: String, color: Color,
		size: float, duration: float, rise := 0.0) -> void:
	var tex := texture(tex_key)
	if tex == null or parent == null:
		return
	var quad := QuadMesh.new()
	quad.size = Vector2(size, size)
	var mi := MeshInstance3D.new()
	mi.mesh = quad
	var mat := additive_material(tex, color, true)
	mi.material_override = mat
	mi.position = at
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	var tween := parent.create_tween()
	tween.set_parallel(true)
	tween.tween_property(mi, "position:y", at.y + rise, duration)
	tween.tween_property(mi, "scale", Vector3(1.6, 1.6, 1.6), duration)
	tween.tween_property(mat, "albedo_color:a", 0.0, duration)
	tween.chain().tween_callback(mi.queue_free)

## Pequena explosão de faíscas mágicas.
static func sparkle_burst(parent: Node3D, at: Vector3, color: Color, amount := 18,
		tex_key := "star") -> void:
	var tex := texture(tex_key)
	if tex == null or parent == null:
		return
	var p := GPUParticles3D.new()
	p.amount = maxi(1, int(amount * Graphics.particle_scale))
	p.lifetime = 0.65
	p.one_shot = true
	p.explosiveness = 1.0
	p.local_coords = false
	var mat := ParticleProcessMaterial.new()
	mat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	mat.emission_sphere_radius = 0.5
	mat.direction = Vector3(0, 1, 0)
	mat.spread = 180.0
	mat.initial_velocity_min = 1.5
	mat.initial_velocity_max = 4.5
	mat.gravity = Vector3(0, 0.8, 0)
	mat.scale_min = 0.2
	mat.scale_max = 0.5
	mat.color = color
	var ramp := Gradient.new()
	ramp.set_color(0, Color(color.r, color.g, color.b, 1.0))
	ramp.set_color(1, Color(color.r, color.g, color.b, 0.0))
	var ramp_tex := GradientTexture1D.new()
	ramp_tex.gradient = ramp
	mat.color_ramp = ramp_tex
	var quad := QuadMesh.new()
	quad.size = Vector2(0.35, 0.35)
	var sm := additive_material(tex, color, true)
	quad.material = sm
	p.process_material = mat
	p.draw_pass_1 = quad
	p.position = at
	parent.add_child(p)
	p.emitting = true
	parent.get_tree().create_timer(1.2).timeout.connect(p.queue_free)
