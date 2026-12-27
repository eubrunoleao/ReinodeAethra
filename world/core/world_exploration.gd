class_name WorldExploration
extends Node3D
## Exploração Viva de Aethra (Pacote 3 + Ervas Silvestres para Culinária):
## 1. 6 Santuários Antigos interativos ([E]): bênçãos temáticas de 8 min + viagem rápida entre santuários descobertos.
## 2. 6 Torres de Vigia em Ruínas ([E]): sincroniza o mirante e revela baús/puzzles da região no mapa-múndi e minimapa.
## 3. 12 Baús de Tesouro Escondidos espalhados pelos 6 reinos (ouro, XP, materiais e itens).
## 4. 6 Mini-Puzzles Rúnicos (1 por reino): ative os 3 totens na ordem I -> II -> III para desselar o Baú Ancestral!
## 5. 24 Moitas de Ervas Silvestres coletáveis ([E]) para as receitas avançadas da fogueira ([K]).

signal status_message(text: String)
signal profile_changed
signal secrets_updated
signal tower_synced(world_pos: Vector2, tower_name: String)
signal shrine_discovered(shrine_id: String, world_pos: Vector2, shrine_name: String)

const WORLD_POIS := preload("res://world/core/world_pois.gd")
const AETHRA_THEME := preload("res://world/ui/aethra_theme.gd")
const SpellVFX := preload("res://world/vfx/spell_vfx.gd")

const LOAD_RADIUS := 230.0
const UNLOAD_RADIUS := 290.0
const HERB_RESPAWN := 120.0

const SHRINE_BLESSINGS := {
	"shrine_humano":  {"nome": "✦ Bênção da Alvorada",  "desc": "+20% Velocidade · +15% Ataque (8m)",           "spd": 1.20, "atk": 1.15, "hp": 1.0,  "post": 1.0,  "red": 0.0,  "hp_reg": 0.0, "mp_reg": 0.0, "res": {}},
	"shrine_lago_n":  {"nome": "💧 Bênção das Águas",    "desc": "+7/s Regen Mana · +3,5/s Regen Vida (8m)",     "spd": 1.05, "atk": 1.0,  "hp": 1.0,  "post": 1.0,  "red": 0.0,  "hp_reg": 3.5, "mp_reg": 7.0, "res": {"agua": 0.35}},
	"shrine_elfo":    {"nome": "🌿 Bênção de Yggdrasil", "desc": "+25% Vida Máx. · +4/s Regen Vida (8m)",        "spd": 1.08, "atk": 1.0,  "hp": 1.25, "post": 1.0,  "red": 0.0,  "hp_reg": 4.0, "mp_reg": 2.0, "res": {}},
	"shrine_anao":    {"nome": "⛰ Bênção da Rocha",     "desc": "+28% Redução de Dano · +35% Postura (8m)",     "spd": 1.0,  "atk": 1.05, "hp": 1.10, "post": 1.35, "red": 0.28, "hp_reg": 0.0, "mp_reg": 0.0, "res": {"terra": 0.35}},
	"shrine_sombrio": {"nome": "🌙 Bênção do Véu",       "desc": "+25% Ataque · +15% Velocidade (8m)",           "spd": 1.15, "atk": 1.25, "hp": 1.0,  "post": 1.0,  "red": 0.0,  "hp_reg": 0.0, "mp_reg": 3.0, "res": {"sombrio": 0.35}},
	"shrine_draco":   {"nome": "🔥 Bênção da Chama",     "desc": "+45% Resist. Fogo/Veneno · +20% Ataque (8m)",  "spd": 1.05, "atk": 1.20, "hp": 1.0,  "post": 1.0,  "red": 0.12, "hp_reg": 0.0, "mp_reg": 0.0, "res": {"fogo": 0.45, "sombrio": 0.35}},
}

static func treasure_chests() -> Array[Dictionary]:
	return [
		{"id": "chest_hum_1",  "nome": "Baú da Colina Dourada",  "raca": &"humano",     "pos": Vector2(-3420, 1140), "gold": 120, "xp": 75,  "mat": "madeira", "qty": 3},
		{"id": "chest_hum_2",  "nome": "Cofre do Riacho",        "raca": &"humano",     "pos": Vector2(-1780, 740),  "gold": 135, "xp": 85,  "mat": "tecido",  "qty": 3},
		{"id": "chest_orc_1",  "nome": "Baú Submerso do Brejo",  "raca": &"orc",        "pos": Vector2(-2120, -1240),"gold": 150, "xp": 95,  "mat": "ferro",   "qty": 2},
		{"id": "chest_orc_2",  "nome": "Saque dos Palafitas",    "raca": &"orc",        "pos": Vector2(-3620, -840), "gold": 160, "xp": 100, "mat": "erva",    "qty": 4},
		{"id": "chest_elf_1",  "nome": "Relicário das Raízes",   "raca": &"elfo",       "pos": Vector2(-420, -2420), "gold": 175, "xp": 110, "mat": "cristal", "qty": 2},
		{"id": "chest_elf_2",  "nome": "Tesouro da Margem",      "raca": &"elfo",       "pos": Vector2(-1280, -1480),"gold": 165, "xp": 105, "mat": "tecido",  "qty": 3},
		{"id": "chest_ana_1",  "nome": "Cofre dos Mineradores",  "raca": &"anao",       "pos": Vector2(1380, -1620), "gold": 195, "xp": 120, "mat": "ferro",   "qty": 4},
		{"id": "chest_ana_2",  "nome": "Baú do Desfiladeiro",    "raca": &"anao",       "pos": Vector2(2160, -1980), "gold": 210, "xp": 130, "mat": "cristal", "qty": 2},
		{"id": "chest_som_1",  "nome": "Urna do Crepúsculo",     "raca": &"sombrio",    "pos": Vector2(3080, -480),  "gold": 215, "xp": 135, "mat": "cristal", "qty": 2},
		{"id": "chest_som_2",  "nome": "Cofre das Sombras",      "raca": &"sombrio",    "pos": Vector2(2360, -1380), "gold": 205, "xp": 130, "mat": "erva",    "qty": 4},
		{"id": "chest_dra_1",  "nome": "Baú de Obsidiana",       "raca": &"draconiano", "pos": Vector2(1820, 1860),  "gold": 230, "xp": 145, "mat": "ferro",   "qty": 4},
		{"id": "chest_dra_2",  "nome": "Tesouro da Encosta",     "raca": &"draconiano", "pos": Vector2(2880, 1240),  "gold": 240, "xp": 150, "mat": "cristal", "qty": 3},
	]

