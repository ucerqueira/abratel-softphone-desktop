#!/usr/bin/env python3
"""Ajustes da Abratel no codigo do linphone-sdk (submodulo external/linphone-sdk), aplicados no CI antes do configure.

Cada ajuste e uma troca de texto exata (falha se o trecho original nao for encontrado uma unica vez), respeitando o
fim de linha do arquivo (o checkout no Windows pode vir com CRLF).

1) Conferencia local ("Juntar"): duas chamadas para o MESMO numero pelo mesmo PABX tem o mesmo endereco e o mesmo
   Contact do outro lado. O SDK achava que a segunda era o mesmo aparelho "reconectando" e DESLIGAVA a primeira
   (server-conference.cpp, "Terminating the latter") - e a conferencia caia inteira. Agora, quando a outra sessao e
   outra chamada viva deste app sendo juntada (nao alguem entrando de novo na conferencia), as duas ficam.

2) (68) Voz "de helio" / acelerada na conferencia local. O PABX (Asterisk) aceita varios codecs na resposta e manda o
   audio no codec da outra ponta (G.711 ou G.729, 8 kHz) mesmo quando o app transmite em Opus (16 / 48 kHz): codec
   ASSIMETRICO. Numa chamada sozinha o mediastreamer2 troca o decodificador "on the fly" e acerta o resampler da
   placa de som. Na conferencia, a entrada de cada chamada no misturador tem um resampler proprio, configurado com a
   taxa do CODIFICADOR (audioconference.c, cut_audio_stream_graph: MS_FILTER_GET_SAMPLE_RATE no encoder) e nunca
   mais ajustado: o audio de 8 kHz que chegava era lido como 16 / 48 kHz -> voz fina e acelerada, ininteligivel.
   a) audioconference.c: a taxa de ENTRADA da chamada no misturador passa a ser a do decodificador em uso;
   b) audiostream.c: quando o decodificador e trocado com a chamada ja na conferencia, o resampler de entrada da
      conferencia e reconfigurado com a taxa do decodificador novo; e, quando o decodificador nao informa a taxa
      (G.729), vale a do tipo de carga recebido, tambem para o resampler da placa de som (chamada sozinha).

3) (70) Gravacao da chamada com a voz do outro lado acelerada ("high speed"), com o mesmo codec assimetrico. O
   gravador mistura a nossa voz (outbound_mixer) com a do outro lado (recv_tee) num misturador configurado uma vez
   com a taxa do tipo de carga de ENVIO (Opus, 48 kHz). Quando o decodificador e trocado para G.711 / G.729, o que
   sai do recv_tee passa a ser 8 kHz mono e continuava sendo lido como 48 kHz: no arquivo a voz do outro lado ficava
   ~6x mais rapida. Agora ha um resampler entre o recv_tee e o misturador do gravador, e a entrada dele acompanha o
   decodificador em uso (mediastream.h: campo recorder_resampler; audiostream.c: setup_recorder, montagem /
   desmonte do grafo, audio_stream_payload_type_changed, audio_stream_free).
   ABRATEL_SDK_PULAR=3 compila sem este ajuste (para medir o "antes" no CI).
"""
import sys
from pathlib import Path

ROOT = Path(sys.argv[1] if len(sys.argv) > 1 else "external/linphone-sdk")

