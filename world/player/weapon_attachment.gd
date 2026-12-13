class_name WeaponAttachment
extends Node3D
## Prende o modelo 3D da arma à mão do personagem com empunhadura anatômica.
##
## Por que não usar só BoneAttachment3D + offset fixo:
## - o osso da mão carrega a escala NÃO uniforme do nó "Modelo" de cada raça
##   (ex.: anão 0,86/0,72/0,86), o que esticava/achatava a arma;
## - um offset universal não respeita a geometria de cada família.
##
## Solução:
## 1. o referencial da empunhadura é derivado dos próprios ossos da mão
##    (palma, linha dos nós dos dedos e normal da palma), então acompanha
##    qualquer animação e qualquer raça;
## 2. o pivô da arma é top_level e recebe um Transform3D global com escala
##    UNIFORME calculada a partir da escala do corpo;
## 3. cada família tem seu próprio perfil (eixo do cabo, eixo de rolagem,
##    escala, offset, mão de apoio e ponto de apoio);
## 4. armas de duas mãos usam TwoBoneIK3D para a mão secundária alcançar o
##    cabo sem sair da animação.
##
## Modelos: assets/weapons/kaykit (KayKit Fantasy Weapons Bits, CC0).

const HAND_RIGHT := "hand_r"
const HAND_LEFT := "hand_l"

## O cabo fica no vazio da palma, um pouco atrás dos nós dos dedos e à frente
## da superfície da palma (em metros, antes da escala da raça).
const PALM_INSET := 0.035
const PALM_DEPTH := 0.012

const KAYKIT := "res://assets/weapons/kaykit/"

