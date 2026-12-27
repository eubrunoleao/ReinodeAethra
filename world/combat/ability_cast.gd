class_name AbilityCast
extends Node3D
## Executa uma habilidade de CombatData depois que o controlador paga o
## custo e inicia a recarga.
##
## Formas suportadas: cone, circulo, projetil, buff, cura, movimento, aura.
## O alvo precisa estar no grupo "combat_target" e expor take_damage(payload).
## O status manager, se existir, é encontrado como filho "StatusManager".

const SpellVFX := preload("res://world/vfx/spell_vfx.gd")

## Sem tipo CombatController para não criar dependência circular entre classes.
var controller
var ability: Dictionary = {}
var weapon: Dictionary = {}
var direction := Vector3.FORWARD

var _phase := "preparo"
var _timer := 0.0
var _center := Vector3.ZERO
var _hit_targets: Array = []
var _projectile_speed := 0.0
var _projectile_life := 0.0
var _projectile_radius := 0.3
var _projectile_travelled := 0.0
var _projectile_step := 0.0
var _trail_timer := 0.0
var _attack_id := ""

func setup(p_controller, p_ability: Dictionary, p_weapon: Dictionary, p_direction: Vector3) -> void:
	controller = p_controller
	ability = p_ability
	weapon = p_weapon
	direction = p_direction.normalized() if p_direction.length() > 0.01 else Vector3.FORWARD

func _ready() -> void:
	if is_instance_valid(controller):
		global_position = controller.global_position + Vector3(0, 1.0, 0)
	_center = global_position
	_attack_id = "%d:%d" % [get_instance_id(), Time.get_ticks_usec()]
	_spawn_cast_vfx()
	_timer = maxf(float(ability.get("preparo", 0.1)), 0.01)
	_phase = "preparo"

func _physics_process(delta: float) -> void:
	match _phase:
		"preparo":
			_timer -= delta
			if _timer <= 0.0:
				_execute()
		"projetil":
			_move_projectile(delta)
		"ativo":
			_timer -= delta
			if _timer <= 0.0:
				_finish()
		"fim":
			pass

## --- Execução -------------------------------------------------------------

func _execute() -> void:
	var form := str(ability.get("forma", "cone"))
	if bool(ability.get("no_alvo", false)):
		_center = global_position + direction * float(ability.get("alcance", 6.0))
	match form:
		"cone":
			if _fighter() != null:
				_spawn_melee_hitbox()
			else:
				_hit_cone()
		"circulo", "aura":
			if _fighter() != null:
				_spawn_aoe_hitbox(_center)
			else:
				_hit_circle()
		"projetil":
			_start_projectile()
			return
		"buff":
			_apply_self_status()
		"cura":
			_heal_caster()
		"movimento":
			_move_caster(float(ability.get("distancia", 4.0)))
		_:
			_hit_cone()
	if float(ability.get("movimento", 0.0)) > 0.0:
		_move_caster(float(ability.get("movimento", 0.0)))
	_spawn_impact_vfx(_center)
	_finish()

func _hit_cone() -> void:
	var radius := float(ability.get("alcance", weapon.get("alcance", 3.0)))
	var half_angle := deg_to_rad(float(ability.get("angulo", weapon.get("angulo", 100.0))) * 0.5)
	var flat_dir := Vector3(direction.x, 0.0, direction.z)
	if flat_dir.length_squared() < 0.001:
		flat_dir = Vector3.FORWARD
	flat_dir = flat_dir.normalized()
	for target in _query_sphere(global_position, radius):
		var to_target := target.global_position - global_position
		var flat := Vector3(to_target.x, 0.0, to_target.z)
		if flat.length_squared() < 0.001 or flat_dir.angle_to(flat.normalized()) <= half_angle:
			_hit_target(target)

func _hit_circle() -> void:
	var radius := float(ability.get("raio", 2.5))
	for target in _query_sphere(_center, radius):
		_hit_target(target)

func _start_projectile() -> void:
	var projectile: Dictionary = ability.get("projetil", {})
	_projectile_speed = float(projectile.get("velocidade", 28.0))
	_projectile_life = float(projectile.get("vida", 1.2))
	_projectile_radius = float(projectile.get("raio", 0.3))
	_projectile_travelled = 0.0
	_projectile_step = 0.0
	_phase = "projetil"
	_spawn_projectile_vfx()

