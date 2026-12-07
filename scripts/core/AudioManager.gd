extends Node

## Gerenciador de áudio global - música, SFX, mixagem

@export var master_volume: float = 1.0:
	set(value):
		master_volume = clamp(value, 0.0, 1.0)
		AudioServer.set_bus_volume_db(AudioServer.get_bus_index("Master"), linear_to_db(master_volume))
		settings_changed.emit("audio", "master_volume", master_volume)

@export var music_volume: float = 0.7:
	set(value):
		music_volume = clamp(value, 0.0, 1.0)
		AudioServer.set_bus_volume_db(AudioServer.get_bus_index("Music"), linear_to_db(music_volume))
		settings_changed.emit("audio", "music_volume", music_volume)

@export var sfx_volume: float = 1.0:
	set(value):
		sfx_volume = clamp(value, 0.0, 1.0)
		AudioServer.set_bus_volume_db(AudioServer.get_bus_index("SFX"), linear_to_db(sfx_volume))
		settings_changed.emit("audio", "sfx_volume", sfx_volume)

@export var voice_volume: float = 1.0:
	set(value):
		voice_volume = clamp(value, 0.0, 1.0)
		AudioServer.set_bus_volume_db(AudioServer.get_bus_index("Voice"), linear_to_db(voice_volume))
		settings_changed.emit("audio", "voice_volume", voice_volume)

var current_music: AudioStreamPlayer = null
var music_fade_tween: Tween = null

signal settings_changed(category: String, key: String, value: Variant)
signal music_changed(music_name: String)

static var instance: AudioManager = null

func _ready() -> void:
	if instance == null:
		instance = this
		_setup_audio_buses()
		_load_settings()
	else:
		queue_free()

func _setup_audio_buses() -> void:
	# Cria barramentos se não existirem
	var bus_layout = AudioServer.get_bus_layout()
	
	# Master (já existe por padrão)
	# Music
	if AudioServer.get_bus_index("Music") == -1:
		AudioServer.add_bus(1)
		AudioServer.set_bus_name(1, "Music")
		AudioServer.set_bus_send(1, 0, true) # Envia para Master
	
	# SFX
	if AudioServer.get_bus_index("SFX") == -1:
		AudioServer.add_bus(2)
		AudioServer.set_bus_name(2, "SFX")
		AudioServer.set_bus_send(2, 0, true)
	
	# Voice
	if AudioServer.get_bus_index("Voice") == -1:
		AudioServer.add_bus(3)
		AudioServer.set_bus_name(3, "Voice")
		AudioServer.set_bus_send(3, 0, true)
	
	# Ambience
	if AudioServer.get_bus_index("Ambience") == -1:
		AudioServer.add_bus(4)
		AudioServer.set_bus_name(4, "Ambience")
		AudioServer.set_bus_send(4, 0, true)

func _load_settings() -> void:
	var config = ConfigFile.new()
	if config.load("user://settings.cfg") == OK:
		master_volume = config.get_value("audio", "master_volume", 1.0)
		music_volume = config.get_value("audio", "music_volume", 0.7)
		sfx_volume = config.get_value("audio", "sfx_volume", 1.0)
		voice_volume = config.get_value("audio", "voice_volume", 1.0)

func _save_settings() -> void:
	var config = ConfigFile.new()
	config.set_value("audio", "master_volume", master_volume)
	config.set_value("audio", "music_volume", music_volume)
	config.set_value("audio", "sfx_volume", sfx_volume)
	config.set_value("audio", "voice_volume", voice_volume)
	config.save("user://settings.cfg")

func play_music(music_path: String, fade_time: float = 1.0) -> void:
	if current_music and current_music.playing:
		fade_out_current_music(fade_time)
	
	var music_player = AudioStreamPlayer.new()
	music_player.bus = "Music"
	music_player.stream = load(music_path)
	music_player.autoplay = false
	music_player.loop = true
	add_child(music_player)
	
	current_music = music_player
	music_player.play()
	
	if fade_time > 0:
		music_fade_tween = create_tween()
		music_fade_tween.tween_property(music_player, "volume_db", linear_to_db(music_volume), fade_time)
	else:
		music_player.volume_db = linear_to_db(music_volume)
	
	music_changed.emit(music_path)

func fade_out_current_music(fade_time: float) -> void:
	if not current_music:
		return
	
	if music_fade_tween and music_fade_tween.is_valid():
		music_fade_tween.kill()
	
	music_fade_tween = create_tween()
	music_fade_tween.tween_property(current_music, "volume_db", -80.0, fade_time)
	music_fade_tween.tween_callback(_stop_current_music.bind())

func _stop_current_music() -> void:
	if current_music:
		current_music.stop()
		current_music.queue_free()
		current_music = null

func stop_music(fade_time: float = 1.0) -> void:
	fade_out_current_music(fade_time)

func play_sfx(sfx_path: String, position: Vector3 = Vector3.ZERO, pitch_variance: float = 0.1) -> AudioStreamPlayer3D:
	var sfx_player = AudioStreamPlayer3D.new()
	sfx_player.bus = "SFX"
	sfx_player.stream = load(sfx_path)
	sfx_player.position = position
	sfx_player.pitch_scale = 1.0 + randf_range(-pitch_variance, pitch_variance)
	sfx_player.volume_db = linear_to_db(sfx_volume)
	add_child(sfx_player)
	sfx_player.play()
	
	# Auto-destrói após tocar
	sfx_player.finished.connect(sfx_player.queue_free.bind())
	return sfx_player

func play_sfx_2d(sfx_path: String, pitch_variance: float = 0.1) -> AudioStreamPlayer:
	var sfx_player = AudioStreamPlayer.new()
	sfx_player.bus = "SFX"
	sfx_player.stream = load(sfx_path)
	sfx_player.pitch_scale = 1.0 + randf_range(-pitch_variance, pitch_variance)
	sfx_player.volume_db = linear_to_db(sfx_volume)
	add_child(sfx_player)
	sfx_player.play()
	sfx_player.finished.connect(sfx_player.queue_free.bind())
	return sfx_player

func play_voice(voice_path: String) -> AudioStreamPlayer:
	var voice_player = AudioStreamPlayer.new()
	voice_player.bus = "Voice"
	voice_player.stream = load(voice_path)
	voice_player.volume_db = linear_to_db(voice_volume)
	add_child(voice_player)
	voice_player.play()
	voice_player.finished.connect(voice_player.queue_free.bind())
	return voice_player

func set_master_volume(volume: float) -> void:
	master_volume = volume

func set_music_volume(volume: float) -> void:
	music_volume = volume

func set_sfx_volume(volume: float) -> void:
	sfx_volume = volume

func set_voice_volume(volume: float) -> void:
	voice_volume = volume

func _on_settings_changed(category: String, key: String, value: Variant) -> void:
	_save_settings()