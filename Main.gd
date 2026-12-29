extends Node3D
var rtc_mp = null
var peer_conn = null
var sou_host = false
var meu_jogador = null
var meus_candidatos = []
var apertando = {"frente":false,"tras":false,"esquerda":false,"direita":false}

func _ready():
	multiplayer.peer_connected.connect(_conectou)
	multiplayer.connected_to_server.connect(_conectou_cliente)

func _criar_peer(meu_id, outro_id):
	rtc_mp = WebRTCMultiplayerPeer.new()
	if meu_id == 1:
		rtc_mp.create_server()
	else:
		rtc_mp.create_client(meu_id)
	peer_conn = WebRTCPeerConnection.new()
	var erro_init = peer_conn.initialize({"iceServers":[{"urls":["stun:stun.l.google.com:19302"]},{"urls":["turn:openrelay.metered.ca:80"],"username":"openrelayproject","credential":"openrelayproject"}]})
	peer_conn.session_description_created.connect(_sdp_criado)
	peer_conn.ice_candidate_created.connect(_candidato_criado)
	var erro_add = rtc_mp.add_peer(peer_conn, outro_id)
	$CanvasLayer/Control/LabelIP.text = "init=" + str(erro_init) + " add=" + str(erro_add) + " classe=" + peer_conn.get_class()
	multiplayer.multiplayer_peer = rtc_mp

func _on_ButtonCriar_pressed():
	sou_host = true
	meu_jogador = $HostPlayer
	$HostPlayer.set_multiplayer_authority(1)
	_criar_peer(1, 2)
	var erro_offer = peer_conn.create_offer()
	$CanvasLayer/Control/LabelStatus.text = "offer=" + str(erro_offer) + " estado=" + str(peer_conn.get_connection_state())

func _on_ButtonEntrar_pressed():
	var texto = $CanvasLayer/Control/LineEditIP.text.strip_edges()
	if texto == "":
		$CanvasLayer/Control/LabelStatus.text = "Cole o codigo do amigo primeiro"
		return
	sou_host = false
	meu_jogador = $GuestPlayer
	$GuestPlayer.set_multiplayer_authority(2)
	_criar_peer(2, 1)
	_aplicar_codigo(texto)
	$CanvasLayer/Control/LabelStatus.text = "Gerando resposta... espera 4 seg"

func _on_ButtonAceitar_pressed():
	var texto = $CanvasLayer/Control/LineEditIP.text.strip_edges()
	if texto == "":
		$CanvasLayer/Control/LabelStatus.text = "Cole a resposta do amigo"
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
	$CanvasLayer/Control/LabelIP.text = "COPIA o texto da caixa e manda no WhatsApp"
	$CanvasLayer/Control/LabelStatus.text = "Codigo pronto! Copia e manda"

func _candidato_criado(media, index, name):
	meus_candidatos.append({"media":media, "index":index, "name":name})

func _conectou(id):
	$CanvasLayer/Control/LabelStatus.text = "CONECTOU! Amigo entrou"
func _conectou_cliente():
	$CanvasLayer/Control/LabelStatus.text = "CONECTOU! Voce e o Guest"

@rpc("any_peer", "unreliable")
func _receber_posicao(pos):
	var outro = $GuestPlayer if meu_jogador == $HostPlayer else $HostPlayer
	if outro:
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
	if rtc_mp != null and multiplayer.get_peers().size() > 0:
		rpc("_receber_posicao", meu_jogador.global_position)

func _on_ButtonFrente_down(): apertando.frente = true
func _on_ButtonFrente_up(): apertando.frente = false
func _on_ButtonTras_down(): apertando.tras = true
func _on_ButtonTras_up(): apertando.tras = false
func _on_ButtonEsquerda_down(): apertando.esquerda = true
func _on_ButtonEsquerda_up(): apertando.esquerda = false
func _on_ButtonDireita_down(): apertando.direita = true
func _on_ButtonDireita_up(): apertando.direita = false
