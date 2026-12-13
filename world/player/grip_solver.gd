class_name GripSolver
extends RefCounted
## Soluções procedurais de empunhadura aplicadas diretamente no Skeleton3D,
## depois da animação (o WeaponAttachment processa após o AnimationPlayer).
##
## Por que não SkeletonModifier3D: neste projeto o modificador não é
## despachado pelo esqueleto em execução. As funções abaixo escrevem a pose
## local diretamente; a animação do quadro seguinte sobrescreve tudo, então
## não há acúmulo entre quadros.
##
## Tudo trabalha no espaço local do Skeleton3D ("global pose" do Godot).

const FINGERS := {
	"index": ["index_01", "index_02", "index_03", "index_04_leaf"],
	"middle": ["middle_01", "middle_02", "middle_03", "middle_04_leaf"],
	"ring": ["ring_01", "ring_02", "ring_03", "ring_04_leaf"],
	"pinky": ["pinky_01", "pinky_02", "pinky_03", "pinky_04_leaf"],
	"thumb": ["thumb_01", "thumb_02", "thumb_03", "thumb_04_leaf"],
}

## Fecha os dedos em torno de um cabo (segmento) com CCD leve e
## autolimitado: o ângulo de cada falange cai a zero quando a ponta chega
## à superfície. weight 0 desliga; 1 fecha o quanto a geometria permitir.
static func curl_fingers(skeleton: Skeleton3D, side: String, handle_from: Vector3,
		handle_to: Vector3, handle_radius: float, weight: float,
		max_step_degrees := 30.0) -> void:
	if skeleton == null or weight <= 0.01:
		return
	# A animação reinicia os dedos a cada quadro, então o CCD precisa
	# convergir dentro do MESMO quadro (várias passadas).
	for pass_index in 3:
		for finger in FINGERS:
			var chain: Array[int] = []
			for base in FINGERS[finger]:
				var index := skeleton.find_bone(str(base) + "_" + side)
				if index >= 0:
					chain.append(index)
			if chain.size() < 2:
				continue
			var tip_index: int = chain[chain.size() - 1]
			var finger_weight := weight * (0.55 if finger == "thumb" else 1.0)
			var max_step := deg_to_rad(max_step_degrees) * finger_weight
			for slot in range(chain.size() - 1, -1, -1):
				var joint_index: int = chain[slot]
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
				var parent_basis := Basis.IDENTITY
				var parent_index := skeleton.get_bone_parent(joint_index)
				if parent_index >= 0:
					parent_basis = skeleton.get_bone_global_pose(parent_index).basis
				var new_local := parent_basis.inverse() * (rotation * joint.basis)
				skeleton.set_bone_pose_rotation(joint_index, new_local.get_rotation_quaternion())

## IK analítico de dois ossos: coloca a origem do osso final em target,
## mantendo o cotovelo no lado indicado por pole. weight mistura com a pose
## animada (0 = animação pura, 1 = IK completo).
static func solve_two_bone(skeleton: Skeleton3D, root_name: String, mid_name: String,
		end_name: String, target: Vector3, pole: Vector3, weight := 1.0) -> bool:
	if skeleton == null or weight <= 0.01:
		return false
	var root := skeleton.find_bone(root_name)
	var mid := skeleton.find_bone(mid_name)
	var end := skeleton.find_bone(end_name)
	if root < 0 or mid < 0 or end < 0:
		return false
	var root_pose := skeleton.get_bone_global_pose(root)
	var mid_pose := skeleton.get_bone_global_pose(mid)
	var end_pose := skeleton.get_bone_global_pose(end)
	var a := (mid_pose.origin - root_pose.origin).length()
	var b := (end_pose.origin - mid_pose.origin).length()
	if a < 0.0001 or b < 0.0001:
		return false
	var to_target := target - root_pose.origin
	var distance := clampf(to_target.length(), absf(a - b) + 0.001, a + b - 0.001)
	if distance < 0.001:
		return false
	var direction := to_target.normalized()
	var x := (a * a - b * b + distance * distance) / (2.0 * distance)
	var height := sqrt(maxf(a * a - x * x, 0.0))
	var base := root_pose.origin + direction * x
	var pole_direction := pole - root_pose.origin
	pole_direction -= direction * pole_direction.dot(direction)
	if pole_direction.length() < 0.0001:
		pole_direction = direction.cross(Vector3.UP)
		if pole_direction.length() < 0.0001:
			pole_direction = direction.cross(Vector3.RIGHT)
	var elbow := base + pole_direction.normalized() * height
	_aim(skeleton, root, mid, elbow, weight)
	_aim(skeleton, mid, end, target, weight)
	return true

## Gira um osso para que o osso filho aponte para target.
static func _aim(skeleton: Skeleton3D, bone_index: int, child_index: int,
		target: Vector3, weight: float) -> void:
	var joint := skeleton.get_bone_global_pose(bone_index)
	var child := skeleton.get_bone_global_pose(child_index)
	var from := child.origin - joint.origin
	var to := target - joint.origin
	if from.length() < 0.0001 or to.length() < 0.0001:
		return
	var arc := Quaternion(from.normalized(), to.normalized())
	var parent_basis := Basis.IDENTITY
	var parent_index := skeleton.get_bone_parent(bone_index)
	if parent_index >= 0:
		parent_basis = skeleton.get_bone_global_pose(parent_index).basis
	var new_global := Basis(arc) * joint.basis
	var new_local := parent_basis.inverse() * new_global
	var original := skeleton.get_bone_pose_rotation(bone_index)
	skeleton.set_bone_pose_rotation(bone_index,
		original.slerp(new_local.get_rotation_quaternion(), weight))