static func rune_puzzles() -> Array[Dictionary]:
	return [
		{"id": "puzzle_hum", "nome": "Altar Rúnico das Planícies", "raca": &"humano",     "pos": Vector2(-2320, 1380), "gold": 240, "xp": 170},
		{"id": "puzzle_orc", "nome": "Totens do Pântano Antigo",   "raca": &"orc",        "pos": Vector2(-2760, -780), "gold": 260, "xp": 185},
		{"id": "puzzle_elf", "nome": "Círculo Lunar Élfico",       "raca": &"elfo",       "pos": Vector2(-920, -1620), "gold": 280, "xp": 200},
		{"id": "puzzle_ana", "nome": "Selo Rúnico da Serra",       "raca": &"anao",       "pos": Vector2(1240, -1980), "gold": 300, "xp": 215},
		{"id": "puzzle_som", "nome": "Obeliscos do Véu",           "raca": &"sombrio",    "pos": Vector2(2820, -680),  "gold": 320, "xp": 230},
		{"id": "puzzle_dra", "nome": "Tríade de Cinzas",           "raca": &"draconiano", "pos": Vector2(2120, 2120),  "gold": 350, "xp": 250},
	]

static func herb_spots() -> Array[Dictionary]:
	return [
		# Planícies Humanas (fáceis de encontrar logo ao sair de Asmeridios!)
		{"nome": "Erva da Alvorada", "raca": &"humano", "pos": Vector2(-3040, 1310)},
		{"nome": "Erva da Alvorada", "raca": &"humano", "pos": Vector2(-2820, 1180)},
		{"nome": "Erva da Alvorada", "raca": &"humano", "pos": Vector2(-2520, 620)},
		{"nome": "Erva da Alvorada", "raca": &"humano", "pos": Vector2(-2160, 1460)},
		{"nome": "Erva da Alvorada", "raca": &"humano", "pos": Vector2(-1720, 1280)},
		{"nome": "Erva da Alvorada", "raca": &"humano", "pos": Vector2(-2960, 1620)},
		# Pântano Orc
		{"nome": "Lótus do Brejo", "raca": &"orc", "pos": Vector2(-2620, -340)},
		{"nome": "Lótus do Brejo", "raca": &"orc", "pos": Vector2(-2880, -960)},
		{"nome": "Lótus do Brejo", "raca": &"orc", "pos": Vector2(-2240, -780)},
		{"nome": "Lótus do Brejo", "raca": &"orc", "pos": Vector2(-3280, -1380)},
		# Floresta Élfica
		{"nome": "Flor Lunar", "raca": &"elfo", "pos": Vector2(-580, -1880)},
		{"nome": "Flor Lunar", "raca": &"elfo", "pos": Vector2(-960, -2340)},
		{"nome": "Flor Lunar", "raca": &"elfo", "pos": Vector2(-380, -1520)},
		{"nome": "Flor Lunar", "raca": &"elfo", "pos": Vector2(-1320, -2480)},
		# Montanhas Anãs
		{"nome": "Raiz da Serra", "raca": &"anao", "pos": Vector2(1380, -1320)},
		{"nome": "Raiz da Serra", "raca": &"anao", "pos": Vector2(1820, -1860)},
		{"nome": "Raiz da Serra", "raca": &"anao", "pos": Vector2(2280, -1620)},
		# Floresta Sombria
		{"nome": "Orquídea do Véu", "raca": &"sombrio", "pos": Vector2(2920, -1340)},
		{"nome": "Orquídea do Véu", "raca": &"sombrio", "pos": Vector2(2580, -920)},
		{"nome": "Orquídea do Véu", "raca": &"sombrio", "pos": Vector2(3180, -940)},
		# Terras Dracônicas
		{"nome": "Raiz de Brasa", "raca": &"draconiano", "pos": Vector2(1880, 1640)},
		{"nome": "Raiz de Brasa", "raca": &"draconiano", "pos": Vector2(2640, 1980)},
		{"nome": "Raiz de Brasa", "raca": &"draconiano", "pos": Vector2(2420, 2320)},
		{"nome": "Raiz de Brasa", "raca": &"draconiano", "pos": Vector2(1240, 1420)},
	]

var world_map: WorldMap
var player: Node3D
var profile: PlayerProfile
var fighter: Fighter
var combat_controller: CombatController
var chunk_manager: ChunkManager

var _rng := RandomNumberGenerator.new()
var _shrines: Array[Dictionary] = []
var _towers: Array[Dictionary] = []
var _chests: Array[Dictionary] = []
var _puzzles: Array[Dictionary] = []
var _herbs: Array[Dictionary] = []

var _near_kind: StringName = &""
var _near_entry: Dictionary = {}
var _near_totem_idx: int = -1
var _check_timer := 0.0
var _was_captured := false
var _teleporting := false

# Bênção ativa de Santuário (8 minutos).
var _blessing_time := 0.0
var _blessing_def: Dictionary = {}

