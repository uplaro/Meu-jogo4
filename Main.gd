extends Node3D
var meu_jogador = null
var conectado = false
var ws = WebSocketPeer.new()
var sou_host = false
var codigo_sala = ""
var topico_meu = ""
var topico_outro = ""
var estado = "parado"
var buffer = PackedByteArray()
var botao_copiar = null
var tempo_pos = 0.0
var tempo_oi = 0.0
var tempo_ping = 0.0
var apertando = {"frente":false,"tras":false,"esquerda":false,"direita":false}

func _ready():
	botao_copiar = Button.new()
	botao_copiar.text = "COPIAR CODIGO"
	botao_copiar.position = Vector2(20, 230)
	botao_copiar.size = Vector2(420, 80)
	botao_copiar.visible = false
	botao_copiar.pressed.connect(_on_copiar_pressed)
	$CanvasLayer/Control.add_child(botao_copiar)
	randomize()
	$CanvasLayer/Control/LabelStatus.text = "1 cria a sala, 2 entra com o codigo"

func _on_copiar_pressed():
	DisplayServer.clipboard_set(codigo_sala)
	$CanvasLayer/Control/LabelStatus.text = "CODIGO COPIADO: " + codigo_sala

func _gerar_codigo():
	var letras = "ABCDEFGHJKMNPQRSTUVWXYZ"
	var c = ""
	for i in 4:
		c += letras[randi() % letras.length()]
	return c + "-" + str(randi() % 9000 + 1000)

func _on_ButtonCriar_pressed():
	meu_jogador = $HostPlayer
	sou_host = true
	codigo_sala = _gerar_codigo()
	topico_meu = "capsula/" + codigo_sala + "/host"
	topico_outro = "capsula/" + codigo_sala + "/guest"
	botao_copiar.visible = true
	$CanvasLayer/Control/LabelIP.text = "SALA: " + codigo_sala
	_conectar_praca()

func _on_ButtonEntrar_pressed():
	var codigo = $CanvasLayer/Control/LineEditIP.text.strip_edges().to_upper()
	if codigo == "":
		codigo = DisplayServer.clipboard_get().strip_edges().to_upper()
	if codigo == "":
		$CanvasLayer/Control/LabelStatus.text = "Digite o codigo da sala"
		return
	meu_jogador = $GuestPlayer
	sou_host = false
	codigo_sala = codigo
	topico_meu = "capsula/" + codigo_sala + "/guest"
	topico_outro = "capsula/" + codigo_sala + "/host"
	$CanvasLayer/Control/LabelIP.text = "SALA: " + codigo_sala
	_conectar_praca()

func _on_ButtonAceitar_pressed():
	$CanvasLayer/Control/LabelStatus.text = "Esse botao nao precisa mais"

func _conectar_praca():
	estado = "conectando"
	$CanvasLayer/Control/LabelStatus.text = "Indo pra praca..."
	ws.supported_protocols = PackedStringArray(["mqtt"])
	var erro = ws.connect_to_url("wss://broker.emqx.io:8084/mqtt")
	if erro != OK:
		$CanvasLayer/Control/LabelStatus.text = "Erro ao ir pra praca: " + str(erro)

func _tamanho_bytes(n):
	var bytes = PackedByteArray()
	while true:
		var b = n % 128
		n = n / 128
		if n > 0:
			b = b | 128
		bytes.append(b)
		if n == 0:
			break
	return bytes

func _texto_bytes(texto):
	var dados = texto.to_utf8_buffer()
	var bytes = PackedByteArray()
	bytes.append(dados.size() / 256)
	bytes.append(dados.size() % 256)
	bytes.append_array(dados)
	return bytes

func _enviar_mqtt_connect():
	var corpo = PackedByteArray()
	corpo.append_array(_texto_bytes("MQTT"))
	corpo.append(4)
	corpo.append(2)
	corpo.append(0)
	corpo.append(60)
	corpo.append_array(_texto_bytes("capsula" + str(randi() % 999999)))
	var pacote = PackedByteArray()
	pacote.append(0x10)
	pacote.append_array(_tamanho_bytes(corpo.size()))
	pacote.append_array(corpo)
	ws.send(pacote)

