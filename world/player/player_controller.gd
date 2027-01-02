class_name PlayerController
extends CharacterBody3D
## Jogador em 3ª pessoa com locomoção por velocidade, salto em fases,
## coyote time, buffer de salto e teletransporte (blink) com partículas.
## Usa as animações universais (UAL1/UAL2) já embutidas nos personagens.

@export var walk_speed := 5.8
@export var jog_speed := 9.3
@export var run_speed := 14.7
@export var jump_velocity := 6.2
## Gravidade extra no ar: salto e queda mais rápidos e altos menos.
@export var air_gravity_scale := 1.6
@export var acceleration := 38.0
@export var air_acceleration := 14.0
@export var mouse_sensitivity := 0.003
@export var camera_distance := 6.5
@export var blink_distance := 3.0
@export var blink_cooldown := 0.5
## Correção de orientação do modelo (glTF exporta olhando +Z; Godot usa -Z).
@export var model_yaw_offset := PI

const SpellVFX := preload("res://world/vfx/spell_vfx.gd")
const MountRigScript := preload("res://world/player/mount_system.gd")

signal mount_status_changed(message: String)

var _yaw := 0.0
var _pitch := -0.58
var _captured := false
var _spring: SpringArm3D
var _cam: Camera3D
var _anim: AnimationPlayer
var _model_node: Node3D
var _model_rest_scale := Vector3.ONE
var _mount_rig
var mounted := false
var wagon_attached := false
var active_mount_species: String = "cavalo"
var _griffin_fly_fuel: float = 3.6
var sailing := false
var in_interior := false
var speed_buff_mult := 1.0
var _shake_time := 0.0
var _shake_intensity := 0.0
var _gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity", 9.8)
var _coyote := 0.0
var _jump_buffer := 0.0
var _jump_start := 0.0
var _blink_cd := 0.0
var _landing := 0.0
var _air_time := 0.0
var _was_on_floor := true
var _swimming := false
var _water_level := -INF
var _magma_tick := 0.0
var _bog_tick := 0.0
var _in_bog := false
## Trava breve de animação para golpes/troca de arma não serem sobrescritos
## pelo ciclo de locomoção em _animate().
var _action_lock := 0.0
## Última direção de movimento (usada pelo mapa-múndi).
var facing_dir := Vector3.ZERO
## Mapa do mundo (fornecido pelo WorldRoot) para detectar água.
var world_map: WorldMap
## Alvo travado pelo combate (opcional). Quando válido, a câmera e o
## personagem se orientam para ele sem obrigar o jogador a mirar no mouse.
var lock_target: Node3D
## Multiplicador de velocidade aplicado pelo combate (bloqueio, status etc.).
var combat_speed_multiplier := 1.0

static var _soft_tex: Texture2D

func _ready() -> void:
	add_to_group("player")
	collision_layer |= CombatLayers.PLAYER_BODY
	floor_snap_length = 1.0
	floor_max_angle = deg_to_rad(50.0)
	floor_stop_on_slope = false
	floor_constant_speed = true
	_spring = SpringArm3D.new()
	# A câmera não herda a rotação do corpo: WASD não gira a visão.
	_spring.top_level = true
	_spring.spring_length = camera_distance
	_spring.collision_mask = 1
	# Esfera compacta + margem equilibrada evita atravessar o chão sem travar a câmera ao olhar para cima.
	var cam_shape := SphereShape3D.new()
	cam_shape.radius = 0.22
	_spring.shape = cam_shape
	_spring.margin = 0.14
	_spring.add_excluded_object(get_rid())
	add_child(_spring)
	_cam = Camera3D.new()
	_cam.near = 0.12
	_cam.far = 9500.0
	_cam.current = true
	_spring.add_child(_cam)
	_spring.rotation = Vector3(_pitch, _yaw, 0.0)
	_spring.global_position = global_position + Vector3(0, 1.6, 0)
	_anim = _find_anim(self)
	_model_node = get_node_or_null("Modelo") as Node3D
	if _model_node != null:
		_model_rest_scale = _model_node.scale
	if _anim and _anim.has_animation("UAL1/Idle"):
		_anim.play("UAL1/Idle")

## Inicializa o cavalo e a carroça engatável depois que world_map é atribuído.
func setup_mount() -> void:
	if _mount_rig != null:
		return
	_mount_rig = MountRigScript.new()
	_mount_rig.name = "Montaria"
	add_child(_mount_rig)
	_mount_rig.setup(world_map)

## Estaciona o cavalo e a carroça fisicamente no mundo (usado no spawn da cidade inicial).
func park_mount_at(world_pos: Vector3, yaw: float, with_wagon: bool = true) -> void:
	if _mount_rig == null:
		setup_mount()
	if _mount_rig != null:
		_mount_rig.park_at(world_pos, yaw, with_wagon)

## Posição global do cavalo estacionado (ou Vector3.INF se estiver montado/oculto).
func get_parked_mount_pos() -> Vector3:
	if _mount_rig != null and not mounted and _mount_rig.parked:
		return _mount_rig.parked_position()
	return Vector3.INF

