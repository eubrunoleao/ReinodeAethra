class_name WorldCapitalsLife
extends Node3D
## Item 9 — Melhorias Visuais e Vida nas 6 Capitais de Aethra:
## - Estátua Colossal exclusiva de cada raça no eixo norte da praça de cada capital:
##   • Asmeridios (Humano): Cavaleiro Fundador & Espada Dourada
##   • Elysiania (Elfo): Santuário do Cristal Lunar & Ramos de Prata
##   • Eldros (Anão): Bigorna & Martelo Rúnico Titânico
##   • Oritio (Orc): Totem Ancestral de Presas & Machado de Guerra
##   • Samodyr (Sombrio): Obelisco Flutuante do Eclipse Eterno
##   • Forte de Ragnar (Dracônico): Monumento do Dragão de Obsidiana em Chamas
## - Praça Central viva com Chafariz/Braseiro Monumental e Músico/Bardo interativo [E]:
##   ouvir balada (restaura Mana/Postura), lore da capital ou iniciar Show de Fogos 3D!
## - Anel de lanternas e brilho quente noturno (grupo "night_light") + Festivais Noturnos
##   com fogos de artifício coloridos subindo e explodindo no céu sobre a capital!

signal status_message(text: String)

const AETHRA_THEME := preload("res://world/ui/aethra_theme.gd")
const SpellVFX := preload("res://world/vfx/spell_vfx.gd")

const LOAD_DIST := 340.0
const UNLOAD_DIST := 440.0

const CAPITAL_THEMES := {
	&"humano": {
		"statue": "Estátua do Rei Fundador",
		"bard": "Bardo Alaric",
		"accent": Color(1.0, 0.86, 0.36),
		"stone": Color("#948c7c"),
		"water": true,
		"ballad": "♫ \"Sobre os campos dourados de Asmeridios, a lâmina do fundador vigia a aurora!\" ♫",
		"lore": "A Estátua do Rei Fundador marca a aliança que ergueu Asmeridios e uniu as estradas reais.",
	},
	&"elfo": {
		"statue": "Santuário do Cristal de Yggdrasil",
		"bard": "Menestrel Sylva",
		"accent": Color(0.38, 0.98, 0.76),
		"stone": Color("#cdd8d0"),
		"water": true,
		"ballad": "♫ \"Sob a copa eterna de Elysiania, o cristal lunar canta aos ventos da floresta!\" ♫",
		"lore": "O Cristal de Yggdrasil preserva a luz das primeiras luas desde a fundação de Elysiania.",
	},
	&"anao": {
		"statue": "Grande Bigorna Rúnica de Eldros",
		"bard": "Trovador Durin",
		"accent": Color(0.54, 0.86, 1.0),
		"stone": Color("#646d7a"),
		"water": false,
		"ballad": "♫ \"Bate o martelo na serra nevada, aço e runa em chama sagrada!\" ♫",
		"lore": "Dizem que a Grande Bigorna de Eldros foi forjada no coração do Monte antes da primeira era.",
	},
	&"orc": {
		"statue": "Totem Ancestral das Presas",
		"bard": "Tamborileiro Grom",
		"accent": Color(0.62, 0.96, 0.40),
		"stone": Color("#5c5244"),
		"water": false,
		"ballad": "♫ \"Rufam os tambores do brejo profundo — honra aos bravos de Oritio!\" ♫",
		"lore": "As presas colossais do totem celebram os caçadores que domaram as feras do pântano.",
	},
	&"sombrio": {
		"statue": "Obelisco do Eclipse Eterno",
		"bard": "Cantora Vespera",
		"accent": Color(0.80, 0.46, 1.0),
		"stone": Color("#383146"),
		"water": true,
		"ballad": "♫ \"Entre véu e prata dança o luar, nenhum segredo em Samodyr há de calar!\" ♫",
		"lore": "O Obelisco levita sobre Samodyr desde o primeiro eclipse que banhou a floresta sombria.",
	},
	&"draconiano": {
		"statue": "Monumento do Dragão de Obsidiana",
		"bard": "Skald Ignis",
		"accent": Color(1.0, 0.46, 0.16),
		"stone": Color("#34282a"),
		"water": false,
		"ballad": "♫ \"Das cinzas do Vulcão de Ragnar ergue-se o fogo que nunca se apaga!\" ♫",
		"lore": "Esculpido em obsidiana pura, o monumento reverencia a chama primordial dos dragões antigos.",
	},
}

