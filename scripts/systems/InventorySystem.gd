extends Node

## Sistema de inventário - itens, equipamentos, containers

signal inventory_changed
signal item_added(item_id: String, quantity: int)
signal item_removed(item_id: String, quantity: int)
signal equipment_changed(slot: String, item_id: String)
signal container_opened(container_id: String)
signal container_closed(container_id: String)

const MAX_INVENTORY_SLOTS = 40

# Slots de equipamento
enum EquipmentSlot {
	WEAPON_MAIN,
	WEAPON_OFFHAND,
	HELMET,
	ARMOR,
	GLOVES,
	BOOTS,
	AMULET,
	RING_1,
	RING_2,
	BELT,
	CLOAK
}

var inventory: Array[Dictionary] = [] # {item_id, quantity, slot_index}
var equipment: Dictionary = {} # slot -> {item_id, instance_data}
var gold: int = 0

# Containers abertos (baús, lojas, etc.)
var open_containers: Dictionary = {} # container_id -> {items: [], max_slots: int}

# Base de dados de itens (carregada de resource)
@export var item_database: Resource = null

static var instance: InventorySystem = null

func _ready() -> void:
	if instance == null:
		instance = this
		_initialize_inventory()
	else:
		queue_free()

func _initialize_inventory() -> void:
	inventory.resize(MAX_INVENTORY_SLOTS)
	for i in range(MAX_INVENTORY_SLOTS):
		inventory[i] = {"item_id": "", "quantity": 0, "slot_index": i}
	
	# Inicializa slots de equipamento vazios
	for slot in EquipmentSlot:
		equipment[slot] = {"item_id": "", "instance_data": {}}

func get_item_data(item_id: String) -> Dictionary:
	if item_database and item_database.has_method("get_item_data"):
		return item_database.get_item_data(item_id)
	
	# Fallback: dados básicos
	return {
		"id": item_id,
		"name": item_id.capitalize(),
		"description": "",
		"type": "misc",
		"rarity": "common",
		"max_stack": 99,
		"value": 1,
		"icon": "",
		"equip_slot": "",
		"stats": {},
		"requirements": {},
	}

func add_item(item_id: String, quantity: int = 1, target_slot: int = -1) -> bool:
	var item_data = get_item_data(item_id)
	var max_stack = item_data.get("max_stack", 99)
	var remaining = quantity
	
	# Tenta empilhar em slots existentes
	if target_slot == -1:
		for i in range(MAX_INVENTORY_SLOTS):
			var slot = inventory[i]
			if slot.item_id == item_id and slot.quantity < max_stack:
				var can_add = min(max_stack - slot.quantity, remaining)
				slot.quantity += can_add
				remaining -= can_add
				inventory_changed.emit()
				item_added.emit(item_id, can_add)
				if remaining <= 0:
					return true
	
	# Procura slot vazio
	for i in range(MAX_INVENTORY_SLOTS):
		if remaining <= 0:
			break
		var slot = inventory[i]
		if slot.item_id == "":
			var can_add = min(max_stack, remaining)
			slot.item_id = item_id
			slot.quantity = can_add
			remaining -= can_add
			inventory_changed.emit()
			item_added.emit(item_id, can_add)
	
	if remaining > 0:
		EventBus.instance.emit_show_notification("Inventário cheio! %d %s não puderam ser adicionados." % [remaining, item_data.name], "warning")
		return false
	
	return true

func remove_item(item_id: String, quantity: int = 1) -> int:
	var removed = 0
	for i in range(MAX_INVENTORY_SLOTS):
		if removed >= quantity:
			break
		var slot = inventory[i]
		if slot.item_id == item_id:
			var can_remove = min(slot.quantity, quantity - removed)
			slot.quantity -= can_remove
			removed += can_remove
			if slot.quantity <= 0:
				slot.item_id = ""
				slot.quantity = 0
	
	if removed > 0:
		inventory_changed.emit()
		item_removed.emit(item_id, removed)
	
	return removed

func has_item(item_id: String, quantity: int = 1) -> bool:
	var total = 0
	for slot in inventory:
		if slot.item_id == item_id:
			total += slot.quantity
			if total >= quantity:
				return true
	return false

func get_item_count(item_id: String) -> int:
	var total = 0
	for slot in inventory:
		if slot.item_id == item_id:
			total += slot.quantity
	return total

