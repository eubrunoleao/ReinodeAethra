class_name WorldMap
extends RefCounted
## Mapa-mestre do continente: amostragem determinística de bioma + altura.
## Gera uma grade grossa uma única vez (bake), com cores de terreno já
## misturadas por bioma, e responde consultas baratas por bilinear.

const SEA_FLOOR := -45.0
const CACHE_VERSION := 18

var config: WorldConfig
var grid: Vector2i = Vector2i.ZERO
var step: float = 16.0
var origin: Vector2 = Vector2.ZERO

var _heights: PackedFloat32Array = PackedFloat32Array()
var _biome_index: PackedByteArray = PackedByteArray()
var _colors: PackedColorArray = PackedColorArray()
## Máscara rápida em grade (1 byte por célula de 16 m) para consulta O(1) de estradas.
var _road_mask: PackedByteArray = PackedByteArray()
## Máscara rápida em grade (1 byte por célula de 16 m) para consulta O(1) de margens de rios/lago.
var _water_mask: PackedByteArray = PackedByteArray()
var _idx_draco: int = -1
var _idx_sombrio: int = -1
var _idx_orc: int = -1
var _biome_shore_colors: PackedColorArray = PackedColorArray()
var rivers: Array[Dictionary] = []
var roads: Array[Dictionary] = []
var lake: Dictionary = {}
## Áreas aplainadas (assentamentos): {"center": Vector2, "radius": float}.
var flat_zones: Array[Dictionary] = []
var _zone_levels: PackedFloat32Array = PackedFloat32Array()

var _warp: FastNoiseLite
var _macro: FastNoiseLite
var _detail: FastNoiseLite
var _island_noise: FastNoiseLite
var _coast_noise: FastNoiseLite
var _micro: FastNoiseLite
var _plain: FastNoiseLite
var _grove: FastNoiseLite
var _volcano_center := Vector2(3400.0, 2300.0)
var _volcano_radius := 950.0
var _volcano_height := 440.0
## Monte Eldros: a maior montanha de todo o continente (~540 m), abrigando a cidade subterrânea anã.
var _dwarf_peak_center := Vector2(1900.0, -2520.0)
var _dwarf_peak_radius := 860.0
var _dwarf_peak_height := 540.0

func _init(cfg: WorldConfig) -> void:
	config = cfg
	step = config.map_sample_step
	grid = config.map_grid_size()
	origin = Vector2(-config.world_width * 0.5, -config.world_depth * 0.5)
	_warp = _make_noise(config.world_seed, 0.00055, 3, 2.0, 0.50)
	_macro = _make_noise(config.world_seed + 3, 0.00095, 4, 2.0, 0.50)
	_detail = _make_noise(config.world_seed + 7, 0.0038, 4, 2.1, 0.48)
	_island_noise = _make_noise(config.world_seed + 13, 0.00035, 4, 2.0, 0.50)
	_coast_noise = _make_noise(config.world_seed + 21, 0.0018, 3, 2.0, 0.50)
	_micro = _make_noise(config.world_seed + 31, 0.09, 3, 2.1, 0.45)
	_plain = _make_noise(config.world_seed + 41, 0.0008, 3, 2.0, 0.50)
	_grove = _make_noise(config.world_seed + 53, 0.0055, 3, 2.0, 0.52)
	_define_waterways()
	_define_roads()
	_cache_biome_tables()

func _cache_biome_tables() -> void:
	_idx_draco = -1
	_idx_sombrio = -1
	_idx_orc = -1
	_biome_shore_colors.resize(config.biomes.size())
	for k in config.biomes.size():
		var bid: StringName = config.biomes[k].id
		if bid == &"draconiano":
			_idx_draco = k
		elif bid == &"sombrio":
			_idx_sombrio = k
		elif bid == &"orc":
			_idx_orc = k
		_biome_shore_colors[k] = _shore_color_for_biome(bid)

static func _shore_color_for_biome(bid: StringName) -> Color:
	match bid:
		&"draconiano": return Color("#2a2225")
		&"orc":        return Color("#364224")
		&"sombrio":    return Color("#524a5c")
		&"anao":       return Color("#858b96")
		&"elfo":       return Color("#b8b288")
		_:             return Color("#cbb98a")

static func _make_noise(p_seed: int, freq: float, octaves: int, lacunarity: float, gain: float = 0.5) -> FastNoiseLite:
	var n := FastNoiseLite.new()
	n.seed = p_seed
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n.frequency = freq
	n.fractal_type = FastNoiseLite.FRACTAL_FBM
	n.fractal_octaves = octaves
	n.fractal_lacunarity = lacunarity
	n.fractal_gain = gain
	return n

func _define_waterways() -> void:
	# Rio maior: nasce nas montanhas anãs (fora das muralhas de Eldros),
	# cruza o lago central e segue ao mar sul.
	rivers.append({
		"nome": "Rio Aethra",
		"pontos": PackedVector2Array([
			Vector2(1780, -2180), Vector2(1250, -1850), Vector2(700, -1250),
			Vector2(250, -650), Vector2(0, -150), Vector2(-180, 500),
			Vector2(-320, 1200), Vector2(-420, 2100), Vector2(-520, 3100)]),
		"niveis": PackedFloat32Array([160, 110, 70, 35, 2, 2, 2, 1, 0]),
		"largura": 26.0, "profundidade": 8.0, "tipo": &"agua",
	})
	# Rio do pântano: passa ao lado de Oritio e drena a bacia orc ao mar oeste.
	rivers.append({
		"nome": "Rio Pantanoso",
		"pontos": PackedVector2Array([
			Vector2(-1200, -900), Vector2(-2100, -980), Vector2(-3000, -1010),
			Vector2(-3800, -1050), Vector2(-4600, -1300), Vector2(-5200, -1500)]),
		"niveis": PackedFloat32Array([12, 5, 2, 1, 0, 0]),
		"largura": 34.0, "profundidade": 5.0, "tipo": &"agua",
	})
	# Rio élfico: margeia Elysiania e segue da floresta sagrada ao lago.
	rivers.append({
		"nome": "Rio Sagrado",
		"pontos": PackedVector2Array([
			Vector2(-920, -3000), Vector2(-890, -2150), Vector2(-640, -1400),
			Vector2(-280, -700), Vector2(0, -150)]),
		"niveis": PackedFloat32Array([90, 60, 30, 8, 2]),
		"largura": 18.0, "profundidade": 6.0, "tipo": &"agua",
	})
	# Rio de magma: do cone vulcânico dracônico ao oceano sudeste.
	rivers.append({
		"nome": "Rio de Magma",
		"pontos": PackedVector2Array([
			Vector2(3400, 2300), Vector2(3750, 2600), Vector2(4050, 3050),
			Vector2(4350, 3500), Vector2(4600, 4200)]),
		"niveis": PackedFloat32Array([320, 220, 130, 55, 0]),
		"largura": 16.0, "profundidade": 6.0, "tipo": &"magma",
	})
	lake = {
		"centro": Vector2(0, -150), "raio": 420.0, "nivel": 2.0, "profundidade": 10.0,
	}

