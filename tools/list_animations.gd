@tool
extends SceneTree
## Lista as animacoes das bibliotecas extraidas dos packs.


func _init() -> void:
	for path in ["res://animations/UAL1.res", "res://animations/UAL2.res"]:
		var lib: AnimationLibrary = load(path)
		if lib == null:
			print("FALHA: ", path)
			continue
		var names := Array(lib.get_animation_list())
		names.sort()
		print("\n== %s (%d animacoes)" % [path, names.size()])
		for n in names:
			print("  ", n)
	quit()
