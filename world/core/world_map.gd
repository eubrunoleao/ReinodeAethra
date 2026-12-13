class_name WorldMap
extends RefCounted
## Mapa-mestre do continente: amostragem determinística de bioma + altura.
## Gera uma grade grossa uma única vez (bake), com cores de terreno já
## misturadas por bioma, e responde consultas baratas por bilinear.

const SEA_FLOOR := -45.0
const CACHE_VERSION := 8

var config: WorldConfig
var grid: Vector2i = Vector2i.ZERO
var step: float = 16.0
var origin: Vector2 = Vector2.ZERO

var _heights: PackedFloat32Array = PackedFloat32Array()
var _biome_index: PackedByteArray = PackedByteArray()
var _colors: PackedColorArray = PackedColorArray()
var rivers: Array[Dictionary] = []
var roads: Array[Dictionary] = []
var lake: Dictionary = {}
## Áreas aplainadas (assentamentos): {"center": Vector2, "radius": float}.
var flat_zones: Array[Dictionary] = []
var _zone_levels: PackedFloat32Array = PackedFloat32Array()

var _warp: FastNoiseLite
var _detail: FastNoiseLite
var _island_noise: FastNoiseLite
var _coast_noise: FastNoiseLite
var _micro: FastNoiseLite
var _plain: FastNoiseLite
var _volcano_center := Vector2(3400.0, 2300.0)
var _volcano_radius := 900.0
var _volcano_height := 420.0

