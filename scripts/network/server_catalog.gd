class_name ServerCatalog
extends RefCounted
## Fonte da lista de servidores do menu.
##
## Hoje le o JSON local em res://config/servers.json. Quando houver backend,
## basta trocar carregar() por uma consulta HTTP mantendo o mesmo retorno.

const CAMINHO_LOCAL := "res://config/servers.json"


static func carregar(caminho: String = CAMINHO_LOCAL) -> Array[ServerEntry]:
	var lista: Array[ServerEntry] = []
	if not FileAccess.file_exists(caminho):
		return lista
	var texto := FileAccess.get_file_as_string(caminho)
	var dados: Variant = JSON.parse_string(texto)
	if not (dados is Dictionary):
		return lista
	var servidores: Variant = (dados as Dictionary).get("servidores", [])
	if not (servidores is Array):
		return lista
	for item in servidores:
		if item is Dictionary:
			lista.append(ServerEntry.from_dict(item))
	return lista


## Cria uma entrada avulsa para o campo de conexao direta ("host:porta").
static func entrada_direta(texto: String) -> ServerEntry:
	var limpo := texto.strip_edges()
	if limpo.is_empty():
		return null
	var endereco := limpo
	var porta := 7000
	if limpo.contains(":"):
		var partes := limpo.rsplit(":", true, 1)
		endereco = partes[0]
		porta = int(partes[1]) if partes.size() > 1 else porta
	var entrada := ServerEntry.new()
	entrada.id = "direto-" + limpo
	entrada.nome = "Conexão direta · " + limpo
	entrada.regiao = "Direta"
	entrada.endereco = endereco
	entrada.porta = porta
	entrada.modo = "online"
	entrada.descricao = "Servidor informado manualmente."
	return entrada
