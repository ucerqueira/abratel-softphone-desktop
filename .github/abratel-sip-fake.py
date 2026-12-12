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
No BYE sai uma linha RESUMO com o codec respondido, os pacotes de audio e as teclas recebidas naquela chamada.

A lista de contatos pede atualizacao a cada 60 s ("atualizar_seg") e MUDA sozinha 120 s depois do primeiro download
(entra o ramal 932, sai o 930), para o teste ver a lista se atualizar no app sem ninguem pedir.
"""
import http.server
import json
import socket
import sys
import threading
import time

HOST, PORT = "127.0.0.1", 5066
sock = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
sock.bind((HOST, PORT))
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


class Contatos(http.server.BaseHTTPRequestHandler):
    def do_GET(self):
        if not primeiro_get[0]:
            primeiro_get[0] = time.time()
        lista = CONTATOS_V2 if time.time() - primeiro_get[0] >= 120 else CONTATOS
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
}
PADRAO = ("pcmu+tev8000", 40000)
TECLAS = "0123456789*#ABCD"
estado = {}    # porta RTP -> estado da chamada em curso nessa porta
chamadas = {}  # Call-ID -> porta RTP


def rtp_listener(port):
    rtp = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
    rtp.bind((HOST, port))
    while True:
        data, _ = rtp.recvfrom(4096)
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


for _modo, _porta in list(MODOS.values()) + [PADRAO]:
    threading.Thread(target=rtp_listener, args=(_porta,), daemon=True).start()
threading.Thread(target=http.server.HTTPServer((HOST, 5067), Contatos).serve_forever, daemon=True).start()


def resumo(call_id):
    port = chamadas.pop(call_id, None)
    st = estado.get(port)
    if st is None or st["call_id"] != call_id:
        return
    audio = ", ".join("PT %d x %d" % (k, v) for k, v in sorted(st["audio"].items())) or "nenhum"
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
        chamadas[call_id] = porta
        estado[porta] = {"call_id": call_id, "modo": modo, "destino": destino, "vistos": {}, "teclas": [], "duracoes": [], "audio": {}}
    porta = chamadas[call_id]
    st = estado[porta]
    modo = st["modo"]
    if modo.startswith("opus"):
        cod = pt_de("opus/48000")
        codec, linhas = "opus/48000/2", ["a=rtpmap:%d opus/48000/2" % cod, "a=fmtp:%d useinbandfec=1" % cod]
        if modo == "opus+tev48000":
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
    sdp = "\r\n".join(["v=0", "o=ci 1 1 IN IP4 127.0.0.1", "s=-", "c=IN IP4 127.0.0.1", "t=0 0",
                        "m=audio %d RTP/AVP %d %d" % (porta, cod, tev)] + linhas + ["a=rtpmap:%d %s" % (tev, tev_nome)]) + "\r\n"
    if novo:
        print("   resposta [%s]: m=audio %d RTP/AVP %d %d | %s | a=rtpmap:%d %s" % (modo, porta, cod, tev, linhas[0], tev, tev_nome), flush=True)
    time.sleep(2.5)
    reply(addr, 200, "OK", lines, ["Contact: <sip:%s:%d>" % (HOST, PORT), "Content-Type: application/sdp"], sdp)


while True:
    data, addr = sock.recvfrom(65535)
    text = data.decode(errors="replace")
    if not text.strip() or text.startswith("SIP/2.0"):
        continue
    first, lines = headers_of(text)
    method = first.split(" ", 1)[0]
    print(time.strftime("%H:%M:%S"), first, flush=True)
    if method == "INVITE":
        for line in text.split("\r\n"):
            if line.startswith("m=audio") or line.startswith("a=rtpmap"):
                print("   SDP da oferta:", line, flush=True)
    if method == "ACK":
        continue
    if method == "REGISTER":
        contact = [l for l in lines if l.lower().startswith(("contact:", "m:"))]
        reply(addr, 200, "OK", lines, contact + ["Expires: 3600"])
    elif method == "INVITE":
        reply(addr, 180, "Ringing", lines, ["Contact: <sip:%s:%d>" % (HOST, PORT)])
        threading.Thread(target=answer_invite, args=(addr, lines, text, first), daemon=True).start()
    else:
        reply(addr, 200, "OK", lines)
        if method in ("BYE", "CANCEL"):
            resumo(header(lines, "call-id", "i"))