func move_item(from_slot: int, to_slot: int) -> bool:
	if from_slot < 0 or from_slot >= MAX_INVENTORY_SLOTS or to_slot < 0 or to_slot >= MAX_INVENTORY_SLOTS:
		return false
	if from_slot == to_slot:
		return true
	
	var from_item = inventory[from_slot]
	var to_item = inventory[to_slot]
	
	# Se o destino está vazio, move direto
	if to_item.item_id == "":
		inventory[to_slot] = from_item
		inventory[to_slot].slot_index = to_slot
		inventory[from_slot] = {"item_id": "", "quantity": 0, "slot_index": from_slot}
		inventory_changed.emit()
		return true
	
	# Se é o mesmo item, tenta empilhar
	if from_item.item_id == to_item.item_id:
		var item_data = get_item_data(from_item.item_id)
		var max_stack = item_data.get("max_stack", 99)
		var space = max_stack - to_item.quantity
		
		if space >= from_item.quantity:
			# Tudo cabe
			to_item.quantity += from_item.quantity
			inventory[from_slot] = {"item_id": "", "quantity": 0, "slot_index": from_slot}
		else:
			# Só parte cabe
			from_item.quantity -= space
			to_item.quantity = max_stack
		
		inventory_changed.emit()
		return true
	
	# Itens diferentes - troca
	inventory[from_slot] = to_item
	inventory[from_slot].slot_index = from_slot
	inventory[to_slot] = from_item
	inventory[to_slot].slot_index = to_slot
	inventory_changed.emit()
	return true

func equip_item(slot: EquipmentSlot, item_id: String) -> bool:
	var item_data = get_item_data(item_id)
	var equip_slot_name = item_data.get("equip_slot", "")
	
	if equip_slot_name == "":
		return false
	
	# Verifica se o slot corresponde
	var target_slot = -1
	for s in EquipmentSlot:
		if s.to_string() == equip_slot_name:
			target_slot = s
			break
	
	if target_slot == -1 or target_slot != slot:
		return false
	
	# Verifica requisitos
	var requirements = item_data.get("requirements", {})
	if not _check_requirements(requirements):
		EventBus.instance.emit_show_notification("Requisitos não atendidos para equipar %s" % [item_data.name], "error")
		return false
	
	# Desequipa item atual se houver
	var current_item = equipment[slot].item_id
	if current_item != "":
		unequip_item(slot)
	
	# Equipa o novo item
	equipment[slot] = {"item_id": item_id, "instance_data": {}}
	
	# Remove do inventário (assumindo que veio de lá)
	remove_item(item_id, 1)
	
	equipment_changed.emit(slot.to_string(), item_id)
	EventBus.instance.emit_equipment_changed(slot.to_string(), item_id)
	
	# Atualiza stats do jogador
	if PlayerData.instance:
		PlayerData.instance._calculate_derived_stats()
		PlayerData.instance._recalculate_resources()
	
	return true

func unequip_item(slot: EquipmentSlot) -> bool:
	var current_item = equipment[slot].item_id
	if current_item == "":
		return false
	
	# Tenta colocar de volta no inventário
	if not add_item(current_item, 1):
		# Inventário cheio - drop no chão (implementar)
		EventBus.instance.emit_show_notification("Inventário cheio! Item caiu no chão.", "warning")
		_drop_item(current_item)
		return false
	
	equipment[slot] = {"item_id": "", "instance_data": {}}
	equipment_changed.emit(slot.to_string(), "")
	EventBus.instance.emit_equipment_changed(slot.to_string(), "")
	
	if PlayerData.instance:
		PlayerData.instance._calculate_derived_stats()
		PlayerData.instance._recalculate_resources()
	
	return true

func _check_requirements(requirements: Dictionary) -> bool:
	if not PlayerData.instance:
		return true
	
	for req in requirements:
		var player_value = 0
		match req:
			"level":
				player_value = PlayerData.instance.level
			"strength":
				player_value = PlayerData.instance.calculated_stats["strength"]
			"dexterity":
				player_value = PlayerData.instance.calculated_stats["dexterity"]
			"intelligence":
				player_value = PlayerData.instance.calculated_stats["intelligence"]
			_:
				continue
		
		if player_value < requirements[req]:
			return false
	
	return true

