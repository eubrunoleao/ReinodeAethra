class_name InventoryTab
extends Control
## Aba INVENTÁRIO da ficha do jogador.
##
## Grade de espaços (5 colunas), filtros por categoria real de ItemData,
## seleção de item e painel de detalhes. A grade é expansível: cresce em
## linhas conforme a capacidade da mochila e rola quando passa da altura.

signal equipment_changed
signal inventory_changed

const COLUMNS := 5
const SLOT_SIZE := Vector2(82, 82)
const FILTER_ALL := -1

const FILTERS := [
	{"id": FILTER_ALL, "label": "Todos"},
	{"id": ItemData.Category.EQUIPAMENTO, "label": "Equipamentos"},
	{"id": ItemData.Category.ARMA, "label": "Armas"},
	{"id": ItemData.Category.CONSUMIVEL, "label": "Consumíveis"},
	{"id": ItemData.Category.LIVRO, "label": "Livros"},
	{"id": ItemData.Category.MATERIAL, "label": "Materiais"},
	{"id": ItemData.Category.OUTRO, "label": "Outros"},
]

var profile: PlayerProfile

var _owner_label: Label
var _capacity_label: Label
var _grid: GridContainer
var _grid_scroll: ScrollContainer
var _empty_label: Label
var _details_box: VBoxContainer
var _filter_buttons: Dictionary = {}
var _slot_widgets: Array = []
var _visible_indices: Array = []

var _filter := FILTER_ALL
var _selected := -1
var _grid_signature := ""
var _confirm_dialog: ConfirmationDialog
var _notice_dialog: AcceptDialog
var _pending_book := ""
var _move_source := -1

func setup(p_profile: PlayerProfile) -> void:
	profile = p_profile
	_build_ui()
	refresh()

# --- Construção --------------------------------------------------------------

func _build_ui() -> void:
	var root := VBoxContainer.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_theme_constant_override("separation", 10)
	add_child(root)

	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 10)
	root.add_child(header)

	_owner_label = AethraTheme.label("Mochila", 15, AethraTheme.GOLD_BRIGHT)
	header.add_child(_owner_label)

	_capacity_label = AethraTheme.dim("", 11)
	_capacity_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	header.add_child(_capacity_label)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(spacer)

	if OS.is_debug_build():
		var expand_button := _small_button("+5 espaços (teste)", "Expande a mochila para testar a grade rolável.")
		expand_button.pressed.connect(_on_expand)
		header.add_child(expand_button)

	var organize := _small_button("Organizar", "Junta os itens no início da mochila.")
	organize.pressed.connect(_on_organize)
	header.add_child(organize)

	root.add_child(_build_filters())

	var main := HBoxContainer.new()
	main.add_theme_constant_override("separation", 12)
	main.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(main)

	var grid_panel := PanelContainer.new()
	grid_panel.add_theme_stylebox_override("panel", AethraTheme.inset_box())
	grid_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	main.add_child(grid_panel)

	var grid_margin := MarginContainer.new()
	grid_margin.add_theme_constant_override("margin_left", 4)
	grid_margin.add_theme_constant_override("margin_right", 4)
	grid_margin.add_theme_constant_override("margin_top", 4)
	grid_margin.add_theme_constant_override("margin_bottom", 4)
	grid_panel.add_child(grid_margin)

	_grid_scroll = ScrollContainer.new()
	_grid_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_grid_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_grid_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	grid_margin.add_child(_grid_scroll)

	var grid_content := VBoxContainer.new()
	grid_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid_content.add_theme_constant_override("separation", 8)
	_grid_scroll.add_child(grid_content)

	_empty_label = AethraTheme.dim("Nenhum item nesta categoria.", 12)
	_empty_label.visible = false
	grid_content.add_child(_empty_label)

	_grid = GridContainer.new()
	_grid.columns = COLUMNS
	_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_grid.add_theme_constant_override("h_separation", 8)
	_grid.add_theme_constant_override("v_separation", 8)
	grid_content.add_child(_grid)

	var details_panel := PanelContainer.new()
	details_panel.add_theme_stylebox_override("panel", AethraTheme.inset_box())
	details_panel.custom_minimum_size = Vector2(300, 0)
	main.add_child(details_panel)

	var details_scroll := ScrollContainer.new()
	details_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	details_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	details_panel.add_child(details_scroll)

	_details_box = VBoxContainer.new()
	_details_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_details_box.add_theme_constant_override("separation", 5)
	details_scroll.add_child(_details_box)

	_confirm_dialog = ConfirmationDialog.new()
	_confirm_dialog.title = "Aplicar Livro de Adição"
	_confirm_dialog.ok_button_text = "Aplicar permanentemente"
	_confirm_dialog.cancel_button_text = "Cancelar"
	_confirm_dialog.confirmed.connect(_on_book_confirmed)
	add_child(_confirm_dialog)

	_notice_dialog = AcceptDialog.new()
	_notice_dialog.title = "Inventário"
	add_child(_notice_dialog)

