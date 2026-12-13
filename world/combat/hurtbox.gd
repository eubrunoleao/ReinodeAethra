class_name Hurtbox
extends Area3D
## Área que pode receber dano. Não detecta nada: apenas é detectável por
## Hitbox e consultas físicas (monitorable = true, monitoring = false).
##
## Cada parte do corpo tem seu multiplicador (cabeça 1,5, tronco 1,0,
## pernas 0,8). A hurtbox nunca substitui a cápsula de colisão do corpo.

@export var parte := "tronco"
@export var multiplicador_dano := 1.0

var actor: Node3D
var team := 0
var active := true

func _ready() -> void:
	collision_layer = CombatLayers.HURTBOX
	collision_mask = 0
	monitoring = false
	monitorable = true

func setup(p_actor: Node3D, p_parte: String, p_multiplicador: float, p_team := 0) -> void:
	actor = p_actor
	parte = p_parte
	multiplicador_dano = p_multiplicador
	team = p_team

## Recebe um golpe já resolvido pelo sistema de dano.
## Retorna {atingido, dano, bloqueado, esquivado, parte}.
func receive_hit(payload: Dictionary, attacker: Node, hit_position: Vector3,
		hit_direction: Vector3) -> Dictionary:
	if not active or actor == null:
		return {"atingido": false}
	var adjusted := payload.duplicate()
	var raw := float(payload.get("dano", 0.0))
	adjusted["dano"] = raw * multiplicador_dano
	adjusted["postura"] = float(payload.get("postura", raw * 0.6)) * multiplicador_dano
	adjusted["parte"] = parte
	adjusted["direcao"] = hit_direction
	var receiver: Node = actor.get_node_or_null("Fighter")
	if receiver == null:
		for child in actor.get_children():
			if child is Fighter:
				receiver = child
				break
	if receiver == null:
		receiver = actor
	if receiver.has_method("receive_hit"):
		return receiver.receive_hit(adjusted, attacker, hit_position, hit_direction)
	if receiver.has_method("take_damage"):
		receiver.take_damage(adjusted)
		return {"atingido": true, "dano": float(adjusted["dano"]), "parte": parte}
	return {"atingido": false}

## Cria a hurtbox proporcional à raça sob o ator.
## Retorna o nó "HurtboxRig" com as três partes.
static func build_rig(actor: Node3D, race_id: String, p_team := 0) -> Node3D:
	var rig := Node3D.new()
	rig.name = "HurtboxRig"
	for part in RaceBodyData.hurtbox_parts(race_id):
		var hurtbox := Hurtbox.new()
		hurtbox.name = "Hurtbox_%s" % str(part.get("parte", "tronco"))
		hurtbox.setup(actor, str(part.get("parte", "tronco")), float(part.get("multiplicador", 1.0)), p_team)
		var shape := CollisionShape3D.new()
		shape.name = "Forma"
		shape.position = part.get("offset", Vector3.ZERO)
		if str(part.get("forma", "caixa")) == "esfera":
			var sphere := SphereShape3D.new()
			sphere.radius = float((part.get("tamanho", Vector3.ONE) as Vector3).x)
			shape.shape = sphere
		else:
			var box := BoxShape3D.new()
			box.size = part.get("tamanho", Vector3.ONE)
			shape.shape = box
		hurtbox.add_child(shape)
		rig.add_child(hurtbox)
	actor.add_child(rig)
	return rig
