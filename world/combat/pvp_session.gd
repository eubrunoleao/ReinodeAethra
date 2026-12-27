class_name PvpSession
extends Node
## Autoridade de PvP do servidor.
##
## O projeto ainda não possui transporte multiplayer; este nó concentra as
## regras que o servidor deverá validar (alcance, linha de visão, cadência,
## recarga, compensação de latência e dano calculado no servidor) para que a
## camada de rede seja plugada depois sem reescrever o combate.
##
## Em partida local, os validadores podem ser chamados diretamente e são
## cobertos por tools/test_pvp.gd.

signal attack_confirmed(peer_id: int, attack_id: String, result: Dictionary)
signal attack_rejected(peer_id: int, attack_id: String, reason: String)
signal duel_requested(from_peer: int, to_peer: int)
signal duel_started(peer_a: int, peer_b: int)
signal duel_ended(winner: int, loser: int)

const MAX_HISTORY := 32
const MAX_LAG_COMPENSATION := 0.25
const MAX_CLIENT_AHEAD := 0.20
const MAX_CLIENT_BEHIND := 1.0
const MAX_ATTACKS_PER_SECOND := 6.0
const RANGE_SLACK_MELEE := 1.2
const RANGE_SLACK_RANGED := 2.5

var world: Node3D
var server_authoritative := true

var _fighters: Dictionary = {}
var _history: Dictionary = {}
var _last_attack: Dictionary = {}
var _cooldowns: Dictionary = {}
var _duels: Dictionary = {}

func register_peer(peer_id: int, fighter: Fighter) -> void:
	_fighters[peer_id] = fighter
	_history[peer_id] = []
	_cooldowns[peer_id] = {}

func unregister_peer(peer_id: int) -> void:
	_fighters.erase(peer_id)
	_history.erase(peer_id)
	_last_attack.erase(peer_id)
	_cooldowns.erase(peer_id)

func fighter_of(peer_id: int) -> Fighter:
	return _fighters.get(peer_id) as Fighter

## Guarda uma posição autorizada do servidor (chamar no tick de rede).
func record_position(peer_id: int, position: Vector3, timestamp := -1.0) -> void:
	if not _history.has(peer_id):
		_history[peer_id] = []
	var t := timestamp if timestamp >= 0.0 else _now()
	var entries: Array = _history[peer_id]
	entries.append({"t": t, "p": position})
	while entries.size() > MAX_HISTORY:
		entries.pop_front()

## Posição do alvo no instante em que o cliente atacou (limitado a 250 ms).
func compensated_position(peer_id: int, at_time: float) -> Vector3:
	var entries: Array = _history.get(peer_id, [])
	if entries.is_empty():
		var fighter := fighter_of(peer_id)
		return fighter.actor.global_position if fighter != null and fighter.actor != null else Vector3.ZERO
	var now := _now()
	var clamped_time := clampf(at_time, now - MAX_CLIENT_BEHIND, now + MAX_CLIENT_AHEAD)
	# Última amostra conhecida até o instante do ataque. Timestamps iguais
	# (vários registros no mesmo frame) ficam com a amostra mais recente.
	var index := 0
	for i in range(1, entries.size()):
		if float(entries[i]["t"]) <= clamped_time:
			index = i
		else:
			break
	if index + 1 < entries.size():
		var before: Dictionary = entries[index]
		var after: Dictionary = entries[index + 1]
		var span := float(after["t"]) - float(before["t"])
		if span > 0.0001:
			var alpha := clampf((clamped_time - float(before["t"])) / span, 0.0, 1.0)
			return (before["p"] as Vector3).lerp(after["p"] as Vector3, alpha)
	return entries[index]["p"]

