class_name WorldInteriors
extends Node3D
## Pacote I + Expansão 7 — Interiores Entráveis e 7 Masmorras de Aethra:
## - 6 Tavernas entráveis nas capitais ([E] na porta): salão acolhedor com lareira,
##   mesas, balcão e Taverneiro que cura e serve guisado quente!
## - 7 Masmorras entráveis (1 em cada um dos 6 reinos + Santuário Submerso na Ilha Central):
##   1. Catacumbas de Asmeridios (Humano, Nv 6) — Guardião das Catacumbas
##   2. Toca do Brejo (Orc, Nv 10) — Xamã do Lodo
##   3. Santuário Submerso de Aethra (Ilha Central, Nv 12) — Sentinela das Águas
##   4. Templo das Raízes (Elfo, Nv 13) — Guardião das Raízes
##   5. Mina Profunda de Eldros (Anão, Nv 15) — Golem de Granito
##   6. Cripta Sombria de Samodyr (Sombrio, Nv 19) — Carcereiro do Véu
##   7. Câmara de Magma (Draconiano, Nv 22) — Lorde das Cinzas
## Cada masmorra possui corredores, pilares, tochas/cristais, guardiões, mini-chefe
## com ataques telegrafados e Baú de Tesouro final!

signal status_message(text: String)
signal profile_changed

const SETTLEMENTS := preload("res://world/settlements/settlement_data.gd")
const WorldMonsterScript := preload("res://world/npc/world_monster.gd")
const AETHRA_THEME := preload("res://world/ui/aethra_theme.gd")
const SpellVFX := preload("res://world/vfx/spell_vfx.gd")

const POCKET_ORIGIN := Vector3(0.0, -320.0, 0.0)
const ENTRANCE_RADIUS := 6.5

const BRICK_TEX := "res://assets/packs/medieval_village/glTF/T_UnevenBrick_BaseColor.png"
const ROCK_TEX := "res://assets/packs/medieval_village/glTF/T_RockTrim_BaseColor.png"

const DUNGEON_DEFS := [
	{
		"id": "catacumbas_asmeridios", "nome": "Catacumbas de Asmeridios", "kind": "dungeon",
		"theme": "catacumbas", "raca": &"humano",
		"pos": Vector2(-3020.0, 1580.0), "wall_col": Color("#88745a"), "floor_col": Color("#625442"),
		"accent": Color(1.0, 0.78, 0.36), "species": "Puglin", "var": 1, "lv": 6,
		"boss_name": "Guardião das Catacumbas", "boss_title": "Sentinela das Antigas Galerias",
		"gold": 240, "mat": "madeira", "mat_qtd": 5, "cristal": 2,
	},
	{
		"id": "toca_brejo", "nome": "Toca do Brejo", "kind": "dungeon",
		"theme": "brejo", "raca": &"orc",
		"pos": Vector2(-2860.0, -1080.0), "wall_col": Color("#465c3e"), "floor_col": Color("#34442e"),
		"accent": Color(0.46, 0.96, 0.34), "species": "Puglin", "var": 2, "lv": 10,
		"boss_name": "Xamã do Lodo", "boss_title": "Senhor da Toca do Brejo",
		"gold": 280, "mat": "erva", "mat_qtd": 6, "cristal": 2,
	},
	{
		"id": "santuario_aethra", "nome": "Santuário Submerso", "kind": "dungeon",
		"theme": "submerso", "raca": &"humano",
		"pos": Vector2(18.0, -140.0), "wall_col": Color("#3c647c"), "floor_col": Color("#2a485c"),
		"accent": Color(0.32, 0.92, 1.0), "species": "Imp", "var": 2, "lv": 12,
		"boss_name": "Sentinela das Águas", "boss_title": "Guardião do Santuário Submerso",
		"gold": 340, "mat": "peixe_raro", "mat_qtd": 3, "cristal": 3,
	},
	{
		"id": "templo_raizes", "nome": "Templo das Raízes", "kind": "dungeon",
		"theme": "raizes", "raca": &"elfo",
		"pos": Vector2(-560.0, -2160.0), "wall_col": Color("#547260"), "floor_col": Color("#3c5446"),
		"accent": Color(0.38, 1.0, 0.74), "species": "Imp", "var": 2, "lv": 13,
		"boss_name": "Guardião das Raízes", "boss_title": "Protetor do Templo de Yggdrasil",
		"gold": 320, "mat": "madeira", "mat_qtd": 5, "cristal": 3,
	},
	{
		"id": "mina_eldros", "nome": "Mina Profunda de Eldros", "kind": "dungeon",
		"theme": "mina", "raca": &"anao",
		"pos": Vector2(1920.0, -2440.0), "wall_col": Color("#646a76"), "floor_col": Color("#464b54"),
		"accent": Color(1.0, 0.68, 0.28), "species": "Puglin", "var": 3, "lv": 15,
		"boss_name": "Golem de Granito", "boss_title": "Guardião da Mina Profunda",
		"gold": 360, "mat": "ferro", "mat_qtd": 5, "cristal": 3,
	},
	{
		"id": "cripta_samodyr", "nome": "Cripta Sombria", "kind": "dungeon",
		"theme": "cripta", "raca": &"sombrio",
		"pos": Vector2(3220.0, -1280.0), "wall_col": Color("#4c3e5e"), "floor_col": Color("#342a42"),
		"accent": Color(0.76, 0.36, 1.0), "species": "Imp", "var": 1, "lv": 19,
		"boss_name": "Carcereiro do Véu", "boss_title": "Senhor da Cripta Sombria",
		"gold": 390, "mat": "tecido", "mat_qtd": 4, "cristal": 3,
	},
	{
		"id": "camara_magma", "nome": "Câmara de Magma", "kind": "dungeon",
		"theme": "magma", "raca": &"draconiano",
		"pos": Vector2(3020.0, 2060.0), "wall_col": Color("#4a3436"), "floor_col": Color("#342426"),
		"accent": Color(1.0, 0.44, 0.12), "species": "Imp", "var": 3, "lv": 22,
		"boss_name": "Lorde das Cinzas", "boss_title": "Campeão da Câmara de Magma",
		"gold": 440, "mat": "minerio", "mat_qtd": 6, "cristal": 4,
	},
]

