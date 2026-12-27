extends Control
## Navegador de servidores: lista com filtros, detalhes, conexao direta e entrada
## no mundo. Fonte atual: res://config/servers.json (via ServerCatalog).

signal back_requested

var _servidores: Array[ServerEntry] = []
var _filtrados: Array[ServerEntry] = []
var _selecionado: ServerEntry = null

var _lista: VBoxContainer
var _busca: LineEdit
var _regiao: OptionButton
var _somente_vaga: CheckButton
var _contagem: Label
var _status: Label
var _direto: LineEdit
var _linhas: Array[Button] = []

var _det_nome: Label
var _det_regiao: Label
var _det_endereco: Label
var _det_jogadores: Label
var _det_ping: Label
var _det_modo: Label
var _det_descricao: Label
var _entrar: Button

var _conexao: ENetMultiplayerPeer = null
var _conectando := false
var _tempo_conexao := 0.0


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_construir()
	_carregar()


func _process(delta: float) -> void:
	if not _conectando or _conexao == null:
		return
	_tempo_conexao += delta
	var estado := _conexao.get_connection_status()
	if estado == MultiplayerPeer.CONNECTION_CONNECTED:
		_conectando = false
		_ir_para_mundo()
	elif estado == MultiplayerPeer.CONNECTION_DISCONNECTED or _tempo_conexao > 8.0:
		_conectando = false
		multiplayer.multiplayer_peer = null
		_conexao = null
		_status.text = "Servidor indisponível. Tente outro ou entre no mundo local."


# --- Construcao da interface -------------------------------------------------

func _construir() -> void:
	var margem := MarginContainer.new()
	margem.set_anchors_preset(Control.PRESET_FULL_RECT)
	for lado in ["left", "right", "top", "bottom"]:
		margem.add_theme_constant_override("margin_" + lado, 36)
	add_child(margem)

	var coluna := VBoxContainer.new()
	coluna.add_theme_constant_override("separation", 12)
	margem.add_child(coluna)

	# Cabecalho.
	var cabecalho := HBoxContainer.new()
	cabecalho.add_theme_constant_override("separation", 12)
	coluna.add_child(cabecalho)

	var voltar := Button.new()
	voltar.text = "‹ Voltar"
	voltar.custom_minimum_size = Vector2(100, 34)
	voltar.add_theme_stylebox_override("normal", AethraTheme.button_box())
	voltar.pressed.connect(_voltar)
	cabecalho.add_child(voltar)

	var titulo := AethraTheme.label("Servidores", 26, AethraTheme.GOLD_BRIGHT)
	titulo.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	cabecalho.add_child(titulo)

	var espaco := Control.new()
	espaco.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cabecalho.add_child(espaco)

	_contagem = AethraTheme.dim("0 servidores", 12)
	_contagem.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	cabecalho.add_child(_contagem)

	var atualizar := Button.new()
	atualizar.text = "Atualizar"
	atualizar.custom_minimum_size = Vector2(100, 34)
	atualizar.add_theme_stylebox_override("normal", AethraTheme.button_box())
	atualizar.pressed.connect(_carregar)
	cabecalho.add_child(atualizar)

	# Filtros.
	var filtros := HBoxContainer.new()
	filtros.add_theme_constant_override("separation", 10)
	coluna.add_child(filtros)

	_busca = LineEdit.new()
	_busca.placeholder_text = "Buscar servidor…"
	_busca.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_busca.text_changed.connect(func(_t: String) -> void: _filtrar())
	filtros.add_child(_busca)

	_regiao = OptionButton.new()
	_regiao.custom_minimum_size = Vector2(190, 0)
	_regiao.item_selected.connect(func(_i: int) -> void: _filtrar())
	filtros.add_child(_regiao)

	_somente_vaga = CheckButton.new()
	_somente_vaga.text = "Só com vaga"
	_somente_vaga.toggled.connect(func(_p: bool) -> void: _filtrar())
	filtros.add_child(_somente_vaga)

	# Corpo: lista + detalhes.
	var corpo := HBoxContainer.new()
	corpo.add_theme_constant_override("separation", 14)
	corpo.size_flags_vertical = Control.SIZE_EXPAND_FILL
	coluna.add_child(corpo)

	var rolagem := ScrollContainer.new()
	rolagem.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rolagem.size_flags_vertical = Control.SIZE_EXPAND_FILL
	corpo.add_child(rolagem)

	_lista = VBoxContainer.new()
	_lista.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_lista.add_theme_constant_override("separation", 6)
	rolagem.add_child(_lista)

	var painel := PanelContainer.new()
	painel.custom_minimum_size = Vector2(330, 0)
	painel.add_theme_stylebox_override("panel",
		AethraTheme.panel_box(AethraTheme.BG_PANEL, AethraTheme.GOLD_DIM, 12, 1))
	corpo.add_child(painel)

	var margem_detalhes := MarginContainer.new()
	for lado in ["left", "right", "top", "bottom"]:
		margem_detalhes.add_theme_constant_override("margin_" + lado, 14)
	painel.add_child(margem_detalhes)

	var detalhes := VBoxContainer.new()
	detalhes.add_theme_constant_override("separation", 6)
	margem_detalhes.add_child(detalhes)

	_det_nome = AethraTheme.label("Selecione um servidor", 18, AethraTheme.GOLD_BRIGHT)
	_det_nome.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	detalhes.add_child(_det_nome)
	detalhes.add_child(AethraTheme.divider())
	_det_regiao = AethraTheme.dim("Região: —", 12)
	detalhes.add_child(_det_regiao)
	_det_endereco = AethraTheme.dim("Endereço: —", 12)
	detalhes.add_child(_det_endereco)
	_det_jogadores = AethraTheme.dim("Jogadores: —", 12)
	detalhes.add_child(_det_jogadores)
	_det_ping = AethraTheme.dim("Ping: —", 12)
	detalhes.add_child(_det_ping)
	_det_modo = AethraTheme.dim("Modo: —", 12)
	detalhes.add_child(_det_modo)

	var espaco_desc := Control.new()
	espaco_desc.custom_minimum_size = Vector2(0, 6)
	detalhes.add_child(espaco_desc)

	_det_descricao = AethraTheme.dim("", 12)
	_det_descricao.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_det_descricao.size_flags_vertical = Control.SIZE_EXPAND_FILL
	detalhes.add_child(_det_descricao)

	var espaco_entrar := Control.new()
	espaco_entrar.custom_minimum_size = Vector2(0, 8)
	detalhes.add_child(espaco_entrar)

	_entrar = Button.new()
	_entrar.text = "Entrar no mundo"
	_entrar.custom_minimum_size = Vector2(0, 42)
	_entrar.disabled = true
	_entrar.add_theme_stylebox_override("normal",
		AethraTheme.button_box(Color(AethraTheme.GOLD, 0.12), AethraTheme.GOLD, 8))
	_entrar.add_theme_stylebox_override("hover",
		AethraTheme.button_box(AethraTheme.BG_SLOT_HOVER, AethraTheme.GOLD_BRIGHT, 8))
	_entrar.pressed.connect(_entrar_no_servidor)
	detalhes.add_child(_entrar)

	# Conexao direta + status.
	var linha_direta := HBoxContainer.new()
	linha_direta.add_theme_constant_override("separation", 10)
	coluna.add_child(linha_direta)

	_direto = LineEdit.new()
	_direto.placeholder_text = "Conexão direta: host:porta"
	_direto.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_direto.text_submitted.connect(func(_t: String) -> void: _conectar_direto())
	linha_direta.add_child(_direto)

	var botao_direto := Button.new()
	botao_direto.text = "Conectar"
	botao_direto.custom_minimum_size = Vector2(120, 0)
	botao_direto.add_theme_stylebox_override("normal", AethraTheme.button_box())
	botao_direto.pressed.connect(_conectar_direto)
	linha_direta.add_child(botao_direto)

	_status = AethraTheme.dim("", 12)
	coluna.add_child(_status)