var _ui_layer: CanvasLayer
var _prompt_panel: PanelContainer
var _prompt_label: Label
var _blessing_panel: PanelContainer
var _blessing_label: Label
var _modal_root: Control
var _modal_title: Label
var _modal_box: VBoxContainer
var _fade_rect: ColorRect
var _active_shrine: Dictionary = {}

func setup(p_map: WorldMap, p_player: Node3D, p_profile: PlayerProfile,
		p_fighter: Fighter, p_combat: CombatController, p_chunks: ChunkManager) -> void:
	world_map = p_map
	player = p_player
	profile = p_profile
	fighter = p_fighter
	combat_controller = p_combat
	chunk_manager = p_chunks
	_rng.randomize()
	_init_catalogs()
	_build_ui()

func is_open() -> bool:
	return _modal_root != null and _modal_root.visible

## Retorna todos os tesouros/puzzles cujas regiões já tiveram a Torre de Vigia sincronizada (ou abertos).
func get_revealed_map_secrets() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var synced_realms: Dictionary = {}
	if profile != null:
		for tw in WORLD_POIS.ruin_towers():
			if profile.synced_towers.has(String(tw["id"])):
				synced_realms[tw["raca"]] = true
	for ch in treasure_chests():
		var cid := String(ch["id"])
		var opened := profile != null and profile.opened_secrets.has(cid)
		if synced_realms.has(ch["raca"]) and not opened:
			out.append({"id": cid, "nome": String(ch["nome"]), "pos": ch["pos"], "kind": &"chest"})
	for pz in rune_puzzles():
		var pid := String(pz["id"])
		var solved := profile != null and profile.opened_secrets.has(pid)
		if synced_realms.has(pz["raca"]) and not solved:
			out.append({"id": pid, "nome": String(pz["nome"]), "pos": pz["pos"], "kind": &"puzzle"})
	return out

func _init_catalogs() -> void:
	_shrines.clear()
	for s in WORLD_POIS.shrines():
		_shrines.append(s.duplicate())
	_towers.clear()
	for t in WORLD_POIS.ruin_towers():
		_towers.append(t.duplicate())
	_chests.clear()
	for c in treasure_chests():
		var d := c.duplicate()
		d["node"] = null
		d["lid"] = null
		_chests.append(d)
	_puzzles.clear()
	for p in rune_puzzles():
		var d := p.duplicate()
		d["node"] = null
		d["step"] = 0
		d["totem_pos"] = []
		d["totem_mats"] = []
		d["lid"] = null
		_puzzles.append(d)
	_herbs.clear()
	for i in herb_spots().size():
		var h: Dictionary = herb_spots()[i].duplicate()
		h["id"] = i
		h["node"] = null
		h["respawn"] = 0.0
		_herbs.append(h)

func _build_ui() -> void:
	add_to_group("modal_ui")
	_ui_layer = CanvasLayer.new()
	_ui_layer.layer = 13
	add_child(_ui_layer)

	_prompt_panel = PanelContainer.new()
	_prompt_panel.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_prompt_panel.offset_left = -245; _prompt_panel.offset_right = 245
	_prompt_panel.offset_top = -214; _prompt_panel.offset_bottom = -182
	_prompt_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_prompt_panel.add_theme_stylebox_override("panel",
		AETHRA_THEME.panel_box(Color(0.025, 0.038, 0.052, 0.90), AETHRA_THEME.GOLD_BRIGHT, 8, 1))
	_prompt_panel.visible = false
	_ui_layer.add_child(_prompt_panel)

	_prompt_label = AETHRA_THEME.label("", 13, AETHRA_THEME.GOLD_BRIGHT)
	_prompt_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_prompt_panel.add_child(_prompt_label)

	# Pill da Bênção de Santuário ativa (logo abaixo do pill de comida no canto superior direito).
	_blessing_panel = PanelContainer.new()
	_blessing_panel.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_blessing_panel.offset_left = -280; _blessing_panel.offset_right = -14
	_blessing_panel.offset_top = 48; _blessing_panel.offset_bottom = 78
	_blessing_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_blessing_panel.add_theme_stylebox_override("panel",
		AETHRA_THEME.panel_box(Color(0.025, 0.045, 0.065, 0.84), Color(0.45, 0.90, 1.0), 8, 1))
	_blessing_panel.visible = false
	_ui_layer.add_child(_blessing_panel)

	_blessing_label = AETHRA_THEME.label("", 11, Color(0.75, 0.96, 1.0))
	_blessing_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_blessing_panel.add_child(_blessing_label)

	# Modal dos Santuários Antigos (Bênção + Viagem Rápida).
	_modal_root = Control.new()
	_modal_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_modal_root.mouse_filter = Control.MOUSE_FILTER_STOP
	_modal_root.visible = false
	_ui_layer.add_child(_modal_root)

	var bg := ColorRect.new()
	bg.color = Color(0.012, 0.018, 0.030, 0.74)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_STOP
	_modal_root.add_child(bg)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_modal_root.add_child(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(440, 0)
	panel.add_theme_stylebox_override("panel",
		AETHRA_THEME.panel_box(AETHRA_THEME.BG_PANEL, Color(0.55, 0.92, 1.0), 12, 2))
	center.add_child(panel)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 8)
	panel.add_child(vb)

	_modal_title = AETHRA_THEME.label("✦ Santuário Antigo", 18, Color(0.72, 0.96, 1.0))
	_modal_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(_modal_title)
	vb.add_child(AETHRA_THEME.divider())

	_modal_box = VBoxContainer.new()
	_modal_box.add_theme_constant_override("separation", 6)
	vb.add_child(_modal_box)

	var close_btn := Button.new()
	close_btn.text = "Fechar (ESC)"
	close_btn.focus_mode = Control.FOCUS_NONE
	close_btn.add_theme_font_size_override("font_size", 12)
	close_btn.add_theme_color_override("font_color", AETHRA_THEME.TEXT_DIM)
	close_btn.add_theme_stylebox_override("normal", AETHRA_THEME.button_box(AETHRA_THEME.BG_SLOT, AETHRA_THEME.GOLD_DIM, 6))
	close_btn.pressed.connect(_close_shrine_modal)
	vb.add_child(close_btn)

	_fade_rect = ColorRect.new()
	_fade_rect.color = Color(0.01, 0.015, 0.025, 0.0)
	_fade_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fade_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fade_rect.visible = false
	_ui_layer.add_child(_fade_rect)

