class_name CharacterTab
extends Control
## Aba PERSONAGEM da ficha do jogador.
##
## Preserva a estrutura aprovada: retrato 3D à esquerda, vestuário ao lado,
## atributos em barras horizontais, progressão, dois slots de arma e cinco
## Livros de Adição. Apenas a apresentação foi refinada.

signal equipment_changed

const STAT_MAX := {
	"forca": 100, "magia": 100, "mana": 1000,
	"defesa": 100, "agilidade": 100, "roubo_de_vida": 30,
}

const STAT_COLORS := {
	"forca": Color(0.86, 0.36, 0.30),
	"magia": Color(0.64, 0.44, 0.95),
	"mana": Color(0.30, 0.55, 0.95),
	"defesa": Color(0.86, 0.70, 0.30),
	"agilidade": Color(0.40, 0.80, 0.50),
	"roubo_de_vida": Color(0.82, 0.20, 0.36),
}

const SLOT_TITLES := PlayerProfile.SLOT_LABELS

var profile: PlayerProfile

var _name_label: Label
var _chips_box: HBoxContainer
var _level_label: Label
var _xp_bar: ProgressBar
var _xp_label: Label
var _race_desc: Label
var _affinity_label: Label
var _choice_box: VBoxContainer
var _details_box: VBoxContainer
var _hint: Label
var _stat_bars: Dictionary = {}
var _stat_values: Dictionary = {}
var _slots: Dictionary = {}
var _selected_slot := ""
var _weapon_popup: Control
var _weapon_popup_box: VBoxContainer
var _weapon_popup_title: Label
var _weapon_popup_slot := ""
var _confirm_dialog: ConfirmationDialog
var _notice_dialog: AcceptDialog
var _pending_book := ""
var _book_feedback := ""

var _portrait_container: SubViewportContainer
var _portrait_viewport: SubViewport
var _portrait_model: Node3D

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

	var body := HBoxContainer.new()
	body.add_theme_constant_override("separation", 12)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(body)

	body.add_child(_build_portrait_panel())
	body.add_child(_build_clothing_panel())
	body.add_child(_build_right_column())

	_build_bottom(root)
	_build_weapon_popup()

	_hint = AethraTheme.dim("Clique em um slot para ver os detalhes; em Arma I/II para trocar a família de arma.")
	root.add_child(_hint)

	_confirm_dialog = ConfirmationDialog.new()
	_confirm_dialog.title = "Aplicar Livro de Adição"
	_confirm_dialog.ok_button_text = "Aplicar permanentemente"
	_confirm_dialog.cancel_button_text = "Cancelar"
	_confirm_dialog.confirmed.connect(_on_book_confirmed)
	add_child(_confirm_dialog)

	_notice_dialog = AcceptDialog.new()
	_notice_dialog.title = "Livros de Adição"
	add_child(_notice_dialog)

