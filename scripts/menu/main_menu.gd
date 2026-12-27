extends Control
## Tela inicial de Aethra: logo, botoes de navegacao, perfil Google e entrada no mundo.

const ServerBrowserScene := preload("res://scenes/menu/server_browser.tscn")
const SettingsScreenScene := preload("res://scenes/menu/settings_screen.tscn")
const CreditsScreenScene := preload("res://scenes/menu/credits_screen.tscn")
const MenuBackground := preload("res://scripts/menu/menu_background.gd")
const LogoMark := preload("res://scripts/menu/logo_mark.gd")
const ProfileChip := preload("res://scripts/menu/profile_chip.gd")

var _centro: CenterContainer
var _conteudo: Control
var _painel: Control = null


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_construir()


func _construir() -> void:
	var fundo: Control = MenuBackground.new()
	add_child(fundo)
	fundo.set_anchors_preset(Control.PRESET_FULL_RECT)

	# Chip de perfil no topo direito.
	var margem_perfil := MarginContainer.new()
	margem_perfil.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	margem_perfil.offset_left = -320
	margem_perfil.offset_right = -18
	margem_perfil.offset_top = 14
	margem_perfil.offset_bottom = 86
	margem_perfil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(margem_perfil)
	var chip: Control = ProfileChip.new()
	margem_perfil.add_child(chip)

	# Coluna central.
	_centro = CenterContainer.new()
	_centro.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_centro)

	var coluna := VBoxContainer.new()
	coluna.alignment = BoxContainer.ALIGNMENT_CENTER
	coluna.add_theme_constant_override("separation", 10)
	_centro.add_child(coluna)

	var emblema: Control = LogoMark.new()
	emblema.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	coluna.add_child(emblema)

	var titulo := AethraTheme.label("AETHRA", 62, AethraTheme.GOLD_BRIGHT)
	titulo.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	coluna.add_child(titulo)

	var subtitulo := AethraTheme.dim("Reino de Aethra · RPG", 15)
	subtitulo.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	coluna.add_child(subtitulo)

	var espaco := Control.new()
	espaco.custom_minimum_size = Vector2(0, 28)
	coluna.add_child(espaco)

	_adicionar_botao(coluna, "Início", _abrir_servidores, true)
	_adicionar_botao(coluna, "Configurações", _abrir_configuracoes, false)
	_adicionar_botao(coluna, "Créditos", _abrir_creditos, false)
	_adicionar_botao(coluna, "Sair", _sair, false)

	var rodape := AethraTheme.dim("v%s · Godot %s" % [_versao(), str(Engine.get_version_info().get("string", ""))], 11)
	rodape.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	rodape.offset_left = 18
	rodape.offset_right = 420
	rodape.offset_top = -30
	rodape.offset_bottom = -10
	add_child(rodape)

	# Camada onde as subtelas sao abertas.
	_conteudo = Control.new()
	_conteudo.set_anchors_preset(Control.PRESET_FULL_RECT)
	_conteudo.visible = false
	add_child(_conteudo)


func _adicionar_botao(coluna: VBoxContainer, texto: String, acao: Callable, destaque: bool) -> void:
	var botao := Button.new()
	botao.text = texto
	botao.custom_minimum_size = Vector2(300, 46)
	botao.add_theme_font_size_override("font_size", 16)
	var borda := AethraTheme.GOLD if destaque else AethraTheme.AZURE_DIM
	var fundo := Color(AethraTheme.GOLD, 0.10) if destaque else AethraTheme.BG_SLOT
	botao.add_theme_stylebox_override("normal", AethraTheme.button_box(fundo, borda, 8))
	botao.add_theme_stylebox_override("hover", AethraTheme.button_box(AethraTheme.BG_SLOT_HOVER, AethraTheme.GOLD, 8))
	botao.add_theme_stylebox_override("pressed", AethraTheme.button_box(AethraTheme.BG_SLOT_HOVER, AethraTheme.GOLD_BRIGHT, 8))
	botao.add_theme_color_override("font_color", AethraTheme.GOLD_BRIGHT if destaque else AethraTheme.TEXT)
	botao.pressed.connect(acao)
	coluna.add_child(botao)


func _abrir_servidores() -> void:
	_abrir_painel(ServerBrowserScene)


func _abrir_configuracoes() -> void:
	_abrir_painel(SettingsScreenScene)


func _abrir_creditos() -> void:
	_abrir_painel(CreditsScreenScene)


func _abrir_painel(cena: PackedScene) -> void:
	_fechar_painel()
	_painel = cena.instantiate()
	_conteudo.add_child(_painel)
	_conteudo.visible = true
	_centro.visible = false
	if _painel.has_signal("back_requested"):
		_painel.connect("back_requested", _fechar_painel)


func _fechar_painel() -> void:
	if _painel != null:
		_painel.queue_free()
		_painel = null
	_conteudo.visible = false
	_centro.visible = true


func _sair() -> void:
	get_tree().quit()


func _unhandled_input(evento: InputEvent) -> void:
	if evento.is_action_pressed("ui_cancel") and _painel != null:
		_fechar_painel()
		get_viewport().set_input_as_handled()


func _versao() -> String:
	return str(ProjectSettings.get_setting("application/config/version", "0.1"))
