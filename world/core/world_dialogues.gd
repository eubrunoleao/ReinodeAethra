class_name WorldDialogues
extends Node3D
## Pacote J (parte 1) — NPCs Sábios com Diálogos, Lore das 6 Raças e Rumores de Mapa:
## - Um Sábio/Cronista dedicado em cada uma das 6 capitais ([E] para conversar)
## - Conta a história do reino, dá dicas de mecânicas e oferece Rumores clicáveis
##   que marcam diretamente no Mapamundi o caminho até Masmorras, Chefes Antigos ou a Arena!
## - Primeira conversa com cada Sábio concede +60 XP e +40 Ouro.

signal status_message(text: String)
signal profile_changed
signal waypoint_requested(world_pos: Vector2, label_name: String)

const SETTLEMENTS := preload("res://world/settlements/settlement_data.gd")
const AETHRA_THEME := preload("res://world/ui/aethra_theme.gd")

const INTERACT_RADIUS := 6.5

const SAGE_DATA := {
	"capital_aethra": {
		"sage": "Cronista Aldren", "title": "Guardião das Crônicas de Asmeridios",
		"greeting": "Saudações, viajante! Asmeridios é o coração comercial das planícies humanas. Pegue contratos com o Mestre das Caravanas ou construa seu próprio Barco à Vela no Estaleiro do Lago Aethra!",
		"lore": "Há séculos, as seis raças ergueram o Santuário da Convergência no meio do Lago Central para selar a trégua de Aethra. Hoje, campeões de todos os reinos se testam naquela ilha.",
		"rumors": [
			{"label": "⚓ Marcar o Estaleiro e Cais do Lago Aethra", "pos": Vector2(-430.0, -150.0), "wp": "Cais e Estaleiro de Aethra"},
			{"label": "⚔ Marcar a Arena de Duelo & Santuário Submerso", "pos": Vector2(0.0, -150.0), "wp": "Ilha de Aethra (Arena & Santuário)"},
		],
	},
	"fortaleza_magma": {
		"sage": "Ancião Kaelthar", "title": "Guardião da Chama de Ragnar",
		"greeting": "O calor do Vulcão de Ragnar forja guerreiros indomáveis. Quando a montanha rugir em erupção, corra até a encosta para recolher Cristais de Magma antes que esfriem!",
		"lore": "Os Dracônicos nasceram sob a cinza eterna. Nossa forja tem os melhores metais do continente, mas cuidado com o Guardião das Cinzas nos contrafortes do vulcão.",
		"rumors": [
			{"label": "☠ Marcar o covil do Guardião das Cinzas (Nv.30)", "pos": Vector2(2850.0, 2080.0), "wp": "Chefe: Guardião das Cinzas"},
			{"label": "🌋 Marcar a Cratera do Vulcão de Ragnar", "pos": Vector2(3400.0, 2300.0), "wp": "Vulcão de Ragnar"},
		],
	},
	"vila_palafita": {
		"sage": "Xamã Grok'thul", "title": "Voz do Pântano de Oritio",
		"greeting": "Pise firme nas tábuas de Oritio, estrangeiro. Os poços tóxicos do brejo queimam a pele, mas as águas escuras daqui escondem as raras Enguias Esmeraldas para quem pesca com [P]!",
		"lore": "Os clãs Orc sobreviveram onde outros reinos afundaram. Nas profundezas a oeste espreita um dos quatro Monstros Antigos — só desafie o covil se sua arma estiver aprimorada na Forja!",
		"rumors": [
			{"label": "☠ Marcar o Monstro Antigo do Pântano", "pos": Vector2(-3520.0, -1480.0), "wp": "Chefe Antigo de Oritio"},
			{"label": "⛩ Marcar o Santuário Submerso do Lago", "pos": Vector2(18.0, -140.0), "wp": "Masmorra: Santuário Submerso"},
		],
	},
	"cidade_arvore": {
		"sage": "Sábia Lyriel", "title": "Tecelã de Yggdrasil",
		"greeting": "Que a luz das folhas prateadas guie seu caminho. À noite, olhe para o céu de Elysiania — a Aurora Boreal dança sobre a copa da Árvore-Mundo Yggdrasil.",
		"lore": "Os rios cristalinos que descem da nossa floresta alimentam todo o Lago Aethra. Peixes pescados aqui assados numa Fogueira de Viajante ([K]) renovam o vigor de qualquer explorador.",
		"rumors": [
			{"label": "✿ Marcar a Árvore-Mundo Yggdrasil", "pos": Vector2(-700.0, -2100.0), "wp": "Yggdrasil"},
			{"label": "⛩ Marcar a Mina Profunda de Eldros", "pos": Vector2(1920.0, -2440.0), "wp": "Masmorra: Mina Profunda de Eldros"},
		],
	},
	"fortaleza_pedra": {
		"sage": "Mestre Thrain", "title": "Cronista do Monte Eldros",
		"greeting": "Bem-vindo aos salões de pedra de Eldros! Minere nossos veios de Ferro e Cristal nas encostas e traga tudo à Forja para aprimorar sua arma até +5!",
		"lore": "Escavamos a Mina Profunda há gerações até despertarmos o Golem de Granito. Quem conseguir derrotá-lo lá dentro poderá ficar com todo o tesouro do baú antigo.",
		"rumors": [
			{"label": "⛩ Marcar entrada da Mina Profunda de Eldros", "pos": Vector2(1920.0, -2440.0), "wp": "Masmorra: Mina Profunda"},
			{"label": "☠ Marcar o Titã da Serra (Monstro Antigo)", "pos": Vector2(1420.0, -2520.0), "wp": "Chefe: Titã da Serra"},
		],
	},
	"cidade_veu": {
		"sage": "Oráculo Vespera", "title": "Guardiã do Véu de Samodyr",
		"greeting": "As sombras de Samodyr guardam segredos antigos... e riquezas para quem não teme a névoa. A Cripta Sombria logo adiante chama pelos bravos.",
		"lore": "Os Sombrios vigiam os monólitos da floresta morta para que o Véu jamais se rompa. Nas ruínas a norte dorme o Senhor do Véu — leve Poções [5]/[6] antes de enfrentá-lo!",
		"rumors": [
			{"label": "⛩ Marcar entrada da Cripta Sombria de Samodyr", "pos": Vector2(3220.0, -1280.0), "wp": "Masmorra: Cripta Sombria"},
			{"label": "☠ Marcar o Senhor do Véu (Monstro Antigo)", "pos": Vector2(3620.0, -1720.0), "wp": "Chefe: Senhor do Véu"},
		],
	},
}

