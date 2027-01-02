class_name WorldSecretsNight
extends Node3D
## Pacote 1 — Grutas Secretas atrás das 4 Cachoeiras & Feira Noturna das Lanternas:
## - 4 Grutas Secretas entráveis ([E]) na base de cada uma das 4 grandes cachoeiras:
##   1. Gruta Cristalina de Eldros (atrás da Cachoeira Alta de Eldros)
##   2. Caverna da Forja Submersa (atrás da Cachoeira da Serra Anã)
##   3. Refúgio Secreto do Vale (atrás da Cachoeira do Vale de Aethra)
##   4. Santuário Oculto das Ninfas (atrás da Cachoeira de Elysiania)
##   Cada gruta abre uma caverna subterrânea iluminada por cristais, cortina d'água
##   interna, veios raros coletáveis e um Altar/Baú Secreto persistido no perfil!
## - Feira Noturna das Lanternas: mercado itinerante mágico que surge automaticamente
##   à noite em um de 4 pontos cênicos do mapa (rotacionando a cada noite), com lanternas
##   flutuantes, tendas iluminadas, itens exclusivos noturnos e invocação de Aurora / Lua de Sangue!

signal status_message(text: String)
signal profile_changed
signal night_fair_updated(active: bool, pos2: Vector2, label_name: String)

const AETHRA_THEME := preload("res://world/ui/aethra_theme.gd")
const SpellVFX := preload("res://world/vfx/spell_vfx.gd")
const WATERFALL_SHADER := preload("res://world/shaders/waterfall.gdshader")
const ROCK_TEX := "res://assets/packs/medieval_village/glTF/T_RockTrim_BaseColor.png"

const POCKET_ORIGIN := Vector3(-160.0, -320.0, 0.0)
const ENTRANCE_LOAD_DIST := 260.0
const ENTRANCE_UNLOAD_DIST := 340.0
const FAIR_LOAD_DIST := 320.0

const GROTTO_DEFS := [
	{
		"id": "grotto_eldros",
		"nome": "Gruta Cristalina de Eldros",
		"waterfall_nome": "Cachoeira Alta de Eldros",
		"pos": Vector2(1663.0, -2107.0),
		"raca": &"anao",
		"wall_col": Color("#424b5c"),
		"floor_col": Color("#2e3542"),
		"accent": Color(0.45, 0.88, 1.0),
		"gold": 360, "xp": 240, "mat": "ferro", "mat_qty": 5, "cristal": 3,
	},
	{
		"id": "grotto_anoes",
		"nome": "Caverna da Forja Submersa",
		"waterfall_nome": "Cachoeira da Serra Anã",
		"pos": Vector2(1002.0, -1580.0),
		"raca": &"anao",
		"wall_col": Color("#4d4740"),
		"floor_col": Color("#38332e"),
		"accent": Color(1.0, 0.72, 0.30),
		"gold": 340, "xp": 220, "mat": "minerio", "mat_qty": 6, "cristal": 3,
	},
	{
		"id": "grotto_vale",
		"nome": "Refúgio Secreto do Vale",
		"waterfall_nome": "Cachoeira do Vale de Aethra",
		"pos": Vector2(162.0, -475.0),
		"raca": &"humano",
		"wall_col": Color("#3d524c"),
		"floor_col": Color("#2a3a36"),
		"accent": Color(0.42, 0.96, 0.78),
		"gold": 320, "xp": 200, "mat": "madeira", "mat_qty": 5, "cristal": 3,
	},
	{
		"id": "grotto_elysiania",
		"nome": "Santuário Oculto das Ninfas",
		"waterfall_nome": "Cachoeira de Elysiania",
		"pos": Vector2(-912.0, -2787.0),
		"raca": &"elfo",
		"wall_col": Color("#38564a"),
		"floor_col": Color("#263d34"),
		"accent": Color(0.36, 1.0, 0.72),
		"gold": 380, "xp": 260, "mat": "erva", "mat_qty": 6, "cristal": 4,
	},
]

const NIGHT_FAIR_SPOTS := [
	{"id": "fair_asmeridios", "nome": "Feira Noturna · Estrada de Asmeridios", "pos": Vector2(-2860.0, 1210.0)},
	{"id": "fair_lago",       "nome": "Feira Noturna · Margem do Lago",      "pos": Vector2(-520.0, 110.0)},
	{"id": "fair_elysiania",  "nome": "Feira Noturna · Clareira Élfica",     "pos": Vector2(-460.0, -1720.0)},
	{"id": "fair_eldros",     "nome": "Feira Noturna · Encosta de Eldros",   "pos": Vector2(1420.0, -1820.0)},
]

static func grottoes() -> Array:
	return GROTTO_DEFS

var world_map: WorldMap
var player: Node3D
var profile: PlayerProfile
var atmosphere
var chunk_manager: ChunkManager

# Entradas das 4 grutas no mundo aberto
var _entries: Array[Dictionary] = []
var _near_entry: Dictionary = {}

# Interior da gruta atual
var _inside: bool = false
var _transitioning: bool = false
var _current_grotto: Dictionary = {}
var _return_pos: Vector3 = Vector3.ZERO
var _interior_root: Node3D
var _exit_pos: Vector3 = Vector3.ZERO
var _chest_pos: Vector3 = Vector3.ZERO
var _vein_pos: Vector3 = Vector3.ZERO
var _vein_mined: bool = false
var _near_inner: String = "" # "exit" | "chest" | "vein"

