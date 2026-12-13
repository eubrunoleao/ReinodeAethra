extends Node3D
## Auditoria numérica da empunhadura em todas as raças e famílias.
##
## Para cada combinação (6 raças x 9 famílias oficiais) verifica:
## - escala da arma uniforme (sem herdar a deformação não uniforme do corpo);
## - origem do cabo no centro da palma;
## - eixo do cabo alinhado à linha dos nós dos dedos;
## - normal do modelo alinhada à normal da palma;
## - mão de apoio (IK) ativa no lado correto e dentro do alcance do braço;
## - nenhuma transformação inválida (NaN/Inf).
##
## Escreve res://docs/grip_audit.txt.
## Execução: iniciar a cena res://tools/grip_audit.tscn.

const OUT := "res://docs/grip_audit.txt"
const RACES := [
	"res://characters/humano/humano_masculino.tscn",
	"res://characters/elfo/elfo_masculino.tscn",
	"res://characters/anao/anao_masculino.tscn",
	"res://characters/orc/orc_masculino.tscn",
	"res://characters/draconiano/draconiano_masculino.tscn",
	"res://characters/sombrio/sombrio_masculino.tscn",
]
const FAMILIES := ["espada", "arco", "manoplas", "foice", "martelo",
	"clava", "adagas", "varinha", "tridente"]

var lines: Array[String] = []
var failures := 0
var checks := 0

func _ready() -> void:
	for race_path in RACES:
		await _audit_race(race_path)
	lines.append("")
	lines.append("Resumo: %d verificacoes, %d falhas" % [checks, failures])
	var file := FileAccess.open(OUT, FileAccess.WRITE)
	if file != null:
		file.store_string("\n".join(lines))
		file.close()
	print("GRIP_AUDIT_DONE falhas=%d verificacoes=%d" % [failures, checks])
	get_tree().quit()

func _audit_race(race_path: String) -> void:
	var character := load(race_path).instantiate() as Node3D
	add_child(character)
	var skeleton := _find_skeleton(character)
	var anim := _find_anim(character)
	var attachment := WeaponAttachment.new()
	character.add_child(attachment)
	attachment.setup(character, PlayerProfile.new())
	lines.append("== %s" % race_path.get_file())
	if skeleton == null:
		lines.append("  FALHA: sem Skeleton3D")
		failures += 1
		character.queue_free()
		return
	lines.append("  escala do corpo=%s | escala de empunhadura=%.4f" % [
		str(skeleton.global_transform.basis.get_scale()),
		float(attachment.get("_race_scale"))])
	if anim != null and anim.has_animation("UAL1/Sword_Idle"):
		anim.play("UAL1/Sword_Idle")
		anim.speed_scale = 1.0
	await _frames(2)
	for family in FAMILIES:
		attachment.set_weapon(family)
		await _frames(1)
		var pivots: Dictionary = attachment.get("_pivots")
		for hand in pivots:
			attachment.call("_update_pivot", str(hand))
		attachment.call("_update_ik", 1.0)
		_audit_family(family, attachment, skeleton)
		await _frames(8)
		_audit_fingers(family, attachment, skeleton)
	character.queue_free()
	await _frames(1)

