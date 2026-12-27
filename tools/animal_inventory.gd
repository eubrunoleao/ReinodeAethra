extends Node
## Inventário dos animais do pack Ultimate Animated Animals.
## Para cada .gltf importado imprime: nós principais, animações, caixa
## envolvente (altura/comprimento) e a direção do focinho (osso da cabeça),
## para calibrar escala e orientação ao integrar.
##
## Execução: iniciar a cena res://tools/animal_inventory.tscn.

const DIR := "res://assets/packs/ultimate_animals/glTF"

func _ready() -> void:
	for file in DirAccess.get_files_at(DIR):
		if not file.ends_with(".gltf"):
			continue
		await _inspect(DIR.path_join(file))
	get_tree().quit()

func _inspect(path: String) -> void:
	var packed := load(path) as PackedScene
	if packed == null:
		print("FALHOU carregar ", path)
		return
	var root := packed.instantiate()
	add_child(root)
	await get_tree().process_frame
	var skeleton := _find(root, Skeleton3D) as Skeleton3D
	var anim := _find(root, AnimationPlayer) as AnimationPlayer
	var aabb := _aabb(root)
	var head_z := 0.0
	if skeleton != null:
		var head := skeleton.find_bone("Head")
		if head < 0:
			for i in skeleton.get_bone_count():
				if str(skeleton.get_bone_name(i)).to_lower().begins_with("head"):
					head = i
					break
		if head >= 0:
			head_z = skeleton.get_bone_global_pose(head).origin.z
	var names: Array = []
	if anim != null:
		names = anim.get_animation_list()
	print("== %s | raiz=%s | esqueleto=%s | animações=%d | AABB=%.2f x %.2f x %.2f | cabeça z=%.3f" % [
		path.get_file(), root.get_class(), str(skeleton != null), names.size(),
		aabb.size.x, aabb.size.y, aabb.size.z, head_z])
	if not names.is_empty():
		print("   anims: ", ", ".join(names))
	root.queue_free()
	await get_tree().process_frame

func _find(node: Node, type) -> Node:
	if is_instance_of(node, type):
		return node
	for child in node.get_children():
		var found := _find(child, type)
		if found != null:
			return found
	return null

func _aabb(node: Node) -> AABB:
	var result := AABB()
	var first := true
	for mi in _meshes(node):
		var box: AABB = (mi as MeshInstance3D).get_aabb()
		box.position = (mi as MeshInstance3D).global_transform * box.position
		if first:
			result = box
			first = false
		else:
			result = result.merge(box)
	return result

func _meshes(node: Node) -> Array:
	var result: Array = []
	if node is MeshInstance3D:
		result.append(node)
	for child in node.get_children():
		result.append_array(_meshes(child))
	return result
