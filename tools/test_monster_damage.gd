extends Node3D
## Verifica que os monstros causam dano real no Fighter do jogador e tocam a
## animação de ataque, tanto no Monster do spawner quanto no WorldMonster.

var falhas := 0

func _ready() -> void:
	var player := _make_player()
	await _test_monster(player)
	falhas = 0
	await _test_world_monster(player)
	var summary := "MONSTER DAMAGE %s (%d falha(s))" % ["OK" if falhas == 0 else "FALHOU", falhas]
	print(summary)
	var file := FileAccess.open("user://test_monster_damage.txt", FileAccess.WRITE)
	if file != null:
		file.store_string(summary)
		file.close()
	await get_tree().create_timer(0.5).timeout
	get_tree().quit()

func _make_player() -> Node3D:
	var player := Node3D.new()
	player.name = "JogadorTeste"
	player.add_to_group("player")
	var fighter := Fighter.new()
	fighter.name = "Fighter"
	player.add_child(fighter)
	add_child(player)
	var profile := PlayerProfile.new()
	profile.setup("humano", "masculino", "Teste")
	fighter.setup(profile, player, 1, PvpRules.mode("pvp_livre"))
	return player

func _test_monster(player: Node3D) -> void:
	var monster := preload("res://world/creatures/monster.gd").new()
	monster.monster_name = "Imp Teste"
	monster.weapon_id = "adagas"
	monster.monster_style = "agil"
	monster.move_speed = 0.0
	var scene := load("res://assets/packs/bestiary/GLB/Imp.glb") as PackedScene
	monster.add_child(scene.instantiate())
	monster.position = Vector3(1.0, 0.0, 0.0)
	add_child(monster)
	var fighter := player.get_node("Fighter") as Fighter
	var before := fighter.health
	for i in 8:
		await get_tree().physics_frame
	check(fighter.health < before, "Monster tira vida (%.0f -> %.0f)" % [before, fighter.health])
	check(monster._animator != null and monster._animator.current_state() == "attack",
		"Monster toca animação de ataque")
	monster.queue_free()
	await get_tree().process_frame

func _test_world_monster(player: Node3D) -> void:
	var monster := WorldMonster.new()
	monster.setup_monster("Puglin", "Puglin Teste", 2, 5, null, 30)
	add_child(monster)
	await get_tree().process_frame
	var fighter := player.get_node("Fighter") as Fighter
	fighter.health = fighter.max_health
	var before := fighter.health
	monster._start_attack(player)
	check(monster._anim != null and String(monster._anim.current_animation).begins_with("M/"),
		"WorldMonster toca animação de ataque")
	for i in 40:
		await get_tree().physics_frame
	check(fighter.health < before, "WorldMonster tira vida (%.0f -> %.0f)" % [before, fighter.health])
	monster.queue_free()
	await get_tree().process_frame

func check(condition: bool, label: String) -> void:
	if condition:
		print("  OK      ", label)
	else:
		falhas += 1
		print("  FALHOU  ", label)
