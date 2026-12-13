class_name WeaponManager
extends Node
## Gerencia as duas armas equipadas do jogador e a troca entre elas.
##
## A troca é um pequeno estado, não um teleporte:
## 1. valida (arma, estado do Fighter, troca já em andamento);
## 2. toca a animação de guardar;
## 3. no ponto médio, troca o CombatController e o modelo visual;
## 4. toca a animação de sacar;
## 5. libera o personagem.
##
## Os slots vêm dos equipamentos reais do PlayerProfile ("arma_1"/"arma_2").

signal slots_changed(slots: Array, active_index: int)
signal switch_started(from_weapon: String, to_weapon: String)
signal switch_finished(weapon_id: String, slot_index: int)
signal switch_blocked(reason: String)
signal weapon_equipped(weapon_id: String, slot_index: int)

@export var switch_duration := 0.38
## Fração da troca em que a arma antiga já foi guardada e a nova é sacada.
@export var sheath_fraction := 0.45
@export var allow_switch_in_combat := true

var profile: PlayerProfile
var controller: CombatController
var fighter: Fighter
var visual: Node

var slots: Array = ["", ""]
var active_index := 0
var switching := false

var _timer := 0.0
var _target_index := 0
var _applied := false

func setup(p_profile: PlayerProfile, p_controller: CombatController,
		p_fighter: Fighter, p_visual: Node = null) -> void:
	profile = p_profile
	controller = p_controller
	fighter = p_fighter
	visual = p_visual
	slots[0] = _weapon_in_slot("arma_1")
	slots[1] = _weapon_in_slot("arma_2")
	if slots[0] == "" and slots[1] != "":
		slots[0] = slots[1]
		slots[1] = ""
	active_index = 0
	_apply_weapon(0, true)
	slots_changed.emit(slots.duplicate(), active_index)

func _process(delta: float) -> void:
	if not switching:
		return
	_timer += delta
	var half := switch_duration * clampf(sheath_fraction, 0.05, 0.95)
	if not _applied and _timer >= half:
		_apply_weapon(_target_index)
		_applied = true
	if _timer >= switch_duration:
		switching = false
		active_index = _target_index
		slots_changed.emit(slots.duplicate(), active_index)
		switch_finished.emit(slots[active_index], active_index)

## Seleciona um slot. Retorna true quando a troca (ou a confirmação) entrou
## em execução. force ignora a checagem de estado (usado pelo servidor).
func select_slot(index: int, force := false) -> bool:
	if index < 0 or index >= slots.size():
		return _block_switch("slot inválido")
	if switching:
		return _block_switch("troca em andamento")
	if index == active_index:
		return false
	if slots[index] == "":
		return _block_switch("slot vazio")
	if not force and fighter != null and not fighter.can_act():
		return _block_switch("estado de combate")
	if not force and controller != null and controller.has_method("is_busy") and controller.is_busy():
		return _block_switch("executando ação")
	if not force and not allow_switch_in_combat and fighter != null and fighter.blocking:
		return _block_switch("bloqueando")
	switching = true
	_timer = 0.0
	_target_index = index
	_applied = false
	switch_started.emit(slots[active_index], slots[index])
	Sfx.play("pouch", _sound_position(), -2.0)
	_play_sheathe()
	return true

## Chamada pela entrada do jogador: decide entre execução local e pedido ao
## servidor quando existe um transporte multiplayer.
func request_or_select(index: int) -> bool:
	if _networked() and not multiplayer.is_server():
		request_switch.rpc_id(1, index)
		return true
	return select_slot(index)

func active_weapon() -> String:
	return str(slots[active_index])

## Ficha da arma ativa (inclui modificadores de instância e afinidade).
func weapon() -> Dictionary:
	if controller != null:
		return controller.weapon()
	return CombatData.WEAPONS.get(CombatData.resolve_weapon_id(active_weapon()), {})

func weapon_at(index: int) -> String:
	return str(slots[index]) if index >= 0 and index < slots.size() else ""

## --- Rede -----------------------------------------------------------------

@rpc("any_peer", "call_remote", "reliable")
func request_switch(slot_index: int) -> void:
	if not multiplayer.is_server():
		return
	var peer := multiplayer.get_remote_sender_id()
	if slot_index < 0 or slot_index >= slots.size() or slots[slot_index] == "":
		switch_rejected.rpc_id(peer, "slot inválido")
		return
	if switching:
		switch_rejected.rpc_id(peer, "troca em andamento")
		return
	apply_switch.rpc(slot_index)

@rpc("authority", "call_local", "reliable")
func apply_switch(slot_index: int) -> void:
	select_slot(slot_index, true)

@rpc("authority", "call_remote", "reliable")
func switch_rejected(reason: String) -> void:
	switch_blocked.emit(reason)

## --- Interno --------------------------------------------------------------

func _apply_weapon(index: int, silent := false) -> void:
	var weapon_id := weapon_at(index)
	if controller != null and weapon_id != "":
		controller.set_weapon(weapon_id)
	if visual != null and weapon_id != "":
		if visual.has_method("set_weapon"):
			visual.set_weapon(weapon_id)
		if not silent:
			_play_draw()
	weapon_equipped.emit(weapon_id, index)
	active_index = index

func _play_sheathe() -> void:
	if visual != null and visual.has_method("play_sheathe"):
		visual.play_sheathe()
	else:
		_play_actor_animation(_weapon_animation(false), 0.26)

func _play_draw() -> void:
	Sfx.play("weapon_draw", _sound_position())
	if visual != null and visual.has_method("play_draw"):
		visual.play_draw()
	else:
		_play_actor_animation(_weapon_animation(true), 0.28)

## Animação UAL coerente com a família da arma.
func _weapon_animation(draw: bool) -> String:
	var family := str(weapon().get("familia", ""))
	if family.begins_with("magia"):
		return "Spell_Simple_Enter" if draw else "Spell_Simple_Exit"
	if family == "distancia":
		return "OverhandThrow" if draw else "Sword_Regular_A_Rec"
	if family == "punho":
		return "Punch_Jab" if draw else "Punch_Cross"
	if family == "impacto" or family == "impacto_pesado":
		return "Sword_Heavy_Combo" if draw else "Sword_Regular_A_Rec"
	return "Sword_Regular_A" if draw else "Sword_Regular_A_Rec"

func _play_actor_animation(animation: String, duration: float) -> void:
	if fighter == null or fighter.actor == null:
		return
	if fighter.actor.has_method("play_oneshot_animation"):
		fighter.actor.play_oneshot_animation(animation, duration)

## Avisa a HUD e toca o som de ação negada.
func _block_switch(reason: String) -> bool:
	switch_blocked.emit(reason)
	Sfx.play("ui_denied", _sound_position(), -4.0)
	return false

## Posição do ator para o som 3D (2D quando não existe corpo no mundo).
func _sound_position() -> Vector3:
	if fighter != null and fighter.actor != null:
		return fighter.actor.global_position
	return Vector3.INF

func _weapon_in_slot(slot: String) -> String:
	if profile == null:
		return ""
	return profile.equipped_weapon_id(slot)

## Relê as duas armas da ficha depois de equipar/desequipar no inventário.
func reload_from_profile() -> void:
	if profile == null:
		return
	slots[0] = _weapon_in_slot("arma_1")
	slots[1] = _weapon_in_slot("arma_2")
	if slots[active_index] == "":
		active_index = 1 if slots[1] != "" else 0
	_apply_weapon(active_index, true)
	slots_changed.emit(slots.duplicate(), active_index)

func _networked() -> bool:
	return multiplayer != null and multiplayer.has_multiplayer_peer()
