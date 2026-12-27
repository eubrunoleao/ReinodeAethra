class_name BiomeDef
extends Resource
## Definição de um bioma do continente de Aethra.
## Guarda geografia, paleta e parâmetros de geração de terreno.

@export var id: StringName = &"humano"
@export var display_name: String = "Humanos"
@export var area_km2: float = 10.0
## Centro do território em coordenadas de mundo (x, z), em metros.
@export var center: Vector2 = Vector2.ZERO
## Raio de influência (m).
@export var radius: float = 1600.0
## Altura média do relevo (m).
@export var base_height: float = 20.0
## Amplitude das colinas (m).
@export var hilliness: float = 18.0
## Máscara de montanha (0..1) aplicada ao ruído de cristas.
@export var mountain_mask: float = 0.0
## Depressão de bacia (pântano) em metros.
@export var basin_depth: float = 0.0
## Cor primária do terreno (hand-painted).
@export var color_primary: Color = Color("#7fa24e")
## Cor secundária.
@export var color_secondary: Color = Color("#d9b45a")
## Cor de detalhe (rocha, areia, magma...).
@export var color_detail: Color = Color("#b45a3c")
## Cor da folhagem dominante.
@export var foliage_tint: Color = Color("#5c9a45")
## Cor da luz ambiente do bioma.
@export var ambient_light: Color = Color("#bfd4e6")
## Névoa atmosférica do bioma.
@export var fog_color: Color = Color("#cfd8e3")
@export var fog_density: float = 0.35
## Escala do ruído de detalhe.
@export var noise_scale: float = 1.0

func to_dict() -> Dictionary:
	return {
		"id": String(id), "nome": display_name, "area_km2": area_km2,
		"centro": [center.x, center.y], "raio": radius,
		"altura_base": base_height, "colinas": hilliness,
		"montanha": mountain_mask, "bacia": basin_depth,
		"cor_primaria": color_primary.to_html(), "cor_secundaria": color_secondary.to_html(),
		"cor_detalhe": color_detail.to_html(), "folhagem": foliage_tint.to_html(),
	}
