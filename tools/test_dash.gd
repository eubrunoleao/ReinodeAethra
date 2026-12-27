extends Node3D
## Teste de fumaça do dash: cria chão com colisão, instancia o PlayerController,
## dispara o teletransporte e encerra. Erros de execução aparecem no log.

func _ready() -> void:
	var ground := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(200, 2, 200)
	cs.shape = box
	ground.add_child(cs)
	ground.position.y = -1.0
	add_child(ground)
	var p := CharacterBody3D.new()
	p.set_script(load("res://world/player/player_controller.gd"))
	p.position = Vector3(0, 1, 0)
	add_child(p)
	await get_tree().process_frame
	p.call("_blink", Vector3(0, 0, -1))
	await get_tree().create_timer(0.8).timeout
	print("DASH_TEST_OK pos=%s" % p.global_position)
	get_tree().quit()
