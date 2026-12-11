#!/usr/bin/env python3
"""Servidor SIP de mentira para o teste de fumaca do CI (UDP, 127.0.0.1:5066).

Aceita qualquer REGISTER (200 OK, sem senha), atende qualquer INVITE (180, depois 200 com um SDP de audio)
e responde 200 ao resto. Serve so para o app mostrar "Conectado" e o painel de chamada nas fotos da tela.
Tambem serve a lista de contatos da empresa em http://127.0.0.1:5067/contatos.json (abratel_contacts_url), mostra as
linhas telephone-event do SDP de cada INVITE e conta os tons RFC 2833 (telephone-event) que chegam por RTP na porta
40000. Nao e usado no produto.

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


def rtp_listener():
    rtp = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
    rtp.bind((HOST, 40000))
    seen = set()
    while True:
        data, _ = rtp.recvfrom(4096)
        if len(data) >= 16 and (data[1] & 0x7F) == 101:
            key = (data[4:8], data[12])  # timestamp + event code
            if key not in seen:
                seen.add(key)
                print(time.strftime("%H:%M:%S"), "RTP telephone-event (PT 101) tecla=%s" % "0123456789*#ABCD"[data[12] & 0x0F], flush=True)


threading.Thread(target=rtp_listener, daemon=True).start()
threading.Thread(target=http.server.HTTPServer((HOST, 5067), Contatos).serve_forever, daemon=True).start()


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


def answer_invite(addr, lines):
    time.sleep(2.5)
    sdp = "v=0\r\no=ci 1 1 IN IP4 127.0.0.1\r\ns=-\r\nc=IN IP4 127.0.0.1\r\nt=0 0\r\nm=audio 40000 RTP/AVP 0 101\r\na=rtpmap:0 PCMU/8000\r\na=rtpmap:101 telephone-event/8000\r\n"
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
            if line.startswith("m=audio") or "telephone-event" in line:
                print("   SDP da oferta:", line, flush=True)
    if method == "ACK":
        continue
    if method == "REGISTER":
        contact = [l for l in lines if l.lower().startswith(("contact:", "m:"))]
        reply(addr, 200, "OK", lines, contact + ["Expires: 3600"])
    elif method == "INVITE":
        reply(addr, 180, "Ringing", lines, ["Contact: <sip:%s:%d>" % (HOST, PORT)])
        threading.Thread(target=answer_invite, args=(addr, lines), daemon=True).start()
    else:
        reply(addr, 200, "OK", lines)
