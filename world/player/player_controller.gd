class_name PlayerController
extends CharacterBody3D
## Jogador em 3ª pessoa com locomoção por velocidade, salto em fases,
## coyote time, buffer de salto e teletransporte (blink) com partículas.
## Usa as animações universais (UAL1/UAL2) já embutidas nos personagens.
##
## O controlador é a única fonte de verdade para posição, velocidade e
## orientação do corpo. A câmera é independente (top_level) mas é atualizada
## no mesmo tick de física do corpo: nada de suavização dupla nem de posições
## calculadas em _process, que é a origem clássica de tremedeira.

@export_group("Velocidades")
@export var walk_speed := 5.8
@export var jog_speed := 9.3
@export var run_speed := 14.7
@export var jump_velocity := 6.2
## Gravidade extra no ar: salto e queda mais rápidos e altos menos.
@export var air_gravity_scale := 1.6

@export_group("Aceleração")
@export var acceleration := 42.0
@export var air_acceleration := 16.0
## Frenagem no chão: rápida o bastante para não deslizar, sem ser um freio
## instantâneo que mate a naturalidade da parada.
@export var ground_deceleration := 62.0
@export var air_deceleration := 6.0
## Usada ao inverter ou virar em ângulo fechado: mata o embalo contrário.
@export var turn_acceleration := 130.0
@export var air_turn_acceleration := 30.0
## Enquanto uma animação de ação (golpe, troca de arma) está tocando.
@export var combat_acceleration := 28.0
@export var combat_deceleration := 38.0
## Esquiva mantém o embalo do dash por um instante, com atrito baixo.
@export var dodge_deceleration := 10.0
## Abaixo disso a velocidade planar residual é zerada.
@export var stop_speed_threshold := 0.12

@export_group("Rotação")
@export var turn_speed := 16.0
@export var air_turn_speed := 9.0
## Tempo em que a direção de um golpe/esquiva manda na orientação.
@export var facing_hold_time := 0.18
@export var facing_turn_speed := 28.0

@export_group("Câmera")
@export var mouse_sensitivity := 0.003
@export var camera_distance := 6.5
@export var camera_height := 1.6
@export var camera_pitch_min := -1.25
@export var camera_pitch_max := 0.15
@export var camera_fov_speed_bonus := 8.0
@export var camera_fov_lerp_speed := 6.0

@export_group("Combate")
@export var blink_distance := 3.0
@export var blink_cooldown := 0.5
## Duração do embalo preservado depois de uma esquiva.
@export var dodge_momentum_time := 0.22
## Correção de orientação do modelo (glTF exporta olhando +Z; Godot usa -Z).
@export var model_yaw_offset := PI
## Combate básico
@export var max_health := 100.0
@export var attack_damage := 18
@export var attack_cooldown := 0.45

var health := 100.0
var level := 1
var xp := 0
var _invuln := 0.0
var _attack_cd := 0.0
var _attack_hit := 0.0
var _attacking := 0.0

const SpellVFX := preload("res://world/vfx/spell_vfx.gd")