# --- Loop Principal (Streaming + Detecção + Buff de Bênção) -------------------

func _process(delta: float) -> void:
	if player == null or world_map == null:
		return

	if _blessing_time > 0.0:
		_blessing_time = maxf(_blessing_time - delta, 0.0)
		if fighter != null and not fighter.dead:
			var hp_r := float(_blessing_def.get("hp_reg", 0.0))
			var mp_r := float(_blessing_def.get("mp_reg", 0.0))
			if hp_r > 0.0 and fighter.health < fighter.max_health:
				fighter.heal(hp_r * delta)
			if mp_r > 0.0 and fighter.mana < fighter.max_mana:
				fighter.restore_mana(mp_r * delta)
		if _blessing_panel != null:
			_blessing_panel.visible = true
			var mins := int(_blessing_time) / 60
			var secs := int(_blessing_time) % 60
			_blessing_label.text = "%s (%d:%02d)" % [String(_blessing_def.get("nome", "Bênção")), mins, secs]
		if _blessing_time <= 0.0:
			_clear_blessing()

	for h in _herbs:
		var cd := float(h["respawn"])
		if cd > 0.0:
			cd = maxf(cd - delta, 0.0)
			h["respawn"] = cd
			if cd <= 0.0 and h["node"] != null and is_instance_valid(h["node"]):
				(h["node"] as Node3D).visible = true

	_check_timer += delta
	if _check_timer < 0.22:
		return
	_check_timer = 0.0

	if bool(player.get("in_interior")) or bool(player.get("sailing")):
		_near_kind = &""
		if _prompt_panel != null:
			_prompt_panel.visible = false
		return

	var tp := player.global_position
	var tp2 := Vector2(tp.x, tp.z)
	_stream_objects(tp2)
	_scan_nearest_interactable(tp, tp2)

func _stream_objects(tp2: Vector2) -> void:
	for c in _chests:
		var d := tp2.distance_to(c["pos"] as Vector2)
		var nd: Node3D = c["node"]
		if d < LOAD_RADIUS and nd == null:
			_spawn_chest(c)
		elif d > UNLOAD_RADIUS and nd != null:
			nd.queue_free()
			c["node"] = null
			c["lid"] = null

	for p in _puzzles:
		var d := tp2.distance_to(p["pos"] as Vector2)
		var nd: Node3D = p["node"]
		if d < LOAD_RADIUS and nd == null:
			_spawn_puzzle(p)
		elif d > UNLOAD_RADIUS and nd != null:
			nd.queue_free()
			p["node"] = null
			p["lid"] = null
			p["totem_pos"] = []
			p["totem_mats"] = []

	for h in _herbs:
		var d := tp2.distance_to(h["pos"] as Vector2)
		var nd: Node3D = h["node"]
		if d < 175.0 and nd == null:
			_spawn_herb(h)
		elif d > 230.0 and nd != null:
			nd.queue_free()
			h["node"] = null

func _scan_nearest_interactable(tp: Vector3, tp2: Vector2) -> void:
	_near_kind = &""
	_near_entry = {}
	_near_totem_idx = -1
	var best_d := 7.2
	var prompt_txt := ""

	# 1. Santuários Antigos
	for s in _shrines:
		var d := tp2.distance_to(s["pos"] as Vector2)
		if d < best_d:
			best_d = d
			_near_kind = &"shrine"
			_near_entry = s
			prompt_txt = "[E] %s · Bênção & Viagem Rápida" % String(s["nome"])

	# 2. Torres de Vigia em Ruínas
	for t in _towers:
		var d := tp2.distance_to(t["pos"] as Vector2)
		if d < 8.5 and d < best_d + 1.5:
			var synced := profile != null and profile.synced_towers.has(String(t["id"]))
			best_d = d
			_near_kind = &"tower"
			_near_entry = t
			prompt_txt = "[E] %s · %s" % [String(t["nome"]),
				"Mirante já sincronizado (Tesouros revelados!)" if synced else "Sincronizar Mirante (Revelar Tesouros)"]

	# 3. Baús de Tesouro Escondidos
	for c in _chests:
		if profile != null and profile.opened_secrets.has(String(c["id"])):
			continue
		var d := tp2.distance_to(c["pos"] as Vector2)
		if d < 5.0 and d < best_d:
			best_d = d
			_near_kind = &"chest"
			_near_entry = c
			prompt_txt = "[E] Abrir %s" % String(c["nome"])

	# 4. Totens dos Puzzles Rúnicos (I, II, III)
	for p in _puzzles:
		if profile != null and profile.opened_secrets.has(String(p["id"])):
			continue
		var tpos: Array = p["totem_pos"]
		for idx in tpos.size():
			var d := tp.distance_to(tpos[idx] as Vector3)
			if d < 4.5 and d < best_d:
				best_d = d
				_near_kind = &"totem"
				_near_entry = p
				_near_totem_idx = idx
				var rom := "I" if idx == 0 else ("II" if idx == 1 else "III")
				prompt_txt = "[E] Ativar Totem Rúnico %s (%s)" % [rom, String(p["nome"])]

	# 5. Ervas Silvestres coletáveis
	for h in _herbs:
		if float(h["respawn"]) > 0.0:
			continue
		var d := tp2.distance_to(h["pos"] as Vector2)
		if d < 4.2 and d < best_d:
			best_d = d
			_near_kind = &"herb"
			_near_entry = h
			prompt_txt = "[E] Colher %s (+2 Ervas)" % String(h["nome"])

	if _prompt_panel != null:
		var show_p := _near_kind != &"" and not is_open() and not _teleporting
		_prompt_panel.visible = show_p
		if show_p:
			_prompt_label.text = prompt_txt