func _build_filters() -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	for entry in FILTERS:
		var id: int = entry["id"]
		var button := _small_button(str(entry["label"]), "Mostra apenas esta categoria.")
		button.toggle_mode = true
		button.pressed.connect(_on_filter_pressed.bind(id))
		_filter_buttons[id] = button
		row.add_child(button)
	_update_filter_styles()
	return row

func _small_button(text: String, tooltip: String) -> Button:
	var button := Button.new()
	button.text = text
	button.tooltip_text = tooltip
	button.add_theme_font_size_override("font_size", 11)
	button.add_theme_stylebox_override("normal", AethraTheme.button_box())
	button.add_theme_stylebox_override("hover", AethraTheme.button_box(AethraTheme.BG_SLOT_HOVER, AethraTheme.GOLD))
	button.add_theme_stylebox_override("pressed", AethraTheme.button_box(AethraTheme.BG_SLOT_HOVER, AethraTheme.GOLD_BRIGHT))
	button.add_theme_color_override("font_color", AethraTheme.TEXT_DIM)
	button.add_theme_color_override("font_pressed_color", AethraTheme.GOLD_BRIGHT)
	return button

# --- Atualização -------------------------------------------------------------

func refresh() -> void:
	if profile == null:
		return
	var inventory := profile.inventory
	if inventory == null:
		return
	inventory.ensure_capacity()

	_owner_label.text = "Mochila de %s" % profile.player_name
	_capacity_label.text = "%d / %d espaços" % [inventory.used_count(), inventory.capacity]

	var signature := "%d|%d" % [inventory.capacity, _filter]
	if signature != _grid_signature:
		_rebuild_grid()
	_update_slots()
	_update_details()

func _rebuild_grid() -> void:
	var inventory := profile.inventory
	_grid_signature = "%d|%d" % [inventory.capacity, _filter]
	for child in _grid.get_children():
		_grid.remove_child(child)
		child.queue_free()
	_slot_widgets.clear()
	_visible_indices.clear()
	for index in inventory.capacity:
		var item := inventory.item_at(index)
		if _filter != FILTER_ALL and (item == null or item.categoria != _filter):
			continue
		_visible_indices.append(index)
		var widget := ItemSlot.new()
		widget.custom_minimum_size = SLOT_SIZE
		widget.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		widget.pressed.connect(_on_slot_pressed.bind(index))
		_grid.add_child(widget)
		_slot_widgets.append(widget)
	_empty_label.visible = _visible_indices.is_empty()

func _update_slots() -> void:
	var inventory := profile.inventory
	for i in _slot_widgets.size():
		var index: int = _visible_indices[i]
		var widget: ItemSlot = _slot_widgets[i]
		var item := inventory.item_at(index)
		if item == null:
			widget.set_blank()
		else:
			widget.set_item(item)
		widget.set_selected(index == _selected)

func _update_details() -> void:
	for child in _details_box.get_children():
		_details_box.remove_child(child)
		child.queue_free()

	_details_box.add_child(AethraTheme.section("DETALHES"))

	var item := profile.inventory.item_at(_selected) if _selected >= 0 else null
	if item == null:
		_selected = -1
		_details_box.add_child(AethraTheme.dim("Selecione um item na grade para ver nome, raridade, quantidade e descrição.", 11))
		return

	var title := AethraTheme.label(item.nome, 14, item.rarity_color())
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_details_box.add_child(title)

	var chips := HBoxContainer.new()
	chips.add_theme_constant_override("separation", 4)
	chips.add_child(AethraTheme.chip(item.rarity_name(), item.rarity_color()))
	chips.add_child(AethraTheme.chip(item.category_name(), AethraTheme.SILVER))
	_details_box.add_child(chips)

	var quantity := AethraTheme.label("Quantidade: %d" % item.quantidade, 11, AethraTheme.GOLD)
	_details_box.add_child(quantity)

	if item.bonus_text() != "":
		_details_box.add_child(AethraTheme.label(item.bonus_text(), 11, AethraTheme.AZURE))

	if item.descricao != "":
		var desc := AethraTheme.dim(item.descricao, 11)
		desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_details_box.add_child(desc)

	if item.equip_slot != "":
		var slot_label := str(PlayerProfile.SLOT_LABELS.get(item.equip_slot, item.equip_slot))
		_details_box.add_child(AethraTheme.dim("Equipável em: %s" % slot_label, 11))
		var equip := _small_button("Equipar", "Equipa este item no slot %s." % slot_label)
		equip.pressed.connect(_on_equip.bind(_selected))
		_details_box.add_child(equip)
		var current := profile.equipped_item(item.equip_slot)
		if current != null and current != item:
			_details_box.add_child(AethraTheme.dim("Equipado agora: %s" % current.nome, 10))
			var comparison := _compare_bonus(item.bonus, current.bonus)
			if comparison != "":
				_details_box.add_child(AethraTheme.label("Comparação: %s" % comparison, 10, AethraTheme.AZURE))

	if item.is_permanent():
		_details_box.add_child(AethraTheme.chip("Permanente", AethraTheme.GOLD))
		if profile.applied_books.has(item.id):
			_details_box.add_child(AethraTheme.label("Já aplicado a este personagem.", 11, AethraTheme.TEXT_DIM))
		else:
			var use := _small_button("Usar permanentemente", "Consome o livro e grava o bônus para sempre.")
			use.pressed.connect(_ask_apply_book.bind(_selected))
			_details_box.add_child(use)

	if item.quantidade > 1:
		var split := _small_button("Separar metade", "Move metade da pilha para um espaço livre.")
		split.pressed.connect(_on_split.bind(_selected))
		_details_box.add_child(split)

	var move := _small_button("Mover", "Escolha outro espaço para trocar os itens de lugar.")
	move.pressed.connect(_begin_move.bind(_selected))
	_details_box.add_child(move)