## Perfis por família. Campos:
##   path        modelo glTF;
##   hand        mão principal;
##   scale       escala base da arma;
##   shaft       eixo do modelo que coincide com o cabo (eixo da empunhadura);
##   up          eixo do modelo que coincide com a normal da palma;
##   roll        giro em graus em torno do cabo;
##   offset      deslocamento no referencial da empunhadura
##               (x = através da palma, y = ao longo do cabo, z = normal da palma);
##   secondary   mão de apoio (opcional);
##   secondary_offset  ponto de apoio no espaço local do modelo da arma;
##   offhand_roll      rolagem da arma da mão secundária (adagas duplas);
##   dual        a mesma família é empunhada nas duas mãos.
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
		"curl": 0.35, "grip_radius": 0.016,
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
		"path": KAYKIT + "hammer_C.gltf", "hand": HAND_RIGHT,
		"scale": 0.90, "shaft": Vector3.UP, "up": Vector3.BACK,
		"roll": 0.0, "offset": Vector3(0.0, 0.04, 0.0),
		"secondary": HAND_LEFT, "secondary_offset": Vector3(0.0, -0.14, 0.0),
	},
	"clava": {
		"path": KAYKIT + "hammer_A.gltf", "hand": HAND_RIGHT,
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

var profile: PlayerProfile
## Controlador de combate opcional: mantém o modelo igual à arma em uso
## quando o jogador troca de slot de arma.
var combat: CombatController

var _skeleton: Skeleton3D
var _pivots: Dictionary = {}          # String(hand) -> Node3D (top_level)
var _hand_profiles: Dictionary = {}   # String(hand) -> Dictionary
var _current := ""
var _race_scale := 1.0
var _primary_grip := Transform3D.IDENTITY

## Rigs de IK por lado ("l"/"r"): {ik, target, pole}. Só o lado da mão de
## apoio fica ativo; o outro é mantido em influência zero.
var _iks: Dictionary = {}
var _ik_active_side := ""
var _ik_weight := 0.0
var _ik_wanted := 0.0
## Modificadores de pose dos dedos por lado ("l"/"r").
var _grip_modifiers: Dictionary = {}

func setup(actor: Node, p_profile: PlayerProfile) -> void:
	profile = p_profile
	_skeleton = _find_skeleton(actor)
	if _skeleton == null:
		push_warning("WeaponAttachment: nenhum Skeleton3D encontrado no personagem.")
		return
	# Escala uniforme a partir do volume do corpo: compensa o "Modelo" de
	# cada raça sem herdar sua deformação não uniforme.
	var body_scale := _skeleton.global_transform.basis.get_scale()
	_race_scale = clampf(pow(absf(body_scale.x * body_scale.y * body_scale.z), 1.0 / 3.0), 0.78, 1.15)
	_build_ik()
	_build_grip_pose()
	_current = ""
	refresh()

## Reaplica a arma equipada na ficha (chamar quando o equipamento mudar).
func refresh() -> void:
	if profile == null or _skeleton == null:
		return
	set_weapon(profile.equipped_weapon_id("arma_1"))

## A troca de slot em combate não altera a ficha; acompanha pelo controlador.
func _process(delta: float) -> void:
	if _skeleton == null:
		return
	if combat != null and combat.weapon_id != _current:
		set_weapon(combat.weapon_id)
	for hand in _pivots:
		_update_pivot(str(hand))
	_update_ik(delta)
	_update_grip_pose()

func set_weapon(family: String) -> void:
	if family == _current:
		return
	_current = family
	_clear_models()
	_hand_profiles.clear()
	_ik_wanted = 0.0
	var def: Dictionary = GRIPS.get(family, {})
	if def.is_empty() or _skeleton == null:
		return
	_attach(HAND_RIGHT if str(def.get("hand", HAND_RIGHT)) == HAND_RIGHT else HAND_LEFT, def)
	if bool(def.get("dual", false)):
		var other := HAND_LEFT if str(def.get("hand", HAND_RIGHT)) == HAND_RIGHT else HAND_RIGHT
		_attach(other, def)
	if str(def.get("secondary", "")) != "":
		_ik_wanted = 1.0
		_ik_active_side = "r" if str(def.get("secondary", "")).ends_with("_r") else "l"

func current_family() -> String:
	return _current

## Quantos modelos estão presos às mãos (para testes e diagnóstico).
func attached_model_count() -> int:
	var count := 0
	for hand in _pivots:
		count += (_pivots[hand] as Node3D).get_child_count()
	return count

# --- Fixação ---------------------------------------------------------------

func _attach(hand: String, def: Dictionary) -> void:
	var pivot := _pivot_for(hand)
	_hand_profiles[hand] = def
	var packed := load(str(def["path"])) as PackedScene
	if packed == null:
		push_warning("WeaponAttachment: modelo ausente %s" % str(def["path"]))
		return
	var model := packed.instantiate() as Node3D
	if model == null:
		return
	model.name = "WeaponModel_" + hand
	# A orientação e a escala vêm do pivô; o modelo fica em identidade.
	pivot.add_child(model)

func _pivot_for(hand: String) -> Node3D:
	if _pivots.has(hand) and is_instance_valid(_pivots[hand]):
		return _pivots[hand]
	var pivot := Node3D.new()
	pivot.name = "Grip_" + hand
	# Não herda transformação do corpo: a pegada é resolvida por frame.
	pivot.top_level = true
	add_child(pivot)
	_pivots[hand] = pivot
	return pivot

func _clear_models() -> void:
	for hand in _pivots:
		var pivot: Node3D = _pivots[hand]
		if not is_instance_valid(pivot):
			continue
		for child in pivot.get_children():
			pivot.remove_child(child)
			child.queue_free()

## Referencial da palma a partir dos ossos reais:
## - origem: centro dos quatro nós dos dedos;
## - eixo Y (cabo): do dedo mínimo para o indicador (por onde a lâmina sai);
## - eixo Z (normal): perpendicular à palma, apontando para o lado da palma;
## - eixo X: completado pela base ortonormal.
func _hand_frame(hand: String) -> Dictionary:
	var side := "r" if hand.ends_with("_r") else "l"
	var p_hand := _bone_world("hand_" + side)
	var p_index := _bone_world("index_01_" + side)
	var p_middle := _bone_world("middle_01_" + side)
	var p_ring := _bone_world("ring_01_" + side)
	var p_pinky := _bone_world("pinky_01_" + side)
	var knuckles := (p_index + p_middle + p_ring + p_pinky) * 0.25
	var knuckle := (p_index - p_pinky)
	if knuckle.length_squared() < 0.000001:
		knuckle = Vector3.UP
	knuckle = knuckle.normalized()
	var fingers := (p_middle - p_hand)
	if fingers.length_squared() < 0.000001:
		fingers = Vector3.FORWARD
	fingers = fingers.normalized()
	var palm_normal := knuckle.cross(fingers)
	if side == "l":
		palm_normal = -palm_normal
	if palm_normal.length_squared() < 0.000001:
		palm_normal = Vector3.RIGHT
	palm_normal = palm_normal.normalized()
	var x_axis := knuckle.cross(palm_normal).normalized()
	palm_normal = x_axis.cross(knuckle).normalized()
	# Vazio da palma: atrás dos nós e no lado da palma.
	var palm := knuckles - fingers * PALM_INSET * _race_scale \
		+ palm_normal * PALM_DEPTH * _race_scale
	return {
		"origin": palm,
		"x": x_axis,
		"y": knuckle,
		"z": palm_normal,
	}

func _update_pivot(hand: String) -> void:
	var def: Dictionary = _hand_profiles.get(hand, {})
	if def.is_empty():
		return
	var pivot: Node3D = _pivots.get(hand)
	if pivot == null or not is_instance_valid(pivot):
		return
	var frame := _hand_frame(hand)
	var target := Basis(frame["x"], frame["y"], frame["z"])
	var source := _source_basis(def)
	var roll := float(def.get("roll", 0.0))
	if hand == HAND_LEFT and def.has("offhand_roll"):
		roll = float(def["offhand_roll"])
	var grip_rotation := target * source.transposed()
	grip_rotation = grip_rotation * Basis(Vector3.UP, deg_to_rad(roll))
	var scale_factor := float(def.get("scale", 1.0)) * _race_scale
	var offset: Vector3 = def.get("offset", Vector3.ZERO) * scale_factor
	var origin: Vector3 = frame["origin"] + target * offset
	pivot.global_transform = Transform3D(grip_rotation * scale_factor, origin)
	if hand == str(def.get("hand", HAND_RIGHT)):
		_primary_grip = pivot.global_transform

## Base ortonormal dos eixos do modelo: Y = cabo, Z = face/plano.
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
	var across := shaft.cross(up).normalized()
	return Basis(across, shaft, up)

# --- IK da segunda mão -------------------------------------------------------

func _build_ik() -> void:
	for side in ["l", "r"]:
		if _skeleton.find_bone("hand_" + side) < 0 \
				or _skeleton.find_bone("lowerarm_" + side) < 0 \
				or _skeleton.find_bone("upperarm_" + side) < 0:
			continue
		var target := Marker3D.new()
		target.name = "SecondaryHandTarget_" + side
		add_child(target)
		var pole := Marker3D.new()
		pole.name = "SecondaryHandPole_" + side
		add_child(pole)
		var ik := TwoBoneIK3D.new()
		ik.name = "SecondaryHandIK_" + side
		_skeleton.add_child(ik)
		ik.setting_count = 1
		ik.set_root_bone_name(0, "upperarm_" + side)
		ik.set_middle_bone_name(0, "lowerarm_" + side)
		ik.set_end_bone_name(0, "hand_" + side)
		ik.set_target_node(0, ik.get_path_to(target))
		ik.set_pole_node(0, ik.get_path_to(pole))
		ik.set_use_virtual_end(0, false)
		ik.influence = 0.0
		_iks[side] = {"ik": ik, "target": target, "pole": pole}

func _update_ik(delta: float) -> void:
	if _iks.is_empty():
		return
	_ik_weight = move_toward(_ik_weight, _ik_wanted, delta * 8.0)
	for side in _iks:
		var modifier: TwoBoneIK3D = _iks[side]["ik"]
		modifier.influence = _ik_weight if side == _ik_active_side else 0.0
	if _ik_weight <= 0.001 or not _iks.has(_ik_active_side):
		return
	var rig: Dictionary = _iks[_ik_active_side]
	var def: Dictionary = GRIPS.get(_current, {})
	var secondary := str(def.get("secondary", ""))
	if secondary == "":
		return
	var local_point: Vector3 = def.get("secondary_offset", Vector3.ZERO)
	var desired_palm := _primary_grip * local_point
	var side := "r" if secondary.ends_with("_r") else "l"
	var hand_pos := _bone_world("hand_" + side)
	var middle_pos := _bone_world("middle_01_" + side)
	var wrist_target := desired_palm - (middle_pos - hand_pos)
	var shoulder := _bone_world("upperarm_" + side)
	var elbow := _bone_world("lowerarm_" + side)
	var reach := (elbow - shoulder).length() + (hand_pos - elbow).length()
	var to_target := wrist_target - shoulder
	if to_target.length() > reach * 0.97 and to_target.length() > 0.0001:
		wrist_target = shoulder + to_target.normalized() * reach * 0.97
	(rig["target"] as Marker3D).global_position = wrist_target
	var body := global_transform.basis
	var outward := 1.0 if side == "l" else -1.0
	var pole := shoulder + body.x.normalized() * 0.55 * outward \
		- body.z.normalized() * 0.20 - Vector3.UP * 0.12
	(rig["pole"] as Marker3D).global_position = pole

# --- Pose dos dedos ---------------------------------------------------------

func _build_grip_pose() -> void:
	for side in ["l", "r"]:
		var modifier := GripPoseModifier.new()
		modifier.name = "GripPose_" + side
		modifier.side = side
		modifier.curl = 0.0
		_skeleton.add_child(modifier)
		_grip_modifiers[side] = modifier

## Atualiza o alvo dos dedos no cabo. Roda depois do pivô e do IK; o
## modificador aplica a correção no próximo avanço do esqueleto.
func _update_grip_pose() -> void:
	for side in _grip_modifiers:
		(_grip_modifiers[side] as GripPoseModifier).curl = 0.0
	var def: Dictionary = GRIPS.get(_current, {})
	if def.is_empty():
		return
	for hand in _pivots:
		var pivot: Node3D = _pivots[hand]
		if pivot == null or pivot.get_child_count() == 0:
			continue
		_configure_grip(str(hand), pivot.global_transform, Vector3.ZERO, def)
	var secondary := str(def.get("secondary", ""))
	if secondary != "":
		_configure_grip(secondary, _primary_grip,
			def.get("secondary_offset", Vector3.ZERO), def)

func _configure_grip(hand: String, grip_transform: Transform3D, center: Vector3,
		def: Dictionary) -> void:
	var side := "r" if hand.ends_with("_r") else "l"
	var modifier: GripPoseModifier = _grip_modifiers.get(side)
	if modifier == null:
		return
	var shaft: Vector3 = def.get("shaft", Vector3.UP)
	if shaft.length_squared() < 0.000001:
		shaft = Vector3.UP
	shaft = shaft.normalized()
	var from := grip_transform * (center - shaft * 0.06)
	var to := grip_transform * (center + shaft * 0.10)
	modifier.handle_from = _to_skeleton_space(from)
	modifier.handle_to = _to_skeleton_space(to)
	modifier.handle_radius = float(def.get("grip_radius", 0.022)) \
		* float(def.get("scale", 1.0)) * _race_scale
	modifier.curl = float(def.get("curl", 0.7))

func _to_skeleton_space(world_point: Vector3) -> Vector3:
	return _skeleton.global_transform.affine_inverse() * world_point

# --- Auxiliares -------------------------------------------------------------

func _bone_world(bone_name: String) -> Vector3:
	var index := _skeleton.find_bone(bone_name)
	if index < 0:
		return _skeleton.global_position
	return (_skeleton.global_transform * _skeleton.get_bone_global_pose(index)).origin

func _find_skeleton(node: Node) -> Skeleton3D:
	if node is Skeleton3D:
		return node as Skeleton3D
	for child in node.get_children():
		var found := _find_skeleton(child)
		if found != null:
			return found
	return null
