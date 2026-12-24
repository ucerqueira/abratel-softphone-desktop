#!/usr/bin/env python3
"""Mede os tons de um arquivo WAV (PCM 16 bits) para o teste de fumaca do CI. Nao e usado no produto.

  abratel-wav-tons.py ARQUIVO.wav            -> uma linha: taxa, canais, duracao e os tons mais fortes (Hz)
  abratel-wav-tons.py --gerar ARQ.wav HZ     -> grava um tom de HZ (16 kHz, mono, 4 s) para servir de "microfone"

Os tons sao procurados de 100 a 7000 Hz em varios trechos curtos do arquivo (janela de Hann, Goertzel), e os mais
fortes sao refinados de 5 em 5 Hz. Um tom de 400 Hz gravado 6x mais rapido aparece aqui em ~2400 Hz.
"""
import math
import struct
import sys
import wave


def gerar(nome, hz):
    taxa = 16000
    w = wave.open(nome, "wb")
    w.setnchannels(1)
    w.setsampwidth(2)
    w.setframerate(taxa)
    w.writeframes(b"".join(struct.pack("<h", int(9000 * math.sin(2 * math.pi * hz * n / taxa))) for n in range(taxa * 4)))
    w.close()
    print("gerado %s: %d Hz, %d Hz de taxa, mono, 4 s" % (nome, hz, taxa))


def goertzel(am, taxa, hz):
    k = 2 * math.cos(2 * math.pi * hz / taxa)
    s1 = s2 = 0.0
    for x in am:
        s0 = x + k * s1 - s2
        s2, s1 = s1, s0
    return s1 * s1 + s2 * s2 - k * s1 * s2


def medir(nome):
    w = wave.open(nome, "rb")
    taxa, canais, largura, quadros = w.getframerate(), w.getnchannels(), w.getsampwidth(), w.getnframes()
    bruto = w.readframes(quadros)
    w.close()
    if largura != 2 or quadros == 0:
        print("taxa=%d canais=%d duracao=%.1fs largura=%d: nada a medir" % (taxa, canais, quadros / float(taxa or 1), largura))
        return
    todos = struct.unpack("<%dh" % (len(bruto) // 2), bruto)
    mono = [sum(todos[i:i + canais]) / float(canais) for i in range(0, len(todos) - canais + 1, canais)]
    pico = max(abs(x) for x in mono) if mono else 0
    n = max(256, int(taxa * 0.05))
    hann = [0.5 - 0.5 * math.cos(2 * math.pi * i / (n - 1)) for i in range(n)]
    # trechos espalhados pelo arquivo (fora do primeiro e do ultimo meio segundo)
    ini, fim = int(taxa * 0.5), len(mono) - int(taxa * 0.5) - n
    trechos = []
    if fim > ini:
        for j in range(10):
            a = ini + (fim - ini) * j // 9
            seg = mono[a:a + n]
            if max(abs(x) for x in seg) > 200:
                trechos.append([seg[i] * hann[i] for i in range(n)])
    if not trechos:
        print("taxa=%d canais=%d duracao=%.1fs pico=%d tons=nenhum (silencio)" % (taxa, canais, len(mono) / float(taxa), pico))
        return
    teto = min(7000, taxa // 2 - 100)
    grade = list(range(100, teto + 1, 20))
    forca = {hz: sum(goertzel(t, taxa, hz) for t in trechos) for hz in grade}
    maior = max(forca.values())
    tons = []
    for hz in sorted(grade, key=lambda h: -forca[h]):
        if forca[hz] < maior * 0.03:
            break
        if all(abs(hz - t) > 120 for t, _ in tons):
            fino = max(range(hz - 20, hz + 21, 5), key=lambda h: sum(goertzel(t, taxa, h) for t in trechos))
            tons.append((fino, forca[hz] / maior))
        if len(tons) >= 5:
            break
    tons.sort()
    print("taxa=%d canais=%d duracao=%.1fs pico=%d tons=%s" % (
        taxa, canais, len(mono) / float(taxa), pico, ",".join("%dHz(%d%%)" % (hz, round(100 * f)) for hz, f in tons)))


if len(sys.argv) >= 4 and sys.argv[1] == "--gerar":
    gerar(sys.argv[2], int(sys.argv[3]))
elif len(sys.argv) >= 2:
    try:
        medir(sys.argv[1])
    except Exception as e:
        print("erro lendo %s: %s" % (sys.argv[1], e))
else:
    print(__doc__)
