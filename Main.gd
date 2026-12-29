extends Node3D
var peer_conn = null
var canal = null
var sou_host = false
var meu_jogador = null
var meus_candidatos = []
var conectado = false
var codigo_pronto = ""
var botao_copiar = null
var apertando = {"frente":false,"tras":false,"esquerda":false,"direita":false}

func _ready():
	botao_copiar = Button.new()
	botao_copiar.text = "COPIAR CODIGO"
	botao_copiar.position = Vector2(20, 230)
	botao_copiar.size = Vector2(420, 80)
	botao_copiar.visible = false
	botao_copiar.pressed.connect(_on_copiar_pressed)
	$CanvasLayer/Control.add_child(botao_copiar)

func _on_copiar_pressed():
	DisplayServer.clipboard_set(codigo_pronto)
	$CanvasLayer/Control/LabelStatus.text = "COPIADO! Cola no WhatsApp"

func _criar_peer():
	peer_conn = WebRTCPeerConnection.new()
	var erro_init = peer_conn.initialize({"iceServers":[{"urls":["stun:stun.l.google.com:19302"]},{"urls":["turn:openrelay.metered.ca:80"],"username":"openrelayproject","credential":"openrelayproject"}]})
	peer_conn.session_description_created.connect(_sdp_criado)
	peer_conn.ice_candidate_created.connect(_candidato_criado)
	peer_conn.data_channel_received.connect(_canal_recebido)
	$CanvasLayer/Control/LabelIP.text = "init=" + str(erro_init) + " classe=" + peer_conn.get_class()

func _on_ButtonCriar_pressed():
	sou_host = true
	meu_jogador = $HostPlayer
	_criar_peer()
	canal = peer_conn.create_data_channel("jogo")
	var erro_offer = peer_conn.create_offer()
	$CanvasLayer/Control/LabelStatus.text = "offer=" + str(erro_offer) + " canal=" + str(canal != null)

func _on_ButtonEntrar_pressed():
	var texto = $CanvasLayer/Control/LineEditIP.text.strip_edges()
	if texto == "" or texto.begins_with("{\"type\":\"offer\""):
		texto = DisplayServer.clipboard_get().strip_edges()
	if texto == "":
		$CanvasLayer/Control/LabelStatus.text = "Copie o codigo do amigo primeiro"
		return
	sou_host = false
	meu_jogador = $GuestPlayer
	_criar_peer()
	_aplicar_codigo(texto)
	$CanvasLayer/Control/LabelStatus.text = "Gerando resposta... espera 4 seg"

func _on_ButtonAceitar_pressed():
	var texto = $CanvasLayer/Control/LineEditIP.text.strip_edges()
	if texto == "" or texto.begins_with("{\"type\":\"offer\""):
		texto = DisplayServer.clipboard_get().strip_edges()
	if texto == "":
		$CanvasLayer/Control/LabelStatus.text = "Copie a resposta do amigo primeiro"
		return
	_aplicar_codigo(texto)
	$CanvasLayer/Control/LabelStatus.text = "Conectando..."

func _aplicar_codigo(texto):
	var dados = JSON.parse_string(texto)
	if typeof(dados) != TYPE_DICTIONARY:
		$CanvasLayer/Control/LabelStatus.text = "Codigo invalido, copia inteiro"
		return
	peer_conn.set_remote_description(dados["type"], dados["sdp"])
	for c in dados["candidates"]:
		peer_conn.add_ice_candidate(c["media"], int(c["index"]), c["name"])

func _sdp_criado(type, sdp):
	peer_conn.set_local_description(type, sdp)
	await get_tree().create_timer(4.0).timeout
	var pacote = {"type":type, "sdp":sdp, "candidates":meus_candidatos}
	$CanvasLayer/Control/LineEditIP.text = JSON.stringify(pacote)
	codigo_pronto = JSON.stringify(pacote)
	DisplayServer.clipboard_set(codigo_pronto)
	botao_copiar.visible = true
	$CanvasLayer/Control/LabelIP.text = "COPIA o texto da caixa e manda no WhatsApp"
	$CanvasLayer/Control/LabelStatus.text = "Codigo COPIADO! Cola no WhatsApp"

func _candidato_criado(media, index, name):
	meus_candidatos.append({"media":media, "index":index, "name":name})

func _canal_recebido(c):
	canal = c

func _process(delta):
	if peer_conn != null:
		peer_conn.poll()
	if canal != null:
		canal.poll()
		if canal.get_ready_state() == WebRTCDataChannel.STATE_OPEN and not conectado:
			conectado = true
			$CanvasLayer/Control/LabelStatus.text = "CONECTOU! Anda com os botoes"
		while canal.get_available_packet_count() > 0:
			var pacote = canal.get_packet()
			var pos = bytes_to_var(pacote)
			var outro = $GuestPlayer if meu_jogador == $HostPlayer else $HostPlayer
			if outro and pos is Vector3:
				outro.global_position = outro.global_position.lerp(pos, 0.3)

func _physics_process(delta):
	if meu_jogador == null:
		return
	var direcao = Vector3.ZERO
	if apertando.frente: direcao.z -= 1
	if apertando.tras: direcao.z += 1
	if apertando.esquerda: direcao.x -= 1
	if apertando.direita: direcao.x += 1
	meu_jogador.velocity = direcao.normalized() * 5.0
	meu_jogador.move_and_slide()
	if conectado and canal != null and canal.get_ready_state() == WebRTCDataChannel.STATE_OPEN:
		canal.put_packet(var_to_bytes(meu_jogador.global_position))

func _on_ButtonFrente_down(): apertando.frente = true
func _on_ButtonFrente_up(): apertando.frente = false
func _on_ButtonTras_down(): apertando.tras = true
func _on_ButtonTras_up(): apertando.tras = false
func _on_ButtonEsquerda_down(): apertando.esquerda = true
func _on_ButtonEsquerda_up(): apertando.esquerda = false
func _on_ButtonDireita_down(): apertando.direita = true
func _on_ButtonDireita_up(): apertando.direita = false
