class_name MonsterAnimator
extends Node
## Dá animações UAL aos GLBs do bestiário, que vêm sem AnimationPlayer.
##
## O esqueleto das criaturas usa os mesmos nomes de ossos do rig universal
## (pelvis, spine_02, hand_r, thigh_l...). Criamos um AnimationPlayer sob o
## modelo, copiamos as animações necessárias da UAL1/UAL2 e remapeamos as
## trilhas para o caminho real do Skeleton3D. Nada da biblioteca original é
## alterado.
##
## A arma equipada muda o conjunto: espada usa Sword_*, cajado/varinha usa
## Spell_*, arco usa OverhandThrow e manoplas usam Punch_*. O estilo ajusta a
## velocidade e a postura (ágil, bruto, pesado, arcano, feral).

const UAL1 := "res://animations/UAL1.res"
const UAL2 := "res://animations/UAL2.res"

const ONE_SHOT := ["attack", "cast", "hit", "death"]
const STYLE_SPEED := {
	"feral": 1.0, "agil": 1.25, "bruto": 0.85, "pesado": 0.75, "arcano": 1.0,
}

## Família de combate -> perfil de empunhadura do WeaponAttachment. Reaproveita
## os mesmos modelos KayKit e os mesmos eixos já calibrados para o jogador.
const FAMILY_TO_GRIP := {
	"lamina": "espada", "lamina_pesada": "foice", "punho": "manoplas",
	"distancia": "arco", "magia_pesada": "cajado", "magia_leve": "varinha",
	"haste": "tridente", "lamina_dupla": "adagas", "impacto": "clava",
	"impacto_pesado": "martelo",
}

var visual: Node3D
var skeleton: Skeleton3D
var animation_player: AnimationPlayer
var weapon_id := ""
var style := "feral"

var _state := "idle"
var _one_shot_time := 0.0
var _dead := false
var _last_speed := 0.0
var _current_key := ""
var _weapon_pivot: Node3D
var _weapon_def: Dictionary = {}
var _model_scale := 1.0

## Cria o AnimationPlayer e injeta as animações. Retorna true se funcionou.
func setup(p_visual: Node3D, p_weapon_id := "", p_style := "feral") -> bool:
	visual = p_visual
	weapon_id = p_weapon_id
	style = p_style
	if visual == null:
		return false
	skeleton = _find_skeleton(visual)
	if skeleton == null:
		return false
	var body_scale := skeleton.global_transform.basis.get_scale()
	_model_scale = clampf(pow(absf(body_scale.x * body_scale.y * body_scale.z), 1.0 / 3.0), 0.55, 1.4)
	animation_player = AnimationPlayer.new()
	animation_player.name = "Animacoes"
	visual.add_child(animation_player)
	animation_player.root_node = NodePath("..")
	var library := _build_library()
	if library == null or library.get_animation_list().is_empty():
		return false
	animation_player.add_animation_library("MON", library)
	play_state("idle", 0.0)
	_attach_weapon()
	return true

func _process(delta: float) -> void:
	if animation_player == null:
		return
	_advance_animation(delta)
	_update_weapon_pivot()

func _advance_animation(delta: float) -> void:
	if _one_shot_time > 0.0:
		_one_shot_time = maxf(_one_shot_time - delta, 0.0)
		if _one_shot_time <= 0.0:
			if _state == "death":
				animation_player.pause()
			else:
				play_state("idle")
		return
	if _dead:
		return
	var wanted := "idle"
	if _last_speed >= 5.0:
		wanted = "sprint"
	elif _last_speed >= 2.6:
		wanted = "run"
	elif _last_speed >= 0.2:
		wanted = "walk"
	if wanted != _state:
		play_state(wanted)

## Chamado pelo monstro a cada tick de física com a velocidade horizontal.
func update_movement(speed: float) -> void:
	_last_speed = speed
	if animation_player != null and not ONE_SHOT.has(_state):
		animation_player.speed_scale = clampf(speed / 2.2, 0.65, 1.8) * _style_speed()

func play_attack() -> void:
	play_state("attack", 0.10)

func play_cast() -> void:
	play_state("cast", 0.10)

func play_hit() -> void:
	if _dead:
		return
	play_state("hit", 0.08)