func _assinar_topico():
	var corpo = PackedByteArray()
	corpo.append(0)
	corpo.append(1)
	corpo.append_array(_texto_bytes(topico_outro))
	corpo.append(0)
	var pacote = PackedByteArray()
	pacote.append(0x82)
	pacote.append_array(_tamanho_bytes(corpo.size()))
	pacote.append_array(corpo)
	ws.send(pacote)

func _publicar(texto):
	if estado != "na_praca":
		return
	var corpo = PackedByteArray()
	corpo.append_array(_texto_bytes(topico_meu))
	corpo.append_array(texto.to_utf8_buffer())
	var pacote = PackedByteArray()
	pacote.append(0x30)
	pacote.append_array(_tamanho_bytes(corpo.size()))
	pacote.append_array(corpo)
	ws.send(pacote)

func _process(delta):
	ws.poll()
	var estado_ws = ws.get_ready_state()
	if estado_ws == WebSocketPeer.STATE_OPEN and estado == "conectando":
		estado = "esperando_praca"
		_enviar_mqtt_connect()
	if estado_ws == WebSocketPeer.STATE_CLOSED and estado != "parado":
		estado = "parado"
		$CanvasLayer/Control/LabelStatus.text = "Praca fechou a conexao"
	while ws.get_available_packet_count() > 0:
		buffer.append_array(ws.get_packet())
	_ler_pacotes()
	if estado == "na_praca":
		tempo_ping += delta
		if tempo_ping > 30.0:
			tempo_ping = 0.0
			ws.send(PackedByteArray([0xC0, 0x00]))
		if not conectado:
			tempo_oi += delta
			if tempo_oi > 1.0:
				tempo_oi = 0.0
				_publicar("OI")
		else:
			tempo_pos += delta
			if tempo_pos > 0.1 and meu_jogador != null:
				tempo_pos = 0.0
				var p = meu_jogador.global_position
				_publicar("POS:%f:%f:%f" % [p.x, p.y, p.z])

func _ler_pacotes():
	while buffer.size() >= 2:
		var tamanho = 0
		var multiplicador = 1
		var pos = 1
		while pos < buffer.size():
			var b = buffer[pos]
			tamanho += (b & 127) * multiplicador
			multiplicador *= 128
			pos += 1
			if (b & 128) == 0:
				break
		if buffer.size() < pos + tamanho:
			return
		var tipo = buffer[0] >> 4
		var corpo = buffer.slice(pos, pos + tamanho)
		buffer = buffer.slice(pos + tamanho)
		if tipo == 2:
			estado = "na_praca"
			_assinar_topico()
			if sou_host:
				$CanvasLayer/Control/LabelStatus.text = "Sala aberta! Codigo: " + codigo_sala
			else:
				$CanvasLayer/Control/LabelStatus.text = "Procurando a sala " + codigo_sala
				_publicar("OI")
		elif tipo == 3 and corpo.size() >= 2:
			var tam_topico = corpo[0] * 256 + corpo[1]
			var texto = corpo.slice(2 + tam_topico).get_string_from_utf8()
			_receber(texto)

func _receber(texto):
	if texto == "OI":
		if not conectado:
			conectado = true
			$CanvasLayer/Control/LabelStatus.text = "CONECTOU! Amigo entrou na sala"
		_publicar("OI")
	elif texto.begins_with("POS:"):
		var partes = texto.split(":")
		if partes.size() == 4:
			var outro = $GuestPlayer if meu_jogador == $HostPlayer else $HostPlayer
			var pos = Vector3(float(partes[1]), float(partes[2]), float(partes[3]))
			if outro:
				outro.global_position = outro.global_position.lerp(pos, 0.4)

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

func _on_ButtonFrente_down(): apertando.frente = true
func _on_ButtonFrente_up(): apertando.frente = false
func _on_ButtonTras_down(): apertando.tras = true
func _on_ButtonTras_up(): apertando.tras = false
func _on_ButtonEsquerda_down(): apertando.esquerda = true
func _on_ButtonEsquerda_up(): apertando.esquerda = false
func _on_ButtonDireita_down(): apertando.direita = true
func _on_ButtonDireita_up(): apertando.direita = false