const FIREWORK_COLORS := [
	Color(1.0, 0.86, 0.28),
	Color(0.34, 0.96, 1.0),
	Color(1.0, 0.36, 0.62),
	Color(0.46, 1.0, 0.56),
	Color(0.84, 0.48, 1.0),
	Color(1.0, 0.54, 0.18),
]

var world_map: WorldMap
var player: Node3D
var fighter: Fighter

var _capitals: Array[Dictionary] = []
var _near_cap: Dictionary = {}
var _active_cap: Dictionary = {}
var _check_timer: float = 0.0
var _anim_t: float = 0.0
var _was_captured: bool = false
var _rng := RandomNumberGenerator.new()

# Fogos de Artifício 3D ativos
var _festival_center: Vector3 = Vector3.ZERO
var _festival_time: float = 0.0
var _rocket_cd: float = 0.0
var _auto_firework_cd: float = 14.0
var _rockets: Array[Dictionary] = []

var _ui_layer: CanvasLayer
var _prompt_panel: PanelContainer
var _prompt_label: Label
var _modal_root: Control
var _modal_body: VBoxContainer

func setup(p_map: WorldMap, p_player: Node3D, p_fighter: Fighter) -> void:
	world_map = p_map
	player = p_player
	fighter = p_fighter
	_rng.randomize()
	add_to_group("modal_ui")

	_capitals.clear()
	for s in SettlementData.settlements():
		if String(s["tipo"]) != "capital":
			continue
		var d := s.duplicate()
		d["node"] = null
		d["bard_pivot"] = null
		d["float_prop"] = null
		d["notes_pivot"] = null
		d["bard_pos2"] = (d["pos"] as Vector2) + Vector2(-12.5, 11.5)
		_capitals.append(d)

	_build_ui()

func is_open() -> bool:
	return _modal_root != null and _modal_root.visible

func _any_other_modal_open() -> bool:
	for node in get_tree().get_nodes_in_group("modal_ui"):
		if node != self and node.has_method("is_open") and bool(node.call("is_open")):
			return true
	return false

func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey) or player == null:
		return
	var ke := event as InputEventKey
	if not ke.pressed or ke.echo:
		return
	if is_open():
		if ke.keycode == KEY_ESCAPE:
			_close_modal()
			get_viewport().set_input_as_handled()
		return
	if ke.keycode == KEY_E and not _near_cap.is_empty():
		if not bool(player.get("in_interior")) and not bool(player.get("sailing")) and not _any_other_modal_open():
			_open_bard_modal(_near_cap)
			get_viewport().set_input_as_handled()

