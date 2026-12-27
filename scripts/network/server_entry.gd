class_name ServerEntry
extends Resource
## Dados de um servidor exibido no navegador de servidores.

@export var id := ""
@export var nome := ""
@export var regiao := ""
@export var endereco := ""
@export var porta := 7000
@export var jogadores := 0
@export var max_jogadores := 0
@export var ping := 0
@export var versao := ""
@export var senha := false
@export var descricao := ""
## "local" entra direto no mundo; "online" tenta conectar por ENet.
@export var modo := "local"


static func from_dict(data: Dictionary) -> ServerEntry:
	var entrada := ServerEntry.new()
	entrada.id = str(data.get("id", ""))
	entrada.nome = str(data.get("nome", "Servidor"))
	entrada.regiao = str(data.get("regiao", ""))
	entrada.endereco = str(data.get("endereco", ""))
	entrada.porta = int(data.get("porta", 7000))
	entrada.jogadores = int(data.get("jogadores", 0))
	entrada.max_jogadores = int(data.get("max_jogadores", 0))
	entrada.ping = int(data.get("ping", 0))
	entrada.versao = str(data.get("versao", ""))
	entrada.senha = bool(data.get("senha", false))
	entrada.descricao = str(data.get("descricao", ""))
	entrada.modo = str(data.get("modo", "local"))
	return entrada


func endereco_completo() -> String:
	if endereco.is_empty():
		return "local"
	return "%s:%d" % [endereco, porta]


func lotacao_texto() -> String:
	if max_jogadores <= 0:
		return str(jogadores)
	return "%d/%d" % [jogadores, max_jogadores]