# Feira Noturna das Lanternas
var _fair_active: bool = false
var _fair_spot_idx: int = 0
var _fair_pos3: Vector3 = Vector3.ZERO
var _fair_root: Node3D
var _fair_lanterns: Array[Node3D] = []
var _near_fair: bool = false
var _fair_anim_t: float = 0.0

var _check_timer: float = 0.0
var _was_captured: bool = false
var _rng := RandomNumberGenerator.new()

# UI
var _ui_layer: CanvasLayer
var _prompt_panel: PanelContainer
var _prompt_label: Label
var _fade_rect: ColorRect
var _fair_modal: Control
var _fair_body: VBoxContainer

func setup(p_map: WorldMap, p_player: Node3D, p_profile: PlayerProfile,
		p_atmo = null, p_chunks: ChunkManager = null) -> void:
	world_map = p_map
	player = p_player
	profile = p_profile
	atmosphere = p_atmo
	chunk_manager = p_chunks
	_rng.randomize()
	_fair_spot_idx = _rng.randi() % NIGHT_FAIR_SPOTS.size()
	add_to_group("modal_ui")
	add_to_group("player_grotto_sys")
	_build_entries()
	_build_ui()

func is_open() -> bool:
	return _fair_modal != null and _fair_modal.visible

func is_inside_grotto() -> bool:
	return _inside

func force_exit_grotto() -> void:
	_close_fair_modal()
	if _interior_root != null and is_instance_valid(_interior_root):
		_interior_root.queue_free()
		_interior_root = null
	_inside = false
	_near_inner = ""
	if player != null:
		player.set("in_interior", false)
	if _prompt_panel != null:
		_prompt_panel.visible = false

func _build_entries() -> void:
	_entries.clear()
	for gd_any in GROTTO_DEFS:
		var gd: Dictionary = gd_any
		var p2: Vector2 = gd["pos"] as Vector2
		# Coloca a boca da gruta ligeiramente na base acessivel da cachoeira
		var h := world_map.get_height(p2.x, p2.y) if world_map != null else 10.0
		var wl := world_map.get_water_level(p2.x, p2.y) if world_map != null else -INF
		var ey := maxf(h, wl if wl > -100.0 else h)
		var e := gd.duplicate()
		e["world_pos"] = Vector3(p2.x, ey, p2.y)
		e["node"] = null
		_entries.append(e)

# --- Loop Principal ----------------------------------------------------------

func _process(delta: float) -> void:
	if player == null or world_map == null:
		return

	# Animação suave das lanternas flutuantes da Feira Noturna
	if _fair_root != null and is_instance_valid(_fair_root):
		_fair_anim_t += delta
		for i in _fair_lanterns.size():
			var ln := _fair_lanterns[i]
			if is_instance_valid(ln):
				var base_y := float(ln.get_meta("base_y", 3.6))
				ln.position.y = base_y + sin(_fair_anim_t * 1.6 + float(i) * 0.9) * 0.24

	_check_timer += delta
	if _check_timer < 0.20:
		return
	_check_timer = 0.0

	_sync_night_fair()

	if _inside:
		_update_interior_prompt()
		return

	if bool(player.get("in_interior")) or bool(player.get("sailing")) or is_open():
		_near_entry = {}
		_near_fair = false
		if _prompt_panel != null:
			_prompt_panel.visible = false
		return

	var p := player.global_position
	var p2 := Vector2(p.x, p.z)

	# Streaming das entradas de grutas atrás das cachoeiras
	var best_e: Dictionary = {}
	var best_d := 9.2
	for e in _entries:
		var ep: Vector3 = e["world_pos"] as Vector3
		var d2 := p2.distance_to(Vector2(ep.x, ep.z))
		var nd = e["node"]
		if nd == null and d2 <= ENTRANCE_LOAD_DIST:
			e["node"] = _spawn_grotto_mouth(e)
		elif nd != null and d2 >= ENTRANCE_UNLOAD_DIST:
			if is_instance_valid(nd):
				(nd as Node).queue_free()
			e["node"] = null
		if d2 < best_d and absf(p.y - ep.y) < 16.0:
			best_d = d2
			best_e = e
	_near_entry = best_e

	# Detecção da Feira Noturna
	_near_fair = false
	if _fair_active:
		var spot: Dictionary = NIGHT_FAIR_SPOTS[_fair_spot_idx]
		var fp2: Vector2 = spot["pos"] as Vector2
		var fd := p2.distance_to(fp2)
		if _fair_root == null and fd <= FAIR_LOAD_DIST:
			_spawn_night_fair(spot)
		elif _fair_root != null and fd >= FAIR_LOAD_DIST + 90.0:
			_despawn_night_fair_visual()
		if p.distance_to(_fair_pos3) <= 6.8:
			_near_fair = true

	if _prompt_panel != null:
		if not _near_entry.is_empty():
			var opened := _is_grotto_opened(String(_near_entry["id"]))
			var tag := " (Explorada)" if opened else " (Secreta!)"
			_prompt_panel.visible = true
			_prompt_label.text = "[E] 🌊 Entrar na %s%s" % [String(_near_entry["nome"]), tag]
		elif _near_fair:
			_prompt_panel.visible = true
			_prompt_label.text = "[E] 🏮 Falar com o Mercador da Feira Noturna"
		else:
			_prompt_panel.visible = false

