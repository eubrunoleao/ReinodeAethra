extends Node
## Autenticação Google com OAuth 2.0 + OpenID Connect no fluxo nativo
## "Authorization Code with PKCE": abre o navegador do sistema, recebe o
## código em um servidor loopback (127.0.0.1) e troca o código por tokens.
##
## Nunca pede senha do Google ao jogador e nunca embute client secret:
## apps nativos ("Desktop app") são clientes públicos e usam PKCE.
## A assinatura do id_token é validada pelo backend; aqui verificamos
## emissor, público e validade apenas para exibição/estado local.

signal auth_started(url: String)
signal auth_failed(message: String)
signal auth_succeeded(tokens: Dictionary, claims: Dictionary)

const AUTH_ENDPOINT := "https://accounts.google.com/o/oauth2/v2/auth"
const TOKEN_ENDPOINT := "https://oauth2.googleapis.com/token"
const SCOPE := "openid email profile"
const TIMEOUT_SECONDS := 180.0

var client_id := ""
var redirect_port := 8976

var _code_verifier := ""
var _state := ""
var _server: TCPServer
var _peer: StreamPeerTCP
var _buffer := ""
var _elapsed := 0.0
var _exchange: HTTPRequest
var _done := false

func start(p_client_id: String, p_port: int) -> void:
	client_id = p_client_id
	redirect_port = p_port
	_code_verifier = _random_urlsafe(32)
	_state = _random_urlsafe(16)
	var challenge := _sha256_base64url(_code_verifier)
	var redirect_uri := "http://127.0.0.1:%d" % redirect_port

	_server = TCPServer.new()
	var err := _server.listen(redirect_port, "127.0.0.1")
	if err != OK:
		_fail("Não foi possível abrir a porta %d para receber o login (erro %d)." % [redirect_port, err])
		return

	var url := AUTH_ENDPOINT + "?" + "&".join([
		"client_id=" + client_id.uri_encode(),
		"redirect_uri=" + redirect_uri.uri_encode(),
		"response_type=code",
		"scope=" + SCOPE.uri_encode(),
		"code_challenge=" + challenge,
		"code_challenge_method=S256",
		"state=" + _state,
		"access_type=offline",
		"prompt=select_account",
	])
	auth_started.emit(url)
	OS.shell_open(url)

func cancel() -> void:
	_cleanup()
	_fail("Autenticação cancelada.")

func _process(delta: float) -> void:
	if _done:
		return
	_elapsed += delta
	if _elapsed > TIMEOUT_SECONDS:
		_cleanup()
		_fail("Tempo esgotado aguardando a autorização no navegador.")
		return
	if _server == null:
		return
	if _peer == null:
		if _server.is_connection_available():
			_peer = _server.take_connection()
			_buffer = ""
		return
	var available := _peer.get_available_bytes()
	if available <= 0:
		return
	_buffer += _peer.get_utf8_string(available)
	if _buffer.find("\r\n\r\n") >= 0:
		_handle_http_request(_buffer)

func _handle_http_request(request: String) -> void:
	var first_line := request.get_slice("\r\n", 0)
	var parts := first_line.split(" ")
	var target := parts[1] if parts.size() > 1 else "/"
	var query := target.get_slice("?", 1)
	var params := {}
	for pair in query.split("&"):
		if pair == "":
			continue
		params[pair.get_slice("=", 0).uri_decode()] = pair.get_slice("=", 1).uri_decode()

	_respond("<html><head><meta charset=\"utf-8\"><title>Aethra</title></head>"
		+ "<body style=\"background:#0a1020;color:#e8dfc0;font-family:sans-serif;text-align:center;padding-top:80px\">"
		+ "<h2>Reino de Aethra</h2><p>Autenticação recebida. Você já pode voltar ao jogo.</p></body></html>")
	_cleanup()

	if str(params.get("state", "")) != _state:
		_fail("Resposta de autenticação inválida (state não confere).")
		return
	if params.has("error"):
		_fail("Autorização recusada: " + str(params["error"]))
		return
	var code := str(params.get("code", ""))
	if code == "":
		_fail("Nenhum código de autorização recebido.")
		return
	_exchange_code(code)

