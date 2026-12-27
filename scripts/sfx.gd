extends Node
## Canal central de efeitos sonoros do Reino de Aethra.
##
## Os sons vêm dos pacotes Kenney RPG Audio e Impact Sounds, copiados para
## res://assets/audio/sfx/. Cada ação do jogo pede um id lógico (ex.: "hit_flesh")
## e este autoload escolhe uma variação aleatória, ajusta tom/volume e toca em um
## pool de players (2D para interface, 3D posicional para o mundo).
##
## Tudo passa pelo barramento SFX, então o controle de volume/silêncio das
## Configurações vale para todos os efeitos de uma vez.
##
## Uso:
##   Sfx.play("hit_flesh", global_position)
##   Sfx.play("ui_click")
##   Sfx.play("coins", player.global_position, -2.0)

const RPG_DIR := "res://assets/audio/sfx/rpg/"
const IMPACT_DIR := "res://assets/audio/sfx/impact/"
const BUS := "SFX"

## Quantidade de players simultâneos. Impactos de combate empilham rápido, então
## o pool 3D é maior que o da interface.
const POOL_2D := 14
const POOL_3D := 20

## Catálogo lógico de ações.
## - "sons": arquivos (rpg/... ou impact/...), sorteados a cada toque;
## - "db": volume base em decibéis (o offset de quem chama é somado);
## - "pitch": faixa de variação de tom para não repetir igual.
const LIBRARY := {
	# --- Interface e menus -------------------------------------------------
	"ui_click": {"sons": ["rpg/metalClick"], "db": -9.0, "pitch": [0.97, 1.03]},
	"ui_denied": {"sons": ["rpg/metalClick"], "db": -11.0, "pitch": [0.62, 0.68]},
	"ui_tab": {"sons": ["rpg/bookFlip3"], "db": -12.0, "pitch": [0.95, 1.05]},
	"book_open": {"sons": ["rpg/bookOpen"], "db": -5.0},
	"book_close": {"sons": ["rpg/bookClose"], "db": -5.0},
	"book_flip": {"sons": ["rpg/bookFlip1", "rpg/bookFlip2", "rpg/bookFlip3"], "db": -7.0},
	# --- Itens e mochila ---------------------------------------------------
	"item_pickup": {"sons": ["rpg/handleSmallLeather", "rpg/handleSmallLeather2"], "db": -5.0},
	"item_equip": {"sons": ["rpg/clothBelt", "rpg/clothBelt2"], "db": -5.0},
	"item_move": {"sons": ["rpg/cloth2"], "db": -8.0},
	"item_drop": {"sons": ["rpg/dropLeather"], "db": -6.0},
	"pouch": {"sons": ["rpg/beltHandle1", "rpg/beltHandle2"], "db": -9.0},
	"coins": {"sons": ["rpg/handleCoins", "rpg/handleCoins2"], "db": -3.0, "pitch": [0.95, 1.05]},
	"weapon_draw": {"sons": ["rpg/drawKnife1", "rpg/drawKnife2", "rpg/drawKnife3"], "db": -5.0},
	# --- Passos e locomoção ------------------------------------------------
	"footstep": {"sons": ["rpg/footstep00", "rpg/footstep01", "rpg/footstep02",
		"rpg/footstep03", "rpg/footstep04", "rpg/footstep05", "rpg/footstep06",
		"rpg/footstep07", "rpg/footstep08", "rpg/footstep09"], "db": -13.0,
		"pitch": [0.92, 1.08]},
	"footstep_grass": {"sons": ["impact/footstep_grass_000", "impact/footstep_grass_001",
		"impact/footstep_grass_002", "impact/footstep_grass_003", "impact/footstep_grass_004"],
		"db": -13.0, "pitch": [0.92, 1.08]},
	"footstep_wood": {"sons": ["impact/footstep_wood_000", "impact/footstep_wood_001",
		"impact/footstep_wood_002", "impact/footstep_wood_003", "impact/footstep_wood_004"],
		"db": -13.0, "pitch": [0.92, 1.08]},
	"footstep_stone": {"sons": ["impact/footstep_concrete_000", "impact/footstep_concrete_001",
		"impact/footstep_concrete_002", "impact/footstep_concrete_003", "impact/footstep_concrete_004"],
		"db": -13.0, "pitch": [0.92, 1.08]},
	"footstep_carpet": {"sons": ["impact/footstep_carpet_000", "impact/footstep_carpet_001",
		"impact/footstep_carpet_002", "impact/footstep_carpet_003", "impact/footstep_carpet_004"],
		"db": -14.0, "pitch": [0.92, 1.08]},
	"land": {"sons": ["impact/impactSoft_medium_000", "impact/impactSoft_medium_001",
		"impact/impactSoft_medium_002", "impact/impactSoft_medium_003", "impact/impactSoft_medium_004"],
		"db": -7.0, "pitch": [0.85, 0.95]},
	"jump": {"sons": ["rpg/cloth3"], "db": -13.0, "pitch": [1.05, 1.15]},
	"dash": {"sons": ["rpg/cloth4"], "db": -7.0, "pitch": [1.0, 1.1]},
	# --- Golpes ------------------------------------------------------------
	"swing_light": {"sons": ["rpg/knifeSlice", "rpg/knifeSlice2"], "db": -7.0, "pitch": [0.95, 1.05]},
	"swing_dagger": {"sons": ["rpg/drawKnife1", "rpg/drawKnife2", "rpg/drawKnife3"],
		"db": -9.0, "pitch": [1.05, 1.15]},
	"swing_heavy": {"sons": ["rpg/chop"], "db": -4.0, "pitch": [0.9, 1.0]},
	"swing_fist": {"sons": ["rpg/cloth1"], "db": -9.0, "pitch": [0.95, 1.05]},
	"bow_draw": {"sons": ["rpg/creak1", "rpg/creak2"], "db": -11.0, "pitch": [1.1, 1.2]},
	"cast_magic": {"sons": ["rpg/creak2", "rpg/creak3"], "db": -8.0, "pitch": [1.0, 1.1]},
	# --- Impactos de combate ----------------------------------------------
	"hit_flesh": {"sons": ["impact/impactPunch_medium_000", "impact/impactPunch_medium_001",
		"impact/impactPunch_medium_002", "impact/impactPunch_medium_003", "impact/impactPunch_medium_004"],
		"db": -3.0, "pitch": [0.95, 1.05]},
	"hit_heavy": {"sons": ["impact/impactPunch_heavy_000", "impact/impactPunch_heavy_001",
		"impact/impactPunch_heavy_002", "impact/impactPunch_heavy_003", "impact/impactPunch_heavy_004"],
		"db": -2.0, "pitch": [0.92, 1.0]},
	"hit_metal": {"sons": ["impact/impactMetal_medium_000", "impact/impactMetal_medium_001",
		"impact/impactMetal_medium_002", "impact/impactMetal_medium_003", "impact/impactMetal_medium_004"],
		"db": -5.0, "pitch": [0.95, 1.05]},
	"hit_wood": {"sons": ["impact/impactWood_medium_000", "impact/impactWood_medium_001",
		"impact/impactWood_medium_002", "impact/impactWood_medium_003", "impact/impactWood_medium_004"],
		"db": -5.0, "pitch": [0.95, 1.05]},
	"hit_soft": {"sons": ["impact/impactSoft_medium_000", "impact/impactSoft_medium_001",
		"impact/impactSoft_medium_002", "impact/impactSoft_medium_003", "impact/impactSoft_medium_004"],
		"db": -6.0, "pitch": [0.95, 1.05]},
	"hit_glass": {"sons": ["impact/impactGlass_light_000", "impact/impactGlass_light_001",
		"impact/impactGlass_light_002", "impact/impactGlass_light_003", "impact/impactGlass_light_004"],
		"db": -6.0, "pitch": [0.95, 1.05]},
	"block": {"sons": ["impact/impactPlate_medium_000", "impact/impactPlate_medium_001",
		"impact/impactPlate_medium_002", "impact/impactPlate_medium_003", "impact/impactPlate_medium_004"],
		"db": -4.0, "pitch": [0.95, 1.05]},
	"guard_latch": {"sons": ["rpg/metalLatch"], "db": -8.0, "pitch": [0.95, 1.05]},
	"guard_break": {"sons": ["impact/impactMetal_heavy_000", "impact/impactMetal_heavy_001",
		"impact/impactMetal_heavy_002", "impact/impactMetal_heavy_003", "impact/impactMetal_heavy_004"],
		"db": -1.0, "pitch": [0.9, 1.0]},
	"dodge": {"sons": ["rpg/cloth2"], "db": -9.0, "pitch": [1.05, 1.15]},
	"death": {"sons": ["impact/impactSoft_heavy_000", "impact/impactSoft_heavy_001",
		"impact/impactSoft_heavy_002", "impact/impactSoft_heavy_003", "impact/impactSoft_heavy_004"],
		"db": -4.0, "pitch": [0.85, 0.95]},
	"heal": {"sons": ["impact/impactBell_heavy_000", "impact/impactBell_heavy_001",
		"impact/impactBell_heavy_002"], "db": -18.0, "pitch": [1.25, 1.35]},
	"level_up": {"sons": ["impact/impactBell_heavy_000", "impact/impactBell_heavy_001",
		"impact/impactBell_heavy_002"], "db": -3.0, "pitch": [0.98, 1.02]},
	# --- Ambiente e mundo --------------------------------------------------
	"door_open": {"sons": ["rpg/doorOpen_1", "rpg/doorOpen_2"], "db": -5.0},
	"door_close": {"sons": ["rpg/doorClose_1", "rpg/doorClose_2", "rpg/doorClose_3",
		"rpg/doorClose_4"], "db": -5.0},
	"creak": {"sons": ["rpg/creak1", "rpg/creak2", "rpg/creak3"], "db": -9.0},
	"potion": {"sons": ["rpg/metalPot1", "rpg/metalPot2", "rpg/metalPot3"], "db": -7.0},
	# --- Profissões: pesca, mineração e forja -----------------------------
	"fish_cast": {"sons": ["rpg/cloth4"], "db": -8.0, "pitch": [0.95, 1.05]},
	"fish_bite": {"sons": ["impact/impactGlass_light_000", "impact/impactGlass_light_001",
		"impact/impactGlass_light_002", "impact/impactGlass_light_003", "impact/impactGlass_light_004"],
		"db": -7.0, "pitch": [1.2, 1.35]},
	"fish_reel": {"sons": ["rpg/handleSmallLeather", "rpg/handleSmallLeather2"], "db": -6.0},
	"fish_catch": {"sons": ["rpg/handleCoins"], "db": -4.0, "pitch": [0.95, 1.05]},
	"fish_escape": {"sons": ["rpg/cloth2"], "db": -10.0, "pitch": [0.8, 0.9]},
	"mine_strike": {"sons": ["impact/impactMining_000", "impact/impactMining_001",
		"impact/impactMining_002", "impact/impactMining_003", "impact/impactMining_004"],
		"db": -3.0, "pitch": [0.9, 1.05]},
	"forge_hammer": {"sons": ["impact/impactMetal_heavy_000", "impact/impactMetal_heavy_001",
		"impact/impactMetal_heavy_002", "impact/impactMetal_heavy_003", "impact/impactMetal_heavy_004"],
		"db": -2.0, "pitch": [0.95, 1.05]},
	"forge_melt": {"sons": ["rpg/metalPot2"], "db": -5.0},
	"forge_brew": {"sons": ["rpg/metalPot1", "rpg/metalPot3"], "db": -6.0, "pitch": [0.95, 1.05]},
	"cook": {"sons": ["rpg/metalPot1", "rpg/metalPot2", "rpg/metalPot3"], "db": -6.0, "pitch": [0.95, 1.05]},
	# --- Montaria e navegação ---------------------------------------------
	"mount": {"sons": ["rpg/clothBelt", "rpg/dropLeather"], "db": -6.0},
	"dismount": {"sons": ["rpg/dropLeather"], "db": -7.0},
	"harness": {"sons": ["rpg/beltHandle1", "rpg/beltHandle2"], "db": -8.0, "pitch": [0.92, 1.0]},
	"boat_creak": {"sons": ["rpg/creak1", "rpg/creak2", "rpg/creak3"], "db": -8.0, "pitch": [0.9, 1.0]},
	"sail_cloth": {"sons": ["rpg/cloth1", "rpg/cloth4"], "db": -8.0, "pitch": [0.95, 1.05]},
	# --- Acampamento -------------------------------------------------------
	"camp_pitch": {"sons": ["rpg/chop", "rpg/cloth1"], "db": -5.0},
	"camp_pack": {"sons": ["rpg/cloth3"], "db": -8.0},
	"campfire": {"sons": ["rpg/creak1", "rpg/creak2"], "db": -12.0, "pitch": [0.85, 0.95]},
	# --- Modais e leitura ---------------------------------------------------
	"page_place": {"sons": ["rpg/bookPlace1", "rpg/bookPlace2", "rpg/bookPlace3"], "db": -9.0},
	"dialogue_open": {"sons": ["rpg/bookOpen"], "db": -8.0, "pitch": [1.05, 1.15]},
	"dialogue_close": {"sons": ["rpg/bookClose"], "db": -9.0, "pitch": [1.05, 1.15]},
	# --- Mundo: pontes, eventos e arena ------------------------------------
	"bridge_hit": {"sons": ["impact/impactWood_heavy_000", "impact/impactWood_heavy_001",
		"impact/impactWood_heavy_002", "impact/impactWood_heavy_003", "impact/impactWood_heavy_004"],
		"db": -3.0, "pitch": [0.9, 1.0]},
	"collapse": {"sons": ["impact/impactPlank_medium_000", "impact/impactPlank_medium_001",
		"impact/impactPlank_medium_002", "impact/impactPlank_medium_003", "impact/impactPlank_medium_004"],
		"db": 0.0, "pitch": [0.82, 0.92]},
	"bridge_rebuild": {"sons": ["impact/impactWood_medium_000", "impact/impactWood_medium_001",
		"impact/impactWood_medium_002", "impact/impactWood_medium_003", "impact/impactWood_medium_004"],
		"db": -4.0},
	"event_bell": {"sons": ["impact/impactBell_heavy_000", "impact/impactBell_heavy_001",
		"impact/impactBell_heavy_002"], "db": -10.0, "pitch": [0.95, 1.02]},
	"arena_gong": {"sons": ["impact/impactBell_heavy_000", "impact/impactBell_heavy_001",
		"impact/impactBell_heavy_002"], "db": -2.0, "pitch": [0.9, 0.95]},
	"death_toll": {"sons": ["impact/impactBell_heavy_000", "impact/impactBell_heavy_001",
		"impact/impactBell_heavy_002"], "db": -8.0, "pitch": [0.7, 0.78]},
}