## Rede de estradas continentais conectando capitais, vilarejos e o Lago Central.
func _define_roads() -> void:
	# Estrada Real: Asmeridios -> Campos de Trigo -> Cais Oeste do Lago Central.
	roads.append({
		"nome": "Estrada Real",
		"largura": 6.5,
		"cor": Color("#a8916a"),
		"pontos": PackedVector2Array([
			Vector2(-3200, 1400), Vector2(-2900, 900), Vector2(-2600, 400),
			Vector2(-1900, 120), Vector2(-1150, -40), Vector2(-460, -150),
		]),
	})
	# Estrada do Pântano: Campos de Trigo -> Acampamento do Musgo -> Oritio.
	roads.append({
		"nome": "Trilha do Pântano",
		"largura": 5.5,
		"cor": Color("#6e5d42"),
		"pontos": PackedVector2Array([
			Vector2(-2600, 400), Vector2(-2480, -80), Vector2(-2400, -500),
			Vector2(-2700, -880), Vector2(-3000, -1200),
		]),
	})
	# Estrada Sagrada: Lago Norte -> Elysiania -> Vila da Luz Verde.
	roads.append({
		"nome": "Via Élfica",
		"largura": 5.5,
		"cor": Color("#9c8f73"),
		"pontos": PackedVector2Array([
			Vector2(0, -590), Vector2(-260, -1100), Vector2(-520, -1620),
			Vector2(-700, -2100), Vector2(-1100, -2420), Vector2(-1500, -2700),
		]),
	})
	# Estrada das Montanhas: Lago Leste -> Eldros -> Mina Profunda -> Samodyr.
	roads.append({
		"nome": "Rota da Cordilheira",
		"largura": 6.0,
		"cor": Color("#7c7a76"),
		"pontos": PackedVector2Array([
			Vector2(450, -150), Vector2(1050, -850), Vector2(1520, -1620),
			Vector2(1900, -2300), Vector2(2600, -1700), Vector2(2700, -1900),
			Vector2(3020, -1540), Vector2(3300, -1200),
		]),
	})
	# Estrada das Cinzas: Lago Sul -> Vilarejo de Cinzas -> Forte de Ragnar.
	roads.append({
		"nome": "Estrada das Cinzas",
		"largura": 6.0,
		"cor": Color("#5d4b44"),
		"pontos": PackedVector2Array([
			Vector2(360, 140), Vector2(960, 880), Vector2(1620, 1780),
			Vector2(2300, 2600), Vector2(2760, 2180), Vector2(3150, 1750),
		]),
	})
	# Estrada do Sul: liga diretamente Asmeridios às Terras Dracônicas cruzando o Rio Aethra.
	roads.append({
		"nome": "Estrada do Sul",
		"largura": 6.5,
		"cor": Color("#b4986a"),
		"pontos": PackedVector2Array([
			Vector2(-3200, 1400), Vector2(-1800, 1550), Vector2(-360, 1550),
			Vector2(1050, 2050), Vector2(2300, 2600),
		]),
	})
	# Estrada do Vale: liga a Aldeia do Riacho às Terras Dracônicas pela Ponte do Vale Central.
	roads.append({
		"nome": "Estrada do Vale",
		"largura": 5.5,
		"cor": Color("#ad9268"),
		"pontos": PackedVector2Array([
			Vector2(-1560, 1180), Vector2(-880, 920), Vector2(-219, 696),
			Vector2(420, 790), Vector2(960, 880),
		]),
	})
	# Passagem Norte: liga Orcs -> Ponte de Elysiania -> Elysiania -> Bastião de Ferro -> Eldros.
	roads.append({
		"nome": "Passagem do Norte",
		"largura": 5.5,
		"cor": Color("#9c8f73"),
		"pontos": PackedVector2Array([
			Vector2(-2400, -500), Vector2(-1695, -944), Vector2(-1380, -1240),
			Vector2(-1060, -1580), Vector2(-778, -1813), Vector2(-700, -2100),
			Vector2(220, -2060), Vector2(1240, -2120), Vector2(1504, -2008), Vector2(1900, -2300),
		]),
	})
	# Estrada de Valedouro: Asmeridios -> Vila do Moinho -> Valedouro -> Porto da Ponte -> Vila Sol Poente.
	roads.append({
		"nome": "Rota de Valedouro",
		"largura": 5.2,
		"cor": Color("#b2986c"),
		"pontos": PackedVector2Array([
			Vector2(-2420, 1820), Vector2(-1950, 1800), Vector2(-1450, 1780),
			Vector2(-1150, 1520), Vector2(-860, 1240), Vector2(-1560, 1180),
			Vector2(-2120, 640), Vector2(-2600, 400),
		]),
	})
	# Rota do Leste Sombrio: Cidadela Nocturna -> Vila da Penumbra -> Fornalha do Sul -> Cidadela de Basalto.
	roads.append({
		"nome": "Estrada da Penumbra",
		"largura": 5.2,
		"cor": Color("#6d5e6e"),
		"pontos": PackedVector2Array([
			Vector2(3300, -1200), Vector2(2860, -900), Vector2(2380, -640),
			Vector2(2860, -240), Vector2(3140, 180), Vector2(2920, 560),
			Vector2(2720, 940), Vector2(2320, 980), Vector2(1950, 2040),
			Vector2(2300, 2600),
		]),
	})
	# Trilha das Copas & Mangue: Sylvana das Copas -> Vila do Cais Norte -> Aldeia do Mangue -> Fortim Presa Negra.
	roads.append({
		"nome": "Trilha das Copas",
		"largura": 5.0,
		"cor": Color("#8b8468"),
		"pontos": PackedVector2Array([
			Vector2(0, -590), Vector2(-140, -1160), Vector2(-480, -780),
			Vector2(-1040, -490), Vector2(-1620, -200), Vector2(-1820, -480),
			Vector2(-2140, -1540), Vector2(-2720, -1780),
		]),
	})

## Pré-calcula a grade inteira do continente. Chamado uma vez no boot.
func bake() -> void:
	# Nível-base de cada área aplainada, medido antes do aplainamento.
	# Garante altitude mínima acima do nível do mar para assentamentos estáveis.
	_zone_levels.resize(flat_zones.size())
	for i in flat_zones.size():
		var c: Vector2 = flat_zones[i]["center"]
		_zone_levels[i] = maxf(_raw_height(c.x, c.y, biome_weights(c.x, c.y)), 2.5)
	var total := grid.x * grid.y
	_heights.resize(total)
	_biome_index.resize(total)
	_colors.resize(total)
	_heights.fill(SEA_FLOOR)
	_biome_index.fill(0)
	for j in grid.y:
		var z := origin.y + j * step
		for i in grid.x:
			var x := origin.x + i * step
			var idx := j * grid.x + i
			var weights := biome_weights(x, z)
			var best := 0
			for k in weights.size():
				if weights[k] > weights[best]:
					best = k
			_biome_index[idx] = best
			_heights[idx] = _compute_height(x, z, weights)
	_bake_road_mask()
	_bake_water_mask()
	_sculpt_roads_pass()
	_post_bake_pass()
	_rebuild_colors()

## Caminho do cache do mapa (por seed, dimensões e assinatura dos platôs).
func cache_path() -> String:
	var zsig := _flat_zones_hash()
	return "user://aethra_map_v%d_%d_%dx%d_%x.bin" % [
		CACHE_VERSION, config.world_seed, int(config.world_width), int(config.world_depth), zsig]

func _flat_zones_hash() -> int:
	var parts: PackedStringArray = []
	for z in flat_zones:
		var c: Vector2 = z["center"]
		var r: float = float(z["radius"])
		parts.append("%.1f,%.1f,%.1f" % [c.x, c.y, r])
	return hash("|".join(parts)) & 0x7FFFFFFF

func save_cache(path: String = "") -> bool:
	var p := path if path != "" else cache_path()
	var f := FileAccess.open(p, FileAccess.WRITE)
	if f == null:
		return false
	f.store_32(grid.x)
	f.store_32(grid.y)
	f.store_float(step)
	f.store_32(_heights.size())
	f.store_buffer(_heights.to_byte_array())
	f.store_buffer(_biome_index)
	f.store_buffer(_colors.to_byte_array())
	f.close()
	return true

func load_cache(path: String = "") -> bool:
	var p := path if path != "" else cache_path()
	if not FileAccess.file_exists(p):
		return false
	var f := FileAccess.open(p, FileAccess.READ)
	if f == null:
		return false
	var gx := f.get_32()
	var gy := f.get_32()
	var st := f.get_float()
	if gx != grid.x or gy != grid.y or not is_equal_approx(st, step):
		f.close()
		return false
	var n := f.get_32()
	var hb := f.get_buffer(n * 4)
	_heights = hb.to_float32_array()
	_biome_index = f.get_buffer(n)
	var cb := f.get_buffer(n * 16)
	f.close()
	if _heights.size() != n or _biome_index.size() != n:
		return false
	_colors = cb.to_color_array()
	if _colors.size() != n:
		_rebuild_colors()
	_bake_road_mask()
	_bake_water_mask()
	return true

## Rasteriza as estradas em uma máscara de grade rápida (< 1 ms) para consultas O(1).
func _bake_road_mask() -> void:
	var total := grid.x * grid.y
	_road_mask.resize(total)
	_road_mask.fill(0)
	for road in roads:
		var pts: PackedVector2Array = road["pontos"]
		var rw: float = float(road["largura"]) * 2.5 + 8.0
		var cell_r := maxi(ceili(rw / step), 1)
		for i in range(pts.size() - 1):
			var a := pts[i]
			var b := pts[i + 1]
			var steps := maxi(int(a.distance_to(b) / (step * 0.5)), 2)
			for s in steps + 1:
				var p := a.lerp(b, float(s) / float(steps))
				var gx := int((p.x - origin.x) / step)
				var gy := int((p.y - origin.y) / step)
				for dy in range(-cell_r, cell_r + 1):
					var iy := gy + dy
					if iy < 0 or iy >= grid.y:
						continue
					for dx in range(-cell_r, cell_r + 1):
						var ix := gx + dx
						if ix < 0 or ix >= grid.x:
							continue
						_road_mask[iy * grid.x + ix] = 1