func _process(delta: float) -> void:
	if player == null or world_map == null:
		return
	_anim_t += delta

	# Animação suave dos bardos, notas musicais e cristais/obeliscos das estátuas
	for c in _capitals:
		var bp = c.get("bard_pivot")
		if bp != null and is_instance_valid(bp):
			(bp as Node3D).rotation.z = sin(_anim_t * 3.2) * 0.06
		var np = c.get("notes_pivot")
		if np != null and is_instance_valid(np):
			(np as Node3D).rotation.y += delta * 1.4
			(np as Node3D).position.y = 2.45 + sin(_anim_t * 2.8) * 0.18
		var fp = c.get("float_prop")
		if fp != null and is_instance_valid(fp):
			var base_y := float((fp as Node3D).get_meta("base_y", 6.5))
			(fp as Node3D).position.y = base_y + sin(_anim_t * 2.1) * 0.42
			(fp as Node3D).rotation.y += delta * 0.65

	# Atualiza fogos de artifício ativos!
	_update_fireworks(delta)

	_check_timer += delta
	if _check_timer < 0.25:
		return
	_check_timer = 0.0

	if bool(player.get("in_interior")) or is_open():
		_near_cap = {}
		if _prompt_panel != null:
			_prompt_panel.visible = false
		return

	var p := player.global_position
	var p2 := Vector2(p.x, p.z)
	var is_night := WorldAtmosphere.global_night_factor >= 0.45

	var best_c: Dictionary = {}
	var best_d := 5.8
	for c in _capitals:
		var cp: Vector2 = c["pos"] as Vector2
		var d2 := p2.distance_to(cp)
		var nd = c["node"]
		if nd == null and d2 <= LOAD_DIST:
			_spawn_capital_enhancements(c)
		elif nd != null and d2 >= UNLOAD_DIST:
			if is_instance_valid(nd):
				(nd as Node).queue_free()
			c["node"] = null
			c["bard_pivot"] = null
			c["float_prop"] = null
			c["notes_pivot"] = null

		# Festival noturno automático ocasional enquanto o jogador visita uma capital à noite!
		if is_night and d2 <= 110.0 and _festival_time <= 0.0:
			_auto_firework_cd -= 0.25
			if _auto_firework_cd <= 0.0:
				_auto_firework_cd = _rng.randf_range(38.0, 62.0)
				var gh := world_map.get_height(cp.x, cp.y)
				_launch_rocket(Vector3(cp.x, gh, cp.y))

		var bpos2: Vector2 = c["bard_pos2"] as Vector2
		var bd := p2.distance_to(bpos2)
		if bd < best_d:
			best_d = bd
			best_c = c

	_near_cap = best_c
	if _prompt_panel != null:
		if not _near_cap.is_empty():
			var th := _theme_of(_near_cap)
			_prompt_panel.visible = true
			_prompt_label.text = "[E] 🎵 Falar com %s (Música & Fogos de Artifício)" % String(th["bard"])
		else:
			_prompt_panel.visible = false

func _theme_of(c: Dictionary) -> Dictionary:
	var raca: StringName = StringName(c.get("raca", &"humano"))
	return CAPITAL_THEMES.get(raca, CAPITAL_THEMES[&"humano"]) as Dictionary

# --- Fogos de Artifício 3D ---------------------------------------------------

func start_fireworks_show(center: Vector3, duration: float = 16.0) -> void:
	_festival_center = center
	_festival_time = maxf(_festival_time, duration)
	_rocket_cd = 0.05

func _launch_rocket(center: Vector3) -> void:
	var ang := _rng.randf_range(0.0, TAU)
	var rad := _rng.randf_range(6.0, 28.0)
	var start_p := center + Vector3(cos(ang) * rad, 3.0, sin(ang) * rad)
	var peak_y := center.y + _rng.randf_range(26.0, 44.0)
	var col: Color = FIREWORK_COLORS[_rng.randi() % FIREWORK_COLORS.size()]

	var mesh := MeshInstance3D.new()
	var sm := SphereMesh.new(); sm.radius = 0.28; sm.height = 0.56
	mesh.mesh = sm
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = col.lightened(0.25)
	mat.emission_enabled = true; mat.emission = col; mat.emission_energy_multiplier = 4.5
	mesh.material_override = mat
	mesh.position = start_p
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mesh.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	add_child(mesh)

	_rockets.append({
		"node": mesh, "vel": Vector3(_rng.randf_range(-2.2, 2.2), _rng.randf_range(24.0, 32.0), _rng.randf_range(-2.2, 2.2)),
		"peak_y": peak_y, "color": col,
	})

