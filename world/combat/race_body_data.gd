class_name RaceBodyData
extends RefCounted
## Dimensões de combate por raça, derivadas das cápsulas reais dos modelos
## em res://characters (radius/height vistos nas cenas importadas).
##
## Separação de responsabilidades:
## - "colisao": CapsuleShape3D que impede atravessar o mundo.
## - "hurtbox": volumes internos que podem receber dano (cabeça, tronco, pernas).
## - "hitbox": não fica aqui; é gerada pela arma/habilidade.
##
## Nenhuma raça usa a mesma hurtbox por padrão: altura, raio, ombros e massa
## vêm da tabela. Chifres, caudas e efeitos visuais não entram na hurtbox.

const RACES := {
	"humano": {
		"nome": "Humano", "altura": 1.8, "raio": 0.35, "massa": 1.0,
		"ombros": 0.64, "vida_base": 100, "postura_base": 100,
		"ajuste_tronco": 1.0, "ajuste_pernas": 1.0,
	},
	"elfo": {
		"nome": "Elfo", "altura": 1.836, "raio": 0.35, "massa": 0.95,
		"ombros": 0.60, "vida_base": 92, "postura_base": 92,
		"ajuste_tronco": 0.96, "ajuste_pernas": 1.02,
	},
	"anao": {
		"nome": "Anão", "altura": 1.296, "raio": 0.301, "massa": 1.25,
		"ombros": 0.58, "vida_base": 118, "postura_base": 118,
		"ajuste_tronco": 1.10, "ajuste_pernas": 0.82,
	},
	"orc": {
		"nome": "Orc", "altura": 1.89, "raio": 0.378, "massa": 1.2,
		"ombros": 0.72, "vida_base": 112, "postura_base": 112,
		"ajuste_tronco": 1.12, "ajuste_pernas": 1.0,
	},
	"draconiano": {
		"nome": "Draconiano", "altura": 1.944, "raio": 0.371, "massa": 1.1,
		"ombros": 0.66, "vida_base": 104, "postura_base": 104,
		"ajuste_tronco": 1.04, "ajuste_pernas": 1.04,
	},
	"sombrio": {
		"nome": "Sombrio", "altura": 1.872, "raio": 0.35, "massa": 0.98,
		"ombros": 0.61, "vida_base": 96, "postura_base": 96,
		"ajuste_tronco": 0.98, "ajuste_pernas": 1.0,
	},
}

## Multiplicador de dano por parte do corpo. Cabeça recompensa precisão;
## pernas punem menos que o tronco.
const PART_MULTIPLIERS := {
	"cabeca": 1.5,
	"tronco": 1.0,
	"pernas": 0.8,
}

static func ids() -> Array:
	return RACES.keys()

static func profile(race_id: String) -> Dictionary:
	return RACES.get(race_id, RACES["humano"])

static func height(race_id: String) -> float:
	return float(profile(race_id).get("altura", 1.8))

static func radius(race_id: String) -> float:
	return float(profile(race_id).get("raio", 0.35))

static func mass(race_id: String) -> float:
	return float(profile(race_id).get("massa", 1.0))

static func shoulder_width(race_id: String) -> float:
	return float(profile(race_id).get("ombros", 0.64))

static func eye_height(race_id: String) -> float:
	return height(race_id) * 0.92

static func center_height(race_id: String) -> float:
	return height(race_id) * 0.5

static func base_health(race_id: String) -> float:
	return float(profile(race_id).get("vida_base", 100))

static func base_posture(race_id: String) -> float:
	return float(profile(race_id).get("postura_base", 100))

## Parâmetros da cápsula física (mesma leitura das cenas importadas).
static func collision_capsule(race_id: String) -> Dictionary:
	return {"radius": radius(race_id), "height": height(race_id)}

## Partes da hurtbox, proporcionais ao corpo real.
## Retorna [{parte, forma, offset, tamanho, multiplicador}].
static func hurtbox_parts(race_id: String) -> Array:
	var def := profile(race_id)
	var h := float(def.get("altura", 1.8))
	var r := float(def.get("raio", 0.35))
	var shoulder := float(def.get("ombros", 0.64))
	var torso_scale := float(def.get("ajuste_tronco", 1.0))
	var leg_scale := float(def.get("ajuste_pernas", 1.0))
	var head_radius := maxf(0.13, h * 0.075)
	var head_center := h - head_radius - h * 0.015
	var torso_height := h * 0.34 * torso_scale
	var torso_center := h * 0.62
	var leg_height := h * 0.42 * leg_scale
	var leg_center := leg_height * 0.5
	return [
		{
			"parte": "cabeca", "forma": "esfera",
			"offset": Vector3(0.0, head_center, 0.0),
			"tamanho": Vector3(head_radius, head_radius, head_radius),
			"multiplicador": PART_MULTIPLIERS["cabeca"],
		},
		{
			"parte": "tronco", "forma": "caixa",
			"offset": Vector3(0.0, torso_center, 0.0),
			"tamanho": Vector3(shoulder * 0.78, torso_height, r * 1.05),
			"multiplicador": PART_MULTIPLIERS["tronco"],
		},
		{
			"parte": "pernas", "forma": "caixa",
			"offset": Vector3(0.0, leg_center, 0.0),
			"tamanho": Vector3(r * 1.55, leg_height, r * 0.95),
			"multiplicador": PART_MULTIPLIERS["pernas"],
		},
	]

## Altura de referência do centro do peito, usada pelo travamento de alvo.
static func chest_height(race_id: String) -> float:
	return height(race_id) * 0.62
