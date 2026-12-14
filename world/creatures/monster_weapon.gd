class_name MonsterWeapon
extends Node
## Prende o modelo KayKit da arma na mão direita de um esqueleto do bestiário.
##
## O rig das criaturas não tem ossos de dedo mindinho, então o referencial da
## palma usa índice, médio e anelar. Os eixos, escalas e offsets vêm do mesmo
## perfil de empunhadura do WeaponAttachment do jogador, sem duplicar números.

const FAMILY_TO_GRIP := {
	"lamina": "espada", "lamina_pesada": "foice", "punho": "manoplas",
	"distancia": "arco", "magia_pesada": "cajado", "magia_leve": "varinha",
	"haste": "tridente", "lamina_dupla": "adagas", "impacto": "clava",
	"impacto_pesado": "martelo",
}

var skeleton: Skeleton3D
var weapon_id := ""

var _pivot: Node3D
var _def: Dictionary = {}
var _model_scale := 1.0

## Cria o pivô e instancia o modelo. Retorna true se a arma foi presa.
func setup(visual: Node3D, p_weapon_id: String) -> bool:
	weapon_id = p_weapon_id
	if visual == null or weapon_id == "":
		return false
	skeleton = _find_skeleton(visual)
	if skeleton == null:
		return false
	var body_scale := skeleton.global_transform.basis.get_scale()
	_model_scale = clampf(pow(absf(body_scale.x * body_scale.y * body_scale.z), 1.0 / 3.0), 0.55, 1.4)
	var family := _weapon_family()
	var grip_key := str(FAMILY_TO_GRIP.get(family, ""))
	if grip_key == "":
		return false
	var def: Dictionary = WeaponAttachment.GRIPS.get(grip_key, {})
	if def.is_empty():
		return false
	var packed := load(str(def.get("path", ""))) as PackedScene
	if packed == null:
		return false
	var model := packed.instantiate() as Node3D
	if model == null:
		return false
	_def = def
	_pivot = Node3D.new()
	_pivot.name = "Arma"
	_pivot.top_level = true
	visual.add_child(_pivot)
	_pivot.add_child(model)
	_update_pivot()
	return true

func _process(_delta: float) -> void:
	_update_pivot()

func has_model() -> bool:
	return _pivot != null and _pivot.get_child_count() > 0

func _update_pivot() -> void:
	if _pivot == null or _def.is_empty() or skeleton == null:
		return
	var frame := _hand_frame()
	var target := Basis(frame["x"], frame["y"], frame["z"])
	var source := _source_basis(_def)
	var rotation := target * source.transposed()
	rotation = rotation * Basis(Vector3.UP, deg_to_rad(float(_def.get("roll", 0.0))))
	var scale_factor := float(_def.get("scale", 1.0)) * _model_scale
	var offset: Vector3 = _def.get("offset", Vector3.ZERO) * scale_factor
	var origin: Vector3 = frame["origin"] + target * offset
	_pivot.global_transform = Transform3D(rotation * scale_factor, origin)

func _hand_frame() -> Dictionary:
	var p_hand := _bone_world("hand_r")
	var p_index := _bone_world("index_01_r")
	var p_middle := _bone_world("middle_01_r")
	var p_ring := _bone_world("ring_01_r")
	var knuckles := (p_index + p_middle + p_ring) / 3.0
	var knuckle := p_index - p_ring
	if knuckle.length_squared() < 0.000001:
		knuckle = Vector3.UP
	knuckle = knuckle.normalized()
	var fingers := p_middle - p_hand
	if fingers.length_squared() < 0.000001:
		fingers = Vector3.FORWARD
	fingers = fingers.normalized()
	var palm_normal := knuckle.cross(fingers)
	if palm_normal.length_squared() < 0.000001:
		palm_normal = Vector3.RIGHT
	palm_normal = palm_normal.normalized()
	var x_axis := knuckle.cross(palm_normal).normalized()
	palm_normal = x_axis.cross(knuckle).normalized()
	var palm := knuckles - fingers * (0.035 * _model_scale) \
		+ palm_normal * (0.012 * _model_scale)
	return {"origin": palm, "x": x_axis, "y": knuckle, "z": palm_normal}

func _source_basis(def: Dictionary) -> Basis:
	var shaft: Vector3 = def.get("shaft", Vector3.UP)
	if shaft.length_squared() < 0.000001:
		shaft = Vector3.UP
	shaft = shaft.normalized()
	var up: Vector3 = def.get("up", Vector3.BACK)
	up = up - shaft * up.dot(shaft)
	if up.length_squared() < 0.000001:
		up = shaft.cross(Vector3.RIGHT)
		if up.length_squared() < 0.000001:
			up = shaft.cross(Vector3.FORWARD)
	up = up.normalized()
	return Basis(shaft.cross(up).normalized(), shaft, up)

func _bone_world(bone_name: String) -> Vector3:
	var index := skeleton.find_bone(bone_name)
	if index < 0:
		return skeleton.global_position
	return (skeleton.global_transform * skeleton.get_bone_global_pose(index)).origin

func _weapon_family() -> String:
	var resolved := CombatData.resolve_weapon_id(weapon_id)
	return str(CombatData.WEAPONS.get(resolved, {}).get("familia", ""))

func _find_skeleton(node: Node) -> Skeleton3D:
	if node is Skeleton3D:
		return node as Skeleton3D
	for child in node.get_children():
		var found := _find_skeleton(child)
		if found != null:
			return found
	return null