func _drop_item(item_id: String) -> void:
	# Implementar drop no mundo
	pass

func get_equipment_stat_bonuses() -> Dictionary:
	var bonuses = {}
	for slot in equipment:
		var item_id = equipment[slot].item_id
		if item_id != "":
			var item_data = get_item_data(item_id)
			var stats = item_data.get("stats", {})
			for stat in stats:
				if bonuses.has(stat):
					bonuses[stat] += stats[stat]
				else:
					bonuses[stat] = stats[stat]
	return bonuses

func get_equipped_item(slot: EquipmentSlot) -> Dictionary:
	return equipment[slot]

func open_container(container_id: String, items: Array[Dictionary], max_slots: int = 20) -> void:
	open_containers[container_id] = {
		"items": items,
		"max_slots": max_slots,
	}
	container_opened.emit(container_id)

func close_container(container_id: String) -> void:
	open_containers.erase(container_id)
	container_closed.emit(container_id)

func get_container_items(container_id: String) -> Array:
	if open_containers.has(container_id):
		return open_containers[container_id].items
	return []

func transfer_to_container(container_id: String, item_id: String, quantity: int) -> bool:
	if not open_containers.has(container_id):
		return false
	
	if remove_item(item_id, quantity) > 0:
		var container = open_containers[container_id]
		var max_stack = get_item_data(item_id).get("max_stack", 99)
		
		# Tenta empilhar
		for slot in container.items:
			if slot.item_id == item_id and slot.quantity < max_stack:
				var can_add = min(max_stack - slot.quantity, quantity)
				slot.quantity += can_add
				quantity -= can_add
				if quantity <= 0:
					return true
		
		# Procura slot vazio
		for slot in container.items:
			if quantity <= 0:
				break
			if slot.item_id == "":
				var can_add = min(max_stack, quantity)
				slot.item_id = item_id
				slot.quantity = can_add
				quantity -= can_add
		
		return true
	return false

func transfer_from_container(container_id: String, item_id: String, quantity: int) -> bool:
	if not open_containers.has(container_id):
		return false
	
	var container = open_containers[container_id]
	var removed = 0
	
	for slot in container.items:
		if removed >= quantity:
			break
		if slot.item_id == item_id:
			var can_remove = min(slot.quantity, quantity - removed)
			slot.quantity -= can_remove
			removed += can_remove
			if slot.quantity <= 0:
				slot.item_id = ""
				slot.quantity = 0
	
	if removed > 0:
		return add_item(item_id, removed)
	
	# Se não conseguiu adicionar, devolve para o container
	for slot in container.items:
		if slot.item_id == "":
			slot.item_id = item_id
			slot.quantity = removed
			break
	
	return false

func add_gold(amount: int) -> void:
	gold += amount
	EventBus.instance.emit_show_notification("Recebeu %d ouro" % [amount], "success")
	inventory_changed.emit()

func spend_gold(amount: int) -> bool:
	if gold >= amount:
		gold -= amount
		inventory_changed.emit()
		return true
	EventBus.instance.emit_show_notification("Ouro insuficiente!", "error")
	return false

func get_save_data() -> Dictionary:
	var inv_data = []
	for slot in inventory:
		if slot.item_id != "":
			inv_data.append({
				"item_id": slot.item_id,
				"quantity": slot.quantity,
				"slot_index": slot.slot_index,
			})
	
	var equip_data = {}
	for slot in equipment:
		if equipment[slot].item_id != "":
			equip_data[slot.to_string()] = equipment[slot]
	
	return {
		"inventory": inv_data,
		"equipment": equip_data,
		"gold": gold,
	}

func load_save_data(save_data: Dictionary) -> void:
	_initialize_inventory()
	
	for item_data in save_data.get("inventory", []):
		var slot_index = item_data.get("slot_index", 0)
		if slot_index >= 0 and slot_index < MAX_INVENTORY_SLOTS:
			inventory[slot_index] = {
				"item_id": item_data.item_id,
				"quantity": item_data.quantity,
				"slot_index": slot_index,
			}
	
	for slot_name in save_data.get("equipment", {}):
		var slot_enum = EquipmentSlot[slot_name]
		equipment[slot_enum] = save_data["equipment"][slot_name]
	
	gold = save_data.get("gold", 0)
	inventory_changed.emit()