AJUSTES = [
    ("liblinphone/src/conference/server-conference.cpp",
     """				if (session == deviceSession) {
					lWarning() << "Try to add again a participant device with session " << session << " to " << *this;
					return false;
				}
				lInfo() << "Already found \"""",
     """				if (session == deviceSession) {
					lWarning() << "Try to add again a participant device with session " << session << " to " << *this;
					return false;
				}
			}
			// Abratel: when the calls of the user are merged here ("Juntar"), two different calls may have the same
			// remote address AND the same remote contact (two calls to the same number through the same PBX: the PBX
			// answers every call with the same Contact). That is not a device reconnecting: keep the other call and
			// give this one a device of its own (devices are matched by session afterwards).
			const auto otherState = deviceSession ? deviceSession->getState() : CallSession::State::Idle;
			const bool otherAlive = deviceSession && (otherState != CallSession::State::End) &&
			                        (otherState != CallSession::State::Released) &&
			                        (otherState != CallSession::State::Error);
			if (otherAlive && (callConfId.compare(confId) != 0) && getCore()->getCallBySession(deviceSession)) {
				lInfo() << "Abratel: " << *session << " has the same address and contact as " << *deviceSession
				        << ", which is another call being merged into " << *this << ": both are kept";
				participantDevice = nullptr;
			}
		}
		if (participantDevice) {
			auto deviceSession = participantDevice->getSession();
			if (deviceSession) {
				lInfo() << "Already found \""""),
    # 2a) campo novo: taxa de entrada (do decodificador) da chamada no misturador
    ("mediastreamer2/src/voip/audioconference.c",
     """	int pin;
	int samplerate;
	MSConferenceMode conf_mode;
	bool_t muted, is_remote;
};""",
     """	int pin;
	int samplerate;
	int in_samplerate; /* Abratel: rate of what the stream RECEIVES (its decoder); 0 = same as samplerate */
	MSConferenceMode conf_mode;
	bool_t muted, is_remote;
};"""),
    ("mediastreamer2/src/voip/audioconference.c",
     """	if (is_remote) {
		ep->mixer_in.filter = ep->in_cut_point_prev.filter;
		ep->mixer_in.pin = ep->in_cut_point_prev.pin;""",
     """	/* Abratel: the audio that enters the mixer comes from the DECODER, which may not be the codec being sent (the
	 * PBX may send G.711 / G.729 at 8 kHz while it receives Opus): its rate is the input rate, not the encoder's. */
	ep->in_samplerate = 0;
	if (is_remote && ep->conf_mode == MSConferenceModeMixer && st->ms.decoder) {
		int dec_rate = 0;
		if (ms_filter_has_method(st->ms.decoder, MS_FILTER_GET_SAMPLE_RATE) &&
		    ms_filter_call_method(st->ms.decoder, MS_FILTER_GET_SAMPLE_RATE, &dec_rate) == 0 && dec_rate > 0) {
			ep->in_samplerate = dec_rate;
		} else {
			RtpSession *abr_s = st->ms.sessions.rtp_session;
			PayloadType *abr_send =
			    abr_s ? rtp_profile_get_payload(rtp_session_get_profile(abr_s), rtp_session_get_send_payload_type(abr_s))
			          : NULL;
			if (st->ms.current_pt && abr_send && st->ms.current_pt != abr_send &&
			    strcasecmp(st->ms.current_pt->mime_type, abr_send->mime_type) != 0) {
				ep->in_samplerate = st->ms.current_pt->clock_rate;
			}
		}
		ms_message("Abratel: conference endpoint of stream %p: input (decoder) rate %i Hz, output (encoder) rate %i Hz",
		           st, ep->in_samplerate > 0 ? ep->in_samplerate : ep->samplerate, ep->samplerate);
	}

	if (is_remote) {
		ep->mixer_in.filter = ep->in_cut_point_prev.filter;
		ep->mixer_in.pin = ep->in_cut_point_prev.pin;"""),
    ("mediastreamer2/src/voip/audioconference.c",
     """	if (ep->samplerate != -1) {
		out_rate = in_rate = ep->samplerate;
	} else in_rate = out_rate = conf->params.samplerate;
""",
     """	if (ep->samplerate != -1) {
		out_rate = in_rate = ep->samplerate;
	} else in_rate = out_rate = conf->params.samplerate;
	if (ep->in_samplerate > 0) in_rate = ep->in_samplerate; /* Abratel: see cut_audio_stream_graph() */
"""),
    # 2b) decodificador trocado durante a chamada
    ("mediastreamer2/src/voip/audiostream.c",
     """			ms_filter_link(stream->ms.rtprecv, 0, stream->ms.decoder, 0);
			ms_filter_link(stream->ms.decoder, 0, nextFilter, 0);
			ms_filter_preprocess(stream->ms.decoder, stream->ms.sessions.ticker);
			stream->ms.current_pt = pt;
			return;""",
     """			ms_filter_link(stream->ms.rtprecv, 0, stream->ms.decoder, 0);
			ms_filter_link(stream->ms.decoder, 0, nextFilter, 0);
			{
				/* Abratel: the real rate of what is now decoded (the PBX may send G.711 / G.729 at 8 kHz while it
				 * receives Opus). A decoder that does not tell its rate (G.729) has the rate of the payload type.
				 * The first resampler after the decoder gets it as its input rate: the one of the sound card when
				 * the decoder could not tell (call alone), or the one of the local conference (call merged). */
				int abr_rate = 0;
				bool_t abr_known = ms_filter_has_method(stream->ms.decoder, MS_FILTER_GET_SAMPLE_RATE) &&
				                   ms_filter_call_method(stream->ms.decoder, MS_FILTER_GET_SAMPLE_RATE, &abr_rate) == 0 &&
				                   abr_rate > 0;
				MSFilter *abr_f = nextFilter;
				int abr_hops = 0;
				if (!abr_known) abr_rate = pt->clock_rate;
				while (abr_rate > 0 && abr_f && abr_hops++ < 16) {
					if (ms_filter_get_id(abr_f) == MS_RESAMPLE_ID) {
						if (abr_f != stream->write_resampler || !abr_known) {
							ms_filter_call_method(abr_f, MS_FILTER_SET_SAMPLE_RATE, &abr_rate);
							ms_message("Abratel: decoder replaced by %s: %s resampler now reads %i Hz", pt->mime_type,
							           abr_f == stream->write_resampler ? "sound card" : "conference input", abr_rate);
						}
						break;
					}
					abr_f = (abr_f->desc->noutputs > 0 && abr_f->outputs && abr_f->outputs[0])
					            ? abr_f->outputs[0]->next.filter
					            : NULL;
				}
			}
			ms_filter_preprocess(stream->ms.decoder, stream->ms.sessions.ticker);
			stream->ms.current_pt = pt;
			return;"""),
]