## Rasteriza corredores de rios (água) e margem do lago central para umidade O(1).
func _bake_water_mask() -> void:
	var total := grid.x * grid.y
	_water_mask.resize(total)
	_water_mask.fill(0)
	for river in rivers:
		if StringName(river["tipo"]) == &"magma":
			continue
		var pts: PackedVector2Array = river["pontos"]
		var rw: float = float(river["largura"]) * 1.9 + 12.0
		var cell_r := maxi(ceili(rw / step), 1)
		for i in range(pts.size() - 1):
			var a := pts[i]
			var b := pts[i + 1]
			var steps := maxi(int(a.distance_to(b) / (step * 0.5)), 2)
			for s in steps + 1:
				var p := a.lerp(b, float(s) / float(steps))
				var gx := int((p.x - origin.x) / step)
				var gy := int((p.y - origin.y) / step)
				for dy in range(-cell_r, cell_r + 1):
					var iy := gy + dy
					if iy < 0 or iy >= grid.y:
						continue
					for dx in range(-cell_r, cell_r + 1):
						var ix := gx + dx
						if ix < 0 or ix >= grid.x:
							continue
						_water_mask[iy * grid.x + ix] = 1
	var lc: Vector2 = lake.get("centro", Vector2(0.0, -150.0))
	var lr: float = float(lake.get("raio", 420.0)) + 26.0
	var lr_in := maxf(float(lake.get("raio", 420.0)) * 0.78, 0.0)
	var min_x := maxi(int((lc.x - lr - origin.x) / step), 0)
	var max_x := mini(int((lc.x + lr - origin.x) / step), grid.x - 1)
	var min_y := maxi(int((lc.y - lr - origin.y) / step), 0)
	var max_y := mini(int((lc.y + lr - origin.y) / step), grid.y - 1)
	for iy in range(min_y, max_y + 1):
		var wz := origin.y + float(iy) * step
		for ix in range(min_x, max_x + 1):
			var wx := origin.x + float(ix) * step
			var d := Vector2(wx, wz).distance_to(lc)
			if d <= lr and d >= lr_in:
				_water_mask[iy * grid.x + ix] = 1

## Esculpe suavemente o perfil transversal das estradas nas encostas sem deformar
## platôs de cidades, margens do lago ou cânions sob pontes.
func _sculpt_roads_pass() -> void:
	var tmp := _heights.duplicate()
	var lake_c: Vector2 = lake.get("centro", Vector2(0.0, -150.0))
	var lake_r: float = float(lake.get("raio", 420.0))
	for j in range(1, grid.y - 1):
		var wz := origin.y + float(j) * step
		var row := j * grid.x
		for i in range(1, grid.x - 1):
			var idx := row + i
			if _road_mask[idx] == 0:
				continue
			var h := tmp[idx]
			if h < 2.8:
				continue
			var wx := origin.x + float(i) * step
			var flat := flat_zone_factor(wx, wz)
			if flat >= 0.92:
				continue
			if Vector2(wx, wz).distance_to(lake_c) < lake_r + 24.0:
				continue
			var info := _nearest_road_detail(wx, wz)
			var rd: float = float(info["dist"])
			var rw: float = float(info["width"])
			if rd > rw * 2.5:
				continue
			var closest: Vector2 = info["closest"]
			var tang: Vector2 = info["tangent"]
			var river_clear := _road_river_clearance(Vector2(wx, wz)) * _road_river_clearance(closest)
			if river_clear <= 0.02:
				continue
			var hc := _sample_height_from(tmp, closest.x, closest.y)
			if hc < 2.8:
				continue
			var p_back := closest - tang * 16.0
			var p_fwd := closest + tang * 16.0
			var hb := _sample_height_from(tmp, p_back.x, p_back.y)
			var hf := _sample_height_from(tmp, p_fwd.x, p_fwd.y)
			var target_h := hc
			if hb >= 2.8 and hf >= 2.8:
				target_h = hc * 0.52 + (hb + hf) * 0.24
			var cross_t := 1.0 - smoothstep(rw * 0.85, rw * 2.45, rd)
			var blend := cross_t * river_clear * (1.0 - flat) * 0.86
			_heights[idx] = lerpf(h, target_h, blend)

func _road_river_clearance(p: Vector2) -> float:
	var best_clear := 1.0
	for river in rivers:
		var near := _nearest_river(p.x, p.y, river)
		var rw: float = float(river["largura"])
		var d: float = float(near["dist"])
		var c := smoothstep(rw * 1.15, rw * 2.65, d)
		best_clear = minf(best_clear, c)
	return best_clear

func _sample_height_from(arr: PackedFloat32Array, x: float, z: float) -> float:
	var fx := (x - origin.x) / step
	var fz := (z - origin.y) / step
	var i := clampi(int(floor(fx)), 0, grid.x - 2)
	var j := clampi(int(floor(fz)), 0, grid.y - 2)
	var tx := clampf(fx - i, 0.0, 1.0)
	var tz := clampf(fz - j, 0.0, 1.0)
	var h00 := arr[j * grid.x + i]
	var h10 := arr[j * grid.x + i + 1]
	var h01 := arr[(j + 1) * grid.x + i]
	var h11 := arr[(j + 1) * grid.x + i + 1]
	return lerpf(lerpf(h00, h10, tx), lerpf(h01, h11, tx), tz)

func _nearest_road_detail(x: float, z: float) -> Dictionary:
	var p := Vector2(x, z)
	var best_d := INF
	var best_w := 6.0
	var best_closest := p
	var best_tang := Vector2(1.0, 0.0)
	for road in roads:
		var pts: PackedVector2Array = road["pontos"]
		for i in range(pts.size() - 1):
			var a := pts[i]
			var b := pts[i + 1]
			var ab := b - a
			var len2 := maxf(ab.length_squared(), 0.0001)
			var t := clampf((p - a).dot(ab) / len2, 0.0, 1.0)
			var closest := a + ab * t
			var d := p.distance_to(closest)
			if d < best_d:
				best_d = d
				best_w = float(road["largura"])
				best_closest = closest
				best_tang = ab / sqrt(len2)
	return {"dist": best_d, "width": best_w, "closest": best_closest, "tangent": best_tang}

func _post_bake_pass() -> void:
	# Suaviza apenas a transição terra/mar para evitar degraus na costa,
	# sem deformar platôs de assentamento (ex.: vilas baixas no pântano).
	var tmp := _heights.duplicate()
	for j in range(1, grid.y - 1):
		var z := origin.y + j * step
		for i in range(1, grid.x - 1):
			var idx := j * grid.x + i
			var h := tmp[idx]
			if h > SEA_FLOOR + 4.0 and h < 12.0:
				var x := origin.x + i * step
				if flat_zone_factor(x, z) > 0.01:
					continue
				var s := 0.0
				for dj in range(-1, 2):
					for di in range(-1, 2):
						s += tmp[(j + dj) * grid.x + (i + di)]
				_heights[idx] = lerpf(h, s / 9.0, 0.5)

## Recalcula a paleta pintada por amostra (usado só quando o cache é antigo).
func _rebuild_colors() -> void:
	_colors.resize(_heights.size())
	for j in grid.y:
		var z := origin.y + j * step
		for i in grid.x:
			var x := origin.x + i * step
			var idx := j * grid.x + i
			_colors[idx] = _blend_color(x, z, biome_weights(x, z), _heights[idx])

func _blend_color(x: float, z: float, weights: PackedFloat32Array, h: float) -> Color:
	var n := _detail.get_noise_2d(x * 0.02, z * 0.02) * 0.5 + 0.5
	var col := Color(0.0, 0.0, 0.0, 1.0)
	for k in config.biomes.size():
		var b := config.biomes[k]
		var base := b.color_primary.lerp(b.color_secondary, n)
		col.r += base.r * weights[k]
		col.g += base.g * weights[k]
		col.b += base.b * weights[k]
	if h < 4.0:
		var shore_col := Color(0.0, 0.0, 0.0, 1.0)
		for k in config.biomes.size():
			var sc := _biome_shore_colors[k]
			shore_col.r += sc.r * weights[k]
			shore_col.g += sc.g * weights[k]
			shore_col.b += sc.b * weights[k]
		col = col.lerp(shore_col, clampf((4.0 - h) / 4.0, 0.0, 1.0) * 0.58)
	# Matiz característico das ilhas oceânicas (areia clara no atol, basalto negro na ilhota vulcânica).
	var p2 := Vector2(x, z)
	for isl in ocean_islands():
		var d_isl := p2.distance_to(isl["pos"] as Vector2)
		var r_isl: float = float(isl["radius"])
		if d_isl < r_isl * 1.15:
			var kind: StringName = isl["kind"]
			if kind == &"atoll":
				col = col.lerp(Color("#d8d3a8") if h < 5.5 else Color("#6cc28e"), 0.78)
			elif kind == &"volcanic":
				col = col.lerp(Color("#241c1e") if d_isl > 20.0 else Color("#f25c16"), 0.85)
			elif kind == &"shipwreck" and h < 5.0:
				col = col.lerp(Color("#d8c38c"), 0.72)
			elif kind == &"lighthouse" and h > 8.0:
				col = col.lerp(Color("#767d88"), 0.65)
			break
	if h >= 2.2:
		var road_info := _nearest_road(x, z)
		var rw: float = float(road_info["width"])
		var rd: float = float(road_info["dist"])
		if rd < rw * 1.65:
			var rcol: Color = road_info["color"]
			var core := 1.0 - smoothstep(rw * 0.55, rw * 1.15, rd)
			var edge := 1.0 - smoothstep(rw * 1.0, rw * 1.65, rd)
			col = col.lerp(rcol.darkened(0.20), edge * 0.55)
			col = col.lerp(rcol.lightened(0.18), core * 0.90)
	return col

