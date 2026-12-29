extends Node3D
var meu_jogador = null
var conectado = false
var udp = PacketPeerUDP.new()
var meu_endereco = ""
var senha = ""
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
	randomize()

func _on_copiar_pressed():
	DisplayServer.clipboard_set(codigo_pronto)
	$CanvasLayer/Control/LabelStatus.text = "CODIGO COPIADO! Senha: " + senha

func _embaralhar(texto, chave):
	var bytes = texto.to_utf8_buffer()
	var chave_bytes = chave.to_utf8_buffer()
	var resultado = ""
	for i in bytes.size():
		var b = bytes[i] ^ chave_bytes[i % chave_bytes.size()] ^ (i * 37 % 256)
		resultado += "%02X" % b
	return resultado

func _desembaralhar(codigo, chave):
	var chave_bytes = chave.to_utf8_buffer()
	var bytes = PackedByteArray()
	for i in range(0, codigo.length(), 2):
		var b = codigo.substr(i, 2).hex_to_int()
		bytes.append(b ^ chave_bytes[(i / 2) % chave_bytes.size()] ^ ((i / 2) * 37 % 256))
	return bytes.get_string_from_utf8()

func _on_ButtonCriar_pressed():
	meu_jogador = $HostPlayer
	$CanvasLayer/Control/LabelStatus.text = "Descobrindo meu endereco..."
	udp.close()
	var erro_bind = udp.bind(7777)
	var ip_stun = IP.resolve_hostname("stun.l.google.com", IP.TYPE_IPV4)
	udp.set_dest_address(ip_stun, 19302)
	var pedido = StreamPeerBuffer.new()
	pedido.big_endian = true
	pedido.put_u16(0x0001)
	pedido.put_u16(0)
	pedido.put_u32(0x2112A442)
	for i in 12:
		pedido.put_u8(randi() % 256)
	udp.put_packet(pedido.data_array)
	$CanvasLayer/Control/LabelIP.text = "bind=" + str(erro_bind) + " stun=" + ip_stun

func _process(delta):
	while udp.get_available_packet_count() > 0:
		var pacote = udp.get_packet()
		var remetente = udp.get_packet_ip()
		var texto = pacote.get_string_from_utf8()
		if texto.begins_with("POS:"):
			var partes = texto.split(":")
			if partes.size() == 4:
				var outro = $GuestPlayer if meu_jogador == $HostPlayer else $HostPlayer
				var pos = Vector3(float(partes[1]), float(partes[2]), float(partes[3]))
				if outro:
					outro.global_position = outro.global_position.lerp(pos, 0.3)
			continue
		if texto == "OI":
			conectado = true
			$CanvasLayer/Control/LabelStatus.text = "CONECTOU! Grito chegou"
			continue
		if pacote.size() >= 20:
			var buf = StreamPeerBuffer.new()
			buf.big_endian = true
			buf.data_array = pacote
			var tipo = buf.get_u16()
			var tamanho = buf.get_u16()
			var magic = buf.get_u32()
			buf.seek(20)
			while buf.get_position() < 20 + tamanho:
				var attr_tipo = buf.get_u16()
				var attr_tamanho = buf.get_u16()
				if attr_tipo == 0x0020:
					buf.get_u8()
					buf.get_u8()
					var porta = buf.get_u16() ^ 0x2112
					var ip_bytes = []
					for i in 4:
						ip_bytes.append(buf.get_u8())
					var magic_bytes = [0x21, 0x12, 0xA4, 0x42]
					var ip = ""
					for i in 4:
						ip += str(ip_bytes[i] ^ magic_bytes[i])
						if i < 3:
							ip += "."
					meu_endereco = ip + ":" + str(porta)
					senha = str(randi() % 9000 + 1000)
					codigo_pronto = _embaralhar(meu_endereco, senha)
					botao_copiar.visible = true
					$CanvasLayer/Control/LabelIP.text = "Endereco descoberto! Senha: " + senha
					$CanvasLayer/Control/LabelStatus.text = "Codigo pronto, aperta COPIAR CODIGO"
				else:
					buf.seek(buf.get_position() + attr_tamanho)
				if attr_tamanho % 4 != 0:
					buf.seek(buf.get_position() + (4 - attr_tamanho % 4))

func _on_ButtonEntrar_pressed():
	var codigo = $CanvasLayer/Control/LineEditIP.text.strip_edges().to_upper()
	if codigo == "":
		codigo = DisplayServer.clipboard_get().strip_edges().to_upper()
	if codigo == "":
		$CanvasLayer/Control/LabelStatus.text = "Copie o codigo do amigo primeiro"
		return
	$CanvasLayer/Control/LineEditIP.text = ""
	$CanvasLayer/Control/LabelStatus.text = "Agora digita a SENHA e aperta o botao 3"
	set_meta("codigo_amigo", codigo)

func _on_ButtonAceitar_pressed():
	var senha_digitada = $CanvasLayer/Control/LineEditIP.text.strip_edges()
	if not has_meta("codigo_amigo"):
		$CanvasLayer/Control/LabelStatus.text = "Primeiro cola o codigo e aperta o 2"
		return
	var endereco = _desembaralhar(get_meta("codigo_amigo"), senha_digitada)
	var partes = endereco.split(":")
	if partes.size() != 2:
		$CanvasLayer/Control/LabelStatus.text = "Senha errada ou codigo errado"
		return
	meu_jogador = $GuestPlayer
	if meu_endereco == "":
		_on_ButtonCriar_pressed()
		meu_jogador = $GuestPlayer
	udp.set_dest_address(partes[0], int(partes[1]))
	for i in 20:
		udp.put_packet("OI".to_utf8_buffer())
	$CanvasLayer/Control/LabelStatus.text = "Gritando pro amigo... ele tem que gritar tambem"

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
		var p = meu_jogador.global_position
		udp.put_packet(("POS:%f:%f:%f" % [p.x, p.y, p.z]).to_utf8_buffer())

func _on_ButtonFrente_down(): apertando.frente = true
func _on_ButtonFrente_up(): apertando.frente = false
func _on_ButtonTras_down(): apertando.tras = true
func _on_ButtonTras_up(): apertando.tras = false
func _on_ButtonEsquerda_down(): apertando.esquerda = true
func _on_ButtonEsquerda_up(): apertando.esquerda = false
func _on_ButtonDireita_down(): apertando.direita = true
func _on_ButtonDireita_up(): apertando.direita = false
