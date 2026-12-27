extends Node
## Conta do jogador: login Google (OAuth 2.0 + OIDC via PKCE), sessão
## persistida, perfil local e sincronização opcional com a nuvem.
##
## Sem Client ID ou backend configurados, o jogo continua funcionando com
## o perfil local e a interface informa exatamente o que falta. O sistema
## nunca simula um login bem-sucedido.

signal state_changed
signal profile_changed
signal sync_state_changed(message: String)
signal sync_conflict(info: String)
signal progress_restored(data: Dictionary)

const GoogleAuthScript := preload("res://scripts/account/google_auth.gd")
const CloudSaveScript := preload("res://scripts/account/cloud_save.gd")
const ProfileStore := preload("res://scripts/account/profile_store.gd")

const CONFIG_PATH := "res://config/account.json"
const SESSION_PATH := "user://account.session"
const TOKEN_ENDPOINT := "https://oauth2.googleapis.com/token"
const REVOKE_ENDPOINT := "https://oauth2.googleapis.com/revoke"

enum State { SIGNED_OUT, WAITING, SIGNED_IN, ERROR, EXPIRED }

var state := State.SIGNED_OUT
var message := ""
var profile: Dictionary = {}
var sync_state := "ocioso"
var sync_message := ""

var client_id := ""
var redirect_port := 8976
var backend_url := ""

var _auth: Node
var _cloud
var _session: Dictionary = {}
var _last_sync := ""
var _sync_cooldown := 0.0
var _pending_remote: Dictionary = {}

func _ready() -> void:
	_load_config()
	_cloud = CloudSaveScript.new()
	_cloud.name = "CloudSave"
	_cloud.backend_url = backend_url
	add_child(_cloud)
	_cloud.profile_fetched.connect(_on_remote_profile)
	_cloud.push_finished.connect(_on_push_finished)
	_cloud.conflict.connect(_on_cloud_conflict)
	_cloud.request_failed.connect(_on_request_failed)
	_restore_session()

func _process(delta: float) -> void:
	_sync_cooldown = maxf(_sync_cooldown - delta, 0.0)

# --- Configuração ------------------------------------------------------------

func _load_config() -> void:
	client_id = OS.get_environment("AETHRA_GOOGLE_CLIENT_ID")
	backend_url = OS.get_environment("AETHRA_BACKEND_URL")
	var port_env := OS.get_environment("AETHRA_OAUTH_PORT")
	if port_env != "":
		redirect_port = int(port_env)
	if FileAccess.file_exists(CONFIG_PATH):
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(CONFIG_PATH))
		if parsed is Dictionary:
			client_id = str(parsed.get("google_client_id", client_id))
			backend_url = str(parsed.get("backend_url", backend_url))
			redirect_port = int(parsed.get("oauth_redirect_port", redirect_port))
	if backend_url != "" and not backend_url.ends_with("/"):
		backend_url = backend_url.trim_suffix("/")

func google_configured() -> bool:
	return client_id != ""

func backend_configured() -> bool:
	return backend_url != ""

# --- Estado ------------------------------------------------------------------

func is_signed_in() -> bool:
	return state == State.SIGNED_IN

func status_text() -> String:
	match state:
		State.WAITING: return "Aguardando autorização do Google…"
		State.SIGNED_IN: return "Conta Google conectada"
		State.ERROR: return "Erro: " + message
		State.EXPIRED: return "Sessão expirada"
	return "Conta Google desconectada"

func sync_summary() -> String:
	if sync_state == "" or sync_state == "ocioso":
		return "nenhuma sincronização realizada"
	return "%s%s" % [sync_state.capitalize().replace("_", " "),
		(" · " + sync_message) if sync_message != "" else ""]

func last_sync_text() -> String:
	return _last_sync if _last_sync != "" else "nunca"

func _set_state(new_state: State, text: String) -> void:
	state = new_state
	message = text
	state_changed.emit()

func _set_sync(new_state: String, text: String) -> void:
	sync_state = new_state
	sync_message = text
	sync_state_changed.emit(text)

# --- Login Google ------------------------------------------------------------

func connect_google() -> void:
	if client_id == "":
		_set_state(State.ERROR,
			"Client ID do Google não configurado. Crie config/account.json (veja config/account.example.json) ou defina AETHRA_GOOGLE_CLIENT_ID.")
		return
	if _auth != null and is_instance_valid(_auth):
		_auth.queue_free()
	_auth = GoogleAuthScript.new()
	add_child(_auth)
	_auth.auth_started.connect(func(_url: String) -> void:
		_set_state(State.WAITING, "Aguardando autorização no navegador…"))
	_auth.auth_failed.connect(func(text: String) -> void:
		_set_state(State.ERROR, text))
	_auth.auth_succeeded.connect(_on_auth_succeeded)
	_set_state(State.WAITING, "Abrindo o navegador…")
	_auth.start(client_id, redirect_port)

