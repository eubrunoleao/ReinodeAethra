class_name Inventory
extends Resource
## Mochila do jogador: lista de espaços (ItemData ou null).
##
## A capacidade inicial é de 20 espaços, mas é expansível: a interface se
## adapta a qualquer capacidade maior sem precisar ser reconstruída.

@export var capacity := 20
@export var slots: Array = []

func _init() -> void:
	ensure_capacity()

## Garante que existam exatamente `capacity` espaços (preserva os itens).
func ensure_capacity() -> void:
	capacity = maxi(capacity, 1)
	while slots.size() < capacity:
		slots.append(null)
	if slots.size() > capacity:
		slots.resize(capacity)

func item_at(index: int) -> ItemData:
	if index < 0 or index >= slots.size():
		return null
	return slots[index] as ItemData

func set_slot(index: int, item: ItemData) -> void:
	if index < 0 or index >= slots.size():
		return
	slots[index] = item

func clear_slot(index: int) -> void:
	set_slot(index, null)

func swap_slots(a: int, b: int) -> void:
	if a < 0 or b < 0 or a >= slots.size() or b >= slots.size() or a == b:
		return
	var temp = slots[a]
	slots[a] = slots[b]
	slots[b] = temp

func first_empty() -> int:
	for i in slots.size():
		if slots[i] == null:
			return i
	return -1

func used_count() -> int:
	var count := 0
	for item in slots:
		if item != null:
			count += 1
	return count

## Guarda um item, empilhando se possível. Devolve o índice usado ou -1.
func add_item(item: ItemData) -> int:
	if item == null:
		return -1
	if item.stackable:
		for i in slots.size():
			var stack := slots[i] as ItemData
			if stack != null and stack.can_stack_with(item):
				stack.quantidade += item.quantidade
				return i
	var index := first_empty()
	if index < 0:
		return -1
	slots[index] = item
	return index

## Retira (parte de) um item do espaço. Devolve o ItemData retirado.
func take_item(index: int, amount: int = -1) -> ItemData:
	var item := item_at(index)
	if item == null:
		return null
	var count := item.quantidade if amount < 0 else clampi(amount, 1, item.quantidade)
	if count >= item.quantidade:
		slots[index] = null
		return item
	var taken := item.copy_item(count)
	item.quantidade -= count
	return taken

## Junta todos os itens no início, na ordem atual.
func compact() -> void:
	var items: Array = []
	for item in slots:
		if item != null:
			items.append(item)
	for i in slots.size():
		slots[i] = items[i] if i < items.size() else null

## Aumenta a capacidade (a grade cresce em linhas inteiras).
func expand(extra: int) -> void:
	capacity += maxi(extra, 1)
	ensure_capacity()

## Soma de todas as unidades de um item pelo id.
func total_of(item_id: String) -> int:
	var total := 0
	for item in slots:
		var data := item as ItemData
		if data != null and data.id == item_id:
			total += data.quantidade
	return total

## Primeiro espaço que contém o item (-1 se não existir).
func find_item(item_id: String) -> int:
	for i in slots.size():
		var data := slots[i] as ItemData
		if data != null and data.id == item_id:
			return i
	return -1

func has_item(item_id: String, amount: int = 1) -> bool:
	return amount > 0 and total_of(item_id) >= amount

func free_slots() -> int:
	var count := 0
	for item in slots:
		if item == null:
			count += 1
	return count

## Remove uma quantidade de um item somando todos os espaços que o contêm.
## É tudo ou nada: nada é removido quando o total é insuficiente.
func remove_item(item_id: String, amount: int = 1) -> bool:
	if amount <= 0 or total_of(item_id) < amount:
		return false
	var left := amount
	for i in slots.size():
		var data := slots[i] as ItemData
		if data == null or data.id != item_id:
			continue
		var take := mini(left, data.quantidade)
		data.quantidade -= take
		left -= take
		if data.quantidade <= 0:
			slots[i] = null
		if left == 0:
			break
	return left == 0

## Separa parte de uma pilha para um espaço livre. Devolve o novo índice ou -1.
func split_stack(index: int, amount: int) -> int:
	var data := item_at(index)
	if data == null or amount <= 0 or amount >= data.quantidade:
		return -1
	var target := first_empty()
	if target < 0:
		return -1
	slots[target] = data.copy_item(amount)
	data.quantidade -= amount
	return target

## Move (ou troca) itens entre dois espaços do inventário.
func move_item(from_index: int, to_index: int) -> bool:
	if from_index < 0 or to_index < 0 or from_index >= slots.size() or to_index >= slots.size():
		return false
	if from_index == to_index:
		return false
	swap_slots(from_index, to_index)
	return true
