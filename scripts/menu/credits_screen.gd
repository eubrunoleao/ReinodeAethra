extends Control
## Tela de creditos do menu.

signal back_requested


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)

	var margem := MarginContainer.new()
	margem.set_anchors_preset(Control.PRESET_FULL_RECT)
	for lado in ["left", "right", "top", "bottom"]:
		margem.add_theme_constant_override("margin_" + lado, 42)
	add_child(margem)

	var moldura := PanelContainer.new()
	moldura.add_theme_stylebox_override("panel",
		AethraTheme.panel_box(AethraTheme.BG_PANEL, AethraTheme.GOLD_DIM, 14, 1))
	margem.add_child(moldura)

	var margem_interna := MarginContainer.new()
	for lado in ["left", "right", "top", "bottom"]:
		margem_interna.add_theme_constant_override("margin_" + lado, 26)
	moldura.add_child(margem_interna)

	var coluna := VBoxContainer.new()
	coluna.add_theme_constant_override("separation", 10)
	margem_interna.add_child(coluna)

	var cabecalho := HBoxContainer.new()
	cabecalho.add_theme_constant_override("separation", 12)
	coluna.add_child(cabecalho)

	var voltar := Button.new()
	voltar.text = "‹ Voltar"
	voltar.custom_minimum_size = Vector2(100, 34)
	voltar.add_theme_stylebox_override("normal", AethraTheme.button_box())
	voltar.pressed.connect(func() -> void: back_requested.emit())
	cabecalho.add_child(voltar)

	var titulo := AethraTheme.label("Créditos", 28, AethraTheme.GOLD_BRIGHT)
	titulo.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	cabecalho.add_child(titulo)

	coluna.add_child(AethraTheme.divider())

	coluna.add_child(AethraTheme.section("Criação"))
	_centro(coluna, "Bruno L", 22, AethraTheme.TEXT)
	_centro(coluna, "Italo C", 22, AethraTheme.TEXT)

	var espaco := Control.new()
	espaco.custom_minimum_size = Vector2(0, 16)
	coluna.add_child(espaco)

	coluna.add_child(AethraTheme.section("Tecnologia e assets"))
	_centro(coluna, "Godot Engine", 14, AethraTheme.TEXT_DIM)
	_centro(coluna, "Quaternius · personagens, cabelos e animações", 14, AethraTheme.TEXT_DIM)
	_centro(coluna, "KayKit · armas e props", 14, AethraTheme.TEXT_DIM)
	_centro(coluna, "Comunidade Godot · demais packs e ferramentas", 14, AethraTheme.TEXT_DIM)

	var espaco2 := Control.new()
	espaco2.custom_minimum_size = Vector2(0, 16)
	coluna.add_child(espaco2)

	_centro(coluna, "Reino de Aethra · feito com carinho no Brasil", 13, AethraTheme.GOLD)


func _centro(pai: VBoxContainer, texto: String, tamanho: int, cor: Color) -> void:
	var rotulo := AethraTheme.label(texto, tamanho, cor)
	rotulo.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pai.add_child(rotulo)