func _unhandled_input(event: InputEvent) -> void:
	if _teleporting or not (event is InputEventKey):
		return
	var ke := event as InputEventKey
	if not ke.pressed or ke.echo:
		return
	if is_open():
		if ke.keycode == KEY_ESCAPE:
			_close_shrine_modal()
			get_viewport().set_input_as_handled()
		return
	if ke.keycode == KEY_E and _near_kind != &"":
		_interact_current()
		get_viewport().set_input_as_handled()

func _interact_current() -> void:
	match _near_kind:
		&"shrine":
			_open_shrine_modal(_near_entry)
		&"tower":
			_sync_tower(_near_entry)
		&"chest":
			_open_chest(_near_entry)
		&"totem":
			_activate_totem(_near_entry, _near_totem_idx)
		&"herb":
			_collect_herb(_near_entry)

# --- Santuários (Bênçãos + Viagem Rápida) -------------------------------------

func _open_shrine_modal(shrine: Dictionary) -> void:
	_active_shrine = shrine
	var sid := String(shrine["id"])
	if profile != null and not profile.discovered_shrines.has(sid):
		profile.discovered_shrines.append(sid)
		profile.add_xp(80)
		profile.add_gold(40)
		profile_changed.emit()
		shrine_discovered.emit(sid, shrine["pos"] as Vector2, String(shrine["nome"]))
		SpellVFX.sparkle_burst(self, player.global_position + Vector3(0.0, 1.4, 0.0), Color(0.55, 0.94, 1.0), 22, "star")
		status_message.emit("✦ Santuário Descoberto: %s! (+80 XP · +40 Ouro · Viagem Rápida liberada no mapa [M]!)" % String(shrine["nome"]))

	_was_captured = Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_prompt_panel.visible = false
	_modal_title.text = "✦ %s" % String(shrine["nome"])

	for ch in _modal_box.get_children():
		ch.queue_free()

	var bdef: Dictionary = SHRINE_BLESSINGS.get(sid, SHRINE_BLESSINGS["shrine_humano"])
	var b_btn := _make_modal_btn(
		"%s — %s" % [String(bdef["nome"]), String(bdef["desc"])],
		Color(0.65, 0.98, 0.84),
		_grant_blessing.bind(bdef)
	)
	_modal_box.add_child(b_btn)
	_modal_box.add_child(AETHRA_THEME.divider())

	var ft_hdr := AETHRA_THEME.dim("Viagem Rápida para outros Santuários descobertos:", 11)
	_modal_box.add_child(ft_hdr)

	var any_other := false
	for other in _shrines:
		var oid := String(other["id"])
		if oid == sid:
			continue
		if profile != null and profile.discovered_shrines.has(oid):
			any_other = true
			var d := (shrine["pos"] as Vector2).distance_to(other["pos"] as Vector2)
			var btn := _make_modal_btn(
				"⚡ Viajar para %s (%.0f m)" % [String(other["nome"]), d],
				Color(0.68, 0.88, 1.0),
				_fast_travel_to_shrine.bind(other)
			)
			_modal_box.add_child(btn)
	if not any_other:
		_modal_box.add_child(AETHRA_THEME.dim("Descubra outros Santuários pelo continente para liberar viagem rápida entre eles.", 11))

	_modal_root.visible = true

func _make_modal_btn(txt: String, col: Color, cb: Callable) -> Button:
	var b := Button.new()
	b.text = txt
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.add_theme_font_size_override("font_size", 12)
	b.add_theme_color_override("font_color", col)
	b.add_theme_color_override("font_hover_color", Color.WHITE)
	b.add_theme_stylebox_override("normal", AETHRA_THEME.button_box(AETHRA_THEME.BG_SLOT, Color(col, 0.50), 8))
	b.add_theme_stylebox_override("hover", AETHRA_THEME.button_box(AETHRA_THEME.BG_SLOT_HOVER, col, 8))
	b.pressed.connect(cb)
	return b

func _grant_blessing(bdef: Dictionary) -> void:
	_close_shrine_modal()
	_blessing_def = bdef
	_blessing_time = 480.0
	if player != null:
		player.set("speed_buff_mult", maxf(float(player.get("speed_buff_mult")), float(bdef.get("spd", 1.0))))
	if combat_controller != null:
		combat_controller.attack_buff_mult = maxf(combat_controller.attack_buff_mult, float(bdef.get("atk", 1.0)))
	if fighter != null and not fighter.dead:
		fighter.buff_max_health_mult = maxf(fighter.buff_max_health_mult, float(bdef.get("hp", 1.0)))
		fighter.buff_max_posture_mult = maxf(fighter.buff_max_posture_mult, float(bdef.get("post", 1.0)))
		fighter.buff_damage_reduction = maxf(fighter.buff_damage_reduction, float(bdef.get("red", 0.0)))
		var res_d: Dictionary = bdef.get("res", {})
		for k in res_d:
			fighter.buff_elemental_resist[String(k)] = maxf(float(fighter.buff_elemental_resist.get(String(k), 0.0)), float(res_d[k]))
		fighter.refresh_resources()
		fighter.heal(fighter.max_health * 0.5)
		fighter.restore_mana(fighter.max_mana * 0.5)
	SpellVFX.sparkle_burst(self, player.global_position + Vector3(0.0, 1.3, 0.0), Color(0.50, 0.95, 1.0), 22, "heal_ring")
	status_message.emit("%s ativada! (%s)" % [String(bdef["nome"]), String(bdef["desc"])])