static func dungeons() -> Array:
	return DUNGEON_DEFS

var world_map: WorldMap
var player: Node3D
var profile: PlayerProfile
var fighter: Fighter
var chunk_manager: ChunkManager

var _entrances: Array[Dictionary] = []
var _near_entrance: Dictionary = {}
var _inside: bool = false
var _transitioning: bool = false
var _current_def: Dictionary = {}
var _return_pos: Vector3 = Vector3.ZERO
var _interior_root: Node3D
var _exit_pos: Vector3 = Vector3.ZERO
var _interact_pos: Vector3 = Vector3.ZERO   # Taverneiro ou Baú da Masmorra
var _boss_mob: Node3D
var _chest_opened: bool = false
var _near_exit: bool = false
var _near_inner_interact: bool = false
var _check_timer: float = 0.0

var _ui_layer: CanvasLayer
var _prompt_panel: PanelContainer
var _prompt_label: Label
var _fade_rect: ColorRect

func setup(p_map: WorldMap, p_player: Node3D, p_profile: PlayerProfile,
		p_fighter: Fighter, p_chunks: ChunkManager = null) -> void:
	world_map = p_map
	player = p_player
	profile = p_profile
	fighter = p_fighter
	chunk_manager = p_chunks
	_build_entrances()
	_build_ui()

func is_inside_interior() -> bool:
	return _inside

## Sai instantaneamente do interior (usado antes de viagem rápida ou morte/ressurreição).
func force_exit_interior() -> void:
	if not _inside:
		return
	_inside = false
	_current_def.clear()
	_boss_mob = null
	_chest_opened = false
	if _interior_root != null and is_instance_valid(_interior_root):
		_interior_root.queue_free()
	_interior_root = null
	if player != null:
		player.set("in_interior", false)
	if _prompt_panel != null:
		_prompt_panel.visible = false