func _audit_family(family: String, attachment: WeaponAttachment, skeleton: Skeleton3D) -> void:
	var def: Dictionary = WeaponAttachment.GRIPS.get(family, {})
	var expected := 2 if bool(def.get("dual", false)) else 1
	var pivots: Dictionary = attachment.get("_pivots")
	var models := 0
	for hand in pivots:
		var pivot: Node3D = pivots[hand]
		models += pivot.get_child_count()
	_check(family + "/modelos", models == expected, "esperado=%d obtido=%d" % [expected, models])
	for hand in pivots:
		var pivot: Node3D = pivots[hand]
		if pivot.get_child_count() == 0:
			continue
		var frame: Dictionary = attachment.call("_hand_frame", str(hand))
		var target := Basis(frame["x"], frame["y"], frame["z"])
		var offset: Vector3 = def.get("offset", Vector3.ZERO) \
			* float(def.get("scale", 1.0)) * float(attachment.get("_race_scale"))
		var expected_origin: Vector3 = frame["origin"] + target * offset
		var origin_error := pivot.global_transform.origin.distance_to(expected_origin)
		_check(family + "/origem/" + str(hand), origin_error < 0.005,
			"erro=%.4f m" % origin_error)
		var shaft_world := (pivot.global_transform.basis * (def.get("shaft", Vector3.UP) as Vector3)).normalized()
		var shaft_dot := shaft_world.dot(frame["y"])
		_check(family + "/cabo/" + str(hand), shaft_dot > 0.999,
			"dot=%.4f" % shaft_dot)
		var up_world := (pivot.global_transform.basis * (def.get("up", Vector3.BACK) as Vector3)).normalized()
		var normal_dot := up_world.dot(frame["z"])
		_check(family + "/palma/" + str(hand), normal_dot > 0.999,
			"dot=%.4f" % normal_dot)
		var scales := pivot.global_transform.basis.get_scale()
		var spread := maxf(scales.x, maxf(scales.y, scales.z)) - minf(scales.x, minf(scales.y, scales.z))
		_check(family + "/escala_uniforme/" + str(hand), spread < 0.0005,
			"escala=%s spread=%.5f" % [str(scales), spread])
		var valid := not (is_nan(pivot.global_transform.origin.x) or is_nan(pivot.global_transform.origin.y)
			or is_nan(pivot.global_transform.origin.z) or is_inf(pivot.global_transform.origin.x)
			or is_inf(pivot.global_transform.origin.y) or is_inf(pivot.global_transform.origin.z))
		_check(family + "/transform_valido/" + str(hand), valid, str(pivot.global_transform.origin))
	var secondary := str(def.get("secondary", ""))
	if secondary == "":
		_check(family + "/ik_inativo", float(attachment.get("_ik_weight")) < 0.01,
			"peso=%.2f" % float(attachment.get("_ik_weight")))
	else:
		var wanted_side := "r" if secondary.ends_with("_r") else "l"
		_check(family + "/ik_lado", str(attachment.get("_ik_active_side")) == wanted_side,
			"esperado=%s obtido=%s" % [wanted_side, str(attachment.get("_ik_active_side"))])
		_check(family + "/ik_peso", float(attachment.get("_ik_weight")) > 0.99,
			"peso=%.2f" % float(attachment.get("_ik_weight")))
		var iks: Dictionary = attachment.get("_iks")
		if iks.has(wanted_side):
			var rig: Dictionary = iks[wanted_side]
			var target: Marker3D = rig["target"]
			var shoulder := _bone_world(skeleton, "upperarm_" + wanted_side)
			var elbow := _bone_world(skeleton, "lowerarm_" + wanted_side)
			var hand := _bone_world(skeleton, "hand_" + wanted_side)
			var reach := (elbow - shoulder).length() + (hand - elbow).length()
			var distance := shoulder.distance_to(target.global_position)
			_check(family + "/ik_alcance", distance <= reach * 0.98,
				"dist=%.3f alcance=%.3f" % [distance, reach])

func _audit_fingers(family: String, attachment: WeaponAttachment, skeleton: Skeleton3D) -> void:
	var modifiers: Dictionary = attachment.get("_grip_modifiers")
	for side in modifiers:
		var modifier: GripPoseModifier = modifiers[side]
		if modifier == null or modifier.curl <= 0.01:
			continue
		var hand_index := skeleton.find_bone("hand_" + str(side))
		var hand_gap := -1.0
		if hand_index >= 0:
			var hand_pos := skeleton.get_bone_global_pose(hand_index).origin
			var hand_closest := Geometry3D.get_closest_point_to_segment(
				hand_pos, modifier.handle_from, modifier.handle_to)
			hand_gap = hand_pos.distance_to(hand_closest)
		lines.append("  INFO  %s/mao/%s               distancia mao-cabo=%.3f m" % [
			family, str(side), hand_gap])
		var worst := 0.0
		var valid := true
		for finger in ["index", "middle", "ring"]:
			var tip_index := skeleton.find_bone(finger + "_04_leaf_" + str(side))
			if tip_index < 0:
				continue
			var tip := skeleton.get_bone_global_pose(tip_index).origin
			valid = valid and not (is_nan(tip.x) or is_nan(tip.y) or is_nan(tip.z))
			var closest := Geometry3D.get_closest_point_to_segment(
				tip, modifier.handle_from, modifier.handle_to)
			worst = maxf(worst, tip.distance_to(closest) - modifier.handle_radius)
		_check(family + "/dedos/" + str(side), valid and worst < 0.03,
			"folga maxima=%.3f m" % worst)

func _check(label: String, ok: bool, detail: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		lines.append("  FALHA %-28s %s" % [label, detail])

func _bone_world(skeleton: Skeleton3D, bone_name: String) -> Vector3:
	var index := skeleton.find_bone(bone_name)
	if index < 0:
		return skeleton.global_position
	return (skeleton.global_transform * skeleton.get_bone_global_pose(index)).origin

func _frames(count: int) -> void:
	for i in count:
		await get_tree().process_frame

func _find_skeleton(node: Node) -> Skeleton3D:
	if node is Skeleton3D:
		return node as Skeleton3D
	for child in node.get_children():
		var found := _find_skeleton(child)
		if found != null:
			return found
	return null

func _find_anim(node: Node) -> AnimationPlayer:
	if node is AnimationPlayer:
		return node as AnimationPlayer
	for child in node.get_children():
		var found := _find_anim(child)
		if found != null:
			return found
	return null
