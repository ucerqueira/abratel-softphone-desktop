#!/usr/bin/env python3
"""Servidor SIP de mentira para o teste de fumaca do CI (UDP, 127.0.0.1:5066).

Aceita qualquer REGISTER (200 OK, sem senha), atende qualquer INVITE (180, depois 200 com um SDP de audio)
e responde 200 ao resto. Serve so para o app mostrar "Conectado" e o painel de chamada nas fotos da tela.
Tambem serve a lista de contatos da empresa em http://127.0.0.1:5067/contatos.json (abratel_contacts_url), mostra o
SDP da oferta de cada INVITE (codecs e telephone-event) e conta os tons RFC 2833 (telephone-event) que chegam por
RTP. Nao e usado no produto.

O numero discado escolhe como o servidor atende (para conferir o DTMF com cada tipo de resposta):
  4848  Opus + telephone-event/48000                       (RTP na porta 40002)
  4808  Opus + SO telephone-event/8000, PT da oferta        (RTP na porta 40004)
  4801  Opus + SO telephone-event/8000 como PT 101, o numero que o Asterisk 18 usa (RTP na porta 40006)
  outro PCMU (G.711) + telephone-event/8000                 (RTP na porta 40000)
  4005  PCMU, outra porta (40008): segunda chamada ao mesmo tempo ("Nova chamada")
  4006  PCMU, outra porta (40010): idem
No BYE sai uma linha RESUMO com o codec respondido, os pacotes de audio e as teclas recebidas naquela chamada.

A lista de contatos pede atualizacao a cada 60 s ("atualizar_seg") e MUDA sozinha 120 s depois do primeiro download
(entra o ramal 932, sai o 930), para o teste ver a lista se atualizar no app sem ninguem pedir.

Tambem (6.2.5.9):
  POST /app/suporte   recebe o formulario de Suporte do app (suporte_url do teste), confere os anexos (linphonerc sem a
                      senha semeada, log.gz que descompacta) e responde {"numero": "CI-4242"}.
  POST /app/reenviar  "Receber nova configuracao por e-mail" (mock: nunca o portal de verdade); responde ok + e-mail;
                      com a chave "chave-invalida-ci" responde 403 {"ok": false, "erro": "... de novo ..."} (o app tem de
                      mostrar "novamente" e o aviso de ativar de novo em Contas)
(65) POST /app/suporte confere tambem contato.nome / contato.email, info.discados, info.contas e o anexo app.log.
(65) Duas chamadas ao MESMO numero ao mesmo tempo: a segunda ganha outra porta RTP (teste da conferencia "Juntar").
(68) 4910  Opus + PCMU na resposta, e o servidor MANDA PCMU (o app transmite Opus): codec assimetrico, como o PABX faz.
(68) O audio PCMU que chega do app e decodificado e o TOM e medido (cruzamentos por zero): numa conferencia o app
     repassa a uma chamada o tom de 400 Hz que a outra manda; se sair em outra frequencia, a voz sairia "de helio".
     Linhas "TOM recebido ..." e GET /audio (JSON por porta).
(68) GET /app/sp/<token>  link de ativacao de mentira: XML de provisionamento com uma conta a mais (ramal 93N no
     slot N); cada token so e entregue UMA vez (a segunda busca leva 410, e conta); "ci-usado..." sempre 410.
(69) GET /registro?modo=aceitar|recusar|senha|mudo  como o servidor responde aos REGISTER a partir de agora: 200 (padrao),
     403 Forbidden, 401 com desafio Digest para SEMPRE (senha recusada) ou nada (servidor que nao responde). Para o
     indicador de estado da conta (verde / amarelo / vermelho).
(69) 4486  ocupado: 180 e, 1,5 s depois, 486 Busy Here.   4480  nao atende: 180 e, 6 s depois, 480.
     4999  toca para sempre (so 180): o usuario desiste (CANCEL -> 200 + 487 Request Terminated).
     Para o botao "Conferencia" (volta sozinho a primeira chamada).
  GET  /ligar?de=N    o servidor LIGA para o ramal 928 (INVITE para o Contact do REGISTER) e mostra a resposta do app
                      (180 = chamada em espera aceita; 486 = ocupado, chamada em espera desligada).
"""
import base64
import gzip
import random
import urllib.parse
import http.server
import json
import socket
import sys
import threading
import time

HOST, PORT = "127.0.0.1", 5066
sock = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
sock.bind((HOST, PORT))