var world_map: WorldMap
var player: Node3D
var profile: PlayerProfile

var _sages: Array[Dictionary] = []
var _near_sage: Dictionary = {}
var _was_captured: bool = false
var _check_timer: float = 0.0

var _ui_layer: CanvasLayer
var _prompt_panel: PanelContainer
var _prompt_label: Label
var _modal_root: Control
var _dlg_name: Label
var _dlg_title: Label
var _dlg_body: Label
var _dlg_opts: VBoxContainer

func setup(p_map: WorldMap, p_player: Node3D, p_profile: PlayerProfile) -> void:
	world_map = p_map
	player = p_player
	profile = p_profile
	add_to_group("modal_ui")
	_build_sages()
	_build_ui()

func is_open() -> bool:
	return _modal_root != null and _modal_root.visible

func _build_sages() -> void:
	_sages.clear()
	for def in SETTLEMENTS.settlements():
		if String(def["tipo"]) != "capital":
			continue
		var cid := String(def["id"])
		if not SAGE_DATA.has(cid):
			continue
		var cpos: Vector2 = def["pos"]
		var spos2 := cpos + Vector2(0.0, -14.0)
		_sages.append({
			"id": cid, "raca": def["raca"], "city": String(def["nome"]),
			"pos2": spos2, "pos": Vector3(spos2.x, world_map.get_height(spos2.x, spos2.y), spos2.y),
			"data": SAGE_DATA[cid], "node": null,
		})