func _build_entrances() -> void:
	_entrances.clear()
	for def in SETTLEMENTS.settlements():
		if String(def["tipo"]) != "capital":
			continue
		var cpos: Vector2 = def["pos"]
		var tpos2 := cpos + Vector2(20.0, 4.0)
		var gh := world_map.get_height(tpos2.x, tpos2.y)
		_entrances.append({
			"id": "taverna_" + String(def["id"]),
			"nome": "Taverna de " + String(def["nome"]),
			"city": String(def["nome"]),
			"raca": def["raca"],
			"kind": "tavern",
			"pos2": tpos2,
			"pos": Vector3(tpos2.x, gh, tpos2.y),
			"accent": Color(1.0, 0.72, 0.28),
			"node": null,
		})
	for d in DUNGEON_DEFS:
		var dp2: Vector2 = d["pos"]
		var gh := world_map.get_height(dp2.x, dp2.y)
		var entry: Dictionary = d.duplicate()
		entry["pos2"] = dp2
		entry["pos"] = Vector3(dp2.x, gh, dp2.y)
		entry["node"] = null
		_entrances.append(entry)

func _build_ui() -> void:
	_ui_layer = CanvasLayer.new()
	_ui_layer.layer = 14
	add_child(_ui_layer)

	_prompt_panel = PanelContainer.new()
	_prompt_panel.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_prompt_panel.offset_left = -245; _prompt_panel.offset_right = 245
	_prompt_panel.offset_top = -214; _prompt_panel.offset_bottom = -182
	_prompt_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_prompt_panel.add_theme_stylebox_override("panel",
		AETHRA_THEME.panel_box(Color(0.025, 0.025, 0.042, 0.90), AETHRA_THEME.GOLD, 8, 1))
	_prompt_panel.visible = false
	_ui_layer.add_child(_prompt_panel)

	_prompt_label = AETHRA_THEME.label("", 13, AETHRA_THEME.GOLD_BRIGHT)
	_prompt_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_prompt_panel.add_child(_prompt_label)

	_fade_rect = ColorRect.new()
	_fade_rect.color = Color(0.01, 0.01, 0.018, 0.0)
	_fade_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fade_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fade_rect.visible = false
	_ui_layer.add_child(_fade_rect)

func _process(delta: float) -> void:
	if player == null or world_map == null or _transitioning:
		return
	_check_timer += delta
	if _check_timer < 0.20:
		return
	_check_timer = 0.0

	var tp := player.global_position
	if _inside:
		_near_exit = tp.distance_to(_exit_pos) <= 4.2
		_near_inner_interact = tp.distance_to(_interact_pos) <= 4.4
		if _prompt_panel != null:
			if _near_exit:
				_prompt_panel.visible = true
				_prompt_label.text = "[E] Sair de %s" % String(_current_def.get("nome", "Interior"))
			elif _near_inner_interact:
				if String(_current_def.get("kind", "")) == "tavern":
					_prompt_panel.visible = true
					_prompt_label.text = "[E] Taverneiro · Descansar & Curar Grátis (100% Vida/Mana)"
				elif not _chest_opened:
					_prompt_panel.visible = true
					if _is_dungeon_boss_alive():
						_prompt_label.text = "🔒 Derrote %s para abrir o Baú!" % String(_current_def.get("boss_name", "Chefe"))
					else:
						_prompt_label.text = "[E] Abrir Baú do Tesouro de %s!" % String(_current_def.get("nome", "Masmorra"))
				else:
					_prompt_panel.visible = false
			else:
				_prompt_panel.visible = false
		return

	if bool(player.get("sailing")):
		_near_entrance = {}
		if _prompt_panel != null:
			_prompt_panel.visible = false
		return

	var tp2 := Vector2(tp.x, tp.z)
	var best: Dictionary = {}
	var best_d := ENTRANCE_RADIUS
	for e in _entrances:
		var d := tp2.distance_to(e["pos2"] as Vector2)
		var en: Node3D = e["node"]
		if d < 200.0 and en == null:
			e["node"] = _spawn_entrance_arch(e)
		elif d > 260.0 and en != null:
			en.queue_free(); e["node"] = null
		if d < best_d:
			best_d = d; best = e
	_near_entrance = best

	if _prompt_panel != null:
		if not _near_entrance.is_empty():
			var icon := "🍺" if String(_near_entrance["kind"]) == "tavern" else "⛩"
			_prompt_panel.visible = true
			_prompt_label.text = "[E] %s Entrar em %s" % [icon, String(_near_entrance["nome"])]
		else:
			_prompt_panel.visible = false

