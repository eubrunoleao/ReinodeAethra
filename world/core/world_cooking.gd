class_name WorldCooking
extends Node3D
## Item 9 — Culinária Avançada & Buffs Ativos com Ícones no HUD (tecla [O]):
## - 6 Receitas completas combinando Peixes, Peixes Raros, Ervas, Ovos e Leite (da Fazenda!):
##   1. Omelete Campestre      -> +20% Velocidade (180s)
##   2. Ensopado de Peixe      -> +25% Ataque (180s)
##   3. Caldo da Serra         -> +25% Defesa / Redução de Dano (180s)
##   4. Banquete de Peixe Raro -> +35% Sorte de Caça (XP & Ouro extras, 240s)
##   5. Elixir Doce de Florada -> Regeneração +5 HP/s & +4 Mana/s (180s)
##   6. Banquete Real de Aethra -> +20% Atk/Vel/Def + Regen (300s)
## - Cozinhe pratos para guardar na despensa (salvo em profile.cooked_meals) ou coma na hora!
## - Exibe barra de ícones de buffs ativos com contagem regressiva ao vivo no HUD.

signal status_message(text: String)
signal profile_changed

const AETHRA_THEME := preload("res://world/ui/aethra_theme.gd")
const SpellVFX := preload("res://world/vfx/spell_vfx.gd")

const RECIPE_ORDER := [
	"omelete_campestre",
	"ensopado_peixe",
	"caldo_serra",
	"banquete_raro",
	"elixir_florada",
	"banquete_real",
]

const RECIPES := {
	"omelete_campestre": {
		"id": "omelete_campestre", "nome": "Omelete Campestre", "icon": "🍳",
		"cost": {"ovo": 2, "erva": 1}, "cost_txt": "2 Ovos + 1 Erva",
		"dur": 180.0, "color": Color(1.0, 0.90, 0.36),
		"tag": "⚡ +20% Vel", "desc": "+20% Velocidade de movimento e montaria por 3 min",
		"atk": 0.0, "spd": 0.20, "def": 0.0, "loot": 0.0, "hp_r": 0.0, "mp_r": 0.0,
	},
	"ensopado_peixe": {
		"id": "ensopado_peixe", "nome": "Ensopado Dourado de Peixe", "icon": "🍲",
		"cost": {"peixe": 2, "erva": 1}, "cost_txt": "2 Peixes + 1 Erva",
		"dur": 180.0, "color": Color(1.0, 0.56, 0.26),
		"tag": "⚔ +25% Atk", "desc": "+25% Dano de ataque físico e mágico por 3 min",
		"atk": 0.25, "spd": 0.0, "def": 0.0, "loot": 0.0, "hp_r": 0.0, "mp_r": 0.0,
	},
	"caldo_serra": {
		"id": "caldo_serra", "nome": "Caldo Fortificante da Serra", "icon": "🥣",
		"cost": {"leite": 1, "erva": 2, "ovo": 1}, "cost_txt": "1 Leite + 2 Ervas + 1 Ovo",
		"dur": 180.0, "color": Color(0.55, 0.88, 1.0),
		"tag": "🛡 +25% Def", "desc": "-25% Dano recebido de monstros e chefes por 3 min",
		"atk": 0.0, "spd": 0.0, "def": 0.25, "loot": 0.0, "hp_r": 0.0, "mp_r": 0.0,
	},
	"banquete_raro": {
		"id": "banquete_raro", "nome": "Banquete de Peixe Raro", "icon": "🍣",
		"cost": {"peixe_raro": 1, "leite": 1, "ovo": 1}, "cost_txt": "1 Peixe Raro + 1 Leite + 1 Ovo",
		"dur": 240.0, "color": Color(0.46, 0.98, 0.68),
		"tag": "🍀 +35% Sorte", "desc": "+35% XP e bônus de Ouro ao derrotar monstros por 4 min",
		"atk": 0.0, "spd": 0.0, "def": 0.0, "loot": 0.35, "hp_r": 0.0, "mp_r": 0.0,
	},
	"elixir_florada": {
		"id": "elixir_florada", "nome": "Elixir Doce de Florada", "icon": "🥛",
		"cost": {"erva": 2, "leite": 1, "cristal": 1}, "cost_txt": "2 Ervas + 1 Leite + 1 Cristal",
		"dur": 180.0, "color": Color(0.76, 0.98, 0.56),
		"tag": "💚 Regen", "desc": "Regenera +5 Vida/s e +4 Mana/s continuamente por 3 min",
		"atk": 0.0, "spd": 0.0, "def": 0.0, "loot": 0.0, "hp_r": 5.0, "mp_r": 4.0,
	},
	"banquete_real": {
		"id": "banquete_real", "nome": "Banquete Real de Aethra", "icon": "👑",
		"cost": {"peixe_raro": 1, "ovo": 2, "leite": 2, "erva": 2}, "cost_txt": "1 Peixe Raro + 2 Ovos + 2 Leite + 2 Ervas",
		"dur": 300.0, "color": Color(1.0, 0.84, 0.34),
		"tag": "👑 Banquete Real", "desc": "+20% Atk/Vel/Def + Regen contínua por 5 min!",
		"atk": 0.20, "spd": 0.20, "def": 0.20, "loot": 0.20, "hp_r": 4.0, "mp_r": 3.0,
	},
}