def sem_reset(sk):
    # Windows: um "porta inalcancavel" (ICMP) de um envio UDP faz o PROXIMO recvfrom levantar ConnectionResetError
    # (WinError 10054) e derrubava o servidor; desliga isso (SIO_UDP_CONNRESET) e o laco ainda ignora o erro
    if hasattr(socket, "SIO_UDP_CONNRESET"):
        try:
            sk.ioctl(socket.SIO_UDP_CONNRESET, False)
        except (OSError, ValueError):
            pass


sem_reset(sock)
print("sip-fake ouvindo em %s:%d" % (HOST, PORT), flush=True)


CONTATOS = {"versao": 1, "empresa": "Empresa de Teste", "contatos": [
    {"nome": "Ana Recepção", "ramal": "900", "telefone": "(11) 4000-0900", "whatsapp": "", "email": "ana@exemplo.com.br"},
    {"nome": "Bruno Suporte com um nome bem comprido para ver as reticências", "ramal": "929"},
    {"nome": "Carla Financeiro", "ramal": "930", "telefone": "", "whatsapp": "11999990930", "email": ""},
    {"nome": "", "ramal": "999"},
]}
# depois de 120 s: ramal novo (932) e um que saiu (930)
CONTATOS_V2 = {"versao": 2, "empresa": "Empresa de Teste", "contatos": [c for c in CONTATOS["contatos"] if c["ramal"] != "930"]
               + [{"nome": "Daniel Novo", "ramal": "932", "email": "daniel@exemplo.com.br"}]}
for lista in (CONTATOS, CONTATOS_V2):
    lista["atualizar_seg"] = 60
primeiro_get = [0.0]
contatos_lento = [0.0]


SENHA_SEMEADA = "SegredoCI123"
registro_modo = ["aceitar"]   # (69) aceitar | recusar (403) | senha (401 sempre) | mudo (sem resposta)
SEM_ATENDER = {"4486": (486, "Busy Here", 1.5), "4480": (480, "Temporarily Unavailable", 6.0), "4999": (0, "", 0)}
tocando = {}                  # (69) Call-ID de um INVITE que so toca -> (addr, linhas do INVITE)
ativacoes = {}  # token do link de ativacao -> quantas vezes foi buscado
XML_ATIVACAO = """<?xml version="1.0" encoding="UTF-8"?>
<config xmlns="http://www.linphone.org/xsds/lpconfig.xsd" xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance" xsi:schemaLocation="http://www.linphone.org/xsds/lpconfig.xsd lpconfig.xsd">
  <section name="proxy_@N@" overwrite="true">
    <entry name="reg_proxy" overwrite="true">&lt;sip:127.0.0.1:5066;transport=udp&gt;</entry>
    <entry name="reg_identity" overwrite="true">"Ativado CI @N@" &lt;sip:93@N@@127.0.0.1&gt;</entry>
    <entry name="reg_expires" overwrite="true">3600</entry>
    <entry name="reg_sendregister" overwrite="true">1</entry>
    <entry name="publish" overwrite="true">0</entry>
  </section>
</config>
"""


