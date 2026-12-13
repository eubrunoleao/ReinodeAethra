extends Node
## Lista os nomes das animações UAL para mapear ataques, guardar e sacar.

func _ready() -> void:
	for path in ["res://animations/UAL1.res", "res://animations/UAL2.res"]:
		var library: AnimationLibrary = load(path)
		if library == null:
			print("FALHA: ", path)
			continue
		var names := Array(library.get_animation_list())
		names.sort()
		print("== %s (%d) ==" % [path, names.size()])
		for name in names:
			print("  ", name)
	get_tree().quit()