func _build_portrait_panel() -> PanelContainer:
	var panel := _inset_panel()
	panel.custom_minimum_size = Vector2(238, 0)

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 6)
	panel.add_child(col)

	var frame := PanelContainer.new()
	var frame_style := AethraTheme.slot_box(Color(AethraTheme.GOLD_DIM, 0.9), Color(0.015, 0.025, 0.045), 8)
	frame_style.content_margin_left = 3
	frame_style.content_margin_right = 3
	frame_style.content_margin_top = 3
	frame_style.content_margin_bottom = 3
	frame.add_theme_stylebox_override("panel", frame_style)
	col.add_child(frame)

	_portrait_container = SubViewportContainer.new()
	_portrait_container.custom_minimum_size = Vector2(0, 196)
	_portrait_container.stretch = true
	frame.add_child(_portrait_container)

	_portrait_viewport = SubViewport.new()
	_portrait_viewport.size = Vector2i(196, 196)
	_portrait_viewport.own_world_3d = true
	_portrait_viewport.transparent_bg = false
	_portrait_viewport.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	_portrait_viewport.msaa_3d = Viewport.MSAA_2X
	_portrait_container.add_child(_portrait_viewport)

	_name_label = AethraTheme.label("Aventureiro", 17, AethraTheme.GOLD_BRIGHT)
	_name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(_name_label)

	_chips_box = HBoxContainer.new()
	_chips_box.alignment = BoxContainer.ALIGNMENT_CENTER
	_chips_box.add_theme_constant_override("separation", 4)
	col.add_child(_chips_box)

	var level_row := HBoxContainer.new()
	col.add_child(level_row)
	_level_label = AethraTheme.label("Nível 1", 12, AethraTheme.GOLD)
	level_row.add_child(_level_label)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	level_row.add_child(spacer)
	_xp_label = AethraTheme.dim("0 / 0 XP", 11)
	level_row.add_child(_xp_label)

	_xp_bar = ProgressBar.new()
	_xp_bar.show_percentage = false
	_xp_bar.custom_minimum_size = Vector2(0, 8)
	_xp_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var xp_bg := StyleBoxFlat.new()
	xp_bg.bg_color = Color(0.05, 0.07, 0.10)
	xp_bg.set_corner_radius_all(4)
	_xp_bar.add_theme_stylebox_override("background", xp_bg)
	var xp_fill := StyleBoxFlat.new()
	xp_fill.bg_color = AethraTheme.GOLD
	xp_fill.set_corner_radius_all(4)
	_xp_bar.add_theme_stylebox_override("fill", xp_fill)
	col.add_child(_xp_bar)

	return panel

func _build_clothing_panel() -> PanelContainer:
	var panel := _inset_panel()
	panel.custom_minimum_size = Vector2(124, 0)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 6)
	panel.add_child(col)
	col.add_child(AethraTheme.section("VESTUÁRIO"))
	for slot_id in ["chapeu", "camisa", "calca", "sapato"]:
		col.add_child(_make_slot(slot_id, _slot_kind(slot_id), SLOT_TITLES[slot_id], Vector2(104, 64)))
	return panel

func _build_right_column() -> VBoxContainer:
	var right := VBoxContainer.new()
	right.add_theme_constant_override("separation", 10)
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	var stats_panel := _inset_panel()
	var stats_box := VBoxContainer.new()
	stats_box.add_theme_constant_override("separation", 4)
	stats_panel.add_child(stats_box)
	stats_box.add_child(AethraTheme.section("ATRIBUTOS"))
	for key in ProgressionData.STAT_KEYS:
		stats_box.add_child(_build_stat_row(key))
	right.add_child(stats_panel)

	var prog_panel := _inset_panel()
	var prog_box := VBoxContainer.new()
	prog_box.add_theme_constant_override("separation", 5)
	prog_panel.add_child(prog_box)
	prog_box.add_child(AethraTheme.section("PROGRESSÃO"))

	_race_desc = AethraTheme.dim("", 12)
	_race_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	prog_box.add_child(_race_desc)

	_affinity_label = AethraTheme.label("", 11, AethraTheme.GOLD)
	prog_box.add_child(_affinity_label)

	_choice_box = VBoxContainer.new()
	_choice_box.add_theme_constant_override("separation", 5)
	prog_box.add_child(_choice_box)

	right.add_child(prog_panel)
	return right

func _build_stat_row(key: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 7)

	var mark := AethraTheme.label("◆", 11, STAT_COLORS[key])
	mark.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(mark)

	var name_label := AethraTheme.label(ProgressionData.STAT_NAMES[key], 13)
	name_label.custom_minimum_size = Vector2(96, 0)
	name_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(name_label)

	var bar := ProgressBar.new()
	bar.max_value = STAT_MAX.get(key, 100)
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(0, 16)
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_style_stat_bar(bar, key)
	row.add_child(bar)

	var value := AethraTheme.label("0", 14, STAT_COLORS[key])
	value.custom_minimum_size = Vector2(58, 0)
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	value.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(value)

	_stat_bars[key] = bar
	_stat_values[key] = value
	return row

