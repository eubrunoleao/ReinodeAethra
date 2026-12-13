extends SceneTree
## Lista os esqueletos e ossos do personagem padrão (execução headless).

func _init() -> void:
	var packed := load("res://characters/humano/humano_masculino.tscn") as PackedScene
	if packed == null:
		print("CENA AUSENTE")
		quit(1)
		return
	var scene := packed.instantiate()
	root.add_child(scene)
	var skeletons: Array = []
	_find(scene, skeletons)
	for skeleton in skeletons:
		print("SKELETON ", skeleton.name, " bones=", skeleton.get_bone_count())
		for i in skeleton.get_bone_count():
			print(i, "\t", skeleton.get_bone_name(i))
	quit(0)

func _find(node: Node, out: Array) -> void:
	if node is Skeleton3D:
		out.append(node)
	for child in node.get_children():
		_find(child, out)