## Valida uma intenção de ataque antes de qualquer dano.
## Retorna {ok, motivo, posicao_alvo, arma, habilidade}.
func validate_attack(attacker_id: int, target_id: int, _attack_id: String,
		weapon_id: String, ability_id: String, client_time: float) -> Dictionary:
	var attacker := fighter_of(attacker_id)
	var target := fighter_of(target_id)
	if attacker == null or target == null:
		return _reject("participante desconhecido")
	if attacker.dead or target.dead:
		return _reject("participante derrotado")
	if attacker == target:
		return _reject("alvo inválido")
	var now := _now()
	if client_time > now + MAX_CLIENT_AHEAD or client_time < now - MAX_CLIENT_BEHIND:
		return _reject("carimbo de tempo inválido")
	var last: Dictionary = _last_attack.get(attacker_id, {})
	if not last.is_empty() and now - float(last.get("t", 0.0)) < 1.0 / MAX_ATTACKS_PER_SECOND:
		return _reject("cadência excessiva")
	var resolved := CombatData.resolve_weapon_id(weapon_id)
	if not CombatData.WEAPONS.has(resolved):
		return _reject("arma inválida")
	if ability_id != "":
		var ability := CombatData.ability(ability_id)
		if ability.is_empty() or str(ability.get("arma", "")) != resolved:
			return _reject("habilidade inválida")
		var ready_at := float(_cooldowns.get(attacker_id, {}).get(ability_id, 0.0))
		if now < ready_at:
			return _reject("recarga")
	var target_position := compensated_position(target_id, client_time)
	var weapon: Dictionary = CombatData.WEAPONS[resolved]
	var reach := float(weapon.get("alcance", 3.0))
	var slack := RANGE_SLACK_RANGED if str(weapon.get("familia", "")) == "distancia" or str(weapon.get("familia", "")).begins_with("magia") else RANGE_SLACK_MELEE
	var distance := attacker.actor.global_position.distance_to(target_position)
	if distance > reach + slack:
		return {"ok": false, "motivo": "fora de alcance", "distancia": distance, "limite": reach + slack}
	if not _has_line_of_sight(attacker, target):
		return _reject("sem linha de visão")
	return {
		"ok": true, "motivo": "", "posicao_alvo": target_position,
		"arma": resolved, "habilidade": ability_id, "distancia": distance,
	}

## Resolve o ataque no servidor: valida, calcula o dano com os dados reais e
## aplica na hurtbox de tronco. Nenhum cliente envia números de dano.
func resolve_attack(attacker_id: int, target_id: int, attack_id: String,
		weapon_id: String, ability_id: String, client_time: float) -> Dictionary:
	var validation := validate_attack(attacker_id, target_id, attack_id, weapon_id, ability_id, client_time)
	if not bool(validation.get("ok", false)):
		attack_rejected.emit(attacker_id, attack_id, str(validation.get("motivo", "inválido")))
		return {"ok": false, "motivo": validation.get("motivo", "")}
	var attacker := fighter_of(attacker_id)
	var target := fighter_of(target_id)
	var weapon: Dictionary = CombatData.WEAPONS[validation["arma"]]
	var ability: Dictionary = CombatData.ability(ability_id) if ability_id != "" else {}
	if ability.is_empty():
		ability = {"nome": "Ataque básico", "dano": 1.0, "golpes": 1, "elemento": "fisico"}
	_commit_attack(attacker_id, attack_id, ability_id, weapon)
	var payload := DamageSystem.attack_payload(attacker, target, weapon, ability,
		attacker.rules, {"attack_id": attack_id, "team": attacker.team})
	var hurtbox := _target_hurtbox(target)
	var direction := (target.actor.global_position - attacker.actor.global_position)
	direction.y = 0.0
	direction = direction.normalized() if direction.length_squared() > 0.001 else Vector3.FORWARD
	var result: Dictionary = {"atingido": false}
	if hurtbox != null:
		result = hurtbox.receive_hit(payload, attacker.actor, target.actor.global_position, direction)
		attacker.on_hit_landed(result, payload, target.actor)
	attack_confirmed.emit(attacker_id, attack_id, result)
	return {"ok": true, "resultado": result, "payload": payload}

## --- RPCs (prontos para quando houver MultiplayerPeer) ---------------------

