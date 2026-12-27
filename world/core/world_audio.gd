class_name WorldAudio
extends Node
## Paisagem sonora procedural e dinâmica de Aethra (zero arquivos externos obrigatórios):
## - Camadas contínuas (bus SFX): vento, chuva, rios/lago/mar e vulcão/magma
## - Eventos naturais espaçados (bus SFX): trovões sincronizados, pássaros, grilos, sapos e sinos do véu
## - Atmosfera musical sutil por território (bus Music): pads harmônicos com crossfade suave
## Respeita integralmente os sliders e mutes de Música/SFX em Settings.

const NOISE_RATE := 16000
const TONE_RATE := 22050
const SILENT_DB := -60.0

## Acordes harmônicos sutis (Hz) para cada território + temas adaptativos de barco e combate.
const BIOME_CHORDS := {
	&"humano":     [146.83, 220.00, 293.66, 369.99], # Ré maior aberto (pastoral)
	&"elfo":       [196.00, 293.66, 392.00, 493.88], # Sol lídio (etéreo)
	&"anao":       [98.00,  146.83, 196.00, 220.00], # Sol grave em quinta (monumental)
	&"orc":        [110.00, 164.81, 196.00, 261.63], # Lá menor terroso
	&"draconiano": [82.41,  123.47, 164.81, 174.61], # Mi frígio vulcânico
	&"sombrio":    [92.50,  138.59, 185.00, 220.00], # Fá# menor crepuscular
	&"sailing":    [164.81, 246.94, 329.63, 415.30], # Mi maior náutico brilhante
	&"combat":     [73.42,  110.00, 146.83, 174.61], # Ré menor bélico com tambores
}

const BIOME_MELODIES := {
	&"humano":     [293.66, 369.99, 440.00, 369.99, 493.88, 440.00, 369.99, 293.66],
	&"elfo":       [392.00, 493.88, 587.33, 739.99, 587.33, 493.88, 440.00, 392.00],
	&"anao":       [196.00, 220.00, 293.66, 220.00, 196.00, 146.83, 196.00, 220.00],
	&"orc":        [220.00, 261.63, 220.00, 196.00, 164.81, 196.00, 220.00, 164.81],
	&"draconiano": [164.81, 174.61, 220.00, 246.94, 220.00, 174.61, 164.81, 123.47],
	&"sombrio":    [277.18, 329.63, 277.18, 246.94, 220.00, 246.94, 277.18, 185.00],
	&"sailing":    [329.63, 415.30, 493.88, 659.25, 493.88, 415.30, 493.88, 329.63],
	&"combat":     [146.83, 174.61, 220.00, 174.61, 233.08, 220.00, 174.61, 146.83],
}

var world_map: WorldMap
var target: Node3D
var atmosphere

var _sfx_bus := "Master"
var _music_bus := "Master"

var _wind_player: AudioStreamPlayer
var _rain_player: AudioStreamPlayer
var _water_player: AudioStreamPlayer
var _magma_player: AudioStreamPlayer
var _town_player: AudioStreamPlayer
var _thunder_player: AudioStreamPlayer
var _nature_player: AudioStreamPlayer
var _combat_sfx_players: Array[AudioStreamPlayer] = []
var _combat_sfx_idx: int = 0

var _pad_players: Array[AudioStreamPlayer] = []
var _active_pad_idx: int = 0
var _pad_cache: Dictionary = {}   # StringName -> AudioStreamWAV
var _current_pad_biome: StringName = &""

var _sfx_bird: AudioStreamWAV
var _sfx_cricket: AudioStreamWAV
var _sfx_frog: AudioStreamWAV
var _sfx_shadow_chime: AudioStreamWAV
var _sfx_rooster: AudioStreamWAV
var _sfx_anvil: AudioStreamWAV
var _sfx_seagull: AudioStreamWAV
var _sfx_owl: AudioStreamWAV
var _sfx_thunder: AudioStreamWAV
var _sfx_combat: Dictionary = {}

var _rng := RandomNumberGenerator.new()
var _sample_timer: float = 0.0
var _nature_timer: float = 3.5

var _target_wind: float = 0.15
var _target_rain: float = 0.0
var _target_water: float = 0.0
var _target_magma: float = 0.0
var _target_town: float = 0.0
var _cur_wind: float = 0.0
var _cur_rain: float = 0.0
var _cur_water: float = 0.0
var _cur_magma: float = 0.0
var _cur_town: float = 0.0
var _in_settlement: bool = false
var _pad_blend: float = 1.0
var _combat_timer: float = 0.0

func setup(p_map: WorldMap, p_target: Node3D, p_atmo) -> void:
	world_map = p_map
	target = p_target
	atmosphere = p_atmo
	_rng.randomize()
	add_to_group("combat_music_listener")
	_sfx_bus = "SFX" if AudioServer.get_bus_index("SFX") != -1 else "Master"
	_music_bus = "Music" if AudioServer.get_bus_index("Music") != -1 else "Master"

	_build_loop_players()
	_build_oneshot_streams()
	_build_pad_players()

	if atmosphere != null and atmosphere.has_signal("thunder_struck"):
		atmosphere.thunder_struck.connect(_on_thunder_struck)
	_evaluate_environment()