func _update_fireworks(delta: float) -> void:
	if _festival_time > 0.0:
		_festival_time = maxf(_festival_time - delta, 0.0)
		_rocket_cd -= delta
		if _rocket_cd <= 0.0:
			_rocket_cd = _rng.randf_range(0.55, 1.15)
			_launch_rocket(_festival_center)

	for i in range(_rockets.size() - 1, -1, -1):
		var rk: Dictionary = _rockets[i]
		var nd = rk["node"]
		if nd == null or not is_instance_valid(nd):
			_rockets.remove_at(i)
			continue
		var m := nd as Node3D
		var vel: Vector3 = rk["vel"] as Vector3
		m.position += vel * delta
		if m.position.y >= float(rk["peak_y"]):
			var col: Color = rk["color"] as Color
			var burst_p := m.position
			m.queue_free()
			_rockets.remove_at(i)
			SpellVFX.sparkle_burst(self, burst_p, col, 32, "star")
			SpellVFX.sparkle_burst(self, burst_p + Vector3(0.0, 1.4, 0.0), Color.WHITE.lerp(col, 0.45), 18, "spark")
			_spawn_sky_flash(burst_p, col)

func _spawn_sky_flash(pos: Vector3, col: Color) -> void:
	var lt := OmniLight3D.new()
	lt.light_color = col; lt.light_energy = 7.5; lt.omni_range = 65.0
	lt.shadow_enabled = false; lt.position = pos
	add_child(lt)
	var tw := create_tween()
	tw.tween_property(lt, "light_energy", 0.0, 0.85)
	tw.tween_callback(lt.queue_free)

# --- Modal do Bardo da Praça -------------------------------------------------

func _open_bard_modal(c: Dictionary) -> void:
	_active_cap = c
	_was_captured = Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if _prompt_panel != null:
		_prompt_panel.visible = false
	_refresh_bard_modal()
	_modal_root.visible = true

func _close_modal() -> void:
	if _modal_root != null and _modal_root.visible:
		_modal_root.visible = false
		if _was_captured:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _refresh_bard_modal() -> void:
	if _modal_body == null or _active_cap.is_empty():
		return
	for ch in _modal_body.get_children():
		ch.queue_free()

	var th := _theme_of(_active_cap)
	var acc: Color = th["accent"] as Color
	_modal_body.add_child(AETHRA_THEME.label("🎵 %s — Praça de %s" % [String(th["bard"]), String(_active_cap["nome"])], 17, acc))
	_modal_body.add_child(AETHRA_THEME.dim("Monumento da Capital: %s" % String(th["statue"]), 12))
	_modal_body.add_child(AETHRA_THEME.divider())

	_modal_body.add_child(_make_btn("🎶 Ouvir Balada do Reino (Restaura 100% Mana e Postura)",
		acc, _bard_play_ballad, false))
	_modal_body.add_child(_make_btn("🎆 Iniciar Festival de Fogos de Artifício no Céu!",
		Color(1.0, 0.86, 0.36), _bard_start_fireworks, false))
	_modal_body.add_child(_make_btn("📖 Perguntar sobre o Monumento da Capital",
		Color(0.76, 0.90, 1.0), _bard_tell_lore, false))
	_modal_body.add_child(AETHRA_THEME.divider())
	_modal_body.add_child(_make_btn("Despedir-se (ESC)", Color(0.84, 0.70, 0.68), _close_modal, false))

func _bard_play_ballad() -> void:
	var th := _theme_of(_active_cap)
	if fighter != null:
		fighter.mana = fighter.max_mana
		fighter.posture = fighter.max_posture
		fighter.mana_changed.emit(fighter.mana, fighter.max_mana)
		fighter.posture_changed.emit(fighter.posture, fighter.max_posture)
	var bp2: Vector2 = _active_cap["bard_pos2"] as Vector2
	var gh := world_map.get_height(bp2.x, bp2.y)
	SpellVFX.sparkle_burst(self, Vector3(bp2.x, gh + 2.0, bp2.y), th["accent"] as Color, 22, "star")
	status_message.emit("%s  (Mana & Postura restauradas!)" % String(th["ballad"]))
	_close_modal()

