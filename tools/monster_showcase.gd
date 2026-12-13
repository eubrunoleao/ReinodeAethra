extends Node3D
## Vitrine de QA: Imp com adagas e Puglin com clava, parados e atacando.

func _ready() -> void:
	var cam := Camera3D.new()
	add_child(cam)
	cam.position = Vector3(0.85, 1.15, 1.15)
	cam.look_at_from_position(Vector3(0.85, 1.15, 1.15), Vector3(-0.05, 1.05, 0.0))
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-45.0, 35.0, 0.0)
	light.light_energy = 1.4
	add_child(light)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.16, 0.17, 0.2)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.55, 0.58, 0.65)
	env.ambient_light_energy = 0.9
	var world_env := WorldEnvironment.new()
	world_env.environment = env
	add_child(world_env)
	_spawn("res://assets/packs/bestiary/GLB/Imp.glb", Vector3(-0.55, 0.0, 0.0), "adagas", "agil")
	_spawn("res://assets/packs/bestiary/GLB/Puglin.glb", Vector3(0.55, 0.0, 0.0), "clava", "bruto")

func _spawn(path: String, pos: Vector3, weapon: String, style: String) -> void:
	var packed := load(path) as PackedScene
	if packed == null:
		return
	var visual := packed.instantiate() as Node3D
	visual.position = pos
	add_child(visual)
	var animator := MonsterAnimator.new()
	add_child(animator)
	animator.setup(visual, weapon, style)
	animator.play_attack()
	var hand_index := animator.skeleton.find_bone("hand_r") if animator.skeleton != null else -1
	var hand := Vector3.ZERO
	if hand_index >= 0:
		hand = (animator.skeleton.global_transform * animator.skeleton.get_bone_global_pose(hand_index)).origin
	print("ARMA %s pivo=%s mao=%s escala_modelo=%.3f arma=%s" % [
		weapon,
		str(animator._weapon_pivot.global_position) if animator._weapon_pivot != null else "sem pivo",
		str(hand), animator._model_scale,
		"sim" if animator.has_weapon_model() else "nao",
	])