var _yaw := 0.0
var _pitch := -0.58
var _captured := false
var _spring: SpringArm3D
var _cam: Camera3D
var _anim: AnimationPlayer
var _gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity", 9.8)
var _coyote := 0.0
var _jump_buffer := 0.0
var _jump_start := 0.0
var _blink_cd := 0.0
var _landing := 0.0
var _air_time := 0.0
var _was_on_floor := true
var _ground_grace := 0.0
var _swimming := false
var _water_level := -INF
## Trava breve de animação para golpes/troca de arma não serem sobrescritos
## pelo ciclo de locomoção em _animate().
var _action_lock := 0.0
## Direção imposta por golpe/esquiva e o tempo em que ela tem prioridade.
var _facing_hold := 0.0
var _facing_target := 0.0
## Mantém o sentido do giro em inversões de 180°, evitando oscilar em ±π.
var _turn_sign := 1.0
## Embalo de esquiva (o dash já teleportou; aqui só se preserva o impulso).
var _dodge_time := 0.0
var _dodge_dir := Vector3.ZERO
## Dash pedido por um evento de input: aplicado no tick de física.
var _pending_dash := false
var _pending_dash_dir := Vector3.ZERO
var _pending_dash_distance := 4.0
var _fighter: Fighter
## Estado de locomoção com histerese (evita piscar entre Walk/Jog/Sprint).
var _locomotion := 0
var _locomotion_time := 1.0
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
	# Contato com o chão: para em rampas, com snap curto e sem ganho/perda
	# artificial de velocidade. floor_stop_on_slope = false fazia o corpo
	# escorregar sozinho em qualquer inclinação.
	floor_snap_length = 0.5
	floor_max_angle = deg_to_rad(50.0)
	floor_stop_on_slope = true
	floor_constant_speed = false
	_spring = SpringArm3D.new()
	# A câmera não herda a rotação do corpo: WASD não gira a visão.
	_spring.top_level = true
	_spring.spring_length = camera_distance
	_spring.collision_mask = 1
	# Garante que o próprio corpo nunca empurra a câmera para dentro dele.
	_spring.add_excluded_object(get_rid())
	add_child(_spring)
	_cam = Camera3D.new()
	_cam.current = true
	_cam.fov = float(Settings.camera_fov)
	_spring.add_child(_cam)
	_anim = _find_anim(self)
	if _anim and _anim.has_animation("UAL1/Idle"):
		_anim.play("UAL1/Idle")
	_update_camera_transform()

func _find_anim(node: Node) -> AnimationPlayer:
	if node is AnimationPlayer:
		return node
	for c in node.get_children():
		var a := _find_anim(c)
		if a:
			return a
	return null

func _process(delta: float) -> void:
	# Só a lente muda em _process (não é transform): a posição/rotação da
	# câmera é responsabilidade exclusiva do tick de física.
	if _cam == null:
		return
	var speed := Vector2(velocity.x, velocity.z).length()
	var target_fov: float = float(Settings.camera_fov) \
		+ clampf(speed / maxf(run_speed, 1.0), 0.0, 1.0) * camera_fov_speed_bonus
	var weight := 1.0 - exp(-camera_fov_lerp_speed * delta)
	_cam.fov = lerpf(_cam.fov, target_fov, weight)

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		_captured = event.pressed
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if _captured else Input.MOUSE_MODE_VISIBLE
	elif event is InputEventMouseMotion and _captured:
		_yaw = wrapf(_yaw - event.relative.x * Settings.mouse_sensitivity, -PI, PI)
		_pitch = clampf(_pitch - event.relative.y * Settings.mouse_sensitivity,
			camera_pitch_min, camera_pitch_max)

func _physics_process(delta: float) -> void:
	_update_timers(delta)
	_update_fighter()
	_update_target_lock(delta)
	_swimming = _in_water()
	var on_floor := is_on_floor()
	# Tolerância curta de "chão": evita a animação piscar entre andar e pular
	# em relevo irregular, sem mascarar um salto real (que zera a tolerância).
	if on_floor:
		_ground_grace = 0.10
	else:
		_ground_grace = maxf(_ground_grace - delta, 0.0)

	# --- Vertical ---------------------------------------------------------
	if _swimming:
		# Flutua na superfície; sobe ao segurar Espaço. O alvo é proporcional
		# à distância, então nunca afunda no leito.
		var want_y := _water_level - 0.25
		if Input.is_action_pressed("jump"):
			want_y = _water_level + 0.15
		velocity.y = clampf((want_y - global_position.y) * 3.0, -2.0, 4.0)
		_jump_buffer = 0.0
	elif not on_floor:
		velocity.y -= _gravity * air_gravity_scale * delta
		# Jump cut: soltar o Espaço encurta o salto com gravidade extra.
		if velocity.y > 0.0 and not Input.is_action_pressed("jump"):
			velocity.y -= _gravity * 1.2 * delta

	# --- Dash pedido por input (aplicado aqui, dentro da física) -----------
	if _pending_dash:
		_consume_pending_dash()

	# --- Teletransporte avulso --------------------------------------------
	if _blink_cd <= 0.0 and Input.is_action_pressed("blink"):
		var bd := _input_dir()
		if bd.length_squared() > 0.05:
			_blink(bd)
			_blink_cd = blink_cooldown
			return

	# --- Salto (coyote time + buffer), bloqueado dentro da água -----------
	if _jump_buffer > 0.0 and _coyote > 0.0 and not _swimming:
		velocity.y = jump_velocity
		_jump_buffer = 0.0
		_coyote = 0.0
		_jump_start = 0.22
		_ground_grace = 0.0
		_was_on_floor = false

	# --- Plano ------------------------------------------------------------
	var dir := _input_dir()
	var moving := dir.length_squared() > 0.0001
	var speed_target := _desired_speed()
	_apply_planar_motion(delta, dir, speed_target, moving)
	_update_facing(delta, dir, moving)
	var descent := velocity.y
	move_and_slide()

	# --- Pós-movimento ----------------------------------------------------
	# Dentro da água: nunca atravessa o leito/chão.
	if _swimming and world_map != null:
		var bed := world_map.get_height(global_position.x, global_position.z)
		if global_position.y < bed + 0.25:
			global_position.y = bed + 0.25
			velocity.y = maxf(velocity.y, 0.0)
	# Só zera a vertical residual quando ela aponta para baixo: zerar depois
	# de um salto cancelava o impulso no primeiro frame.
	if is_on_floor() and not _swimming and velocity.y <= 0.0:
		velocity.y = 0.0
	if is_on_floor() and not _was_on_floor and descent < -4.0:
		_landing = 0.16
	_was_on_floor = is_on_floor()
	_update_camera_transform()
	_animate(delta, moving)