func _build_bottom(parent: VBoxContainer) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	parent.add_child(row)

	var weapons := _inset_panel()
	var weapons_box := VBoxContainer.new()
	weapons_box.add_theme_constant_override("separation", 5)
	weapons.add_child(weapons_box)
	weapons_box.add_child(AethraTheme.section("ARMAS"))
	var weapon_row := HBoxContainer.new()
	weapon_row.add_theme_constant_override("separation", 6)
	weapons_box.add_child(weapon_row)
	for slot_id in ["arma_1", "arma_2"]:
		weapon_row.add_child(_make_slot(slot_id, "sword", SLOT_TITLES[slot_id], Vector2(104, 64)))
	row.add_child(weapons)

	var books := _inset_panel()
	var books_box := VBoxContainer.new()
	books_box.add_theme_constant_override("separation", 5)
	books.add_child(books_box)
	books_box.add_child(AethraTheme.section("LIVROS DE ADIÇÃO"))
	var book_row := HBoxContainer.new()
	book_row.add_theme_constant_override("separation", 6)
	books_box.add_child(book_row)
	for slot_id in ["livro_1", "livro_2", "livro_3", "livro_4", "livro_5"]:
		book_row.add_child(_make_slot(slot_id, "book", SLOT_TITLES[slot_id], Vector2(88, 64)))
	row.add_child(books)

	var details := _inset_panel()
	details.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	details.custom_minimum_size = Vector2(260, 0)
	var details_scroll := ScrollContainer.new()
	details_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	details_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	details.add_child(details_scroll)
	_details_box = VBoxContainer.new()
	_details_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_details_box.add_theme_constant_override("separation", 4)
	details_scroll.add_child(_details_box)
	row.add_child(details)
	_show_default_details()

func _inset_panel() -> PanelContainer:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", AethraTheme.inset_box())
	return panel

func _make_slot(slot_id: String, kind: String, title: String, min_size: Vector2) -> ItemSlot:
	var slot := ItemSlot.new()
	slot.custom_minimum_size = min_size
	slot.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slot.set_empty(kind, title)
	slot.pressed.connect(_on_slot_pressed.bind(slot_id))
	_slots[slot_id] = slot
	return slot

func _slot_kind(slot_id: String) -> String:
	match slot_id:
		"chapeu":
			return "hat"
		"camisa":
			return "shirt"
		"calca":
			return "pants"
		"sapato":
			return "shoes"
	if slot_id.begins_with("livro"):
		return "book"
	if slot_id.begins_with("arma"):
		return "sword"
	return "generic"

# --- Atualização -------------------------------------------------------------

func refresh() -> void:
	if profile == null:
		return
	_name_label.text = profile.player_name
	_rebuild_chips()

	_level_label.text = "Nível %d" % profile.level
	_xp_bar.max_value = profile.xp_to_next()
	_xp_bar.value = profile.xp
	_xp_label.text = "%d / %d XP" % [profile.xp, profile.xp_to_next()]

	var stats := profile.stats()
	for key in ProgressionData.STAT_KEYS:
		var value := int(stats.get(key, 0))
		var bar: ProgressBar = _stat_bars[key]
		bar.value = minf(value, bar.max_value)
		(_stat_values[key] as Label).text = str(value) + ("%" if key == "roubo_de_vida" else "")

	var race_def: Dictionary = ProgressionData.RACES.get(profile.race_id, {})
	_race_desc.text = str(race_def.get("descricao", ""))
	var affinity := WeaponData.race_affinity(profile.race_id)
	if affinity != "":
		var family := str(WeaponData.get_weapon(affinity).get("familia", WeaponData.name_of(affinity)))
		_affinity_label.text = "Afinidade racial: %s (%s)" % [WeaponData.name_of(affinity), family]
	else:
		_affinity_label.text = "Afinidade racial: nenhuma"

	for slot_id in _slots:
		_refresh_slot(slot_id)

	_rebuild_choices()
	_refresh_selected_details()

func _rebuild_chips() -> void:
	for child in _chips_box.get_children():
		_chips_box.remove_child(child)
		child.queue_free()
	_chips_box.add_child(AethraTheme.chip(profile.race_title(), AethraTheme.AZURE))
	if profile.class_id != "":
		_chips_box.add_child(AethraTheme.chip(profile.class_title(), AethraTheme.GOLD))
	if profile.subclass_id != "":
		_chips_box.add_child(AethraTheme.chip(profile.subclass_title(), Color(0.68, 0.45, 0.95)))

