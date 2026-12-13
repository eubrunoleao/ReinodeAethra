extends Node3D
## Demonstra as animacoes dos packs na galeria: cada personagem alterna entre
## uma sequencia de animacoes a cada INTERVAL segundos e a legenda mostra qual
## esta tocando. As bibliotecas UAL1/UAL2 vem dos packs Universal Animation Library.

const INTERVAL := 5.0

const ANIMACOES := [
	"UAL1/Idle", "UAL1/Walk", "UAL1/Jog_Fwd", "UAL1/Dance",
	"UAL2/Sword_Regular_Combo", "UAL2/Melee_Hook", "UAL1/Crouch_Idle",
	"UAL2/Farm_Harvest", "UAL1/Sprint", "UAL2/Idle_Shield",
]

var _elapsed := 0.0
var _passo := 0
var _personagens: Array[Node] = []


func _ready() -> void:
	for i in 12:
		var personagem := get_node_or_null("Personagem_%d" % i)
		if personagem != null:
			_personagens.append(personagem)
	_aplicar()


func _process(delta: float) -> void:
	_elapsed += delta
	if _elapsed < INTERVAL:
		return
	_elapsed = 0.0
	_passo += 1
	_aplicar()


func _aplicar() -> void:
	for i in _personagens.size():
		var personagem := _personagens[i]
		var player := personagem.get_node_or_null("AnimationPlayer") as AnimationPlayer
		if player == null:
			continue
		var animacao: String = ANIMACOES[(_passo + i) % ANIMACOES.size()]
		if _existe(player, animacao):
			player.play(animacao)
			var legenda := get_node_or_null("Legenda_%d" % i) as Label3D
			if legenda != null:
				legenda.text = "%s %s\n%s" % [
					personagem.get_meta("raca", ""), personagem.get_meta("genero", ""), animacao]


func _existe(player: AnimationPlayer, caminho: String) -> bool:
	var partes := caminho.split("/", true, 1)
	if partes.size() == 2:
		var lib := player.get_animation_library(partes[0])
		return lib != null and lib.has_animation(partes[1])
	return player.has_animation(caminho)
