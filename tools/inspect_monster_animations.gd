extends Node
## Lista as animações embutidas nos GLBs do bestiário.

const MODELS := [
	"res://assets/packs/bestiary/GLB/Imp.glb",
	"res://assets/packs/bestiary/GLB/Puglin.glb",
]

func _ready() -> void:
	for path in MODELS:
		var packed := load(path) as PackedScene
		print("== ", path)
		if packed == null:
			print("  FALHA ao carregar")
			continue
		var instance := packed.instantiate()
		add_child(instance)
		var anim := _find_anim(instance)
		if anim == null:
			print("  sem AnimationPlayer")
		else:
			var names := Array(anim.get_animation_list())
			names.sort()
			print("  %d animações" % names.size())
			for name in names:
				print("    ", name)
		var skeleton := _find_skeleton(instance)
		if skeleton != null:
			var bones: Array = []
			for i in skeleton.get_bone_count():
				bones.append(skeleton.get_bone_name(i))
			print("  esqueleto: %s (%d ossos)" % [skeleton.name, bones.size()])
			print("  ossos: ", ", ".join(bones))
		else:
			print("  sem Skeleton3D")
		instance.queue_free()
	var lib := load("res://animations/UAL1.res") as AnimationLibrary
	if lib != null and lib.has_animation("Idle"):
		var idle := lib.get_animation("Idle")
		print("== UAL1/Idle: %d trilhas" % idle.get_track_count())
		for i in mini(8, idle.get_track_count()):
			print("  ", idle.track_get_path(i))
	await get_tree().create_timer(1.0).timeout
	get_tree().quit()

func _find_anim(node: Node) -> AnimationPlayer:
	if node is AnimationPlayer:
		return node as AnimationPlayer
	for child in node.get_children():
		var found := _find_anim(child)
		if found != null:
			return found
	return null

func _find_skeleton(node: Node) -> Skeleton3D:
	if node is Skeleton3D:
		return node as Skeleton3D
	for child in node.get_children():
		var found := _find_skeleton(child)
		if found != null:
			return found
	return null