class Contatos(http.server.BaseHTTPRequestHandler):
    def do_POST(self):
        n = int(self.headers.get("Content-Length") or 0)
        raw = self.rfile.read(n)
        if self.path.startswith("/app/reenviar"):
            try:
                d = json.loads(raw.decode("utf-8"))
            except Exception:
                d = {}
            print(time.strftime("%H:%M:%S"), "REENVIO pedido: chave=%s plataforma=%s campos=%s" % (
                "sim" if d.get("chave") else "NAO", d.get("plataforma"), ",".join(sorted(d.keys()))), flush=True)
            if d.get("chave") == "chave-invalida-ci":
                body = json.dumps({"ok": False, "erro": "Este aparelho precisa ser ativado de novo pelo portal."}).encode()
                self.send_response(403)
            else:
                body = json.dumps({"ok": True, "email": "u***@exemplo.com.br"}).encode()
                self.send_response(200)
            self.send_header("Content-Type", "application/json")
            self.send_header("Content-Length", str(len(body)))
            self.end_headers()
            self.wfile.write(body)
            return
        resposta = {"ok": True, "numero": "CI-4242"}
        try:
            d = json.loads(raw.decode("utf-8"))
            anexos = []
            total = 0
            vazou = False
            for a in d.get("anexos") or []:
                dado = base64.b64decode(a.get("conteudo") or "")
                total += len(dado)
                extra = ""
                if a.get("nome", "").endswith(".gz"):
                    try:
                        texto = gzip.decompress(dado)
                        extra = " (descompacta: %d bytes)" % len(texto)
                    except Exception as e:
                        extra = " (NAO DESCOMPACTA: %s)" % e
                else:
                    texto = dado
                if SENHA_SEMEADA.encode() in texto and a.get("nome", "").startswith("linphonerc"):
                    vazou = True
                anexos.append("%s %d bytes%s" % (a.get("nome"), len(dado), extra))
            info = d.get("info") or {}
            contato = d.get("contato") or {}
            discados = info.get("discados") or []
            print(time.strftime("%H:%M:%S"), "SUPORTE recebido: assunto=%r chave=%s plataforma=%s mensagem=%r nome=%r email=%r ramal=%s versao=%s app=%s contas=%d discados=%d enviarConfig=%s anexos=[%s] total=%d bytes senha_no_config=%s" % (
                d.get("assunto"), "sim" if d.get("chave") else "NAO", d.get("plataforma"), d.get("mensagem"), contato.get("nome"), contato.get("email"),
                info.get("ramal"), info.get("versao"), info.get("app"), len(info.get("contas") or []), len(discados), d.get("enviarConfig"),
                "; ".join(anexos), total, "VAZOU" if vazou else "nao"), flush=True)
            print(time.strftime("%H:%M:%S"), "SUPORTE: contas=%s discados[0:3]=%s windows=%r" % (
                json.dumps(info.get("contas"), ensure_ascii=False), json.dumps(discados[:3], ensure_ascii=False), info.get("windows")), flush=True)
            if not contato.get("nome") or "@" not in (contato.get("email") or ""):
                resposta = {"ok": False, "erro": "nome e e-mail sao obrigatorios"}
        except Exception as e:
            print(time.strftime("%H:%M:%S"), "SUPORTE: corpo invalido: %s" % e, flush=True)
            resposta = {"erro": "corpo invalido"}
        body = json.dumps(resposta).encode()
        self.send_response(201 if resposta.get("ok") else 400)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def do_GET(self):
        if self.path.startswith("/audio"):
            body = json.dumps({str(p): {"destino": st.get("destino"), "modo": st.get("modo"), "hz": tom_hz(st), "hzp": tom_hz_periodo(st), "pcmu": st["audio"].get(0, 0)}
                               for p, st in list(estado.items())}).encode()
            self.send_response(200)
            self.send_header("Content-Type", "application/json")
            self.send_header("Content-Length", str(len(body)))
            self.end_headers()
            self.wfile.write(body)
            return
        if self.path.startswith("/app/sp/"):
            token = self.path[len("/app/sp/"):].split("?")[0]
            ativacoes[token] = ativacoes.get(token, 0) + 1
            n = ativacoes[token]
            if token.startswith("ci-usado") or n > 1:
                body = json.dumps({"erro": "link ja usado ou vencido"}).encode()
                self.send_response(410)
                self.send_header("Content-Type", "application/json")
                print(time.strftime("%H:%M:%S"), "ATIVACAO GET /app/sp/%s -> 410 (busca numero %d deste link) UA=%s" % (token, n, self.headers.get("User-Agent")), flush=True)
            else:
                slot = len([t for t in ativacoes if not t.startswith("ci-usado")])
                body = XML_ATIVACAO.replace("@N@", str(slot)).encode()
                self.send_response(200)
                self.send_header("Content-Type", "application/xml")
                print(time.strftime("%H:%M:%S"), "ATIVACAO GET /app/sp/%s -> 200 (busca numero 1, conta 93%d no slot %d) UA=%s" % (token, slot, slot, self.headers.get("User-Agent")), flush=True)
            self.send_header("Content-Length", str(len(body)))
            self.end_headers()
            self.wfile.write(body)
            return
        if self.path.startswith("/registro"):
            modo = urllib.parse.parse_qs(urllib.parse.urlparse(self.path).query).get("modo", ["aceitar"])[0]
            if modo in ("aceitar", "recusar", "senha", "mudo"):
                registro_modo[0] = modo
            print(time.strftime("%H:%M:%S"), "REGISTRO: a partir de agora o servidor responde no modo '%s'" % registro_modo[0], flush=True)
            body = registro_modo[0].encode()
            self.send_response(200)
            self.send_header("Content-Length", str(len(body)))
            self.end_headers()
            self.wfile.write(body)
            return
        if self.path.startswith("/ligar"):
            de = urllib.parse.parse_qs(urllib.parse.urlparse(self.path).query).get("de", ["5550"])[0]
            ok = ligar_para_o_app(de)
            body = b"ok" if ok else b"sem contato"
            self.send_response(200 if ok else 404)
            self.send_header("Content-Length", str(len(body)))
            self.end_headers()
            self.wfile.write(body)
            return
        if self.path.startswith("/lento"):
            # (71) /lento?seg=N: a lista de contatos passa a demorar N segundos e a trazer um contato a mais (Eva Lenta, 949);
            # seg=0 volta ao normal. Para o teste das sugestoes ao discar (contatos que chegam depois do historico).
            try:
                contatos_lento[0] = float(urllib.parse.parse_qs(urllib.parse.urlparse(self.path).query).get("seg", ["0"])[0])
            except ValueError:
                contatos_lento[0] = 0.0
            print(time.strftime("%H:%M:%S"), "CONTATOS: a lista agora demora %.1f s" % contatos_lento[0], flush=True)
            body = b"ok"
            self.send_response(200)
            self.send_header("Content-Length", str(len(body)))
            self.end_headers()
            self.wfile.write(body)
            return
        if not primeiro_get[0]:
            primeiro_get[0] = time.time()
        lista = CONTATOS_V2 if time.time() - primeiro_get[0] >= 120 else CONTATOS
        if contatos_lento[0] > 0:
            print(time.strftime("%H:%M:%S"), "HTTP GET", self.path, "-> pedido recebido; a resposta sai em %.1f s" % contatos_lento[0], flush=True)
            time.sleep(contatos_lento[0])
            lista = dict(CONTATOS_V2, contatos=CONTATOS_V2["contatos"] + [{"nome": "Eva Lenta", "ramal": "949"}])
        body = json.dumps(lista).encode()
        self.send_response(200)
        self.send_header("Content-Type", "application/json; charset=utf-8")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)
        print(time.strftime("%H:%M:%S"), "HTTP GET", self.path, "-> lista versao %d, ramais %s" % (
            lista["versao"], ",".join(c["ramal"] for c in lista["contatos"] if c.get("nome"))), flush=True)

    def log_message(self, *args):
        pass