func _refresh_slot(slot_id: String) -> void:
	var slot: ItemSlot = _slots[slot_id]
	if slot_id.begins_with("livro"):
		# Os cinco slots mostram os primeiros livros PERMANENTES já aplicados.
		var index := int(slot_id.get_slice("_", 1)) - 1
		if index >= 0 and index < profile.applied_books.size():
			var book_id := str(profile.applied_books[index])
			var book := BookData.get_book(book_id)
			slot.set_display("book", SLOT_TITLES[slot_id], str(book.get("nome", book_id)),
				int(book.get("raridade_index", 0)), 0, str(book.get("icone", "")))
		else:
			slot.set_empty("book", SLOT_TITLES[slot_id])
		return
	if PlayerProfile.WEAPON_SLOTS.has(slot_id):
		var weapon_id := profile.equipped_weapon_id(slot_id)
		if weapon_id == "":
			slot.set_empty("sword", SLOT_TITLES[slot_id])
		else:
			var affinity := " · afinidade" if profile.has_racial_affinity(weapon_id) else ""
			slot.set_display("sword", SLOT_TITLES[slot_id], WeaponData.name_of(weapon_id) + affinity)
		return
	var item := profile.equipped_item(slot_id)
	if item == null:
		slot.set_empty(_slot_kind(slot_id), SLOT_TITLES[slot_id])
	else:
		slot.set_item(item)

func _style_stat_bar(bar: ProgressBar, key: String) -> void:
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.05, 0.07, 0.11, 0.95)
	bg.border_color = Color(0.20, 0.26, 0.36, 0.6)
	bg.set_border_width_all(1)
	bg.set_corner_radius_all(4)
	bar.add_theme_stylebox_override("background", bg)
	var fill := StyleBoxFlat.new()
	fill.bg_color = STAT_COLORS.get(key, AethraTheme.AZURE)
	fill.set_corner_radius_all(4)
	bar.add_theme_stylebox_override("fill", fill)

# --- Progressão --------------------------------------------------------------

func _rebuild_choices() -> void:
	for child in _choice_box.get_children():
		_choice_box.remove_child(child)
		child.queue_free()

	if profile.class_id == "":
		if profile.level >= ProgressionData.CLASS_LEVEL:
			_choice_box.add_child(_choice_label("Escolha sua classe:"))
			var grid := _choice_grid(3)
			_choice_box.add_child(grid)
			for id in ProgressionData.class_ids():
				var def: Dictionary = ProgressionData.CLASSES[id]
				var text := "%s · %s" % [def["nome"], ProgressionData.bonus_text(def.get("bonus", {}))]
				var button := _choice_button(text, str(def.get("descricao", "")))
				button.pressed.connect(_on_class_chosen.bind(id))
				grid.add_child(button)
		else:
			_choice_box.add_child(_locked_row("Classe bloqueada", "Nível %d" % ProgressionData.CLASS_LEVEL))
		return

	var class_def: Dictionary = ProgressionData.CLASSES.get(profile.class_id, {})
	_choice_box.add_child(_choice_label(str(class_def.get("descricao", ""))))

	if profile.subclass_id != "":
		var sub_def: Dictionary = ProgressionData.SUBCLASSES.get(profile.subclass_id, {})
		_choice_box.add_child(_choice_label("Subclasse · %s" % str(sub_def.get("descricao", ""))))
		return

	if profile.level >= ProgressionData.SUBCLASS_LEVEL:
		_choice_box.add_child(_choice_label("Escolha sua subclasse:"))
		var grid := _choice_grid(2)
		_choice_box.add_child(grid)
		for id in ProgressionData.subclasses_of(profile.class_id):
			var def: Dictionary = ProgressionData.SUBCLASSES[id]
			var text := "%s · %s" % [def["nome"], ProgressionData.bonus_text(def.get("bonus", {}))]
			var button := _choice_button(text, str(def.get("descricao", "")))
			button.pressed.connect(_on_subclass_chosen.bind(id))
			grid.add_child(button)
	else:
		_choice_box.add_child(_locked_row("Subclasse bloqueada", "Nível %d" % ProgressionData.SUBCLASS_LEVEL))