func _nearest_road(x: float, z: float) -> Dictionary:
	var p := Vector2(x, z)
	var best_d := INF
	var best_w := 6.0
	var best_col := Color("#a8916a")
	for road in roads:
		var pts: PackedVector2Array = road["pontos"]
		for i in range(pts.size() - 1):
			var a := pts[i]
			var b := pts[i + 1]
			var ab := b - a
			var t := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 0.0001), 0.0, 1.0)
			var d := p.distance_to(a + ab * t)
			if d < best_d:
				best_d = d
				best_w = float(road["largura"])
				best_col = road["cor"]
	return {"dist": best_d, "width": best_w, "color": best_col}

## Verdadeiro se (x, z) cai sobre alguma estrada continental (O(1) via máscara).
func is_on_road(x: float, z: float, extra_margin: float = 0.0) -> bool:
	if not _road_mask.is_empty():
		var gx := clampi(int((x - origin.x) / step), 0, grid.x - 1)
		var gy := clampi(int((z - origin.y) / step), 0, grid.y - 1)
		if _road_mask[gy * grid.x + gx] == 0:
			return false
	var info := _nearest_road(x, z)
	return float(info["dist"]) <= float(info["width"]) + extra_margin

## Densidade orgânica de bosque/clareira em (x, z) no intervalo [0, 1].
func get_grove_density(x: float, z: float) -> float:
	return clampf(_grove.get_noise_2d(x, z) * 0.5 + 0.5, 0.0, 1.0)

## Teste rápido de AABB do chunk contra assentamentos (evita checar por instância).
func chunk_near_settlement(x0: float, z0: float, chunk_sz: float) -> bool:
	var cx := x0 + chunk_sz * 0.5
	var cz := z0 + chunk_sz * 0.5
	var half_diag := chunk_sz * 0.75
	for i in flat_zones.size():
		var zc: Vector2 = flat_zones[i]["center"]
		var cr: float = float(flat_zones[i].get("clear_radius", flat_zones[i]["radius"])) + half_diag
		var dx := cx - zc.x
		var dz := cz - zc.y
		if dx * dx + dz * dz <= cr * cr:
			return true
	return false

## Catálogo completo das 11 pontes continentais (cruzamentos de cânions e rios entre os 6 reinos).
## Cada ponte é calculada perpendicularmente à spline real do rio.
func continental_bridges() -> Array[Dictionary]:
	var specs := [
		{"id": "ponte_sul_aethra",   "nome": "Ponte Real do Sul",     "river": "Rio Aethra",    "seg": 6, "t": 0.39, "style": "medieval"},
		{"id": "ponte_vale_central", "nome": "Ponte do Vale Central", "river": "Rio Aethra",    "seg": 5, "t": 0.28, "style": "medieval"},
		{"id": "ponte_costa_sul",    "nome": "Ponte da Costa Sul",    "river": "Rio Aethra",    "seg": 7, "t": 0.35, "style": "medieval"},
		{"id": "ponte_cordilheira",  "nome": "Ponte da Cordilheira",  "river": "Rio Aethra",    "seg": 2, "t": 0.55, "style": "anao"},
		{"id": "ponte_eldros",       "nome": "Ponte Alta de Eldros",  "river": "Rio Aethra",    "seg": 0, "t": 0.52, "style": "anao"},
		{"id": "ponte_elfica_lago",  "nome": "Ponte Élfica do Lago",  "river": "Rio Sagrado",   "seg": 2, "t": 0.55, "style": "elfo"},
		{"id": "ponte_elysiania",    "nome": "Ponte de Elysiania",    "river": "Rio Sagrado",   "seg": 1, "t": 0.45, "style": "elfo"},
		{"id": "ponte_luz_verde",    "nome": "Ponte da Luz Verde",    "river": "Rio Sagrado",   "seg": 0, "t": 0.55, "style": "elfo"},
		{"id": "ponte_pantano",      "nome": "Ponte da Trilha Orc",   "river": "Rio Pantanoso", "seg": 1, "t": 0.78, "style": "orc"},
		{"id": "ponte_brejo_leste",  "nome": "Ponte do Brejo Leste",  "river": "Rio Pantanoso", "seg": 0, "t": 0.55, "style": "orc"},
		{"id": "ponte_obsidiana",    "nome": "Ponte de Obsidiana",    "river": "Rio de Magma",  "seg": 0, "t": 0.34, "style": "draconiano"},
	]
	var out: Array[Dictionary] = []
	for sp in specs:
		var rname := String(sp["river"])
		for river in rivers:
			if String(river["nome"]) != rname:
				continue
			var pts: PackedVector2Array = river["pontos"]
			var lvls: PackedFloat32Array = river["niveis"]
			var seg := clampi(int(sp["seg"]), 0, pts.size() - 2)
			var t := float(sp["t"])
			var a := pts[seg]
			var b := pts[seg + 1]
			var pos := a.lerp(b, t)
			var tang := (b - a).normalized()
			var perp := Vector2(-tang.y, tang.x)
			out.append({
				"id": String(sp["id"]),
				"nome": String(sp["nome"]),
				"pos": pos,
				"dir": perp,
				"width": float(river["largura"]),
				"water_level": lerpf(lvls[seg], lvls[seg + 1], t),
				"river_name": rname,
				"is_magma": StringName(river["tipo"]) == &"magma",
				"style": String(sp["style"]),
			})
			break
	return out

## Cruzamentos reais entre estradas e rios (mantido por compatibilidade).
func road_river_crossings() -> Array[Dictionary]:
	return continental_bridges()

static func _segment_intersect_2d(a1: Vector2, a2: Vector2, b1: Vector2, b2: Vector2) -> Dictionary:
	var r := a2 - a1
	var s := b2 - b1
	var denom := r.x * s.y - r.y * s.x
	if absf(denom) < 0.0001:
		return {}
	var qp := b1 - a1
	var t := (qp.x * s.y - qp.y * s.x) / denom
	var u := (qp.x * r.y - qp.y * r.x) / denom
	if t >= 0.0 and t <= 1.0 and u >= 0.0 and u <= 1.0:
		return {"pos": a1 + r * t, "ta": t, "tb": u}
	return {}

## Pesos normalizados de cada bioma em (x, z).
func biome_weights(x: float, z: float) -> PackedFloat32Array:
	var wx := x + _warp.get_noise_2d(x, z) * 850.0
	var wz := z + _warp.get_noise_2d(z + 311.0, x - 127.0) * 850.0
	var p := Vector2(wx, wz)
	var weights := PackedFloat32Array()
	weights.resize(config.biomes.size())
	var sum := 0.0
	for k in config.biomes.size():
		var b := config.biomes[k]
		var d := p.distance_to(b.center)
		var w := exp(-pow(d / maxf(b.radius, 1.0), 2.0)) * b.area_km2
		weights[k] = w
		sum += w
	if sum <= 0.0001:
		weights.fill(1.0 / maxf(weights.size(), 1))
		return weights
	for k in weights.size():
		weights[k] /= sum
	return weights

func _compute_height(x: float, z: float, weights: PackedFloat32Array) -> float:
	var h := _raw_height(x, z, weights)
	# Áreas de assentamento: platôs suaves para circulação e construções.
	for i in flat_zones.size():
		var zc: Vector2 = flat_zones[i]["center"]
		var radius: float = flat_zones[i]["radius"]
		var d := Vector2(x, z).distance_to(zc)
		if d < radius * 1.8:
			var t := 1.0 - smoothstep(radius, radius * 1.8, d)
			h = lerpf(h, _zone_levels[i], t)
	return h

