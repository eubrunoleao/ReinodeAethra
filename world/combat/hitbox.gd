class_name Hitbox
extends Area3D
## Volume ativo de um golpe. Usa varredura física contínua entre a posição
## anterior e a atual para evitar que ataques rápidos atravessem hurtboxes
## entre dois frames.
##
## Regras:
## - só existe durante a janela ativa da habilidade;
## - cada alvo recebe dano uma vez por attack_id (ou respeita o intervalo
##   quando a habilidade é multi-hit);
## - nunca acerta aliados quando as regras de PvP proíbem friendly fire;
## - o dano é resolvido por DamageSystem e aplicado pela Hurtbox.

signal hit_confirmed(hurtbox: Node, result: Dictionary)

var attacker: Node3D
var attacker_fighter: Node
var weapon: Dictionary = {}
var ability: Dictionary = {}
var context: Dictionary = {}
var attack_id := ""
var team := 0
var active_window := 0.14
var multi_hit := false
var multi_hit_interval := 0.0

var _shape: CollisionShape3D
var _active := false
var _elapsed := 0.0
var _previous_transform := Transform3D()
var _hit_times: Dictionary = {}

func _ready() -> void:
	collision_layer = CombatLayers.HITBOX
	collision_mask = 0
	monitoring = false
	monitorable = false

## A forma deve ser filha desta hitbox. offset local posiciona o volume à
## frente do atacante.
func configure(p_attacker: Node3D, p_fighter: Node, p_weapon: Dictionary,
		p_ability: Dictionary, p_team: int, p_context: Dictionary = {}) -> void:
	attacker = p_attacker
	attacker_fighter = p_fighter
	weapon = p_weapon
	ability = p_ability
	team = p_team
	context = p_context

func attach_shape(shape_resource: Shape3D, offset: Vector3, rotation_degrees_value := Vector3.ZERO) -> CollisionShape3D:
	_shape = CollisionShape3D.new()
	_shape.name = "Forma"
	_shape.shape = shape_resource
	_shape.position = offset
	_shape.rotation_degrees = rotation_degrees_value
	add_child(_shape)
	return _shape

func activate(duration := -1.0, p_multi_hit := false, p_interval := 0.0) -> void:
	if duration > 0.0:
		active_window = duration
	multi_hit = p_multi_hit
	multi_hit_interval = p_interval
	_active = true
	_elapsed = 0.0
	_previous_transform = _shape.global_transform if _shape != null else global_transform

func _physics_process(delta: float) -> void:
	if not _active or _shape == null:
		return
	_elapsed += delta
	_sweep()
	if _elapsed >= active_window:
		_active = false
		queue_free()

func _sweep() -> void:
	var current := _shape.global_transform
	var distance := current.origin.distance_to(_previous_transform.origin)
	var steps := clampi(int(ceil(distance / maxf(0.18, _approx_radius()))), 1, 12)
	var space := get_world_3d().direct_space_state
	for i in steps:
		var t := float(i + 1) / float(steps)
		var xform := _previous_transform.interpolate_with(current, t)
		var params := PhysicsShapeQueryParameters3D.new()
		params.shape = _shape.shape
		params.transform = xform
		params.collision_mask = CombatLayers.hurtbox_mask()
		params.collide_with_areas = true
		params.collide_with_bodies = false
		params.exclude = _exclude_rids()
		var results := space.intersect_shape(params, 32)
		for result in results:
			var hurtbox: Node = result.get("collider")
			if hurtbox is Hurtbox:
				_try_hit(hurtbox as Hurtbox, xform.origin)
	_previous_transform = current

func _try_hit(hurtbox: Hurtbox, hit_position: Vector3) -> void:
	if hurtbox.actor == null or not hurtbox.active:
		return
	var key := hurtbox.get_instance_id()
	var now := Time.get_ticks_msec() / 1000.0
	if _hit_times.has(key):
		if not multi_hit or now - float(_hit_times[key]) < multi_hit_interval:
			return
	if team != 0 and hurtbox.team == team and not bool(context.get("friendly_fire", false)):
		return
	_hit_times[key] = now
	var defender_fighter := DamageSystem.fighter_of(hurtbox.actor)
	var payload := DamageSystem.attack_payload(attacker_fighter, defender_fighter, weapon, ability,
		context.get("rules", {}), context)
	var direction := (hurtbox.actor.global_position - attacker.global_position)
	direction.y = 0.0
	direction = direction.normalized() if direction.length_squared() > 0.001 else Vector3.FORWARD
	var result := hurtbox.receive_hit(payload, attacker, hit_position, direction)
	hit_confirmed.emit(hurtbox, result)
	if attacker_fighter != null and attacker_fighter.has_method("on_hit_landed"):
		attacker_fighter.on_hit_landed(result, payload, hurtbox.actor)

func _approx_radius() -> float:
	if _shape == null or _shape.shape == null:
		return 0.3
	var shape := _shape.shape
	if shape is SphereShape3D:
		return (shape as SphereShape3D).radius
	if shape is CapsuleShape3D:
		return (shape as CapsuleShape3D).radius
	if shape is BoxShape3D:
		var size := (shape as BoxShape3D).size
		return maxf(0.15, minf(size.x, minf(size.y, size.z)) * 0.5)
	return 0.3

func _exclude_rids() -> Array:
	var result: Array = []
	if attacker is CollisionObject3D:
		result.append((attacker as CollisionObject3D).get_rid())
	var body := attacker.get_parent() if attacker != null else null
	if body is CollisionObject3D:
		result.append((body as CollisionObject3D).get_rid())
	return result