func _unhandled_input(event: InputEvent) -> void:
	if _transitioning or not (event is InputEventKey):
		return
	var ke := event as InputEventKey
	if not ke.pressed or ke.echo or ke.keycode != KEY_E:
		return

	if _inside:
		if _near_exit:
			_exit_interior()
			get_viewport().set_input_as_handled()
		elif _near_inner_interact:
			if String(_current_def.get("kind", "")) == "tavern":
				_use_tavernkeeper()
			else:
				_try_open_dungeon_chest()
			get_viewport().set_input_as_handled()
		return

	if not _near_entrance.is_empty() and not bool(player.get("sailing")):
		_enter_interior(_near_entrance)
		get_viewport().set_input_as_handled()

# --- Entrada e Saída com Fade Suave ------------------------------------------

func _enter_interior(def: Dictionary) -> void:
	if _transitioning or player == null:
		return
	_transitioning = true
	Sfx.play("door_open", player.global_position)
	if bool(player.get("mounted")) and player.has_method("toggle_mount"):
		player.call("toggle_mount")
	_return_pos = player.global_position
	_current_def = def.duplicate()
	_prompt_panel.visible = false

	_fade_rect.visible = true
	_fade_rect.color.a = 0.0
	var tw := create_tween()
	tw.tween_property(_fade_rect, "color:a", 0.98, 0.25)
	tw.tween_callback(func() -> void:
		_build_interior_scene(_current_def)
		_inside = true
		player.set("in_interior", true)
		player.global_position = _exit_pos + Vector3(0.0, 0.6, -2.2)
		if player is CharacterBody3D:
			(player as CharacterBody3D).velocity = Vector3.ZERO
	)
	tw.tween_interval(0.12)
	tw.tween_property(_fade_rect, "color:a", 0.0, 0.30)
	tw.tween_callback(func() -> void:
		_fade_rect.visible = false
		_transitioning = false
		var k := String(_current_def.get("kind", ""))
		if k == "tavern":
			status_message.emit("Bem-vindo à %s! Fale com o Taverneiro [E] ou saia pela porta." % String(_current_def["nome"]))
		else:
			status_message.emit("⛩ Entrou na Masmorra: %s! Derrote %s para abrir o Baú!" % [
				String(_current_def["nome"]), String(_current_def["boss_name"])])
	)

func _exit_interior() -> void:
	if _transitioning or not _inside or player == null:
		return
	_transitioning = true
	Sfx.play("door_close", player.global_position)
	_prompt_panel.visible = false
	_fade_rect.visible = true
	_fade_rect.color.a = 0.0
	var tw := create_tween()
	tw.tween_property(_fade_rect, "color:a", 0.98, 0.24)
	tw.tween_callback(func() -> void:
		if chunk_manager != null and chunk_manager.has_method("ensure_chunk_loaded"):
			chunk_manager.ensure_chunk_loaded(_return_pos.x, _return_pos.z)
		force_exit_interior()
		var gh := world_map.get_height(_return_pos.x, _return_pos.z)
		player.global_position = Vector3(_return_pos.x, maxf(_return_pos.y, gh + 0.8), _return_pos.z)
		if player is CharacterBody3D:
			(player as CharacterBody3D).velocity = Vector3.ZERO
	)
	tw.tween_interval(0.10)
	tw.tween_property(_fade_rect, "color:a", 0.0, 0.28)
	tw.tween_callback(func() -> void:
		_fade_rect.visible = false
		_transitioning = false
		status_message.emit("Você voltou ao continente de Aethra.")
	)

# --- Interações Internas (Taverneiro e Baú de Masmorra) ----------------------

func _use_tavernkeeper() -> void:
	if fighter != null and not fighter.dead:
		fighter.heal(fighter.max_health)
		fighter.restore_mana(fighter.max_mana)
		fighter.posture = fighter.max_posture
		fighter.posture_changed.emit(fighter.posture, fighter.max_posture)
	Sfx.play("potion", player.global_position)
	Sfx.play("heal", player.global_position)
	SpellVFX.sparkle_burst(self, player.global_position + Vector3(0.0, 1.2, 0.0), Color(1.0, 0.84, 0.40), 14, "heal_ring")
	status_message.emit("🍺 Taverneiro: 'Beba e descanse! Também temos mercenários prontos para recrutar!'")
	get_tree().call_group("companions_sys", "open_tavern_roster")

