extends Node

## Gerenciador de UI global - controle de menus, HUD, notificações

@export var ui_scene_paths: Dictionary = {
	"main_menu": "res://scenes/ui/main_menu.tscn",
	"pause_menu": "res://scenes/ui/pause_menu.tscn",
	"inventory": "res://scenes/ui/inventory.tscn",
	"character": "res://scenes/ui/character.tscn",
	"quest_log": "res://scenes/ui/quest_log.tscn",
	"settings": "res://scenes/ui/settings.tscn",
	"dialogue": "res://scenes/ui/dialogue.tscn",
	"hud": "res://scenes/ui/hud.tscn",
	"notification": "res://scenes/ui/notification.tscn",
	"damage_number": "res://scenes/ui/damage_number.tscn",
	"loading_screen": "res://scenes/ui/loading_screen.tscn",
	"game_over": "res://scenes/ui/game_over.tscn",
}

var active_menus: Array[Control] = []
var hud: Control = null
var notification_container: Control = null
var damage_number_layer: CanvasLayer = null

signal menu_opened(menu_name: String)
signal menu_closed(menu_name: String)
signal hud_ready

static var instance: UIManager = null

func _ready() -> void:
	if instance == null:
		instance = this
		_setup_ui_layers()
	else:
		queue_free()

func _setup_ui_layers() -> void:
	# CanvasLayer para HUD (sempre visível durante gameplay)
	var hud_layer = CanvasLayer.new()
	hud_layer.layer = 10
	add_child(hud_layer)
	
	# CanvasLayer para menus (sobrepostos)
	var menu_layer = CanvasLayer.new()
	menu_layer.layer = 20
	add_child(menu_layer)
	
	# CanvasLayer para notificações e números de dano
	var overlay_layer = CanvasLayer.new()
	overlay_layer.layer = 30
	add_child(overlay_layer)
	
	# Container de notificações
	notification_container = VBoxContainer.new()
	notification_container.name = "NotificationContainer"
	notification_container.anchors_preset = Control.PRESET_TOP_RIGHT
	notification_container.offset_right = 20
	notification_container.offset_top = 80
	overlay_layer.add_child(notification_container)
	
	# Layer para números de dano
	damage_number_layer = CanvasLayer.new()
	damage_number_layer.layer = 25
	add_child(damage_number_layer)

func show_menu(menu_name: String) -> Control:
	if not ui_scene_paths.has(menu_name):
		push_error("Menu não encontrado: " + menu_name)
		return null
	
	var menu_scene = load(ui_scene_paths[menu_name])
	if not menu_scene:
		push_error("Falha ao carregar cena do menu: " + menu_name)
		return null
	
	var menu_instance = menu_scene.instantiate()
	menu_instance.name = menu_name
	
	var menu_layer = get_child(1) # CanvasLayer de menus (índice 1)
	menu_layer.add_child(menu_instance)
	
	active_menus.append(menu_instance)
	menu_opened.emit(menu_name)
	
	# Foca no menu para input
	get_viewport().gui_grab_focus(menu_instance)
	
	return menu_instance

func close_menu(menu_name: String) -> void:
	for menu in active_menus:
		if menu.name == menu_name:
			menu.queue_free()
			active_menus.erase(menu)
			menu_closed.emit(menu_name)
			return
	push_warning("Menu não está aberto: " + menu_name)

func close_all_menus() -> void:
	for menu in active_menus.duplicate():
		menu.queue_free()
		menu_closed.emit(menu.name)
	active_menus.clear()

func is_menu_open(menu_name: String) -> bool:
	for menu in active_menus:
		if menu.name == menu_name:
			return true
	return false

func get_open_menu(menu_name: String) -> Control:
	for menu in active_menus:
		if menu.name == menu_name:
			return menu
	return null

func setup_hud() -> void:
	if hud:
		hud.queue_free()
	
	var hud_scene = load(ui_scene_paths["hud"])
	if hud_scene:
		hud = hud_scene.instantiate()
		var hud_layer = get_child(0) # CanvasLayer HUD
		hud_layer.add_child(hud)
		hud_ready.emit()

func show_notification(message: String, type: String = "info", duration: float = 3.0) -> void:
	var notification_scene = load(ui_scene_paths["notification"])
	if not notification_scene:
		return
	
	var notification = notification_scene.instantiate()
	notification.setup(message, type, duration)
	notification_container.add_child(notification)
	
	# Animação de entrada
	notification.modulate.a = 0
	var tween = create_tween()
	tween.tween_property(notification, "modulate:a", 1.0, 0.3)
	tween.tween_callback(notification.queue_free.bind()).set_delay(duration)

func show_damage_number(position: Vector2, amount: int, is_critical: bool = false) -> void:
	var damage_scene = load(ui_scene_paths["damage_number"])
	if not damage_scene:
		return
	
	var damage_number = damage_scene.instantiate()
	damage_number.setup(amount, is_critical)
	damage_number.global_position = position
	damage_number_layer.add_child(damage_number)

func show_loading_screen() -> Control:
	return show_menu("loading_screen")

func hide_loading_screen() -> void:
	close_menu("loading_screen")

func show_game_over() -> Control:
	return show_menu("game_over")

func toggle_pause_menu() -> void:
	if is_menu_open("pause_menu"):
		close_menu("pause_menu")
		GameManager.instance.change_state(GameManager.GameState.PLAYING)
	else:
		show_menu("pause_menu")
		GameManager.instance.change_state(GameManager.GameState.PAUSED)