func apply_horse_theme(theme_id: String) -> void:
	if _mount_rig != null and _mount_rig.has_method("apply_horse_theme"):
		_mount_rig.apply_horse_theme(theme_id)

func set_mount_species(sp_id: String) -> void:
	active_mount_species = sp_id
	if _mount_rig != null and _mount_rig.has_method("set_mount_species"):
		_mount_rig.set_mount_species(sp_id)

func trigger_camera_shake(intensity: float, duration: float = 0.22) -> void:
	_shake_intensity = maxf(_shake_intensity, intensity)
	_shake_time = maxf(_shake_time, duration)

func interact_nearby_mount() -> bool:
	if _mount_rig == null or mounted or not _mount_rig.parked:
		return false
	if _mount_rig.distance_to_parked(global_position) > 8.5:
		return false
	if _swimming:
		mount_status_changed.emit("Saia da água funda para montar")
		return true
	var use_wagon: bool = bool(_mount_rig.parked_with_wagon)
	_mount_from_parked(use_wagon)
	return true

func _mount_from_parked(use_wagon: bool) -> void:
	var ppos: Vector3 = _mount_rig.parked_position()
	var pyaw: float = _mount_rig.parked_yaw()
	global_position = ppos + Vector3(0.0, 0.08, 0.0)
	rotation.y = pyaw
	velocity = Vector3.ZERO
	var msg := "Dirigindo Cavalo com Carroça (%s tirar carroça · %s desmontar)" % [
		Settings.key_label(&"toggle_wagon"), Settings.key_label(&"toggle_mount")
	] if use_wagon else "Montado no Cavalo (%s engatar carroça · %s desmontar)" % [
		Settings.key_label(&"toggle_wagon"), Settings.key_label(&"toggle_mount")
	]
	_set_mount_state(true, use_wagon, msg)

func toggle_mount() -> void:
	if _mount_rig == null:
		setup_mount()
	if mounted:
		_dismount_and_park("Você desmontou — cavalo estacionado ao lado", not _swimming)
	else:
		if _swimming:
			mount_status_changed.emit("Saia da água funda para montar")
			return
		if _mount_rig.parked and _mount_rig.distance_to_parked(global_position) <= 8.5:
			_mount_from_parked(false)
			return
		_set_mount_state(true, false, "Montaria: Cavalo (%s carroça · %s desmontar)" % [
			Settings.key_label(&"toggle_wagon"), Settings.key_label(&"toggle_mount")])

func toggle_wagon() -> void:
	if _mount_rig == null:
		setup_mount()
	if not mounted:
		if _swimming:
			mount_status_changed.emit("Saia da água funda para chamar a carroça")
			return
		if _mount_rig.parked and _mount_rig.distance_to_parked(global_position) <= 8.5:
			_mount_from_parked(true)
			return
		_set_mount_state(true, true, "Cavalo com carroça engatada (%s soltar carroça)" % Settings.key_label(&"toggle_wagon"))
	elif wagon_attached:
		_set_mount_state(true, false, "Carroça guardada — montando apenas o cavalo")
	else:
		_set_mount_state(true, true, "Carroça engatada ao cavalo")

func _dismount_and_park(toast_msg: String, keep_parked: bool) -> void:
	var was_wagon := wagon_attached
	var park_pos := global_position
	var park_yaw := rotation.y
	if _mount_rig != null and _mount_rig.has_method("sample_ground_y"):
		park_pos.y = float(_mount_rig.sample_ground_y(park_pos.x, park_pos.z, park_pos.y, self))
	elif world_map != null:
		park_pos.y = maxf(world_map.get_height(park_pos.x, park_pos.z) + 0.04, park_pos.y - 0.15)
	_set_mount_state(false, false, toast_msg)
	if _mount_rig != null:
		if keep_parked:
			_mount_rig.park_at(park_pos, park_yaw, was_wagon)
			# Desloca o jogador para um lado seguro do cavalo (evita cair da borda de uma ponte).
			var left := Vector3(cos(park_yaw), 0.0, -sin(park_yaw))
			var fwd := Vector3(sin(park_yaw), 0.0, cos(park_yaw))
			var drop_pos := park_pos + left * 1.85
			if _mount_rig.has_method("sample_ground_y"):
				var chosen := false
				for cand in [
					park_pos + left * 1.85,
					park_pos - left * 1.85,
					park_pos + fwd * 1.85,
				]:
					var cy := float(_mount_rig.sample_ground_y(cand.x, cand.z, park_pos.y, self))
					if cy >= park_pos.y - 1.35:
						drop_pos = Vector3(cand.x, cy, cand.z)
						chosen = true
						break
				if not chosen:
					drop_pos = park_pos + fwd * 1.15
			global_position = drop_pos + Vector3(0.0, 0.25, 0.0)
		else:
			_mount_rig.hide_parked()

