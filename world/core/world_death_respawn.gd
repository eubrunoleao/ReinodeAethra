class_name WorldDeathRespawn
extends CanvasLayer
## Pacote J (parte 2) — Ciclo Completo de Morte e Ressurreição em Aethra:
## - Escuta Fighter.died do jogador e apresenta a tela dramática "VOCÊ CAIU EM BATALHA"
## - Oferece escolha imediata entre:
##   1. Renascer na Waystone da capital mais próxima
##   2. Renascer na Fogueira de Viajante ativa (se montada)
## - Limpa interiores/barco com segurança, carrega o chunk de destino, reativa Hurtboxes
##   e restaura 100% de Vida, Mana e Postura com brilho sagrado de ressurreição!

signal status_message(text: String)

const SETTLEMENTS := preload("res://world/settlements/settlement_data.gd")
const AETHRA_THEME := preload("res://world/ui/aethra_theme.gd")
const SpellVFX := preload("res://world/vfx/spell_vfx.gd")

var world_map: WorldMap
var player: Node3D
var fighter: Fighter
var chunk_manager: ChunkManager
var traveler_camp
var sailing_system
var world_interiors

var _root: Control
var _title: Label
var _sub: Label
var _btn_waystone: Button
var _btn_camp: Button
var _nearest_capital: Dictionary = {}

func setup(p_map: WorldMap, p_player: Node3D, p_fighter: Fighter, p_chunks: ChunkManager,
		p_camp = null, p_sailing = null, p_interiors = null) -> void:
	world_map = p_map
	player = p_player
	fighter = p_fighter
	chunk_manager = p_chunks
	traveler_camp = p_camp
	sailing_system = p_sailing
	world_interiors = p_interiors
	add_to_group("modal_ui")
	layer = 20
	_build_ui()
	if fighter != null and fighter.has_signal("died"):
		fighter.died.connect(_on_player_died)

func is_open() -> bool:
	return _root != null and _root.visible

func _build_ui() -> void:
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	_root.visible = false
	add_child(_root)

	var bg := ColorRect.new()
	bg.color = Color(0.08, 0.015, 0.018, 0.82)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_STOP
	_root.add_child(bg)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.add_child(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(440, 0)
	panel.add_theme_stylebox_override("panel",
		AETHRA_THEME.panel_box(Color(0.045, 0.022, 0.026, 0.96), Color(0.92, 0.28, 0.28), 14, 2))
	center.add_child(panel)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 12)
	panel.add_child(vb)

	_title = AETHRA_THEME.label("☠ VOCÊ CAIU EM BATALHA", 24, Color(1.0, 0.36, 0.32))
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(_title)

	_sub = AETHRA_THEME.dim("Escolha onde despertar novamente em Aethra:", 13)
	_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(_sub)
	vb.add_child(AETHRA_THEME.divider())

	_btn_waystone = _make_btn("✦ Renascer na Waystone Mais Próxima", Color(0.55, 0.94, 1.0), _respawn_at_waystone)
	vb.add_child(_btn_waystone)

	_btn_camp = _make_btn("🔥 Renascer na Fogueira de Viajante", Color(1.0, 0.84, 0.42), _respawn_at_camp)
	vb.add_child(_btn_camp)

func _make_btn(txt: String, col: Color, cb: Callable) -> Button:
	var b := Button.new()
	b.text = txt
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.add_theme_font_size_override("font_size", 14)
	b.add_theme_color_override("font_color", col)
	b.add_theme_color_override("font_hover_color", Color.WHITE)
	b.add_theme_stylebox_override("normal", AETHRA_THEME.button_box(AETHRA_THEME.BG_SLOT, Color(col, 0.60), 8))
	b.add_theme_stylebox_override("hover", AETHRA_THEME.button_box(AETHRA_THEME.BG_SLOT_HOVER, col, 8))
	b.pressed.connect(cb)
	return b

func _on_player_died() -> void:
	if player == null:
		return
	Engine.time_scale = 1.0
	player.set_physics_process(false)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

	_nearest_capital = _find_nearest_capital(Vector2(player.global_position.x, player.global_position.z))
	Sfx.play("death_toll", player.global_position)
	var cap_name := String(_nearest_capital.get("nome", "Asmeridios"))
	_btn_waystone.text = "✦ Renascer na Waystone de %s" % cap_name

	var has_camp: bool = traveler_camp != null and traveler_camp.has_method("has_active_camp") and bool(traveler_camp.call("has_active_camp"))
	_btn_camp.visible = has_camp
	_root.visible = true

func _find_nearest_capital(pos2: Vector2) -> Dictionary:
	var best: Dictionary = {}
	var best_d := INF
	for def in SETTLEMENTS.settlements():
		if String(def["tipo"]) != "capital":
			continue
		var d := pos2.distance_to(def["pos"] as Vector2)
		if d < best_d:
			best_d = d
			best = def
	return best

func _respawn_at_waystone() -> void:
	var pos2: Vector2 = _nearest_capital.get("pos", Vector2(-3200.0, 1400.0))
	var dest2 := pos2 + Vector2(11.0, 11.0)
	_complete_respawn(dest2, "Waystone de " + String(_nearest_capital.get("nome", "Asmeridios")))

func _respawn_at_camp() -> void:
	if traveler_camp == null or not traveler_camp.has_method("get_camp_pos"):
		_respawn_at_waystone()
		return
	var cp: Vector3 = traveler_camp.call("get_camp_pos")
	_complete_respawn(Vector2(cp.x + 1.8, cp.z + 1.8), "sua Fogueira de Viajante")

func _complete_respawn(dest2: Vector2, dest_label: String) -> void:
	_root.visible = false
	if sailing_system != null and sailing_system.has_method("force_disembark"):
		sailing_system.force_disembark()
	if world_interiors != null and world_interiors.has_method("force_exit_interior"):
		world_interiors.force_exit_interior()
	get_tree().call_group("player_house_sys", "force_exit_house")
	get_tree().call_group("player_grotto_sys", "force_exit_grotto")
	if chunk_manager != null and chunk_manager.has_method("ensure_chunk_loaded"):
		chunk_manager.ensure_chunk_loaded(dest2.x, dest2.y)

	var gh := world_map.get_height(dest2.x, dest2.y) if world_map != null else 10.0
	if player != null:
		player.global_position = Vector3(dest2.x, gh + 1.4, dest2.y)
		if player is CharacterBody3D:
			(player as CharacterBody3D).velocity = Vector3.ZERO
		player.set_physics_process(true)
		Sfx.play("cast_magic", player.global_position)

	# Revive o Fighter completamente (re-habilitando Hurtboxes e emitindo sinais para a HUD).
	if fighter != null:
		fighter.dead = false
		fighter.blocking = false
		fighter.dodging = false
		fighter.invulnerable = false
		fighter.health = fighter.max_health
		fighter.mana = fighter.max_mana
		fighter.posture = fighter.max_posture
		if fighter.hurtbox_rig != null:
			for child in fighter.hurtbox_rig.get_children():
				if child is Hurtbox:
					(child as Hurtbox).active = true
		fighter.health_changed.emit(fighter.health, fighter.max_health)
		fighter.mana_changed.emit(fighter.mana, fighter.max_mana)
		fighter.posture_changed.emit(fighter.posture, fighter.max_posture)

	if player != null:
		SpellVFX.sparkle_burst(player.get_parent(), player.global_position + Vector3(0.0, 1.2, 0.0), Color(0.60, 0.94, 1.0), 22, "star")
	status_message.emit("✦ Você renasceu em %s com toda sua energia restaurada!" % dest_label)