func _respond(html: String) -> void:
	if _peer == null:
		return
	var body := html.to_utf8_buffer()
	var header := "HTTP/1.1 200 OK\r\nContent-Type: text/html; charset=utf-8\r\n" \
		+ "Content-Length: %d\r\nConnection: close\r\n\r\n" % body.size()
	_peer.put_data(header.to_utf8_buffer())
	_peer.put_data(body)

func _exchange_code(code: String) -> void:
	_exchange = HTTPRequest.new()
	add_child(_exchange)
	_exchange.request_completed.connect(_on_token_response)

	var redirect_uri := "http://127.0.0.1:%d" % redirect_port
	var body := "&".join([
		"code=" + code.uri_encode(),
		"client_id=" + client_id.uri_encode(),
		"redirect_uri=" + redirect_uri.uri_encode(),
		"grant_type=authorization_code",
		"code_verifier=" + _code_verifier.uri_encode(),
	])
	var err := _exchange.request(TOKEN_ENDPOINT,
		["Content-Type: application/x-www-form-urlencoded"],
		HTTPClient.METHOD_POST, body)
	if err != OK:
		_fail("Falha ao iniciar a troca do código por tokens (erro %d)." % err)

func _on_token_response(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	if _exchange != null:
		_exchange.queue_free()
		_exchange = null
	if result != HTTPRequest.RESULT_SUCCESS:
		_fail("Sem conexão com o serviço de autenticação do Google.")
		return
	if code != 200:
		_fail("O Google recusou a troca de tokens (HTTP %d). Verifique o Client ID e a URI de redirecionamento." % code)
		return
	var parsed: Variant = JSON.parse_string(body.get_string_from_utf8())
	if not (parsed is Dictionary):
		_fail("Resposta de token inválida.")
		return
	var tokens: Dictionary = parsed
	var id_token := str(tokens.get("id_token", ""))
	if id_token == "":
		_fail("O Google não devolveu um id_token.")
		return
	var claims := _decode_jwt(id_token)
	var validation := _validate_claims(claims)
	if validation != "":
		_fail(validation)
		return
	_done = true
	auth_succeeded.emit(tokens, claims)

func _validate_claims(claims: Dictionary) -> String:
	if claims.is_empty():
		return "Token de identidade ilegível."
	if str(claims.get("aud", "")) != client_id:
		return "O token de identidade não pertence a este Client ID."
	var issuer := str(claims.get("iss", ""))
	if issuer != "accounts.google.com" and issuer != "https://accounts.google.com":
		return "Emissor do token de identidade desconhecido."
	if float(claims.get("exp", 0)) < Time.get_unix_time_from_system():
		return "O token de identidade expirou."
	return ""

# --- Utilitários -------------------------------------------------------------

func _decode_jwt(token: String) -> Dictionary:
	var parts := token.split(".")
	if parts.size() < 2:
		return {}
	var payload := parts[1].replace("-", "+").replace("_", "/")
	while payload.length() % 4 != 0:
		payload += "="
	var text := Marshalls.base64_to_raw(payload).get_string_from_utf8()
	var data: Variant = JSON.parse_string(text)
	return data if data is Dictionary else {}

func _random_urlsafe(bytes_count: int) -> String:
	return _base64url(Crypto.new().generate_random_bytes(bytes_count))

func _base64url(bytes: PackedByteArray) -> String:
	return Marshalls.raw_to_base64(bytes).replace("+", "-").replace("/", "_").trim_suffix("=")

func _sha256_base64url(text: String) -> String:
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	ctx.update(text.to_utf8_buffer())
	return _base64url(ctx.finish())

func _cleanup() -> void:
	if _peer != null:
		_peer.disconnect_from_host()
		_peer = null
	if _server != null:
		_server.stop()
		_server = null

func _fail(message: String) -> void:
	if _done:
		return
	_done = true
	auth_failed.emit(message)