func _set_mount_state(p_mounted: bool, p_wagon: bool, toast_msg: String) -> void:
	mounted = p_mounted
	wagon_attached = p_mounted and p_wagon
	if _mount_rig != null:
		_mount_rig.set_mounted(mounted, wagon_attached)
	if _model_node != null:
		if mounted:
			_model_node.top_level = true
			if _mount_rig != null:
				var sxf: Transform3D = _mount_rig.seat_global_transform()
				_model_node.global_transform = Transform3D(sxf.basis.scaled_local(_model_rest_scale), sxf.origin)
		else:
			_model_node.top_level = false
			_model_node.position = Vector3.ZERO
			_model_node.rotation = Vector3.ZERO
			_model_node.scale = _model_rest_scale
	if toast_msg != "":
		mount_status_changed.emit(toast_msg)

func _find_anim(node: Node) -> AnimationPlayer:
	if node is AnimationPlayer:
		return node
	for c in node.get_children():
		var a := _find_anim(c)
		if a:
			return a
	return null

func _process(delta: float) -> void:
	# Atualiza montaria e mantém o modelo do jogador assentado na sela ou na carroça.
	if mounted and _mount_rig != null:
		var spd := Vector2(velocity.x, velocity.z).length()
		_mount_rig.update_rig(delta, spd, not is_on_floor(), self)
		if _model_node != null:
			var sxf: Transform3D = _mount_rig.seat_global_transform()
			_model_node.global_transform = Transform3D(sxf.basis.scaled_local(_model_rest_scale), sxf.origin)
	elif _mount_rig != null and _mount_rig.parked:
		_mount_rig.update_parked(delta)
	# Como a câmera é independente (top_level), acompanha a posição do corpo
	# sem herdar sua rotação, com suavização para não tremer.
	if _spring != null:
		var want_len := camera_distance
		var pivot_h := 1.6
		if sailing:
			want_len = 11.8
			pivot_h = 2.8
		elif mounted:
			want_len = 10.6 if wagon_attached else 8.4
			pivot_h = 2.35 if wagon_attached else 2.15
		# Ao olhar para cima, eleva o pivô suavemente e abre leve deslocamento sobre o ombro
		# para enxergar o céu, torres e copas das árvores sem o corpo do personagem bloquear a visão.
		var up_t := clampf(_pitch / 1.15, 0.0, 1.0)
		var up_smooth := up_t * up_t * (3.0 - 2.0 * up_t)
		pivot_h += up_smooth * (0.30 if (mounted or sailing) else 0.42)
		_spring.spring_length = lerpf(_spring.spring_length, want_len, clampf(delta * 6.0, 0.0, 1.0))
		var desired := global_position + Vector3(0.0, pivot_h, 0.0)
		if not mounted and not sailing and up_smooth > 0.001:
			desired += _spring.global_transform.basis.x * (up_smooth * 0.40)
		if _shake_time > 0.0:
			_shake_time = maxf(_shake_time - delta, 0.0)
			var amp := _shake_intensity * minf(_shake_time * 5.0, 1.0)
			desired += Vector3(randf_range(-amp, amp), randf_range(-amp, amp), randf_range(-amp, amp))
			if _shake_time <= 0.0:
				_shake_intensity = 0.0
		_spring.global_position = _spring.global_position.lerp(desired, clampf(delta * 24.0, 0.0, 1.0))
		if not in_interior:
			_clamp_camera_above_ground()
		elif _cam != null:
			_cam.position = Vector3(0.0, 0.0, _spring.get_hit_length())
	if _cam != null:
		var speed := Vector2(velocity.x, velocity.z).length()
		var max_ref := 19.0 if mounted else maxf(run_speed, 1.0)
		var target_fov: float = float(Settings.camera_fov) + clampf(speed / max_ref, 0.0, 1.0) * 8.0
		_cam.fov = lerpf(_cam.fov, target_fov, clampf(delta * 6.0, 0.0, 1.0))

## Rede de segurança contra câmera subterrânea em encostas e ângulos olhando para cima:
## aproxima a câmera ao longo do braço quando o terreno sobe atrás do jogador.
func _clamp_camera_above_ground() -> void:
	if _spring == null or _cam == null or world_map == null:
		return
	var arm_len := _spring.get_hit_length()
	var back_dir := _spring.global_transform.basis.z
	var pivot := _spring.global_position
	var cam_pos := pivot + back_dir * arm_len
	var ground_y := _max_ground_near(cam_pos.x, cam_pos.z)
	var min_y := ground_y + 0.36
	if cam_pos.y < min_y:
		# Se o braço aponta para baixo (olhando para cima), encurta o braço suavemente acima do solo.
		if back_dir.y < -0.05 and pivot.y > min_y:
			var min_len := minf(0.45, arm_len)
			var safe_len := clampf((min_y - pivot.y) / back_dir.y, min_len, arm_len)
			cam_pos = pivot + back_dir * safe_len
			var g2 := _max_ground_near(cam_pos.x, cam_pos.z)
			if cam_pos.y < g2 + 0.32:
				cam_pos.y = g2 + 0.32
		else:
			cam_pos.y = min_y
		_cam.global_position = cam_pos
	else:
		_cam.position = Vector3(0.0, 0.0, arm_len)