func _update_timers(delta: float) -> void:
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
	# Combate: cooldowns e acerto no meio do golpe.
	_attack_cd = maxf(_attack_cd - delta, 0.0)
	_invuln = maxf(_invuln - delta, 0.0)
	_attacking = maxf(_attacking - delta, 0.0)
	if _attack_hit > 0.0:
		_attack_hit -= delta
		if _attack_hit <= 0.0:
			_deal_attack_damage()
	_action_lock = maxf(_action_lock - delta, 0.0)
	_facing_hold = maxf(_facing_hold - delta, 0.0)
	_dodge_time = maxf(_dodge_time - delta, 0.0)

## O Fighter é criado depois do jogador pelo WorldRoot: busca sob demanda.
func _update_fighter() -> void:
	if _fighter == null or not is_instance_valid(_fighter):
		_fighter = get_node_or_null("Fighter") as Fighter

## Ponte para o sistema central: o dano real nasce na Hitbox do CombatController,
## nunca numa segunda fórmula dentro do controlador de movimento.
func _deal_attack_damage() -> void:
	var controller := get_node_or_null("Combat") as CombatController
	if controller != null:
		controller.use_basic_attack(aim_direction())

func _desired_speed() -> float:
	var target := walk_speed
	if Input.is_action_pressed("sprint"):
		target = run_speed
	elif Input.is_action_pressed("jog"):
		target = jog_speed
	target *= clampf(combat_speed_multiplier, 0.1, 2.0)
	if _swimming:
		target = minf(target, 4.0)
	return target

## Aceleração/frenagem vetorial, independente da taxa de quadros.
func _apply_planar_motion(delta: float, dir: Vector3, speed_target: float, moving: bool) -> void:
	var current := Vector2(velocity.x, velocity.z)
	if _swimming:
		var swim_target := Vector2(dir.x, dir.z) * speed_target
		current = current.move_toward(swim_target, acceleration * 0.7 * delta)
		velocity.x = current.x
		velocity.z = current.y
		return
	if _dodge_time > 0.0:
		# Esquiva: sem esterço, mantendo o embalo do dash com atrito baixo.
		current = current.move_toward(Vector2.ZERO, dodge_deceleration * delta)
		velocity.x = current.x
		velocity.z = current.y
		return
	if not moving:
		var brake := _deceleration_for_state()
		current = current.move_toward(Vector2.ZERO, brake * delta)
		if current.length() < stop_speed_threshold:
			current = Vector2.ZERO
		velocity.x = current.x
		velocity.z = current.y
		return
	var target := Vector2(dir.x, dir.z) * speed_target
	var rate := _acceleration_for_state()
	if current.length() > 0.05 and target.length() > 0.05:
		var dot := current.normalized().dot(target.normalized())
		if dot < -0.5:
			# Inversão: remove na hora a componente que aponta para o lado
			# errado. Não há deslize no sentido antigo, mas a aceleração no
			# novo sentido continua progressiva.
			var desired := target.normalized()
			var along := current.dot(desired)
			if along < 0.0:
				current -= desired * along
			rate = _turn_rate()
		elif dot < 0.85:
			# Curva fechada: mais firme que acelerar reto, sem ser brusco.
			rate = lerpf(rate, _turn_rate(), (0.85 - dot) / 0.85)
	current = current.move_toward(target, rate * delta)
	velocity.x = current.x
	velocity.z = current.y

