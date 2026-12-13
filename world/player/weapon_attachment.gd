class_name WeaponAttachment
extends Node3D
## Prende o modelo 3D da arma equipada à mão do personagem.
##
## Usa BoneAttachment3D nos ossos "hand_r"/"hand_l" do esqueleto, então a arma
## acompanha automaticamente as animações de movimento e combate.
##
## Modelos: assets/weapons/kaykit (KayKit Fantasy Weapons Bits, CC0).
## A prancha oficial define a identidade das famílias; onde o pack não tem o
## modelo exato, a adaptação está anotada na tabela MODELS.
##
## As transformações (escala/rotação/posição) são estimativas iniciais:
## ajuste fino deve ser feito com o personagem em cena, por família.

const HAND_RIGHT := "hand_r"
const HAND_LEFT := "hand_l"

const KAYKIT := "res://assets/weapons/kaykit/"

## Família -> modelo e encaixe. "rot" em graus, "pos" em metros.
const MODELS := {
	"espada": {
		"path": KAYKIT + "sword_B.gltf", "hand": HAND_RIGHT,
		"scale": 0.82, "rot": Vector3(-90, 0, 0), "pos": Vector3.ZERO,
	},
	"arco": {
		"path": KAYKIT + "bow_A_withString.gltf", "hand": HAND_LEFT,
		"scale": 0.80, "rot": Vector3(0, 90, 0), "pos": Vector3.ZERO,
	},
	"manoplas": {
		"path": KAYKIT + "fistweapon_A_stacked.gltf", "hand": HAND_RIGHT,
		"scale": 1.0, "rot": Vector3.ZERO, "pos": Vector3.ZERO,
	},
	# Adaptação: o pack não tem foice; usa o alabarde (haste + lâmina ampla).
	"foice": {
		"path": KAYKIT + "halberd.gltf", "hand": HAND_RIGHT,
		"scale": 0.75, "rot": Vector3(-90, 0, 0), "pos": Vector3.ZERO,
	},
	"martelo": {
		"path": KAYKIT + "hammer_C.gltf", "hand": HAND_RIGHT,
		"scale": 0.90, "rot": Vector3(-90, 0, 0), "pos": Vector3.ZERO,
	},
	# Adaptação: clava usa o martelo de madeira (cabeça maciça + cabo longo).
	"clava": {
		"path": KAYKIT + "hammer_A.gltf", "hand": HAND_RIGHT,
		"scale": 1.0, "rot": Vector3(-90, 0, 0), "pos": Vector3.ZERO,
	},
	"adagas": {
		"path": KAYKIT + "dagger_A.gltf", "hand": HAND_RIGHT,
		"scale": 0.55, "rot": Vector3(-90, 0, 0), "pos": Vector3.ZERO,
		"dual": true,
	},
	"varinha": {
		"path": KAYKIT + "wand_A.gltf", "hand": HAND_RIGHT,
		"scale": 1.0, "rot": Vector3(-90, 0, 0), "pos": Vector3.ZERO,
	},
	# Adaptação: tridente usa a lança como haste; as três pontas são a
	# identidade da família no ícone e nas habilidades.
	"tridente": {
		"path": KAYKIT + "spear_A.gltf", "hand": HAND_RIGHT,
		"scale": 0.68, "rot": Vector3(-90, 0, 0), "pos": Vector3.ZERO,
	},
	# Arma extra legada do combate (não faz parte das nove oficiais).
	"cajado": {
		"path": KAYKIT + "staff_A.gltf", "hand": HAND_RIGHT,
		"scale": 0.85, "rot": Vector3(-90, 0, 0), "pos": Vector3.ZERO,
	},
}

var profile: PlayerProfile
## Controlador de combate opcional: mantém o modelo igual à arma em uso
## quando o jogador troca de slot de arma.
var combat: CombatController

var _skeleton: Skeleton3D
var _right: Node3D
var _left: Node3D
var _current := ""

## Liga ao personagem e cria os pontos de fixação nas mãos.
func setup(actor: Node, p_profile: PlayerProfile) -> void:
	profile = p_profile
	_skeleton = _find_skeleton(actor)
	if _skeleton == null:
		push_warning("WeaponAttachment: nenhum Skeleton3D encontrado no personagem.")
		return
	_right = _make_pivot(HAND_RIGHT)
	_left = _make_pivot(HAND_LEFT)
	_current = ""
	refresh()

## Reaplica a arma equipada na ficha (chamar quando o equipamento mudar).
func refresh() -> void:
	if profile == null or _right == null:
		return
	set_weapon(profile.equipped_weapon_id("arma_1"))

## A troca de slot em combate não altera a ficha; acompanha pelo controlador.
func _process(_delta: float) -> void:
	if combat != null and combat.weapon_id != _current:
		set_weapon(combat.weapon_id)

func set_weapon(family: String) -> void:
	if family == _current:
		return
	_current = family
	if _right != null:
		_clear(_right)
	if _left != null:
		_clear(_left)
	var def: Dictionary = MODELS.get(family, {})
	if def.is_empty():
		return
	var main_pivot := _left if str(def.get("hand", HAND_RIGHT)) == HAND_LEFT else _right
	_spawn(main_pivot, def)
	if bool(def.get("dual", false)) and _left != null and main_pivot != _left:
		_spawn(_left, def)

func current_family() -> String:
	return _current

## Quantos modelos estão presos às mãos (para testes e diagnóstico).
func attached_model_count() -> int:
	var count := 0
	if _right != null:
		count += _right.get_child_count()
	if _left != null:
		count += _left.get_child_count()
	return count

func _spawn(pivot: Node3D, def: Dictionary) -> void:
	if pivot == null:
		return
	var packed := load(str(def["path"])) as PackedScene
	if packed == null:
		push_warning("WeaponAttachment: modelo ausente %s" % str(def["path"]))
		return
	var model := packed.instantiate() as Node3D
	if model == null:
		return
	model.name = "WeaponModel"
	model.scale = Vector3.ONE * float(def.get("scale", 1.0))
	model.rotation_degrees = def.get("rot", Vector3.ZERO)
	model.position = def.get("pos", Vector3.ZERO)
	pivot.add_child(model)

func _clear(pivot: Node3D) -> void:
	for child in pivot.get_children():
		pivot.remove_child(child)
		child.queue_free()

func _make_pivot(bone: String) -> Node3D:
	var attachment := BoneAttachment3D.new()
	attachment.name = "Bone_" + bone
	attachment.bone_name = bone
	_skeleton.add_child(attachment)
	var pivot := Node3D.new()
	pivot.name = "WeaponPivot"
	attachment.add_child(pivot)
	return pivot

func _find_skeleton(node: Node) -> Skeleton3D:
	if node is Skeleton3D:
		return node as Skeleton3D
	for child in node.get_children():
		var found := _find_skeleton(child)
		if found != null:
			return found
	return null