func _max_ground_near(x: float, z: float) -> float:
	var h := world_map.get_height(x, z)
	h = maxf(h, world_map.get_height(x + 0.45, z))
	h = maxf(h, world_map.get_height(x - 0.45, z))
	h = maxf(h, world_map.get_height(x, z + 0.45))
	h = maxf(h, world_map.get_height(x, z - 0.45))
	if WorldSeasons.is_frozen_lake_at(x, z, world_map):
		h = maxf(h, WorldSeasons.global_lake_level + 0.12)
	return h

func _is_ui_blocking() -> bool:
	var vp := get_viewport()
	if vp != null and vp.gui_get_focus_owner() is LineEdit:
		return true
	if is_inside_tree():
		for node in get_tree().get_nodes_in_group("modal_ui"):
			if node.has_method("is_open") and bool(node.call("is_open")):
				return true
	return false

func _unhandled_input(event: InputEvent) -> void:
	if _is_ui_blocking():
		if _captured:
			_captured = false
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		_captured = event.pressed
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if _captured else Input.MOUSE_MODE_VISIBLE
	elif event is InputEventMouseMotion and _captured:
		_yaw -= event.relative.x * Settings.mouse_sensitivity
		_pitch = clampf(_pitch - event.relative.y * Settings.mouse_sensitivity, -1.30, 1.32)
		_spring.rotation = Vector3(_pitch, _yaw, 0.0)
	elif event is InputEventKey and (event as InputEventKey).pressed and not (event as InputEventKey).echo:
		if (event as InputEventKey).keycode == KEY_E:
			if not sailing and interact_nearby_mount():
				get_viewport().set_input_as_handled()
		elif event.is_action_pressed("toggle_mount"):
			if not sailing and not in_interior:
				toggle_mount()
			get_viewport().set_input_as_handled()
		elif event.is_action_pressed("toggle_wagon"):
			if not sailing and not in_interior:
				toggle_wagon()
			get_viewport().set_input_as_handled()

