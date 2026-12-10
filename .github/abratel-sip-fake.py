#!/usr/bin/env python3
"""Servidor SIP de mentira para o teste de fumaca do CI (UDP, 127.0.0.1:5066).

Aceita qualquer REGISTER (200 OK, sem senha), atende qualquer INVITE (180, depois 200 com um SDP de audio)
e responde 200 ao resto. Serve so para o app mostrar "Conectado" e o painel de chamada nas fotos da tela.
Nao e usado no produto.
"""
import socket
import sys
import threading
import time

HOST, PORT = "127.0.0.1", 5066
sock = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
sock.bind((HOST, PORT))
print("sip-fake ouvindo em %s:%d" % (HOST, PORT), flush=True)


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
