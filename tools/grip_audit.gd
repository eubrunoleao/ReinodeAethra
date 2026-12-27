extends Node3D
## Auditoria numérica da empunhadura em todas as raças e famílias.
##
## Para cada combinação (6 raças x 9 famílias oficiais) verifica:
## - escala da arma uniforme (sem herdar a deformação não uniforme do corpo);
## - origem do cabo no vazio da palma;
## - eixo do cabo alinhado à linha dos nós dos dedos;
## - normal do modelo alinhada à normal da palma;
## - mão de apoio (IK) no lado correto e com a palma no ponto do cabo;
## - dedos fechando em torno do cabo;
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
		var def: Dictionary = WeaponAttachment.GRIPS.get(family, {})
		# Garante o IK no alvo máximo (ou desligado) durante a medição.
		attachment.set("_ik_weight", 1.0 if str(def.get("secondary", "")) != "" else 0.0)
		await _frames(8)
		_audit_family(family, attachment, skeleton)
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
		_check(family + "/ik_solver", attachment.secondary_ik_wrist_error() < 0.02,
			"erro do punho=%.3f m" % attachment.secondary_ik_wrist_error())
		if attachment.secondary_ik_clamped():
			lines.append("  INFO %-29s alvo fora do alcance do braco: palma a %.3f m" % [
				family + "/ik_alcance", attachment.secondary_ik_error()])
		else:
			_check(family + "/ik_palma", attachment.secondary_ik_error() < 0.03,
				"erro=%.3f m" % attachment.secondary_ik_error())
	_audit_fingers(family, attachment, skeleton, def)

func _audit_fingers(family: String, attachment: WeaponAttachment,
		skeleton: Skeleton3D, def: Dictionary) -> void:
	if float(def.get("curl", 0.7)) <= 0.01:
		return
	var grips: Array = []
	var pivots: Dictionary = attachment.get("_pivots")
	for hand in pivots:
		var pivot: Node3D = pivots[hand]
		if pivot.get_child_count() > 0:
			grips.append([str(hand), pivot.global_transform, Vector3.ZERO, false])
	var secondary := str(def.get("secondary", ""))
	if secondary != "":
		grips.append([secondary, attachment.get("_primary_grip"),
			def.get("secondary_offset", Vector3.ZERO), true])
	var shaft: Vector3 = def.get("shaft", Vector3.UP)
	shaft = shaft.normalized()
	var radius := float(def.get("grip_radius", 0.022)) \
		* float(def.get("scale", 1.0)) * float(attachment.get("_race_scale"))
	for grip in grips:
		var hand: String = grip[0]
		var grip_transform: Transform3D = grip[1]
		var center: Vector3 = grip[2]
		var is_secondary: bool = grip[3]
		var side := "r" if hand.ends_with("_r") else "l"
		var from := _to_skeleton_space(skeleton, grip_transform * (center - shaft * 0.06))
		var to := _to_skeleton_space(skeleton, grip_transform * (center + shaft * 0.10))
		var worst := 0.0
		for finger in ["index", "middle", "ring"]:
			var tip_index := skeleton.find_bone(finger + "_04_leaf_" + side)
			if tip_index < 0:
				continue
			var tip := skeleton.get_bone_global_pose(tip_index).origin
			var closest := Geometry3D.get_closest_point_to_segment(tip, from, to)
			worst = maxf(worst, tip.distance_to(closest) - radius)
		if is_secondary and attachment.secondary_ik_clamped():
			lines.append("  INFO %-29s mao de apoio limitada pelo alcance: folga %.3f m" % [
				family + "/dedos/" + side, worst])
		else:
			_check(family + "/dedos/" + side, worst < 0.03,
				"folga maxima=%.3f m" % worst)

func _to_skeleton_space(skeleton: Skeleton3D, world_point: Vector3) -> Vector3:
	return skeleton.global_transform.affine_inverse() * world_point

func _check(label: String, ok: bool, detail: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		lines.append("  FALHA %-28s %s" % [label, detail])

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