func _raw_height(x: float, z: float, weights: PackedFloat32Array) -> float:
	# 1. Relevo multi-escala por bioma: macro-colinas + relevo médio + terraços + cristas.
	var h := 0.0
	var base_avg := 0.0
	var macro_n := _macro.get_noise_2d(x, z)
	var detail_base := _detail.get_noise_2d(x, z)
	for k in config.biomes.size():
		var b := config.biomes[k]
		var w := weights[k]
		if w < 0.001:
			continue
		var base := b.base_height - b.basin_depth
		base_avg += base * w
		var macro_hills := macro_n * b.hilliness * 1.45
		var meso_hills := (_detail.get_noise_2d(x * b.noise_scale, z * b.noise_scale) if b.noise_scale != 1.0 else detail_base) * b.hilliness * 0.85
		# Patamares suaves nas encostas (visual estilizado de mirantes e platôs naturais).
		var combined := macro_hills + meso_hills
		if b.hilliness >= 16.0 and b.mountain_mask < 0.40:
			var step_h := 14.0
			var stepped := floor(combined / step_h) * step_h + smoothstep(0.18, 0.82, fposmod(combined, step_h) / step_h) * step_h
			combined = lerpf(combined, stepped, 0.32)
		var ridge := 0.0
		if b.mountain_mask > 0.0:
			var ridge_n := 1.0 - absf(_detail.get_noise_2d(x * 0.35, z * 0.35))
			ridge = pow(ridge_n, 2.0) * b.mountain_mask * 235.0
			var ridge_fine := 1.0 - absf(_detail.get_noise_2d(x * 1.15 + 90.0, z * 1.15 - 40.0))
			ridge += pow(ridge_fine, 2.6) * b.mountain_mask * 75.0
		h += w * (base + combined + ridge)
	# 1b. Abertura sutil de vales/clareiras sem achatar o continente inteiro.
	var plain := smoothstep(0.18, 0.65, _plain.get_noise_2d(x, z))
	h = lerpf(h, base_avg + macro_n * 6.0, plain * 0.18)
	# 2. Cone vulcânico dracônico com cratera pronunciada.
	var dv := Vector2(x, z).distance_to(_volcano_center)
	if dv < _volcano_radius:
		var t := 1.0 - dv / _volcano_radius
		var cone := pow(t, 1.65) * _volcano_height
		var crater := exp(-pow(dv / 130.0, 2.0)) * 68.0
		h += cone - crater
	# 2b. Monte Eldros (maior montanha do mapa, ~540 m, elevando-se sobre a cidadela subterrânea anã).
	var dm := Vector2(x, z).distance_to(_dwarf_peak_center)
	if dm < _dwarf_peak_radius:
		var tm := 1.0 - dm / _dwarf_peak_radius
		var peak := pow(tm, 1.45) * _dwarf_peak_height
		var crag := absf(_detail.get_noise_2d(x * 0.45, z * 0.45)) * 42.0 * tm
		h += peak + crag
	# 3. Máscara de ilha com falésias e praias alternadas na costa.
	var nx := x / (config.world_width * 0.5)
	var nz := z / (config.world_depth * 0.5)
	var r := sqrt(nx * nx + nz * nz)
	var coast_n := _coast_noise.get_noise_2d(x, z)
	r += _island_noise.get_noise_2d(x, z) * 0.14 + coast_n * 0.045
	var cliff_sharpness := lerpf(0.70, 0.84, smoothstep(-0.2, 0.4, coast_n))
	var land := 1.0 - smoothstep(cliff_sharpness, 1.02, r)
	h = lerpf(SEA_FLOOR, h, land)
	# 4. Lago central com margem orgânica (enseadas e penínsulas naturais).
	var lake_c: Vector2 = lake["centro"]
	var lake_r := lake_radius_at(x, z)
	var dl := Vector2(x, z).distance_to(lake_c)
	if dl < lake_r:
		var lt := 1.0 - smoothstep(lake_r * 0.56, lake_r, dl)
		h = minf(h, lerpf(h, float(lake["nivel"]) - float(lake["profundidade"]), lt))
	# 5. Rios (vales em V e leito).
	for river in rivers:
		h = _carve_river(h, x, z, river)
	# 6. Ilha Central do Lago Aethra (Santuário Neutro das 6 Raças, platô plano no centro).
	var island_r := 64.0
	if dl < island_r:
		var it := 1.0 - smoothstep(32.0, island_r, dl)
		var island_top := float(lake["nivel"]) + 5.2
		h = maxf(h, lerpf(h, island_top, it))
	# 7. Arquipélago Oceânico: 4 ilhas exploráveis navegando de barco ([B]).
	h = _apply_ocean_islands(h, x, z)
	return h

## Catálogo das 4 ilhas exploráveis no oceano de Aethra (para navegação de barco [B]).
static func ocean_islands() -> Array[Dictionary]:
	return [
		{
			"id": "ilha_naufragio", "nome": "Ilha do Naufrágio",
			"pos": Vector2(-4150.0, 2550.0), "radius": 135.0, "height": 16.0,
			"kind": &"shipwreck", "raca": &"humano",
			"dock_dir": Vector2(0.70, -0.71).normalized(),
		},
		{
			"id": "atol_cristal", "nome": "Atol de Cristal",
			"pos": Vector2(-3720.0, -2740.0), "radius": 145.0, "height": 14.0,
			"kind": &"atoll", "raca": &"elfo",
			"dock_dir": Vector2(0.45, 0.89).normalized(),
		},
		{
			"id": "rochedo_farol", "nome": "Rochedo do Farol",
			"pos": Vector2(3960.0, -2620.0), "radius": 125.0, "height": 23.0,
			"kind": &"lighthouse", "raca": &"anao",
			"dock_dir": Vector2(-0.74, 0.67).normalized(),
		},
		{
			"id": "ilhota_vulcanica", "nome": "Ilhota Vulcânica",
			"pos": Vector2(3050.0, 3060.0), "radius": 128.0, "height": 30.0,
			"kind": &"volcanic", "raca": &"draconiano",
			"dock_dir": Vector2(-0.68, -0.73).normalized(),
		},
	]

func _apply_ocean_islands(h: float, x: float, z: float) -> float:
	var p := Vector2(x, z)
	for isl in ocean_islands():
		var c: Vector2 = isl["pos"]
		var rad: float = float(isl["radius"])
		var d := p.distance_to(c)
		if d > rad * 1.45:
			continue
		var wob := _coast_noise.get_noise_2d(x * 1.6 + 41.0, z * 1.6 - 19.0) * 0.12
		var ir := rad * (1.0 + wob)
		if d > ir * 1.32:
			continue
		var peak_h: float = float(isl["height"])
		var kind: StringName = isl["kind"]
		var rel := p - c
		var ang := atan2(rel.y, rel.x)
		var detail_n := _detail.get_noise_2d(x * 1.8, z * 1.8) * 2.2
		var isl_h := SEA_FLOOR

		if kind == &"atoll":
			# Anel de areia/cristal com lagoa turquesa rasa no centro e canal navegável ao sudeste.
			var ring_dist := absf(d - ir * 0.60)
			var rim := 1.0 - smoothstep(ir * 0.14, ir * 0.44, ring_dist)
			var lagoon := 1.0 - smoothstep(ir * 0.42, ir * 0.65, d)
			var chan_diff := absf(wrapf(ang - 1.10, -PI, PI))
			var chan_cut := 1.0 - smoothstep(0.16, 0.34, chan_diff)
			rim *= (1.0 - chan_cut * 0.92)
			var base_atoll := lerpf(SEA_FLOOR, -2.2, lagoon)
			isl_h = lerpf(base_atoll, peak_h + detail_n * 0.6, rim)
		elif kind == &"lighthouse":
			# Rochedo costeiro com platô plano no topo (farol) e enseada de pouso a sudoeste.
			var rise := 1.0 - smoothstep(ir * 0.22, ir * 1.08, d)
			var raw_r := lerpf(SEA_FLOOR, peak_h + detail_n * 0.8, pow(rise, 0.78))
			var cove_diff := absf(wrapf(ang - 2.38, -PI, PI))
			var cove := (1.0 - smoothstep(0.22, 0.55, cove_diff)) * smoothstep(ir * 0.28, ir * 0.78, d)
			raw_r = lerpf(raw_r, 3.2, cove * 0.72)
			if d < 26.0:
				raw_r = lerpf(raw_r, peak_h, 1.0 - smoothstep(14.0, 26.0, d))
			isl_h = raw_r
		elif kind == &"volcanic":
			# Cone vulcânico de basalto com pequena cratera de lava no topo e praia negra a noroeste.
			var rise := 1.0 - smoothstep(ir * 0.12, ir * 1.06, d)
			var cone := lerpf(SEA_FLOOR, peak_h + detail_n, pow(rise, 1.05))
			var crater := exp(-pow(d / 20.0, 2.0)) * 9.5
			var cove_diff := absf(wrapf(ang + 2.32, -PI, PI))
			var cove := (1.0 - smoothstep(0.20, 0.52, cove_diff)) * smoothstep(ir * 0.35, ir * 0.85, d)
			isl_h = lerpf(cone - crater, 2.8, cove * 0.65)
		else:
			# Ilha arenosa com colina suave e baía abrigada para naufrágio a nordeste.
			var rise := 1.0 - smoothstep(ir * 0.14, ir * 1.08, d)
			var dome := lerpf(SEA_FLOOR, peak_h + detail_n * 0.9, pow(rise, 0.82))
			var bay_diff := absf(wrapf(ang + 0.78, -PI, PI))
			var bay := (1.0 - smoothstep(0.24, 0.60, bay_diff)) * smoothstep(ir * 0.30, ir * 0.82, d)
			isl_h = lerpf(dome, 2.6, bay * 0.68)

		h = maxf(h, isl_h)
	return h