# --- Dados --------------------------------------------------------------------

func _carregar() -> void:
	_servidores = ServerCatalog.carregar()
	_preencher_regioes()
	_filtrar()
	_status.text = "%d servidor(es) carregado(s) de config/servers.json" % _servidores.size()


func _preencher_regioes() -> void:
	_regiao.clear()
	_regiao.add_item("Todas as regiões")
	var vistas := {}
	for entrada in _servidores:
		if entrada.regiao.is_empty() or vistas.has(entrada.regiao):
			continue
		vistas[entrada.regiao] = true
		_regiao.add_item(entrada.regiao)


func _filtrar() -> void:
	var busca := _busca.text.strip_edges().to_lower()
	var regiao := ""
	if _regiao.selected > 0:
		regiao = _regiao.get_item_text(_regiao.selected)
	_filtrados = []
	for entrada in _servidores:
		if busca != "" and not (entrada.nome + " " + entrada.regiao + " " + entrada.descricao).to_lower().contains(busca):
			continue
		if regiao != "" and entrada.regiao != regiao:
			continue
		if _somente_vaga.button_pressed and entrada.max_jogadores > 0 and entrada.jogadores >= entrada.max_jogadores:
			continue
		_filtrados.append(entrada)
	_atualizar_lista()


func _atualizar_lista() -> void:
	for i in _filtrados.size():
		var botao: Button
		if i < _linhas.size():
			botao = _linhas[i]
			botao.visible = true
		else:
			botao = _criar_linha()
			_linhas.append(botao)
		var entrada: ServerEntry = _filtrados[i]
		botao.set_meta("entrada", entrada)
		botao.text = _texto_linha(entrada)
		botao.set_pressed_no_signal(entrada == _selecionado)
	for j in range(_filtrados.size(), _linhas.size()):
		_linhas[j].visible = false
	_contagem.text = "%d servidor(es)" % _filtrados.size()