## Chamado pelo combate/monstros para ativar a trilha musical de batalha por alguns segundos.
func notify_combat() -> void:
	_combat_timer = 6.5

## Toca efeitos sonoros procedurais de golpe/impacto/bloqueio no bus SFX.
func play_combat_sfx(kind: String) -> void:
	if _combat_sfx_players.is_empty():
		return
	var stream: AudioStreamWAV = _sfx_combat.get(kind, null)
	if stream == null:
		return
	var p := _combat_sfx_players[_combat_sfx_idx % _combat_sfx_players.size()]
	_combat_sfx_idx += 1
	p.stream = stream
	p.pitch_scale = _rng.randf_range(0.90, 1.12)
	var vol := 0.46 if (kind == "golem_slam" or kind == "golem_roar") else (
		0.36 if (kind == "monster_hit" or kind == "monster_fire" or kind == "golem_throw") else (
		0.30 if kind == "block" else 0.22))
	_set_linear_volume(p, vol)
	p.play()

func _build_loop_players() -> void:
	_wind_player = _make_loop_player("SomVento", _synth_filtered_noise(2.4, 0.08, 0.0, 0.42), _sfx_bus)
	_rain_player = _make_loop_player("SomChuva", _synth_filtered_noise(2.2, 0.48, 0.10, 0.28), _sfx_bus)
	_water_player = _make_loop_player("SomAgua", _synth_water_loop(2.6), _sfx_bus)
	_magma_player = _make_loop_player("SomMagma", _synth_magma_loop(2.6), _sfx_bus)
	_town_player = _make_loop_player("SomVila", _synth_town_murmur(3.2), _sfx_bus)

func _build_oneshot_streams() -> void:
	_thunder_player = AudioStreamPlayer.new()
	_thunder_player.name = "SomTrovao"
	_thunder_player.bus = _sfx_bus
	add_child(_thunder_player)

	_nature_player = AudioStreamPlayer.new()
	_nature_player.name = "SomFauna"
	_nature_player.bus = _sfx_bus
	add_child(_nature_player)

	_sfx_thunder = _synth_thunder(2.6)
	_sfx_bird = _synth_bird_chirp()
	_sfx_cricket = _synth_cricket_pulse()
	_sfx_frog = _synth_frog_croak()
	_sfx_shadow_chime = _synth_shadow_chime()
	_sfx_rooster = _synth_rooster_crow()
	_sfx_anvil = _synth_anvil_clink()
	_sfx_seagull = _synth_seagull_call()
	_sfx_owl = _synth_owl_hoot()

	_combat_sfx_players.clear()
	for i in 3:
		var cp := AudioStreamPlayer.new()
		cp.name = "SomCombate_%d" % i
		cp.bus = _sfx_bus
		add_child(cp)
		_combat_sfx_players.append(cp)
	_sfx_combat = {
		"monster_swing": _synth_swing(),
		"monster_hit": _synth_impact(),
		"monster_fire": _synth_fire_hit(),
		"block": _synth_block_clank(),
		"golem_slam": _synth_golem_slam(),
		"golem_roar": _synth_golem_roar(),
		"golem_throw": _synth_golem_throw(),
	}

func _build_pad_players() -> void:
	_pad_players.clear()
	for i in 2:
		var p := AudioStreamPlayer.new()
		p.name = "PadBioma_%d" % i
		p.bus = _music_bus
		p.volume_db = SILENT_DB
		add_child(p)
		_pad_players.append(p)

func _make_loop_player(p_name: String, stream: AudioStreamWAV, bus_name: String) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.name = p_name
	p.bus = bus_name
	p.stream = stream
	p.volume_db = SILENT_DB
	add_child(p)
	p.play()
	return p

func _process(delta: float) -> void:
	if target == null or world_map == null:
		return

	if _combat_timer > 0.0:
		_combat_timer = maxf(_combat_timer - delta, 0.0)

	_sample_timer += delta
	if _sample_timer >= 0.35:
		_sample_timer = 0.0
		_evaluate_environment()

	var smooth := clampf(delta * 2.2, 0.0, 1.0)
	_cur_wind = lerpf(_cur_wind, _target_wind, smooth)
	_cur_rain = lerpf(_cur_rain, _target_rain, smooth)
	_cur_water = lerpf(_cur_water, _target_water, smooth)
	_cur_magma = lerpf(_cur_magma, _target_magma, smooth)
	_cur_town = lerpf(_cur_town, _target_town, smooth)

	_set_linear_volume(_wind_player, _cur_wind * 0.24)
	_set_linear_volume(_rain_player, _cur_rain * 0.20)
	_set_linear_volume(_water_player, _cur_water * 0.22)
	_set_linear_volume(_magma_player, _cur_magma * 0.24)
	_set_linear_volume(_town_player, _cur_town * 0.14)

	# Crossfade suave entre pads musicais ao mudar de território.
	if _pad_blend < 1.0:
		_pad_blend = minf(_pad_blend + delta * 0.30, 1.0)
		var active_p := _pad_players[_active_pad_idx]
		var prev_p := _pad_players[1 - _active_pad_idx]
		_set_linear_volume(active_p, _pad_blend * 0.11)
		_set_linear_volume(prev_p, (1.0 - _pad_blend) * 0.11)
		if _pad_blend >= 1.0 and prev_p.playing:
			prev_p.stop()

	# Chamados esparsos da natureza (pássaros, grilos, sapos, vento sombrio).
	_nature_timer -= delta
	if _nature_timer <= 0.0:
		_trigger_nature_call()

