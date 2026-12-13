class_name MonsterAnimator
extends Node
## Dá animações UAL aos GLBs do bestiário, que vêm sem AnimationPlayer.
##
## O esqueleto das criaturas usa os mesmos nomes de ossos do rig universal
## (pelvis, spine_02, hand_r, thigh_l...). Criamos um AnimationPlayer sob o
## modelo, copiamos as animações necessárias da UAL1/UAL2 e remapeamos as
## trilhas para o caminho real do Skeleton3D. Nada da biblioteca original é
## alterado.

const UAL1 := "res://animations/UAL1.res"
const UAL2 := "res://animations/UAL2.res"

## estado -> [biblioteca, nome da animação]
const STATE_ANIMATIONS := {
	"idle": [UAL1, "Idle"],
	"walk": [UAL1, "Walk"],
	"run": [UAL1, "Jog_Fwd"],
	"sprint": [UAL1, "Sprint"],
	"attack": [UAL1, "Punch_Jab"],
	"cast": [UAL1, "Spell_Simple_Shoot"],
	"hit": [UAL1, "Hit_Chest"],
	"death": [UAL1, "Death01"],
}

const ONE_SHOT := ["attack", "cast", "hit", "death"]

var visual: Node3D
var skeleton: Skeleton3D
var animation_player: AnimationPlayer

var _state := "idle"
var _one_shot_time := 0.0
var _dead := false
var _last_speed := 0.0

## Cria o AnimationPlayer e injeta as animações. Retorna true se funcionou.
func setup(p_visual: Node3D) -> bool:
	visual = p_visual
	if visual == null:
		return false
	skeleton = _find_skeleton(visual)
	if skeleton == null:
		return false
	animation_player = AnimationPlayer.new()
	animation_player.name = "Animacoes"
	visual.add_child(animation_player)
	animation_player.root_node = NodePath("..")
	var library := _build_library()
	if library == null or library.get_animation_list().is_empty():
		return false
	animation_player.add_animation_library("MON", library)
	play_state("idle", 0.0)
	return true

func _process(delta: float) -> void:
	if animation_player == null:
		return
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
		animation_player.speed_scale = clampf(speed / 2.2, 0.65, 1.8)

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

func current_state() -> String:
	return _state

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
	if ONE_SHOT.has(state):
		animation_player.speed_scale = 1.0
		var anim := animation_player.get_animation(full)
		_one_shot_time = anim.length if anim != null else 0.6
	else:
		_one_shot_time = 0.0

func _build_library() -> AnimationLibrary:
	var library := AnimationLibrary.new()
	var skeleton_path := str(visual.get_path_to(skeleton))
	for state in STATE_ANIMATIONS:
		var entry: Array = STATE_ANIMATIONS[state]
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
		library.add_animation(state, copy)
	return library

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