## Diferença de atributos entre o item novo e o equipado.
func _compare_bonus(candidate: Dictionary, current: Dictionary) -> String:
	var delta := {}
	for key in ProgressionData.STAT_KEYS:
		var diff := int(candidate.get(key, 0)) - int(current.get(key, 0))
		if diff != 0:
			delta[key] = diff
	return ProgressionData.bonus_text(delta)

# --- Ações -------------------------------------------------------------------

func _on_slot_pressed(index: int) -> void:
	# Modo de movimentação: o próximo clique escolhe o destino.
	if _move_source >= 0 and index != _move_source:
		profile.inventory.move_item(_move_source, index)
		_selected = index
		_move_source = -1
		Sfx.play("item_move")
		refresh()
		inventory_changed.emit()
		return
	_selected = index
	_update_slots()
	_update_details()

func _on_filter_pressed(id: int) -> void:
	_filter = id
	_selected = -1
	_update_filter_styles()
	_rebuild_grid()
	_update_slots()
	_update_details()

func _update_filter_styles() -> void:
	for id in _filter_buttons:
		var button: Button = _filter_buttons[id]
		var active: bool = int(id) == _filter
		button.add_theme_color_override("font_color",
			AethraTheme.GOLD_BRIGHT if active else AethraTheme.TEXT_DIM)
		button.add_theme_stylebox_override("normal",
			AethraTheme.button_box(AethraTheme.BG_SLOT_HOVER if active else AethraTheme.BG_SLOT,
				AethraTheme.GOLD if active else AethraTheme.AZURE_DIM))

func _on_equip(index: int) -> void:
	if profile.equip_from_inventory(index):
		_selected = -1
		Sfx.play("item_equip")
		refresh()
		equipment_changed.emit()

func _on_organize() -> void:
	profile.inventory.compact()
	Sfx.play("item_move")
	refresh()

func _on_expand() -> void:
	profile.inventory.expand(5)
	Sfx.play("pouch")
	_rebuild_grid()
	refresh()

# --- Ações de item -----------------------------------------------------------

func _begin_move(index: int) -> void:
	_move_source = index
	_update_details()

func _on_split(index: int) -> void:
	var item := profile.inventory.item_at(index)
	if item == null:
		return
	if profile.inventory.split_stack(index, floori(float(item.quantidade) / 2.0)) < 0:
		_notice_dialog.dialog_text = "Não há espaço livre para separar a pilha."
		_notice_dialog.popup_centered()
		return
	Sfx.play("item_move")
	refresh()
	inventory_changed.emit()

func _ask_apply_book(index: int) -> void:
	var item := profile.inventory.item_at(index)
	if item == null:
		return
	var book := BookData.get_book(item.id)
	_pending_book = item.id
	_confirm_dialog.dialog_text = "Aplicar %s?\n\nEfeito provisório: %s\n\nO livro será consumido e o bônus ficará PERMANENTE. Esta ação não pode ser desfeita." % [
		item.nome, ProgressionData.bonus_text(book.get("efeito", {}))]
	_confirm_dialog.popup_centered(Vector2i(560, 230))

func _on_book_confirmed() -> void:
	if _pending_book == "":
		return
	var book_id := _pending_book
	_pending_book = ""
	var result := profile.apply_book(book_id)
	if bool(result["ok"]):
		_selected = -1
		Sfx.play("book_flip")
		refresh()
		inventory_changed.emit()
		equipment_changed.emit()
	else:
		_notice_dialog.dialog_text = "Não foi possível aplicar o livro: %s." % str(result["motivo"])
		_notice_dialog.popup_centered()
