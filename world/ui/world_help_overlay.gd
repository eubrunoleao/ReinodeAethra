class_name WorldHelpOverlay
extends CanvasLayer
## Guia Rápido de Controles e Sistemas de Aethra (tecla [F1]):
## Exibe todos os atalhos de exploração, combate, casa, profissões e mundo vivo
## organizados em 4 blocos claros e fáceis de consultar.

const AETHRA_THEME := preload("res://world/ui/aethra_theme.gd")

var _root: Control
var _was_captured: bool = false

func setup() -> void:
	layer = 16
	add_to_group("modal_ui")
	_build_ui()

func is_open() -> bool:
	return _root != null and _root.visible

func _any_other_modal_open() -> bool:
	for node in get_tree().get_nodes_in_group("modal_ui"):
		if node != self and node.has_method("is_open") and bool(node.call("is_open")):
			return true
	return false

func _open() -> void:
	_was_captured = Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_root.visible = true

func _close() -> void:
	if _root != null and _root.visible:
		_root.visible = false
		if _was_captured:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey):
		return
	var ke := event as InputEventKey
	if not ke.pressed or ke.echo:
		return
	if is_open():
		if ke.keycode == KEY_ESCAPE or ke.keycode == KEY_F1:
			_close()
			get_viewport().set_input_as_handled()
		return
	if ke.keycode == KEY_F1 and not _any_other_modal_open():
		_open()
		get_viewport().set_input_as_handled()

func _build_ui() -> void:
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	_root.visible = false
	add_child(_root)

	var bg := ColorRect.new()
	bg.color = Color(0.01, 0.015, 0.03, 0.78)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_STOP
	_root.add_child(bg)

	var ctr := CenterContainer.new()
	ctr.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.add_child(ctr)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(760, 0)
	panel.add_theme_stylebox_override("panel",
		AETHRA_THEME.panel_box(AETHRA_THEME.BG_PANEL, AETHRA_THEME.GOLD, 14, 2))
	ctr.add_child(panel)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 20)
	margin.add_theme_constant_override("margin_right", 20)
	margin.add_theme_constant_override("margin_top", 16)
	margin.add_theme_constant_override("margin_bottom", 16)
	panel.add_child(margin)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	margin.add_child(vb)

	var title := AETHRA_THEME.label("📖 GUIA RÁPIDO DE AETHRA  [F1]", 20, AETHRA_THEME.GOLD_BRIGHT)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(title)
	var sub := AETHRA_THEME.dim("Resumo de todas as teclas e sistemas do continente — pressione [F1] ou [ESC] para fechar", 11)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(sub)
	vb.add_child(AETHRA_THEME.divider())

	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 10)
	vb.add_child(grid)

	_add_card(grid, "🧭 Exploração & Viagem", Color(0.45, 0.94, 1.0), [
		"[M] Mapamundi (Busca, Viagem Rápida & Pinos)",
		"[N] / [ [ ] [ ] ] Rotação e Zoom do Minimapa",
		"[E] Interagir (Grutas, Estalagens, Baús, Bardo)",
		"[H] / [G] Montar / Engatar Carroça",
		"[F11] Trocar Montaria (Cavalo/Lobo/Lagarto/Grifo)",
		"[B] Lançar/Ancorar Barco ([E] resgata naufrágios)",
	])
	_add_card(grid, "⚔ Combate & Companheiros", Color(1.0, 0.48, 0.42), [
		"[F] Atacar · [V] Bloquear · [C] Esquivar",
		"[1] / [2] Trocar Arma · [Alt+1..4] Habilidades",
		"[T] Travar Alvo · [5] / [6] Poções Vida/Mana",
		"[Q] Ficha & Atributos · [I] Inventário",
		"[F10] Recrutar / Gerenciar Companheiros NPC",
		"[Y] Reputação dos 6 Reinos & Títulos",
	])
	_add_card(grid, "🏡 Casa, Fazenda & Profissões", Color(0.55, 1.0, 0.64), [
		"[U] Construir Casa, Anexos, Fazenda & Troféus",
		"[O] Livro de Culinária Avançada & Buffs no HUD",
		"[K] Fogueira Portátil de Viajante (Descansar)",
		"[P] Pescar em Rios, Lagos, Oceano e Gelo",
		"Forja: Aprimore armas +1..+5 e Encantamentos",
		"Estalagens [E]: Descansar, Ensopado & Rumores",
	])
	_add_card(grid, "🌍 Mundo Vivo, Clima & Eventos", Color(1.0, 0.84, 0.36), [
		"[J] / [F7] Painel de Eventos & Invasões [1–8]",
		"[F6] Alternar Clima (Chuva, Névoa, Tempestade)",
		"[F8] Fenômenos no Céu (Aurora / Lua de Sangue)",
		"[F9] Alternar Estação (Primavera → Inverno)",
		"[F3] Diagnóstico de Desempenho (FPS)",
		"[ESC] Menu de Pausa e Configurações",
	])

	vb.add_child(AETHRA_THEME.divider())
	var close_b := Button.new()
	close_b.text = "Fechar Guia ([F1] ou ESC)"
	close_b.focus_mode = Control.FOCUS_NONE
	close_b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	close_b.add_theme_font_size_override("font_size", 12)
	close_b.add_theme_color_override("font_color", AETHRA_THEME.GOLD_BRIGHT)
	close_b.add_theme_stylebox_override("normal", AETHRA_THEME.button_box(AETHRA_THEME.BG_SLOT, AETHRA_THEME.GOLD_DIM, 8))
	close_b.add_theme_stylebox_override("hover", AETHRA_THEME.button_box(AETHRA_THEME.BG_SLOT_HOVER, AETHRA_THEME.GOLD, 8))
	close_b.pressed.connect(_close)
	vb.add_child(close_b)

func _add_card(parent: GridContainer, heading: String, col: Color, lines: Array) -> void:
	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.add_theme_stylebox_override("panel",
		AETHRA_THEME.panel_box(Color(0.035, 0.045, 0.075, 0.92), Color(col, 0.45), 10, 1))
	parent.add_child(card)

	var m := MarginContainer.new()
	m.add_theme_constant_override("margin_left", 12)
	m.add_theme_constant_override("margin_right", 12)
	m.add_theme_constant_override("margin_top", 10)
	m.add_theme_constant_override("margin_bottom", 10)
	card.add_child(m)

	var cvb := VBoxContainer.new()
	cvb.add_theme_constant_override("separation", 4)
	m.add_child(cvb)

	cvb.add_child(AETHRA_THEME.label(heading, 13, col))
	cvb.add_child(AETHRA_THEME.divider())
	for ln in lines:
		cvb.add_child(AETHRA_THEME.label(String(ln), 11, Color(0.88, 0.91, 0.96)))
