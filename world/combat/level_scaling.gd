class_name LevelScaling
extends RefCounted
## Curva de PvP com retornos decrescentes.
##
## O nível dá vantagem real, mas a curva cresce menos que linearmente no
## início e só satura muito alto. Uma diferença de 1 nível é quase neutra;
## 10 níveis já pesam bastante; 20 níveis satura no limite.
##
## referência: 1 nível 1,06x · 3 níveis 1,20x · 5 níveis 1,36x ·
##             10 níveis 1,85x · 15 níveis 2,46x · 20 níveis 3,0x (limite)

const LINEAR := 0.06
const QUADRATIC := 0.0025
const MIN_FACTOR := 0.35
const MAX_FACTOR := 3.0

static func advantage(attacker_level: int, defender_level: int) -> int:
	return attacker_level - defender_level

## Multiplicador de confronto. "intensity" permite modos mais suaves
## (arena/duelo) sem mudar os atributos permanentes.
static func factor(level_advantage: int, intensity := 1.0) -> float:
	var a := float(level_advantage)
	var i := maxf(intensity, 0.0)
	var magnitude := 1.0 + LINEAR * absf(a) * i + QUADRATIC * a * a * i
	if level_advantage >= 0:
		return clampf(magnitude, 1.0, MAX_FACTOR)
	return clampf(1.0 / magnitude, MIN_FACTOR, 1.0)

## Faixa textual usada no relatório e em testes.
static func band(level_advantage: int) -> String:
	var absolute := absi(level_advantage)
	if absolute <= 1:
		return "equilibrado"
	var label := "leve"
	if absolute <= 2:
		label = "leve"
	elif absolute <= 3:
		label = "relevante"
	elif absolute <= 5:
		label = "considerável"
	elif absolute <= 9:
		label = "clara"
	else:
		label = "expressiva"
	return ("vantagem " if level_advantage > 0 else "desvantagem ") + label

## Vida sugerida para NPCs/inimigos com base no nível (jogadores usam Fighter).
static func health_multiplier(level: int) -> float:
	return 1.0 + float(maxi(level - 1, 0)) * 0.10