func _init(cfg: WorldConfig) -> void:
	config = cfg
	step = config.map_sample_step
	grid = config.map_grid_size()
	origin = Vector2(-config.world_width * 0.5, -config.world_depth * 0.5)
	_warp = _make_noise(config.world_seed, 0.00055, 3, 2.0, 0.50)
	_detail = _make_noise(config.world_seed + 7, 0.004, 5, 2.1, 0.48)
	_island_noise = _make_noise(config.world_seed + 13, 0.00035, 4, 2.0, 0.50)
	_coast_noise = _make_noise(config.world_seed + 21, 0.0018, 3, 2.0, 0.50)
	_micro = _make_noise(config.world_seed + 31, 0.09, 3, 2.1, 0.45)
	_plain = _make_noise(config.world_seed + 41, 0.0008, 3, 2.0, 0.50)
	_define_waterways()
	_define_roads()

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
		"largura": 6.0,
		"cor": Color("#9f8a66"),
		"pontos": PackedVector2Array([
			Vector2(-3200, 1400), Vector2(-1800, 1550), Vector2(-360, 1550),
			Vector2(1050, 2050), Vector2(2300, 2600),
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
			var h := _compute_height(x, z, weights)
			_heights[idx] = h
			_colors[idx] = _blend_color(x, z, weights, h)
	_post_bake_pass()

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
	return true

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
		col = col.lerp(Color("#c9b98a"), clampf((4.0 - h) / 4.0, 0.0, 1.0) * 0.55)
	if h >= 2.2:
		var road_info := _nearest_road(x, z)
		var rw: float = float(road_info["width"])
		var rd: float = float(road_info["dist"])
		if rd < rw * 1.35:
			var rt := 1.0 - smoothstep(rw * 0.55, rw * 1.35, rd)
			var rcol: Color = road_info["color"]
			col = col.lerp(rcol, rt * 0.85)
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

## Verdadeiro se (x, z) cai sobre alguma estrada continental (evita árvores no caminho).
func is_on_road(x: float, z: float, extra_margin: float = 0.0) -> bool:
	var info := _nearest_road(x, z)
	return float(info["dist"]) <= float(info["width"]) + extra_margin

## Cruzamentos reais entre estradas e rios (usados para construir pontes automáticas).
func road_river_crossings() -> Array[Dictionary]:
	var crossings: Array[Dictionary] = []
	for road in roads:
		var rpts: PackedVector2Array = road["pontos"]
		for i in range(rpts.size() - 1):
			var a1 := rpts[i]
			var a2 := rpts[i + 1]
			for river in rivers:
				if StringName(river["tipo"]) == &"magma":
					continue
				var wpts: PackedVector2Array = river["pontos"]
				var wlevels: PackedFloat32Array = river["niveis"]
				for j in range(wpts.size() - 1):
					var b1 := wpts[j]
					var b2 := wpts[j + 1]
					var hit := _segment_intersect_2d(a1, a2, b1, b2)
					if hit.has("pos"):
						var pos: Vector2 = hit["pos"]
						var tb: float = float(hit["tb"])
						var rdir := (a2 - a1).normalized()
						crossings.append({
							"pos": pos,
							"dir": rdir,
							"width": float(river["largura"]),
							"water_level": lerpf(wlevels[j], wlevels[j + 1], tb),
							"river_name": String(river["nome"]),
						})
	return crossings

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
	# 1. Relevo por bioma (cada território tem caráter próprio).
	var h := 0.0
	var base_avg := 0.0
	for k in config.biomes.size():
		var b := config.biomes[k]
		var w := weights[k]
		if w < 0.001:
			continue
		var base := b.base_height - b.basin_depth
		base_avg += base * w
		var hills := _detail.get_noise_2d(x * b.noise_scale, z * b.noise_scale) * b.hilliness
		var ridge := 0.0
		if b.mountain_mask > 0.0:
			var ridge_n := 1.0 - absf(_detail.get_noise_2d(x * 0.6, z * 0.6))
			ridge = pow(ridge_n, 2.2) * b.mountain_mask * 260.0
			var ridge_fine := 1.0 - absf(_detail.get_noise_2d(x * 1.7 + 90.0, z * 1.7 - 40.0))
			ridge += pow(ridge_fine, 3.0) * b.mountain_mask * 90.0
		h += w * (base + hills + ridge)
	# 1b. Abertura de planícies: suaviza o relevo em manchas amplas.
	var plain := smoothstep(0.05, 0.55, _plain.get_noise_2d(x, z))
	h = lerpf(h, base_avg, plain * 0.4)
	# 2. Cone vulcânico dracônico.
	var dv := Vector2(x, z).distance_to(_volcano_center)
	if dv < _volcano_radius:
		var t := 1.0 - dv / _volcano_radius
		var cone := pow(t, 1.7) * _volcano_height
		var crater := exp(-pow(dv / 120.0, 2.0)) * 55.0
		h += cone - crater
	# 3. Máscara de ilha (costa irregular).
	var nx := x / (config.world_width * 0.5)
	var nz := z / (config.world_depth * 0.5)
	var r := sqrt(nx * nx + nz * nz)
	r += _island_noise.get_noise_2d(x, z) * 0.14 + _coast_noise.get_noise_2d(x, z) * 0.04
	var land := 1.0 - smoothstep(0.70, 1.02, r)
	h = lerpf(SEA_FLOOR, h, land)
	# 4. Lago central.
	var dl := Vector2(x, z).distance_to(lake["centro"])
	if dl < lake["raio"]:
		var lt := 1.0 - smoothstep(lake["raio"] * 0.55, lake["raio"], dl)
		h = minf(h, lerpf(h, lake["nivel"] - lake["profundidade"], lt))
	# 5. Rios (vales em V e leito).
	for river in rivers:
		h = _carve_river(h, x, z, river)
	return h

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
## Considera oceano (0 m), lago central e rios (exceto magma).
func get_water_level(x: float, z: float) -> float:
	var dl := Vector2(x, z).distance_to(lake["centro"])
	if dl < float(lake["raio"]) * 0.95:
		return float(lake["nivel"])
	for river in rivers:
		if StringName(river["tipo"]) == &"magma":
			continue
		var near := _nearest_river(x, z, river)
		if near["dist"] < float(river["largura"]) * 0.5:
			return near["level"] - 1.2
	if _sample_heights(x, z) < 0.0:
		return 0.0
	return -INF

## Nível do magma em (x, z) ou -INF fora do Rio de Magma (para dano/risco ambiental).
func get_magma_level(x: float, z: float) -> float:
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
## Inclui linhas escuras nas fronteiras entre territórios.
func build_map_image() -> Image:
	var img := Image.create(grid.x, grid.y, false, Image.FORMAT_RGBA8)
	for j in grid.y:
		for i in grid.x:
			var idx := j * grid.x + i
			var h := _heights[idx]
			var c: Color
			if h < 0.0:
				var t := clampf(-h / 45.0, 0.0, 1.0)
				c = Color("#4a86ad").lerp(Color("#123a5c"), t)
			elif h < 2.0:
				c = Color("#c9b98a")
			else:
				c = _colors[idx]
			img.set_pixel(i, j, c)
	# Fronteiras: onde o bioma dominante muda, escurece os dois lados da linha.
	for j in grid.y:
		for i in grid.x:
			var idx := j * grid.x + i
			var bi := _biome_index[idx]
			if i + 1 < grid.x and _biome_index[idx + 1] != bi:
				img.set_pixel(i, j, img.get_pixel(i, j).darkened(0.62))
				img.set_pixel(i + 1, j, img.get_pixel(i + 1, j).darkened(0.62))
			if j + 1 < grid.y and _biome_index[idx + grid.x] != bi:
				img.set_pixel(i, j, img.get_pixel(i, j).darkened(0.62))
				img.set_pixel(i, j + 1, img.get_pixel(i, j + 1).darkened(0.62))
	# Desenha rios (água e magma) e estradas continentais no mapamundi.
	for road in roads:
		_draw_map_polyline(img, road["pontos"], Color("#d8c399"), 1)
	for river in rivers:
		var rcol := Color("#ff6a1a") if StringName(river["tipo"]) == &"magma" else Color("#3ca4d4")
		_draw_map_polyline(img, river["pontos"], rcol, 2)
	img.generate_mipmaps()
	return img

func _draw_map_polyline(img: Image, pts: PackedVector2Array, color: Color, thickness: int) -> void:
	for i in range(pts.size() - 1):
		var a := pts[i]
		var b := pts[i + 1]
		var steps := maxi(int(a.distance_to(b) / (step * 0.5)), 2)
		for s in steps + 1:
			var p := a.lerp(b, float(s) / float(steps))
			var px := int((p.x - origin.x) / step)
			var py := int((p.y - origin.y) / step)
			for dy in range(-thickness, thickness + 1):
				for dx in range(-thickness, thickness + 1):
					if dx * dx + dy * dy > thickness * thickness + 1:
						continue
					var ix := px + dx
					var iy := py + dy
					if ix >= 0 and ix < grid.x and iy >= 0 and iy < grid.y:
						img.set_pixel(ix, iy, color)

## Fator de aplainamento em (x, z): 1.0 dentro de um platô de assentamento,
## decaindo suavemente até 0.0 fora da margem de transição.
func flat_zone_factor(x: float, z: float) -> float:
	var best := 0.0
	var p := Vector2(x, z)
	for i in flat_zones.size():
		var zc: Vector2 = flat_zones[i]["center"]
		var radius: float = float(flat_zones[i]["radius"])
		var d := p.distance_to(zc)
		if d <= radius:
			return 1.0
		if d < radius * 1.45:
			var t := 1.0 - smoothstep(radius, radius * 1.45, d)
			best = maxf(best, t)
	return best

## Verdadeiro se (x, z) cai na área construída de algum assentamento
## (usado pelo ChunkManager para não gerar árvores/grama dentro das cidades).
func is_in_settlement(x: float, z: float) -> bool:
	var p := Vector2(x, z)
	for i in flat_zones.size():
		var zc: Vector2 = flat_zones[i]["center"]
		var clear_r: float = float(flat_zones[i].get("clear_radius", flat_zones[i]["radius"]))
		if p.distance_to(zc) <= clear_r:
			return true
	return false

## Altura interpolada (bilinear) em coordenadas de mundo, com micro-relevo
## zerado dentro dos platôs de assentamento para não enterrar ruas nem flutuar casas.
func get_height(x: float, z: float) -> float:
	var h := _sample_heights(x, z)
	if h > 1.0:
		var flat := flat_zone_factor(x, z)
		if flat < 0.999:
			var land := smoothstep(1.0, 8.0, h)
			h += _micro.get_noise_2d(x * 0.08, z * 0.08) * 0.35 * land * (1.0 - flat)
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

## Cor do terreno (hand-painted) misturando paleta do bioma + inclinação.
func get_terrain_color(x: float, z: float, height: float, slope: float) -> Color:
	var fx := (x - origin.x) / step
	var fz := (z - origin.y) / step
	var i := clampi(int(floor(fx)), 0, grid.x - 2)
	var j := clampi(int(floor(fz)), 0, grid.y - 2)
	var tx := clampf(fx - i, 0.0, 1.0)
	var tz := clampf(fz - j, 0.0, 1.0)
	var c00 := _colors[j * grid.x + i]
	var c10 := _colors[j * grid.x + i + 1]
	var c01 := _colors[(j + 1) * grid.x + i]
	var c11 := _colors[(j + 1) * grid.x + i + 1]
	var c := c00.lerp(c10, tx).lerp(c01.lerp(c11, tx), tz)
	var b := config.biomes[get_biome_index(x, z)]
	var rock := smoothstep(0.38, 0.8, slope)
	c = c.lerp(b.color_detail, rock * 0.8)
	if height < 3.0:
		c = c.lerp(Color("#c9b98a"), smoothstep(3.0, 0.0, height) * 0.8)
	return c