func _evaluate_environment() -> void:
	var pos := target.global_position
	var p2 := Vector2(pos.x, pos.z)
	var bid: StringName = atmosphere.current_biome_id() if atmosphere != null else world_map.get_biome_id(pos.x, pos.z)

	# 1. Vento: cresce com altitude (Montanhas dos Anões) e com rajadas do clima.
	var alt_wind := clampf((pos.y - 55.0) / 180.0, 0.0, 1.0)
	var weather_wind: float = atmosphere.wind_intensity() if atmosphere != null else 0.15
	_target_wind = clampf(0.14 + alt_wind * 0.48 + weather_wind * 0.62, 0.10, 1.0)

	# 2. Chuva: só toca quando há chuva líquida (não toca som de chuva em nevasca ou cinzas).
	var rain_v: float = atmosphere.rain_intensity() if atmosphere != null else 0.0
	var liquid_rain := rain_v > 0.02 and (atmosphere == null or not atmosphere.is_snow_biome()) and bid != &"draconiano"
	_target_rain = rain_v if liquid_rain else 0.0

	# 3. Água: proximidade da costa oceânica, Lago Central ou rios de água.
	var water_prox := 0.0
	var gh := world_map.get_height_fast(pos.x, pos.z)
	if gh < 14.0:
		water_prox = maxf(water_prox, clampf((14.0 - gh) / 14.0, 0.0, 1.0) * 0.78)
	var lake_c: Vector2 = world_map.lake.get("centro", Vector2(0.0, -150.0))
	var lake_r := world_map.lake_radius_at(pos.x, pos.z)
	var d_lake := absf(p2.distance_to(lake_c) - lake_r)
	if p2.distance_to(lake_c) < lake_r + 70.0:
		water_prox = maxf(water_prox, clampf(1.0 - d_lake / 70.0, 0.0, 1.0) * 0.85)
	for river in world_map.rivers:
		var is_mag := StringName(river["tipo"]) == &"magma"
		var near_d := _dist_to_polyline(p2, river["pontos"])
		var rw: float = float(river["largura"])
		if is_mag:
			continue
		if near_d < rw + 55.0:
			water_prox = maxf(water_prox, clampf(1.0 - maxf(near_d - rw * 0.5, 0.0) / 55.0, 0.0, 1.0))
	# 3b. Reforço sonoro próximo às 4 Cachoeiras 3D (som forte de queda d'água!).
	for wf in WaterwaysBuilder.waterfall_spots():
		var wfd := p2.distance_to(wf["pos"] as Vector2)
		if wfd < 240.0:
			water_prox = maxf(water_prox, clampf(1.0 - wfd / 240.0, 0.0, 1.0) * 1.45)
	_target_water = water_prox

	# 4. Magma / Vulcão de Ragnar.
	var magma_prox := 0.0
	var dv := p2.distance_to(Vector2(3400.0, 2300.0))
	if dv < 920.0:
		magma_prox = maxf(magma_prox, clampf(1.0 - dv / 920.0, 0.0, 1.0))
	for river in world_map.rivers:
		if StringName(river["tipo"]) != &"magma":
			continue
		var near_m := _dist_to_polyline(p2, river["pontos"])
		if near_m < 75.0:
			magma_prox = maxf(magma_prox, clampf(1.0 - near_m / 75.0, 0.0, 1.0))
	_target_magma = magma_prox

	# 4b. Vida urbana suave (murmúrio de praça/mercado ao entrar em cidades, vilas e aldeias).
	_in_settlement = world_map.is_in_settlement(pos.x, pos.z)
	var is_late_night := atmosphere != null and atmosphere.night_factor() > 0.65
	_target_town = (0.35 if is_late_night else 0.95) if _in_settlement else 0.0

	# 5. Trilha musical adaptativa: Combate > Navegação no Barco > Território atual.
	var want_theme: StringName = bid
	if _combat_timer > 0.0:
		want_theme = &"combat"
	elif target != null and bool(target.get("sailing")):
		want_theme = &"sailing"
	if want_theme != _current_pad_biome:
		_switch_biome_pad(want_theme)

