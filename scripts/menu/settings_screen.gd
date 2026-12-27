extends Control
## Tela de configuracoes do menu: reaproveita o painel de configuracoes do jogo.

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
		margem_interna.add_theme_constant_override("margin_" + lado, 18)
	moldura.add_child(margem_interna)

	var painel := preload("res://world/ui/settings_menu.gd").new()
	painel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	painel.back_requested.connect(func() -> void: back_requested.emit())
	margem_interna.add_child(painel)
