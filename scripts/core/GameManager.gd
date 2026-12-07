extends Node

## Gerenciador principal do jogo - controla estado global, transições de cena, etc.

signal game_paused
signal game_resumed
signal game_over

enum GameState {
	MAIN_MENU,
	PLAYING,
	PAUSED,
	GAME_OVER,
	LOADING
}

@export var current_state: GameState = GameState.MAIN_MENU
@export var current_scene_path: String = "res://scenes/main_menu.tscn"

static var instance: GameManager = null

func _ready() -> void:
	if instance == null:
		instance = this
	else:
		queue_free()

func change_state(new_state: GameState) -> void:
	current_state = new_state
	match new_state:
		GameState.PAUSED:
			game_paused.emit()
			get_tree().paused = true
		GameState.PLAYING:
			game_resumed.emit()
			get_tree().paused = false
		GameState.GAME_OVER:
			game_over.emit()
		_:
			pass

func toggle_pause() -> void:
	if current_state == GameState.PLAYING:
		change_state(GameState.PAUSED)
	elif current_state == GameState.PAUSED:
		change_state(GameState.PLAYING)

func change_scene(scene_path: String) -> void:
	current_scene_path = scene_path
	get_tree().change_scene_to_file(scene_path)

func get_state_name() -> String:
	match current_state:
		GameState.MAIN_MENU: return "Menu Principal"
		GameState.PLAYING: return "Jogando"
		GameState.PAUSED: return "Pausado"
		GameState.GAME_OVER: return "Game Over"
		GameState.LOADING: return "Carregando"
		_: return "Desconhecido"