## Raio orgânico da margem do Lago Central na direção de (x, z).
func lake_radius_at(x: float, z: float) -> float:
	var base_r: float = float(lake.get("raio", 420.0))
	var n := _coast_noise.get_noise_2d(x * 0.55 + 17.0, z * 0.55 - 23.0)
	return base_r * (1.0 + n * 0.13)

## Altura exata da superfície de um rio em (x, z), compartilhada entre física (natação) e malha 3D.
func river_surface_y(x: float, z: float, raw_level: float, depth: float, is_magma: bool = false) -> float:
	var target_y := raw_level - (1.8 if is_magma else 1.2)
	var bed_h := _sample_heights(x, z)
	return clampf(target_y, bed_h + 0.6, bed_h + depth * 0.92)

func _carve_river(h: float, x: float, z: float, river: Dictionary) -> float:
	var pts: PackedVector2Array = river["pontos"]
	var levels: PackedFloat32Array = river["niveis"]
	var width: float = river["largura"]
	var depth: float = river["profundidade"]
	var p := Vector2(x, z)
	var best_d := INF
	var best_level := 0.0
	for i in range(pts.size() - 1):
		var a := pts[i]
		var b := pts[i + 1]
		var ab := b - a
		var t := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 0.0001), 0.0, 1.0)
		var closest := a + ab * t
		var d := p.distance_to(closest)
		if d < best_d:
			best_d = d
			best_level = lerpf(levels[i], levels[i + 1], t)
	if best_d > width * 2.4:
		return h
	var bank := 1.0 - smoothstep(width * 0.6, width * 2.4, best_d)
	var bed := best_level - depth
	var target := lerpf(h, minf(h, bed), bank)
	if best_d < width * 0.55:
		target = minf(target, bed)
	return target

## Nível da água em (x, z) ou -INF onde não há água.
## Sincronizado com as malhas do Lago Central, rios e oceano.
func get_water_level(x: float, z: float) -> float:
	var terrain_h := _sample_heights(x, z)
	var lake_c: Vector2 = lake["centro"]
	var lake_lvl: float = float(lake["nivel"])
	var dl := Vector2(x, z).distance_to(lake_c)
	var lr := lake_radius_at(x, z)
	if dl < lr * 0.98:
		if terrain_h < lake_lvl - 0.15:
			return lake_lvl
		return -INF
	for river in rivers:
		if StringName(river["tipo"]) == &"magma":
			continue
		var near := _nearest_river(x, z, river)
		if float(near["dist"]) < float(river["largura"]) * 0.56:
			var sy := river_surface_y(x, z, float(near["level"]), float(river["profundidade"]), false)
			if terrain_h < sy - 0.1:
				return sy
	if terrain_h < 0.0:
		return 0.0
	return -INF

## Poças tóxicas do pântano Orc (perigo ambiental: veneno + lama pesada).
static func swamp_hazards() -> Array[Dictionary]:
	return [
		{"pos": Vector2(-2760, -1380), "radius": 15.0},
		{"pos": Vector2(-3280, -1420), "radius": 16.0},
		{"pos": Vector2(-2680, -760),  "radius": 14.0},
		{"pos": Vector2(-3220, -640),  "radius": 15.0},
		{"pos": Vector2(-2160, -1160), "radius": 14.0},
		{"pos": Vector2(-2460, -1580), "radius": 15.0},
		{"pos": Vector2(-3620, -920),  "radius": 16.0},
		{"pos": Vector2(-2020, -720),  "radius": 13.0},
		{"pos": Vector2(-2980, -1620), "radius": 14.0},
		{"pos": Vector2(-3460, -1160), "radius": 15.0},
	]

## Verdadeiro se (x, z) está dentro de um atoleiro tóxico do pântano Orc.
func is_in_toxic_bog(x: float, z: float) -> bool:
	for bog in swamp_hazards():
		var c: Vector2 = bog["pos"]
		var r: float = float(bog["radius"])
		var dx := x - c.x
		var dz := z - c.y
		if dx * dx + dz * dz <= r * r:
			return true
	return false

## Nível do magma em (x, z) ou -INF fora do Rio de Magma ou caldeira vulcânica.
func get_magma_level(x: float, z: float) -> float:
	if Vector2(x, z).distance_to(_volcano_center) < 128.0:
		return get_height_fast(_volcano_center.x, _volcano_center.y) + 8.0
	for river in rivers:
		if StringName(river["tipo"]) != &"magma":
			continue
		var near := _nearest_river(x, z, river)
		if float(near["dist"]) < float(river["largura"]) * 0.55:
			return float(near["level"]) - 1.5
	return -INF

func _nearest_river(x: float, z: float, river: Dictionary) -> Dictionary:
	var pts: PackedVector2Array = river["pontos"]
	var levels: PackedFloat32Array = river["niveis"]
	var p := Vector2(x, z)
	var best := {"dist": INF, "level": 0.0}
	for i in range(pts.size() - 1):
		var a := pts[i]
		var b := pts[i + 1]
		var ab := b - a
		var t := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 0.0001), 0.0, 1.0)
		var d := p.distance_to(a + ab * t)
		if d < best["dist"]:
			best = {"dist": d, "level": lerpf(levels[i], levels[i + 1], t)}
	return best

## Centro médio (centroide) de cada território em terras emersas.
## Usado para posicionar rótulos no mapamundi.
func territory_centroids() -> Dictionary:
	var sums: Array = []
	var counts: Array = []
	sums.resize(config.biomes.size())
	counts.resize(config.biomes.size())
	for k in config.biomes.size():
		sums[k] = Vector2.ZERO
		counts[k] = 0
	for j in grid.y:
		for i in grid.x:
			var idx := j * grid.x + i
			if _heights[idx] < 2.0:
				continue
			var bi := _biome_index[idx]
			sums[bi] += Vector2(origin.x + i * step, origin.y + j * step)
			counts[bi] += 1
	var out := {}
	for k in config.biomes.size():
		if counts[k] > 0:
			out[config.biomes[k].id] = sums[k] / float(counts[k])
	return out