func _acceleration_for_state() -> float:
	if not is_on_floor():
		return air_acceleration
	if _action_lock > 0.0:
		return combat_acceleration
	return acceleration

func _deceleration_for_state() -> float:
	if not is_on_floor():
		return air_deceleration
	if _action_lock > 0.0:
		return combat_deceleration
	return ground_deceleration

func _turn_rate() -> float:
	return turn_acceleration if is_on_floor() else air_turn_acceleration

## Rotação do corpo centralizada aqui. Prioridade:
## 1. direção imposta por golpe/esquiva (_facing_hold);
## 2. embalo de esquiva;
## 3. direção do input.
func _update_facing(delta: float, dir: Vector3, moving: bool) -> void:
	var target := NAN
	var rate := turn_speed
	if _facing_hold > 0.0:
		target = _facing_target
		rate = facing_turn_speed
	elif _dodge_time > 0.0 and _dodge_dir.length_squared() > 0.0001:
		target = _yaw_for_direction(_dodge_dir)
		rate = facing_turn_speed
	elif moving:
		target = _yaw_for_direction(dir)
		if not is_on_floor():
			rate = air_turn_speed
	if is_nan(target):
		return
	_rotate_toward_yaw(target, rate * delta)

## Ângulo de corpo necessário para o modelo olhar na direção indicada.
func _yaw_for_direction(dir: Vector3) -> float:
	return wrapf(atan2(dir.x, dir.z) + PI + model_yaw_offset, -PI, PI)

## Giro pelo caminho mais curto, com passo máximo por tick e trava de
## estabilidade perto de ±π. Sem isso, lerp_angle oscila em inversões.
func _rotate_toward_yaw(target: float, max_step: float) -> void:
	var diff := wrapf(target - rotation.y, -PI, PI)
	if absf(diff) <= 0.001 or max_step <= 0.0:
		if absf(diff) <= 0.001:
			rotation.y = wrapf(target, -PI, PI)
		return
	if absf(diff) > PI - 0.05:
		diff = (PI - 0.05) * _turn_sign
	else:
		_turn_sign = signf(diff)
	rotation.y = wrapf(rotation.y + clampf(diff, -max_step, max_step), -PI, PI)

## Posição e rotação da câmera no mesmo tick do corpo, sem interpolação
## dupla. O SpringArm cuida apenas da colisão da câmera.
func _update_camera_transform() -> void:
	if _spring == null:
		return
	_spring.global_position = global_position + Vector3(0, camera_height, 0)
	_spring.rotation = Vector3(_pitch, _yaw, 0.0)

## Está dentro de água (oceano, lago ou rio)?
## Estado estável na superfície (sem piscar entre nadar/pular) e só onde
## existe profundidade real.
func _in_water() -> bool:
	_water_level = -INF
	if world_map == null:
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
	var weight := 1.0 - exp(-8.0 * delta)
	_yaw = wrapf(lerp_angle(_yaw, desired_yaw, weight), -PI, PI)

## Orienta o corpo para a direção do golpe sem depender do mouse. A rotação
## é aplicada de forma rápida (mas interpolada) pelo tick de física, e tem
## prioridade sobre o input por um instante para o combate não brigar com o
## controlador de movimento.
func face_direction(direction: Vector3) -> void:
	var dir := Vector3(direction.x, 0.0, direction.z)
	if dir.length_squared() < 0.001:
		return
	dir = dir.normalized()
	facing_dir = dir
	_facing_target = _yaw_for_direction(dir)
	_facing_hold = facing_hold_time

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
	_anim.speed_scale = 1.0
	_anim.play(full, 0.08)
	return true

