extends SceneTree
## Mede a caixa delimitadora de cada modelo de arma importado.

const MODELS := [
	"sword_B", "bow_A_withString", "fistweapon_A_stacked", "dagger_A", "wand_A",
	"staff_A", "hammer_A", "hammer_C", "spear_A", "halberd",
]

func _init() -> void:
	for model in MODELS:
		var path := "res://assets/weapons/kaykit/%s.gltf" % model
		var packed := load(path) as PackedScene
		if packed == null:
			print("AUSENTE ", path)
			continue
		var scene := packed.instantiate()
		root.add_child(scene)
		var box := _bounds(scene)
		print("%s\tsize=%s\tcenter=%s" % [model, str(box.size), str(box.get_center())])
		scene.queue_free()
	quit(0)

func _bounds(node: Node) -> AABB:
	var result := AABB()
	var first := true
	var stack: Array = [node]
	while not stack.is_empty():
		var current: Node = stack.pop_back()
		if current is MeshInstance3D and (current as MeshInstance3D).mesh != null:
			var mesh_instance := current as MeshInstance3D
			var box: AABB = mesh_instance.global_transform * mesh_instance.get_aabb()
			if first:
				result = box
				first = false
			else:
				result = result.merge(box)
		for child in current.get_children():
			stack.append(child)
	return result
