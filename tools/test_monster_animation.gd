extends Node3D
## Testa o MonsterAnimator nos GLBs do bestiário.

var falhas := 0

func _ready() -> void:
	for path in ["res://assets/packs/bestiary/GLB/Imp.glb", "res://assets/packs/bestiary/GLB/Puglin.glb"]:
		await _test_model(path)
	var summary := "MONSTER ANIM %s (%d falha(s))" % ["OK" if falhas == 0 else "FALHOU", falhas]
	print(summary)
	var file := FileAccess.open("user://test_monster_animation.txt", FileAccess.WRITE)
	if file != null:
		file.store_string(summary)
		file.close()
	await get_tree().create_timer(1.0).timeout
	get_tree().quit()

func _test_model(path: String) -> void:
	var nome := path.get_file()
	var packed := load(path) as PackedScene
	if packed == null:
		check(false, nome + " carrega")
		return
	var visual := packed.instantiate() as Node3D
	add_child(visual)
	var animator := MonsterAnimator.new()
	add_child(animator)
	check(animator.setup(visual), nome + " recebe animações")
	check(animator.animation_player != null, nome + " tem AnimationPlayer")
	check(animator.animation_player.has_animation("MON/idle"), nome + " tem idle")
	check(animator.animation_player.has_animation("MON/walk"), nome + " tem walk")
	check(animator.animation_player.has_animation("MON/attack"), nome + " tem ataque")
	check(animator.animation_player.has_animation("MON/death"), nome + " tem morte")
	var bone := animator.skeleton.find_bone("pelvis") if animator.skeleton != null else -1
	var before := animator.skeleton.get_bone_pose(bone) if bone >= 0 else Transform3D()
	animator.update_movement(1.0)
	await get_tree().process_frame
	await get_tree().process_frame
	check(animator.current_state() == "walk", nome + " anda")
	var after := animator.skeleton.get_bone_pose(bone) if bone >= 0 else Transform3D()
	check(before != after, nome + " move o osso pelvic")
	animator.play_attack()
	check(animator.current_state() == "attack", nome + " ataca")
	animator.play_death()
	check(animator.current_state() == "death", nome + " morre")
	visual.queue_free()
	animator.queue_free()

func check(condition: bool, label: String) -> void:
	if condition:
		print("  OK      ", label)
	else:
		falhas += 1
		print("  FALHOU  ", label)
