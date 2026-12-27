extends Node
## Valida a integração dos cervos animados do pack Ultimate Animated Animals:
## modelo carrega com malha e esqueleto, escala é normalizável, existe
## AnimationPlayer e os estados do comportamento mapeiam para as animações
## corretas do pack.
##
## Execução: iniciar a cena res://tools/test_fauna.tscn.

const DEER := "res://assets/packs/ultimate_animals/glTF/Deer.gltf"

var _failures := 0
var _checks := 0

func _ready() -> void:
	var fauna := WorldFauna.new()
	add_child(fauna)

	var packed := load(DEER) as PackedScene
	check(packed != null, "modelo do cervo carrega")
	if packed != null:
		var model := packed.instantiate()
		add_child(model)

		var meshes := fauna._mesh_instances(model)
		check(meshes.size() > 0, "modelo tem malha (%d)" % meshes.size())
		var box := fauna._mesh_aabb(model)
		check(box.size.y > 0.1, "caixa envolvente mede altura (%.2f m)" % box.size.y)

		var anim := fauna._find_animation_player(model)
		check(anim != null, "modelo tem AnimationPlayer")
		if anim != null:
			for clip in ["Idle", "Walk", "Gallop", "Eating"]:
				check(anim.has_animation(clip), "animação '%s' existe no pack" % clip)
			var ag := {"anim": anim, "anim_state": "", "grazing": false}
			fauna._animate_deer(ag, true, false)
			check(ag["anim_state"] == "Walk" and anim.current_animation == "Walk",
				"andando toca Walk")
			fauna._animate_deer(ag, true, true)
			check(ag["anim_state"] == "Gallop", "fugindo toca Gallop")
			fauna._animate_deer(ag, false, false)
			check(ag["anim_state"] == "Idle", "parado toca Idle")
			ag["grazing"] = true
			fauna._animate_deer(ag, false, false)
			check(ag["anim_state"] == "Eating", "pastando toca Eating")
			# Não reinicia a animação a cada quadro quando o estado não muda.
			var before := anim.current_animation
			fauna._animate_deer(ag, false, false)
			check(anim.current_animation == before, "estado repetido não reinicia a animação")

		var mats := fauna._prepare_animal_materials(model)
		check(mats.size() > 0, "materiais preparados por superfície (%d)" % mats.size())
		var textured := true
		for m in mats:
			textured = textured and m.albedo_texture != null
		check(textured, "todos os materiais recebem a pelagem procedural")
		var previous: Array[Color] = []
		for m in mats:
			previous.append(m.albedo_color)
		fauna._deer_mat = StandardMaterial3D.new()
		fauna._deer_mat.albedo_color = Color(1, 0, 0)
		fauna._deer.append({"mats": mats})
		fauna._retint_deer()
		var changed := false
		var distinct := {}
		for i in mats.size():
			changed = changed or not mats[i].albedo_color.is_equal_approx(previous[i])
			distinct[mats[i].albedo_color.to_html()] = true
		check(changed, "tom do bioma tinge os materiais")
		check(distinct.size() > 1 or mats.size() == 1, "cores distintas do modelo continuam distintas")
		model.queue_free()

	print("FAUNA %s (%d falha(s), %d verificações)" % [
		"OK" if _failures == 0 else "FALHOU", _failures, _checks])
	get_tree().quit(0 if _failures == 0 else 1)

func check(condition: bool, message: String) -> void:
	_checks += 1
	if condition:
		print("OK    ", message)
	else:
		_failures += 1
		print("FALHA ", message)