func _update_interior_prompt() -> void:
	if _prompt_panel == null or player == null or is_open() or _transitioning:
		return
	var p := player.global_position
	var best_k := ""
	var best_d := 3.4
	if p.distance_to(_exit_pos) <= 3.1:
		best_k = "exit"; best_d = p.distance_to(_exit_pos)
	if p.distance_to(_chest_pos) <= best_d:
		best_k = "chest"; best_d = p.distance_to(_chest_pos)
	if not _vein_mined and p.distance_to(_vein_pos) <= best_d:
		best_k = "vein"
	_near_inner = best_k
	match _near_inner:
		"exit":
			_prompt_panel.visible = true
			_prompt_label.text = "[E] 🚪 Atravessar a Cachoeira e Sair"
		"chest":
			var gid := String(_current_grotto.get("id", ""))
			if _is_grotto_opened(gid):
				_prompt_panel.visible = true
				_prompt_label.text = "✦ Altar da Gruta já saqueado"
			else:
				_prompt_panel.visible = true
				_prompt_label.text = "[E] 💎 Abrir Altar Secreto da Gruta"
		"vein":
			_prompt_panel.visible = true
			_prompt_label.text = "[E] ⛏ Extrair Cristais Subterrâneos (+2 Cristal · +2 Pedra)"
		_:
			_prompt_panel.visible = false

func _unhandled_input(event: InputEvent) -> void:
	if _transitioning or not (event is InputEventKey):
		return
	var ke := event as InputEventKey
	if not ke.pressed or ke.echo:
		return
	if is_open():
		if ke.keycode == KEY_ESCAPE:
			_close_fair_modal()
			get_viewport().set_input_as_handled()
		return
	if ke.keycode != KEY_E:
		return
	if _inside:
		match _near_inner:
			"exit":
				_exit_grotto()
				get_viewport().set_input_as_handled()
			"chest":
				_open_grotto_altar()
				get_viewport().set_input_as_handled()
			"vein":
				_mine_grotto_vein()
				get_viewport().set_input_as_handled()
		return
	if bool(player.get("in_interior")) or bool(player.get("sailing")):
		return
	if not _near_entry.is_empty():
		_enter_grotto(_near_entry)
		get_viewport().set_input_as_handled()
	elif _near_fair:
		_open_fair_modal()
		get_viewport().set_input_as_handled()

# --- Entrada, Interior 3D e Recompensas das Grutas ---------------------------

func _is_grotto_opened(gid: String) -> bool:
	return profile != null and profile.opened_secrets.has("grotto:" + gid)

func _spawn_grotto_mouth(e: Dictionary) -> Node3D:
	var root := Node3D.new()
	root.name = "Boca_" + String(e["id"])
	root.position = e["world_pos"] as Vector3
	var acc: Color = e["accent"] as Color

	var glow := StandardMaterial3D.new()
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glow.albedo_color = Color(acc.r, acc.g, acc.b, 0.38)
	glow.emission_enabled = true; glow.emission = acc; glow.emission_energy_multiplier = 2.6

	# Arco natural de rochas reais + trepadeiras, samambaias e cristais brilhantes ocultos na neblina!
	WorldPresets.spawn_nature(root, "Rock_Medium_1", Vector3(-2.3, 0.0, 0.0), 0.3, 1.55)
	WorldPresets.spawn_nature(root, "Rock_Medium_2", Vector3(2.3, 0.0, 0.0), 1.9, 1.55)
	WorldPresets.spawn_nature(root, "Rock_Medium_3", Vector3(0.0, 3.1, -0.2), 0.8, 1.45)
	WorldPresets.spawn_kit(root, "Prop_Vine1", Vector3(-1.2, 3.3, 0.95), 0.0, Vector3(1.1, 1.1, 1.1), false)
	WorldPresets.spawn_kit(root, "Prop_Vine2", Vector3(1.2, 3.2, 0.95), 0.0, Vector3(1.1, 1.1, 1.1), false)
	WorldPresets.spawn_nature(root, "Fern_1", Vector3(-3.0, 0.0, 1.2), 0.4, 1.35)
	WorldPresets.spawn_nature(root, "Fern_1", Vector3(3.0, 0.0, 1.1), 2.2, 1.30)
	WorldPresets.spawn_nature(root, "Mushroom_Common", Vector3(-2.1, 0.0, 1.6), 0.9, 1.25)
	_add_box(root, Vector3(0.0, 1.9, 0.0), Vector3(3.1, 3.4, 0.22), glow, false)

	for cx in [-2.6, 2.6]:
		var cr := _add_cyl(root, Vector3(cx, 0.95, 0.7), 0.06, 0.30, 1.7, glow, false)
		cr.rotation.z = -0.22 * signf(cx)

	var lt := OmniLight3D.new()
	lt.light_color = acc; lt.light_energy = 2.6; lt.omni_range = 18.0
	lt.shadow_enabled = false; lt.position = Vector3(0.0, 2.5, 1.2)
	root.add_child(lt)

	var lbl := Label3D.new()
	lbl.text = "🌊 Gruta Secreta\n%s [E]" % String(e["nome"])
	lbl.pixel_size = 0.0085; lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.modulate = acc.lightened(0.22); lbl.outline_size = 6
	lbl.position = Vector3(0.0, 4.9, 0.0); lbl.visibility_range_end = 42.0
	root.add_child(lbl)

	add_child(root)
	return root