func _switch_biome_pad(bid: StringName) -> void:
	_current_pad_biome = bid
	if _pad_players.size() < 2:
		return
	var stream: AudioStreamWAV = _pad_cache.get(bid, null)
	if stream == null:
		var freqs: Array = BIOME_CHORDS.get(bid, BIOME_CHORDS[&"humano"])
		var mel: Array = BIOME_MELODIES.get(bid, BIOME_MELODIES[&"humano"])
		stream = _synth_adaptive_theme(bid, freqs, mel, 4.8)
		_pad_cache[bid] = stream
	_active_pad_idx = 1 - _active_pad_idx
	var next_p := _pad_players[_active_pad_idx]
	next_p.stream = stream
	next_p.volume_db = SILENT_DB
	next_p.play()
	_pad_blend = 0.0

func _on_thunder_struck(intensity: float) -> void:
	if _thunder_player == null or _sfx_thunder == null:
		return
	_thunder_player.stream = _sfx_thunder
	_thunder_player.pitch_scale = _rng.randf_range(0.84, 1.12)
	_set_linear_volume(_thunder_player, clampf(intensity, 0.4, 1.0) * 0.42)
	_thunder_player.play()

func _trigger_nature_call() -> void:
	var tod := WorldAtmosphere.global_time_of_day
	var is_dawn := tod >= 0.21 and tod <= 0.34
	_nature_timer = _rng.randf_range(2.8, 6.2) if is_dawn else _rng.randf_range(3.6, 8.8)
	if _nature_player == null or _nature_player.playing or atmosphere == null:
		return
	if atmosphere.storm_intensity() > 0.45:
		return
	var bid: StringName = atmosphere.current_biome_id()
	var is_night: bool = atmosphere.night_factor() > 0.45
	var stream: AudioStreamWAV = null
	var vol := 0.10
	var pitch := _rng.randf_range(0.90, 1.14)

	# Sons vivos de vilarejo: galo ao amanhecer e bigorna de ferreiro durante o dia!
	if _in_settlement and not is_night:
		if is_dawn and _rng.randf() < 0.42:
			stream = _sfx_rooster
			vol = 0.13
			pitch = _rng.randf_range(0.92, 1.08)
		elif _rng.randf() < 0.38:
			stream = _sfx_anvil
			vol = 0.10
			pitch = _rng.randf_range(0.88, 1.15)

	# Gaivotas perto do mar e do Lago Central durante o dia!
	if stream == null and not is_night and _target_water > 0.40 and atmosphere.rain_intensity() < 0.35 and _rng.randf() < 0.45:
		stream = _sfx_seagull
		vol = 0.10
		pitch = _rng.randf_range(0.88, 1.12)

	if stream == null:
		match bid:
			&"humano", &"elfo":
				if is_night:
					stream = _sfx_owl if _rng.randf() < 0.28 else _sfx_cricket
					vol = 0.09
				elif atmosphere.rain_intensity() < 0.3:
					stream = _sfx_bird
					vol = 0.12
			&"orc":
				stream = _sfx_frog
				vol = 0.12
				pitch = _rng.randf_range(0.82, 1.08)
			&"sombrio":
				stream = _sfx_owl if (is_night and _rng.randf() < 0.35) else _sfx_shadow_chime
				vol = 0.10
				pitch = _rng.randf_range(0.86, 1.12)
			&"anao":
				if is_night:
					stream = _sfx_owl
					vol = 0.09
				elif _in_settlement:
					stream = _sfx_anvil
					vol = 0.12
				else:
					return
			_:
				return
	if stream == null:
		return
	_nature_player.stream = stream
	_nature_player.pitch_scale = pitch
	_set_linear_volume(_nature_player, vol)
	_nature_player.play()

static func _set_linear_volume(player: AudioStreamPlayer, linear: float) -> void:
	if player == null:
		return
	if linear <= 0.0015:
		player.volume_db = SILENT_DB
	else:
		player.volume_db = linear_to_db(linear)

static func _dist_to_polyline(p: Vector2, pts: PackedVector2Array) -> float:
	var best := INF
	for i in range(pts.size() - 1):
		var a := pts[i]
		var b := pts[i + 1]
		var ab := b - a
		var t := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 0.0001), 0.0, 1.0)
		var d := p.distance_to(a + ab * t)
		if d < best:
			best = d
	return best

# --- Síntese procedural limpa (16-bit WAV com crossfade sem cliques) ---------

func _synth_filtered_noise(dur: float, lp_alpha: float, hp_alpha: float, gain: float) -> AudioStreamWAV:
	var count := int(dur * float(NOISE_RATE))
	var fade := int(0.32 * float(NOISE_RATE))
	var raw := PackedFloat32Array()
	raw.resize(count + fade)
	var lp := 0.0
	var hp := 0.0
	var lfo_rate := TAU / dur
	for i in count + fade:
		var white := _rng.randf_range(-1.0, 1.0)
		lp += (white - lp) * lp_alpha
		var sample := lp
		if hp_alpha > 0.001:
			hp += (lp - hp) * hp_alpha
			sample = lp - hp
		var swell := 0.82 + 0.18 * sin(float(i) / float(NOISE_RATE) * lfo_rate)
		raw[i] = clampf(sample * gain * swell, -0.95, 0.95)
	return _pack_loop_wav(raw, count, fade, NOISE_RATE)