func _move_projectile(delta: float) -> void:
	var step := direction * _projectile_speed * delta
	var from := global_position
	var to := from + step
	var space := get_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.create(from, to, 0xFFFFFFFF, _exclude_rids())
	var hit := space.intersect_ray(query)
	if not hit.is_empty():
		var target := _find_target(hit.get("collider"))
		if _fighter() != null:
			_spawn_impact_hitbox(hit.get("position", to))
		elif target != null:
			_hit_target(target)
		global_position = hit.get("position", to)
		_spawn_impact_vfx(global_position)
		_finish()
		return
	global_position = to
	_projectile_travelled += step.length()
	_trail_timer -= delta
	if _trail_timer <= 0.0:
		_trail_timer = 0.08
		_spawn_projectile_trail()
	if _projectile_travelled >= _projectile_speed * _projectile_life:
		_spawn_impact_vfx(global_position)
		_finish()

## --- Efeitos --------------------------------------------------------------

func _hit_target(target: Node3D) -> void:
	if _hit_targets.has(target):
		return
	_hit_targets.append(target)
	var status_ids := _target_status_ids(target)
	var stats: Dictionary = controller.stats() if is_instance_valid(controller) and controller.has_method("stats") else {}
	var damage := CombatCalculator.ability_damage(ability, weapon, stats, status_ids)
	var defense := _target_defense(target)
	var ignore := float(ability.get("ignora_defesa", 0.0))
	var resolved := CombatCalculator.resolve_damage(float(damage["dano"]), defense, ignore, status_ids)
	var payload := {
		"dano": float(resolved["dano"]),
		"elemento": damage["elemento"],
		"critico": bool(damage["critico"]),
		"absorvido": float(resolved["absorvido"]),
		"origem": ability.get("nome", "habilidade"),
	}
	if target.has_method("take_damage"):
		target.take_damage(payload)
	_apply_statuses(target, float(damage["dano"]))
	_spawn_hit_vfx(target.global_position, bool(damage["critico"]))
	if is_instance_valid(controller) and controller.has_method("on_damage_dealt"):
		controller.on_damage_dealt(target, float(resolved["dano"]), str(damage["elemento"]), bool(damage["critico"]))

func _apply_statuses(target: Node3D, power: float) -> void:
	var status_manager := target.get_node_or_null("StatusManager")
	for entry in ability.get("status", []):
		var id := str(entry.get("id", ""))
		if id == "":
			continue
		var chance := float(entry.get("chance", 1.0))
		if randf() > chance:
			continue
		var duration := float(entry.get("duracao", 0.0))
		if status_manager != null and status_manager.has_method("apply"):
			status_manager.apply(id, duration, power)
		elif target.has_method("apply_status"):
			target.apply_status(id, duration, power)
	# Passivas que aplicam status no acerto (ex.: Maré do tridente).
	var passive_status := str(weapon.get("passiva_efeito", {}).get("aplica_status", ""))
	if passive_status != "":
		if status_manager != null and status_manager.has_method("apply"):
			status_manager.apply(passive_status, 0.0, power)
		elif target.has_method("apply_status"):
			target.apply_status(passive_status, 0.0, power)

func _apply_self_status() -> void:
	var status_manager = _self_status_manager()
	if status_manager == null:
		return
	for entry in ability.get("status_self", []):
		status_manager.apply(str(entry.get("id", "")), float(entry.get("duracao", 0.0)),
			CombatCalculator.weapon_power(weapon, controller.stats() if controller.has_method("stats") else {}))

func _heal_caster() -> void:
	if not is_instance_valid(controller) or not controller.has_method("heal"):
		return
	var stats: Dictionary = controller.stats() if controller.has_method("stats") else {}
	var amount := CombatCalculator.heal_amount(ability, stats)
	controller.heal(amount)

func _move_caster(distance: float) -> void:
	if distance <= 0.0:
		return
	if is_instance_valid(controller) and controller.has_method("move_by"):
		controller.move_by(direction, distance)
	elif is_instance_valid(controller):
		controller.global_position += direction * distance
	else:
		global_position += direction * distance