func _enter_grotto(def: Dictionary) -> void:
	if _transitioning or player == null:
		return
	_transitioning = true
	if bool(player.get("mounted")) and player.has_method("toggle_mount"):
		player.call("toggle_mount")
	_return_pos = player.global_position
	_current_grotto = def.duplicate()
	_vein_mined = false
	if _prompt_panel != null:
		_prompt_panel.visible = false

	_fade_rect.visible = true
	_fade_rect.color.a = 0.0
	var tw := create_tween()
	tw.tween_property(_fade_rect, "color:a", 0.98, 0.24)
	tw.tween_callback(func() -> void:
		_build_grotto_interior(_current_grotto)
		_inside = true
		player.set("in_interior", true)
		player.global_position = _exit_pos + Vector3(0.0, 0.55, -2.4)
		if player is CharacterBody3D:
			(player as CharacterBody3D).velocity = Vector3.ZERO
	)
	tw.tween_interval(0.10)
	tw.tween_property(_fade_rect, "color:a", 0.0, 0.28)
	tw.tween_callback(func() -> void:
		_fade_rect.visible = false
		_transitioning = false
		status_message.emit("🌊 Você descobriu a %s atrás da %s!" % [
			String(_current_grotto["nome"]), String(_current_grotto["waterfall_nome"])])
	)

func _exit_grotto() -> void:
	if _transitioning or not _inside or player == null:
		return
	_transitioning = true
	if _prompt_panel != null:
		_prompt_panel.visible = false
	_fade_rect.visible = true
	_fade_rect.color.a = 0.0
	var tw := create_tween()
	tw.tween_property(_fade_rect, "color:a", 0.98, 0.22)
	tw.tween_callback(func() -> void:
		if chunk_manager != null and chunk_manager.has_method("ensure_chunk_loaded"):
			chunk_manager.ensure_chunk_loaded(_return_pos.x, _return_pos.z)
		force_exit_grotto()
		var gh := world_map.get_height(_return_pos.x, _return_pos.z) if world_map != null else _return_pos.y
		player.global_position = Vector3(_return_pos.x, maxf(_return_pos.y, gh + 0.9), _return_pos.z)
		if player is CharacterBody3D:
			(player as CharacterBody3D).velocity = Vector3.ZERO
	)
	tw.tween_interval(0.08)
	tw.tween_property(_fade_rect, "color:a", 0.0, 0.26)
	tw.tween_callback(func() -> void:
		_fade_rect.visible = false
		_transitioning = false
		status_message.emit("Você atravessou a cortina d'água de volta ao continente.")
	)