static var active_buffs: Dictionary = {} # recipe_id -> {time, color, tag, atk, spd, def, loot, hp_r, mp_r}

static func attack_mult() -> float:
	var best := 0.0
	for k in active_buffs:
		best = maxf(best, float((active_buffs[k] as Dictionary).get("atk", 0.0)))
	return 1.0 + best

static func speed_mult() -> float:
	var best := 0.0
	for k in active_buffs:
		best = maxf(best, float((active_buffs[k] as Dictionary).get("spd", 0.0)))
	return 1.0 + best

static func defense_reduction() -> float:
	var best := 0.0
	for k in active_buffs:
		best = maxf(best, float((active_buffs[k] as Dictionary).get("def", 0.0)))
	return clampf(best, 0.0, 0.40)

static func loot_mult() -> float:
	var best := 0.0
	for k in active_buffs:
		best = maxf(best, float((active_buffs[k] as Dictionary).get("loot", 0.0)))
	return 1.0 + best

var player: Node3D
var profile: PlayerProfile
var fighter: Fighter

var _was_captured: bool = false
var _hud_timer: float = 0.0

var _ui_layer: CanvasLayer
var _buff_bar: HBoxContainer
var _modal_root: Control
var _modal_body: VBoxContainer

func setup(p_player: Node3D, p_profile: PlayerProfile, p_fighter: Fighter) -> void:
	player = p_player
	profile = p_profile
	fighter = p_fighter
	active_buffs.clear()
	add_to_group("modal_ui")
	add_to_group("cooking_sys")
	_build_ui()

func is_open() -> bool:
	return _modal_root != null and _modal_root.visible

func open_cooking_book() -> void:
	if _any_other_modal_open():
		return
	_was_captured = Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_render_modal()
	_modal_root.visible = true

func _close_modal() -> void:
	if _modal_root != null and _modal_root.visible:
		_modal_root.visible = false
		if _was_captured:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _any_other_modal_open() -> bool:
	for node in get_tree().get_nodes_in_group("modal_ui"):
		if node != self and node.has_method("is_open") and bool(node.call("is_open")):
			return true
	return false

func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey):
		return
	var ke := event as InputEventKey
	if not ke.pressed or ke.echo:
		return
	if is_open():
		if ke.keycode == KEY_ESCAPE or ke.keycode == KEY_O:
			_close_modal()
			get_viewport().set_input_as_handled()
		return
	if ke.keycode == KEY_O and not _any_other_modal_open():
		open_cooking_book()
		get_viewport().set_input_as_handled()

func _process(delta: float) -> void:
	if active_buffs.is_empty():
		return

	var hp_r := 0.0
	var mp_r := 0.0
	var expired: Array[String] = []
	for k in active_buffs:
		var b: Dictionary = active_buffs[k] as Dictionary
		b["time"] = float(b["time"]) - delta
		if float(b["time"]) <= 0.0:
			expired.append(String(k))
		else:
			hp_r = maxf(hp_r, float(b["hp_r"]))
			mp_r = maxf(mp_r, float(b["mp_r"]))
	for ek in expired:
		active_buffs.erase(ek)

	if fighter != null and not fighter.dead:
		if hp_r > 0.0 and fighter.health < fighter.max_health:
			fighter.heal(hp_r * delta)
		if mp_r > 0.0 and fighter.mana < fighter.max_mana:
			fighter.restore_mana(mp_r * delta)

	_hud_timer += delta
	if _hud_timer >= 0.45 or not expired.is_empty():
		_hud_timer = 0.0
		_refresh_buff_bar()

# --- Cozinhar, Consumir e Comprar Kit da Fazenda -----------------------------

func _has_ingredients(cost: Dictionary) -> bool:
	if profile == null:
		return false
	for k in cost:
		if profile.material_count(String(k)) < int(cost[k]):
			return false
	return true