func _is_dungeon_boss_alive() -> bool:
	if _boss_mob == null or not is_instance_valid(_boss_mob):
		return false
	var bf = _boss_mob.get("fighter")
	return bf != null and not bool(bf.get("dead"))

func _try_open_dungeon_chest() -> void:
	if _chest_opened:
		return
	if _is_dungeon_boss_alive():
		status_message.emit("Derrote %s primeiro para destrancar o Baú da Masmorra!" % String(_current_def["boss_name"]))
		Sfx.play("ui_denied", _interact_pos)
		return
	_chest_opened = true
	var gold_r := int(_current_def.get("gold", 320))
	var mat_id := String(_current_def.get("mat", "ferro"))
	var mat_q := int(_current_def.get("mat_qtd", 4))
	var cry_q := int(_current_def.get("cristal", 3))
	var drop_txt := ""
	if profile != null:
		profile.add_gold(gold_r)
		profile.add_xp(260)
		profile.add_material(mat_id, mat_q)
		profile.add_material("cristal", cry_q)
		var dg_raca := String(_current_def.get("raca", "humano"))
		get_tree().call_group("reputation_sys", "grant_reputation", dg_raca, 120, "Masmorra Concluída")
		var reward := RewardService.grant("evento", profile)
		var granted: Array = reward.get("concedidos", [])
		if not granted.is_empty():
			var item_id := String(granted[0].get("item", ""))
			var idef := ItemCatalog.definition(item_id)
			drop_txt = " · Item: " + (idef.nome if idef != null else item_id)
		profile_changed.emit()
	SpellVFX.sparkle_burst(self, _interact_pos + Vector3(0.0, 1.0, 0.0), Color(1.0, 0.88, 0.34), 24, "star")
	Sfx.play("door_open", _interact_pos, -2.0, 1.3)
	Sfx.play("coins", _interact_pos)
	Sfx.play("level_up", _interact_pos, -8.0)
	status_message.emit("💎 Baú da Masmorra aberto! +%d Ouro · +260 XP · +%d %s · +%d Cristal%s" % [
		gold_r, mat_q, mat_id.capitalize(), cry_q, drop_txt])

# --- Construção 3D das Entradas e Salas Internas -----------------------------

func _spawn_entrance_arch(e: Dictionary) -> Node3D:
	var root := Node3D.new()
	root.name = "Portal_" + String(e["id"])
	root.position = e["pos"] as Vector3
	var is_tav := String(e["kind"]) == "tavern"
	var acc: Color = e["accent"] as Color

	var glow := StandardMaterial3D.new()
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glow.albedo_color = Color(acc.r, acc.g, acc.b, 0.42)
	glow.emission_enabled = true; glow.emission = acc; glow.emission_energy_multiplier = 2.4

	# Portal real usando Wall_Arch e pilares de tijolo/madeira do kit Medieval Village!
	var pp: Array = []
	HouseFactory.place_scaled(pp, "Wall_Arch", Vector3(0.0, 0.0, 0.0), 0.0, 1.45)
	HouseFactory.place(pp, "Corner_Exterior_Wood" if is_tav else "Corner_Exterior_Brick", Vector3(-2.1, 0.0, 0.0), 0.0)
	HouseFactory.place(pp, "Corner_Exterior_Wood" if is_tav else "Corner_Exterior_Brick", Vector3(2.1, 0.0, 0.0), PI * 0.5)
	if is_tav:
		HouseFactory.place(pp, "Prop_Crate", Vector3(-2.6, 0.0, 0.9), 0.4)
		HouseFactory.place(pp, "Prop_Crate", Vector3(2.6, 0.0, 0.8), -0.3)
	else:
		HouseFactory.place(pp, "Prop_Vine1", Vector3(-1.4, 3.2, 0.35), 0.0)
		HouseFactory.place(pp, "Prop_Vine2", Vector3(1.4, 3.1, 0.35), 0.0)
	WorldPresets.spawn_kit_batch(root, pp, null, false, 200.0)
	_add_solid_box(root, Vector3(0.0, 1.9, 0.0), Vector3(2.8, 3.4, 0.16), glow, false)

	var lt := OmniLight3D.new()
	lt.light_color = acc; lt.light_energy = 2.2; lt.omni_range = 14.0
	lt.shadow_enabled = false; lt.position = Vector3(0.0, 3.1, 0.8)
	root.add_child(lt)

	var lbl := Label3D.new()
	lbl.text = ("%s %s\n[E] Entrar" % ["🍺" if is_tav else "⛩ Masmorra:", String(e["nome"])])
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.font_size = 24; lbl.pixel_size = 0.0085; lbl.outline_size = 5
	lbl.modulate = acc.lightened(0.25)
	lbl.position.y = 5.1
	lbl.visibility_range_end = 45.0
	root.add_child(lbl)

	add_child(root)
	return root