func _physics_process(delta: float) -> void:
	# Temporizadores.
	if is_on_floor():
		_coyote = 0.12
		_air_time = 0.0
	else:
		_coyote = maxf(_coyote - delta, 0.0)
		_air_time += delta
	if Input.is_action_pressed("jump"):
		_jump_buffer = 0.14
	else:
		_jump_buffer = maxf(_jump_buffer - delta, 0.0)
	_landing = maxf(_landing - delta, 0.0)
	_jump_start = maxf(_jump_start - delta, 0.0)
	_blink_cd = maxf(_blink_cd - delta, 0.0)
	_action_lock = maxf(_action_lock - delta, 0.0)
	_update_target_lock(delta)
	_swimming = _in_water()
	if _swimming and mounted:
		_dismount_and_park("Desmontado ao entrar em água funda", false)
	if _swimming:
		# Flutua na superfície; sobe ao segurar Espaço. O alvo é proporcional
		# à distância, então nunca afunda no leito.
		var want_y := _water_level - 0.25
		if Input.is_action_pressed("jump"):
			want_y = _water_level + 0.15
		velocity.y = clampf((want_y - global_position.y) * 3.0, -2.0, 4.0)
		_jump_buffer = 0.0
	elif not is_on_floor():
		if mounted and not wagon_attached and active_mount_species == "grifo" and Input.is_action_pressed("jump"):
			if _griffin_fly_fuel > 0.0:
				_griffin_fly_fuel = maxf(_griffin_fly_fuel - delta, 0.0)
				velocity.y = move_toward(velocity.y, 4.8, 22.0 * delta)
			else:
				velocity.y = maxf(velocity.y - _gravity * 0.25 * delta, -2.6)
		else:
			velocity.y -= _gravity * air_gravity_scale * delta
			# Jump cut: soltar o Espaço encurta o salto com gravidade extra.
			if velocity.y > 0.0 and not Input.is_action_pressed("jump"):
				velocity.y -= _gravity * 1.2 * delta
	elif not _was_on_floor and velocity.y < -5.0 and not _swimming:
		_landing = 0.16
	if is_on_floor():
		_griffin_fly_fuel = minf(_griffin_fly_fuel + delta * 1.6, 3.6)
	_was_on_floor = is_on_floor()

	# Teletransporte (dash): desativado enquanto conduz a carroça.
	if _blink_cd <= 0.0 and not wagon_attached and Input.is_action_pressed("blink"):
		var bd := _input_dir()
		if bd.length_squared() > 0.05:
			_blink(bd)
			_blink_cd = blink_cooldown
			return

	# Salto com coyote time + buffer (bloqueado na água e puxando a carroça).
	if _jump_buffer > 0.0 and _coyote > 0.0 and not _swimming and not wagon_attached:
		var m_jump := 10.6 if (mounted and active_mount_species == "grifo") else (8.6 if (mounted and active_mount_species == "lobo") else 7.4)
		velocity.y = m_jump if mounted else jump_velocity
		_jump_buffer = 0.0
		_coyote = 0.0
		_jump_start = 0.22

	var dir := _input_dir()
	var speed_target := walk_speed
	var running := Input.is_action_pressed("sprint")
	if mounted:
		if wagon_attached:
			speed_target = 14.5 if running else (11.0 if Input.is_action_pressed("jog") else 8.2)
		else:
			speed_target = 19.0 if running else (13.8 if Input.is_action_pressed("jog") else 9.8)
			if active_mount_species == "lobo":
				speed_target *= 1.32
			elif active_mount_species == "grifo" and not is_on_floor():
				speed_target *= 1.18
	else:
		if running:
			speed_target = run_speed
		elif Input.is_action_pressed("jog"):
			speed_target = jog_speed
	speed_target *= clampf(combat_speed_multiplier, 0.1, 2.0) * clampf(speed_buff_mult, 0.5, 1.8) * WorldCooking.speed_mult()
	if _in_bog:
		speed_target *= 0.62
	if _swimming:
		speed_target = minf(speed_target, 4.0)
	var accel := (22.0 if mounted else acceleration) if is_on_floor() else air_acceleration
	var planar := Vector2(velocity.x, velocity.z)
	var moving := dir.length_squared() > 0.01
	if moving and planar.length() > 1.0 and not mounted:
		# Inversão de tecla: troca o sentido na hora, sem pausa no meio.
		if planar.normalized().dot(Vector2(dir.x, dir.z)) < -0.3:
			var magnitude := maxf(planar.length(), walk_speed)
			velocity.x = dir.x * magnitude
			velocity.z = dir.z * magnitude
	velocity.x = move_toward(velocity.x, dir.x * speed_target, accel * delta)
	velocity.z = move_toward(velocity.z, dir.z * speed_target, accel * delta)
	if moving:
		facing_dir = dir
		# Giro suave na montaria/carroça para curvas naturais; rápido a pé.
		var target_yaw := atan2(dir.x, dir.z) + PI + model_yaw_offset
		var turn_rate := (5.5 if wagon_attached else 9.5) if mounted else 36.0
		rotation.y = lerp_angle(rotation.y, target_yaw, clampf(delta * turn_rate, 0.0, 1.0))
	move_and_slide()
	# Dentro da água: nunca atravessa o leito/chão.
	if _swimming and world_map != null:
		var bed := world_map.get_height(global_position.x, global_position.z)
		if global_position.y < bed + 0.25:
			global_position.y = bed + 0.25
			velocity.y = maxf(velocity.y, 0.0)
	# No chão, zera a velocidade vertical residual: evita tremer ao correr.
	if is_on_floor() and not _swimming:
		velocity.y = 0.0
	# Rede de segurança contra queda sob chunks ainda em carregamento (desativada em interiores/masmorras).
	if world_map != null and not in_interior:
		var terrain_h := world_map.get_height(global_position.x, global_position.z)
		if global_position.y < terrain_h - 3.5:
			global_position.y = terrain_h + 1.2
			velocity.y = 0.0
		# Risco ambiental do Rio de Magma: repulsão e dano de fogo periódico (Lagarto de Magma é imune!).
		_magma_tick = maxf(_magma_tick - delta, 0.0)
		var magma_y := world_map.get_magma_level(global_position.x, global_position.z)
		var lava_immune := mounted and active_mount_species == "lagarto"
		if magma_y != -INF and global_position.y < magma_y + 0.6 and not lava_immune:
			velocity.y = maxf(velocity.y, 4.8)
			if _magma_tick <= 0.0:
				_magma_tick = 0.75
				var f := get_node_or_null("Fighter") as Fighter
				if f != null and not f.dead:
					f.take_damage({
						"dano": 12.0,
						"elemento": "fogo",
						"origem": "ambiente:magma",
						"status": [{"id": "queimadura", "duracao": 3.0, "chance": 0.6}],
					})
		# Risco ambiental do Pântano Orc: atoleiros tóxicos causam lentidão e veneno.
		_bog_tick = maxf(_bog_tick - delta, 0.0)
		_in_bog = world_map.is_in_toxic_bog(global_position.x, global_position.z) and not _swimming
		if _in_bog and _bog_tick <= 0.0:
			_bog_tick = 1.15
			var fb := get_node_or_null("Fighter") as Fighter
			if fb != null and not fb.dead:
				fb.take_damage({
					"dano": 7.0,
					"elemento": "veneno",
					"origem": "ambiente:pantano_toxico",
					"status": [{"id": "veneno", "duracao": 4.0, "chance": 0.85}],
				})
	_animate(moving)