MODOS = {  # numero discado -> (nome, porta RTP)
    "4848": ("opus+tev48000", 40002),
    "4808": ("opus+tev8000", 40004),
    "4801": ("opus+tev8000-pt101", 40006),
    "4005": ("pcmu-2a-chamada", 40008),
    "4006": ("pcmu-3a-chamada", 40010),
    "4910": ("opus+assim", 40012),
    "4650": ("pcmu-650hz", 40014),  # (71) PCMU com um tom de 650 Hz: participante com "voz" diferente na conferencia gravada
}
PADRAO = ("pcmu+tev8000", 40000)
TECLAS = "0123456789*#ABCD"
estado = {}    # porta RTP -> estado da chamada em curso nessa porta
chamadas = {}  # Call-ID -> porta RTP


RTP_SOCKS = {}


def rtp_listener(port):
    rtp = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
    rtp.bind((HOST, port))
    sem_reset(rtp)
    RTP_SOCKS[port] = rtp
    while True:
        try:
            data, _ = rtp.recvfrom(4096)
        except (ConnectionResetError, OSError):
            continue
        st = estado.get(port)
        if st is None or len(data) < 12 or (data[0] >> 6) != 2:
            continue
        pt = data[1] & 0x7F
        if pt == st["tev_pt"] and len(data) >= 16:
            ts = int.from_bytes(data[4:8], "big")
            key = (ts, data[12])
            fim = bool(data[13] & 0x80)
            dur = int.from_bytes(data[14:16], "big")
            if key not in st["vistos"]:
                st["vistos"][key] = False
                st["teclas"].append(TECLAS[data[12] & 0x0F])
                print(time.strftime("%H:%M:%S"), "RTP telephone-event (PT %d) tecla=%s [%s, %s]" % (
                    pt, TECLAS[data[12] & 0x0F], st["modo"], st["tev_nome"]), flush=True)
            if fim and not st["vistos"][key]:
                st["vistos"][key] = True
                st["duracoes"].append(dur)
        else:
            st["audio"][pt] = st["audio"].get(pt, 0) + 1
            if pt == 0:
                # (68) PCMU do app: guarda o ultimo segundo decodificado para medir o tom
                am = st.setdefault("amostras", [])
                am.extend(ULAW_LIN[b] for b in data[12:])
                if len(am) > 8000:
                    del am[:len(am) - 8000]
                if st["audio"][0] % 250 == 0:
                    print(time.strftime("%H:%M:%S"), "TOM recebido do app [%s destino=%s porta %d]: ~%s Hz pelo periodo, %s cruzamentos/s (PCMU, ultimo segundo)" % (
                        st["modo"], st["destino"], port, tom_hz_periodo(st), tom_hz(st)), flush=True)