func _build_interior_scene(def: Dictionary) -> void:
	if _interior_root != null and is_instance_valid(_interior_root):
		_interior_root.queue_free()
	_interior_root = Node3D.new()
	_interior_root.name = "InteriorAtivo"
	_interior_root.position = POCKET_ORIGIN
	add_child(_interior_root)
	_boss_mob = null
	_chest_opened = false

	if String(def.get("kind", "")) == "tavern":
		_build_tavern_room(def)
	else:
		_build_dungeon_hall(def)

func _build_tavern_room(def: Dictionary) -> void:
	var w := 18.0
	var d := 14.0
	var h := 6.5
	var floor_m := WorldPBR.make("wood", Color("#6a4628"), 0.85, 0.0, 0.30)
	var wall_m := WorldPBR.make("plaster", Color("#8a745d"), 0.90, 0.0, 0.24)
	var wood_m := WorldPBR.make("wood", Color("#7c522c"), 0.82, 0.0, 0.36)
	var hearth_m := WorldPBR.make("brick", Color("#6a6c74"), 0.92, 0.0, 0.28)
	var fire_m := _glow_mat(Color(1.0, 0.55, 0.14), 3.4)
	var door_m := _glow_mat(Color(0.55, 0.92, 1.0), 1.8)

	_build_room_shell(_interior_root, w, d, h, floor_m, wall_m)

	# Lareira acolhedora na parede leste + mesas + balcão + barris/caixotes + Taverneiro NPC real animado!
	_add_solid_box(_interior_root, Vector3(w * 0.5 - 1.0, 1.6, 0.0), Vector3(1.6, 3.2, 3.4), hearth_m, true)
	_add_solid_box(_interior_root, Vector3(w * 0.5 - 1.5, 0.7, 0.0), Vector3(0.8, 1.0, 1.8), fire_m, false)
	_add_solid_box(_interior_root, Vector3(0.0, 0.65, -d * 0.5 + 2.6), Vector3(7.4, 1.3, 1.2), wood_m, true)

	WorldPresets.spawn_kit(_interior_root, "Prop_Crate", Vector3(-4.5, 0.0, -d * 0.5 + 1.4), 0.25, Vector3(0.95, 0.95, 0.95), false)
	WorldPresets.spawn_kit(_interior_root, "Prop_Crate", Vector3(4.5, 0.0, -d * 0.5 + 1.5), -0.35, Vector3(0.95, 0.95, 0.95), false)
	var tav_race := String(def.get("raca", "humano"))
	WorldPresets.spawn_npc(_interior_root, tav_race, "masculino",
		Vector3(0.0, 0.0, -d * 0.5 + 1.55), 0.0, "UAL1/Idle_Talking", "", 1.0, 0.2)

	for tx in [-4.5, 3.5]:
		for tz in [-1.5, 2.6]:
			_add_solid_box(_interior_root, Vector3(tx, 0.52, tz), Vector3(2.2, 0.95, 1.4), wood_m, true)

	# Luzes quentes de taverna
	for lp in [Vector3(w * 0.5 - 2.4, 2.4, 0.0), Vector3(-4.0, 4.6, 0.0), Vector3(0.0, 4.2, -d * 0.5 + 3.5)]:
		var lt := OmniLight3D.new()
		lt.light_color = Color(1.0, 0.78, 0.42); lt.light_energy = 2.6; lt.omni_range = 16.0
		lt.shadow_enabled = false; lt.position = lp
		_interior_root.add_child(lt)

	# Porta de saída (sul) + Taverneiro (norte)
	_exit_pos = POCKET_ORIGIN + Vector3(0.0, 0.0, d * 0.5 - 1.2)
	_interact_pos = POCKET_ORIGIN + Vector3(0.0, 0.0, -d * 0.5 + 3.8)
	_add_solid_box(_interior_root, Vector3(0.0, 1.6, d * 0.5 - 0.35), Vector3(2.4, 3.2, 0.25), door_m, false)
	_add_label(_interior_root, Vector3(0.0, 3.5, d * 0.5 - 0.6), "🚪 Saída para %s [E]" % String(def.get("city", "Cidade")), Color(0.75, 0.96, 1.0))
	_add_label(_interior_root, Vector3(0.0, 2.5, -d * 0.5 + 2.6), "🍺 Taverneiro [E]\nDescansar & Curar", Color(1.0, 0.88, 0.45))