func _spawn_sage_node(s: Dictionary) -> Node3D:
	var root := Node3D.new()
	root.name = "Sabio_" + String(s["id"])
	root.position = s["pos"] as Vector3

	var char_path := SETTLEMENTS.character_path(String(s["raca"]), "masculino")
	if ResourceLoader.exists(char_path):
		var sc: PackedScene = AssetLoader.load_scene(char_path)
		if sc != null:
			var inst := sc.instantiate()
			root.add_child(inst)
	else:
		var mi := MeshInstance3D.new()
		var cap := CapsuleMesh.new(); cap.radius = 0.36; cap.height = 1.65
		mi.mesh = cap; mi.position.y = 0.9
		root.add_child(mi)

	# Halo dourado discreto indicando NPC de história/rumores.
	var halo := MeshInstance3D.new()
	var tor := CylinderMesh.new(); tor.top_radius = 0.25; tor.bottom_radius = 0.04; tor.height = 0.45; tor.radial_segments = 6
	halo.mesh = tor
	var hmat := StandardMaterial3D.new()
	hmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	hmat.albedo_color = Color(1.0, 0.88, 0.36)
	hmat.emission_enabled = true; hmat.emission = Color(1.0, 0.84, 0.28); hmat.emission_energy_multiplier = 2.4
	halo.material_override = hmat; halo.position.y = 2.45
	root.add_child(halo)

	var d: Dictionary = s["data"]
	var lbl := Label3D.new()
	lbl.text = "💬 %s\n[E] Conversar · Lore e Rumores" % String(d["sage"])
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.font_size = 24; lbl.pixel_size = 0.008; lbl.outline_size = 5
	lbl.modulate = Color(1.0, 0.92, 0.56)
	lbl.position.y = 3.05
	lbl.visibility_range_end = 36.0
	root.add_child(lbl)

	add_child(root)
	return root

func _build_ui() -> void:
	_ui_layer = CanvasLayer.new()
	_ui_layer.layer = 13
	add_child(_ui_layer)

	_prompt_panel = PanelContainer.new()
	_prompt_panel.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_prompt_panel.offset_left = -220; _prompt_panel.offset_right = 220
	_prompt_panel.offset_top = -214; _prompt_panel.offset_bottom = -182
	_prompt_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_prompt_panel.add_theme_stylebox_override("panel",
		AETHRA_THEME.panel_box(Color(0.025, 0.032, 0.055, 0.90), AETHRA_THEME.GOLD, 8, 1))
	_prompt_panel.visible = false
	_ui_layer.add_child(_prompt_panel)

	_prompt_label = AETHRA_THEME.label("", 13, AETHRA_THEME.GOLD_BRIGHT)
	_prompt_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_prompt_panel.add_child(_prompt_label)

	_modal_root = Control.new()
	_modal_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_modal_root.mouse_filter = Control.MOUSE_FILTER_STOP
	_modal_root.visible = false
	_ui_layer.add_child(_modal_root)

	var bg := ColorRect.new()
	bg.color = Color(0.012, 0.016, 0.028, 0.72)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_STOP
	_modal_root.add_child(bg)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_modal_root.add_child(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(520, 0)
	panel.add_theme_stylebox_override("panel",
		AETHRA_THEME.panel_box(AETHRA_THEME.BG_PANEL, AETHRA_THEME.GOLD, 12, 2))
	center.add_child(panel)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	panel.add_child(vb)

	_dlg_name = AETHRA_THEME.label("", 18, AETHRA_THEME.GOLD_BRIGHT)
	vb.add_child(_dlg_name)
	_dlg_title = AETHRA_THEME.dim("", 11)
	vb.add_child(_dlg_title)
	vb.add_child(AETHRA_THEME.divider())

	_dlg_body = AETHRA_THEME.label("", 13, AETHRA_THEME.TEXT)
	_dlg_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_dlg_body.custom_minimum_size = Vector2(480, 0)
	vb.add_child(_dlg_body)

	vb.add_child(AETHRA_THEME.divider())

	_dlg_opts = VBoxContainer.new()
	_dlg_opts.add_theme_constant_override("separation", 6)
	vb.add_child(_dlg_opts)

func _process(delta: float) -> void:
	if player == null or world_map == null:
		return
	_check_timer += delta
	if _check_timer < 0.22:
		return
	_check_timer = 0.0
	if bool(player.get("in_interior")) or bool(player.get("sailing")):
		_near_sage = {}
		if _prompt_panel != null:
			_prompt_panel.visible = false
		return

	var tp2 := Vector2(player.global_position.x, player.global_position.z)
	var best: Dictionary = {}
	var best_d := INTERACT_RADIUS
	for s in _sages:
		var d := tp2.distance_to(s["pos2"] as Vector2)
		var sn: Node3D = s["node"]
		if d < 185.0 and sn == null:
			s["node"] = _spawn_sage_node(s)
		elif d > 245.0 and sn != null:
			sn.queue_free(); s["node"] = null
		if d < best_d:
			best_d = d; best = s
	_near_sage = best

	if _prompt_panel != null:
		if is_open() or _near_sage.is_empty():
			_prompt_panel.visible = false
		else:
			var sd: Dictionary = _near_sage["data"]
			_prompt_panel.visible = true
			_prompt_label.text = "[E] Conversar com %s" % String(sd["sage"])

func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey):
		return
	var ke := event as InputEventKey
	if not ke.pressed or ke.echo:
		return
	if is_open():
		if ke.keycode == KEY_ESCAPE:
			_close_dialogue()
			get_viewport().set_input_as_handled()
		return
	if ke.keycode == KEY_E and not _near_sage.is_empty() and not bool(player.get("sailing")) and not bool(player.get("in_interior")):
		_open_dialogue(_near_sage)
		get_viewport().set_input_as_handled()