func _synth_water_loop(dur: float) -> AudioStreamWAV:
	var count := int(dur * float(NOISE_RATE))
	var fade := int(0.35 * float(NOISE_RATE))
	var raw := PackedFloat32Array()
	raw.resize(count + fade)
	var lp1 := 0.0
	var lp2 := 0.0
	var wave_f := TAU * 2.0 / dur
	for i in count + fade:
		var t := float(i) / float(NOISE_RATE)
		var white := _rng.randf_range(-1.0, 1.0)
		lp1 += (white - lp1) * 0.24
		lp2 += (lp1 - lp2) * 0.12
		var mod := 0.72 + 0.28 * sin(t * wave_f)
		raw[i] = clampf((lp1 * 0.45 + lp2 * 0.55) * 0.52 * mod, -0.95, 0.95)
	return _pack_loop_wav(raw, count, fade, NOISE_RATE)

func _synth_magma_loop(dur: float) -> AudioStreamWAV:
	var count := int(dur * float(NOISE_RATE))
	var fade := int(0.35 * float(NOISE_RATE))
	var raw := PackedFloat32Array()
	raw.resize(count + fade)
	var lp := 0.0
	var rumble_f := TAU * 1.0 / dur
	for i in count + fade:
		var t := float(i) / float(NOISE_RATE)
		var white := _rng.randf_range(-1.0, 1.0)
		lp += (white - lp) * 0.045
		var sub := sin(TAU * 46.0 * t) * 0.22 + sin(TAU * 69.0 * t) * 0.12
		var pulse := 0.76 + 0.24 * sin(t * rumble_f * 2.0)
		raw[i] = clampf((lp * 1.35 + sub) * 0.46 * pulse, -0.95, 0.95)
	return _pack_loop_wav(raw, count, fade, NOISE_RATE)

func _synth_adaptive_theme(theme_id: StringName, freqs: Array, melody: Array, dur: float) -> AudioStreamWAV:
	var count := int(dur * float(TONE_RATE))
	var fade := int(0.45 * float(TONE_RATE))
	var raw := PackedFloat32Array()
	raw.resize(count + fade)
	var inv_n := 1.0 / float(maxi(freqs.size(), 1))
	var is_combat := theme_id == &"combat"
	var is_sail := theme_id == &"sailing"
	var note_dur := dur / float(maxi(melody.size(), 1))
	for i in count + fade:
		var t := float(i) / float(TONE_RATE)
		# Camada 1: pad harmônico quente
		var acc := 0.0
		for k in freqs.size():
			var f: float = float(freqs[k])
			var detune := 1.0 + 0.0022 * sin(t * (0.4 + float(k) * 0.17))
			acc += sin(TAU * f * detune * t) * (1.0 - float(k) * 0.12)
		var pad := acc * inv_n * (0.34 if is_combat else 0.36) * (0.86 + 0.14 * sin(TAU * t / dur))

		# Camada 2: melodia dedilhada (harpa/alaúde/sino) própria de cada reino ou mar
		var t_loop := fmod(t, dur)
		var n_idx := clampi(int(t_loop / note_dur), 0, melody.size() - 1)
		var n_local := fmod(t_loop, note_dur)
		var mf: float = float(melody[n_idx])
		var env := smoothstep(0.0, 0.025, n_local) * exp(-n_local * (5.2 if is_combat else (3.6 if is_sail else 2.8)))
		var pluck := (sin(TAU * mf * t) * 0.72 + sin(TAU * mf * 2.0 * t) * 0.22 + sin(TAU * mf * 3.0 * t) * 0.06) * env * (0.28 if is_sail else 0.20)

		# Camada 3: percussão de tambor de guerra apenas no tema de combate
		var drum := 0.0
		if is_combat:
			var beat_t := fmod(t, 0.40)
			var d_env := exp(-beat_t * 14.0)
			drum = sin(TAU * lerpf(92.0, 44.0, minf(beat_t * 6.0, 1.0)) * beat_t) * d_env * 0.32

		raw[i] = clampf(pad + pluck + drum, -0.92, 0.92)
	return _pack_loop_wav(raw, count, fade, TONE_RATE)