func _bard_start_fireworks() -> void:
	var cp: Vector2 = _active_cap["pos"] as Vector2
	var gh := world_map.get_height(cp.x, cp.y)
	start_fireworks_show(Vector3(cp.x, gh, cp.y), 18.0)
	status_message.emit("🎆 Festival de Fogos de Artifício iniciado sobre %s! Olhe para o céu!" % String(_active_cap["nome"]))
	_close_modal()

func _bard_tell_lore() -> void:
	var th := _theme_of(_active_cap)
	status_message.emit("📖 %s: \"%s\"" % [String(th["bard"]), String(th["lore"])])
	_close_modal()

# --- Construtores 3D das 6 Capitais ------------------------------------------

func _spawn_capital_enhancements(c: Dictionary) -> void:
	var cp: Vector2 = c["pos"] as Vector2
	var gh := maxf(world_map.get_height(cp.x, cp.y), 2.0)
	var raca: StringName = StringName(c["raca"])
	var th := _theme_of(c)
	var acc: Color = th["accent"] as Color

	var root := Node3D.new()
	root.name = "VidaCapital_" + String(c["id"])
	root.position = Vector3(cp.x, gh, cp.y)
	add_child(root)

	var stone_m := WorldPBR.make("stone", (th["stone"] as Color).lightened(0.18), 0.86, 0.04, 0.20)
	var gold_m := WorldPBR.make("metal", Color("#ebb848"), 0.30, 0.82, 0.32)
	var dark_m := WorldPBR.make("metal", Color("#444a58"), 0.52, 0.62, 0.28)
	var glow_m := StandardMaterial3D.new()
	glow_m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow_m.albedo_color = acc.lightened(0.20)
	glow_m.emission_enabled = true; glow_m.emission = acc; glow_m.emission_energy_multiplier = 3.2

	# 1. Estátua Colossal Temática da Raça no eixo norte (0, -24) usando os presets reais do projeto!
	var st_root := Node3D.new()
	var st_y := world_map.get_height(cp.x, cp.y - 24.0) - gh
	st_root.position = Vector3(0.0, st_y, -24.0)
	root.add_child(st_root)

	# Pedestal monumental com kit arquitetônico real (escadaria, piso de tijolo e gradis)
	var ped_placements: Array = []
	for px in [-2.0, 0.0, 2.0]:
		for pz in [-2.0, 0.0, 2.0]:
			HouseFactory.place(ped_placements, "Floor_Brick", Vector3(px, 0.04, pz), 0.0)
	HouseFactory.place_scaled(ped_placements, "Stairs_Exterior_Straight", Vector3(0.0, 0.0, 3.6), 0.0, 1.0)
	for side_a in [0.0, PI * 0.5, PI, -PI * 0.5]:
		var bv := Basis(Vector3.UP, side_a)
		HouseFactory.place(ped_placements, "Prop_ExteriorBorder_Corner", bv * Vector3(3.4, 0.0, 3.4), side_a)
		if absf(side_a) > 0.1:
			HouseFactory.place(ped_placements, "Prop_MetalFence_Ornament", bv * Vector3(0.0, 0.05, 3.45), side_a)
	WorldPresets.spawn_kit_batch(st_root, ped_placements, null, false, 280.0)

	_add_box(st_root, Vector3(0.0, 0.72, 0.0), Vector3(5.6, 1.44, 5.6), stone_m, true)
	_add_box(st_root, Vector3(0.0, 1.88, 0.0), Vector3(4.0, 1.05, 4.0), stone_m, true)
	_add_box(st_root, Vector3(0.0, 2.48, 0.0), Vector3(4.4, 0.22, 4.4), gold_m, false)

	var float_node: Node3D = null
	var st_gender := "feminino" if (raca == &"elfo" or raca == &"sombrio") else "masculino"
	var st_scale := 4.4
	var st_pose := "UAL1/Sword_Idle"
	var st_weapon := "espada"
	var st_mat: Material = stone_m
	var st_wmat: Material = gold_m
	match raca:
		&"humano":
			st_scale = 4.4; st_pose = "UAL1/Sword_Idle"; st_weapon = "espada"
		&"elfo":
			st_scale = 4.3; st_pose = "UAL1/Spell_Simple_Idle"; st_weapon = "arco"
			var cry := _add_cyl(st_root, Vector3(0.0, 11.4, 0.0), 0.08, 0.85, 2.6, glow_m, false)
			cry.set_meta("base_y", 11.4)
			float_node = cry
		&"anao":
			st_scale = 5.5; st_pose = "UAL2/Idle_Shield"; st_weapon = "martelo"; st_mat = dark_m
		&"orc":
			st_scale = 4.2; st_pose = "UAL1/Sword_Idle"; st_weapon = "foice"
		&"sombrio":
			st_scale = 4.4; st_pose = "UAL1/Spell_Simple_Idle"; st_weapon = "cajado"; st_mat = dark_m
			var ob := _add_cyl(st_root, Vector3(0.0, 11.6, 0.0), 0.14, 0.75, 2.4, glow_m, false)
			ob.set_meta("base_y", 11.6)
			float_node = ob
		_:
			st_scale = 4.25; st_pose = "UAL1/Sword_Idle"; st_weapon = "tridente"; st_mat = dark_m
			# Braseiros flamejantes ladeando a estátua de Ragnar
			for sx in [-2.6, 2.6]:
				_add_cyl(st_root, Vector3(sx, 1.2, 2.2), 0.45, 0.62, 0.9, dark_m, false)
				_add_cyl(st_root, Vector3(sx, 2.0, 2.2), 0.10, 0.42, 1.1, glow_m, false)

	var hero_statue := WorldPresets.spawn_statue(
		st_root, String(raca), st_gender,
		Vector3(0.0, 2.58, 0.0), 0.0, st_scale,
		st_mat, st_pose, st_weapon, st_wmat, 0.30
	)
	if hero_statue == null:
		# Fallback seguro caso a cena de personagem falhe
		_add_cyl(st_root, Vector3(0.0, 5.4, 0.0), 1.05, 1.45, 5.6, st_mat, true)
		_add_box(st_root, Vector3(1.4, 6.2, 0.5), Vector3(0.24, 6.8, 0.48), st_wmat, false)

	var st_lt := OmniLight3D.new()
	st_lt.light_color = acc; st_lt.light_energy = 3.4; st_lt.omni_range = 28.0
	st_lt.shadow_enabled = false; st_lt.position = Vector3(0.0, 8.5, 2.5)
	st_lt.add_to_group("night_light")
	st_lt.set_meta("base_energy", 3.4); st_lt.set_meta("day_ratio", 0.30)
	st_root.add_child(st_lt)

	var st_lbl := Label3D.new()
	st_lbl.text = "🏛 %s" % String(th["statue"])
	st_lbl.pixel_size = 0.010; st_lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	st_lbl.modulate = acc.lightened(0.22); st_lbl.outline_size = 6
	st_lbl.position = Vector3(0.0, 12.6, 0.0); st_lbl.visibility_range_end = 90.0
	st_root.add_child(st_lbl)

	# 2. Chafariz / Braseiro Monumental da Praça em (-16, +10) com jardim/pedras 3D reais
	var f_y := world_map.get_height(cp.x - 16.0, cp.y + 10.0) - gh
	var f_root := Node3D.new()
	f_root.position = Vector3(-16.0, f_y, 10.0)
	root.add_child(f_root)
	_add_cyl(f_root, Vector3(0.0, 0.45, 0.0), 3.1, 3.4, 0.90, stone_m, true)
	if bool(th["water"]):
		var wat_m := StandardMaterial3D.new()
		wat_m.albedo_color = Color(0.22, 0.78, 0.96, 0.85)
		wat_m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		wat_m.roughness = 0.12; wat_m.metallic = 0.10
		_add_cyl(f_root, Vector3(0.0, 0.86, 0.0), 2.75, 2.75, 0.14, wat_m, false)
		_add_cyl(f_root, Vector3(0.0, 1.75, 0.0), 0.48, 0.65, 2.2, stone_m, false)
		_add_cyl(f_root, Vector3(0.0, 2.95, 0.0), 1.25, 0.75, 0.35, stone_m, false)
		_add_cyl(f_root, Vector3(0.0, 3.55, 0.0), 0.16, 0.34, 1.0, glow_m, false)
		for fi in 4:
			var fa := TAU * float(fi) / 4.0 + 0.78
			WorldPresets.spawn_nature(f_root, "Flower_3_Group", Vector3(cos(fa) * 3.85, 0.0, sin(fa) * 3.85), fa, 1.15)
	else:
		_add_cyl(f_root, Vector3(0.0, 1.05, 0.0), 1.8, 2.2, 0.65, dark_m, false)
		_add_cyl(f_root, Vector3(0.0, 1.85, 0.0), 0.18, 0.95, 1.6, glow_m, false)
		for fi in 4:
			var fa := TAU * float(fi) / 4.0 + 0.78
			WorldPresets.spawn_nature(f_root, "Rock_Medium_1", Vector3(cos(fa) * 3.7, 0.0, sin(fa) * 3.7), fa, 0.42)

	# 3. Músico / Bardo Real Animado da Praça em (-12.5, +11.5) + palco de pedra & notas musicais!
	var b_y := world_map.get_height(cp.x - 12.5, cp.y + 11.5) - gh
	var bard_root := Node3D.new()
	bard_root.position = Vector3(-12.5, b_y, 11.5)
	root.add_child(bard_root)
	WorldPresets.spawn_nature(bard_root, "RockPath_Round_Wide", Vector3(0.0, 0.02, 0.0), 0.2, 1.35)
	WorldPresets.spawn_kit(bard_root, "Prop_Crate", Vector3(-1.05, 0.0, -0.55), 0.4, Vector3(0.75, 0.75, 0.75), false)
	var bard_gender := "feminino" if (raca == &"elfo" or raca == &"sombrio") else "masculino"
	var bard_anim := "UAL1/Idle_Talking"
	var bard_res := WorldPresets.spawn_npc(bard_root, String(raca), bard_gender,
		Vector3(0.0, 0.05, 0.0), 0.52, bard_anim, "", 1.0, _rng.randf_range(0.0, 2.5))
	var bard_pivot: Node3D = null
	if bard_res.is_empty():
		bard_pivot = Node3D.new()
		bard_root.add_child(bard_pivot)
		var tunic := _make_mat(acc.darkened(0.32), 0.80)
		var skin := _make_mat(Color("#e8c39e"), 0.72)
		_add_cyl(bard_pivot, Vector3(0.0, 0.95, 0.0), 0.24, 0.36, 1.35, tunic, false)
		_add_cyl(bard_pivot, Vector3(0.0, 1.82, 0.0), 0.22, 0.22, 0.40, skin, false)

	var notes_pivot := Node3D.new()
	notes_pivot.position = Vector3(0.0, 2.45, 0.0)
	bard_root.add_child(notes_pivot)
	for ni in 3:
		var a := TAU * float(ni) / 3.0
		_add_box(notes_pivot, Vector3(cos(a) * 0.65, float(ni) * 0.18, sin(a) * 0.65), Vector3(0.14, 0.14, 0.14), glow_m, false)

	var b_lbl := Label3D.new()
	b_lbl.text = "🎵 %s\n[E] Música & Festival" % String(th["bard"])
	b_lbl.pixel_size = 0.0088; b_lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	b_lbl.modulate = acc.lightened(0.24); b_lbl.outline_size = 6
	b_lbl.position = Vector3(0.0, 3.05, 0.0); b_lbl.visibility_range_end = 56.0
	bard_root.add_child(b_lbl)

	# 4. Anel de Lanternas & Janelas Iluminadas à Noite ao redor da Praça!
	var lan_glow := StandardMaterial3D.new()
	lan_glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	lan_glow.albedo_color = Color(1.0, 0.86, 0.48)
	lan_glow.emission_enabled = true; lan_glow.emission = acc.lerp(Color(1.0, 0.78, 0.34), 0.55); lan_glow.emission_energy_multiplier = 2.8
	for li in 6:
		var la := TAU * float(li) / 6.0 + 0.52
		var lx := cos(la) * 26.0
		var lz := sin(la) * 26.0
		var ly := world_map.get_height(cp.x + lx, cp.y + lz) - gh
		_add_cyl(root, Vector3(lx, ly + 2.1, lz), 0.10, 0.14, 4.2, dark_m, false)
		_add_box(root, Vector3(lx, ly + 4.35, lz), Vector3(0.36, 0.44, 0.36), lan_glow, false)
		if li % 2 == 0:
			var nlt := OmniLight3D.new()
			nlt.light_color = acc.lerp(Color(1.0, 0.80, 0.42), 0.6)
			nlt.light_energy = 2.8; nlt.omni_range = 24.0; nlt.shadow_enabled = false
			nlt.position = Vector3(lx, ly + 4.2, lz)
			nlt.add_to_group("night_light")
			nlt.set_meta("base_energy", 2.8); nlt.set_meta("day_ratio", 0.05)
			root.add_child(nlt)

	c["node"] = root
	c["bard_pivot"] = bard_pivot
	c["float_prop"] = float_node
	c["notes_pivot"] = notes_pivot

