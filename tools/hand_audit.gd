extends Node3D
## Auditoria numérica das mãos: posições e bases dos ossos da mão e dos dedos
## em cada raça, no repouso. Escreve res://docs/hand_audit.txt.
##
## Execução: iniciar a cena res://tools/hand_audit.tscn.

const OUT := "res://docs/hand_audit.txt"
const RACES := [
	"res://characters/humano/humano_masculino.tscn",
	"res://characters/elfo/elfo_masculino.tscn",
	"res://characters/anao/anao_masculino.tscn",
	"res://characters/orc/orc_masculino.tscn",
	"res://characters/draconiano/draconiano_masculino.tscn",
	"res://characters/sombrio/sombrio_masculino.tscn",
]
const BONES := [
	"hand_r", "index_01_r", "middle_01_r", "ring_01_r", "pinky_01_r",
	"thumb_01_r", "thumb_02_r", "thumb_03_r",
	"hand_l", "index_01_l", "middle_01_l", "ring_01_l", "pinky_01_l",
	"thumb_01_l", "thumb_02_l", "thumb_03_l",
]

func _ready() -> void:
	var lines: Array[String] = []
	for path in RACES:
		var character := load(path).instantiate() as Node3D
		add_child(character)
		await get_tree().process_frame
		var skeleton := _find_skeleton(character)
		var model := character.get_node_or_null("Modelo") as Node3D
		var model_scale := model.global_transform.basis.get_scale() if model != null else Vector3.ONE
		lines.append("== %s | escala do modelo=%s" % [path.get_file(), str(model_scale)])
		if skeleton == null:
			lines.append("  sem Skeleton3D")
			character.queue_free()
			continue
		for bone_name in BONES:
			var index := skeleton.find_bone(bone_name)
			if index < 0:
				lines.append("  %s AUSENTE" % bone_name)
				continue
			var rest := skeleton.get_bone_rest(index)
			var pose := skeleton.get_bone_global_pose(index)
			var world := skeleton.global_transform * pose
			lines.append("  %-12s local_o=%s  world_o=%s  world_x=%s world_y=%s world_z=%s" % [
				bone_name,
				str(_v(rest.origin)),
				str(_v(world.origin)),
				str(_v(world.basis.x.normalized())),
				str(_v(world.basis.y.normalized())),
				str(_v(world.basis.z.normalized())),
			])
		character.queue_free()
		await get_tree().process_frame
	var file := FileAccess.open(OUT, FileAccess.WRITE)
	if file != null:
		file.store_string("\n".join(lines))
		file.close()
	print("HAND_AUDIT_OK")
	get_tree().quit()

func _v(value: Vector3) -> String:
	return "(%.4f, %.4f, %.4f)" % [value.x, value.y, value.z]

func _find_skeleton(node: Node) -> Skeleton3D:
	if node is Skeleton3D:
		return node as Skeleton3D
	for child in node.get_children():
		var found := _find_skeleton(child)
		if found != null:
			return found
	return null
