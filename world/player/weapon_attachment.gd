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

## Encaixes por família usados por monster_weapon.gd e pelas ferramentas
## (weapon_lab/grip_audit). Mantido localmente para compatibilidade.
const GRIPS := {
	"espada": {
		"path": KAYKIT + "sword_B.gltf", "hand": HAND_RIGHT,
		"scale": 0.82, "shaft": Vector3.UP, "up": Vector3.BACK,
		"roll": 0.0, "offset": Vector3(0.0, 0.02, 0.0),
	},
	"arco": {
		"path": KAYKIT + "bow_A_withString.gltf", "hand": HAND_LEFT,
		"scale": 0.80, "shaft": Vector3.RIGHT, "up": Vector3.BACK,
		"roll": 0.0, "offset": Vector3(0.0, 0.0, 0.0),
		"secondary": HAND_RIGHT, "secondary_offset": Vector3(0.0, 0.0, -0.18),
		"curl": 0.5, "grip_radius": 0.016,
	},
	"manoplas": {
		"path": KAYKIT + "fistweapon_A_stacked.gltf", "hand": HAND_RIGHT,
		"scale": 1.0, "shaft": Vector3.RIGHT, "up": Vector3.UP,
		"roll": 0.0, "offset": Vector3(0.0, -0.02, 0.02), "curl": 0.0,
	},
	"foice": {
		"path": KAYKIT + "halberd.gltf", "hand": HAND_RIGHT,
		"scale": 0.75, "shaft": Vector3.UP, "up": Vector3.BACK,
		"roll": 0.0, "offset": Vector3(0.0, 0.05, 0.0),
		"secondary": HAND_LEFT, "secondary_offset": Vector3(0.0, -0.35, 0.0),
	},
	"martelo": {
		# Martelo: cabeça larga e maciça (o martelo grande da prancha).
		"path": KAYKIT + "hammer_A.gltf", "hand": HAND_RIGHT,
		"scale": 0.90, "shaft": Vector3.UP, "up": Vector3.BACK,
		"roll": 0.0, "offset": Vector3(0.0, 0.04, 0.0),
	},
	"clava": {
		# Clava: corpo estreito e alongado, mais próximo de uma clava/moça.
		"path": KAYKIT + "hammer_C.gltf", "hand": HAND_RIGHT,
		"scale": 1.0, "shaft": Vector3.UP, "up": Vector3.BACK,
		"roll": 0.0, "offset": Vector3(0.0, 0.02, 0.0),
	},
	"adagas": {
		"path": KAYKIT + "dagger_A.gltf", "hand": HAND_RIGHT,
		"scale": 0.55, "shaft": Vector3.UP, "up": Vector3.BACK,
		"roll": 0.0, "offset": Vector3(0.0, 0.01, 0.0),
		"dual": true, "offhand_roll": 0.0,
	},
	"varinha": {
		"path": KAYKIT + "wand_A.gltf", "hand": HAND_RIGHT,
		"scale": 1.0, "shaft": Vector3.UP, "up": Vector3.BACK,
		"roll": 0.0, "offset": Vector3(0.0, 0.0, 0.01), "curl": 0.35,
	},
	"tridente": {
		"path": KAYKIT + "spear_A.gltf", "hand": HAND_RIGHT,
		"scale": 0.68, "shaft": Vector3.UP, "up": Vector3.BACK,
		"roll": 0.0, "offset": Vector3(0.0, 0.06, 0.0),
		"secondary": HAND_LEFT, "secondary_offset": Vector3(0.0, -0.45, 0.0),
	},
	"cajado": {
		"path": KAYKIT + "staff_A.gltf", "hand": HAND_RIGHT,
		"scale": 0.85, "shaft": Vector3.UP, "up": Vector3.BACK,
		"roll": 0.0, "offset": Vector3(0.0, 0.04, 0.0),
		"secondary": HAND_LEFT, "secondary_offset": Vector3(0.0, -0.32, 0.0),
	},
}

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
var _current_aura_key := ""

const ENCHANT_COLORS := {
	"fogo":    Color(1.0, 0.44, 0.12),
	"gelo":    Color(0.36, 0.88, 1.0),
	"raio":    Color(1.0, 0.92, 0.30),
	"sombrio": Color(0.76, 0.34, 1.0),
}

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
	var fam := combat.weapon_id if (combat != null and combat.weapon_id != "") else profile.equipped_weapon_id("arma_1")
	set_weapon(fam, true)