func _synth_thunder(dur: float) -> AudioStreamWAV:
	var count := int(dur * float(NOISE_RATE))
	var raw := PackedFloat32Array()
	raw.resize(count)
	var lp := 0.0
	for i in count:
		var t := float(i) / float(NOISE_RATE)
		var frac := float(i) / float(count)
		var white := _rng.randf_range(-1.0, 1.0)
		lp += (white - lp) * lerpf(0.14, 0.035, frac)
		var env_a := smoothstep(0.0, 0.04, frac) * exp(-frac * 3.1)
		var env_b := exp(-pow((frac - 0.22) / 0.12, 2.0)) * 0.65
		var sub := sin(TAU * lerpf(58.0, 32.0, frac) * t) * 0.25
		raw[i] = clampf((lp * 2.2 + sub) * (env_a + env_b) * 0.65, -0.95, 0.95)
	return _pack_oneshot_wav(raw, NOISE_RATE)

func _synth_bird_chirp() -> AudioStreamWAV:
	var dur := 0.42
	var count := int(dur * float(TONE_RATE))
	var raw := PackedFloat32Array()
	raw.resize(count)
	var phase := 0.0
	for i in count:
		var t := float(i) / float(TONE_RATE)
		var env := 0.0
		var freq := 2100.0
		if t < 0.14:
			var u := t / 0.14
			env = sin(PI * u)
			freq = lerpf(1950.0, 2850.0, u)
		elif t > 0.21 and t < 0.37:
			var u := (t - 0.21) / 0.16
			env = sin(PI * u) * 0.85
			freq = lerpf(2750.0, 2250.0, u)
		phase += TAU * freq / float(TONE_RATE)
		raw[i] = sin(phase) * env * 0.38
	return _pack_oneshot_wav(raw, TONE_RATE)

func _synth_cricket_pulse() -> AudioStreamWAV:
	var dur := 0.55
	var count := int(dur * float(TONE_RATE))
	var raw := PackedFloat32Array()
	raw.resize(count)
	for i in count:
		var t := float(i) / float(TONE_RATE)
		var pulse := maxf(sin(TAU * 11.0 * t), 0.0)
		var env := sin(PI * (t / dur))
		raw[i] = sin(TAU * 3850.0 * t) * pulse * env * 0.22
	return _pack_oneshot_wav(raw, TONE_RATE)

func _synth_frog_croak() -> AudioStreamWAV:
	var dur := 0.36
	var count := int(dur * float(TONE_RATE))
	var raw := PackedFloat32Array()
	raw.resize(count)
	var phase := 0.0
	for i in count:
		var u := float(i) / float(count)
		var env := sin(PI * u) * (0.65 + 0.35 * sin(TAU * 22.0 * u))
		var freq := lerpf(135.0, 215.0, smoothstep(0.0, 0.7, u))
		phase += TAU * freq / float(TONE_RATE)
		raw[i] = (sin(phase) * 0.75 + sin(phase * 2.0) * 0.25) * env * 0.36
	return _pack_oneshot_wav(raw, TONE_RATE)

func _synth_shadow_chime() -> AudioStreamWAV:
	var dur := 1.4
	var count := int(dur * float(TONE_RATE))
	var raw := PackedFloat32Array()
	raw.resize(count)
	for i in count:
		var t := float(i) / float(TONE_RATE)
		var u := t / dur
		var env := smoothstep(0.0, 0.06, u) * exp(-u * 3.8)
		var tone := sin(TAU * 554.37 * t) * 0.6 + sin(TAU * 830.61 * t) * 0.28 + sin(TAU * 1108.73 * t) * 0.12
		raw[i] = tone * env * 0.30
	return _pack_oneshot_wav(raw, TONE_RATE)

func _synth_town_murmur(dur: float) -> AudioStreamWAV:
	var count := int(dur * float(NOISE_RATE))
	var fade := int(0.35 * float(NOISE_RATE))
	var raw := PackedFloat32Array()
	raw.resize(count + fade)
	var lp := 0.0
	var hp := 0.0
	for i in count + fade:
		var t := float(i) / float(NOISE_RATE)
		var white := _rng.randf_range(-1.0, 1.0)
		lp += (white - lp) * 0.16
		hp += (lp - hp) * 0.04
		var band := lp - hp
		var voice_mod := 0.65 + 0.35 * sin(TAU * 1.4 * t) * cos(TAU * 0.65 * t)
		var warmth := sin(TAU * 220.0 * t) * 0.06 + sin(TAU * 330.0 * t) * 0.04
		raw[i] = clampf((band * 1.55 + warmth) * 0.36 * voice_mod, -0.95, 0.95)
	return _pack_loop_wav(raw, count, fade, NOISE_RATE)