## --- Consultas ------------------------------------------------------------

func _query_sphere(center: Vector3, radius: float) -> Array[Node3D]:
	var space := get_world_3d().direct_space_state
	var shape := SphereShape3D.new()
	shape.radius = radius
	var params := PhysicsShapeQueryParameters3D.new()
	params.shape = shape
	params.transform = Transform3D(Basis(), center)
	params.collide_with_areas = true
	params.collide_with_bodies = true
	params.exclude = _exclude_rids()
	var results := space.intersect_shape(params, 48)
	var targets: Array[Node3D] = []
	for result in results:
		var target := _find_target(result.get("collider"))
		if target != null and not targets.has(target):
			targets.append(target)
	return targets

## Sobe na hierarquia até achar o nó do grupo "combat_target".
func _find_target(collider) -> Node3D:
	var current := collider as Node
	while current != null:
		if current.is_in_group("combat_target") and current is Node3D:
			return current as Node3D
		current = current.get_parent()
	return null

func _target_status_ids(target: Node3D) -> Array:
	var status_manager := target.get_node_or_null("StatusManager")
	if status_manager != null and status_manager.has_method("ids"):
		return status_manager.ids()
	if target.has_method("status_ids"):
		return target.status_ids()
	return []

func _target_defense(target: Node3D) -> float:
	if target.has_method("defense_value"):
		return float(target.defense_value())
	return 0.0

func _self_status_manager():
	if is_instance_valid(controller) and controller.has_method("status_manager"):
		return controller.status_manager
	return null

func _exclude_rids() -> Array:
	var result: Array = []
	if is_instance_valid(controller):
		var body: Node = controller.get_parent()
		if body is CollisionObject3D:
			result.append((body as CollisionObject3D).get_rid())
	return result

## --- VFX ------------------------------------------------------------------

func _vfx_parent() -> Node3D:
	if get_parent() is Node3D:
		return get_parent() as Node3D
	return self

func _vfx_color() -> Color:
	var vfx: Dictionary = ability.get("vfx", {})
	return vfx.get("cor", CombatData.element_color(str(ability.get("elemento", "fisico"))))

func _spawn_cast_vfx() -> void:
	var parent := _vfx_parent()
	var vfx: Dictionary = ability.get("vfx", {})
	var color := _vfx_color()
	var size := float(vfx.get("tamanho", 1.2))
	SpellVFX.ground_rune(parent, global_position - Vector3(0, 1.0, 0), str(vfx.get("runa", "magic_circle")), color, size, 0.45)
	SpellVFX.glow_sprite(parent, global_position, str(vfx.get("brilho", "glow")), color, size, 0.3, 0.4)
	SpellVFX.sparkle_burst(parent, global_position, color, 14, "star")
	_play_rich_vfx("rune", global_position - Vector3(0, 1.0, 0), size)

func _spawn_projectile_vfx() -> void:
	var parent := _vfx_parent()
	var color := _vfx_color()
	SpellVFX.glow_sprite(parent, global_position, str(ability.get("vfx", {}).get("brilho", "spark")), color, 0.8, 0.2, 0.0)
	_play_rich_vfx("projectile", global_position, 0.8)

func _spawn_projectile_trail() -> void:
	SpellVFX.glow_sprite(_vfx_parent(), global_position, "spark", _vfx_color(), 0.5, 0.18, 0.0)

func _spawn_hit_vfx(at: Vector3, critical: bool) -> void:
	var color := _vfx_color()
	var parent := _vfx_parent()
	SpellVFX.sparkle_burst(parent, at, color, 22 if critical else 12, "star")
	SpellVFX.glow_sprite(parent, at, "glow", color, 1.0 if critical else 0.7, 0.22, 0.2)
	if critical:
		SpellVFX.ground_rune(parent, at - Vector3(0, at.y - _ground_y(at), 0), "ring", color, 1.1, 0.3)
	_play_rich_vfx("impact", at, 1.0 if critical else 0.7)

func _spawn_impact_vfx(at: Vector3) -> void:
	var color := _vfx_color()
	var parent := _vfx_parent()
	SpellVFX.ground_rune(parent, Vector3(at.x, _ground_y(at), at.z), "ring", color, 1.4, 0.35)
	SpellVFX.sparkle_burst(parent, at, color, 18, "spark")
	_play_rich_vfx("nova" if str(ability.get("forma", "")) == "circulo" else "ground", at, 1.2)

