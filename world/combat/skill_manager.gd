class_name SkillManager
extends Node
## Quatro espaços de habilidades ativas, sempre sincronizados com a arma
## equipada. Não reimplementa dano: delega ao CombatController.
##
## Ao trocar de arma, os quatro slots são recarregados a partir de
## CombatData.abilities_of(arma). Habilidades incompatíveis nunca executam.

signal slots_changed(ids: Array)
signal skill_used(id: String, slot_index: int)
signal skill_failed(id: String, slot_index: int, reason: String)

const SLOT_COUNT := 4

var combat: CombatController
var weapon_manager: WeaponManager
var slots: Array = ["", "", "", ""]

func setup(p_combat: CombatController, p_weapon_manager: WeaponManager) -> void:
	combat = p_combat
	weapon_manager = p_weapon_manager
	if weapon_manager != null:
		weapon_manager.weapon_equipped.connect(_on_weapon_equipped)
	refresh()

func refresh() -> void:
	var ids: Array = combat.abilities() if combat != null else []
	for i in SLOT_COUNT:
		slots[i] = str(ids[i]) if i < ids.size() else ""
	slots_changed.emit(slots.duplicate())

## Executa o slot. aim_dir vem da câmera/alvo do jogador.
func use_slot(index: int, aim_dir: Vector3) -> bool:
	if index < 0 or index >= SLOT_COUNT:
		return false
	var id := str(slots[index])
	if id == "":
		skill_failed.emit("", index, "slot vazio")
		return false
	if weapon_manager != null and weapon_manager.switching:
		skill_failed.emit(id, index, "troca de arma")
		return false
	if combat != null and combat.is_busy():
		skill_failed.emit(id, index, "executando ação")
		return false
	if combat == null or not combat.can_use(id):
		skill_failed.emit(id, index, _reason_for(id))
		return false
	if combat.use_ability(id, aim_dir):
		skill_used.emit(id, index)
		return true
	return false

func ability_at(index: int) -> Dictionary:
	if index < 0 or index >= SLOT_COUNT or str(slots[index]) == "":
		return {}
	return CombatData.ability(str(slots[index]))

func cooldown_remaining(index: int) -> float:
	var def := ability_at(index)
	if def.is_empty() or combat == null:
		return 0.0
	return combat.cooldown_remaining(str(slots[index]))

func cooldown_total(index: int) -> float:
	var def := ability_at(index)
	if def.is_empty():
		return 0.0
	return CombatCalculator.ability_cooldown(def, combat.weapon() if combat != null else {})

func cost(index: int) -> int:
	var def := ability_at(index)
	return CombatCalculator.ability_cost(def) if not def.is_empty() else 0

func key_label(index: int) -> String:
	return Settings.key_label(StringName("ability_%d" % (index + 1)))

## --- Rede -----------------------------------------------------------------

@rpc("any_peer", "call_remote", "reliable")
func request_skill(slot_index: int, aim_dir: Vector3) -> void:
	if not multiplayer.is_server():
		return
	var peer := multiplayer.get_remote_sender_id()
	if weapon_manager != null and weapon_manager.switching:
		skill_rejected.rpc_id(peer, slot_index, "troca de arma")
		return
	if slot_index < 0 or slot_index >= SLOT_COUNT:
		skill_rejected.rpc_id(peer, slot_index, "slot inválido")
		return
	var id := str(slots[slot_index])
	if combat == null or id == "" or not combat.can_use(id):
		skill_rejected.rpc_id(peer, slot_index, "indisponível")
		return
	apply_skill.rpc(slot_index, aim_dir)

@rpc("authority", "call_local", "reliable")
func apply_skill(slot_index: int, aim_dir: Vector3) -> void:
	use_slot(slot_index, aim_dir)

@rpc("authority", "call_remote", "reliable")
func skill_rejected(slot_index: int, reason: String) -> void:
	skill_failed.emit(str(slots[slot_index]) if slot_index >= 0 and slot_index < SLOT_COUNT else "", slot_index, reason)

## --- Interno --------------------------------------------------------------

func _on_weapon_equipped(_weapon_id: String, _slot_index: int) -> void:
	refresh()

func _reason_for(id: String) -> String:
	if combat == null:
		return "sem controlador"
	if combat.cooldown_remaining(id) > 0.0:
		return "recarga"
	var cost_value := CombatCalculator.ability_cost(CombatData.ability(id))
	if combat.mana_atual < float(cost_value):
		return "mana"
	return "indisponível"