func _build_grotto_interior(def: Dictionary) -> void:
	if _interior_root != null and is_instance_valid(_interior_root):
		_interior_root.queue_free()
	_interior_root = Node3D.new()
	_interior_root.name = "GrottoInterior"
	_interior_root.position = POCKET_ORIGIN
	add_child(_interior_root)

	var acc: Color = def["accent"] as Color
	var wall_m := _make_mat(def["wall_col"] as Color, 0.94)
	var floor_m := _make_mat(def["floor_col"] as Color, 0.90)
	var gold_m := _make_mat(Color("#dca83a"), 0.35, 0.72)
	var cry_m := StandardMaterial3D.new()
	cry_m.albedo_color = acc.lightened(0.20)
	cry_m.emission_enabled = true; cry_m.emission = acc; cry_m.emission_energy_multiplier = 3.0
	cry_m.roughness = 0.18

	if ResourceLoader.exists(ROCK_TEX):
		var tex := ResourceLoader.load(ROCK_TEX) as Texture2D
		if tex != null:
			wall_m.albedo_texture = tex
			wall_m.uv1_triplanar = true
			wall_m.uv1_scale = Vector3(0.24, 0.24, 0.24)

	var rw := 16.0; var rd := 20.0; var rh := 7.0
	var hw := rw * 0.5; var hd := rd * 0.5
	_add_box(_interior_root, Vector3(0.0, -0.3, 0.0), Vector3(rw + 1.0, 0.6, rd + 1.0), floor_m, true)
	_add_box(_interior_root, Vector3(0.0, rh + 0.3, 0.0), Vector3(rw + 1.0, 0.6, rd + 1.0), wall_m, true)
	_add_box(_interior_root, Vector3(0.0, rh * 0.5, -hd), Vector3(rw + 1.0, rh, 0.8), wall_m, true)
	_add_box(_interior_root, Vector3(0.0, rh * 0.5, hd), Vector3(rw + 1.0, rh, 0.8), wall_m, true)
	_add_box(_interior_root, Vector3(-hw, rh * 0.5, 0.0), Vector3(0.8, rh, rd + 1.0), wall_m, true)
	_add_box(_interior_root, Vector3(hw, rh * 0.5, 0.0), Vector3(0.8, rh, rd + 1.0), wall_m, true)

	# Estalactites de pedra + cachos de cristais luminosos nas laterais
	for i in 6:
		var pz := -6.8 + float(i) * 2.7
		var sx := -hw + 1.2 if i % 2 == 0 else hw - 1.2
		_add_cyl(_interior_root, Vector3(sx * 0.72, rh - 1.1, pz), 0.55, 0.08, 2.3, wall_m, false)
		var cr := _add_cyl(_interior_root, Vector3(sx, 1.3, pz), 0.08, 0.38, 2.6, cry_m, false)
		cr.rotation.z = 0.22 * signf(sx)

	# Cortina de cachoeira animada na saída (+Z)!
	_exit_pos = POCKET_ORIGIN + Vector3(0.0, 0.0, hd - 1.1)
	var wf_mi := MeshInstance3D.new()
	var qm := QuadMesh.new(); qm.size = Vector2(4.4, 5.2)
	wf_mi.mesh = qm
	var wf_mat := ShaderMaterial.new()
	wf_mat.shader = WATERFALL_SHADER
	wf_mi.material_override = wf_mat
	wf_mi.position = Vector3(0.0, 2.6, hd - 0.55)
	wf_mi.rotation.y = PI
	_interior_root.add_child(wf_mi)

	var exit_lbl := Label3D.new()
	exit_lbl.text = "🚪 Cortina da Cachoeira — Sair [E]"
	exit_lbl.pixel_size = 0.0085; exit_lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	exit_lbl.modulate = Color(0.82, 0.96, 1.0); exit_lbl.outline_size = 6
	exit_lbl.position = Vector3(0.0, 4.4, hd - 1.2)
	_interior_root.add_child(exit_lbl)

	# Altar / Baú Secreto no fundo da caverna (-Z)
	var chest_local := Vector3(0.0, 0.0, -hd + 3.2)
	_chest_pos = POCKET_ORIGIN + chest_local
	_add_cyl(_interior_root, chest_local + Vector3(0.0, 0.35, 0.0), 2.1, 2.4, 0.70, wall_m, true)
	_add_box(_interior_root, chest_local + Vector3(0.0, 1.12, 0.0), Vector3(1.5, 0.85, 0.95), gold_m, true)
	var clbl := Label3D.new()
	clbl.text = "💎 Altar Secreto [E]"
	clbl.pixel_size = 0.0085; clbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	clbl.modulate = Color(1.0, 0.92, 0.44); clbl.outline_size = 6
	clbl.position = chest_local + Vector3(0.0, 2.45, 0.0)
	_interior_root.add_child(clbl)

	# Veio de Cristais Subterrâneos minerável à direita
	var vein_local := Vector3(hw - 2.3, 0.0, -1.5)
	_vein_pos = POCKET_ORIGIN + vein_local
	_add_cyl(_interior_root, vein_local + Vector3(0.0, 0.85, 0.0), 0.12, 0.55, 1.8, cry_m, true)
	var vlbl := Label3D.new()
	vlbl.text = "⛏ Cristais Subterrâneos [E]"
	vlbl.pixel_size = 0.0078; vlbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	vlbl.modulate = acc.lightened(0.25); vlbl.outline_size = 6
	vlbl.position = vein_local + Vector3(0.0, 2.15, 0.0)
	_interior_root.add_child(vlbl)

	# Iluminação ambiente mística da gruta
	for lz in [-5.0, 2.5]:
		var lt := OmniLight3D.new()
		lt.light_color = acc.lerp(Color.WHITE, 0.25)
		lt.light_energy = 3.2; lt.omni_range = 20.0; lt.shadow_enabled = false
		lt.position = Vector3(0.0, 4.8, lz)
		_interior_root.add_child(lt)

func _open_grotto_altar() -> void:
	if profile == null:
		return
	var gid := String(_current_grotto.get("id", ""))
	if _is_grotto_opened(gid):
		status_message.emit("Você já recolheu a relíquia desta gruta secreta!")
		return
	profile.opened_secrets.append("grotto:" + gid)
	var g := int(_current_grotto.get("gold", 340))
	var xp := int(_current_grotto.get("xp", 220))
	var mat_id := String(_current_grotto.get("mat", "ferro"))
	var mat_q := int(_current_grotto.get("mat_qty", 5))
	var cry_q := int(_current_grotto.get("cristal", 3))
	profile.add_gold(g)
	profile.add_xp(xp)
	profile.add_material(mat_id, mat_q)
	profile.add_material("cristal", cry_q)
	var drop_txt := ""
	var reward := RewardService.grant("evento", profile, _rng)
	var granted: Array = reward.get("concedidos", [])
	if not granted.is_empty():
		var item_id := String((granted[0] as Dictionary).get("item", ""))
		var idef := ItemCatalog.definition(item_id)
		drop_txt = " · Relíquia: " + (idef.nome if idef != null else item_id)
	get_tree().call_group("reputation_sys", "grant_reputation", String(_current_grotto.get("raca", &"humano")), 100, "Gruta Secreta")
	profile_changed.emit()
	SpellVFX.sparkle_burst(self, _chest_pos + Vector3(0.0, 1.4, 0.0), Color(1.0, 0.90, 0.36), 28, "star")
	status_message.emit("💎 Gruta Secreta saqueada! +%d Ouro · +%d XP · +%d %s · +%d Cristal%s" % [
		g, xp, mat_q, mat_id.capitalize(), cry_q, drop_txt])