func _cook_recipe(rid: String, eat_now: bool) -> void:
	if profile == null or not RECIPES.has(rid):
		return
	var r: Dictionary = RECIPES[rid] as Dictionary
	var cost: Dictionary = r["cost"] as Dictionary
	if not profile.consume_materials(cost):
		status_message.emit("Ingredientes insuficientes para %s (%s)!" % [String(r["nome"]), String(r["cost_txt"])])
		return
	profile.add_xp(35)
	if eat_now:
		_apply_meal_buff(r)
	else:
		profile.cooked_meals[rid] = int(profile.cooked_meals.get(rid, 0)) + 1
		status_message.emit("🍳 Preparou %s! (+35 XP · Guardado na Despensa [O])" % String(r["nome"]))
	profile_changed.emit()
	_render_modal()

func _eat_stored_meal(rid: String) -> void:
	if profile == null or not RECIPES.has(rid):
		return
	var qty := int(profile.cooked_meals.get(rid, 0))
	if qty <= 0:
		_cook_recipe(rid, true)
		return
	if qty <= 1:
		profile.cooked_meals.erase(rid)
	else:
		profile.cooked_meals[rid] = qty - 1
	_apply_meal_buff(RECIPES[rid] as Dictionary)
	profile_changed.emit()
	_render_modal()

func _apply_meal_buff(r: Dictionary) -> void:
	var rid := String(r["id"])
	active_buffs[rid] = {
		"time": float(r["dur"]),
		"color": r["color"] as Color,
		"tag": String(r["tag"]),
		"atk": float(r["atk"]),
		"spd": float(r["spd"]),
		"def": float(r["def"]),
		"loot": float(r["loot"]),
		"hp_r": float(r["hp_r"]),
		"mp_r": float(r["mp_r"]),
	}
	if fighter != null and not fighter.dead:
		fighter.heal(fighter.max_health * 0.25)
		fighter.restore_mana(fighter.max_mana * 0.25)
	if player != null:
		SpellVFX.sparkle_burst(self, player.global_position + Vector3(0.0, 1.3, 0.0), r["color"] as Color, 18, "star")
	_refresh_buff_bar()
	status_message.emit("%s Comeu %s! Buff ativo: %s" % [String(r["icon"]), String(r["nome"]), String(r["desc"])])

func _buy_farm_basket() -> void:
	if profile == null or not profile.spend_gold(55):
		return
	profile.add_material("ovo", 2)
	profile.add_material("leite", 2)
	profile_changed.emit()
	status_message.emit("🧺 Cesta da Fazenda comprada! +2 Ovos · +2 Leite (ou produza grátis na Fazenda da Casa [U]!)")
	_render_modal()

# --- HUD de Buffs Ativos & Modal de Culinária --------------------------------

func _refresh_buff_bar() -> void:
	if _buff_bar == null:
		return
	for ch in _buff_bar.get_children():
		ch.queue_free()
	if active_buffs.is_empty():
		_buff_bar.visible = false
		return
	_buff_bar.visible = true
	for k in active_buffs:
		var b: Dictionary = active_buffs[k] as Dictionary
		var secs := maxi(int(ceil(float(b["time"]))), 0)
		var mm := int(floor(float(secs) / 60.0))
		var ss := secs % 60
		var col: Color = b["color"] as Color
		var pill := PanelContainer.new()
		pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
		pill.add_theme_stylebox_override("panel",
			AETHRA_THEME.panel_box(Color(0.03, 0.035, 0.05, 0.88), col, 8, 1))
		var lbl := AETHRA_THEME.label("%s  %d:%02d" % [String(b["tag"]), mm, ss], 11, col.lightened(0.18))
		lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		pill.add_child(lbl)
		_buff_bar.add_child(pill)