var _streams: Dictionary = {}
var _pool_2d: Array[AudioStreamPlayer] = []
var _pool_3d: Array[AudioStreamPlayer3D] = []
var _next_2d := 0
var _next_3d := 0
var _rng := RandomNumberGenerator.new()

func _ready() -> void:
	_rng.randomize()
	_build_pools()
	get_tree().node_added.connect(_on_node_added)

## Cliques de qualquer BaseButton da cena ganham o som de interface
## automaticamente, inclusive os botões criados por código.
func _on_node_added(node: Node) -> void:
	if node is BaseButton:
		(node as BaseButton).pressed.connect(_on_button_pressed)

func _on_button_pressed() -> void:
	play("ui_click")

func _build_pools() -> void:
	var bus := BUS if AudioServer.get_bus_index(BUS) != -1 else "Master"
	for i in POOL_2D:
		var player := AudioStreamPlayer.new()
		player.bus = bus
		add_child(player)
		_pool_2d.append(player)
	for i in POOL_3D:
		var spatial := AudioStreamPlayer3D.new()
		spatial.bus = bus
		spatial.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
		spatial.unit_size = 8.0
		spatial.max_distance = 70.0
		add_child(spatial)
		_pool_3d.append(spatial)

## Toca um efeito do catálogo. position finita = som posicional no mundo;
## omitida = som 2D (interface). volume_offset ajusta o volume base do id e
## pitch_scale multiplica a variação aleatória.
func play(id: String, position := Vector3.INF, volume_offset := 0.0, pitch_scale := 1.0) -> void:
	var def: Dictionary = LIBRARY.get(id, {})
	if def.is_empty():
		return
	var sounds: Array = def.get("sons", [])
	if sounds.is_empty():
		return
	var stream := _stream_for(str(sounds[_rng.randi_range(0, sounds.size() - 1)]))
	if stream == null:
		return
	var pitch_range: Array = def.get("pitch", [1.0, 1.0])
	var final_pitch := pitch_scale * _rng.randf_range(float(pitch_range[0]), float(pitch_range[1]))
	var final_db := float(def.get("db", 0.0)) + volume_offset
	if position.is_finite():
		var spatial := _take_3d()
		spatial.global_position = position
		spatial.stream = stream
		spatial.pitch_scale = final_pitch
		spatial.volume_db = final_db
		spatial.play()
	else:
		var player := _take_2d()
		player.stream = stream
		player.pitch_scale = final_pitch
		player.volume_db = final_db
		player.play()