func _open_dialogue(s: Dictionary) -> void:
	_was_captured = Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_prompt_panel.visible = false
	var cid := String(s["id"])
	var d: Dictionary = s["data"]
	_dlg_name.text = "💬 " + String(d["sage"])
	_dlg_title.text = "%s · %s" % [String(d["title"]), String(s["city"])]
	_dlg_body.text = "\"%s\"" % String(d["greeting"])

	# Recompensa de descoberta na primeira conversa com este Sábio.
	if profile != null and not profile.talked_sages.has(cid):
		profile.talked_sages.append(cid)
		profile.add_xp(60)
		profile.add_gold(40)
		profile_changed.emit()
		status_message.emit("📖 Conhecimento de %s descoberto! +60 XP · +40 Ouro" % String(s["city"]))

	_populate_options(d)
	_modal_root.visible = true
	Sfx.play("dialogue_open", Vector3.INF)

func _populate_options(d: Dictionary) -> void:
	for c in _dlg_opts.get_children():
		c.queue_free()

	_add_opt("📖 \"Conte-me a história deste reino.\"", Color(0.82, 0.90, 1.0), func():
		Sfx.play("book_flip", Vector3.INF, -4.0)
		_dlg_body.text = "\"%s\"" % String(d["lore"])
	)
	var rumors: Array = d.get("rumors", [])
	for r in rumors:
		var rpos: Vector2 = r["pos"]
		var rwp := String(r["wp"])
		_add_opt(String(r["label"]), AETHRA_THEME.GOLD_BRIGHT, func():
			Sfx.play("page_place", Vector3.INF, -2.0)
			waypoint_requested.emit(rpos, rwp)
			_close_dialogue()
			status_message.emit("📍 Rumor marcado no mapa: %s!" % rwp)
		)
	_add_opt("Despedir-se (ESC)", AETHRA_THEME.TEXT_DIM, _close_dialogue)

func _add_opt(txt: String, col: Color, cb: Callable) -> void:
	var b := Button.new()
	b.text = txt; b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.add_theme_font_size_override("font_size", 12)
	b.add_theme_color_override("font_color", col)
	b.add_theme_color_override("font_hover_color", Color.WHITE)
	b.add_theme_stylebox_override("normal", AETHRA_THEME.button_box(AETHRA_THEME.BG_SLOT, Color(col, 0.45), 8))
	b.add_theme_stylebox_override("hover", AETHRA_THEME.button_box(AETHRA_THEME.BG_SLOT_HOVER, col, 8))
	b.pressed.connect(cb)
	_dlg_opts.add_child(b)

func _close_dialogue() -> void:
	if _modal_root != null:
		_modal_root.visible = false
	Sfx.play("dialogue_close", Vector3.INF)
	if _was_captured:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