func play_death() -> void:
	_dead = true
	play_state("death", 0.15)

## Volta ao idle (usado quando o monstro renasce).
func play_idle() -> void:
	_dead = false
	_one_shot_time = 0.0
	if animation_player != null:
		animation_player.paused = false
		play_state("idle", 0.1)

## Diagnóstico/teste: o modelo da arma foi preso à mão?
func has_weapon_model() -> bool:
	return _weapon_pivot != null and _weapon_pivot.get_child_count() > 0

func current_state() -> String:
	return _state

func current_animation_name() -> String:
	return _current_key

func is_animateable() -> bool:
	return animation_player != null

## --- Interno --------------------------------------------------------------

func play_state(state: String, blend := 0.15) -> void:
	if animation_player == null:
		return
	var full := "MON/" + state
	if not animation_player.has_animation(full):
		return
	animation_player.play(full, blend)
	_state = state
	_current_key = full
	if ONE_SHOT.has(state):
		var speed := _style_speed()
		animation_player.speed_scale = speed
		var anim := animation_player.get_animation(full)
		_one_shot_time = (anim.length / speed) if anim != null else 0.6
	else:
		_one_shot_time = 0.0

func _build_library() -> AnimationLibrary:
	var library := AnimationLibrary.new()
	var skeleton_path := str(visual.get_path_to(skeleton))
	var specs := _animation_specs()
	for state in specs:
		var entry: Array = specs[state]
		var source_library := load(str(entry[0])) as AnimationLibrary
		if source_library == null or not source_library.has_animation(str(entry[1])):
			continue
		var source := source_library.get_animation(str(entry[1]))
		if source == null:
			continue
		var copy := source.duplicate() as Animation
		if copy == null:
			continue
		_remap_tracks(copy, skeleton_path)
		copy.loop_mode = Animation.LOOP_NONE if ONE_SHOT.has(state) else Animation.LOOP_LINEAR
		copy.resource_name = str(entry[1])
		library.add_animation(state, copy)
	return library

## Conjunto de animações do monstro, dependente da arma.
func _animation_specs() -> Dictionary:
	return {
		"idle": _idle_spec(),
		"walk": [UAL1, "Walk"],
		"run": [UAL1, "Jog_Fwd"],
		"sprint": [UAL1, "Sprint"],
		"attack": _attack_spec(),
		"cast": [UAL1, "Spell_Simple_Shoot"],
		"hit": [UAL1, "Hit_Chest"],
		"death": [UAL1, "Death01"],
	}

func _idle_spec() -> Array:
	var family := _weapon_family()
	if family.begins_with("magia"):
		return [UAL1, "Spell_Simple_Idle"]
	if family == "punho" or family == "":
		return [UAL1, "Idle"]
	return [UAL1, "Sword_Idle"]

func _attack_spec() -> Array:
	var family := _weapon_family()
	if family.begins_with("magia"):
		return [UAL1, "Spell_Simple_Shoot"]
	match family:
		"distancia":
			return [UAL1, "OverhandThrow"]
		"punho":
			return [UAL1, "Punch_Jab"]
		"lamina_dupla":
			return [UAL1, "Sword_Regular_B"]
		"impacto", "impacto_pesado", "lamina_pesada", "haste":
			return [UAL1, "Sword_Heavy_Combo"]
		_:
			return [UAL1, "Sword_Regular_A"]

func _weapon_family() -> String:
	if weapon_id == "":
		return ""
	var resolved := CombatData.resolve_weapon_id(weapon_id)
	return str(CombatData.WEAPONS.get(resolved, {}).get("familia", ""))

func _style_speed() -> float:
	return float(STYLE_SPEED.get(style, 1.0))

## --- Arma na mão -----------------------------------------------------------

## Prende o modelo KayKit da arma na mão direita do esqueleto do monstro,
## reutilizando o perfil de empunhadura do WeaponAttachment.
func _attach_weapon() -> void:
	if weapon_id == "" or skeleton == null:
		return
	var grip_key := str(FAMILY_TO_GRIP.get(_weapon_family(), ""))
	if grip_key == "":
		return
	var def: Dictionary = WeaponAttachment.GRIPS.get(grip_key, {})
	if def.is_empty():
		return
	var packed := load(str(def.get("path", ""))) as PackedScene
	if packed == null:
		return
	var model := packed.instantiate() as Node3D
	if model == null:
		return
	_weapon_def = def
	_weapon_pivot = Node3D.new()
	_weapon_pivot.name = "Arma"
	_weapon_pivot.top_level = true
	visual.add_child(_weapon_pivot)
	_weapon_pivot.add_child(model)
	_update_weapon_pivot()