# 3) (70) gravacao: resampler entre o audio recebido e o misturador do gravador (aplicados depois do ajuste 2b)
AJUSTES_3 = [
    ("mediastreamer2/include/mediastreamer2/mediastream.h",
     """	MSFilter *recv_tee;
	MSFilter *recorder_mixer;
""",
     """	MSFilter *recv_tee;
	MSFilter *recorder_resampler; /* Abratel: received audio (decoder rate) -> rate of the call recorder */
	MSFilter *recorder_mixer;
"""),
    ("mediastreamer2/src/voip/audiostream.c",
     """	if (stream->recorder_mixer) ms_filter_destroy(stream->recorder_mixer);
""",
     """	if (stream->recorder_mixer) ms_filter_destroy(stream->recorder_mixer);
	if (stream->recorder_resampler) ms_filter_destroy(stream->recorder_resampler); /* Abratel */
"""),
    ("mediastreamer2/src/voip/audiostream.c",
     """	stream->recv_tee = ms_factory_create_filter(stream->ms.factory, MS_TEE_ID);

	ms_filter_call_method(stream->recorder_mixer, MS_AUDIO_MIXER_ENABLE_CONFERENCE_MODE, &val);
""",
     """	stream->recv_tee = ms_factory_create_filter(stream->ms.factory, MS_TEE_ID);
	/* Abratel: what is received may be at another rate than what is sent (the PBX sends G.711 / G.729 at 8 kHz while
	 * it receives Opus at 48 kHz). The recorder mixes both directions at the rate of the call (the one sent): the
	 * received audio goes through this resampler, whose input follows the decoder in use
	 * (see audio_stream_payload_type_changed()). Same rates: it only passes the audio on. */
	stream->recorder_resampler = ms_factory_create_filter(stream->ms.factory, MS_RESAMPLE_ID);
	if (stream->recorder_resampler) {
		ms_filter_call_method(stream->recorder_resampler, MS_FILTER_SET_SAMPLE_RATE, &sample_rate);
		ms_filter_call_method(stream->recorder_resampler, MS_FILTER_SET_OUTPUT_SAMPLE_RATE, &sample_rate);
		ms_filter_call_method(stream->recorder_resampler, MS_FILTER_SET_NCHANNELS, &nchannels);
		ms_filter_call_method(stream->recorder_resampler, MS_FILTER_SET_OUTPUT_NCHANNELS, &nchannels);
	}

	ms_filter_call_method(stream->recorder_mixer, MS_AUDIO_MIXER_ENABLE_CONFERENCE_MODE, &val);
"""),
    ("mediastreamer2/src/voip/audiostream.c",
     """		ms_filter_link(stream->recv_tee, 1, stream->recorder_mixer, 1);
""",
     """		if (stream->recorder_resampler) { /* Abratel */
			ms_filter_link(stream->recv_tee, 1, stream->recorder_resampler, 0);
			ms_filter_link(stream->recorder_resampler, 0, stream->recorder_mixer, 1);
			ms_message("Abratel: call recorder of stream %p: received audio goes through a resampler (%i Hz, %i ch)",
			           stream, sample_rate, nchannels);
		} else ms_filter_link(stream->recv_tee, 1, stream->recorder_mixer, 1);
"""),
    ("mediastreamer2/src/voip/audiostream.c",
     """				ms_filter_unlink(stream->recv_tee, 1, stream->recorder_mixer, 1);
""",
     """				if (stream->recorder_resampler) { /* Abratel */
					ms_filter_unlink(stream->recv_tee, 1, stream->recorder_resampler, 0);
					ms_filter_unlink(stream->recorder_resampler, 0, stream->recorder_mixer, 1);
				} else ms_filter_unlink(stream->recv_tee, 1, stream->recorder_mixer, 1);
"""),
    ("mediastreamer2/src/voip/audiostream.c",
     """					abr_f = (abr_f->desc->noutputs > 0 && abr_f->outputs && abr_f->outputs[0])
					            ? abr_f->outputs[0]->next.filter
					            : NULL;
				}
			}
""",
     """					abr_f = (abr_f->desc->noutputs > 0 && abr_f->outputs && abr_f->outputs[0])
					            ? abr_f->outputs[0]->next.filter
					            : NULL;
				}
				/* Abratel (70): the call recorder reads the received audio at the rate of the new decoder */
				if (stream->recorder_resampler && abr_rate > 0) {
					int abr_ch = 0;
					if (!ms_filter_has_method(stream->ms.decoder, MS_FILTER_GET_NCHANNELS) ||
					    ms_filter_call_method(stream->ms.decoder, MS_FILTER_GET_NCHANNELS, &abr_ch) != 0 || abr_ch <= 0)
						abr_ch = pt->channels > 0 ? pt->channels : 1;
					ms_filter_call_method(stream->recorder_resampler, MS_FILTER_SET_SAMPLE_RATE, &abr_rate);
					ms_filter_call_method(stream->recorder_resampler, MS_FILTER_SET_NCHANNELS, &abr_ch);
					ms_message("Abratel: decoder replaced by %s: call recorder now reads the received audio at %i Hz, "
					           "%i channel(s) (recorded at %i Hz, %i channel(s))",
					           pt->mime_type, abr_rate, abr_ch, stream->sample_rate, stream->nchannels);
				}
			}
"""),
]

