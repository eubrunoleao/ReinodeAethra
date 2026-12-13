extends Node
## Harness de teste do menu de pausa/configurações sem carregar o mundo 3D.
## Rode: godot --path . tools/test_settings.tscn

const PauseMenuUI := preload("res://world/ui/pause_menu.gd")

var _pause

func _ready() -> void:
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color(0.06, 0.09, 0.16)
	environment.ssao_enabled = true
	environment.ssao_intensity = 1.6
	environment.glow_enabled = true
	environment.glow_intensity = 0.65
	environment.glow_bloom = 0.05
	environment.fog_enabled = true
	environment.fog_density = 0.00012
	var we := WorldEnvironment.new()
	we.environment = environment
	add_child(we)

	var sun := DirectionalLight3D.new()
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 320.0
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	add_child(sun)

	# Alvos mínimos de qualidade, sem mapa do mundo carregado.
	var chunks := ChunkManager.new()
	chunks.config = WorldConfig.new()
	add_child(chunks)
	var settlements := SettlementStreamer.new()
	add_child(settlements)
	Graphics.register_world(environment, sun, chunks, settlements)

	_pause = PauseMenuUI.new()
	add_child(_pause)
	_pause.open()
	_pause._show_settings()