func _build_dungeon_hall(def: Dictionary) -> void:
	var w := 18.0
	var d := 44.0
	var h := 9.0
	var acc: Color = def["accent"] as Color
	var theme := String(def.get("theme", "mina"))
	var floor_m := _textured_mat(def["floor_col"] as Color, ROCK_TEX, 0.88)
	var wall_m := _textured_mat(def["wall_col"] as Color, BRICK_TEX, 0.90)
	var crystal_m := _glow_mat(acc, 2.8)
	var chest_m := _mat(Color("#c49632"), 0.42, 0.45)

	_build_room_shell(_interior_root, w, d, h, floor_m, wall_m)

	# Pilares e cristais/tochas iluminando o salão da masmorra.
	for z_off in [-14.0, -6.0, 2.0, 10.0]:
		for sx in [-5.8, 5.8]:
			_add_solid_box(_interior_root, Vector3(sx, h * 0.5, z_off), Vector3(1.6, h, 1.6), wall_m, true)
			_add_solid_box(_interior_root, Vector3(sx * 0.82, 2.6, z_off), Vector3(0.45, 0.85, 0.45), crystal_m, false)
		var lt := OmniLight3D.new()
		lt.light_color = acc; lt.light_energy = 2.6; lt.omni_range = 19.0
		lt.shadow_enabled = false; lt.position = Vector3(0.0, 5.2, z_off)
		_interior_root.add_child(lt)

	# Decoração temática exclusiva de cada nova masmorra!
	if theme == "catacumbas":
		var sarc_m := _textured_mat(Color("#9e8d74"), ROCK_TEX, 0.86)
		for z_s in [-10.0, -2.0, 6.0]:
			for sx in [-7.6, 7.6]:
				_add_solid_box(_interior_root, Vector3(sx, 0.65, z_s), Vector3(1.5, 1.3, 3.2), sarc_m, true)
	elif theme == "brejo":
		var stem_m := _mat(Color("#7a8a68"), 0.85)
		var cap_m := _glow_mat(Color(0.38, 0.96, 0.36), 1.8)
		for z_m in [-11.0, -3.0, 5.0, 13.0]:
			for sx in [-7.5, 7.5]:
				_add_solid_box(_interior_root, Vector3(sx, 0.9, z_m), Vector3(0.45, 1.8, 0.45), stem_m, false)
				_add_solid_box(_interior_root, Vector3(sx, 2.0, z_m), Vector3(1.8, 0.55, 1.8), cap_m, false)
	elif theme == "raizes":
		var root_m := _mat(Color("#5d442b"), 0.88)
		for z_r in [-10.0, -2.0, 6.0]:
			_add_solid_box(_interior_root, Vector3(0.0, h - 1.2, z_r), Vector3(14.5, 0.85, 1.1), root_m, false)
			_add_solid_box(_interior_root, Vector3(0.0, h - 1.75, z_r), Vector3(0.45, 1.1, 0.45), crystal_m, false)
	elif theme == "magma":
		var lava_m := _glow_mat(Color(1.0, 0.40, 0.06), 3.4)
		for sx in [-7.8, 7.8]:
			_add_solid_box(_interior_root, Vector3(sx, 0.06, 0.0), Vector3(2.2, 0.14, d - 4.0), lava_m, false)

	# Porta de saída (sul: z = +20) e Baú do Tesouro (norte: z = -18.5).
	_exit_pos = POCKET_ORIGIN + Vector3(0.0, 0.0, d * 0.5 - 1.4)
	_interact_pos = POCKET_ORIGIN + Vector3(0.0, 0.0, -d * 0.5 + 3.5)
	_add_solid_box(_interior_root, Vector3(0.0, 1.8, d * 0.5 - 0.35), Vector3(3.0, 3.6, 0.3), crystal_m, false)
	_add_label(_interior_root, Vector3(0.0, 4.0, d * 0.5 - 0.6), "⛩ Sair da Masmorra [E]", acc.lightened(0.3))

	_add_solid_box(_interior_root, Vector3(0.0, 0.55, -d * 0.5 + 3.5), Vector3(1.8, 1.1, 1.1), chest_m, true)
	_add_label(_interior_root, Vector3(0.0, 2.2, -d * 0.5 + 3.5), "💎 Baú do Tesouro [E]", Color(1.0, 0.90, 0.40))

	# Spawna 3 guardiões no corredor + Mini-Chefe no fundo (world_map = null para ficarem no piso da masmorra!).
	var sp := String(def["species"])
	var vr := int(def["var"])
	var lv := int(def["lv"])
	for gz in [4.0, -2.0, -7.0]:
		var gx := -3.2 if int(gz) % 2 == 0 else 3.2
		var g := WorldMonsterScript.new()
		g.setup_monster(sp, "Guardião da Masmorra", vr, lv - 2, null, 55, 1.05)
		g.respawn_time = 9999.0
		g.position = Vector3(gx, 0.8, gz)
		_interior_root.add_child(g)

	var boss := WorldMonsterScript.new()
	boss.setup_monster(sp, String(def["boss_name"]), vr, lv + 3, null, 200, 1.65)
	boss.is_boss_tier = true
	boss.boss_title = String(def["boss_title"])
	boss.respawn_time = 9999.0
	boss.aggro_radius = 22.0
	boss.leash_radius = 30.0
	boss.position = Vector3(0.0, 0.9, -13.5)
	_interior_root.add_child(boss)
	_boss_mob = boss

