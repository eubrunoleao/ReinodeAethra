extends CharacterBody3D
## Monstro do território: usa o Fighter do projeto (vida, hurtboxes, time 2),
## persegue o jogador, ataca por contato e concede XP ao morrer.
## O visual vem de um GLB do Bestiário.

@export var monster_name := "Criatura"
@export var xp_reward := 12
@export var aggro_radius := 16.0
@export var move_speed := 3.2
@export var attack_damage := 7
@export var model_yaw_offset := 0.0
@export var monster_race := "humano"
## Quando > 0, substitui a vida calculada pelo Fighter (usado pelo spawner).
@export var max_health := 0
## Arma empunhada pela criatura (id de CombatData) e estilo de animação.
@export var weapon_id := ""
@export var monster_style := "feral"

var _home := Vector3.ZERO
var _attack_cd := 0.0
var _bob := 0.0
var _visual: Node3D
var _fighter: Fighter
var _animator: MonsterAnimator
var _dead := false
var _gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity", 9.8)

func _ready() -> void:
	_home = global_position
	add_to_group("monster")
	for c in get_children():
		if c is Node3D and not (c is CollisionShape3D):
			_visual = c
			break
	if not _has_collision():
		var cs := CollisionShape3D.new()
		var cap := CapsuleShape3D.new()
		cap.radius = 0.4
		cap.height = 1.4
		cs.shape = cap
		cs.position.y = 0.7
		add_child(cs)
	_setup_animator()
	_setup_fighter()

## Injeta as animações UAL no GLB (que vem sem AnimationPlayer).
func _setup_animator() -> void:
	if _visual == null:
		return
	_animator = MonsterAnimator.new()
	_animator.name = "Animator"
	add_child(_animator)
	if not _animator.setup(_visual, weapon_id, monster_style):
		_animator.queue_free()
		_animator = null

## Integra o monstro ao sistema de combate do projeto.
func _setup_fighter() -> void:
	var profile := PlayerProfile.new()
	profile.setup(monster_race, "masculino", monster_name)
	var f := Fighter.new()
	f.name = "Fighter"
	add_child(f)
	f.setup(profile, self, 2, PvpRules.mode("pvp_livre"))
	f.died.connect(_on_died)
	_fighter = f
	if max_health > 0:
		f.max_health = float(max_health)
		f.health = f.max_health

func _has_collision() -> bool:
	for c in get_children():
		if c is CollisionShape3D:
			return true
	return false

func _physics_process(delta: float) -> void:
	if _dead:
		return
	if not is_on_floor():
		velocity.y -= _gravity * delta
	else:
		velocity.y = 0.0
	_attack_cd = maxf(_attack_cd - delta, 0.0)
	var player := get_tree().get_first_node_in_group("player") as Node3D
	if player != null and global_position.distance_to(player.global_position) < aggro_radius:
		var to := player.global_position - global_position
		to.y = 0.0
		if to.length() > 1.5:
			var dir := to.normalized()
			velocity.x = dir.x * move_speed
			velocity.z = dir.z * move_speed
		else:
			velocity.x = 0.0
			velocity.z = 0.0
			if _attack_cd <= 0.0:
				_attack_cd = 1.1
				Sfx.play("swing_light", global_position)
				if _animator != null:
					_animator.play_attack()
				_damage_player(player)
		rotation.y = lerp_angle(rotation.y, atan2(to.x, to.z) + model_yaw_offset, delta * 8.0)
	else:
		var to_home := _home - global_position
		to_home.y = 0.0
		if to_home.length() > 2.0:
			var dir := to_home.normalized()
			velocity.x = dir.x * move_speed * 0.5
			velocity.z = dir.z * move_speed * 0.5
		else:
			velocity.x = 0.0
			velocity.z = 0.0
	move_and_slide()
	_bob += delta * 3.0
	if _animator != null:
		_animator.update_movement(Vector2(velocity.x, velocity.z).length())
	elif _visual != null:
		_visual.position.y = sin(_bob) * 0.12

## Aplica dano no Fighter do jogador. O controlador do personagem não expõe
## take_damage; o Fighter é o componente autoritativo de vida.
func _damage_player(player: Node3D) -> void:
	var fighter := player.get_node_or_null("Fighter") as Fighter
	if fighter != null and not fighter.dead:
		var dir := (player.global_position - global_position).normalized()
		fighter.receive_hit({
			"dano": float(attack_damage), "postura": float(attack_damage) * 0.7,
			"elemento": "fisico", "origem": "monstro:" + monster_name,
		}, self, player.global_position + Vector3(0.0, 1.0, 0.0), dir)
		return
	if player.has_method("take_damage"):
		player.take_damage(attack_damage)

## Atalho de dano direto (usado por testes e pelo ataque corpo a corpo).
func take_damage(amount: int) -> void:
	if _animator != null:
		_animator.play_hit()
	if _fighter != null:
		_fighter.take_damage({
			"dano": float(amount), "postura": float(amount) * 0.6,
			"elemento": "fisico", "direcao": Vector3.FORWARD, "critico": false,
		})
	else:
		_on_died()

func _on_died() -> void:
	if _dead:
		return
	_dead = true
	if _animator != null:
		_animator.play_death()
	var player := get_tree().get_first_node_in_group("player")
	if player != null and player.has_method("gain_xp"):
		player.gain_xp(xp_reward)
	else:
		# Sem o método no controlador: credita na ficha do jogador.
		var world = get_tree().current_scene
		if world != null and world.get("player_profile") != null:
			world.player_profile.add_xp(xp_reward)
	remove_from_group("monster")
	# Deixa a animação de morte terminar antes de remover o corpo.
	await get_tree().create_timer(2.0).timeout
	queue_free()
