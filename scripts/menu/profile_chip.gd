extends PanelContainer
## Chip do perfil no menu: avatar, nome, estado da conta Google e acoes.
## Reaproveita o autoload Account (OAuth PKCE ja implementado no projeto).

const AVATAR_TAMANHO := 38
const ID_CONECTAR := 1
const ID_SINCRONIZAR := 2
const ID_DESCONECTAR := 3

var _avatar: TextureRect
var _iniciais: Label
var _nome: Label
var _status: Label
var _menu: PopupMenu
var _http: HTTPRequest
var _ultima_imagem := ""


func _ready() -> void:
	custom_minimum_size = Vector2(300, 58)
	add_theme_stylebox_override("panel",
		AethraTheme.panel_box(AethraTheme.BG_PANEL, AethraTheme.GOLD_DIM, 10, 1))

	_http = HTTPRequest.new()
	_http.request_completed.connect(_on_avatar_baixado)
	add_child(_http)

	var linha := HBoxContainer.new()
	linha.add_theme_constant_override("separation", 10)
	add_child(linha)

	var moldura := PanelContainer.new()
	moldura.custom_minimum_size = Vector2(AVATAR_TAMANHO + 8, AVATAR_TAMANHO + 8)
	moldura.add_theme_stylebox_override("panel",
		AethraTheme.panel_box(AethraTheme.BG_SLOT, AethraTheme.AZURE_DIM, 20, 1))
	linha.add_child(moldura)

	var pilha := Control.new()
	pilha.custom_minimum_size = Vector2(AVATAR_TAMANHO, AVATAR_TAMANHO)
	moldura.add_child(pilha)

	_avatar = TextureRect.new()
	_avatar.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_avatar.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_avatar.set_anchors_preset(Control.PRESET_FULL_RECT)
	_avatar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pilha.add_child(_avatar)

	_iniciais = AethraTheme.label("?", 16, AethraTheme.GOLD_BRIGHT)
	_iniciais.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_iniciais.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_iniciais.set_anchors_preset(Control.PRESET_FULL_RECT)
	pilha.add_child(_iniciais)

	var textos := VBoxContainer.new()
	textos.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	textos.add_theme_constant_override("separation", 0)
	textos.alignment = BoxContainer.ALIGNMENT_CENTER
	linha.add_child(textos)

	_nome = AethraTheme.label("Visitante", 14, AethraTheme.TEXT)
	textos.add_child(_nome)
	_status = AethraTheme.dim("Conta Google desconectada", 11)
	_status.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	textos.add_child(_status)

	var botao := Button.new()
	botao.text = "⋯"
	botao.tooltip_text = "Ações da conta"
	botao.custom_minimum_size = Vector2(32, 32)
	botao.add_theme_stylebox_override("normal", AethraTheme.button_box())
	botao.add_theme_stylebox_override("hover", AethraTheme.button_box(AethraTheme.BG_SLOT_HOVER, AethraTheme.AZURE))
	botao.add_theme_stylebox_override("pressed", AethraTheme.button_box(AethraTheme.BG_SLOT_HOVER, AethraTheme.GOLD))
	linha.add_child(botao)

	_menu = PopupMenu.new()
	_menu.add_item("Conectar com Google", ID_CONECTAR)
	_menu.add_item("Sincronizar progresso", ID_SINCRONIZAR)
	_menu.add_separator()
	_menu.add_item("Desconectar conta", ID_DESCONECTAR)
	_menu.id_pressed.connect(_on_menu)
	add_child(_menu)
	botao.pressed.connect(func() -> void:
		_menu.position = Vector2i(get_screen_position() + Vector2(0, size.y + 4))
		_menu.popup())

	Account.state_changed.connect(_atualizar)
	Account.profile_changed.connect(_atualizar)
	_atualizar()


func _atualizar() -> void:
	var conectado := Account.is_signed_in()
	_nome.text = str(Account.profile.get("name", "Visitante")) if conectado else "Visitante"
	_status.text = Account.status_text()
	_menu.set_item_disabled(_menu.get_item_index(ID_SINCRONIZAR), not conectado)
	_menu.set_item_disabled(_menu.get_item_index(ID_DESCONECTAR), not conectado)
	_menu.set_item_disabled(_menu.get_item_index(ID_CONECTAR), conectado)
	var iniciais := _nome.text.strip_edges()
	_iniciais.text = iniciais.substr(0, 1).to_upper() if not iniciais.is_empty() else "?"
	if not conectado:
		_avatar.texture = null
		_ultima_imagem = ""
	_iniciais.visible = _avatar.texture == null
	_carregar_avatar(str(Account.profile.get("picture", "")))


func _carregar_avatar(url: String) -> void:
	if url == _ultima_imagem or url.is_empty():
		return
	if not url.begins_with("https://"):
		return
	_ultima_imagem = url
	_http.request(url)


func _on_avatar_baixado(result: int, codigo: int, _headers: PackedStringArray, corpo: PackedByteArray) -> void:
	if result != HTTPRequest.RESULT_SUCCESS or codigo != 200:
		return
	var img := Image.new()
	var erro := img.load_png_from_buffer(corpo)
	if erro != OK:
		erro = img.load_jpg_from_buffer(corpo)
	if erro != OK:
		return
	_avatar.texture = ImageTexture.create_from_image(img)
	_iniciais.visible = false


func _on_menu(id: int) -> void:
	match id:
		ID_CONECTAR:
			Account.connect_google()
		ID_SINCRONIZAR:
			Account.sync_now()
		ID_DESCONECTAR:
			Account.disconnect_google()