func cancel_auth() -> void:
	if _auth != null and is_instance_valid(_auth):
		_auth.cancel()

func _on_auth_succeeded(tokens: Dictionary, claims: Dictionary) -> void:
	var previous_refresh := str(_session.get("refresh_token", ""))
	profile = {
		"sub": str(claims.get("sub", "")),
		"email": str(claims.get("email", "")),
		"name": str(claims.get("name", claims.get("given_name", "Jogador"))),
		"picture": str(claims.get("picture", "")),
	}
	_session = {
		"access_token": str(tokens.get("access_token", "")),
		"refresh_token": str(tokens.get("refresh_token", previous_refresh)),
		"expires_at": int(Time.get_unix_time_from_system()) + int(tokens.get("expires_in", 3600)),
		"profile": profile,
	}
	_save_session()
	_set_state(State.SIGNED_IN, "Conta conectada.")
	profile_changed.emit()
	sync_now()

func disconnect_google() -> void:
	var token := str(_session.get("access_token", ""))
	if token != "":
		_revoke(token)
	_session = {}
	profile = {}
	_pending_remote = {}
	var dir := DirAccess.open("user://")
	if dir != null and dir.file_exists("account.session"):
		dir.remove("account.session")
	_set_state(State.SIGNED_OUT, "Conta desconectada.")
	profile_changed.emit()
	_set_sync("ocioso", "")

func _revoke(token: String) -> void:
	var http := HTTPRequest.new()
	add_child(http)
	http.request_completed.connect(func(_result: int, _code: int, _headers: PackedStringArray, _body: PackedByteArray) -> void:
		http.queue_free())
	http.request(REVOKE_ENDPOINT + "?token=" + token.uri_encode())

# --- Sessão persistida -------------------------------------------------------

## Chave derivada da máquina: ofuscação, não segurança real. Em produção o
## refresh token deve ir para o cofre de credenciais do sistema operacional.
func _session_key() -> String:
	var machine := OS.get_unique_id()
	if machine == "":
		machine = "aethra-local"
	return machine.sha256_text()

func _save_session() -> void:
	var file := FileAccess.open_encrypted_with_pass(SESSION_PATH, FileAccess.WRITE, _session_key())
	if file == null:
		return
	file.store_string(JSON.stringify(_session))
	file.close()

func _load_session() -> Dictionary:
	if not FileAccess.file_exists(SESSION_PATH):
		return {}
	var file := FileAccess.open_encrypted_with_pass(SESSION_PATH, FileAccess.READ, _session_key())
	if file == null:
		return {}
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	file.close()
	return parsed if parsed is Dictionary else {}

func _restore_session() -> void:
	var saved := _load_session()
	if saved.is_empty():
		return
	_session = saved
	var saved_profile: Variant = saved.get("profile", {})
	profile = saved_profile if saved_profile is Dictionary else {}
	_set_state(State.SIGNED_IN, "Sessão restaurada.")
	profile_changed.emit()

func _with_access_token(callback: Callable) -> void:
	if _session.is_empty():
		callback.call("")
		return
	if int(_session.get("expires_at", 0)) > int(Time.get_unix_time_from_system()) + 60:
		callback.call(str(_session.get("access_token", "")))
		return
	var refresh := str(_session.get("refresh_token", ""))
	if refresh == "":
		_set_state(State.EXPIRED, "Sessão expirada. Conecte a conta Google novamente.")
		callback.call("")
		return
	_refresh_access_token(refresh, callback)

func _refresh_access_token(refresh: String, callback: Callable) -> void:
	var http := HTTPRequest.new()
	add_child(http)
	http.request_completed.connect(func(result: int, code: int, _headers: PackedStringArray, response: PackedByteArray) -> void:
		http.queue_free()
		var parsed: Variant = JSON.parse_string(response.get_string_from_utf8()) if code == 200 else null
		if result != HTTPRequest.RESULT_SUCCESS or not (parsed is Dictionary) \
				or not (parsed as Dictionary).has("access_token"):
			_set_state(State.EXPIRED, "Sessão expirada. Conecte a conta Google novamente.")
			callback.call("")
			return
		var data: Dictionary = parsed
		_session["access_token"] = str(data["access_token"])
		_session["expires_at"] = int(Time.get_unix_time_from_system()) + int(data.get("expires_in", 3600))
		_save_session()
		callback.call(str(data["access_token"])))
	var body := "client_id=%s&grant_type=refresh_token&refresh_token=%s" % [
		client_id.uri_encode(), refresh.uri_encode()]
	if http.request(TOKEN_ENDPOINT, ["Content-Type: application/x-www-form-urlencoded"],
			HTTPClient.METHOD_POST, body) != OK:
		http.queue_free()
		_set_state(State.EXPIRED, "Sessão expirada. Conecte a conta Google novamente.")
		callback.call("")

