extends Node3D
## Sonda mínima de SkeletonModifier3D: verifica registro, modo de processamento
## e avanço do esqueleto. Escreve res://docs/modifier_probe.txt.

const OUT := "res://docs/modifier_probe.txt"
const CHARACTER := "res://characters/humano/humano_masculino.tscn"

var lines: Array[String] = []

func _ready() -> void:
	var character := load(CHARACTER).instantiate() as Node3D
	add_child(character)
	var skeleton := _find_skeleton(character)
	var anim := _find_anim(character)
	lines.append("skeleton=%s anim=%s" % [skeleton, anim])
	if skeleton == null:
		_finish()
		return
	var modifier := GripPoseModifier.new()
	modifier.name = "Probe"
	modifier.side = "r"
	modifier.handle_from = Vector3.ZERO
	modifier.handle_to = Vector3.UP * 0.2
	modifier.handle_radius = 0.02
	skeleton.add_child(modifier)
	modifier.modification_processed.connect(func() -> void: print("MOD_SIGNAL_PROCESSED"))
	await get_tree().process_frame
	lines.append("no_arvore=%s obtem_skeleton=%s modo=%d" % [
		modifier.is_inside_tree(), str(modifier.get_skeleton()), skeleton.modifier_callback_mode_process])
	if anim != null:
		anim.play("UAL1/Idle")
		anim.speed_scale = 1.0
	lines.append("influencia=%.2f ativo=%s processa_interno=%s fisico_interno=%s" % [
		modifier.influence, str(modifier.active),
		str(skeleton.is_processing_internal()), str(skeleton.is_physics_processing_internal())])
	var index := skeleton.find_bone("index_01_r")
	var before := skeleton.get_bone_pose_rotation(index) if index >= 0 else Quaternion()
	modifier.curl = 1.0
	# Modo normal (idle): deixa o AnimationMixer avançar.
	for i in 5:
		await get_tree().process_frame
	var after_idle := skeleton.get_bone_pose_rotation(index) if index >= 0 else Quaternion()
	lines.append("idle mudou=%s antes=%s depois=%s" % [
		str(not before.is_equal_approx(after_idle)), str(before), str(after_idle)])
	# Força o avanço manual do modificador.
	skeleton.modifier_callback_mode_process = Skeleton3D.MODIFIER_CALLBACK_MODE_PROCESS_MANUAL
	for i in 5:
		skeleton.advance(1.0 / 60.0)
		await get_tree().process_frame
	var after_manual := skeleton.get_bone_pose_rotation(index) if index >= 0 else Quaternion()
	lines.append("manual mudou=%s" % str(after_manual != after_idle))
	# Força o processamento interno e tenta de novo.
	skeleton.modifier_callback_mode_process = Skeleton3D.MODIFIER_CALLBACK_MODE_PROCESS_IDLE
	skeleton.set_process_internal(true)
	for i in 5:
		await get_tree().process_frame
	var after_forced := skeleton.get_bone_pose_rotation(index) if index >= 0 else Quaternion()
	lines.append("forcado mudou=%s interno=%s" % [
		str(after_forced != after_manual), str(skeleton.is_processing_internal())])
	# Força a notificação de atualização (experimento).
	skeleton.advance(1.0 / 60.0)
	skeleton.notification(Skeleton3D.NOTIFICATION_UPDATE_SKELETON)
	await get_tree().process_frame
	# Comparação com um modificador nativo.
	var native := TwoBoneIK3D.new()
	native.name = "ProbeNative"
	skeleton.add_child(native)
	native.setting_count = 1
	native.set_root_bone_name(0, "upperarm_r")
	native.set_middle_bone_name(0, "lowerarm_r")
	native.set_end_bone_name(0, "hand_r")
	var target := Marker3D.new()
	add_child(target)
	target.global_position = skeleton.global_position + Vector3(0, 1, 0)
	native.set_target_node(0, native.get_path_to(target))
	native.modification_processed.connect(func() -> void: print("NATIVE_SIGNAL_PROCESSED"))
	for i in 5:
		await get_tree().process_frame
	lines.append("nativo adicionado")
	_finish()

func _finish() -> void:
	var file := FileAccess.open(OUT, FileAccess.WRITE)
	if file != null:
		file.store_string("\n".join(lines))
		file.close()
	get_tree().quit()

func _find_skeleton(node: Node) -> Skeleton3D:
	if node is Skeleton3D:
		return node as Skeleton3D
	for child in node.get_children():
		var found := _find_skeleton(child)
		if found != null:
			return found
	return null

func _find_anim(node: Node) -> AnimationPlayer:
	if node is AnimationPlayer:
		return node as AnimationPlayer
	for child in node.get_children():
		var found := _find_anim(child)
		if found != null:
			return found
	return null
