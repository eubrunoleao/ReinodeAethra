class_name GripPoseModifier
extends SkeletonModifier3D
## Ajuste procedural dos dedos em torno do cabo da arma.
##
## É um SkeletonModifier3D: roda DEPOIS da animação e não acumula entre
## quadros (a pose avaliada é recalculada a cada frame). Usa CCD simples e
## autolimitado: cada falange gira no máximo alguns graus por frame na
## direção que aproxima a ponta do dedo da superfície do cabo. Quando o dedo
## já está no lugar, o ângulo necessário cai a zero e nada é alterado.
##
## O alvo é um segmento de reta (o cabo) no espaço do Skeleton3D; a mão
## aberta/fechada da animação continua sendo a base.

## Peso geral 0..1 (0 desliga).
var curl := 0.0
## Extremidades do cabo, no espaço local do Skeleton3D.
var handle_from := Vector3.ZERO
var handle_to := Vector3.ZERO
## Raio do cabo, no espaço do Skeleton3D.
var handle_radius := 0.02
## Lado da mão: "l" ou "r".
var side := "r"
## Ângulo máximo por falange por frame, em graus.
var max_step_degrees := 10.0

var _debug_printed := false
var _debug_old_printed := false

## Compatibilidade: em algumas versões o motor ainda despacha pelo virtual
## antigo. Delegar mantém o mesmo comportamento nas duas rotas.
func _process_modification() -> void:
	if not _debug_old_printed:
		_debug_old_printed = true
		print("GRIP_MODIFIER_OLD_RUN side=%s curl=%.2f" % [side, curl])
	_process_modification_with_delta(1.0 / 60.0)

const FINGERS := {
	"index": ["index_01", "index_02", "index_03", "index_04_leaf"],
	"middle": ["middle_01", "middle_02", "middle_03", "middle_04_leaf"],
	"ring": ["ring_01", "ring_02", "ring_03", "ring_04_leaf"],
	"pinky": ["pinky_01", "pinky_02", "pinky_03", "pinky_04_leaf"],
	"thumb": ["thumb_01", "thumb_02", "thumb_03", "thumb_04_leaf"],
}

func _process_modification_with_delta(_delta: float) -> void:
	if curl <= 0.01:
		return
	var skeleton := get_skeleton()
	if skeleton == null:
		return
	if not _debug_printed:
		_debug_printed = true
		print("GRIP_MODIFIER_RUN side=%s curl=%.2f skeleton=%s" % [side, curl, skeleton.name])
	for finger in FINGERS:
		_solve_finger(skeleton, finger)

func _solve_finger(skeleton: Skeleton3D, finger: String) -> void:
	var chain: Array[int] = []
	for base in FINGERS[finger]:
		var index := skeleton.find_bone(str(base) + "_" + side)
		if index >= 0:
			chain.append(index)
	if chain.size() < 2:
		return
	var tip_index: int = chain[chain.size() - 1]
	var weight := curl * (0.55 if finger == "thumb" else 1.0)
	var max_step := deg_to_rad(max_step_degrees) * weight
	for joint_slot in range(chain.size() - 1, -1, -1):
		var joint_index: int = chain[joint_slot]
		var joint := skeleton.get_bone_global_pose(joint_index)
		var tip := skeleton.get_bone_global_pose(tip_index).origin
		var closest := Geometry3D.get_closest_point_to_segment(tip, handle_from, handle_to)
		var radial := tip - closest
		if radial.length() < 0.0001:
			radial = joint.origin - closest
		if radial.length() < 0.0001:
			continue
		var target := closest + radial.normalized() * handle_radius
		var from := tip - joint.origin
		var to := target - joint.origin
		if from.length() < 0.0001 or to.length() < 0.0001:
			continue
		var axis := from.cross(to)
		if axis.length() < 0.0001:
			continue
		var angle := clampf(from.angle_to(to), -max_step, max_step)
		if absf(angle) < 0.0001:
			continue
		var rotation := Basis(axis.normalized(), angle)
		var parent_index := skeleton.get_bone_parent(joint_index)
		var parent_basis := Basis.IDENTITY
		if parent_index >= 0:
			parent_basis = skeleton.get_bone_global_pose(parent_index).basis
		var new_global := rotation * joint.basis
		var new_local := parent_basis.inverse() * new_global
		skeleton.set_bone_pose_rotation(joint_index, new_local.get_rotation_quaternion())