# --- UI & Primitivas ---------------------------------------------------------

func _build_ui() -> void:
	_ui_layer = CanvasLayer.new()
	_ui_layer.layer = 13
	add_child(_ui_layer)

	_prompt_panel = PanelContainer.new()
	_prompt_panel.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_prompt_panel.offset_left = -265; _prompt_panel.offset_right = 265
	_prompt_panel.offset_top = -214; _prompt_panel.offset_bottom = -182
	_prompt_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_prompt_panel.add_theme_stylebox_override("panel",
		AETHRA_THEME.panel_box(AETHRA_THEME.BG_PANEL, Color(1.0, 0.84, 0.42), 10, 2))
	_prompt_panel.visible = false
	_ui_layer.add_child(_prompt_panel)

	_prompt_label = AETHRA_THEME.label("", 13, Color(1.0, 0.95, 0.80))
	_prompt_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_prompt_panel.add_child(_prompt_label)

	_modal_root = Control.new()
	_modal_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_modal_root.mouse_filter = Control.MOUSE_FILTER_STOP
	_modal_root.visible = false
	_ui_layer.add_child(_modal_root)

	var bg := ColorRect.new()
	bg.color = Color(0.01, 0.015, 0.03, 0.72)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_STOP
	_modal_root.add_child(bg)

	var ctr := CenterContainer.new()
	ctr.set_anchors_preset(Control.PRESET_FULL_RECT)
	_modal_root.add_child(ctr)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(520, 0)
	panel.add_theme_stylebox_override("panel",
		AETHRA_THEME.panel_box(AETHRA_THEME.BG_PANEL, Color(1.0, 0.84, 0.42), 14, 2))
	ctr.add_child(panel)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 18)
	margin.add_theme_constant_override("margin_right", 18)
	margin.add_theme_constant_override("margin_top", 14)
	margin.add_theme_constant_override("margin_bottom", 14)
	panel.add_child(margin)

	_modal_body = VBoxContainer.new()
	_modal_body.add_theme_constant_override("separation", 8)
	margin.add_child(_modal_body)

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
	var cm := CylinderMesh.new(); cm.top_radius = rt; cm.bottom_radius = rb; cm.height = h; cm.radial_segments = 10
	mi.mesh = cm; mi.material_override = mat; mi.position = pos
	mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	parent.add_child(mi)
	if solid:
		var sb := StaticBody3D.new(); sb.position = pos
		var cs := CollisionShape3D.new()
		var sh := CylinderShape3D.new(); sh.radius = maxf(rt, rb); sh.height = h
		cs.shape = sh; sb.add_child(cs); parent.add_child(sb)
	return mi