func _mine_grotto_vein() -> void:
	if _vein_mined or profile == null:
		return
	_vein_mined = true
	profile.add_material("cristal", 2)
	profile.add_material("pedra", 2)
	profile.add_xp(55)
	profile_changed.emit()
	SpellVFX.sparkle_burst(self, _vein_pos + Vector3(0.0, 1.0, 0.0), _current_grotto.get("accent", Color.CYAN) as Color, 18, "spark")
	status_message.emit("⛏ Extraiu +2 Cristal Arcano e +2 Pedra da gruta! (+55 XP)")

# --- Feira Noturna das Lanternas (Itinerante à Noite!) -----------------------

func _sync_night_fair() -> void:
	var want_fair := WorldAtmosphere.global_night_factor >= 0.40
	if want_fair == _fair_active:
		return
	_fair_active = want_fair
	if _fair_active:
		_fair_spot_idx = (_fair_spot_idx + 1) % NIGHT_FAIR_SPOTS.size()
		var spot: Dictionary = NIGHT_FAIR_SPOTS[_fair_spot_idx]
		var fp2: Vector2 = spot["pos"] as Vector2
		var gh := world_map.get_height(fp2.x, fp2.y) if world_map != null else 10.0
		_fair_pos3 = Vector3(fp2.x, gh, fp2.y)
		night_fair_updated.emit(true, fp2, String(spot["nome"]))
		status_message.emit("🏮 A %s abriu suas lanternas nesta noite! Veja no Mapa [M]." % String(spot["nome"]))
	else:
		_close_fair_modal()
		_despawn_night_fair_visual()
		night_fair_updated.emit(false, Vector2.ZERO, "")

func _despawn_night_fair_visual() -> void:
	_fair_lanterns.clear()
	if _fair_root != null and is_instance_valid(_fair_root):
		_fair_root.queue_free()
		_fair_root = null

func _spawn_night_fair(spot: Dictionary) -> void:
	_despawn_night_fair_visual()
	var fp2: Vector2 = spot["pos"] as Vector2
	var gh := world_map.get_height(fp2.x, fp2.y)
	_fair_pos3 = Vector3(fp2.x, gh, fp2.y)

	_fair_root = Node3D.new()
	_fair_root.name = "FeiraNoturnaLanternas"
	_fair_root.position = _fair_pos3
	add_child(_fair_root)

	var wood := WorldPBR.make("wood", Color("#6a462a"), 0.88, 0.0, 0.34)
	var cloth_a := _make_mat(Color("#8c224e"), 0.82)
	var cloth_b := _make_mat(Color("#2a4a82"), 0.82)
	var lan_gold := StandardMaterial3D.new()
	lan_gold.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	lan_gold.albedo_color = Color(1.0, 0.84, 0.36)
	lan_gold.emission_enabled = true; lan_gold.emission = Color(1.0, 0.72, 0.24); lan_gold.emission_energy_multiplier = 3.6
	var lan_mag := StandardMaterial3D.new()
	lan_mag.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	lan_mag.albedo_color = Color(1.0, 0.44, 0.78)
	lan_mag.emission_enabled = true; lan_mag.emission = Color(1.0, 0.36, 0.72); lan_mag.emission_energy_multiplier = 3.4

	# Bazar Noturno real com carroça, telhados de madeira, caixotes, cercas ornamentais e Mercador animado!
	var fp: Array = []
	HouseFactory.place(fp, "Roof_Wooden_2x1_L", Vector3(-1.4, 2.75, 0.0), 0.0)
	HouseFactory.place(fp, "Roof_Wooden_2x1_Middle", Vector3(0.0, 2.75, 0.0), 0.0)
	HouseFactory.place(fp, "Roof_Wooden_2x1_R", Vector3(1.4, 2.75, 0.0), 0.0)
	HouseFactory.place(fp, "Prop_Wagon", Vector3(5.2, 0.0, -1.6), -0.65)
	HouseFactory.place(fp, "Prop_Crate", Vector3(-2.8, 0.0, 1.1), 0.3)
	HouseFactory.place(fp, "Prop_Crate", Vector3(2.8, 0.0, 0.9), -0.4)
	HouseFactory.place(fp, "Prop_Crate", Vector3(-4.6, 0.0, -1.2), 0.5)
	HouseFactory.place(fp, "Prop_MetalFence_Ornament", Vector3(-4.4, 0.0, 2.8), 0.4)
	HouseFactory.place(fp, "Prop_MetalFence_Ornament", Vector3(4.4, 0.0, 2.8), -0.4)
	WorldPresets.spawn_kit_batch(_fair_root, fp, null, false, 260.0)
	WorldPresets.spawn_nature(_fair_root, "RockPath_Round_Wide", Vector3(0.0, 0.03, 1.4), 0.0, 1.8)
	WorldPresets.spawn_nature(_fair_root, "Flower_4_Group", Vector3(-3.6, 0.0, 2.6), 0.7, 1.15)
	WorldPresets.spawn_nature(_fair_root, "Mushroom_Common", Vector3(3.6, 0.0, 2.4), 1.6, 1.2)

	# Pilares + toldo colorido + balcão de exposição + Mercadora Noturna animada!
	for sx in [-2.1, 2.1]:
		for sz in [-1.5, 1.5]:
			_add_box(_fair_root, Vector3(sx, 1.45, sz), Vector3(0.18, 2.9, 0.18), wood, true)
	_add_box(_fair_root, Vector3(0.0, 2.86, 0.0), Vector3(4.5, 0.14, 3.2), cloth_a, false)
	_add_box(_fair_root, Vector3(0.0, 0.55, 1.25), Vector3(3.6, 1.1, 0.75), wood, true)
	_add_box(_fair_root, Vector3(-5.2, 2.4, -1.2), Vector3(2.8, 0.16, 2.4), cloth_b, false)
	for lx in [-6.4, -4.0]:
		_add_box(_fair_root, Vector3(lx, 1.2, -1.2), Vector3(0.16, 2.4, 0.16), wood, false)
	WorldPresets.spawn_npc(_fair_root, "sombrio", "feminino", Vector3(0.0, 0.0, 0.25), 0.0, "UAL1/Idle_Talking", "varinha", 1.0, 0.6)

	# 10 Lanternas Flutuantes mágicas girando suavemente acima da feira!
	for i in 10:
		var a := TAU * float(i) / 10.0
		var r := 4.4 + float(i % 2) * 1.8
		var ly := 3.4 + float(i % 3) * 0.85
		var lm := _add_cyl(_fair_root, Vector3(cos(a) * r, ly, sin(a) * r), 0.24, 0.24, 0.48,
			lan_gold if i % 2 == 0 else lan_mag, false)
		lm.set_meta("base_y", ly)
		_fair_lanterns.append(lm)

	var lt := OmniLight3D.new()
	lt.light_color = Color(1.0, 0.76, 0.42); lt.light_energy = 4.2; lt.omni_range = 32.0
	lt.shadow_enabled = false; lt.position = Vector3(0.0, 4.2, 0.0)
	_fair_root.add_child(lt)

	var lbl := Label3D.new()
	lbl.text = "🏮 %s\n[E] Negociar Relíquias Noturnas" % String(spot["nome"])
	lbl.pixel_size = 0.0095; lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.modulate = Color(1.0, 0.86, 0.48); lbl.outline_size = 6
	lbl.position = Vector3(0.0, 4.8, 0.0); lbl.visibility_range_end = 75.0
	_fair_root.add_child(lbl)

