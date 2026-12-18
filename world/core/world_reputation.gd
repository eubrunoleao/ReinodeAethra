class_name WorldReputation
extends CanvasLayer
## Sistema de Reputação por Reino (6 Facções de Aethra — tecla [Y]):
## - Exibe patente atual, barra de progresso, desconto nos Mercadores Reais (0%..28%)
##   e vantagens desbloqueadas em cada um dos 6 reinos.
## - Permite equipar Títulos Honorários de facção e do Matador do Dragão Ancestral.
## - Reputação é ganha defendendo Cercos aos Portões de Fronteira (+150 nos 2 reinos),
##   derrotando Sub-Chefes (+180), limpando Masmorras (+120), caçadas (+80) e monstros (+10).

signal status_message(text: String)
signal profile_changed

const AETHRA_THEME := preload("res://world/ui/aethra_theme.gd")

const REALM_ORDER := ["humano", "elfo", "anao", "orc", "sombrio", "draconiano"]

const REALM_META := {
	"humano":     {"nome": "Reino Humano",     "capital": "Asmeridios",      "color": Color("#f0dc92"), "perk": "Espada Real do Campeão"},
	"elfo":       {"nome": "Floresta Élfica",  "capital": "Elysiania",       "color": Color("#70ecc0"), "perk": "Arco de Yggdrasil"},
	"anao":       {"nome": "Montanhas Anãs",   "capital": "Eldros",          "color": Color("#a8ccee"), "perk": "Martelo Forja-Runa"},
	"orc":        {"nome": "Pântano Orc",      "capital": "Oritio",          "color": Color("#98d870"), "perk": "Foice do Clã do Brejo"},
	"sombrio":    {"nome": "Terras Sombrias",  "capital": "Samodyr",         "color": Color("#c292f8"), "perk": "Adagas do Véu Eterno"},
	"draconiano": {"nome": "Terras Dracônicas","capital": "Forte de Ragnar", "color": Color("#ff905c"), "perk": "Relíquia de Chama Ancestral"},
}

var profile: PlayerProfile

var _root: Control
var _body: VBoxContainer
var _was_captured: bool = false

func setup(p_profile: PlayerProfile) -> void:
	profile = p_profile
	layer = 14
	add_to_group("modal_ui")
	add_to_group("reputation_sys")
	_build_ui()

func is_open() -> bool:
	return _root != null and _root.visible

## Concede reputação em um reino, salva e notifica promoções de patente!
func grant_reputation(realm_id: String, amount: int, reason: String = "") -> void:
	if profile == null or amount == 0:
		return
	var rid := realm_id.strip_edges().to_lower()
	if not REALM_META.has(rid):
		return
	var res := profile.add_reputation(rid, amount)
	profile_changed.emit()
	var rname := String((REALM_META[rid] as Dictionary)["nome"])
	if bool(res.get("promoted", false)):
		var disc_pct := int(round(profile.reputation_discount(rid) * 100.0))
		status_message.emit("🏅 NOVA PATENTE em %s: %s! (Desconto nos Mercadores: -%d%% · [Y])" % [
			rname, String(res["new_rank"]), disc_pct])
	elif reason != "":
		status_message.emit("⚜ +%d Reputação em %s (%s)" % [amount, rname, reason])
	if is_open():
		_refresh_ui()

func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey):
		return
	var ke := event as InputEventKey
	if not ke.pressed or ke.echo:
		return
	if is_open():
		if ke.keycode == KEY_ESCAPE or ke.keycode == KEY_Y:
			_close()
			get_viewport().set_input_as_handled()
		return
	if ke.keycode == KEY_Y and not _other_modal_open():
		_open()
		get_viewport().set_input_as_handled()

func _other_modal_open() -> bool:
	for node in get_tree().get_nodes_in_group("modal_ui"):
		if node != self and node.has_method("is_open") and bool(node.call("is_open")):
			return true
	return false

func _open() -> void:
	_was_captured = Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_refresh_ui()
	_root.visible = true

func _close() -> void:
	if _root != null:
		_root.visible = false
	if _was_captured:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _build_ui() -> void:
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	_root.visible = false
	add_child(_root)

	var dim := ColorRect.new()
	dim.color = Color(0.01, 0.015, 0.03, 0.72)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	_root.add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.add_child(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(720, 0)
	panel.add_theme_stylebox_override("panel",
		AETHRA_THEME.panel_box(AETHRA_THEME.BG_PANEL, AETHRA_THEME.GOLD, 14, 2))
	center.add_child(panel)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 20)
	margin.add_theme_constant_override("margin_right", 20)
	margin.add_theme_constant_override("margin_top", 16)
	margin.add_theme_constant_override("margin_bottom", 16)
	panel.add_child(margin)

	_body = VBoxContainer.new()
	_body.add_theme_constant_override("separation", 10)
	margin.add_child(_body)