func _play_rich_vfx(kind: String, at: Vector3, effect_scale: float) -> void:
	if not is_inside_tree():
		return
	var manager := get_tree().get_first_node_in_group("vfx_manager")
	if manager != null and manager.has_method("play"):
		manager.play(kind, str(ability.get("elemento", "fisico")), at, direction,
			_vfx_parent(), effect_scale)

## Mantém os selos no chão mesmo quando o ataque é aéreo.
func _ground_y(at: Vector3) -> float:
	var space := get_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.create(at + Vector3(0, 6, 0), at + Vector3(0, -12, 0), 1, _exclude_rids())
	var hit := space.intersect_ray(query)
	if hit.is_empty():
		return at.y
	return float((hit.get("position", at) as Vector3).y)

## --- Hitboxes -------------------------------------------------------------

func _fighter() -> Fighter:
	if is_instance_valid(controller) and controller.has_method("fighter_actor"):
		return controller.fighter_actor() as Fighter
	return null

func _rules() -> Dictionary:
	var fighter := _fighter()
	return fighter.rules if fighter != null else PvpRules.mode("pvp_livre")

func _team() -> int:
	var fighter := _fighter()
	return fighter.team if fighter != null else 0

## Origem do golpe no centro do peito, respeitando a altura da raça.
func _origin() -> Vector3:
	if is_instance_valid(controller):
		var race_id := "humano"
		var fighter := _fighter()
		if fighter != null:
			race_id = fighter.race_id
		return controller.global_position + Vector3(0, RaceBodyData.chest_height(race_id), 0)
	return global_position

func _spawn_melee_hitbox() -> void:
	var reach := float(ability.get("alcance", weapon.get("alcance", 3.0)))
	var size := _melee_size()
	var box := BoxShape3D.new()
	box.size = Vector3(size.x, size.y, reach)
	var yaw := atan2(direction.x, direction.z)
	_spawn_hitbox(box, Vector3(0, 0, reach * 0.5), yaw, _origin(), 0.14)

func _spawn_aoe_hitbox(center: Vector3) -> void:
	var sphere := SphereShape3D.new()
	sphere.radius = float(ability.get("raio", 2.5))
	_spawn_hitbox(sphere, Vector3.ZERO, 0.0, center, 0.14)

func _spawn_impact_hitbox(at: Vector3) -> void:
	var sphere := SphereShape3D.new()
	sphere.radius = maxf(0.5, _projectile_radius + 0.35)
	_spawn_hitbox(sphere, Vector3.ZERO, 0.0, at, 0.06)

func _spawn_hitbox(shape: Shape3D, offset: Vector3, yaw: float, at: Vector3,
		duration: float) -> Hitbox:
	var hitbox := Hitbox.new()
	hitbox.name = "Hitbox"
	var parent: Node = get_parent()
	if parent == null:
		parent = self
	parent.add_child(hitbox)
	hitbox.global_position = at
	hitbox.rotation.y = yaw
	var rules := _rules()
	hitbox.configure(controller, _fighter(), weapon, ability, _team(), {
		"rules": rules,
		"attack_id": _attack_id,
		"team": _team(),
		"friendly_fire": bool(rules.get("friendly_fire", false)),
	})
	hitbox.attach_shape(shape, offset)
	hitbox.activate(duration)
	return hitbox

## Largura e altura do volume de golpe por família de arma.
func _melee_size() -> Vector2:
	match str(weapon.get("familia", "")):
		"lamina":
			return Vector2(1.10, 1.20)
		"lamina_pesada":
			return Vector2(2.00, 1.10)
		"punho":
			return Vector2(0.80, 0.80)
		"haste":
			return Vector2(0.60, 1.00)
		"lamina_dupla":
			return Vector2(0.90, 0.90)
		"impacto":
			return Vector2(1.40, 1.30)
		"impacto_pesado":
			return Vector2(1.60, 1.40)
	return Vector2(1.0, 1.0)

func _finish() -> void:
	_phase = "fim"
	queue_free()