func _clear_blessing() -> void:
	_blessing_time = 0.0
	_blessing_def.clear()
	if _blessing_panel != null:
		_blessing_panel.visible = false
	if player != null:
		player.set("speed_buff_mult", 1.0)
	if combat_controller != null:
		combat_controller.attack_buff_mult = 1.0
	if fighter != null:
		fighter.buff_max_health_mult = 1.0
		fighter.buff_max_posture_mult = 1.0
		fighter.buff_damage_reduction = 0.0
		fighter.buff_elemental_resist.clear()
		fighter.refresh_resources()

func _fast_travel_to_shrine(dest: Dictionary) -> void:
	_teleporting = true
	_modal_root.visible = false
	_prompt_panel.visible = false
	_fade_rect.visible = true
	_fade_rect.color.a = 0.0
	var pos2: Vector2 = dest["pos"]
	var dname := String(dest["nome"])
	var tw := create_tween()
	tw.tween_property(_fade_rect, "color:a", 0.96, 0.28)
	tw.tween_callback(func() -> void:
		if chunk_manager != null:
			chunk_manager.ensure_chunk_loaded(pos2.x, pos2.y)
		var gh := world_map.get_height(pos2.x + 3.5, pos2.y + 3.5)
		if player != null:
			player.global_position = Vector3(pos2.x + 3.5, gh + 1.1, pos2.y + 3.5)
			if player is CharacterBody3D:
				(player as CharacterBody3D).velocity = Vector3.ZERO
	)
	tw.tween_interval(0.16)
	tw.tween_property(_fade_rect, "color:a", 0.0, 0.36)
	tw.tween_callback(func() -> void:
		_fade_rect.visible = false
		_teleporting = false
		if _was_captured:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		SpellVFX.sparkle_burst(self, player.global_position + Vector3(0.0, 1.2, 0.0), Color(0.55, 0.94, 1.0), 20, "star")
		status_message.emit("⚡ Viagem Rápida concluída: %s!" % dname)
	)

func _close_shrine_modal() -> void:
	if _modal_root != null:
		_modal_root.visible = false
	if _was_captured:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

# --- Torres de Vigia, Baús, Puzzles Rúnicos e Ervas ---------------------------

func _sync_tower(tower: Dictionary) -> void:
	var tid := String(tower["id"])
	if profile == null:
		return
	if profile.synced_towers.has(tid):
		status_message.emit("%s já foi sincronizada — confira os ícones ✦ no mapa-múndi (M)!" % String(tower["nome"]))
		return
	profile.synced_towers.append(tid)
	profile.add_xp(75)
	profile.add_gold(35)
	profile_changed.emit()
	secrets_updated.emit()
	tower_synced.emit(tower["pos"] as Vector2, String(tower["nome"]))
	SpellVFX.sparkle_burst(self, player.global_position + Vector3(0.0, 1.8, 0.0), Color(1.0, 0.88, 0.36), 26, "star")
	status_message.emit("🔭 Mirante sincronizado (%s)! +75 XP · Névoa dissipada e Baús/Puzzles revelados no mapa (M)!" % String(tower["nome"]))

func _open_chest(c: Dictionary) -> void:
	var cid := String(c["id"])
	if profile == null or profile.opened_secrets.has(cid):
		return
	profile.opened_secrets.append(cid)
	var gold := int(c["gold"])
	var xp := int(c["xp"])
	var mat := String(c["mat"])
	var qty := int(c["qty"])
	profile.add_gold(gold)
	profile.add_xp(xp)
	profile.add_material(mat, qty)
	profile.add_potion("vida", 1)
	var drop := RewardService.grant("monstro_comum", profile, _rng)
	var drop_txt := ""
	var granted: Array = drop.get("concedidos", [])
	if not granted.is_empty():
		drop_txt = " · Item: " + String((granted[0] as Dictionary).get("item", ""))
	if c["lid"] != null and is_instance_valid(c["lid"]):
		var tw := create_tween()
		tw.tween_property(c["lid"] as Node3D, "rotation:x", -1.45, 0.45).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	var p2: Vector2 = c["pos"]
	var gh := world_map.get_height(p2.x, p2.y)
	SpellVFX.sparkle_burst(self, Vector3(p2.x, gh + 1.0, p2.y), Color(1.0, 0.88, 0.32), 24, "star")
	profile_changed.emit()
	secrets_updated.emit()
	status_message.emit("💎 %s aberto! +%d Ouro · +%d XP · +%d %s · +1 Poção%s" % [
		String(c["nome"]), gold, xp, qty, mat.capitalize(), drop_txt])

func _activate_totem(p: Dictionary, idx: int) -> void:
	var pid := String(p["id"])
	if profile == null or profile.opened_secrets.has(pid):
		return
	var cur_step := int(p["step"])
	var tmats: Array = p["totem_mats"]
	var tpos: Array = p["totem_pos"]
	if idx == cur_step:
		p["step"] = cur_step + 1
		if idx < tmats.size() and tmats[idx] is StandardMaterial3D:
			var m := tmats[idx] as StandardMaterial3D
			m.albedo_color = Color(0.45, 1.0, 0.88)
			m.emission = Color(0.32, 1.0, 0.84)
			m.emission_energy_multiplier = 4.2
		if idx < tpos.size():
			SpellVFX.sparkle_burst(self, (tpos[idx] as Vector3) + Vector3(0.0, 1.8, 0.0), Color(0.45, 1.0, 0.86), 16, "star")
		if int(p["step"]) >= 3:
			_complete_puzzle(p)
		else:
			status_message.emit("✦ Runa %d/3 ativada em %s!" % [int(p["step"]), String(p["nome"])])
	else:
		p["step"] = 0
		for tm in tmats:
			if tm is StandardMaterial3D:
				var m := tm as StandardMaterial3D
				m.albedo_color = Color(0.75, 0.45, 1.0)
				m.emission = Color(0.65, 0.32, 1.0)
				m.emission_energy_multiplier = 2.0
		if idx < tpos.size():
			SpellVFX.sparkle_burst(self, (tpos[idx] as Vector3) + Vector3(0.0, 1.8, 0.0), Color(1.0, 0.32, 0.25), 14, "spark")
		status_message.emit("Ordem incorreta! Ative os totens na sequência I → II → III.")