## Gera a imagem do mapamundi a partir dos dados já calculados do continente.
## Inclui relevo sombreado (hillshading), curvas de nível sutis, lago central,
## batimetria costeira, fronteiras entre territórios, estradas e rios.
func build_map_image() -> Image:
	var img := Image.create(grid.x, grid.y, false, Image.FORMAT_RGBA8)
	var light_dir := Vector3(-0.65, 0.56, -0.51).normalized()
	var inv_two_step := 1.0 / (2.0 * step)
	var z_exag := 2.6
	var lake_center: Vector2 = lake.get("centro", Vector2(0.0, -150.0))
	var lake_rad: float = float(lake.get("raio", 420.0))
	var lake_rad_shore := lake_rad * 1.16

	var draco_idx := -1
	for k in config.biomes.size():
		if config.biomes[k].id == &"draconiano":
			draco_idx = k
			break

	for j in grid.y:
		var wz := origin.y + float(j) * step
		var j_prev := maxi(j - 1, 0)
		var j_next := mini(j + 1, grid.y - 1)
		var row := j * grid.x
		var row_prev := j_prev * grid.x
		var row_next := j_next * grid.x
		for i in grid.x:
			var wx := origin.x + float(i) * step
			var idx := row + i
			var h := _heights[idx]
			var c: Color

			# Lago Central (Aethra): margem orgânica + preserva a Ilha Central emersa.
			var dl := Vector2(wx, wz).distance_to(lake_center)
			var lr_local := lake_radius_at(wx, wz)
			var lake_lvl: float = float(lake.get("nivel", 2.0))
			if dl < lr_local and h < lake_lvl - 0.15:
				var lt := clampf(1.0 - dl / maxf(lr_local, 1.0), 0.0, 1.0)
				c = Color("#4da1bd").lerp(Color("#1b5c82"), pow(lt, 0.75))
				if dl > lr_local - step * 1.4 or (dl > 54.0 and dl < 76.0):
					c = c.lerp(Color("#89c9d4"), 0.35)
				img.set_pixel(i, j, c)
				continue

			if h < 0.0:
				var depth_t := clampf(-h / 45.0, 0.0, 1.0)
				c = Color("#4b92b5").lerp(Color("#113454"), pow(depth_t, 0.72))
				# Faixa rasa costeira + batimetria sutil.
				if h > -6.0:
					c = c.lerp(Color("#77bfd0"), clampf((6.0 + h) / 6.0, 0.0, 1.0) * 0.42)
				elif int(floor(-h / 12.0)) != int(floor(-_heights[row_next + i] / 12.0)):
					c = c.darkened(0.08)
				img.set_pixel(i, j, c)
				continue

			var i_prev := maxi(i - 1, 0)
			var i_next := mini(i + 1, grid.x - 1)
			var bi := _biome_index[idx]

			# Cor base por elevação e bioma (praias diferenciadas, picos nevados e cratera vulcânica).
			if h < 2.2:
				if bi == draco_idx:
					c = Color("#3a3235")
				elif dl < lake_rad_shore:
					c = Color("#b8ad86")
				else:
					c = Color("#cbb98b")
			else:
				c = _colors[idx]
				if h > 185.0 and bi != draco_idx:
					var snow_t := smoothstep(185.0, 260.0, h)
					c = c.lerp(Color("#edf3fa"), snow_t * 0.82)
				elif bi == draco_idx:
					var dv := Vector2(wx, wz).distance_to(_volcano_center)
					if dv < 130.0:
						var lava_t := 1.0 - smoothstep(45.0, 130.0, dv)
						c = c.lerp(Color("#ff621c"), lava_t * 0.92)
					elif dv < 520.0:
						c = c.lerp(Color("#251b1e"), (1.0 - dv / 520.0) * 0.45)

			# Hillshading direcional (luz NW) a partir das derivadas de altura.
			var dh_x := (_heights[row + i_next] - _heights[row + i_prev]) * inv_two_step
			var dh_z := (_heights[row_next + i] - _heights[row_prev + i]) * inv_two_step
			var nrm := Vector3(-dh_x * z_exag, 1.0, -dh_z * z_exag).normalized()
			var ndl := clampf(nrm.dot(light_dir), 0.0, 1.0)
			var shade := lerpf(0.58, 1.24, ndl)
			# Matiz frio sutil nas sombras e quente nas faces iluminadas.
			var r_ch := clampf(c.r * shade * lerpf(0.94, 1.03, ndl), 0.0, 1.0)
			var g_ch := clampf(c.g * shade * lerpf(0.96, 1.01, ndl), 0.0, 1.0)
			var b_ch := clampf(c.b * shade * lerpf(1.04, 0.96, ndl), 0.0, 1.0)
			c = Color(r_ch, g_ch, b_ch, 1.0)

			# Curvas de nível sutis a cada 45 m em elevações maiores.
			if h >= 20.0:
				var band := int(floor(h / 45.0))
				var band_e := int(floor(_heights[row + i_next] / 45.0))
				var band_s := int(floor(_heights[row_next + i] / 45.0))
				if band != band_e or band != band_s:
					c = c.darkened(0.16)

			# Contorno nítido de linha de costa onde terra encontra mar.
			if _heights[row + i_prev] < 0.0 or _heights[row + i_next] < 0.0 \
					or _heights[row_prev + i] < 0.0 or _heights[row_next + i] < 0.0:
				c = c.darkened(0.32)

			img.set_pixel(i, j, c)

	# Fronteiras sutis entre territórios em terras emersas.
	for j in grid.y:
		for i in grid.x:
			var idx := j * grid.x + i
			if _heights[idx] < 0.0:
				continue
			var bi := _biome_index[idx]
			var is_border := (i + 1 < grid.x and _heights[idx + 1] >= 0.0 and _biome_index[idx + 1] != bi) \
				or (j + 1 < grid.y and _heights[idx + grid.x] >= 0.0 and _biome_index[idx + grid.x] != bi)
			if is_border and ((i + j) % 3 != 0):
				img.set_pixel(i, j, img.get_pixel(i, j).darkened(0.42))

	# Estradas continentais (borda suave + miolo pergaminho nítido).
	for road in roads:
		_draw_map_polyline(img, road["pontos"], Color("#3c2e1c"), 1.65, 0.58)
		_draw_map_polyline(img, road["pontos"], Color("#dec28c"), 0.95, 0.95)
	# Rios (margem escura + curso d'água/magma vibrante, sem riscar por cima da Ilha Central).
	for river in rivers:
		var is_mag := StringName(river["tipo"]) == &"magma"
		var border_col := Color("#5c1c08") if is_mag else Color("#144666")
		var rcol := Color("#ff6a22") if is_mag else Color("#3aa2d6")
		_draw_map_polyline(img, river["pontos"], border_col, 2.45, 0.72, not is_mag)
		_draw_map_polyline(img, river["pontos"], rcol, 1.75, 0.96, not is_mag)
	img.generate_mipmaps()
	return img

func _draw_map_polyline(img: Image, pts: PackedVector2Array, color: Color,
		radius: float, alpha: float = 1.0, skip_lake_interior: bool = false) -> void:
	var r_ceil := ceili(radius)
	var r2 := radius * radius
	var lake_c: Vector2 = lake.get("centro", Vector2(0.0, -150.0))
	var lake_skip_r := float(lake.get("raio", 420.0)) * 0.88
	for i in range(pts.size() - 1):
		var a := pts[i]
		var b := pts[i + 1]
		var steps := maxi(int(a.distance_to(b) / (step * 0.45)), 2)
		for s in steps + 1:
			var p := a.lerp(b, float(s) / float(steps))
			if skip_lake_interior and p.distance_to(lake_c) < lake_skip_r:
				continue
			var px := int(round((p.x - origin.x) / step))
			var py := int(round((p.y - origin.y) / step))
			for dy in range(-r_ceil, r_ceil + 1):
				for dx in range(-r_ceil, r_ceil + 1):
					if float(dx * dx + dy * dy) > r2:
						continue
					var ix := px + dx
					var iy := py + dy
					if ix >= 0 and ix < grid.x and iy >= 0 and iy < grid.y:
						if alpha >= 0.99:
							img.set_pixel(ix, iy, color)
						else:
							var prev := img.get_pixel(ix, iy)
							img.set_pixel(ix, iy, prev.lerp(color, alpha))

## Fator de aplainamento em (x, z): rejeição rápida via distância ao quadrado (sem sqrt).
func flat_zone_factor(x: float, z: float) -> float:
	var best := 0.0
	for i in flat_zones.size():
		var zc: Vector2 = flat_zones[i]["center"]
		var radius: float = float(flat_zones[i]["radius"])
		var dx := x - zc.x
		var dz := z - zc.y
		var outer := radius * 1.45
		var d2 := dx * dx + dz * dz
		if d2 >= outer * outer:
			continue
		if d2 <= radius * radius:
			return 1.0
		var t := 1.0 - smoothstep(radius, outer, sqrt(d2))
		best = maxf(best, t)
	return best

## Verdadeiro se (x, z) cai na área construída de algum assentamento (sem sqrt).
func is_in_settlement(x: float, z: float) -> bool:
	for i in flat_zones.size():
		var zc: Vector2 = flat_zones[i]["center"]
		var clear_r: float = float(flat_zones[i].get("clear_radius", flat_zones[i]["radius"]))
		var dx := x - zc.x
		var dz := z - zc.y
		if dx * dx + dz * dz <= clear_r * clear_r:
			return true
	return false

## Altura rápida (apenas bilinear, sem micro-ruído): usada em consultas de inclinação.
func get_height_fast(x: float, z: float) -> float:
	return _sample_heights(x, z)

## Altura interpolada (bilinear) em coordenadas de mundo, com micro-relevo
## zerado nos platôs de assentamento e suavizado sobre estradas para circulação fluida.
func get_height(x: float, z: float) -> float:
	var h := _sample_heights(x, z)
	if h > 1.0:
		var flat := flat_zone_factor(x, z)
		if flat < 0.999:
			var road_smooth := 0.25 if is_on_road(x, z, 1.5) else 1.0
			var land := smoothstep(1.0, 8.0, h)
			h += _micro.get_noise_2d(x * 0.08, z * 0.08) * 0.35 * land * (1.0 - flat) * road_smooth
	return h