func _texto_linha(entrada: ServerEntry) -> String:
	var partes := [
		entrada.nome,
		entrada.regiao if not entrada.regiao.is_empty() else "—",
		"Jogadores " + entrada.lotacao_texto(),
		"%d ms" % entrada.ping,
	]
	if entrada.senha:
		partes.append("[senha]")
	if entrada.modo == "local":
		partes.append("[local]")
	return "   ·   ".join(PackedStringArray(partes))


func _criar_linha() -> Button:
	var botao := Button.new()
	botao.toggle_mode = true
	botao.alignment = HORIZONTAL_ALIGNMENT_LEFT
	botao.custom_minimum_size = Vector2(0, 46)
	botao.add_theme_font_size_override("font_size", 14)
	botao.add_theme_stylebox_override("normal",
		AethraTheme.panel_box(AethraTheme.BG_SLOT, Color(AethraTheme.AZURE_DIM, 0.5), 8, 1))
	botao.add_theme_stylebox_override("hover",
		AethraTheme.panel_box(AethraTheme.BG_SLOT_HOVER, AethraTheme.AZURE, 8, 1))
	botao.add_theme_stylebox_override("pressed",
		AethraTheme.panel_box(Color(AethraTheme.GOLD, 0.12), AethraTheme.GOLD, 8, 1))
	botao.pressed.connect(func() -> void: _selecionar(botao.get_meta("entrada")))
	_lista.add_child(botao)
	return botao


func _selecionar(entrada: ServerEntry) -> void:
	_selecionado = entrada
	_atualizar_lista()
	_atualizar_detalhes()


func _atualizar_detalhes() -> void:
	if _selecionado == null:
		_det_nome.text = "Selecione um servidor"
		_det_regiao.text = "Região: —"
		_det_endereco.text = "Endereço: —"
		_det_jogadores.text = "Jogadores: —"
		_det_ping.text = "Ping: —"
		_det_modo.text = "Modo: —"
		_det_descricao.text = ""
		_entrar.disabled = true
		return
	_det_nome.text = _selecionado.nome
	_det_regiao.text = "Região: " + (_selecionado.regiao if not _selecionado.regiao.is_empty() else "—")
	_det_endereco.text = "Endereço: " + _selecionado.endereco_completo()
	_det_jogadores.text = "Jogadores: " + _selecionado.lotacao_texto()
	_det_ping.text = "Ping: %d ms" % _selecionado.ping
	_det_modo.text = "Modo: " + ("Local (offline)" if _selecionado.modo == "local" else "Online (ENet)")
	_det_descricao.text = _selecionado.descricao
	_entrar.disabled = false
	_entrar.text = "Entrar no mundo" if _selecionado.modo == "local" else "Conectar ao servidor"


# --- Entrada no mundo ---------------------------------------------------------

func _entrar_no_servidor() -> void:
	if _selecionado == null:
		return
	if _selecionado.modo == "local":
		_ir_para_mundo()
	else:
		_conectar(_selecionado)


func _conectar(entrada: ServerEntry) -> void:
	if _conectando:
		return
	if entrada.endereco.is_empty():
		_status.text = "Servidor sem endereço configurado."
		return
	var peer := ENetMultiplayerPeer.new()
	var erro := peer.create_client(entrada.endereco, entrada.porta)
	if erro != OK:
		_status.text = "Não foi possível iniciar a conexão (erro %d)." % erro
		return
	multiplayer.multiplayer_peer = peer
	_conexao = peer
	_conectando = true
	_tempo_conexao = 0.0
	_status.text = "Conectando a %s…" % entrada.endereco_completo()


func _conectar_direto() -> void:
	var entrada := ServerCatalog.entrada_direta(_direto.text)
	if entrada == null:
		_status.text = "Informe host:porta para conectar."
		return
	_servidores.append(entrada)
	_preencher_regioes()
	_filtrar()
	_selecionar(entrada)
	_conectar(entrada)


func _ir_para_mundo() -> void:
	if _selecionado != null:
		get_tree().set_meta("servidor_escolhido", {
			"id": _selecionado.id,
			"nome": _selecionado.nome,
			"endereco": _selecionado.endereco,
			"porta": _selecionado.porta,
			"modo": _selecionado.modo,
		})
	get_tree().change_scene_to_file("res://world/world.tscn")


func _voltar() -> void:
	if _conectando:
		multiplayer.multiplayer_peer = null
		_conectando = false
		_conexao = null
	back_requested.emit()


func _exit_tree() -> void:
	if _conectando:
		multiplayer.multiplayer_peer = null