func _choice_grid(columns: int) -> GridContainer:
	var grid := GridContainer.new()
	grid.columns = columns
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 5)
	return grid

func _choice_label(text: String) -> Label:
	return AethraTheme.dim(text, 11)

func _locked_row(title: String, requirement: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	row.add_child(AethraTheme.chip(title, AethraTheme.TEXT_DIM))
	var req := AethraTheme.dim("Requisito: %s" % requirement, 11)
	req.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(req)
	return row

func _choice_button(text: String, tooltip: String) -> Button:
	var button := Button.new()
	button.text = text
	button.tooltip_text = tooltip
	button.clip_text = true
	button.custom_minimum_size = Vector2(160, 30)
	button.add_theme_font_size_override("font_size", 11)
	button.add_theme_stylebox_override("normal", AethraTheme.button_box())
	button.add_theme_stylebox_override("hover", AethraTheme.button_box(AethraTheme.BG_SLOT_HOVER, AethraTheme.GOLD))
	button.add_theme_stylebox_override("pressed", AethraTheme.button_box(AethraTheme.BG_SLOT_HOVER, AethraTheme.GOLD_BRIGHT))
	button.add_theme_color_override("font_color", AethraTheme.TEXT)
	return button

# --- Detalhes / seleção ------------------------------------------------------

func _on_slot_pressed(slot_id: String) -> void:
	_selected_slot = slot_id
	for id in _slots:
		(_slots[id] as ItemSlot).set_selected(id == slot_id)
	if slot_id.begins_with("livro"):
		_close_weapon_popup()
		_show_book_manager(slot_id)
	elif PlayerProfile.WEAPON_SLOTS.has(slot_id):
		_open_weapon_popup(slot_id)
	else:
		_close_weapon_popup()
		_show_item_details(slot_id)

func _refresh_selected_details() -> void:
	if _selected_slot == "":
		return
	if _selected_slot.begins_with("livro"):
		_show_book_manager(_selected_slot)
	elif PlayerProfile.WEAPON_SLOTS.has(_selected_slot):
		if _weapon_popup != null and _weapon_popup.visible:
			_build_weapon_popup_content()
		else:
			_show_weapon_summary(_selected_slot)
	else:
		_show_item_details(_selected_slot)

func _clear_details() -> void:
	for child in _details_box.get_children():
		_details_box.remove_child(child)
		child.queue_free()

func _show_default_details() -> void:
	if _details_box == null:
		return
	_clear_details()
	_details_box.add_child(AethraTheme.section("DETALHES"))
	_details_box.add_child(AethraTheme.dim("Selecione um slot para consultar as informações.", 11))

func _show_item_details(slot_id: String) -> void:
	_clear_details()
	_details_box.add_child(AethraTheme.section("DETALHES"))
	_details_box.add_child(AethraTheme.label(SLOT_TITLES[slot_id], 13, AethraTheme.GOLD))
	var item := profile.equipped_item(slot_id)
	if item == null:
		_details_box.add_child(AethraTheme.dim("Slot vazio.", 11))
		return

	var title := AethraTheme.label(item.nome, 13, item.rarity_color())
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_details_box.add_child(title)
	var meta := HBoxContainer.new()
	meta.add_theme_constant_override("separation", 4)
	meta.add_child(AethraTheme.chip(item.rarity_name(), item.rarity_color()))
	meta.add_child(AethraTheme.chip(item.category_name(), AethraTheme.SILVER))
	_details_box.add_child(meta)
	if item.bonus_text() != "":
		_details_box.add_child(AethraTheme.label(item.bonus_text(), 11, AethraTheme.AZURE))
	if item.descricao != "":
		var desc := AethraTheme.dim(item.descricao, 11)
		desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_details_box.add_child(desc)
	var unequip := _choice_button("Desequipar para o inventário", "Move o item de volta para a mochila.")
	unequip.pressed.connect(_on_unequip.bind(slot_id))
	_details_box.add_child(unequip)

# --- Livros de Adição (permanentes) ------------------------------------------

## Consulta os livros aplicados, os bônus permanentes e os livros da mochila.
func _show_book_manager(slot_id: String) -> void:
	_clear_details()
	_details_box.add_child(AethraTheme.section("LIVROS DE ADIÇÃO"))
	_details_box.add_child(AethraTheme.label(SLOT_TITLES.get(slot_id, slot_id), 13, AethraTheme.GOLD))

	_details_box.add_child(AethraTheme.label(
		"Aplicados: %d / %d" % [profile.applied_books.size(), BookData.TOTAL], 12, AethraTheme.GOLD_BRIGHT))
	if not profile.permanent_bonus.is_empty():
		_details_box.add_child(AethraTheme.label(
			"Bônus permanentes: %s" % ProgressionData.bonus_text(profile.permanent_bonus),
			11, AethraTheme.AZURE))
	if _book_feedback != "":
		_details_box.add_child(AethraTheme.label(_book_feedback, 11, AethraTheme.DANGER))

	if profile.applied_books.is_empty():
		_details_box.add_child(AethraTheme.dim("Nenhum livro aplicado ainda.", 11))
	else:
		_details_box.add_child(AethraTheme.dim("Últimos aplicados:", 11))
		var start := maxi(profile.applied_books.size() - 4, 0)
		for i in range(start, profile.applied_books.size()):
			var book_id := str(profile.applied_books[i])
			var book := BookData.get_book(book_id)
			_details_box.add_child(AethraTheme.dim("• %s · %s" % [
				str(book.get("nome", book_id)), ProgressionData.bonus_text(book.get("efeito", {}))], 10))

	_details_box.add_child(AethraTheme.divider())
	_details_box.add_child(_choice_label("Livros na mochila:"))
	var seen: Dictionary = {}
	var any := false
	if profile.inventory != null:
		for entry in profile.inventory.slots:
			var item := entry as ItemData
			if item == null or item.categoria != ItemData.Category.LIVRO or seen.has(item.id):
				continue
			seen[item.id] = true
			any = true
			var check := profile.can_apply_book(item.id)
			var text := "Aplicar %s (×%d)" % [item.nome, profile.inventory.total_of(item.id)]
			var button := _choice_button(text, "Consome o livro e grava o bônus permanentemente.")
			button.disabled = not bool(check["ok"])
			if bool(check["ok"]):
				button.pressed.connect(_ask_apply_book.bind(item.id))
			elif str(check["motivo"]) == "duplicado":
				button.text += " · já aplicado"
			_details_box.add_child(button)
	if not any:
		_details_box.add_child(AethraTheme.dim("Nenhum livro disponível na mochila.", 11))

func _ask_apply_book(book_id: String) -> void:
	var book := BookData.get_book(book_id)
	var effect := ProgressionData.bonus_text(book.get("efeito", {}))
	_pending_book = book_id
	_confirm_dialog.dialog_text = "Aplicar %s?\n\nEfeito provisório: %s\n\nO livro será consumido e o bônus ficará PERMANENTE no personagem. Esta ação não pode ser desfeita." % [
		str(book.get("nome", book_id)), effect]
	_confirm_dialog.popup_centered(Vector2i(560, 230))

func _on_book_confirmed() -> void:
	if _pending_book == "":
		return
	var book_id := _pending_book
	_pending_book = ""
	var result := profile.apply_book(book_id)
	if bool(result["ok"]):
		_book_feedback = "%s aplicado permanentemente." % BookData.get_book(book_id).get("nome", book_id)
		Sfx.play("book_flip")
		equipment_changed.emit()
		refresh()
	else:
		_book_feedback = "Não foi possível aplicar: %s." % str(result["motivo"])
		_notice_dialog.dialog_text = _book_feedback
		_notice_dialog.popup_centered()
		refresh()

func _show_weapon_summary(slot_id: String) -> void:
	_clear_details()
	_details_box.add_child(AethraTheme.section("DETALHES"))
	_details_box.add_child(AethraTheme.label(SLOT_TITLES[slot_id], 13, AethraTheme.GOLD))

	var current := profile.equipped_weapon_id(slot_id)
	if current == "":
		_details_box.add_child(AethraTheme.dim("Slot vazio.", 11))
	else:
		var current_name := WeaponData.name_of(current)
		var suffix := " · afinidade" if profile.has_racial_affinity(current) else ""
		_details_box.add_child(AethraTheme.label(current_name + suffix, 12, AethraTheme.GOLD_BRIGHT))
		var def := WeaponData.get_weapon(current)
		var desc := AethraTheme.dim(str(def.get("descricao", "")), 10)
		desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_details_box.add_child(desc)

	var choose := _choice_button("Escolher arma", "Abre o seletor de famílias de arma.")
	choose.pressed.connect(_open_weapon_popup.bind(slot_id))
	_details_box.add_child(choose)

# --- Seletor de armas (janela sobre a aba) -----------------------------------

func _build_weapon_popup() -> void:
	_weapon_popup = Control.new()
	_weapon_popup.set_anchors_preset(Control.PRESET_FULL_RECT)
	_weapon_popup.mouse_filter = Control.MOUSE_FILTER_STOP
	_weapon_popup.visible = false
	add_child(_weapon_popup)

	var dim := ColorRect.new()
	dim.color = Color(0.01, 0.015, 0.03, 0.72)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	_weapon_popup.add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_weapon_popup.add_child(center)

	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", AethraTheme.panel_box(AethraTheme.BG_PANEL, AethraTheme.GOLD, 12, 2))
	center.add_child(panel)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	panel.add_child(box)

	_weapon_popup_title = AethraTheme.label("", 16, AethraTheme.GOLD_BRIGHT)
	box.add_child(_weapon_popup_title)

	_weapon_popup_box = VBoxContainer.new()
	_weapon_popup_box.add_theme_constant_override("separation", 6)
	box.add_child(_weapon_popup_box)

	var close := _choice_button("Fechar", "Volta para a ficha.")
	close.pressed.connect(_close_weapon_popup)
	box.add_child(close)

func _open_weapon_popup(slot_id: String) -> void:
	_weapon_popup_slot = slot_id
	_weapon_popup.visible = true
	_build_weapon_popup_content()

func _close_weapon_popup() -> void:
	if _weapon_popup == null:
		return
	_weapon_popup.visible = false
	_weapon_popup_slot = ""

func _build_weapon_popup_content() -> void:
	if _weapon_popup_slot == "":
		return
	var slot_id := _weapon_popup_slot
	_weapon_popup_title.text = "ARMAS · %s" % SLOT_TITLES[slot_id]
	for child in _weapon_popup_box.get_children():
		_weapon_popup_box.remove_child(child)
		child.queue_free()

	var current := profile.equipped_weapon_id(slot_id)
	if current != "":
		var suffix := " · afinidade" if profile.has_racial_affinity(current) else ""
		_weapon_popup_box.add_child(AethraTheme.label(
			"Equipada: %s%s" % [WeaponData.name_of(current), suffix], 12, AethraTheme.GOLD))
	else:
		_weapon_popup_box.add_child(AethraTheme.dim("Nenhuma arma equipada.", 11))

	_weapon_popup_box.add_child(AethraTheme.dim(
		"Afinidade racial dá mais eficiência na família da raça; nenhuma arma é bloqueada.", 10))

	var grid := _choice_grid(3)
	_weapon_popup_box.add_child(grid)
	for id in WeaponData.ids():
		var def: Dictionary = WeaponData.get_weapon(id)
		var mark := "◆ " if profile.has_racial_affinity(id) else ""
		var button := _choice_button(mark + str(def.get("nome", id)), str(def.get("estilo", "")))
		button.custom_minimum_size = Vector2(148, 28)
		button.pressed.connect(_on_weapon_chosen.bind(slot_id, id))
		grid.add_child(button)

	var clear := _choice_button("Esvaziar slot", "Remove a arma equipada.")
	clear.pressed.connect(_on_weapon_chosen.bind(slot_id, ""))
	_weapon_popup_box.add_child(clear)

func _on_weapon_chosen(slot_id: String, weapon_id: String) -> void:
	if profile.equip_weapon(slot_id, weapon_id):
		_close_weapon_popup()
		Sfx.play("weapon_draw")
		equipment_changed.emit()
		refresh()
		_show_weapon_summary(slot_id)

func _on_unequip(slot_id: String) -> void:
	if profile.unequip_to_inventory(slot_id):
		Sfx.play("item_equip")
		equipment_changed.emit()
		refresh()
		_show_item_details(slot_id)

func _on_class_chosen(id: String) -> void:
	if profile.choose_class(id):
		Sfx.play("book_flip")
		refresh()

func _on_subclass_chosen(id: String) -> void:
	if profile.choose_subclass(id):
		Sfx.play("book_flip")
		refresh()

# --- Retrato 3D --------------------------------------------------------------

func build_portrait() -> void:
	_clear_portrait()
	if profile == null or _portrait_viewport == null:
		return

	var path := SettlementData.character_path(profile.race_id, profile.gender)
	if not ResourceLoader.exists(path):
		path = SettlementData.character_path(profile.race_id, "masculino")
	if not ResourceLoader.exists(path):
		return
	var packed := load(path) as PackedScene
	if packed == null:
		return

	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.035, 0.05, 0.085)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.58, 0.64, 0.84)
	env.ambient_light_energy = 0.85
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var world_env := WorldEnvironment.new()
	world_env.environment = env
	_portrait_viewport.add_child(world_env)

	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-32, 28, 0)
	key.light_color = Color(1.0, 0.93, 0.82)
	key.light_energy = 1.6
	_portrait_viewport.add_child(key)

	var rim := DirectionalLight3D.new()
	rim.rotation_degrees = Vector3(-18, 158, 0)
	rim.light_color = Color(0.52, 0.68, 1.0)
	rim.light_energy = 1.0
	_portrait_viewport.add_child(rim)

	var camera := Camera3D.new()
	camera.fov = 30.0
	camera.current = true
	_portrait_viewport.add_child(camera)

	_portrait_model = packed.instantiate()
	_portrait_viewport.add_child(_portrait_model)
	_portrait_model.rotation.y = 0.0

	var anim := _find_anim(_portrait_model)
	if anim != null and anim.has_animation("UAL1/Idle"):
		anim.play("UAL1/Idle")

	var box := _model_bounds(_portrait_model)
	if box.size == Vector3.ZERO:
		box = AABB(Vector3(-0.5, 0.0, -0.5), Vector3(1.0, 1.8, 1.0))
	var center := box.get_center()
	var radius := maxf(box.size.y, maxf(box.size.x, box.size.z)) * 0.6
	var distance := radius / tan(deg_to_rad(camera.fov * 0.5)) * 1.1
	camera.position = center + Vector3(0.0, box.size.y * 0.08, distance)
	camera.look_at(center, Vector3.UP)

func _model_bounds(root: Node) -> AABB:
	var result := AABB()
	var first := true
	var stack: Array = [root]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
			var mesh_instance := node as MeshInstance3D
			var box: AABB = mesh_instance.global_transform * mesh_instance.get_aabb()
			if first:
				result = box
				first = false
			else:
				result = result.merge(box)
		for child in node.get_children():
			stack.append(child)
	return result

func _find_anim(node: Node) -> AnimationPlayer:
	if node is AnimationPlayer:
		return node as AnimationPlayer
	for child in node.get_children():
		var found := _find_anim(child)
		if found != null:
			return found
	return null

## Fecha a renderização do retrato (chamado ao fechar a janela).
func clear_portrait() -> void:
	_clear_portrait()

func _clear_portrait() -> void:
	_portrait_model = null
	if _portrait_viewport == null:
		return
	for child in _portrait_viewport.get_children():
		_portrait_viewport.remove_child(child)
		child.queue_free()

func _process(delta: float) -> void:
	if _portrait_model == null or not is_visible_in_tree():
		return
	_portrait_model.rotate_y(delta * 0.42)