func _open_fair_modal() -> void:
	_was_captured = Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if _prompt_panel != null:
		_prompt_panel.visible = false
	_refresh_fair_modal()
	_fair_modal.visible = true

func _close_fair_modal() -> void:
	if _fair_modal != null and _fair_modal.visible:
		_fair_modal.visible = false
		if _was_captured:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _refresh_fair_modal() -> void:
	if _fair_body == null or profile == null:
		return
	for c in _fair_body.get_children():
		c.queue_free()

	_fair_body.add_child(AETHRA_THEME.label("🏮 FEIRA NOTURNA DAS LANTERNAS", 19, Color(1.0, 0.84, 0.44)))
	_fair_body.add_child(AETHRA_THEME.dim("Seu Ouro: %d  ·  Ofertas místicas disponíveis apenas durante a noite!" % profile.gold, 12))
	_fair_body.add_child(AETHRA_THEME.divider())

	_fair_body.add_child(_make_btn("💎 Comprar +3 Cristal Arcano (110 Ouro)", Color(0.46, 0.92, 1.0),
		_buy_fair_offer.bind("cristal"), profile.gold < 110))
	_fair_body.add_child(_make_btn("🧪 Pacote Alquímico (+2 Vida +2 Mana · 95 Ouro)", Color(0.48, 0.98, 0.64),
		_buy_fair_offer.bind("pocoes"), profile.gold < 95))
	_fair_body.add_child(_make_btn("🎁 Caixa Misteriosa Noturna (Relíquia Épica/Lendária · 280 Ouro)", Color(1.0, 0.82, 0.36),
		_buy_fair_offer.bind("reliquia"), profile.gold < 280))
	_fair_body.add_child(AETHRA_THEME.divider())
	_fair_body.add_child(_make_btn("🌌 Invocar Grande Aurora Boreal no Céu (Grátis)", Color(0.36, 1.0, 0.76),
		_invoke_sky.bind(&"aurora"), false))
	_fair_body.add_child(_make_btn("🩸 Invocar Lua de Sangue — 2× Ouro & XP nos Monstros (50 Ouro)", Color(1.0, 0.34, 0.34),
		_invoke_sky.bind(&"lua_sangue"), profile.gold < 50))
	_fair_body.add_child(_make_btn("Fechar (ESC)", Color(0.84, 0.72, 0.68), _close_fair_modal, false))