## Está dentro de água (oceano, lago ou rio)?
## Estado estável na superfície (sem piscar entre nadar/pular) e só onde
## existe profundidade real.
func _in_water() -> bool:
	_water_level = -INF
	if world_map == null or in_interior:
		return false
	if WorldSeasons.is_frozen_lake_at(global_position.x, global_position.z, world_map):
		return false
	_water_level = world_map.get_water_level(global_position.x, global_position.z)
	if _water_level == -INF:
		return false
	var ground := world_map.get_height(global_position.x, global_position.z)
	if ground >= _water_level - 0.2:
		return false
	return global_position.y < _water_level + 0.2

## --- Combate ----------------------------------------------------------------

## Direção de mira: alvo travado ou frente da câmera.
func aim_direction() -> Vector3:
	if lock_target != null and is_instance_valid(lock_target):
		var to := lock_target.global_position - global_position
		to.y = 0.0
		if to.length_squared() > 0.001:
			return to.normalized()
	return Vector3(-sin(_yaw), 0.0, -cos(_yaw)).normalized()

func set_target_lock(target: Node3D) -> void:
	lock_target = target

func clear_target_lock() -> void:
	lock_target = null

func _update_target_lock(delta: float) -> void:
	if lock_target == null:
		return
	if not is_instance_valid(lock_target):
		lock_target = null
		return
	var to := lock_target.global_position - global_position
	to.y = 0.0
	if to.length_squared() < 0.01:
		return
	var desired_yaw := atan2(-to.x, -to.z)
	_yaw = lerp_angle(_yaw, desired_yaw, clampf(delta * 8.0, 0.0, 1.0))
	_spring.rotation.y = _yaw

## Gira o corpo para a direção do golpe sem depender do mouse.
func face_direction(direction: Vector3) -> void:
	var dir := Vector3(direction.x, 0.0, direction.z)
	if dir.length_squared() < 0.001:
		return
	dir = dir.normalized()
	facing_dir = dir
	rotation.y = atan2(dir.x, dir.z) + PI + model_yaw_offset

func set_combat_speed_multiplier(value: float) -> void:
	combat_speed_multiplier = clampf(value, 0.1, 2.0)

## Toca uma animação UAL curta (ataque, guardar/sacar) sem o ciclo de
## locomoção sobrescrevê-la. Aceita o nome com ou sem o prefixo UAL1/UAL2.
func play_oneshot_animation(animation_name: String, duration := 0.30) -> bool:
	if _anim == null:
		return false
	var full := animation_name
	if not _anim.has_animation(full):
		for prefix in ["UAL1/", "UAL2/"]:
			if _anim.has_animation(prefix + animation_name):
				full = prefix + animation_name
				break
	if not _anim.has_animation(full):
		return false
	_action_lock = maxf(duration, 0.05)
	_anim.play(full, 0.08)
	return true

## Reação curta ao receber golpe de inimigo (sem interromper ataques, montaria ou nado).
func play_hit_reaction() -> void:
	if mounted or _swimming or sailing or _action_lock > 0.0:
		return
	play_oneshot_animation("Hit_Chest", 0.22)

## Esquiva direcional com i-frames (o Fighter controla a invulnerabilidade).
func combat_dash(direction: Vector3, distance := 4.0) -> void:
	_blink(direction, distance)

func _input_dir() -> Vector3:
	var input := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	return Vector3(input.x, 0.0, input.y).rotated(Vector3.UP, _yaw).normalized()

