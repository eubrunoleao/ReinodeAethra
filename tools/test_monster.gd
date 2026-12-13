extends Node3D
## Teste do monstro: cria chão, instancia um Imp com o script de monstro,
## verifica o Fighter e aplica dano.

func _ready() -> void:
	var ground := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(120, 2, 120)
	cs.shape = box
	ground.add_child(cs)
	ground.position.y = -1.0
	add_child(ground)
	var body := CharacterBody3D.new()
	body.set_script(load("res://world/creatures/monster.gd"))
	body.position = Vector3(0, 1.0, 0)
	var scene := AssetLoader.load_scene("res://assets/packs/bestiary/GLB/Imp.glb")
	if scene != null:
		body.add_child(scene.instantiate())
	add_child(body)
	await get_tree().process_frame
	await get_tree().physics_frame
	var f = body.get_node_or_null("Fighter")
	var result := {"fighter": f != null, "hp": f.health if f else -1}
	print("MONSTER_TEST fighter=%s hp=%s" % [f != null, f.health if f else -1])
	if f != null:
		f.take_damage({"dano": 10.0, "postura": 5.0, "elemento": "fisico", "direcao": Vector3.FORWARD})
		await get_tree().process_frame
		result["hp_apos_dano"] = f.health
		print("MONSTER_TEST apos_dano hp=%s" % f.health)
	var out := FileAccess.open("res://docs/monster_test.json", FileAccess.WRITE)
	out.store_string(JSON.stringify(result, "  "))
	out.close()
	print("MONSTER_TEST_DONE")
	get_tree().quit()