## Esquiva direcional com i-frames (o Fighter controla a invulnerabilidade).
## O teletransporte é adiado para o próximo tick de física.
func combat_dash(direction: Vector3, distance := 4.0) -> void:
	var dir := Vector3(direction.x, 0.0, direction.z)
	if dir.length_squared() < 0.001:
		dir = aim_direction()
	dir = dir.normalized()
	_pending_dash = true
	_pending_dash_dir = dir
	_pending_dash_distance = distance
	_dodge_dir = dir
	_dodge_time = dodge_momentum_time
	face_direction(dir)

func _consume_pending_dash() -> void:
	_pending_dash = false
	_blink(_pending_dash_dir, _pending_dash_distance)

func _input_dir() -> Vector3:
	var input := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	if input.length_squared() < 0.0001:
		return Vector3.ZERO
	# Preserva a magnitude analógica (limitada a 1) em vez de forçar 1.0:
	# o deadzone do Input.get_vector já filtra o ruído do analógico.
	var dir := Vector3(input.x, 0.0, input.y).rotated(Vector3.UP, _yaw)
	return dir.limit_length(1.0)

## Move o corpo para uma posição absoluta, mantendo a câmera sincronizada.
## Usado por esquivas e habilidades de deslocamento.
func teleport_to(new_position: Vector3) -> void:
	global_position = new_position
	reset_physics_interpolation()
	if _spring != null:
		_spring.reset_physics_interpolation()
	_update_camera_transform()

## Teleporta para alguns metros à frente, respeitando paredes e terreno.
## distance < 0 usa o alcance padrão do blink.
func _blink(dir: Vector3, distance := -1.0) -> void:
	var from := global_position
	var travel := blink_distance if distance < 0.0 else distance
	var target := from + dir * travel
	var space := get_world_3d().direct_space_state
	var exclude: Array[RID] = [get_rid()]
	var q := PhysicsRayQueryParameters3D.create(from + Vector3(0, 1.2, 0), target + Vector3(0, 1.2, 0), 1, exclude)
	var hit := space.intersect_ray(q)
	if not hit.is_empty():
		target = (hit["position"] as Vector3) - dir * 0.8
	var down := PhysicsRayQueryParameters3D.create(target + Vector3(0, 60, 0), target + Vector3(0, -60, 0), 1, exclude)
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
	teleport_to(target)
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

func _spawn_ribbon(from: Vector3, to: Vector3, variant: int) -> void:
	var segments := 14
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	var side := (to - from).cross(Vector3.UP).normalized()
	if side.length_squared() < 0.01:
		side = Vector3.RIGHT
	for i in segments + 1:
		var t := float(i) / segments
		var p := from.lerp(to, t) + Vector3(0, sin(t * PI) * (0.5 + variant * 0.12), 0)
		var w := lerpf(0.34, 0.03, t)
		st.set_color(Color(1, 1, 1, 1.0 - t * 0.4))
		st.add_vertex(p - side * w)
		st.add_vertex(p + side * w)
	var mesh := st.commit()
	var mat := _additive_light_material(Color(1, 1, 1, 1.0))
	mat.vertex_color_use_as_albedo = true
	mat.emission_energy_multiplier = 4.0
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	var tween := create_tween()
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
		var a := TAU * i / segments
		var radial := Vector3(cos(a), 0, sin(a))
		st.add_vertex(radial * 0.55)
		st.add_vertex(radial * 0.82)
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	var mat := _additive_light_material(Color(0.75, 0.9, 1.0, 0.95))
	mi.material_override = mat
	mi.position = at - Vector3(0, 0.9, 0)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	var tween := create_tween()
	tween.set_parallel(true)
	tween.tween_property(mi, "scale", Vector3(3.4, 1.0, 3.4), 0.35)
	tween.tween_property(mat, "albedo_color:a", 0.0, 0.35)
	tween.tween_property(mat, "emission_energy_multiplier", 0.0, 0.35)
	tween.chain().tween_callback(mi.queue_free)