## Posiciona a arma pela palma da mão a cada quadro, acompanhando a animação.
func _update_weapon_pivot() -> void:
	if _weapon_pivot == null or _weapon_def.is_empty() or skeleton == null:
		return
	var frame := _hand_frame()
	var target := Basis(frame["x"], frame["y"], frame["z"])
	var source := _source_basis(_weapon_def)
	var rotation := target * source.transposed()
	rotation = rotation * Basis(Vector3.UP, deg_to_rad(float(_weapon_def.get("roll", 0.0))))
	var scale_factor := float(_weapon_def.get("scale", 1.0)) * _model_scale
	var offset: Vector3 = _weapon_def.get("offset", Vector3.ZERO) * scale_factor
	var origin: Vector3 = frame["origin"] + target * offset
	_weapon_pivot.global_transform = Transform3D(rotation * scale_factor, origin)

## Referencial da palma usando os ossos disponíveis (o rig do bestiário não
## tem ossos de dedo mindinho, então usamos índice, médio e anelar).
func _hand_frame() -> Dictionary:
	var p_hand := _bone_world("hand_r")
	var p_index := _bone_world("index_01_r")
	var p_middle := _bone_world("middle_01_r")
	var p_ring := _bone_world("ring_01_r")
	var knuckles := (p_index + p_middle + p_ring) / 3.0
	var knuckle := p_index - p_ring
	if knuckle.length_squared() < 0.000001:
		knuckle = Vector3.UP
	knuckle = knuckle.normalized()
	var fingers := p_middle - p_hand
	if fingers.length_squared() < 0.000001:
		fingers = Vector3.FORWARD
	fingers = fingers.normalized()
	var palm_normal := knuckle.cross(fingers)
	if palm_normal.length_squared() < 0.000001:
		palm_normal = Vector3.RIGHT
	palm_normal = palm_normal.normalized()
	var x_axis := knuckle.cross(palm_normal).normalized()
	palm_normal = x_axis.cross(knuckle).normalized()
	var palm := knuckles - fingers * (0.035 * _model_scale) \
		+ palm_normal * (0.012 * _model_scale)
	return {"origin": palm, "x": x_axis, "y": knuckle, "z": palm_normal}

func _source_basis(def: Dictionary) -> Basis:
	var shaft: Vector3 = def.get("shaft", Vector3.UP)
	if shaft.length_squared() < 0.000001:
		shaft = Vector3.UP
	shaft = shaft.normalized()
	var up: Vector3 = def.get("up", Vector3.BACK)
	up = up - shaft * up.dot(shaft)
	if up.length_squared() < 0.000001:
		up = shaft.cross(Vector3.RIGHT)
		if up.length_squared() < 0.000001:
			up = shaft.cross(Vector3.FORWARD)
	up = up.normalized()
	return Basis(shaft.cross(up).normalized(), shaft, up)

func _bone_world(bone_name: String) -> Vector3:
	var index := skeleton.find_bone(bone_name)
	if index < 0:
		return skeleton.global_position
	return (skeleton.global_transform * skeleton.get_bone_global_pose(index)).origin

## As trilhas da UAL apontam para "Armature/Skeleton3D:osso". Se o caminho do
## monstro for outro, troca apenas o prefixo, mantendo o nome do osso.
func _remap_tracks(animation: Animation, skeleton_path: String) -> void:
	for i in animation.get_track_count():
		var path := animation.track_get_path(i)
		var text := str(path)
		var colon := text.find(":")
		if colon < 0:
			continue
		var bone := text.substr(colon + 1)
		animation.track_set_path(i, NodePath("%s:%s" % [skeleton_path, bone]))

func _find_skeleton(node: Node) -> Skeleton3D:
	if node is Skeleton3D:
		return node as Skeleton3D
	for child in node.get_children():
		var found := _find_skeleton(child)
		if found != null:
			return found
	return null
