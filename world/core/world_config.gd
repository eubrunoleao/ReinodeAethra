class_name WorldConfig
extends Resource
## Configuração-mestre do continente de Aethra (10 × 7 km = 70 km²).

@export var world_seed: int = 20261213
## Largura (eixo X) em metros.
@export var world_width: float = 10000.0
## Profundidade (eixo Z) em metros.
@export var world_depth: float = 7000.0
## Nível do mar.
@export var sea_level: float = 0.0
## Tamanho do chunk de terreno (m).
@export var chunk_size: float = 128.0
## Distância máxima de carregamento (m).
@export var view_distance: float = 1536.0
## Distância em que o chunk é descarregado (m) (histerese).
@export var unload_distance: float = 1792.0
## Resolução da grade de amostragem do mapa (m por amostra).
@export var map_sample_step: float = 16.0
## Resolução máxima da malha por chunk (segmentos no LOD 0).
@export var chunk_resolution: int = 32
## Orçamento de geração por frame (ms).
@export var generation_budget_ms: float = 5.0
## Biomas (seis territórios).
@export var biomes: Array[BiomeDef] = []

func get_biome(id: StringName) -> BiomeDef:
	for b in biomes:
		if b.id == id:
			return b
	return null

func map_grid_size() -> Vector2i:
	return Vector2i(int(world_width / map_sample_step) + 1, int(world_depth / map_sample_step) + 1)