func _refresh_ui() -> void:
	if _body == null or profile == null:
		return
	for c in _body.get_children():
		c.queue_free()

	var hdr := HBoxContainer.new()
	_body.add_child(hdr)
	var tvb := VBoxContainer.new()
	tvb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr.add_child(tvb)
	tvb.add_child(AETHRA_THEME.label("⚜ REPUTAÇÃO DOS 6 REINOS DE AETHRA  [Y]", 19, AETHRA_THEME.GOLD_BRIGHT))
	var title_txt := ("Título Ativo: ✦ " + profile.active_title) if profile.active_title != "" else "Título Ativo: Nenhum (alcance Aliado ou derrote o Dragão Ancestral)"
	tvb.add_child(AETHRA_THEME.dim(title_txt, 12))

	var close_btn := _make_btn("✕ Fechar", Color(0.92, 0.62, 0.58), _close)
	close_btn.custom_minimum_size = Vector2(92, 32)
	hdr.add_child(close_btn)
	_body.add_child(AETHRA_THEME.divider())

	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	_body.add_child(grid)

	for rid in REALM_ORDER:
		var meta: Dictionary = REALM_META[rid]
		var info := profile.reputation_rank_info(rid)
		var col: Color = meta["color"] as Color
		var rcol: Color = info["color"] as Color
		var tier := int(info["tier"])
		var pts := int(info["points"])
		var next_min := int(info["next_min"])
		var disc_pct := int(round(float(info["discount"]) * 100.0))

		var card := PanelContainer.new()
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.add_theme_stylebox_override("panel",
			AETHRA_THEME.panel_box(Color(0.04, 0.055, 0.088, 0.94), Color(col, 0.50), 10, 1))
		grid.add_child(card)

		var cvb := VBoxContainer.new()
		cvb.add_theme_constant_override("separation", 4)
		card.add_child(cvb)

		var top := HBoxContainer.new()
		cvb.add_child(top)
		var rl := AETHRA_THEME.label(String(meta["nome"]), 14, col)
		rl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		top.add_child(rl)
		top.add_child(AETHRA_THEME.label(String(info["rank"]), 13, rcol))

		var pb := ProgressBar.new()
		pb.custom_minimum_size = Vector2(0, 12)
		pb.show_percentage = false
		if next_min > 0:
			var prev_min := int(info["min"])
			pb.min_value = 0.0
			pb.max_value = float(maxi(next_min - prev_min, 1))
			pb.value = float(pts - prev_min)
		else:
			pb.min_value = 0.0
			pb.max_value = 1.0
			pb.value = 1.0
		cvb.add_child(pb)

		var prog_txt := ("%d / %d pts" % [pts, next_min]) if next_min > 0 else ("%d pts (MÁXIMO!)" % pts)
		cvb.add_child(AETHRA_THEME.dim("%s · Desconto Mercador: -%d%%" % [prog_txt, disc_pct], 11))

		var perk_unlocked := tier >= 3
		var perk_txt := ("✓ Relíquia desbloqueada: " + String(meta["perk"])) if perk_unlocked else ("🔒 Campeão (500 pts): " + String(meta["perk"]))
		cvb.add_child(AETHRA_THEME.label(perk_txt, 11, Color(0.54, 1.0, 0.72) if perk_unlocked else Color(0.62, 0.66, 0.74)))

		if tier >= 2:
			var tname := "%s de %s" % [String(info["rank"]), String(meta["capital"])]
			var eq := profile.active_title == tname
			cvb.add_child(_make_btn("✓ Título Equipado" if eq else ("✦ Equipar: " + tname), rcol, _equip_title.bind(tname), eq))

	if profile.defeated_bosses.has("ancient_dragon"):
		var dt := "Matador do Dragão Ancestral"
		var deq := profile.active_title == dt
		_body.add_child(_make_btn(
			"✓ Título Lendário Equipado: " + dt if deq else "🐉 Equipar Título Lendário: " + dt,
			Color(1.0, 0.88, 0.34), _equip_title.bind(dt), deq))

	var tip := AETHRA_THEME.dim("Ganhe reputação defendendo Cercos nos Portões [J] (+150 nos 2 reinos), derrotando Sub-Chefes (+180), limpando Masmorras (+120) e concluindo Caçadas (+80).", 11)
	tip.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body.add_child(tip)

func _equip_title(title_txt: String) -> void:
	if profile == null:
		return
	profile.active_title = title_txt
	profile_changed.emit()
	status_message.emit("✦ Título equipado: %s!" % title_txt)
	_refresh_ui()

func _make_btn(txt: String, col: Color, cb: Callable, disabled: bool = false) -> Button:
	var b := Button.new()
	b.text = txt
	b.disabled = disabled
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.add_theme_font_size_override("font_size", 11)
	b.add_theme_color_override("font_color", col if not disabled else Color(0.48, 0.54, 0.60))
	b.add_theme_color_override("font_hover_color", Color.WHITE)
	b.add_theme_stylebox_override("normal", AETHRA_THEME.button_box(AETHRA_THEME.BG_SLOT, Color(col, 0.45), 6))
	b.add_theme_stylebox_override("hover", AETHRA_THEME.button_box(AETHRA_THEME.BG_SLOT_HOVER, col, 6))
	b.pressed.connect(cb)
	return b
