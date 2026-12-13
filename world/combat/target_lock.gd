class_name TargetLock
extends Node
## Travamento de alvo opcional. Alterna entre combate livre e alvo fixado
## sem interromper o movimento: apenas orienta a câmera e a mira.
##
## Alvos são nós do grupo "combat_target". Aliados, mortos e o próprio
## jogador são ignorados.

@export var acquire_distance := 22.0
@export var break_distance := 30.0
@export var forward_bias := 0.6

var player: Node3D
var target: Node3D

func setup(p_player: Node3D) -> void:
	player = p_player

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("target_lock"):
		toggle()

func _process(_delta: float) -> void:
	if target == null:
		return
	if not is_instance_valid(target) or _is_dead(target):
		clear()
		return
	if player == null or player.global_position.distance_to(target.global_position) > break_distance:
		clear()

func toggle() -> void:
	if target != null:
		clear()
	else:
		acquire()

func acquire() -> Node3D:
	if player == null:
		return null
	var best: Node3D = null
	var best_score := INF
	var aim := Vector3.FORWARD
	if player.has_method("aim_direction"):
		aim = player.aim_direction()
	for candidate in player.get_tree().get_nodes_in_group("combat_target"):
		if not (candidate is Node3D) or candidate == player or _is_dead(candidate):
			continue
		if player.is_ancestor_of(candidate):
			continue
		var to := (candidate as Node3D).global_position - player.global_position
		var distance := to.length()
		if distance > acquire_distance or distance < 0.01:
			continue
		var flat := Vector3(to.x, 0.0, to.z).normalized()
		var dot := aim.dot(flat)
		var score := distance * (1.0 + (1.0 - dot) * forward_bias)
		if score < best_score:
			best_score = score
			best = candidate as Node3D
	target = best
	if target != null and player.has_method("set_target_lock"):
		player.set_target_lock(target)
	return target

func clear() -> void:
	target = null
	if player != null and player.has_method("clear_target_lock"):
		player.clear_target_lock()

func current() -> Node3D:
	return target

func _is_dead(candidate: Node) -> bool:
	var fighter := DamageSystem.fighter_of(candidate)
	return fighter != null and fighter is Fighter and (fighter as Fighter).dead