func _synth_rooster_crow() -> AudioStreamWAV:
	var dur := 0.95
	var count := int(dur * float(TONE_RATE))
	var raw := PackedFloat32Array()
	raw.resize(count)
	var phase := 0.0
	for i in count:
		var t := float(i) / float(TONE_RATE)
		var env := 0.0
		var freq := 820.0
		if t < 0.16:
			var u := t / 0.16
			env = sin(PI * u) * 0.72
			freq = lerpf(720.0, 1080.0, u)
		elif t > 0.22 and t < 0.36:
			var u := (t - 0.22) / 0.14
			env = sin(PI * u) * 0.85
			freq = lerpf(980.0, 1280.0, u)
		elif t > 0.42 and t < 0.90:
			var u := (t - 0.42) / 0.48
			env = smoothstep(0.0, 0.12, u) * exp(-maxf(u - 0.3, 0.0) * 3.8)
			freq = lerpf(1360.0, 880.0, smoothstep(0.35, 1.0, u))
		phase += TAU * freq / float(TONE_RATE)
		raw[i] = (sin(phase) * 0.68 + sin(phase * 2.0) * 0.24 + sin(phase * 3.0) * 0.08) * env * 0.34
	return _pack_oneshot_wav(raw, TONE_RATE)

func _synth_anvil_clink() -> AudioStreamWAV:
	var dur := 0.68
	var count := int(dur * float(TONE_RATE))
	var raw := PackedFloat32Array()
	raw.resize(count)
	for i in count:
		var t := float(i) / float(TONE_RATE)
		var s := 0.0
		for hit_t in [0.0, 0.28]:
			if t >= hit_t:
				var dt := t - float(hit_t)
				var env := exp(-dt * 11.5)
				var ring := sin(TAU * 1180.0 * dt) * 0.50 + sin(TAU * 1840.0 * dt) * 0.32 + sin(TAU * 2760.0 * dt) * 0.18
				s += ring * env * (0.42 if hit_t == 0.0 else 0.32)
		raw[i] = clampf(s, -0.95, 0.95)
	return _pack_oneshot_wav(raw, TONE_RATE)

func _synth_seagull_call() -> AudioStreamWAV:
	var dur := 0.64
	var count := int(dur * float(TONE_RATE))
	var raw := PackedFloat32Array()
	raw.resize(count)
	var phase := 0.0
	for i in count:
		var t := float(i) / float(TONE_RATE)
		var u := t / dur
		var env := sin(PI * u) * (0.85 + 0.15 * sin(TAU * 16.0 * t))
		var freq := lerpf(1650.0, 2380.0, sin(PI * minf(u * 1.4, 1.0))) - u * 420.0
		phase += TAU * freq / float(TONE_RATE)
		raw[i] = (sin(phase) * 0.72 + sin(phase * 2.0) * 0.28) * env * 0.28
	return _pack_oneshot_wav(raw, TONE_RATE)

func _synth_owl_hoot() -> AudioStreamWAV:
	var dur := 0.85
	var count := int(dur * float(TONE_RATE))
	var raw := PackedFloat32Array()
	raw.resize(count)
	var phase := 0.0
	for i in count:
		var t := float(i) / float(TONE_RATE)
		var env := 0.0
		var freq := 420.0
		if t < 0.24:
			var u := t / 0.24
			env = sin(PI * u) * 0.75
			freq = lerpf(440.0, 405.0, u)
		elif t > 0.36 and t < 0.80:
			var u := (t - 0.36) / 0.44
			env = sin(PI * u)
			freq = lerpf(415.0, 345.0, u)
		phase += TAU * freq / float(TONE_RATE)
		raw[i] = (sin(phase) * 0.88 + sin(phase * 2.0) * 0.12) * env * 0.32
	return _pack_oneshot_wav(raw, TONE_RATE)

func _synth_swing() -> AudioStreamWAV:
	var dur := 0.16
	var count := int(dur * float(NOISE_RATE))
	var raw := PackedFloat32Array()
	raw.resize(count)
	var lp := 0.0
	for i in count:
		var u := float(i) / float(count)
		var white := _rng.randf_range(-1.0, 1.0)
		lp += (white - lp) * lerpf(0.08, 0.34, sin(PI * u))
		var env := sin(PI * u) * exp(-u * 1.4)
		raw[i] = clampf(lp * env * 1.35, -0.95, 0.95)
	return _pack_oneshot_wav(raw, NOISE_RATE)

func _synth_impact() -> AudioStreamWAV:
	var dur := 0.20
	var count := int(dur * float(TONE_RATE))
	var raw := PackedFloat32Array()
	raw.resize(count)
	var lp := 0.0
	for i in count:
		var t := float(i) / float(TONE_RATE)
		var u := float(i) / float(count)
		var white := _rng.randf_range(-1.0, 1.0)
		lp += (white - lp) * 0.28
		var thud := sin(TAU * lerpf(165.0, 48.0, minf(u * 2.5, 1.0)) * t) * exp(-u * 7.5)
		var crack := lp * exp(-u * 11.0) * 0.75
		raw[i] = clampf((thud * 0.78 + crack) * 0.85, -0.95, 0.95)
	return _pack_oneshot_wav(raw, TONE_RATE)

