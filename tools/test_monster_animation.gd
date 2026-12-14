extends Node3D
## Testa o MonsterAnimator nos GLBs do bestiário, incluindo arma e estilo.

var falhas := 0

func _ready() -> void:
	await _test_model("res://assets/packs/bestiary/GLB/Imp.glb", "adagas", "agil",
		"Sword_Regular_B")
	await _test_model("res://assets/packs/bestiary/GLB/Puglin.glb", "clava", "bruto",
		"Sword_Heavy_Combo")
	await _test_model("res://assets/packs/bestiary/GLB/Imp.glb", "varinha", "arcano",
		"Spell_Simple_Shoot")
	await _test_world_monster()
	var summary := "MONSTER ANIM %s (%d falha(s))" % ["OK" if falhas == 0 else "FALHOU", falhas]
	print(summary)
	var file := FileAccess.open("user://test_monster_animation.txt", FileAccess.WRITE)
	if file != null:
		file.store_string(summary)
		file.close()
	await get_tree().create_timer(1.0).timeout
	get_tree().quit()

func _test_model(path: String, weapon: String, style: String, expected_attack: String) -> void:
	var nome := path.get_file() + " [" + weapon + "]"
	var packed := load(path) as PackedScene
	if packed == null:
		check(false, nome + " carrega")
		return
	var visual := packed.instantiate() as Node3D
	add_child(visual)
	var animator := MonsterAnimator.new()
	add_child(animator)
	check(animator.setup(visual, weapon, style), nome + " recebe animações")
	check(animator.animation_player != null, nome + " tem AnimationPlayer")
	check(animator.animation_player.has_animation("MON/idle"), nome + " tem idle")
	check(animator.animation_player.has_animation("MON/walk"), nome + " tem walk")
	check(animator.animation_player.has_animation("MON/attack"), nome + " tem ataque")
	check(animator.animation_player.has_animation("MON/death"), nome + " tem morte")
	check(animator.has_weapon_model(), nome + " empunha a arma")
	var attack := animator.animation_player.get_animation("MON/attack")
	check(attack != null and attack.resource_name == expected_attack,
		"%s ataca com %s (obtido: %s)" % [nome, expected_attack,
			attack.resource_name if attack != null else "nada"])
	var bone := animator.skeleton.find_bone("pelvis") if animator.skeleton != null else -1
	var before := animator.skeleton.get_bone_pose(bone) if bone >= 0 else Transform3D()
	animator.update_movement(1.0)
	await get_tree().process_frame
	await get_tree().process_frame
	check(animator.current_state() == "walk", nome + " anda")
	var after := animator.skeleton.get_bone_pose(bone) if bone >= 0 else Transform3D()
	check(before != after, nome + " move o osso pelvis")
	animator.play_attack()
	check(animator.current_state() == "attack", nome + " ataca")
	animator.play_death()
	check(animator.current_state() == "death", nome + " morre")
	animator.play_idle()
	check(animator.current_state() == "idle", nome + " renasce no idle")
	visual.queue_free()
	animator.queue_free()

func check(condition: bool, label: String) -> void:
	if condition:
		print("  OK      ", label)
	else:
		falhas += 1
		print("  FALHOU  ", label)

## O monstro vivo do mundo aberto também recebe animação e arma por variante.
func _test_world_monster() -> void:
	var m := WorldMonster.new()
	m.setup_monster("Imp", "Diabrete Teste", 2, 5, null, 30)
	add_child(m)
	await get_tree().process_frame
	await get_tree().process_frame
	var animator: Variant = m.animator()
	check(animator != null, "WorldMonster recebe animador")
	check(animator != null and animator.has_weapon_model(), "WorldMonster empunha arma")
	check(animator != null and animator.animation_player != null
		and animator.animation_player.has_animation("MON/idle"), "WorldMonster tem idle")
	check(str(m.equipped_loadout().get("arma", "")) == "varinha", "WorldMonster variante 2 usa varinha")
	m.queue_free()
	await get_tree().process_frame