func _take_2d() -> AudioStreamPlayer:
	for i in _pool_2d.size():
		var index := (_next_2d + i) % _pool_2d.size()
		if not _pool_2d[index].playing:
			_next_2d = (index + 1) % _pool_2d.size()
			return _pool_2d[index]
	var fallback := _pool_2d[_next_2d]
	_next_2d = (_next_2d + 1) % _pool_2d.size()
	return fallback

func _take_3d() -> AudioStreamPlayer3D:
	for i in _pool_3d.size():
		var index := (_next_3d + i) % _pool_3d.size()
		if not _pool_3d[index].playing:
			_next_3d = (index + 1) % _pool_3d.size()
			return _pool_3d[index]
	var fallback := _pool_3d[_next_3d]
	_next_3d = (_next_3d + 1) % _pool_3d.size()
	return fallback

## Carrega e memoriza o áudio. Se o arquivo ainda não passou pela importação do
## editor, lê o .ogg cru em tempo de execução (funciona no editor/desktop).
func _stream_for(file: String) -> AudioStream:
	if _streams.has(file):
		return _streams[file]
	var path := _path_for(file)
	var stream: AudioStream = null
	if ResourceLoader.exists(path):
		stream = load(path) as AudioStream
	elif FileAccess.file_exists(path) and path.ends_with(".ogg"):
		stream = AudioStreamOggVorbis.load_from_file(path)
	_streams[file] = stream
	return stream

func _path_for(file: String) -> String:
	if file.begins_with("rpg/"):
		return RPG_DIR + file.trim_prefix("rpg/") + ".ogg"
	if file.begins_with("impact/"):
		return IMPACT_DIR + file.trim_prefix("impact/") + ".ogg"
	return file