func _sample_heights(x: float, z: float) -> float:
	var fx := (x - origin.x) / step
	var fz := (z - origin.y) / step
	var i := clampi(int(floor(fx)), 0, grid.x - 2)
	var j := clampi(int(floor(fz)), 0, grid.y - 2)
	var tx := clampf(fx - i, 0.0, 1.0)
	var tz := clampf(fz - j, 0.0, 1.0)
	var h00 := _heights[j * grid.x + i]
	var h10 := _heights[j * grid.x + i + 1]
	var h01 := _heights[(j + 1) * grid.x + i]
	var h11 := _heights[(j + 1) * grid.x + i + 1]
	return lerpf(lerpf(h00, h10, tx), lerpf(h01, h11, tx), tz)

## Índice do bioma dominante em (x, z).
func get_biome_index(x: float, z: float) -> int:
	var i := clampi(int((x - origin.x) / step), 0, grid.x - 1)
	var j := clampi(int((z - origin.y) / step), 0, grid.y - 1)
	return _biome_index[j * grid.x + i]

func get_biome_id(x: float, z: float) -> StringName:
	return config.biomes[get_biome_index(x, z)].id

## Peso contínuo [0..1] de um bioma específico em (x, z) para transições suaves de vegetação.
func get_biome_weight(x: float, z: float, biome_id: StringName) -> float:
	var weights := biome_weights(x, z)
	for k in config.biomes.size():
		if config.biomes[k].id == biome_id:
			return weights[k]
	return 0.0

## Preenche cor + máscaras de superfície (UV: estrada/neve, UV2: umidade/brasa) em uma única passada
## sem alocar dicionários por vértice, com transição contínua nas fronteiras de bioma.
func sample_terrain_vertex(x: float, z: float, height: float, slope: float,
		out_colors: PackedColorArray, out_uv: PackedVector2Array,
		out_uv2: PackedVector2Array, out_idx: int) -> void:
	var fx := (x - origin.x) / step
	var fz := (z - origin.y) / step
	var i := clampi(int(floor(fx)), 0, grid.x - 2)
	var j := clampi(int(floor(fz)), 0, grid.y - 2)
	var tx := clampf(fx - i, 0.0, 1.0)
	var tz := clampf(fz - j, 0.0, 1.0)
	var idx00 := j * grid.x + i
	var idx10 := idx00 + 1
	var idx01 := idx00 + grid.x
	var idx11 := idx01 + 1
	var c := _colors[idx00].lerp(_colors[idx10], tx).lerp(_colors[idx01].lerp(_colors[idx11], tx), tz)

	# Caminho rápido O(1) dentro de um único bioma; mistura contínua nas fronteiras de território.
	var b00 := _biome_index[idx00]
	var single_biome := (b00 == _biome_index[idx10] and b00 == _biome_index[idx01] and b00 == _biome_index[idx11])
	var rock_col: Color
	var shore_col: Color
	var draco_w := 0.0
	var sombrio_w := 0.0
	var orc_w := 0.0
	if single_biome:
		rock_col = config.biomes[b00].color_detail
		shore_col = _biome_shore_colors[b00]
		if b00 == _idx_draco:
			draco_w = 1.0
		elif b00 == _idx_sombrio:
			sombrio_w = 1.0
		elif b00 == _idx_orc:
			orc_w = 1.0
	else:
		var weights := biome_weights(x, z)
		rock_col = Color(0.0, 0.0, 0.0, 1.0)
		shore_col = Color(0.0, 0.0, 0.0, 1.0)
		for k in config.biomes.size():
			var w := weights[k]
			if w <= 0.0001:
				continue
			var rd := config.biomes[k].color_detail
			var sc := _biome_shore_colors[k]
			rock_col.r += rd.r * w; rock_col.g += rd.g * w; rock_col.b += rd.b * w
			shore_col.r += sc.r * w; shore_col.g += sc.g * w; shore_col.b += sc.b * w
		if _idx_draco >= 0:
			draco_w = weights[_idx_draco]
		if _idx_sombrio >= 0:
			sombrio_w = weights[_idx_sombrio]
		if _idx_orc >= 0:
			orc_w = weights[_idx_orc]

	var rock := smoothstep(0.30, 0.70, slope)
	c = c.lerp(rock_col, rock * 0.85)

	var ember_factor := 0.0
	if draco_w > 0.02:
		var dv := Vector2(x, z).distance_to(_volcano_center)
		var heat := clampf(1.0 - dv / 1350.0, 0.0, 1.0)
		var crack := smoothstep(0.74, 0.92, absf(_detail.get_noise_2d(x * 0.55, z * 0.55)))
		c = c.lerp(Color("#1d1619"), heat * 0.48 * draco_w)
		var em := crack * (0.28 + heat * 0.55) * draco_w
		c = c.lerp(Color("#f25c16"), em)
		ember_factor = clampf(em * (0.45 + heat * 0.85), 0.0, 1.0)
	if sombrio_w > 0.02:
		var blight := smoothstep(0.12, 0.65, _detail.get_noise_2d(x * 0.25, z * 0.25))
		c = c.lerp(Color("#6b3aa6"), blight * 0.35 * sombrio_w)
		c = c.lerp(Color("#4f4b54"), (1.0 - blight) * 0.30 * sombrio_w)
	if orc_w > 0.02:
		var mud := smoothstep(10.0, 2.5, height)
		c = c.lerp(Color("#25301a"), mud * 0.55 * orc_w)

	var snow_factor := 0.0
	if height > 190.0 and draco_w < 0.95:
		snow_factor = smoothstep(190.0, 245.0, height) * (1.0 - smoothstep(0.55, 0.85, slope)) * (1.0 - draco_w)
		c = c.lerp(Color("#e8eff7"), snow_factor * 0.88)

	if height < 3.6:
		c = c.lerp(shore_col, smoothstep(3.6, 0.0, height) * 0.85)

	var road_factor := 0.0
	if height >= 2.0 and is_on_road(x, z, 0.0):
		var road_info := _nearest_road(x, z)
		var rw: float = float(road_info["width"])
		var rd: float = float(road_info["dist"])
		if rd < rw * 1.45:
			var rcol: Color = road_info["color"]
			var shoulder := 1.0 - smoothstep(rw * 0.85, rw * 1.45, rd)
			var track := 1.0 - smoothstep(rw * 0.45, rw * 0.92, rd)
			c = c.lerp(rcol.darkened(0.24), shoulder * 0.65)
			c = c.lerp(rcol.lightened(0.16), track * 0.92)
			road_factor = clampf(maxf(track, shoulder * 0.55), 0.0, 1.0)
			snow_factor *= (1.0 - track * 0.75)

	# Umidade nas margens do mar, lago central e rios em qualquer altitude (O(1) via _water_mask).
	var wet_factor := 1.0 - smoothstep(0.0, 2.2, height)
	if not _water_mask.is_empty() and _water_mask[idx00] != 0:
		var w_lvl := _nearest_water_surface(x, z)
		if w_lvl > -1000.0:
			var bank_wet := 1.0 - smoothstep(0.0, 2.6, maxf(height - w_lvl, 0.0))
			wet_factor = maxf(wet_factor, bank_wet)
			if bank_wet > 0.05 and height > 3.0:
				c = c.lerp(shore_col.darkened(0.15), bank_wet * 0.42)

	c.a = 1.0
	out_colors[out_idx] = c
	out_uv[out_idx] = Vector2(road_factor, snow_factor)
	out_uv2[out_idx] = Vector2(clampf(wet_factor, 0.0, 1.0), ember_factor)

## Nível d'água próximo (lago ou rio) para cálculo de margem úmida.
func _nearest_water_surface(x: float, z: float) -> float:
	var lc: Vector2 = lake.get("centro", Vector2(0.0, -150.0))
	var lr: float = float(lake.get("raio", 420.0))
	if Vector2(x, z).distance_to(lc) <= lr + 20.0:
		return float(lake.get("nivel", 2.0))
	for river in rivers:
		if StringName(river["tipo"]) == &"magma":
			continue
		var near := _nearest_river(x, z, river)
		if float(near["dist"]) <= float(river["largura"]) * 1.45:
			return float(near["level"]) - 1.2
	return -INF

## Cor do terreno (hand-painted) misturando paleta do bioma + inclinação.
func get_terrain_color(x: float, z: float, height: float, slope: float) -> Color:
	var tmp_c := PackedColorArray([Color.WHITE])
	var tmp_uv := PackedVector2Array([Vector2.ZERO])
	var tmp_uv2 := PackedVector2Array([Vector2.ZERO])
	sample_terrain_vertex(x, z, height, slope, tmp_c, tmp_uv, tmp_uv2, 0)
	return tmp_c[0]