def _ulaw_lin(u):
    u = ~u & 0xFF
    t = (((u & 0x0F) << 3) + 0x84) << ((u & 0x70) >> 4)
    return (0x84 - t) if (u & 0x80) else (t - 0x84)


ULAW_LIN = [_ulaw_lin(i) for i in range(256)]


def tom_hz(st):
    """Frequencia do tom no ultimo segundo de PCMU recebido (cruzamentos por zero); 0 = silencio / sem audio."""
    am = list(st.get("amostras") or [])
    if len(am) < 4000:
        return 0
    pico = max(abs(x) for x in am)
    if pico < 300:
        return 0
    lim = pico * 0.15
    cruz, sinal = 0, 0
    for x in am:
        if x > lim and sinal <= 0:
            if sinal < 0:
                cruz += 1
            sinal = 1
        elif x < -lim and sinal >= 0:
            if sinal > 0:
                cruz += 1
            sinal = -1
    return int(round(cruz / 2.0 / (len(am) / 8000.0)))


def tom_hz_periodo(st):
    """Frequencia do tom pelo PERIODO (mediana do intervalo entre cruzamentos por zero) no ultimo segundo. Ao contrario
    da contagem por segundo, nao se engana com audio acelerado em rajadas (tom 6x mais agudo durante 1/6 do tempo)."""
    am = list(st.get("amostras") or [])
    if len(am) < 4000:
        return 0
    pico = max(abs(x) for x in am)
    if pico < 300:
        return 0
    lim = pico * 0.15
    ints, sinal, ultimo = [], 0, None
    for i, x in enumerate(am):
        novo = 1 if x > lim else (-1 if x < -lim else 0)
        if novo and novo != sinal:
            if sinal and ultimo is not None:
                ints.append(i - ultimo)
            sinal, ultimo = novo, i
    ints = [d for d in ints if d < 400]  # (pausas longas nao sao meio periodo)
    if len(ints) < 20:
        return 0
    ints.sort()
    med = ints[len(ints) // 2]
    return int(round(8000.0 / (2 * med))) if med > 0 else 0


for _modo, _porta in list(MODOS.values()) + [PADRAO]:
    threading.Thread(target=rtp_listener, args=(_porta,), daemon=True).start()
threading.Thread(target=http.server.HTTPServer((HOST, 5067), Contatos).serve_forever, daemon=True).start()


contato_app = {}     # ramal -> (host, porta) do Contact do REGISTER
chamando_app = {}    # Call-ID de um INVITE nosso -> (numero de quem liga, branch, from tag, to)


def ligar_para_o_app(de, ramal="928"):
    alvo = contato_app.get(ramal)
    if not alvo:
        print(time.strftime("%H:%M:%S"), "LIGAR: o ramal %s ainda nao registrou" % ramal, flush=True)
        return False
    host, porta = alvo
    call_id = "ci%d@127.0.0.1" % random.randint(100000, 999999)
    branch = "z9hG4bKci%d" % random.randint(100000, 999999)
    tag = "ci%d" % random.randint(1000, 9999)
    to = "<sip:%s@127.0.0.1>" % ramal
    sdp = "\r\n".join(["v=0", "o=ci 2 2 IN IP4 127.0.0.1", "s=-", "c=IN IP4 127.0.0.1", "t=0 0",
                        "m=audio 40012 RTP/AVP 0 101", "a=rtpmap:0 PCMU/8000", "a=rtpmap:101 telephone-event/8000"]) + "\r\n"
    msg = "\r\n".join([
        "INVITE sip:%s@%s:%d SIP/2.0" % (ramal, host, porta),
        "Via: SIP/2.0/UDP %s:%d;branch=%s;rport" % (HOST, PORT, branch),
        "Max-Forwards: 70",
        'From: "Cliente %s" <sip:%s@127.0.0.1>;tag=%s' % (de, de, tag),
        "To: %s" % to,
        "Call-ID: %s" % call_id,
        "CSeq: 1 INVITE",
        "Contact: <sip:%s@%s:%d>" % (de, HOST, PORT),
        "Content-Type: application/sdp",
        "Content-Length: %d" % len(sdp.encode()),
    ]) + "\r\n\r\n" + sdp
    chamando_app[call_id] = (de, branch, tag, host, porta, ramal)
    sock.sendto(msg.encode(), (host, porta))
    print(time.strftime("%H:%M:%S"), "LIGAR: INVITE de %s para o ramal %s em %s:%d (Call-ID %s)" % (de, ramal, host, porta, call_id), flush=True)
    return True


def resposta_do_app(text):
    first, lines = headers_of(text)
    call_id = header(lines, "call-id", "i")
    info = chamando_app.get(call_id)
    if not info:
        return
    de, branch, tag, host, porta, ramal = info
    code = int(first.split(" ")[1])
    print(time.strftime("%H:%M:%S"), "RESPOSTA do app ao INVITE de %s: %s" % (de, first), flush=True)
    if code >= 300:
        # ACK de resposta final negativa (mesma transacao)
        ack = "\r\n".join([
            "ACK sip:%s@%s:%d SIP/2.0" % (ramal, host, porta),
            "Via: SIP/2.0/UDP %s:%d;branch=%s;rport" % (HOST, PORT, branch),
            "Max-Forwards: 70",
            'From: "Cliente %s" <sip:%s@127.0.0.1>;tag=%s' % (de, de, tag),
            "To: %s" % header(lines, "to", "t"),
            "Call-ID: %s" % call_id,
            "CSeq: 1 ACK",
            "Content-Length: 0",
        ]) + "\r\n\r\n"
        sock.sendto(ack.encode(), (host, porta))
        chamando_app.pop(call_id, None)


def _ulaw(sample):
    # amostra linear de 16 bits -> mu-law (G.711)
    BIAS, CLIP = 0x84, 32635
    sign = 0x80 if sample < 0 else 0
    sample = min(abs(sample), CLIP) + BIAS
    exp = 7
    mask = 0x4000
    while exp > 0 and not (sample & mask):
        exp -= 1
        mask >>= 1
    mant = (sample >> (exp + 3)) & 0x0F
    return ~(sign | (exp << 4) | mant) & 0xFF


import math
TOM = bytes(_ulaw(int(6000 * math.sin(2 * math.pi * 400 * n / 8000))) for n in range(160))  # 400 Hz, 20 ms
TOM650 = bytes(_ulaw(int(6000 * math.sin(2 * math.pi * 650 * n / 8000))) for n in range(160))  # 650 Hz, 20 ms (13 ciclos)


def rtp_sender(port, st):
    # audio de volta para o app (PCMU, um tom de 400 Hz): sem RTP o app derruba a chamada em 30 s ("media lost")
    seq, ts, ssrc = random.randint(0, 65535), random.randint(0, 1 << 30), random.randint(1, 1 << 30)
    while estado.get(port) is st:
        dest = st.get("dest")
        sk = RTP_SOCKS.get(port)
        if dest and sk:
            pkt = bytes([0x80, 0]) + seq.to_bytes(2, "big") + ts.to_bytes(4, "big") + ssrc.to_bytes(4, "big") + (TOM650 if st.get("modo") == "pcmu-650hz" else TOM)
            try:
                sk.sendto(pkt, dest)
            except OSError:
                pass
        seq = (seq + 1) & 0xFFFF
        ts = (ts + 160) & 0xFFFFFFFF
        time.sleep(0.02)


def resumo(call_id):
    port = chamadas.pop(call_id, None)
    st = estado.get(port)
    if st is None or st["call_id"] != call_id:
        return
    audio = ", ".join("PT %d x %d" % (k, v) for k, v in sorted(st["audio"].items())) or "nenhum"
    audio += " (tom PCMU ~%d Hz pelo periodo)" % tom_hz_periodo(st)
    print(time.strftime("%H:%M:%S"), "RESUMO [%s] destino=%s resposta=%s/%s; audio recebido: %s; teclas RFC2833=%s; duracao dos eventos (campo do pacote final)=%s" % (
        st["modo"], st["destino"], st["codec"], st["tev_nome"], audio, "".join(st["teclas"]) or "nenhuma",
        ",".join(str(d) for d in st["duracoes"][:8]) or "-"), flush=True)
    estado.pop(port, None)


def headers_of(text):
    head = text.split("\r\n\r\n", 1)[0].split("\r\n")
    return head[0], head[1:]


def reply(addr, code, reason, lines, extra=None, body=""):
    out = ["SIP/2.0 %d %s" % (code, reason)]
    for line in lines:
        name = line.split(":", 1)[0].strip().lower()
        if name in ("via", "v", "from", "f", "call-id", "i", "cseq"):
            out.append(line)
        elif name in ("to", "t"):
            out.append(line if "tag=" in line else line + ";tag=abratelci")
    out.extend(extra or [])
    out.append("Content-Length: %d" % len(body.encode()))
    sock.sendto(("\r\n".join(out) + "\r\n\r\n" + body).encode(), addr)


def header(lines, *names):
    for l in lines:
        if l.split(":", 1)[0].strip().lower() in names:
            return l.split(":", 1)[1].strip()
    return ""


def answer_invite(addr, lines, text, first):
    call_id = header(lines, "call-id", "i")
    # o que a oferta traz: PT -> (codec, taxa)
    oferta = {}
    for l in text.split("\r\n"):
        if l.startswith("a=rtpmap:"):
            n, nome = l[9:].split(" ", 1)
            oferta[int(n)] = nome.strip().lower()

    def pt_de(prefixo):
        for n, nome in oferta.items():
            if nome.startswith(prefixo):
                return n
        return None

    novo = call_id not in chamadas
    if novo:
        destino = first.split(" ")[1].split(":", 1)[1].split("@")[0]
        modo, porta = MODOS.get(destino, PADRAO)
        if modo.startswith("opus") and pt_de("opus/48000") is None:
            print("   A OFERTA NAO TEM OPUS: atendendo com PCMU", flush=True)
            modo, porta = PADRAO
        if porta in estado:
            # (65) outra chamada ainda usa esta porta (duas chamadas ao mesmo numero): porta extra so para esta
            extra = next(p for p in range(40020, 40060, 2) if p not in estado and p not in RTP_SOCKS)
            threading.Thread(target=rtp_listener, args=(extra,), daemon=True).start()
            time.sleep(0.2)
            print("   porta %d ocupada por outra chamada: esta usa a %d" % (porta, extra), flush=True)
            porta = extra
        chamadas[call_id] = porta
        estado[porta] = {"call_id": call_id, "modo": modo, "destino": destino, "vistos": {}, "teclas": [], "duracoes": [], "audio": {}}
    porta = chamadas[call_id]
    st = estado[porta]
    modo = st["modo"]
    # para onde o app quer o audio (c= / m=audio da oferta)
    ip_app, porta_app = HOST, None
    for l in text.split("\r\n"):
        if l.startswith("c=IN IP4 "):
            ip_app = l[9:].strip()
        elif l.startswith("m=audio "):
            porta_app = int(l.split()[1])
    if porta_app:
        st["dest"] = (ip_app, porta_app)
    if novo and (not modo.startswith("opus") or modo == "opus+assim"):
        threading.Thread(target=rtp_sender, args=(porta, st), daemon=True).start()
    if modo.startswith("opus"):
        cod = pt_de("opus/48000")
        codec, linhas = "opus/48000/2", ["a=rtpmap:%d opus/48000/2" % cod, "a=fmtp:%d useinbandfec=1" % cod]
        if modo == "opus+assim":
            # (68) Opus e PCMU aceitos; o app transmite Opus (o primeiro) e este servidor manda PCMU
            codec, linhas = "opus/48000/2 + PCMU/8000 (assimetrico)", linhas + ["a=rtpmap:0 PCMU/8000"]
            tev, tev_nome = pt_de("telephone-event/8000"), "telephone-event/8000"
        elif modo == "opus+tev48000":
            tev, tev_nome = pt_de("telephone-event/48000"), "telephone-event/48000"
        elif modo == "opus+tev8000":
            tev, tev_nome = pt_de("telephone-event/8000"), "telephone-event/8000"
        else:
            tev, tev_nome = 101, "telephone-event/8000"
    else:
        cod, codec, linhas = 0, "PCMU/8000", ["a=rtpmap:0 PCMU/8000"]
        tev, tev_nome = pt_de("telephone-event/8000"), "telephone-event/8000"
    if tev is None:
        print("   A OFERTA NAO TEM %s" % tev_nome, flush=True)
        tev = 101
    st.update(tev_pt=tev, tev_nome=tev_nome, codec=codec)
    pts = "%d 0 %d" % (cod, tev) if modo == "opus+assim" else "%d %d" % (cod, tev)
    sdp = "\r\n".join(["v=0", "o=ci 1 1 IN IP4 127.0.0.1", "s=-", "c=IN IP4 127.0.0.1", "t=0 0",
                        "m=audio %d RTP/AVP %s" % (porta, pts)] + linhas + ["a=rtpmap:%d %s" % (tev, tev_nome)]) + "\r\n"
    if novo:
        print("   resposta [%s]: m=audio %d RTP/AVP %d %d | %s | a=rtpmap:%d %s" % (modo, porta, cod, tev, linhas[0], tev, tev_nome), flush=True)
    time.sleep(2.5)
    reply(addr, 200, "OK", lines, ["Contact: <sip:%s:%d>" % (HOST, PORT), "Content-Type: application/sdp"], sdp)


while True:
    try:
        data, addr = sock.recvfrom(65535)
    except ConnectionResetError:
        continue
    text = data.decode(errors="replace")
    if not text.strip():
        continue
    if text.startswith("SIP/2.0"):
        try:
            resposta_do_app(text)
        except Exception as e:
            print("   resposta nao entendida: %s" % e, flush=True)
        continue
    first, lines = headers_of(text)
    method = first.split(" ", 1)[0]
    print(time.strftime("%H:%M:%S"), first, flush=True)
    if method == "INVITE":
        for line in text.split("\r\n"):
            if line.startswith("m=audio") or line.startswith("a=rtpmap"):
                print("   SDP da oferta:", line, flush=True)
            elif line.strip() in ("a=sendonly", "a=recvonly", "a=inactive", "a=sendrecv"):
                print("   SDP direcao:", line.strip(), "Call-ID", header(lines, "call-id", "i"), flush=True)
        ct = header(lines, "contact", "m")
        if "isfocus" in ct:
            print("   CONFERENCIA: Contact com isfocus (re-INVITE da conferencia a tres) Call-ID", header(lines, "call-id", "i"), flush=True)
    if method == "ACK":
        continue
    if method == "REGISTER":
        contact = [l for l in lines if l.lower().startswith(("contact:", "m:"))]
        import re as _re
        exp = header(lines, "expires")
        cexp = _re.search(r"expires=(\d+)", " ".join(contact))
        ramal_reg = first.split()[1]
        m = _re.search(r"sip:([^@>;]+)@([^:;>]+):(\d+)", " ".join(contact))
        fromu = _re.search(r"sip:([^@>;]+)@", header(lines, "from", "f"))
        validade = "0" if (exp == "0" or (cexp and cexp.group(1) == "0")) else (cexp.group(1) if cexp else exp)
        print("   REGISTER de %s, expires=%s" % (fromu.group(1) if fromu else "?", validade), flush=True)
        if registro_modo[0] == "mudo":
            print("   REGISTER sem resposta (modo mudo)", flush=True)
            continue
        if registro_modo[0] == "recusar":
            print("   REGISTER recusado: 403 Forbidden", flush=True)
            reply(addr, 403, "Forbidden", lines)
            continue
        if registro_modo[0] == "senha":
            print("   REGISTER recusado: 401 Unauthorized (desafio Digest; %s Authorization)" % ("COM" if header(lines, "authorization") else "sem"), flush=True)
            reply(addr, 401, "Unauthorized", lines, ['WWW-Authenticate: Digest realm="127.0.0.1", nonce="ci%d", algorithm=MD5, qop="auth"' % random.randint(100000, 999999)])
            continue
        if fromu and validade != "0":
            # o Contact do app nao traz a porta: vale o endereco de onde o REGISTER veio
            contato_app[fromu.group(1)] = addr
        reply(addr, 200, "OK", lines, contact + ["Expires: 3600"])
    elif method == "INVITE":
        reply(addr, 180, "Ringing", lines, ["Contact: <sip:%s:%d>" % (HOST, PORT)])
        destino_inv = first.split(" ")[1].split(":", 1)[1].split("@")[0]
        cid = header(lines, "call-id", "i")
        if destino_inv in SEM_ATENDER:
            # (69) nao atende: ocupado, sem resposta ou tocando para sempre
            if cid in tocando:
                continue  # (retransmissao do mesmo INVITE)
            codigo, motivo, espera = SEM_ATENDER[destino_inv]
            tocando[cid] = (addr, lines)
            print("   INVITE para %s: NAO atende (%s)" % (destino_inv, "%d %s em %.1f s" % (codigo, motivo, espera) if codigo else "toca ate o app desistir"), flush=True)
            if codigo:
                def recusa(cid=cid, codigo=codigo, motivo=motivo, espera=espera):
                    time.sleep(espera)
                    pend = tocando.pop(cid, None)
                    if pend:
                        print(time.strftime("%H:%M:%S"), "   resposta final ao INVITE: %d %s" % (codigo, motivo), flush=True)
                        reply(pend[0], codigo, motivo, pend[1])
                threading.Thread(target=recusa, daemon=True).start()
            continue
        threading.Thread(target=answer_invite, args=(addr, lines, text, first), daemon=True).start()
    else:
        reply(addr, 200, "OK", lines)
        if method == "CANCEL":
            pend = tocando.pop(header(lines, "call-id", "i"), None)
            if pend:
                print("   CANCEL de uma chamada que so tocava: 487 Request Terminated ao INVITE", flush=True)
                reply(pend[0], 487, "Request Terminated", pend[1])
        if method in ("BYE", "CANCEL"):
            resumo(header(lines, "call-id", "i"))