func _build_room_shell(parent: Node3D, w: float, d: float, h: float, floor_m: Material, wall_m: Material) -> void:
	_add_solid_box(parent, Vector3(0.0, -0.4, 0.0), Vector3(w + 2.0, 0.8, d + 2.0), floor_m, true)
	_add_solid_box(parent, Vector3(0.0, h + 0.4, 0.0), Vector3(w + 2.0, 0.8, d + 2.0), wall_m, true)
	_add_solid_box(parent, Vector3(-w * 0.5 - 0.5, h * 0.5, 0.0), Vector3(1.0, h, d + 2.0), wall_m, true)
	_add_solid_box(parent, Vector3(w * 0.5 + 0.5, h * 0.5, 0.0), Vector3(1.0, h, d + 2.0), wall_m, true)
	_add_solid_box(parent, Vector3(0.0, h * 0.5, -d * 0.5 - 0.5), Vector3(w + 2.0, h, 1.0), wall_m, true)
	_add_solid_box(parent, Vector3(0.0, h * 0.5, d * 0.5 + 0.5), Vector3(w + 2.0, h, 1.0), wall_m, true)

static func _add_solid_box(parent: Node3D, pos: Vector3, sz: Vector3, mat: Material, solid: bool) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new(); bm.size = sz
	mi.mesh = bm; mi.material_override = mat; mi.position = pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	parent.add_child(mi)
	if solid:
		var sb := StaticBody3D.new()
		sb.position = pos
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new(); bs.size = sz
		cs.shape = bs
		sb.add_child(cs)
		parent.add_child(sb)

static func _add_label(parent: Node3D, pos: Vector3, txt: String, col: Color) -> void:
	var lbl := Label3D.new()
	lbl.text = txt; lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.font_size = 24; lbl.pixel_size = 0.008; lbl.outline_size = 5
	lbl.modulate = col; lbl.position = pos
	parent.add_child(lbl)

static func _mat(col: Color, rough: float, met: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col; m.roughness = rough; m.metallic = met
	return m

static func _textured_mat(col: Color, tex_path: String, rough: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col; m.roughness = rough
	m.uv1_triplanar = true; m.uv1_scale = Vector3(0.35, 0.35, 0.35)
	if ResourceLoader.exists(tex_path):
		m.albedo_texture = load(tex_path) as Texture2D
	return m

static func _glow_mat(col: Color, energy: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = col; m.emission_enabled = true
	m.emission = col; m.emission_energy_multiplier = energy
	return m