func _complete_puzzle(p: Dictionary) -> void:
	var pid := String(p["id"])
	profile.opened_secrets.append(pid)
	var gold := int(p["gold"])
	var xp := int(p["xp"])
	profile.add_gold(gold)
	profile.add_xp(xp)
	profile.add_material("cristal", 2)
	var drop := RewardService.grant("sub_chefe", profile, _rng)
	var drop_txt := ""
	var granted: Array = drop.get("concedidos", [])
	if not granted.is_empty():
		var names: PackedStringArray = []
		for g in granted:
			names.append(String((g as Dictionary).get("item", "")))
		drop_txt = " · Drop: " + ", ".join(names)
	if p["lid"] != null and is_instance_valid(p["lid"]):
		var tw := create_tween()
		tw.tween_property(p["lid"] as Node3D, "rotation:x", -1.5, 0.50).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	var p2: Vector2 = p["pos"]
	var gh := world_map.get_height(p2.x, p2.y)
	SpellVFX.sparkle_burst(self, Vector3(p2.x, gh + 1.4, p2.y), Color(1.0, 0.90, 0.38), 32, "star")
	profile_changed.emit()
	secrets_updated.emit()
	status_message.emit("🏆 Puzzle Rúnico resolvido (%s)! +%d Ouro · +%d XP · +2 Cristais%s" % [
		String(p["nome"]), gold, xp, drop_txt])

func _collect_herb(h: Dictionary) -> void:
	if profile == null:
		return
	h["respawn"] = HERB_RESPAWN
	if h["node"] != null and is_instance_valid(h["node"]):
		(h["node"] as Node3D).visible = false
	var is_spring := WorldSeasons.global_season == WorldSeasons.Season.PRIMAVERA
	var qty := 3 if is_spring else 2
	profile.add_material("erva", qty)
	profile.add_xp(15)
	profile_changed.emit()
	var p2: Vector2 = h["pos"]
	var gh := world_map.get_height(p2.x, p2.y)
	SpellVFX.sparkle_burst(self, Vector3(p2.x, gh + 0.6, p2.y), Color(0.45, 0.96, 0.55), 12, "spark")
	var bonus_txt := " · 🌸 +1 Primavera!" if is_spring else ""
	var herb_label := "%s (%s)" % [String(h["nome"]), WorldSeasons.seasonal_herb_name()]
	status_message.emit("🌿 Colheu %s (+%d Ervas%s · +15 XP · Use na fogueira [K]!)" % [herb_label, qty, bonus_txt])

# --- Construtores 3D Leves (Baús, Puzzles Rúnicos e Ervas) --------------------

func _spawn_chest(c: Dictionary) -> void:
	var p2: Vector2 = c["pos"]
	var gh := world_map.get_height(p2.x, p2.y)
	var opened := profile != null and profile.opened_secrets.has(String(c["id"]))
	var root := Node3D.new()
	root.position = Vector3(p2.x, gh, p2.y)

	var wood := _mat(Color("#5e391e"), 0.84, 0.0)
	var gold := _mat(Color("#dfb244"), 0.32, 0.72)
	_box(root, Vector3(1.15, 0.56, 0.76), wood, Vector3(0.0, 0.28, 0.0))
	for sx in [-0.46, 0.0, 0.46]:
		_box(root, Vector3(0.08, 0.58, 0.79), gold, Vector3(sx, 0.28, 0.0))
	var lid := Node3D.new()
	lid.position = Vector3(0.0, 0.56, -0.38)
	_box(lid, Vector3(1.18, 0.24, 0.78), wood, Vector3(0.0, 0.12, 0.38))
	_box(lid, Vector3(1.20, 0.07, 0.80), gold, Vector3(0.0, 0.04, 0.38))
	if opened:
		lid.rotation.x = -1.45
	root.add_child(lid)

	if not opened:
		var lt := OmniLight3D.new()
		lt.light_color = Color(1.0, 0.84, 0.36); lt.light_energy = 1.6; lt.omni_range = 9.0
		lt.shadow_enabled = false; lt.distance_fade_enabled = true; lt.distance_fade_begin = 50.0
		lt.position = Vector3(0.0, 1.1, 0.0)
		root.add_child(lt)
		var lbl := Label3D.new()
		lbl.text = "💎 " + String(c["nome"])
		lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		lbl.font_size = 20; lbl.pixel_size = 0.007; lbl.outline_size = 5
		lbl.modulate = Color(1.0, 0.90, 0.48)
		lbl.position = Vector3(0.0, 1.55, 0.0)
		lbl.visibility_range_end = 36.0
		root.add_child(lbl)

	add_child(root)
	c["node"] = root
	c["lid"] = lid

