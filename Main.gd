extends Node3D
var meu_jogador = null
var conectado = false
var botao_copiar = null
var meu_ip = ""
var apertando = {"frente":false,"tras":false,"esquerda":false,"direita":false}

func _ready():
	botao_copiar = Button.new()
	botao_copiar.text = "COPIAR MEU IP"
	botao_copiar.position = Vector2(20, 230)
	botao_copiar.size = Vector2(420, 80)
	botao_copiar.visible = false
	botao_copiar.pressed.connect(_on_copiar_pressed)
	$CanvasLayer/Control.add_child(botao_copiar)
	multiplayer.peer_connected.connect(_amigo_entrou)
	multiplayer.connected_to_server.connect(_entrei)
	multiplayer.connection_failed.connect(_falhou)

func _on_copiar_pressed():
	DisplayServer.clipboard_set(meu_ip)
	$CanvasLayer/Control/LabelStatus.text = "IP COPIADO! Manda pro seu bro"

func _on_ButtonCriar_pressed():
	meu_jogador = $HostPlayer
	var peer = ENetMultiplayerPeer.new()
	var erro = peer.create_server(7777, 2)
	multiplayer.multiplayer_peer = peer
	$CanvasLayer/Control/LabelStatus.text = "Server ligado erro=" + str(erro) + " abrindo porta..."
	await get_tree().create_timer(0.5).timeout
	var upnp = UPNP.new()
	var descobriu = upnp.discover()
	var resultado = "descobriu=" + str(descobriu)
	if descobriu == UPNP.UPNP_RESULT_SUCCESS:
		var gateway = upnp.get_gateway()
		if gateway and gateway.is_valid_gateway():
			var abriu = upnp.add_port_mapping(7777, 7777, "MeuJogo", "UDP")
			meu_ip = upnp.query_external_address()
			resultado += " abriu=" + str(abriu) + " ip=" + meu_ip
			botao_copiar.visible = meu_ip != ""
	$CanvasLayer/Control/LabelIP.text = resultado
	$CanvasLayer/Control/LabelStatus.text = "Esperando seu bro entrar..."

func _on_ButtonEntrar_pressed():
	var ip = $CanvasLayer/Control/LineEditIP.text.strip_edges()
	if ip == "":
		ip = DisplayServer.clipboard_get().strip_edges()
	if ip == "":
		$CanvasLayer/Control/LabelStatus.text = "Copie o IP do seu bro primeiro"
		return
	meu_jogador = $GuestPlayer
	var peer = ENetMultiplayerPeer.new()
	var erro = peer.create_client(ip, 7777)
	multiplayer.multiplayer_peer = peer
	$CanvasLayer/Control/LabelStatus.text = "Conectando em " + ip + " erro=" + str(erro)

func _on_ButtonAceitar_pressed():
	$CanvasLayer/Control/LabelStatus.text = "Esse botao nao precisa mais"

func _amigo_entrou(id):
	conectado = true
	$CanvasLayer/Control/LabelStatus.text = "CONECTOU! Seu bro entrou"
func _entrei():
	conectado = true
	$CanvasLayer/Control/LabelStatus.text = "CONECTOU! Voce entrou"
func _falhou():
	$CanvasLayer/Control/LabelStatus.text = "FALHOU conectar"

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
	if conectado:
		rpc("_receber_posicao", meu_jogador.global_position)

func _on_ButtonFrente_down(): apertando.frente = true
func _on_ButtonFrente_up(): apertando.frente = false
func _on_ButtonTras_down(): apertando.tras = true
func _on_ButtonTras_up(): apertando.tras = false
func _on_ButtonEsquerda_down(): apertando.esquerda = true
func _on_ButtonEsquerda_up(): apertando.esquerda = false
func _on_ButtonDireita_down(): apertando.direita = true
func _on_ButtonDireita_up(): apertando.direita = false