## Teleporta para alguns metros à frente, respeitando paredes e terreno.
## distance < 0 usa o alcance padrão do blink.
func _blink(dir: Vector3, distance := -1.0) -> void:
	var from := global_position
	var travel := blink_distance if distance < 0.0 else distance
	var target := from + dir * travel
	var space := get_world_3d().direct_space_state
	var exclude: Array[RID] = [get_rid()]
	# Multi-raio (pés, tronco e ombros) com hit_from_inside impede atravessar troncos/raízes/paredes.
	var side := dir.cross(Vector3.UP)
	if side.length_squared() > 0.0001:
		side = side.normalized()
	else:
		side = Vector3.RIGHT
	var best_t := travel
	var hit_wall := false
	for probe_off in [
		Vector3(0.0, 0.55, 0.0),
		Vector3(0.0, 1.25, 0.0),
		side * 0.32 + Vector3(0.0, 1.05, 0.0),
		-side * 0.32 + Vector3(0.0, 1.05, 0.0),
	]:
		var ray_from: Vector3 = from + probe_off
		var ray_to: Vector3 = target + probe_off
		var q := PhysicsRayQueryParameters3D.create(ray_from, ray_to, CombatLayers.WORLD, exclude)
		q.hit_from_inside = true
		var hit := space.intersect_ray(q)
		if not hit.is_empty():
			var d_hit := ray_from.distance_to(hit["position"] as Vector3)
			if d_hit < best_t:
				best_t = d_hit
				hit_wall = true
	if hit_wall:
		target = from + dir * maxf(best_t - 0.65, 0.0)
	var down := PhysicsRayQueryParameters3D.create(target + Vector3(0, 60, 0), target + Vector3(0, -60, 0), CombatLayers.WORLD, exclude)
	var floor_hit := space.intersect_ray(down)
	if not floor_hit.is_empty():
		target.y = (floor_hit["position"] as Vector3).y + 0.2
	_spawn_blink_burst(from + Vector3(0, 1.0, 0))
	var world := get_parent() as Node3D
	if world == null:
		world = self
	SpellVFX.ground_rune(world, from + Vector3(0, 0.08, 0), "magic_circle", Color(0.5, 0.7, 1.0, 0.85), 1.2, 0.45)
	SpellVFX.glow_sprite(world, from + Vector3(0, 1.0, 0), "glow", Color(0.45, 0.65, 1.0, 0.9), 1.4, 0.3, 1.0)
	SpellVFX.sparkle_burst(world, from + Vector3(0, 1.0, 0), Color(0.6, 0.8, 1.0), 16, "star")
	# Preserva o embalo (corrida) atravessando o teletransporte: sem pausa.
	var planar_speed := Vector2(velocity.x, velocity.z).length()
	global_position = target
	if planar_speed > 0.1:
		velocity.x = dir.x * planar_speed
		velocity.z = dir.z * planar_speed
	_spawn_blink_burst(target + Vector3(0, 1.0, 0))
	SpellVFX.ground_rune(world, target + Vector3(0, 0.08, 0), "rune_ring", Color(0.7, 0.85, 1.0, 0.95), 0.9, 0.4)
	SpellVFX.glow_sprite(world, target + Vector3(0, 1.0, 0), "heal_glow", Color(0.6, 0.8, 1.0, 0.9), 1.1, 0.28, 0.6)
	_spawn_ribbons(from + Vector3(0, 1.0, 0), target + Vector3(0, 1.0, 0))

## Fitas brancas: tiras finas que ligam origem e destino e se dissolvem.
func _spawn_ribbons(from: Vector3, to: Vector3) -> void:
	var side := (to - from).cross(Vector3.UP).normalized()
	if side.length_squared() < 0.01:
		side = Vector3.RIGHT
	for k in 5:
		var offset: Vector3 = side * (k - 2) * 0.18 + Vector3(0, (k % 2) * 0.18, 0)
		_spawn_ribbon(from + offset, to + offset, k)
	_spawn_ring(to)
	_spawn_path_orbs(from, to)

func _vfx_parent() -> Node3D:
	var p := get_parent() as Node3D
	return p if p != null else self

func _spawn_ribbon(from: Vector3, to: Vector3, variant: int) -> void:
	var segments := 14
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	var side := (to - from).cross(Vector3.UP).normalized()
	if side.length_squared() < 0.01:
		side = Vector3.RIGHT
	for i in segments + 1:
		var t := float(i) / float(segments)
		var p := from.lerp(to, t) + Vector3(0, sin(t * PI) * (0.5 + float(variant) * 0.12), 0)
		var w := lerpf(0.34, 0.03, t)
		st.set_color(Color(1, 1, 1, 1.0 - t * 0.4))
		st.add_vertex(p - side * w)
		st.add_vertex(p + side * w)
	var mesh := st.commit()
	var mat := _additive_light_material(Color(1, 1, 1, 1.0))
	mat.vertex_color_use_as_albedo = true
	mat.emission_energy_multiplier = 4.0
	var mi := MeshInstance3D.new()
	mi.top_level = true
	mi.mesh = mesh
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_vfx_parent().add_child(mi)
	var tween := mi.create_tween()
	tween.set_parallel(true)
	tween.tween_property(mat, "albedo_color:a", 0.0, 0.45)
	tween.tween_property(mat, "emission_energy_multiplier", 0.0, 0.45)
	tween.chain().tween_callback(mi.queue_free)

## Anel de choque que se expande no ponto de chegada.
func _spawn_ring(at: Vector3) -> void:
	var segments := 28
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for i in segments + 1:
		var a := TAU * float(i) / float(segments)
		var radial := Vector3(cos(a), 0, sin(a))
		st.add_vertex(radial * 0.55)
		st.add_vertex(radial * 0.82)
	var mi := MeshInstance3D.new()
	mi.top_level = true
	mi.mesh = st.commit()
	var mat := _additive_light_material(Color(0.75, 0.9, 1.0, 0.95))
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_vfx_parent().add_child(mi)
	mi.global_position = at - Vector3(0, 0.9, 0)
	var tween := mi.create_tween()
	tween.set_parallel(true)
	tween.tween_property(mi, "scale", Vector3(3.4, 1.0, 3.4), 0.35)
	tween.tween_property(mat, "albedo_color:a", 0.0, 0.35)
	tween.tween_property(mat, "emission_energy_multiplier", 0.0, 0.35)
	tween.chain().tween_callback(mi.queue_free)