@rpc("any_peer", "call_remote", "reliable")
func request_attack(attack_id: String, weapon_id: String, ability_id: String,
		_aim: Vector3, client_time: float) -> void:
	if not server_authoritative or not multiplayer.is_server():
		return
	var peer := multiplayer.get_remote_sender_id()
	var target_id := _nearest_enemy(peer)
	if target_id < 0:
		attack_rejected.emit(peer, attack_id, "sem alvo")
		return
	var outcome := resolve_attack(peer, target_id, attack_id, weapon_id, ability_id, client_time)
	confirm_attack.rpc_id(peer, attack_id, outcome)

@rpc("authority", "call_remote", "reliable")
func confirm_attack(_attack_id: String, _outcome: Dictionary) -> void:
	# O cliente apenas reproduz o resultado autorizado.
	pass

@rpc("any_peer", "call_remote", "reliable")
func request_duel(target_peer: int) -> void:
	if not multiplayer.is_server():
		return
	var from := multiplayer.get_remote_sender_id()
	_duels[from] = {"alvo": target_peer, "estado": "pendente"}
	duel_requested.emit(from, target_peer)
	duel_invitation.rpc_id(target_peer, from)

@rpc("authority", "call_remote", "reliable")
func duel_invitation(from_peer: int) -> void:
	duel_requested.emit(from_peer, multiplayer.get_unique_id())

@rpc("any_peer", "call_remote", "reliable")
func respond_duel(from_peer: int, accept: bool) -> void:
	if not multiplayer.is_server():
		return
	var responder := multiplayer.get_remote_sender_id()
	if not accept:
		duels_changed.rpc(from_peer, responder, false)
		return
	duel_started.emit(from_peer, responder)
	duels_changed.rpc(from_peer, responder, true)

@rpc("authority", "call_local", "reliable")
func duels_changed(peer_a: int, peer_b: int, started: bool) -> void:
	if started:
		duel_started.emit(peer_a, peer_b)
	else:
		duel_requested.emit(peer_a, peer_b)

## --- Auxiliares -----------------------------------------------------------

func _reject(reason: String) -> Dictionary:
	return {"ok": false, "motivo": reason}

## Só o servidor chama isto, depois de validar. Mantém a validação pura.
func _commit_attack(attacker_id: int, attack_id: String, ability_id: String,
		weapon: Dictionary) -> void:
	var now := _now()
	_last_attack[attacker_id] = {"t": now, "id": attack_id}
	if ability_id != "":
		var ability := CombatData.ability(ability_id)
		_cooldowns[attacker_id][ability_id] = now + CombatCalculator.ability_cooldown(ability, weapon)

func _now() -> float:
	return Time.get_ticks_msec() / 1000.0

func _has_line_of_sight(attacker: Fighter, target: Fighter) -> bool:
	if world == null or attacker.actor == null or target.actor == null:
		return true
	var from := attacker.actor.global_position + Vector3(0, 1.2, 0)
	var to := target.actor.global_position + Vector3(0, 1.0, 0)
	var exclude: Array[RID] = []
	if attacker.actor is CollisionObject3D:
		exclude.append((attacker.actor as CollisionObject3D).get_rid())
	if target.actor is CollisionObject3D:
		exclude.append((target.actor as CollisionObject3D).get_rid())
	var query := PhysicsRayQueryParameters3D.create(from, to, CombatLayers.WORLD, exclude)
	var hit := world.get_world_3d().direct_space_state.intersect_ray(query)
	return hit.is_empty()

func _nearest_enemy(peer_id: int) -> int:
	var self_fighter := fighter_of(peer_id)
	if self_fighter == null:
		return -1
	var best := -1
	var best_distance := INF
	for other_id in _fighters:
		if other_id == peer_id:
			continue
		var other := fighter_of(other_id)
		if other == null or other.dead:
			continue
		if other.team != 0 and other.team == self_fighter.team:
			continue
		var distance := self_fighter.actor.global_position.distance_to(other.actor.global_position)
		if distance < best_distance:
			best_distance = distance
			best = other_id
	return best

func _target_hurtbox(target: Fighter) -> Hurtbox:
	if target.hurtbox_rig == null:
		return null
	var fallback: Hurtbox = null
	for child in target.hurtbox_rig.get_children():
		if child is Hurtbox:
			if (child as Hurtbox).parte == "tronco":
				return child as Hurtbox
			fallback = child as Hurtbox
	return fallback
