class_name VitalsPortrait
extends Control
## Retrato circular do personagem com dois anéis concêntricos:
## vida (vermelho, externo) e mana (azul, interno).
##
## O retrato é o próprio modelo 3D do jogador, renderizado uma única vez num
## SubViewport (sem custo por frame). Os anéis interpolam suavemente até os
## valores reais de Fighter e só redesenham enquanto houver diferença.

const GOLD := Color(0.84, 0.70, 0.40)
const HEALTH_COLOR := Color(0.86, 0.22, 0.28)
const MANA_COLOR := Color(0.32, 0.58, 0.98)
const RING_BG := Color(0.06, 0.08, 0.12, 0.95)

const HEALTH_RADIUS := 58.0
const MANA_RADIUS := 58.0
const POSTURE_RADIUS := 49.0
const DECOR_RADIUS := 64.0
const ARC_GAP := 0.06

var _target_health := 1.0
var _target_mana := 1.0
var _target_posture := 1.0
var _shown_health := 1.0
var _shown_mana := 1.0
var _shown_posture := 1.0
var _flash := 0.0
var _flash_color := Color.WHITE

var _viewport: SubViewport
var _texture_rect: TextureRect
var _model: Node3D
var _race := ""
var _gender := ""
var _render_frames := 0

func _ready() -> void:
	custom_minimum_size = Vector2(132, 132)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_viewport()

# --- Retrato 3D --------------------------------------------------------------

func _build_viewport() -> void:
	_viewport = SubViewport.new()
	_viewport.size = Vector2i(160, 160)
	_viewport.own_world_3d = true
	_viewport.transparent_bg = true
	_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	_viewport.msaa_3d = Viewport.MSAA_4X
	add_child(_viewport)

	_texture_rect = TextureRect.new()
	_texture_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_texture_rect.offset_left = 22
	_texture_rect.offset_top = 22
	_texture_rect.offset_right = -22
	_texture_rect.offset_bottom = -22
	_texture_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_texture_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_texture_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_texture_rect.texture = _viewport.get_texture()
	var mask_material := ShaderMaterial.new()
	var shader := Shader.new()
	shader.code = """
shader_type canvas_item;
void fragment() {
	vec2 p = UV - vec2(0.5);
	if (length(p) > 0.5) {
		discard;
	}
	COLOR = texture(TEXTURE, UV);
}
"""
	mask_material.shader = shader
	_texture_rect.material = mask_material
	add_child(_texture_rect)

## Define o personagem exibido. Reconstrói só quando raça ou gênero mudam.
func set_character(race_id: String, gender: String) -> void:
	if race_id == _race and gender == _gender and _model != null:
		return
	_race = race_id
	_gender = gender
	_rebuild_model()

func _rebuild_model() -> void:
	for child in _viewport.get_children():
		_viewport.remove_child(child)
		child.queue_free()
	_model = null

	var path := SettlementData.character_path(_race, _gender)
	if not ResourceLoader.exists(path):
		path = SettlementData.character_path(_race, "masculino")
	if not ResourceLoader.exists(path):
		return
	var packed := load(path) as PackedScene
	if packed == null:
		return

	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-30, 24, 0)
	key.light_color = Color(1.0, 0.93, 0.82)
	key.light_energy = 1.6
	_viewport.add_child(key)

	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-10, -60, 0)
	fill.light_color = Color(0.55, 0.68, 1.0)
	fill.light_energy = 0.8
	_viewport.add_child(fill)

	var rim := DirectionalLight3D.new()
	rim.rotation_degrees = Vector3(-15, 160, 0)
	rim.light_color = Color(0.60, 0.75, 1.0)
	rim.light_energy = 1.0
	_viewport.add_child(rim)

	var camera := Camera3D.new()
	camera.fov = 30.0
	camera.current = true
	_viewport.add_child(camera)

	_model = packed.instantiate()
	_viewport.add_child(_model)
	_model.rotation.y = 0.0

	var anim := _find_anim(_model)
	if anim != null and anim.has_animation("UAL1/Idle"):
		anim.play("UAL1/Idle")

	var box := _model_bounds(_model)
	if box.size == Vector3.ZERO:
		box = AABB(Vector3(-0.5, 0.0, -0.5), Vector3(1.0, 1.8, 1.0))
	# Enquadramento de busto: foca cabeça e parte superior do tronco.
	var focus := box.position + Vector3(0.0, box.size.y * 0.82, 0.0)
	var radius := maxf(box.size.y * 0.30, 0.30)
	var distance := radius / tan(deg_to_rad(camera.fov * 0.5)) * 1.15
	camera.position = focus + Vector3(0.0, 0.0, distance)
	camera.look_at(focus, Vector3.UP)

	# Deixa a pose de Idle assentar antes de congelar o render.
	_render_frames = 8
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS

func _model_bounds(root: Node) -> AABB:
	var result := AABB()
	var first := true
	var stack: Array = [root]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
			var mesh_instance := node as MeshInstance3D
			var box: AABB = mesh_instance.global_transform * mesh_instance.get_aabb()
			if first:
				result = box
				first = false
			else:
				result = result.merge(box)
		for child in node.get_children():
			stack.append(child)
	return result

func _find_anim(node: Node) -> AnimationPlayer:
	if node is AnimationPlayer:
		return node as AnimationPlayer
	for child in node.get_children():
		var found := _find_anim(child)
		if found != null:
			return found
	return null

# --- Vitais ------------------------------------------------------------------

func set_vitals(current_health: float, max_health: float,
		current_mana: float, max_mana: float, instant: bool = false) -> void:
	_target_health = clampf(current_health / max_health, 0.0, 1.0) if max_health > 0.0 else 0.0
	_target_mana = clampf(current_mana / max_mana, 0.0, 1.0) if max_mana > 0.0 else 0.0
	if instant:
		_shown_health = _target_health
		_shown_mana = _target_mana
		queue_redraw()

func set_posture(current: float, maximum: float, instant: bool = false) -> void:
	_target_posture = clampf(current / maximum, 0.0, 1.0) if maximum > 0.0 else 0.0
	if instant:
		_shown_posture = _target_posture
		queue_redraw()

func flash(color: Color) -> void:
	_flash = 1.0
	_flash_color = color
	queue_redraw()

func _process(delta: float) -> void:
	if _render_frames > 0:
		_render_frames -= 1
		if _render_frames == 0:
			_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE

	var changed := false
	if absf(_shown_health - _target_health) > 0.001:
		_shown_health = lerpf(_shown_health, _target_health, clampf(delta * 8.0, 0.0, 1.0))
		changed = true
	if absf(_shown_mana - _target_mana) > 0.001:
		_shown_mana = lerpf(_shown_mana, _target_mana, clampf(delta * 10.0, 0.0, 1.0))
		changed = true
	if absf(_shown_posture - _target_posture) > 0.001:
		_shown_posture = lerpf(_shown_posture, _target_posture, clampf(delta * 10.0, 0.0, 1.0))
		changed = true
	if _flash > 0.0:
		_flash = maxf(_flash - delta * 2.2, 0.0)
		changed = true
	if changed:
		queue_redraw()

# --- Desenho dos anéis -------------------------------------------------------

func _draw() -> void:
	var center := size * 0.5
	var scale_factor := minf(size.x, size.y) / 132.0
	var ring_radius := HEALTH_RADIUS * scale_factor
	var posture_radius := POSTURE_RADIUS * scale_factor
	var decor_radius := DECOR_RADIUS * scale_factor
	var width := 6.0 * scale_factor
	var posture_width := 2.0 * scale_factor

	# Fundo circular do retrato.
	draw_circle(center, decor_radius, Color(0.02, 0.03, 0.055, 0.95))

	# Duas metades do contorno: vida à esquerda, mana à direita, subindo da base.
	var bottom := PI * 0.5
	var top := PI * 1.5
	var life_start := bottom + ARC_GAP
	var life_end := top - ARC_GAP
	var mana_start := bottom - ARC_GAP
	var mana_end := -PI * 0.5 + ARC_GAP

	# Trilhos vazios das duas metades.
	draw_arc(center, ring_radius, life_start, life_end, 48, Color(HEALTH_COLOR, 0.15), width, true)
	draw_arc(center, ring_radius, mana_start, mana_end, 48, Color(MANA_COLOR, 0.15), width, true)

	# Preenchimento proporcional (a leitura é só visual, sem números).
	draw_arc(center, ring_radius, life_start, lerpf(life_start, life_end, _shown_health), 48,
		HEALTH_COLOR, width, true)
	draw_arc(center, ring_radius, mana_start, lerpf(mana_start, mana_end, _shown_mana), 48,
		MANA_COLOR, width, true)

	# Postura: arco interno dourado fino.
	draw_arc(center, posture_radius, 0.0, TAU, 56, Color(GOLD, 0.12), posture_width, true)
	draw_arc(center, posture_radius, -PI * 0.5, -PI * 0.5 + TAU * _shown_posture, 56,
		Color(GOLD, 0.75), posture_width, true)

	# Moldura decorativa dourada.
	draw_arc(center, decor_radius, 0.0, TAU, 72, Color(GOLD, 0.55), 1.2 * scale_factor, true)

	# Flash de dano/mana.
	if _flash > 0.0:
		draw_arc(center, ring_radius + 2.0 * scale_factor, life_start, life_end, 48,
			Color(_flash_color, _flash * 0.7), 2.0 * scale_factor, true)