## Orbes de luz ao longo do caminho percorrido.
func _spawn_path_orbs(from: Vector3, to: Vector3) -> void:
	for i in 3:
		var t := float(i + 1) / 4.0
		var orb := MeshInstance3D.new()
		orb.top_level = true
		var sphere := SphereMesh.new()
		sphere.radius = 0.11
		sphere.height = 0.22
		orb.mesh = sphere
		var mat := _additive_light_material(Color(0.8, 0.92, 1.0, 1.0))
		orb.material_override = mat
		orb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_vfx_parent().add_child(orb)
		orb.global_position = from.lerp(to, t)
		var tween := orb.create_tween()
		tween.set_parallel(true)
		tween.tween_property(orb, "scale", Vector3.ZERO, 0.3)
		tween.tween_property(mat, "albedo_color:a", 0.0, 0.3)
		tween.chain().tween_callback(orb.queue_free)

func _additive_light_material(color: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.albedo_color = color
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = 3.0
	return mat

## Explosão mínima de magia preta-azulada nas duas pontas do teletransporte.
func _spawn_blink_burst(at: Vector3) -> void:
	var p := GPUParticles3D.new()
	p.amount = maxi(6, int(44 * Graphics.particle_scale))
	p.lifetime = 0.6
	p.one_shot = true
	p.explosiveness = 1.0
	p.local_coords = false
	var mat := ParticleProcessMaterial.new()
	mat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	mat.emission_sphere_radius = 0.5
	mat.direction = Vector3(0, 1, 0)
	mat.spread = 180.0
	mat.initial_velocity_min = 1.8
	mat.initial_velocity_max = 5.5
	mat.gravity = Vector3(0, 1.2, 0)
	mat.scale_min = 0.15
	mat.scale_max = 0.45
	mat.color = Color(0.35, 0.55, 1.0)
	var ramp := Gradient.new()
	ramp.set_color(0, Color(0.04, 0.05, 0.20, 1.0))
	ramp.set_color(1, Color(0.55, 0.78, 1.0, 0.0))
	var ramp_tex := GradientTexture1D.new()
	ramp_tex.gradient = ramp
	mat.color_ramp = ramp_tex
	var quad := QuadMesh.new()
	quad.size = Vector2(0.5, 0.5)
	var sm := StandardMaterial3D.new()
	sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sm.vertex_color_use_as_albedo = true
	sm.albedo_texture = _soft_particle_texture()
	sm.emission_enabled = true
	sm.emission = Color(0.15, 0.35, 1.0)
	sm.emission_energy_multiplier = 4.0
	quad.material = sm
	p.process_material = mat
	p.draw_pass_1 = quad
	p.top_level = true
	_vfx_parent().add_child(p)
	p.global_position = at
	p.emitting = true
	get_tree().create_timer(1.2).timeout.connect(p.queue_free)

static func _soft_particle_texture() -> Texture2D:
	if _soft_tex != null:
		return _soft_tex
	var img := Image.create(32, 32, false, Image.FORMAT_RGBA8)
	for y in 32:
		for x in 32:
			var d := Vector2(x - 15.5, y - 15.5).length() / 16.0
			var a := clampf(1.0 - d, 0.0, 1.0)
			img.set_pixel(x, y, Color(1, 1, 1, a * a))
	_soft_tex = ImageTexture.create_from_image(img)
	return _soft_tex

func _animate(moving: bool) -> void:
	if _anim == null:
		return
	if _action_lock > 0.0:
		return
	var speed := Vector2(velocity.x, velocity.z).length()
	var wanted := "UAL1/Idle"
	if mounted:
		wanted = "UAL1/Sitting_Idle" if _anim.has_animation("UAL1/Sitting_Idle") else "UAL1/Idle"
	elif _swimming:
		wanted = "UAL1/Swim_Fwd" if (speed > 0.4 or moving) else "UAL1/Swim_Idle"
	elif _landing > 0.0:
		wanted = "UAL1/Jump_Land"
	elif not is_on_floor() and _air_time > 0.12:
		# Fase de impulso fixa evita a troca nervosa entre animações no ar.
		wanted = "UAL1/Jump_Start" if _jump_start > 0.0 else "UAL1/Jump"
	elif speed < 0.25 and not moving:
		wanted = "UAL1/Idle"
	elif speed < 7.0:
		wanted = "UAL1/Walk"
	elif speed < 11.5:
		wanted = "UAL1/Jog_Fwd"
	else:
		wanted = "UAL1/Sprint"
	if _anim.current_animation != wanted and _anim.has_animation(wanted):
		_anim.play(wanted, 0.15)
	# Ajusta a velocidade da animação ao deslocamento real (passada fluida).
	if wanted == "UAL1/Walk":
		_anim.speed_scale = clampf(speed / 3.4, 0.8, 1.8)
	elif wanted == "UAL1/Jog_Fwd":
		_anim.speed_scale = clampf(speed / 6.2, 0.8, 1.8)
	elif wanted == "UAL1/Sprint":
		_anim.speed_scale = clampf(speed / 9.8, 0.9, 1.5)
	else:
		_anim.speed_scale = 1.0