## Orbes de luz ao longo do caminho percorrido.
func _spawn_path_orbs(from: Vector3, to: Vector3) -> void:
	for i in 3:
		var t := (i + 1) / 4.0
		var orb := MeshInstance3D.new()
		var sphere := SphereMesh.new()
		sphere.radius = 0.11
		sphere.height = 0.22
		orb.mesh = sphere
		var mat := _additive_light_material(Color(0.8, 0.92, 1.0, 1.0))
		orb.material_override = mat
		orb.position = from.lerp(to, t)
		orb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(orb)
		var tween := create_tween()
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
	p.position = at
	add_child(p)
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

## --- Animação ---------------------------------------------------------------

func _animate(delta: float, moving: bool) -> void:
	if _anim == null:
		return
	if _action_lock > 0.0:
		return
	var speed := Vector2(velocity.x, velocity.z).length()
	var wanted := "UAL1/Idle"
	if _swimming:
		wanted = "UAL1/Swim_Fwd" if (speed > 0.4 or moving) else "UAL1/Swim_Idle"
	elif _landing > 0.0:
		wanted = "UAL1/Jump_Land"
	elif not _grounded_for_animation() and _air_time > 0.10:
		# Fase de impulso fixa evita a troca nervosa entre animações no ar.
		wanted = "UAL1/Jump_Start" if _jump_start > 0.0 else "UAL1/Jump"
	else:
		_locomotion_time += delta
		var next := _next_locomotion(speed, moving)
		# Histerese + tempo mínimo: nunca pisca entre Walk/Jog/Sprint.
		if next != _locomotion and (_locomotion_time >= 0.06 or next == 0):
			_locomotion = next
			_locomotion_time = 0.0
		match _locomotion:
			0: wanted = "UAL1/Idle"
			1: wanted = "UAL1/Walk"
			2: wanted = "UAL1/Jog_Fwd"
			_: wanted = "UAL1/Sprint"
	if _anim.current_animation != wanted and _anim.has_animation(wanted):
		_anim.play(wanted, _blend_time(wanted))
	# Ajusta a velocidade da animação ao deslocamento real (passada fluida).
	match wanted:
		"UAL1/Walk":
			_anim.speed_scale = clampf(speed / 3.4, 0.55, 1.7)
		"UAL1/Jog_Fwd":
			_anim.speed_scale = clampf(speed / 6.2, 0.60, 1.7)
		"UAL1/Sprint":
			_anim.speed_scale = clampf(speed / 9.8, 0.70, 1.5)
		_:
			_anim.speed_scale = 1.0

func _grounded_for_animation() -> bool:
	return is_on_floor() or _ground_grace > 0.0 or _coyote > 0.0

func _next_locomotion(speed: float, moving: bool) -> int:
	if not moving and speed < 0.25:
		return 0
	match _locomotion:
		0:
			if speed > 0.30:
				return 1
		1:
			if speed > walk_speed + 1.2:
				return 2
			if speed < 0.15:
				return 0
		2:
			if speed > jog_speed + 1.5:
				return 3
			if speed < walk_speed + 0.2:
				return 1
		3:
			if speed < jog_speed + 0.4:
				return 2
	return _locomotion

func _blend_time(wanted: String) -> float:
	if wanted.begins_with("UAL1/Jump"):
		return 0.08
	if wanted == "UAL1/Idle":
		return 0.18
	return 0.12

## Diagnóstico do estado de movimento (HUD/testes).
func movement_state_name() -> String:
	if _dodge_time > 0.0:
		return "dodge"
	if _action_lock > 0.0:
		return "action"
	if not is_on_floor():
		return "air"
	if Vector2(velocity.x, velocity.z).length() > 0.15:
		return "move"
	return "idle"

# --- Vida e experiência ------------------------------------------------------

## Recebe dano de monstros. Invencibilidade curta evita dano em cascata.
func take_damage(amount: int) -> void:
	if _invuln > 0.0:
		return
	_invuln = 0.6
	health = maxf(health - float(amount), 0.0)
	if health <= 0.0:
		# Reaparece no mesmo local com vida cheia (base para sistema de morte).
		health = max_health
		global_position += Vector3(0, 2.0, 0)

## Soma experiência de monstros derrotados e resolve os níveis alcançados.
func gain_xp(amount: int) -> void:
	xp += maxi(amount, 0)
	while xp >= xp_to_next():
		xp -= xp_to_next()
		level += 1

func xp_to_next() -> int:
	return 80 + level * 40
