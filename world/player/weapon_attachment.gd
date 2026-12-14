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
## 4. armas de duas mãos usam IK analítico de dois ossos para a mão
##    secundária alcançar o cabo;
## 5. os dedos são fechados por CCD leve em torno do cabo (GripSolver).
##
## Modelos: assets/weapons/kaykit (KayKit Fantasy Weapons Bits, CC0).

const HAND_RIGHT := "hand_r"
const HAND_LEFT := "hand_l"

const KAYKIT := "res://assets/weapons/kaykit/"

## O cabo fica no vazio da palma, um pouco atrás dos nós dos dedos e à frente
## da superfície da palma (em metros, antes da escala da raça).
const PALM_INSET := 0.035
const PALM_DEPTH := 0.012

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
##   curl        intensidade do fechamento dos dedos (0 desliga);
##   grip_radius raio aproximado do cabo para o CCD dos dedos;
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
## IK da mão de apoio: rampa de peso e último alvo (para soltar suave).
var _ik_active_side := ""
var _ik_weight := 0.0
var _ik_wanted := 0.0
var _last_ik_pole := Vector3.ZERO
var _last_ik_target := Vector3.ZERO
## Diagnóstico: erro entre a palma de apoio e o ponto desejado no cabo.
var _last_ik_error := 0.0
## Diagnóstico: erro entre o punho e o alvo já limitado ao alcance.
var _last_ik_wrist_error := 0.0
## Diagnóstico: o alvo desejado ficou além do alcance do braço.
var _last_ik_clamped := false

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
	var primary := HAND_RIGHT if str(def.get("hand", HAND_RIGHT)) == HAND_RIGHT else HAND_LEFT
	_attach(primary, def)
	if bool(def.get("dual", false)):
		_attach(HAND_LEFT if primary == HAND_RIGHT else HAND_RIGHT, def)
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

## Erro da última solução de IK (metros). Útil para QA.
func secondary_ik_error() -> float:
	return _last_ik_error

## Erro do punho em relação ao alvo já limitado ao alcance.
func secondary_ik_wrist_error() -> float:
	return _last_ik_wrist_error

## O alvo desejado ficou além do alcance do braço?
func secondary_ik_clamped() -> bool:
	return _last_ik_clamped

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
## - origem: vazio da palma (atrás dos nós dos dedos);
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

# --- IK da segunda mão ------------------------------------------------------

func _update_ik(delta: float) -> void:
	_ik_weight = move_toward(_ik_weight, _ik_wanted, delta * 8.0)
	if _ik_weight <= 0.001 or _ik_active_side == "":
		return
	var side := _ik_active_side
	var def: Dictionary = GRIPS.get(_current, {})
	var secondary := str(def.get("secondary", ""))
	if secondary == "":
		# Solta o IK suavemente de volta para a animação.
		GripSolver.solve_two_bone(_skeleton, "upperarm_" + side, "lowerarm_" + side,
			"hand_" + side, _last_ik_target, _last_ik_pole, _ik_weight)
		return
	var desired_palm := _primary_grip * (def.get("secondary_offset", Vector3.ZERO) as Vector3)
	# O IK é resolvido no espaço do esqueleto: o mundo pode ter escala não
	# uniforme (corpo de cada raça), o que distorce distâncias e círculos.
	var inverse := _skeleton.global_transform.affine_inverse()
	var desired_palm_local := inverse * desired_palm
	var shoulder := _bone_pose("upperarm_" + side).origin
	var outward := 1.0 if side == "l" else -1.0
	var pole := shoulder + Vector3(0.55 * outward, -0.12, -0.20)
	_last_ik_pole = pole
	for _iteration in 4:
		var hand_pos := _bone_pose("hand_" + side).origin
		var middle_pos := _bone_pose("middle_01_" + side).origin
		var wrist_target := desired_palm_local - (middle_pos - hand_pos)
		var elbow := _bone_pose("lowerarm_" + side).origin
		var reach := (elbow - shoulder).length() + (hand_pos - elbow).length()
		var to_target := wrist_target - shoulder
		_last_ik_clamped = to_target.length() > reach * 0.97
		if _last_ik_clamped and to_target.length() > 0.0001:
			wrist_target = shoulder + to_target.normalized() * reach * 0.97
		GripSolver.solve_two_bone(_skeleton, "upperarm_" + side, "lowerarm_" + side,
			"hand_" + side, wrist_target, pole, _ik_weight)
		_last_ik_wrist_error = _bone_pose("hand_" + side).origin.distance_to(wrist_target)
	_last_ik_target = desired_palm_local
	_last_ik_error = _bone_pose("middle_01_" + side).origin.distance_to(desired_palm_local)

# --- Pose dos dedos --------------------------------------------------------

func _update_grip_pose() -> void:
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
	var shaft: Vector3 = def.get("shaft", Vector3.UP)
	if shaft.length_squared() < 0.000001:
		shaft = Vector3.UP
	shaft = shaft.normalized()
	var from := grip_transform * (center - shaft * 0.06)
	var to := grip_transform * (center + shaft * 0.10)
	var radius := float(def.get("grip_radius", 0.022)) \
		* float(def.get("scale", 1.0)) * _race_scale
	var curl := float(def.get("curl", 0.7))
	GripSolver.curl_fingers(_skeleton, side, _to_skeleton_space(from),
		_to_skeleton_space(to), radius, curl)

func _to_skeleton_space(world_point: Vector3) -> Vector3:
	return _skeleton.global_transform.affine_inverse() * world_point

# --- Auxiliares -------------------------------------------------------------

func _bone_world(bone_name: String) -> Vector3:
	var index := _skeleton.find_bone(bone_name)
	if index < 0:
		return _skeleton.global_position
	return (_skeleton.global_transform * _skeleton.get_bone_global_pose(index)).origin

func _bone_pose(bone_name: String) -> Transform3D:
	var index := _skeleton.find_bone(bone_name)
	if index < 0:
		return Transform3D.IDENTITY
	return _skeleton.get_bone_global_pose(index)

func _find_skeleton(node: Node) -> Skeleton3D:
	if node is Skeleton3D:
		return node as Skeleton3D
	for child in node.get_children():
		var found := _find_skeleton(child)
		if found != null:
			return found
	return null