func _buy_fair_offer(kind: String) -> void:
	if profile == null:
		return
	match kind:
		"cristal":
			if profile.spend_gold(110):
				profile.add_material("cristal", 3)
				status_message.emit("🏮 Comprou +3 Cristal Arcano na Feira Noturna!")
		"pocoes":
			if profile.spend_gold(95):
				profile.add_potion("vida", 2)
				profile.add_potion("mana", 2)
				status_message.emit("🏮 Comprou +2 Poções de Vida e +2 Poções de Mana!")
		"reliquia":
			if profile.spend_gold(280):
				var reward := RewardService.grant("sub_chefe", profile, _rng)
				var granted: Array = reward.get("concedidos", [])
				var nm := "Relíquia Rara"
				if not granted.is_empty():
					var iid := String((granted[0] as Dictionary).get("item", ""))
					var idef := ItemCatalog.definition(iid)
					nm = idef.nome if idef != null else iid
				status_message.emit("🎁 Caixa Noturna aberta! Você ganhou: %s!" % nm)
	profile_changed.emit()
	_refresh_fair_modal()

func _invoke_sky(phenom_id: StringName) -> void:
	if phenom_id == &"lua_sangue":
		if not profile.spend_gold(50):
			return
		profile_changed.emit()
	if atmosphere != null and atmosphere.has_method("set_sky_phenomenon"):
		atmosphere.call("set_sky_phenomenon", phenom_id, true)
	_close_fair_modal()

# --- UI & Primitivas 3D ------------------------------------------------------

func _build_ui() -> void:
	_ui_layer = CanvasLayer.new()
	_ui_layer.layer = 13
	add_child(_ui_layer)

	_prompt_panel = PanelContainer.new()
	_prompt_panel.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_prompt_panel.offset_left = -250; _prompt_panel.offset_right = 250
	_prompt_panel.offset_top = -214; _prompt_panel.offset_bottom = -182
	_prompt_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_prompt_panel.add_theme_stylebox_override("panel",
		AETHRA_THEME.panel_box(AETHRA_THEME.BG_PANEL, Color(0.42, 0.94, 0.92), 10, 2))
	_prompt_panel.visible = false
	_ui_layer.add_child(_prompt_panel)

	_prompt_label = AETHRA_THEME.label("", 13, Color(0.92, 0.98, 1.0))
	_prompt_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_prompt_panel.add_child(_prompt_label)

	_fade_rect = ColorRect.new()
	_fade_rect.color = Color(0.0, 0.0, 0.0, 0.0)
	_fade_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fade_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fade_rect.visible = false
	_ui_layer.add_child(_fade_rect)

	_fair_modal = Control.new()
	_fair_modal.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fair_modal.mouse_filter = Control.MOUSE_FILTER_STOP
	_fair_modal.visible = false
	_ui_layer.add_child(_fair_modal)

	var bg := ColorRect.new()
	bg.color = Color(0.01, 0.015, 0.03, 0.72)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_STOP
	_fair_modal.add_child(bg)

	var ctr := CenterContainer.new()
	ctr.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fair_modal.add_child(ctr)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(540, 0)
	panel.add_theme_stylebox_override("panel",
		AETHRA_THEME.panel_box(AETHRA_THEME.BG_PANEL, Color(1.0, 0.78, 0.36), 14, 2))
	ctr.add_child(panel)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 18)
	margin.add_theme_constant_override("margin_right", 18)
	margin.add_theme_constant_override("margin_top", 14)
	margin.add_theme_constant_override("margin_bottom", 14)
	panel.add_child(margin)

	_fair_body = VBoxContainer.new()
	_fair_body.add_theme_constant_override("separation", 8)
	margin.add_child(_fair_body)

func _make_btn(txt: String, col: Color, cb: Callable, disabled: bool) -> Button:
	var b := Button.new()
	b.text = txt
	b.disabled = disabled
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.add_theme_font_size_override("font_size", 12)
	b.add_theme_color_override("font_color", col if not disabled else Color(0.48, 0.52, 0.58))
	b.add_theme_color_override("font_hover_color", Color.WHITE)
	b.add_theme_stylebox_override("normal", AETHRA_THEME.button_box(AETHRA_THEME.BG_SLOT, Color(col, 0.45), 8))
	b.add_theme_stylebox_override("hover", AETHRA_THEME.button_box(AETHRA_THEME.BG_SLOT_HOVER, col, 8))
	b.pressed.connect(cb)
	return b

func _make_mat(col: Color, rough: float = 0.88, metal: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col; m.roughness = rough; m.metallic = metal
	return m

func _add_box(parent: Node3D, pos: Vector3, size: Vector3, mat: Material, solid: bool) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new(); bm.size = size
	mi.mesh = bm; mi.material_override = mat; mi.position = pos
	mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	parent.add_child(mi)
	if solid:
		var sb := StaticBody3D.new(); sb.position = pos
		var cs := CollisionShape3D.new()
		var sh := BoxShape3D.new(); sh.size = size
		cs.shape = sh; sb.add_child(cs); parent.add_child(sb)
	return mi

func _add_cyl(parent: Node3D, pos: Vector3, rt: float, rb: float, h: float, mat: Material, solid: bool) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new(); cm.top_radius = rt; cm.bottom_radius = rb; cm.height = h; cm.radial_segments = 8
	mi.mesh = cm; mi.material_override = mat; mi.position = pos
	mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	parent.add_child(mi)
	if solid:
		var sb := StaticBody3D.new(); sb.position = pos
		var cs := CollisionShape3D.new()
		var sh := CylinderShape3D.new(); sh.radius = maxf(rt, rb); sh.height = h
		cs.shape = sh; sb.add_child(cs); parent.add_child(sb)
	return mi