## A troca de slot em combate não altera a ficha; acompanha pelo controlador.
func _process(_delta: float) -> void:
	if combat != null and combat.weapon_id != _current:
		set_weapon(combat.weapon_id)

func _aura_signature(family: String) -> String:
	if profile == null or family == "":
		return ""
	var mods := profile.weapon_combat_mods_for(family)
	var ench := String(mods.get("encantamento", ""))
	var rank := int(mods.get("forja_grau", 0))
	return "%s|%d" % [ench, rank]

func set_weapon(family: String, force: bool = false) -> void:
	var sig := _aura_signature(family)
	if not force and family == _current and sig == _current_aura_key:
		return
	_current = family
	_current_aura_key = sig
	if _right != null:
		_clear(_right)
	if _left != null:
		_clear(_left)
	var def: Dictionary = MODELS.get(family, {})
	if def.is_empty():
		return
	var main_pivot := _left if str(def.get("hand", HAND_RIGHT)) == HAND_LEFT else _right
	_spawn(main_pivot, def, family)
	if bool(def.get("dual", false)) and _left != null and main_pivot != _left:
		_spawn(_left, def, family)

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

func _spawn(pivot: Node3D, def: Dictionary, family: String = "") -> void:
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
	_attach_elemental_aura(model, family)

func _attach_elemental_aura(model: Node3D, family: String) -> void:
	if profile == null or family == "":
		return
	var mods := profile.weapon_combat_mods_for(family)
	var ench := String(mods.get("encantamento", ""))
	var rank := int(mods.get("forja_grau", 0))
	if ench == "" and rank < 3:
		return
	var aura_col: Color = ENCHANT_COLORS.get(ench, Color(1.0, 0.88, 0.48)) as Color
	var is_ench := ench != ""

	# Núcleo luminoso ao longo da lâmina + luz sutil elemental
	var core := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.025 if is_ench else 0.016
	cyl.bottom_radius = 0.055 if is_ench else 0.036
	cyl.height = 0.95
	cyl.radial_segments = 8
	core.mesh = cyl
	var cmat := StandardMaterial3D.new()
	cmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	cmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	cmat.albedo_color = Color(aura_col.r, aura_col.g, aura_col.b, 0.36 if is_ench else 0.20)
	cmat.emission_enabled = true
	cmat.emission = aura_col
	cmat.emission_energy_multiplier = 3.2 if is_ench else 1.8
	core.material_override = cmat
	core.position = Vector3(0.0, 0.65, 0.0)
	core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	model.add_child(core)

	var lt := OmniLight3D.new()
	lt.light_color = aura_col
	lt.light_energy = 1.25 if is_ench else 0.65
	lt.omni_range = 3.4 if is_ench else 2.2
	lt.shadow_enabled = false
	lt.position = Vector3(0.0, 0.72, 0.0)
	model.add_child(lt)

	# Partículas elementais emanando continuamente da lâmina encantada!
	if is_ench:
		var pmat := ParticleProcessMaterial.new()
		pmat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
		pmat.emission_box_extents = Vector3(0.08, 0.42, 0.08)
		pmat.direction = Vector3(0.0, 1.0, 0.0)
		pmat.spread = 35.0
		pmat.initial_velocity_min = 0.35
		pmat.initial_velocity_max = 0.95
		pmat.gravity = Vector3(0.0, 0.8, 0.0) if ench == "fogo" or ench == "sombrio" else Vector3(0.0, -0.4, 0.0)
		pmat.scale_min = 0.04
		pmat.scale_max = 0.11
		pmat.color = aura_col
		var qmat := StandardMaterial3D.new()
		qmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		qmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		qmat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		qmat.albedo_color = aura_col.lightened(0.25)
		qmat.emission_enabled = true
		qmat.emission = aura_col
		qmat.emission_energy_multiplier = 3.0
		var qm := QuadMesh.new()
		qm.size = Vector2(0.10, 0.10)
		qm.material = qmat
		var gp := GPUParticles3D.new()
		gp.amount = 14
		gp.lifetime = 0.65
		gp.process_material = pmat
		gp.draw_pass_1 = qm
		gp.position = Vector3(0.0, 0.68, 0.0)
		gp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		model.add_child(gp)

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