func _synth_fire_hit() -> AudioStreamWAV:
	var dur := 0.28
	var count := int(dur * float(TONE_RATE))
	var raw := PackedFloat32Array()
	raw.resize(count)
	var lp := 0.0
	for i in count:
		var t := float(i) / float(TONE_RATE)
		var u := float(i) / float(count)
		var white := _rng.randf_range(-1.0, 1.0)
		lp += (white - lp) * lerpf(0.42, 0.10, u)
		var boom := sin(TAU * lerpf(130.0, 42.0, u) * t) * exp(-u * 5.2)
		var flame := lp * smoothstep(0.0, 0.08, u) * exp(-u * 4.2) * 0.95
		raw[i] = clampf((boom * 0.65 + flame) * 0.82, -0.95, 0.95)
	return _pack_oneshot_wav(raw, TONE_RATE)

func _synth_block_clank() -> AudioStreamWAV:
	var dur := 0.22
	var count := int(dur * float(TONE_RATE))
	var raw := PackedFloat32Array()
	raw.resize(count)
	for i in count:
		var t := float(i) / float(TONE_RATE)
		var u := float(i) / float(count)
		var env := exp(-u * 9.5)
		var ring := sin(TAU * 620.0 * t) * 0.45 + sin(TAU * 985.0 * t) * 0.35 + sin(TAU * 1540.0 * t) * 0.20
		raw[i] = clampf(ring * env * 0.75, -0.95, 0.95)
	return _pack_oneshot_wav(raw, TONE_RATE)

func _synth_golem_slam() -> AudioStreamWAV:
	var dur := 0.44
	var count := int(dur * float(TONE_RATE))
	var raw := PackedFloat32Array()
	raw.resize(count)
	var lp := 0.0
	for i in count:
		var t := float(i) / float(TONE_RATE)
		var u := float(i) / float(count)
		var white := _rng.randf_range(-1.0, 1.0)
		lp += (white - lp) * lerpf(0.32, 0.06, u)
		var sub := sin(TAU * lerpf(82.0, 28.0, minf(u * 2.2, 1.0)) * t) * exp(-u * 4.5)
		var crunch := lp * exp(-u * 6.8) * 0.85
		raw[i] = clampf((sub * 0.85 + crunch) * 0.92, -0.95, 0.95)
	return _pack_oneshot_wav(raw, TONE_RATE)

func _synth_golem_roar() -> AudioStreamWAV:
	var dur := 0.95
	var count := int(dur * float(TONE_RATE))
	var raw := PackedFloat32Array()
	raw.resize(count)
	var lp := 0.0
	for i in count:
		var t := float(i) / float(TONE_RATE)
		var u := float(i) / float(count)
		var white := _rng.randf_range(-1.0, 1.0)
		lp += (white - lp) * 0.14
		var env := smoothstep(0.0, 0.12, u) * exp(-maxf(u - 0.35, 0.0) * 3.8)
		var f0 := lerpf(64.0, 44.0, u)
		var growl := sin(TAU * f0 * t) * 0.52 + sin(TAU * f0 * 1.5 * t) * 0.28 + sin(TAU * f0 * 2.02 * t) * 0.16
		raw[i] = clampf((growl + lp * 0.95) * env * 0.90, -0.95, 0.95)
	return _pack_oneshot_wav(raw, TONE_RATE)

func _synth_golem_throw() -> AudioStreamWAV:
	var dur := 0.26
	var count := int(dur * float(NOISE_RATE))
	var raw := PackedFloat32Array()
	raw.resize(count)
	var lp := 0.0
	for i in count:
		var u := float(i) / float(count)
		var white := _rng.randf_range(-1.0, 1.0)
		lp += (white - lp) * lerpf(0.05, 0.26, sin(PI * u))
		var env := sin(PI * u) * exp(-u * 1.1)
		raw[i] = clampf(lp * env * 1.45, -0.95, 0.95)
	return _pack_oneshot_wav(raw, NOISE_RATE)

static func _pack_loop_wav(raw: PackedFloat32Array, count: int, fade: int, rate: int) -> AudioStreamWAV:
	var pcm := PackedByteArray()
	pcm.resize(count * 2)
	for i in count:
		var s := raw[i]
		if i < fade:
			var u := float(i) / float(fade)
			var w_head := sin(u * PI * 0.5)
			var w_tail := cos(u * PI * 0.5)
			s = s * w_head + raw[count + i] * w_tail
		var v := clampi(int(roundf(s * 32767.0)), -32768, 32767)
		pcm.encode_s16(i * 2, v)
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = rate
	stream.stereo = false
	stream.data = pcm
	stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	stream.loop_begin = 0
	stream.loop_end = count
	return stream

static func _pack_oneshot_wav(raw: PackedFloat32Array, rate: int) -> AudioStreamWAV:
	var count := raw.size()
	var pcm := PackedByteArray()
	pcm.resize(count * 2)
	for i in count:
		var v := clampi(int(roundf(raw[i] * 32767.0)), -32768, 32767)
		pcm.encode_s16(i * 2, v)
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = rate
	stream.stereo = false
	stream.data = pcm
	stream.loop_mode = AudioStreamWAV.LOOP_DISABLED
	return stream