func _render_modal() -> void:
	if _modal_body == null or profile == null:
		return
	for ch in _modal_body.get_children():
		ch.queue_free()

	_modal_body.add_child(AETHRA_THEME.label("🍳 CULINÁRIA AVANÇADA & BUFFS  [O]", 18, Color(1.0, 0.84, 0.36)))
	_modal_body.add_child(AETHRA_THEME.dim(
		"Ingredientes: 🥚 %d Ovos · 🥛 %d Leite · 🌿 %d Ervas · 🐟 %d Peixe · 🌟 %d Peixe Raro · 💎 %d Cristal" % [
			profile.material_count("ovo"), profile.material_count("leite"),
			profile.material_count("erva"), profile.material_count("peixe"),
			profile.material_count("peixe_raro"), profile.material_count("cristal")], 11))
	_modal_body.add_child(AETHRA_THEME.divider())

	for rid in RECIPE_ORDER:
		var r: Dictionary = RECIPES[rid] as Dictionary
		var col: Color = r["color"] as Color
		var cost: Dictionary = r["cost"] as Dictionary
		var can_cook := _has_ingredients(cost)
		var stored := int(profile.cooked_meals.get(rid, 0))

		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		_modal_body.add_child(row)

		var info := VBoxContainer.new()
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(info)
		var title_txt := "%s %s (%s)%s" % [
			String(r["icon"]), String(r["nome"]), String(r["tag"]),
			(" · Mochila: %d" % stored) if stored > 0 else ""]
		info.add_child(AETHRA_THEME.label(title_txt, 12, col))
		info.add_child(AETHRA_THEME.dim("%s · %s" % [String(r["cost_txt"]), String(r["desc"])], 10))

		var cook_btn := _make_btn("🍳 Cozinhar", Color(0.96, 0.84, 0.44), _cook_recipe.bind(rid, false), not can_cook)
		cook_btn.custom_minimum_size = Vector2(96, 0)
		row.add_child(cook_btn)

		var eat_lbl := "🍽 Comer (%d)" % stored if stored > 0 else "🍽 Fazer & Comer"
		var eat_btn := _make_btn(eat_lbl, Color(0.45, 0.98, 0.64), _eat_stored_meal.bind(rid), stored <= 0 and not can_cook)
		eat_btn.custom_minimum_size = Vector2(126, 0)
		row.add_child(eat_btn)

	_modal_body.add_child(AETHRA_THEME.divider())
	_modal_body.add_child(_make_btn("🧺 Comprar Cesta da Fazenda (+2 Ovos +2 Leite · 55 Ouro · Seu Ouro: %d)" % profile.gold,
		Color(1.0, 0.88, 0.52), _buy_farm_basket, profile.gold < 55))
	_modal_body.add_child(_make_btn("Fechar ([O] ou ESC)", Color(0.84, 0.70, 0.68), _close_modal, false))

func _build_ui() -> void:
	_ui_layer = CanvasLayer.new()
	_ui_layer.layer = 13
	add_child(_ui_layer)

	# Barra de ícones de Buffs Ativos (canto superior esquerdo abaixo do minimapa, sem colidir com o alvo em combate)
	_buff_bar = HBoxContainer.new()
	_buff_bar.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_buff_bar.offset_left = 14; _buff_bar.offset_right = 460
	_buff_bar.offset_top = 248; _buff_bar.offset_bottom = 278
	_buff_bar.alignment = BoxContainer.ALIGNMENT_BEGIN
	_buff_bar.add_theme_constant_override("separation", 6)
	_buff_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_buff_bar.visible = false
	_ui_layer.add_child(_buff_bar)

	_modal_root = Control.new()
	_modal_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_modal_root.mouse_filter = Control.MOUSE_FILTER_STOP
	_modal_root.visible = false
	_ui_layer.add_child(_modal_root)

	var bg := ColorRect.new()
	bg.color = Color(0.01, 0.015, 0.03, 0.74)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_STOP
	_modal_root.add_child(bg)

	var ctr := CenterContainer.new()
	ctr.set_anchors_preset(Control.PRESET_FULL_RECT)
	_modal_root.add_child(ctr)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(680, 0)
	panel.add_theme_stylebox_override("panel",
		AETHRA_THEME.panel_box(AETHRA_THEME.BG_PANEL, Color(1.0, 0.80, 0.36), 14, 2))
	ctr.add_child(panel)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 18)
	margin.add_theme_constant_override("margin_right", 18)
	margin.add_theme_constant_override("margin_top", 14)
	margin.add_theme_constant_override("margin_bottom", 14)
	panel.add_child(margin)

	_modal_body = VBoxContainer.new()
	_modal_body.add_theme_constant_override("separation", 7)
	margin.add_child(_modal_body)

func _make_btn(txt: String, col: Color, cb: Callable, disabled: bool) -> Button:
	var b := Button.new()
	b.text = txt
	b.disabled = disabled
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.add_theme_font_size_override("font_size", 11)
	b.add_theme_color_override("font_color", col if not disabled else Color(0.48, 0.52, 0.58))
	b.add_theme_color_override("font_hover_color", Color.WHITE)
	b.add_theme_stylebox_override("normal", AETHRA_THEME.button_box(AETHRA_THEME.BG_SLOT, Color(col, 0.45), 7))
	b.add_theme_stylebox_override("hover", AETHRA_THEME.button_box(AETHRA_THEME.BG_SLOT_HOVER, col, 7))
	b.pressed.connect(cb)
	return b
