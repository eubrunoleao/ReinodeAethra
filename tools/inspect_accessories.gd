@tool
extends SceneTree
## Inspeciona cabelos e roupas modulares antes de acopla-los aos personagens.

const BASE := "res://assets/packs/"
const HAIR := BASE + "universal_base_characters/Hairstyles/Rigged to Head Bone/glTF (Godot -Unreal)/"
const OUTFITS := BASE + "modular_outfits/Exports/glTF (Godot-Unreal)/Outfits/"

const PATHS := [
	HAIR + "Hair_Long.gltf", HAIR + "Hair_Buns.gltf", HAIR + "Hair_BuzzedFemale.gltf",
	HAIR + "Hair_SimpleParted.gltf", HAIR + "Hair_Buzzed.gltf", HAIR + "Hair_Beard.gltf",
	OUTFITS + "Male_Peasant.gltf", OUTFITS + "Female_Peasant.gltf",
	OUTFITS + "Male_Ranger.gltf", OUTFITS + "Female_Ranger.gltf",
]


func _init() -> void:
	for path in PATHS:
		var scene: PackedScene = load(path)
		if scene == null:
			print("FALHA: ", path)
			continue
		var inst: Node = scene.instantiate()
		print("\n===== ", path)
		_walk(inst, 0)
		inst.free()
	quit()


func _walk(node: Node, depth: int) -> void:
	var pad := "  ".repeat(depth)
	var extra := ""
	if node is Skeleton3D:
		var nomes: PackedStringArray = []
		for i in mini(node.get_bone_count(), 8):
			nomes.append(node.get_bone_name(i))
		extra = " OSSOS=%d primeiros=%s" % [node.get_bone_count(), str(nomes)]
	elif node is MeshInstance3D:
		var mi := node as MeshInstance3D
		var mats: Array = []
		if mi.mesh != null:
			for i in mi.mesh.get_surface_count():
				var m: Material = mi.mesh.surface_get_material(i)
				mats.append(m.resource_name if m != null else "<null>")
		var aabb := mi.get_aabb()
		extra = " skeleton=%s skin=%s surfaces=%d material=%s aabb=%s" % [
			mi.skeleton, ("sim(%d)" % mi.skin.get_bind_count()) if mi.skin != null else "nao",
			mi.mesh.get_surface_count() if mi.mesh != null else -1, str(mats), str(aabb.size)]
	print(pad + node.name + " (" + node.get_class() + ")" + extra)
	for child in node.get_children():
		_walk(child, depth + 1)
