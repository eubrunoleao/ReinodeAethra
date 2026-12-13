@tool
extends SceneTree
## Inspecao read-only dos modelos e bibliotecas de animacao importados.


func _init() -> void:
	var paths := [
		"res://assets/packs/characters_fantasy_races/Exports/GLB (Godot-Unreal)/Elf_Male.glb",
		"res://assets/packs/characters_fantasy_races/Exports/GLB (Godot-Unreal)/Orc_Male.glb",
		"res://assets/packs/universal_base_characters/Base Characters/Godot - UE/Superhero_Male_FullBody.gltf",
		"res://assets/packs/universal_base_characters/Base Characters/Godot - UE/Superhero_Female_FullBody.gltf",
		"res://assets/packs/animations/universal_animation_library/Unreal-Godot/UAL1_Standard.glb",
		"res://assets/packs/animations/universal_animation_library_2/Unreal-Godot/UAL2_Standard.glb",
	]
	for path in paths:
		var scene: PackedScene = load(path)
		if scene == null:
			print("FALHA AO CARREGAR: ", path)
			continue
		var inst := scene.instantiate()
		print("\n===== ", path)
		_walk(inst, 0)
		inst.free()
	quit()


func _walk(node: Node, depth: int) -> void:
	var pad := "  ".repeat(depth)
	var extra := ""
	if node is Skeleton3D:
		var names: PackedStringArray = []
		for i in node.get_bone_count():
			names.append(node.get_bone_name(i))
		extra = " BONES(%d)=%s" % [names.size(), str(names)]
	elif node is AnimationPlayer:
		extra = " ROOT_NODE=%s LIBS=%s" % [node.root_node, str(node.get_animation_library_list())]
		for lib_name in node.get_animation_library_list():
			var lib: AnimationLibrary = node.get_animation_library(lib_name)
			var list: PackedStringArray = lib.get_animation_list()
			extra += "\n%s  LIB '%s': %d animacoes %s" % [pad, lib_name, list.size(), str(list.slice(0, 20))]
			if list.size() > 0:
				var anim: Animation = lib.get_animation(list[0])
				var tracks := ""
				for t in mini(anim.get_track_count(), 6):
					tracks += "\n%s    track %d: %s (%d)" % [pad, t, anim.track_get_path(t), anim.track_get_type(t)]
				extra += tracks
	print(pad + str(node.name) + " (" + node.get_class() + ")" + extra)
	for child in node.get_children():
		_walk(child, depth + 1)