# 4) (71) SO PARA O TESTE DO CI (nao muda nada no uso normal, com placa de som): com "use_files" (o microfone do app e
#    um arquivo), o participante LOCAL da conferencia ficava sem audio nenhum (a chamada sozinha toca o arquivo, a
#    conferencia nao). Agora ele toca o mesmo arquivo, em repeticao, para a gravacao da conferencia poder ser medida
#    com a "nossa voz" dentro (tom do arquivo de teste).
AJUSTES += [
    ("liblinphone/src/conference/session/audio-mixer.cpp",
     """#include "mediastreamer2/msvolume.h"
""",
     """#include "mediastreamer2/msfileplayer.h"
#include "mediastreamer2/msvolume.h"
"""),
    ("liblinphone/src/conference/session/audio-mixer.cpp",
     """	audio_stream_start_full(st, mLocalDummyProfile, "127.0.0.1", 65000, "127.0.0.1", 65001, 0, 40, nullptr, nullptr,
	                        playcard, captcard, linphone_core_echo_cancellation_enabled(core));
""",
     """	// Abratel (CI only): with use_files the local participant plays the play file (looped), like a call does
	const char *abrPlayFile = (core->use_files && core->play_file && core->play_file[0]) ? core->play_file : nullptr;
	audio_stream_start_full(st, mLocalDummyProfile, "127.0.0.1", 65000, "127.0.0.1", 65001, 0, 40, abrPlayFile, nullptr,
	                        playcard, captcard, linphone_core_echo_cancellation_enabled(core));
	if (abrPlayFile && st->soundread) {
		int abrPause = 0;
		ms_filter_call_method(st->soundread, MS_FILE_PLAYER_LOOP, &abrPause);
		ms_message("Abratel: local participant of the conference plays the file %s (use_files)", abrPlayFile);
	}
"""),
]

# ABRATEL_SDK_PULAR=2 (so para medir no CI o "antes" do ajuste 2): aplica so o ajuste 1
import os
PULAR = os.environ.get("ABRATEL_SDK_PULAR", "")
PULAR_2 = PULAR == "2"
if PULAR in ("2", "3"):
    print("PULADO (ABRATEL_SDK_PULAR=%s): ajuste 3 (gravacao), %d trechos" % (PULAR, len(AJUSTES_3)))
else:
    AJUSTES = AJUSTES + AJUSTES_3
erros = 0
for rel, antes, depois in AJUSTES:
    if PULAR_2 and rel.startswith("mediastreamer2/"):
        print("PULADO (ABRATEL_SDK_PULAR=2): %s" % rel)
        continue
    p = ROOT / rel
    raw = p.read_bytes().decode("utf-8")
    crlf = "\r\n" in raw
    texto = raw.replace("\r\n", "\n")
    if depois in texto:
        print("ja aplicado: %s" % rel)
        continue
    n = texto.count(antes)
    if n != 1:
        print("::error::ajuste do SDK: trecho encontrado %d vez(es) em %s" % (n, rel))
        erros += 1
        continue
    texto = texto.replace(antes, depois)
    if crlf:
        texto = texto.replace("\n", "\r\n")
    p.write_bytes(texto.encode("utf-8"))
    print("aplicado: %s (%s)" % (rel, "CRLF" if crlf else "LF"))
sys.exit(1 if erros else 0)
