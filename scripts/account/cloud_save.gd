extends Node
## Persistência do progresso: arquivo local versionado + transporte HTTP
## opcional para a nuvem.
##
## Contrato esperado do backend (quando backend_url está configurada):
##   GET  {backend_url}/profile
##        Authorization: Bearer <access_token do Google>
##        200 {"version": int, "updated_at": int, "data": {...}} | 404 | 401
##   PUT  {backend_url}/profile
##        Authorization: Bearer <access_token do Google>
##        {"version": int, "updated_at": int, "data": {...}}
##        200 ... | 401 | 409 {"version": int, "data": {...}} (conflito)
##
## O servidor deve validar o token do Google, resolver a conta interna e
## aplicar Row Level Security: o cliente nunca é a autoridade final.
## Sem backend configurado, tudo continua funcionando localmente.

signal profile_fetched(record: Dictionary)
signal push_finished(ok: bool, message: String)
signal conflict(remote: Dictionary)
signal request_failed(message: String)

const LOCAL_PATH := "user://profile.save"

var backend_url := ""

# --- Local ------------------------------------------------------------------

func has_local() -> bool:
	return FileAccess.file_exists(LOCAL_PATH)

func load_local() -> Dictionary:
	if not has_local():
		return {}
	var text := FileAccess.get_file_as_string(LOCAL_PATH)
	var parsed: Variant = JSON.parse_string(text)
	return parsed if parsed is Dictionary else {}

## Grava o progresso. version < 0 incrementa a versão atual; caso contrário
## usa a versão informada (resolução de conflito).
func save_local(data: Dictionary, version := -1) -> Dictionary:
	var current := load_local()
	var next_version := int(current.get("version", 0)) + 1 if version < 0 else version
	var record := {
		"version": next_version,
		"updated_at": int(Time.get_unix_time_from_system()),
		"data": data,
	}
	var file := FileAccess.open(LOCAL_PATH, FileAccess.WRITE)
	if file == null:
		push_warning("AETHRA: não foi possível salvar %s" % LOCAL_PATH)
		return current
	file.store_string(JSON.stringify(record, "\t"))
	file.close()
	return record

# --- Nuvem ------------------------------------------------------------------

func fetch(token: String) -> void:
	if backend_url == "":
		request_failed.emit("Servidor de nuvem não configurado.")
		return
	var http := HTTPRequest.new()
	add_child(http)
	http.request_completed.connect(func(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
		http.queue_free()
		if result != HTTPRequest.RESULT_SUCCESS:
			request_failed.emit("Falha de conexão com o servidor.")
			return
		match code:
			401: request_failed.emit("Sessão expirada (401).")
			404: profile_fetched.emit({})
			_:
				if code < 200 or code >= 300:
					request_failed.emit("Servidor respondeu HTTP %d." % code)
					return
				var parsed: Variant = JSON.parse_string(body.get_string_from_utf8())
				if parsed is Dictionary:
					profile_fetched.emit(parsed)
				else:
					request_failed.emit("Resposta inválida do servidor.")
	)
	var headers := PackedStringArray(["Authorization: Bearer " + token])
	if http.request(backend_url + "/profile", headers, HTTPClient.METHOD_GET) != OK:
		http.queue_free()
		request_failed.emit("Não foi possível iniciar a requisição.")

func push(token: String, record: Dictionary) -> void:
	if backend_url == "":
		request_failed.emit("Servidor de nuvem não configurado.")
		return
	var http := HTTPRequest.new()
	add_child(http)
	http.request_completed.connect(func(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
		http.queue_free()
		if result != HTTPRequest.RESULT_SUCCESS:
			request_failed.emit("Falha de conexão com o servidor.")
			return
		if code == 401:
			push_finished.emit(false, "Sessão expirada (401).")
		elif code == 409:
			var parsed: Variant = JSON.parse_string(body.get_string_from_utf8())
			conflict.emit(parsed if parsed is Dictionary else {})
		elif code >= 200 and code < 300:
			push_finished.emit(true, "Progresso sincronizado.")
		else:
			push_finished.emit(false, "Servidor respondeu HTTP %d." % code)
	)
	var headers := PackedStringArray([
		"Authorization: Bearer " + token,
		"Content-Type: application/json",
	])
	if http.request(backend_url + "/profile", headers, HTTPClient.METHOD_PUT, JSON.stringify(record)) != OK:
		http.queue_free()
		request_failed.emit("Não foi possível iniciar a requisição.")
