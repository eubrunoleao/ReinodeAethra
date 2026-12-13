@tool
extends SceneTree
## Inspeciona o mesh de chifres do elfo antes de transplanta-lo.


func _init() -> void:
	var scene: PackedScene = load("res://assets/packs/characters_fantasy_races/Exports/GLB (Godot-Unreal)/Elf_Male.glb")
	var inst: Node = scene.instantiate()
	_walk(inst, 0)
	inst.free()
	quit()


func _walk(node: Node, depth: int) -> void:
	var pad := "  ".repeat(depth)
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		var mats := []
		if mi.mesh != null:
			for i in mi.mesh.get_surface_count():
				var m: Material = mi.mesh.surface_get_material(i)
				mats.append(m.resource_name if m != null else "<null>")
		print("%s%s | pai=%s | skeleton=%s | skin=%s | surfaces=%d | materiais=%s" % [
			pad, mi.name, mi.get_parent().name, mi.skeleton,
			("sim, binds=%d" % mi.skin.get_bind_count()) if mi.skin != null else "nao",
			mi.mesh.get_surface_count() if mi.mesh != null else -1, str(mats)])
	else:
		print(pad + node.name + " (" + node.get_class() + ")")
	for child in node.get_children():
		_walk(child, depth + 1)