# --- Progresso e sincronização ----------------------------------------------

func load_local_profile() -> Dictionary:
	var record: Variant = _cloud.load_local()
	var data: Variant = record.get("data", {})
	return data if data is Dictionary else {}

func save_profile(data: Dictionary) -> void:
	_cloud.save_local(data)
	if is_signed_in() and backend_configured() and _sync_cooldown <= 0.0:
		_sync_cooldown = 30.0
		sync_now()

func sync_now() -> void:
	if not is_signed_in():
		_set_sync("erro", "Conecte a conta Google antes de sincronizar.")
		return
	if not backend_configured():
		_set_sync("sem_servidor", "Servidor de nuvem não configurado; o progresso fica salvo neste computador.")
		return
	_with_access_token(func(token: String) -> void:
		if token == "":
			return
		_set_sync("sincronizando", "Enviando progresso…")
		_cloud.push(token, _cloud.load_local()))

func fetch_progress() -> void:
	if not is_signed_in() or not backend_configured():
		return
	_with_access_token(func(token: String) -> void:
		if token == "":
			return
		_set_sync("sincronizando", "Consultando a nuvem…")
		_cloud.fetch(token))

func _on_remote_profile(remote: Dictionary) -> void:
	if remote.is_empty():
		_set_sync("sincronizado", "Nenhum progresso na nuvem ainda.")
		return
	var local: Dictionary = _cloud.load_local()
	if int(remote.get("version", 0)) > int(local.get("version", 0)):
		_pending_remote = remote
		_set_sync("conflito", "A nuvem tem uma versão mais nova.")
		sync_conflict.emit("Nuvem: versão %d\nLocal: versão %d\n\nUsar a nuvem substitui o progresso deste computador." % [
			int(remote.get("version", 0)), int(local.get("version", 0))])
	else:
		_set_sync("sincronizado", "A versão local já é a mais recente.")

func _on_push_finished(ok: bool, text: String) -> void:
	if ok:
		_last_sync = Time.get_datetime_string_from_system(false, true)
		_set_sync("sincronizado", text)
	else:
		_set_sync("pendente", text)

func _on_cloud_conflict(remote: Dictionary) -> void:
	_pending_remote = remote
	_set_sync("conflito", "Conflito de versões com a nuvem.")
	sync_conflict.emit("Nuvem: versão %d\nLocal: versão %d\n\nUsar a nuvem substitui o progresso deste computador." % [
		int(remote.get("version", 0)), int(_cloud.load_local().get("version", 0))])

func _on_request_failed(text: String) -> void:
	var new_state := "offline" if text.to_lower().contains("conexão") else "erro"
	_set_sync(new_state, text)

## Resolve o conflito: true = nuvem, false = manter local.
func resolve_sync_conflict(use_remote: bool) -> void:
	if _pending_remote.is_empty():
		_set_sync("erro", "Nenhum conflito pendente.")
		return
	if use_remote:
		var data: Variant = _pending_remote.get("data", {})
		var restored: Dictionary = data if data is Dictionary else {}
		_cloud.save_local(restored, int(_pending_remote.get("version", 1)))
		_pending_remote = {}
		_set_sync("sincronizado", "Progresso da nuvem aplicado.")
		progress_restored.emit(restored)
	else:
		# Mantém o local, mas com versão acima da nuvem: o servidor valida
		# a monotonicidade e recusa sobrescritas silenciosas.
		var next_version := int(_pending_remote.get("version", 0)) + 1
		var local: Dictionary = _cloud.load_local()
		_cloud.save_local(local.get("data", {}), next_version)
		_pending_remote = {}
		_set_sync("pendente", "Mantido o progresso local; será enviado.")
		sync_now()

func profile_snapshot(profile_data: PlayerProfile) -> Dictionary:
	return ProfileStore.to_dict(profile_data)

func apply_snapshot(profile_data: PlayerProfile, data: Dictionary) -> void:
	ProfileStore.apply(profile_data, data)