func _spawn_puzzle(p: Dictionary) -> void:
	var p2: Vector2 = p["pos"]
	var gh := world_map.get_height(p2.x, p2.y)
	var solved := profile != null and profile.opened_secrets.has(String(p["id"]))
	var root := Node3D.new()
	root.position = Vector3(p2.x, gh, p2.y)

	var stone := _mat(Color("#545760"), 0.90, 0.05)
	var gold := _mat(Color("#e6b848"), 0.30, 0.75)
	var wood := _mat(Color("#472a4a"), 0.78, 0.15)
	# Pedestal + Baú Ancestral selado no centro.
	_box(root, Vector3(2.2, 0.35, 2.2), stone, Vector3(0.0, 0.17, 0.0))
	_box(root, Vector3(1.30, 0.62, 0.84), wood, Vector3(0.0, 0.66, 0.0))
	_box(root, Vector3(1.34, 0.10, 0.88), gold, Vector3(0.0, 0.66, 0.0))
	var lid := Node3D.new()
	lid.position = Vector3(0.0, 0.97, -0.42)
	_box(lid, Vector3(1.32, 0.26, 0.86), wood, Vector3(0.0, 0.13, 0.42))
	if solved:
		lid.rotation.x = -1.5
	root.add_child(lid)

	# 3 Totens Rúnicos em triângulo ao redor do baú (embaralhados determinísticamente por posição).
	var tpos: Array = []
	var tmats: Array = []
	var angles := [0.4, 2.5, 4.6]
	for idx in 3:
		var ang: float = angles[idx]
		var tx := cos(ang) * 5.6
		var tz := sin(ang) * 5.6
		var ty := world_map.get_height(p2.x + tx, p2.y + tz) - gh
		var tp3 := Vector3(p2.x + tx, gh + ty, p2.y + tz)
		tpos.append(tp3)
		var tot := Node3D.new()
		tot.position = Vector3(tx, ty, tz)
		_box(tot, Vector3(0.85, 2.1, 0.85), stone, Vector3(0.0, 1.05, 0.0))
		var cmat := StandardMaterial3D.new()
		cmat.albedo_color = Color(0.45, 1.0, 0.88) if solved else Color(0.75, 0.45, 1.0)
		cmat.emission_enabled = true
		cmat.emission = Color(0.32, 1.0, 0.84) if solved else Color(0.65, 0.32, 1.0)
		cmat.emission_energy_multiplier = 3.6 if solved else 2.2
		tmats.append(cmat)
		# 1, 2 ou 3 anéis de cristal empilhados indicando visualmente a ordem I, II, III!
		for r_i in (idx + 1):
			_box(tot, Vector3(0.46 - float(r_i) * 0.06, 0.18, 0.46 - float(r_i) * 0.06), cmat,
				Vector3(0.0, 2.35 + float(r_i) * 0.32, 0.0), Vector3(0.0, float(r_i) * 0.4, 0.0))
		var lbl := Label3D.new()
		lbl.text = "I" if idx == 0 else ("II" if idx == 1 else "III")
		lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		lbl.font_size = 28; lbl.pixel_size = 0.008; lbl.outline_size = 6
		lbl.modulate = Color(0.86, 0.72, 1.0)
		lbl.position = Vector3(0.0, 3.45, 0.0)
		lbl.visibility_range_end = 28.0
		tot.add_child(lbl)
		root.add_child(tot)

	var main_lbl := Label3D.new()
	main_lbl.text = ("✓ " if solved else "✦ ") + String(p["nome"])
	main_lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	main_lbl.font_size = 22; main_lbl.pixel_size = 0.008; main_lbl.outline_size = 5
	main_lbl.modulate = Color(0.55, 1.0, 0.85) if solved else Color(0.88, 0.72, 1.0)
	main_lbl.position = Vector3(0.0, 2.3, 0.0)
	main_lbl.visibility_range_end = 42.0
	root.add_child(main_lbl)

	add_child(root)
	p["node"] = root
	p["lid"] = lid
	p["totem_pos"] = tpos
	p["totem_mats"] = tmats

func _spawn_herb(h: Dictionary) -> void:
	var p2: Vector2 = h["pos"]
	var gh := world_map.get_height(p2.x, p2.y)
	var root := Node3D.new()
	root.position = Vector3(p2.x, gh, p2.y)
	root.visible = float(h["respawn"]) <= 0.0
	var raca: StringName = h["raca"]
	var bloom_col := Color(1.0, 0.88, 0.32) if raca == &"humano" else (
		Color(0.42, 0.96, 0.45) if raca == &"orc" else (
		Color(0.42, 0.96, 0.88) if raca == &"elfo" else (
		Color(0.76, 0.48, 1.0) if raca == &"sombrio" else (
		Color(1.0, 0.46, 0.16) if raca == &"draconiano" else Color(0.66, 0.86, 1.0)))))
	var leaf_mat := _mat(Color("#2d7d38"), 0.84, 0.0)
	var bloom_mat := StandardMaterial3D.new()
	bloom_mat.albedo_color = bloom_col
	bloom_mat.emission_enabled = true
	bloom_mat.emission = bloom_col
	bloom_mat.emission_energy_multiplier = 1.8
	for i in 4:
		var a := TAU * float(i) / 4.0 + 0.3
		_box(root, Vector3(0.14, 0.55, 0.14), leaf_mat, Vector3(cos(a) * 0.28, 0.25, sin(a) * 0.28), Vector3(0.28, a, 0.0))
		var orb := MeshInstance3D.new()
		var sm := SphereMesh.new(); sm.radius = 0.11; sm.height = 0.22; sm.radial_segments = 6; sm.rings = 4
		orb.mesh = sm; orb.material_override = bloom_mat
		orb.position = Vector3(cos(a) * 0.34, 0.56, sin(a) * 0.34)
		orb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(orb)
	var lbl := Label3D.new()
	lbl.text = "🌿 " + String(h["nome"])
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.font_size = 18; lbl.pixel_size = 0.0065; lbl.outline_size = 4
	lbl.modulate = bloom_col.lightened(0.2)
	lbl.position = Vector3(0.0, 1.12, 0.0)
	lbl.visibility_range_end = 22.0
	root.add_child(lbl)
	add_child(root)
	h["node"] = root

func _mat(col: Color, rough: float, met: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col; m.roughness = rough; m.metallic = met
	return m

func _box(parent: Node3D, sz: Vector3, mat: Material, pos: Vector3, rot: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new(); bm.size = sz
	mi.mesh = bm; mi.material_override = mat; mi.position = pos; mi.rotation = rot
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	parent.add_child(mi)
	return mi
