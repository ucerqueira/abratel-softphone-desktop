import QtCore
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls.Basic as Control
import QtQuick.Dialogs
import QtMultimedia
import Linphone
import UtilsCpp
import SettingsCpp

// Abratel Phone: compact main window in the MicroSIP style.
//   number field (with recent numbers) - tabs Discar / Contatos / Historico - content - status line
// Calls (incoming, outgoing, running) are shown inside this same window, over the tab content.
// Sizes are plain logical pixels on purpose: this is a small fixed-proportion tool window.
Item {
	id: mainItem

	// --- API used by MainWindow (same names as the upstream MainLayout) ---
	signal addAccountRequest
	signal callCreated
	signal accountRemoved
	function goToNewCall() { showTab(0) }
	function goToCallHistory() { showTab(2) }
	function displayContactPage(contactAddress) { showTab(1) }
	// Going to a tab (click on Discar / Contatos / Histórico, or asked by the app) always shows that tab: the panels
	// that cover the tabs (Contas, Atalhos) are closed. What was being typed in them and not saved is dropped,
	// like their "Fechar" / "Cancelar".
	function showTab(index) {
		closePanels()
		// during a call Contatos / Histórico can be opened; Discar shows the call again
		browsing = inCall && index !== 0
		tabs.currentIndex = index
		grabFocus()
	}
	function closePanels() {
		accountsPanel.visible = false
		shortcutsPanel.visible = false
		aboutPanel.visible = false
		supportPanel.visible = false
	}
	readonly property bool panelOpen: accountsPanel.visible || shortcutsPanel.visible || aboutPanel.visible || supportPanel.visible
	// --- Calls in progress. While there is a call the user may look at Contatos / Histórico ("browsing"): the call card
	//     is hidden, the Discar tab turns green with the time of the call, and Discar brings the card back. ---
	readonly property bool inCall: callsView.count > 0
	// 6.2.5.9: each new piece of the call screen can be turned off in the config ([abratel] feat_* = 0)
	readonly property bool featMeters: UtilsCpp.abratelFlag("feat_meters", true)        // mic / speaker meters
	readonly property bool featQuality: UtilsCpp.abratelFlag("feat_quality", true)      // quality bars + details
	readonly property bool featMulticall: UtilsCpp.abratelFlag("feat_multicall", true)  // list of calls, switch, merge
	readonly property bool featTabTimer: UtilsCpp.abratelFlag("feat_tabtimer", true)    // time on the Discar tab
	readonly property bool featAnim: UtilsCpp.abratelFlag("feat_anim", true)            // blinking recording icon
	property bool browsing: false
	onInCallChanged: {
		browsing = false
		if (inCall)
			sentDigits = ""
		callStartedAt = inCall ? Date.now() : 0
		callDuration = 0
	}
	// time since the call(s) started, for the Discar tab (a clock of its own: nothing is read from the calls)
	property double callStartedAt: 0
	property int callDuration: 0
	Timer {
		interval: 1000
		repeat: true
		running: mainItem.inCall && mainItem.featTabTimer
		onTriggered: mainItem.callDuration = Math.floor((Date.now() - mainItem.callStartedAt) / 1000)
	}
	function createContact(name, address) {
		showTab(1)
		contactForm.show(name, UtilsCpp.getUsername(address))
	}
	function displayChatPage(contactAddress) {}
	function openChat(chat) {}
	function scheduleMeeting(subject, addresses) {}

	onCallCreated: numberBox.editText = ""

	// --- Palette ---
	readonly property color cBrand: DefaultStyle.main1_500_main
	readonly property color cText: DefaultStyle.main2_700
	readonly property color cMuted: DefaultStyle.main2_500_main
	readonly property color cLine: DefaultStyle.main2_200
	readonly property color cKey: DefaultStyle.grey_100
	readonly property color cGreen: DefaultStyle.success_500_main
	readonly property color cRed: DefaultStyle.danger_500_main
	// row under the mouse / highlighted row of our drop-down lists: light blue-grey with the normal dark text
	// (fixed colours, never the system palette: its "highlighted text" is white and vanished on the light row)
	readonly property color cPick: DefaultStyle.main2_200
	readonly property int pad: 8
	// "one blank line" between the blocks of the screen (about the height of a line of text); two lines = 2 * line
	readonly property int line: 16
	// keypad, buttons and the call card stop stretching at this width when the window is made wider
	readonly property int maxContentWidth: 420

	// --- Account / status ---
	AccountProxy {
		id: accountProxy
	}
	property var account: accountProxy.defaultAccount
	// "928_app" / "928_pc" / "928_cel" are the same extension 928 on different devices: only the extension is shown
	function ext(user) {
		return (user || "").replace(/_(app|pc|cel)$/i, "")
	}
	property string extension: account && account.core ? ext(UtilsCpp.getUsername(account.core.identityAddress)) : ""
	// client area of the site (rule of the user: clients never get the portal address directly); there, Ramais ›
	// Mais opções › Onde usar gives a new activation of this extension
	readonly property string portalLink: "https://www.abratel.com.br/area-do-cliente"
	// source code of this version (GPLv3): served by the portal, like the one of the Android app
	readonly property string sourceLink: "https://portal.abratel.com.br/app/abratel-phone-windows-codigo-fonte.tar.gz"
	// texts that come from the server: never "de novo" on the screen ("novamente")
	function fixText(t) {
		return String(t || "").replace(/\bde novo\b/g, "novamente").replace(/\bDe novo\b/g, "Novamente")
	}
	// --- The activation key of this computer was refused by the server (contacts URL 404 / reenviar 403). Only then a
	//     warning is shown (Contas, Contatos, Suporte), with "Ativar". Kept per key: a new activation clears it. ---
	property string currentKey: String(UtilsCpp.abratelSupportData(false).chave || "")
	readonly property bool keyInvalid: currentKey.length > 0 && recentStore.invalidKey === currentKey
	function markKeyInvalid(invalid) {
		currentKey = String(UtilsCpp.abratelSupportData(false).chave || "")
		if (invalid && currentKey.length > 0) {
			if (recentStore.invalidKey !== currentKey)
				console.info("[Abratel] a chave de ativação foi recusada pelo servidor")
			recentStore.invalidKey = currentKey
		} else if (!invalid && recentStore.invalidKey.length > 0) {
			recentStore.invalidKey = ""
		}
	}
	// "Ativar": the activation (paste the link from the e-mail / portal) inside Contas
	function openActivation() {
		accountsPanel.open()
		accountsPanel.startAdding()
	}
	// --- Local display names of the accounts (only on this computer): {identity: name} ---
	function accountKey(acc) {
		return acc && acc.core ? String(acc.core.identityAddress).toLowerCase().replace(/^.*<|>.*$/g, "") : ""
	}
	function customName(acc) {
		var names = {}
		try {
			names = JSON.parse(recentStore.accountNames || "{}") || {}
		} catch (e) {
		}
		var k = accountKey(acc)
		return k.length > 0 && names[k] ? String(names[k]) : ""
	}
	function setCustomName(acc, name) {
		var names = {}
		try {
			names = JSON.parse(recentStore.accountNames || "{}") || {}
		} catch (e) {
		}
		var k = accountKey(acc)
		if (k.length === 0)
			return
		name = String(name || "").trim()
		if (name.length > 0)
			names[k] = name.slice(0, 40)
		else
			delete names[k]
		recentStore.accountNames = JSON.stringify(names)
	}
	property int regState: account && account.core ? account.core.registrationState : LinphoneEnums.RegistrationState.None
	property bool registered: regState === LinphoneEnums.RegistrationState.Ok
	// --- 69: state of an account, one model for the indicator of the status line, the list of accounts under it and
	//     Contas. level: "ok" (green, check) / "wait" (yellow, clock: connecting or trying again) / "off" (red, cross:
	//     no network or registration refused); short = the two or three words next to the extension; reason = one
	//     sentence shown on the click. ---
	// users whose password the server refused (the SDK asked for a password: see authRefused, called by MainWindow)
	property var refusedUsers: []
	function authRefused(user, domain) {
		user = String(user || "").toLowerCase()
		var manual = false
		for (var i = 0; i < manualAccounts.length; ++i)
			if (String(manualAccounts[i].usuario || "").toLowerCase() === user)
				manual = true
		if (refusedUsers.indexOf(user) < 0)
			refusedUsers = refusedUsers.concat([user])
		console.info("[Abratel] registro: o servidor recusou a senha do ramal " + ext(user)
					 + (manual ? " (conta adicionada à mão: o app pede a senha)" : " (ramal da ativação: sem pedido de senha, o indicador avisa)"))
		// true = handled here (no password dialog: the user of an activated extension has no password to type)
		return !manual
	}
	function accountStatus(acc) {
		var core = acc && acc.core ? acc.core : null
		var st = core ? core.registrationState : LinphoneEnums.RegistrationState.None
		if (st === LinphoneEnums.RegistrationState.Ok)
			//: "Conectado" / "O ramal está conectado e pronto para ligar e receber chamadas."
			return { level: "ok", brief: qsTr("abratel_status_connected"), reason: qsTr("abratel_status_reason_ok") }
		var user = core ? String(UtilsCpp.getUsername(core.identityAddress) || "").toLowerCase() : ""
		var code = core && core.abratelRegCode ? core.abratelRegCode : 0
		var reachable = !core || core.abratelNetworkReachable !== false
		var trying = st === LinphoneEnums.RegistrationState.Progress || st === LinphoneEnums.RegistrationState.Refreshing
		// (the refusal remembered from the password request counts until a new attempt starts)
		var refused = !trying && refusedUsers.indexOf(user) >= 0
		if (st === LinphoneEnums.RegistrationState.Failed && !reachable || (!reachable && st !== LinphoneEnums.RegistrationState.Progress && st !== LinphoneEnums.RegistrationState.Refreshing))
			//: "Sem internet" / "Sem internet: confira o cabo ou o Wi-Fi deste computador."
			return { level: "off", brief: qsTr("abratel_status_no_internet"), reason: qsTr("abratel_status_reason_no_internet") }
		if (refused || (st === LinphoneEnums.RegistrationState.Failed && (code === 401 || code === 403 || code === 404 || code === 407)))
			//: "Senha recusada" / "Senha recusada — configure o ramal novamente."
			return { level: "off", refused: true, brief: qsTr("abratel_status_refused"), reason: qsTr("abratel_status_reason_refused") }
		if (st === LinphoneEnums.RegistrationState.Progress || st === LinphoneEnums.RegistrationState.Refreshing)
			//: "Conectando..." / "Conectando… aguarde alguns segundos."
			return { level: "wait", brief: qsTr("abratel_status_connecting"), reason: qsTr("abratel_status_reason_connecting") }
		if (st === LinphoneEnums.RegistrationState.Failed)
			//: "Sem conexão" / "O servidor recusou o registro (código %1)." / "O servidor não respondeu: confira a internet."
			return { level: "off", brief: qsTr("abratel_status_failed"),
					 reason: code > 0 ? qsTr("abratel_status_reason_rejected").arg(code) : qsTr("abratel_status_reason_no_answer") }
		// not registered yet (start, "Reconectar"): it is about to try
		if (core && core.registerEnabled !== false)
			return { level: "wait", brief: qsTr("abratel_status_connecting"), reason: qsTr("abratel_status_reason_connecting") }
		//: "Desconectado" / "O ramal está desconectado."
		return { level: "off", brief: qsTr("abratel_status_disconnected"), reason: qsTr("abratel_status_reason_disconnected") }
	}
	readonly property var status: accountStatus(account)
	property string regText: status.brief
	onStatusChanged: {
		var line = status.level + " | " + status.brief + " | " + status.reason
		if (line !== lastStatusLine) {
			lastStatusLine = line
			console.info("[Abratel] estado do ramal " + extension + ": " + (status.level === "ok" ? "verde" : status.level === "wait" ? "amarelo" : "vermelho")
						 + " (" + status.brief + ") — " + status.reason)
		}
	}
	property string lastStatusLine: ""

	// --- "Reconectar": unregister and register again (status line and Contas), with feedback on the status line ---
	property bool reconnecting: false
	property var reconnectAccount: null
	function reconnect(acc) {
		acc = acc || account
		if (!acc || !acc.core || reconnecting)
			return
		reconnecting = true
		reconnectAccount = acc
		// a new attempt: what the server said before does not count any more
		var again = String(UtilsCpp.getUsername(acc.core.identityAddress) || "").toLowerCase()
		if (refusedUsers.indexOf(again) >= 0)
			refusedUsers = refusedUsers.filter(function (u) { return u !== again })
		console.info("[Abratel] reconectar: cancela o registro e registra de novo")
		acc.core.lSetRegisterEnabled(false)
		reconnectStep.restart()
		//: "Reconectando o ramal..."
		say(qsTr("abratel_reconnecting"), false)
	}
	Timer {
		id: reconnectStep
		interval: 1500
		onTriggered: {
			if (mainItem.reconnectAccount && mainItem.reconnectAccount.core)
				mainItem.reconnectAccount.core.lSetRegisterEnabled(true)
			reconnectDone.restart()
		}
	}
	Timer {
		id: reconnectCheck
		property int ticks: 0
		interval: 1000
		repeat: true
		running: mainItem.reconnecting && !reconnectStep.running
		onRunningChanged: ticks = 0
		onTriggered: {
			// refused / failed again: the icon stops turning, the indicator already says why
			if (++ticks >= 4 && mainItem.regState === LinphoneEnums.RegistrationState.Failed) {
				mainItem.reconnecting = false
				reconnectDone.stop()
				console.info("[Abratel] reconectar: o registro falhou de novo (" + mainItem.status.brief + ")")
			}
		}
	}
	Timer {
		id: reconnectDone
		interval: 20000
		onTriggered: {
			mainItem.reconnecting = false
			if (!mainItem.registered)
				//: "Não conectou: confira a internet"
				mainItem.say(qsTr("abratel_reconnect_failed"), true)
		}
	}
	onRegisteredChanged: {
		if (registered && account && account.core) {
			// registered: the password is good again
			var okUser = String(UtilsCpp.getUsername(account.core.identityAddress) || "").toLowerCase()
			if (refusedUsers.indexOf(okUser) >= 0)
				refusedUsers = refusedUsers.filter(function (u) { return u !== okUser })
		}
		if (reconnecting && registered && !reconnectStep.running) {
			reconnecting = false
			reconnectDone.stop()
			console.info("[Abratel] reconectar: registrado de novo")
			//: "Ramal reconectado"
			say(qsTr("abratel_reconnected"), false)
		}
	}
	// the registration is never left off (this screen has no switch for it: only "Reconectar" turns it off, for 1.5 s)
	Timer {
		interval: 6000
		running: !mainItem.reconnecting && !!mainItem.account && !!mainItem.account.core && mainItem.account.core.registerEnabled === false
		onTriggered: if (!mainItem.reconnecting && mainItem.account && mainItem.account.core) mainItem.account.core.lSetRegisterEnabled(true)
	}

	// --- "Receber nova configuração por e-mail": the portal sends a new activation to the e-mail the company has
	//     registered (the app never sends an address). Without the support key: the portal link instead. ---
	property bool resendSending: false
	property string resendResult: ""
	property bool resendIsError: false
	property bool resendOfferPortal: false
	// the box that asked (Contatos / Suporte / Contas): the result shows only there
	property string resendContext: ""
	function requestNewConfig(context) {
		if (resendSending)
			return
		resendContext = context || ""
		var d = UtilsCpp.abratelSupportData(false)
		resendOfferPortal = false
		if (!d.chave || String(d.chave).length === 0) {
			//: "Esta ativação não tem a chave do suporte: renove a ativação pelo portal."
			resendResult = qsTr("abratel_resend_no_key")
			resendIsError = true
			resendOfferPortal = true
			return
		}
		var url = d.url && String(d.url).length > 0 ? String(d.url).replace(/\/app\/suporte\/?$/, "/app/reenviar") : "https://portal.abratel.com.br/app/reenviar"
		resendSending = true
		resendResult = ""
		console.info("[Abratel] nova configuração por e-mail: pedindo ao portal")
		var xhr = new XMLHttpRequest()
		xhr.onreadystatechange = function () {
			if (xhr.readyState !== XMLHttpRequest.DONE)
				return
			mainItem.resendSending = false
			var r = null
			try {
				r = JSON.parse(xhr.responseText)
			} catch (e) {
			}
			console.info("[Abratel] nova configuração por e-mail: HTTP " + xhr.status + (r && r.ok ? ", enviada" : ""))
			if (r && r.ok === true) {
				//: "Enviamos a nova configuração para %1 (e-mail cadastrado da empresa). Abra o e-mail neste computador e siga as instruções."
				mainItem.resendResult = qsTr("abratel_resend_sent").arg(String(r.email || ""))
				mainItem.resendIsError = false
				mainItem.markKeyInvalid(false)
			} else {
				mainItem.resendIsError = true
				// 403: the server does not know this key (this computer has to be activated again)
				var refused = xhr.status === 401 || xhr.status === 403
				if (refused)
					mainItem.markKeyInvalid(true)
				mainItem.resendResult = r && r.erro ? mainItem.fixText(r.erro)
										//: "Este aparelho precisa ser ativado novamente pelo portal."
										: refused ? qsTr("abratel_key_invalid")
										: qsTr("abratel_support_failed").arg(xhr.status > 0 ? "HTTP " + xhr.status : qsTr("abratel_support_no_network"))
				mainItem.resendOfferPortal = refused
			}
		}
		xhr.open("POST", url)
		xhr.setRequestHeader("Content-Type", "application/json")
		xhr.setRequestHeader("Accept", "application/json")
		xhr.send(JSON.stringify({ chave: d.chave, plataforma: "windows" }))
	}

	// --- Calls ---
	CallProxy {
		id: callsModel
		sourceModel: AppCpp.calls
		showCurrentCall: true
	}

	// --- Local data of the user (recent numbers, shortcuts, contacts): JSON texts in the app settings ---
	Settings {
		id: recentStore
		category: "abratel"
		property string recentNumbers: ""
		property string shortcuts: ""        // [{nome, numero, tipo: "ligar" | "dtmf", ativo}]
		property string builtinOff: ""       // built-in shortcuts turned off: "caixa,captura"
		property string ownContacts: ""      // [{nome, ramal, telefone, whatsapp, email}] added by the user
		property string hiddenContacts: ""   // ["ramal", ...] company contacts hidden by the user
		property string serverContacts: ""   // last list downloaded from the company (abratel_contacts_url)
		property string serverCompany: ""
		property string manualAccounts: ""   // accounts added by hand: [{nome, usuario, servidor, porta, transporte}]
		property string accountNames: ""     // 65: local display names of the accounts {identity: name}
		property string invalidKey: ""       // 65: activation key the server refused (warning in Contas)
		property string supportName: ""      // 65: name / e-mail of the last support request (filled in again)
		property string supportEmail: ""
		property string supportPhone: ""
		property bool pinHintSeen: false     // 68: the "pin to the taskbar" tip was shown (it shows once)
	}
	// 68: tip shown once, the first time the main screen opens: how to pin the app to the taskbar (Windows does not let
	// an app pin itself). It stays until closed; it does not come back.
	property bool pinHintVisible: false
	function closePinHint() {
		pinHintVisible = false
	}
	function parseList(text) {
		try {
			var v = JSON.parse(text)
			return Array.isArray(v) ? v : []
		} catch (e) {
			return []
		}
	}
	function say(text, isError) {
		mainItem.noticeIsError = isError === true
		mainItem.notice = text
		noticeTimer.restart()
	}

	// --- Accounts. The account that came from the activation link is the Abratel one: it is only ever shown as
	//     "Ramal N · Abratel" (no server, user or password). The accounts added by hand are the ones written in
	//     the local store (manualAccounts, matched by user@server): only those show their details. ---
	property var manualAccounts: parseList(recentStore.manualAccounts)
	function manualInfo(acc) {
		var id = acc && acc.core ? String(acc.core.identityAddress).toLowerCase() : ""
		if (id.length === 0)
			return null
		for (var i = 0; i < manualAccounts.length; ++i) {
			var m = manualAccounts[i]
			if (id.indexOf((m.usuario + "@" + m.servidor).toLowerCase()) >= 0)
				return m
		}
		return null
	}
	function accountLabel(acc) {
		var custom = customName(acc)
		if (custom.length > 0)
			return custom
		var m = manualInfo(acc)
		if (m)
			return m.nome.length > 0 ? m.nome : m.usuario
		//: "Ramal %1 · Abratel"
		return qsTr("abratel_account_abratel_label").arg(acc && acc.core ? ext(UtilsCpp.getUsername(acc.core.identityAddress)) : "")
	}
	function forgetManualAccount(info) {
		recentStore.manualAccounts = JSON.stringify(manualAccounts.filter(function (m) {
			return !(m.usuario === info.usuario && m.servidor === info.servidor)
		}))
	}

	// --- Shortcuts (speed dial), like MicroSIP: the user's own first, the two built-in ones last ---
	readonly property var builtinShortcuts: [
		//: "Caixa postal"
		{ fixo: "caixa", nome: qsTr("abratel_shortcut_voicemail"), numero: "*97", tipo: "ligar" },
		//: "Captura"
		{ fixo: "captura", nome: qsTr("abratel_shortcut_pickup"), numero: "*8", tipo: "ligar" }
	]
	property var userShortcuts: parseList(recentStore.shortcuts)
	property var builtinOff: recentStore.builtinOff.length > 0 ? recentStore.builtinOff.split(",") : []
	property var allShortcuts: {
		var list = []
		for (var i = 0; i < userShortcuts.length; ++i) {
			var u = userShortcuts[i] || {}
			list.push({ fixo: "", nome: String(u.nome || ""), numero: String(u.numero || ""),
						tipo: u.tipo === "dtmf" ? "dtmf" : "ligar", ativo: u.ativo !== false })
		}
		for (var j = 0; j < builtinShortcuts.length; ++j) {
			var b = builtinShortcuts[j]
			list.push({ fixo: b.fixo, nome: b.nome, numero: b.numero, tipo: b.tipo, ativo: builtinOff.indexOf(b.fixo) < 0 })
		}
		return list
	}
	property var activeShortcuts: allShortcuts.filter(function (x) { return x.ativo && x.nome.length > 0 && x.numero.length > 0 })
	property var dtmfShortcuts: activeShortcuts.filter(function (x) { return x.tipo === "dtmf" })
	// tones sent during the current call(s), shown on the call card ("Enviado: 12#")
	property string sentDigits: ""
	// number field of the call card that is open (transfer / new call): what is typed goes to it, not out as DTMF
	property var callInput: null
	function sendTones(call, digits) {
		// 65: in the 3-way call the tones go to every call of it (like a desk phone in conference)
		if (call && call.core && call.core.isConference && confCalls >= 2) {
			var sent = false
			var list = conferenceCalls()
			for (var i = 0; i < list.length; ++i) {
				if (list[i].core && list[i].core.dtmfSendable) {
					list[i].core.lSendDtmf(digits)
					sent = true
				}
			}
			if (sent)
				sentDigits = (sentDigits + digits).slice(-64)
			return sent
		}
		if (call && call.core && call.core.dtmfSendable) {
			call.core.lSendDtmf(digits)
			sentDigits = (sentDigits + digits).slice(-64)
			return true
		}
		return false
	}
	// --- 65: the 3-way call ("Juntar") has its own controls: keypad (tones to everyone), mute, hold (leave / come back
	//     to the conference: the others keep talking), hang up all. Each participant keeps its own row. ---
	property bool confHeld: false
	property bool confPad: true
	onConfCallsChanged: {
		if (confCalls < 2) {
			confHeld = false
			confPad = true
			confRecordWanted = false
			confRecordSync.stop()
		}
	}
	// --- 71: recording of the 3-way call. A call inside the conference has no recorder of its own (the SDK refuses
	//     it): the conference itself is recorded by its mixer, one file with every voice (ours and each participant),
	//     "dd-mm-aaaa_HHhMM_conferencia.wav" on the Gravações tab. It starts by the "Gravar" button of the conference,
	//     by itself with "Gravar todas as chamadas" and when a call that was being recorded is joined. Every call of
	//     the conference carries the state (so it survives whoever leaves first); who joins later gets it too. When the
	//     conference ends with one call still up, that call goes on being recorded (its own file). ---
	property bool confRecording: false     // the conference is being recorded (any of its calls says so)
	property bool confRecordWanted: false
	function setConferenceRecording(on) {
		confRecordWanted = on
		confRecordSync.stop()
		var n = 0
		for (var i = 0; i < callCards.length; ++i) {
			var c = callCards[i]
			if (!c.inConf || c.ended || !c.call || !c.call.core)
				continue
			if (on && (!c.recording || !c.confRecAsked)) {
				c.confRecAsked = true
				c.call.core.lStartRecording()
				n++
			} else if (!on) {
				c.call.core.lStopRecording()
				n++
			}
		}
		console.info("[Abratel] conferência: gravação " + (on ? "pedida" : "parada") + " (" + n + " chamada(s) avisada(s))")
		if (on) {
			confRecordSync.tries = 0
			confRecordSync.restart()
		}
	}
	// a card entered / left the conference
	function conferenceRecordCheck(card) {
		if (!card || card.ended || !card.call || !card.call.core)
			return
		if (card.inConf) {
			card.wasInConf = true
			var auto = SettingsCpp.automaticallyRecordCallsEnabled && !SettingsCpp.disableCallRecordings
			if (card.recording || confRecording || confRecordWanted || auto) {
				console.info("[Abratel] conferência: chamada entrou; a conferência " + (confRecording ? "já está sendo gravada" : "passa a ser gravada")
							 + " (chamada gravada=" + card.recording + ", gravar todas=" + auto + ")")
				confRecordWanted = true
				confRecordSync.tries = 0
				confRecordSync.restart()
			}
		} else if (card.wasInConf) {
			card.wasInConf = false
			card.confRecAsked = false
			if (card.recording) {
				// (the file of the conference was closed with it; this call goes on in a file of its own)
				console.info("[Abratel] conferência: terminou com esta chamada ainda em curso; a gravação segue nela")
				card.call.core.lStopRecording()
				card.keepRecording = true
			}
		}
	}
	Timer {
		id: confRecordSync
		property int tries: 0
		interval: 700
		repeat: true
		onTriggered: {
			if (!mainItem.confRecordWanted || mainItem.confCalls < 2 || ++tries > 12) {
				if (tries > 12 && mainItem.confRecordWanted && !mainItem.confRecording) {
					console.info("[Abratel] conferência: a gravação não começou")
					mainItem.confRecordWanted = false
				}
				stop()
				return
			}
			var missing = 0
			for (var i = 0; i < mainItem.callCards.length; ++i) {
				var c = mainItem.callCards[i]
				if (c.inConf && !c.ended && c.running && c.call && c.call.core && (!c.recording || !c.confRecAsked)) {
					c.confRecAsked = true
					c.call.core.lStartRecording()
					missing++
				}
			}
			if (missing === 0 && mainItem.confRecording)
				stop()
		}
	}
	function conferenceCalls() {
		var out = []
		for (var i = 0; i < callCards.length; ++i) {
			var c = callCards[i]
			if (c.inConf && !c.ended && c.call && c.call.core)
				out.push(c.call)
		}
		return out
	}
	function conferenceMuted() {
		var list = conferenceCalls()
		return list.length > 0 && list[0].core.microphoneMuted
	}
	function setConferenceMuted(muted) {
		var list = conferenceCalls()
		if (list.length > 0)
			list[0].core.lSetMicrophoneMuted(muted)
	}
	function setConferenceHeld(held) {
		var list = conferenceCalls()
		if (list.length === 0)
			return
		console.info("[Abratel] conferência: " + (held ? "em espera (sai da conferência)" : "volta para a conferência"))
		list[0].core.lSetPaused(held)
		confHeld = held
	}
	// two calls to the same number: "(1)", "(2)" after the name, so the rows can be told apart
	function sameNumberSuffix(card) {
		var same = 0, pos = 0
		for (var i = 0; i < callCards.length; ++i) {
			var c = callCards[i]
			if (c.ended || c.number !== card.number)
				continue
			same++
			if (c === card)
				pos = same
		}
		return same > 1 ? " (" + pos + ")" : ""
	}
	// --- 69: "Conferência" on the call card: asks for the number (or a contact: by name in the field, or picked on the
	//     Contatos / Histórico tabs), puts the call on hold and calls the second party. When it ANSWERS the calls are
	//     joined by themselves (the same local 3-way call of "Juntar"); busy / no answer / given up: the first call
	//     comes back by itself. "Nova chamada" + "Juntar" and "Transferir" stay as they were. ---
	property var confAsk: null      // card whose "Conferência" field is open (waiting for the number / contact)
	property var confFirst: null    // card of the first call while the second party is being called
	property var confSecond: null   // card of the call to the second party
	function startConference(card, number) {
		number = String(number || "").trim()
		if (number.length === 0 || !card || !card.call || !card.call.core || card.ended)
			return
		if (!mainItem.registered) {
			say(qsTr("abratel_dial_not_connected"), true)
			return
		}
		card.showConference = false
		confAsk = null
		confFirst = card
		confSecond = null
		console.info("[Abratel] conferência: a chamada em curso fica em espera e o app liga para o segundo participante")
		if (card.callState === LinphoneEnums.CallState.StreamsRunning)
			card.call.core.lSetPaused(true)
		rememberNumber(number)
		browsing = false
		UtilsCpp.createCall(number)
		dialedAt = Date.now()
		confGuard.restart()
	}
	function conferenceBack(why) {
		var first = confFirst
		confFirst = null
		confSecond = null
		confGuard.stop()
		console.info("[Abratel] conferência: " + why + ": volta para a primeira chamada")
		//: "Sem resposta: chamada retomada"
		say(qsTr("abratel_conference_not_answered"), true)
		resumeWhenHeld(first)
	}
	// called by the cards: a new card, a change of state, the end of a call
	function conferenceCheck(card) {
		if (!confFirst)
			return
		if (card === confFirst) {
			if (card.ended) {
				console.info("[Abratel] conferência: a primeira chamada terminou antes de o segundo participante atender (nada a juntar)")
				confFirst = null
				confSecond = null
				confGuard.stop()
			}
			return
		}
		if (!confSecond && !card.incoming && !card.ended && !card.held && !card.inConf)
			confSecond = card
		if (card !== confSecond)
			return
		if (card.ended) {
			conferenceBack("o segundo participante não atendeu (ocupado, sem resposta ou cancelado)")
		} else if (card.callState === LinphoneEnums.CallState.StreamsRunning) {
			console.info("[Abratel] conferência: o segundo participante atendeu: juntando as chamadas sozinho")
			confJoin.first = confFirst
			confJoin.tries = 0
			confFirst = null
			confSecond = null
			confGuard.stop()
			confJoin.restart()
		}
	}
	Timer {
		id: confJoin
		property var first: null
		property int tries: 0
		interval: 400
		repeat: true
		onTriggered: {
			// (the first call has to be really on hold before the two are joined)
			var settled = !first || first.ended || first.callState === LinphoneEnums.CallState.Paused
			if (!settled && ++tries < 30)
				return
			stop()
			if (first && first.ended) {
				console.info("[Abratel] conferência: a primeira chamada terminou; a segunda segue sozinha")
			} else {
				console.info("[Abratel] conferência: juntar " + mainItem.liveCalls + " chamadas (o segundo participante atendeu)")
				callsModel.lMergeAll()
				//: "Conferência iniciada"
				mainItem.say(qsTr("abratel_conference_started"), false)
			}
			first = null
		}
	}
	// A call on hold is only asked to come back when it is REALLY on hold (state Paused). Asked while the hold is still
	// on its way (Pausing - the second party answered "busy" at once, or the PBX is slow), the SDK keeps the request
	// and replays it at every later hold of that call: the calls then leave the hold by themselves.
	function resumeWhenHeld(card) {
		if (!card || card.ended)
			return
		if (confBack.running && confBack.card === card)
			return
		confBack.card = card
		confBack.tries = 0
		confBack.askedAt = -100
		confBack.restart()
	}
	Timer {
		id: confBack
		property var card: null
		property int tries: 0
		property int askedAt: -100
		interval: 300
		repeat: true
		onTriggered: {
			if (!card || card.ended || !card.call || !card.call.core || ++tries > 80) {
				stop()
				card = null
				return
			}
			var st = card.callState
			if (st === LinphoneEnums.CallState.Paused) {
				// (asked once; again only if nothing happened for 3 seconds)
				if (tries - askedAt >= 10) {
					askedAt = tries
					card.call.core.lSetPaused(false)
				}
			} else if (st === LinphoneEnums.CallState.StreamsRunning || st === LinphoneEnums.CallState.Resuming) {
				console.info("[Abratel] chamadas: a chamada que estava em espera voltou")
				stop()
				card = null
			}
		}
	}
	// the call to the second party never started (number refused before any call): the first one comes back
	Timer {
		id: confGuard
		interval: 6000
		onTriggered: if (mainItem.confFirst && !mainItem.confSecond) mainItem.conferenceBack("a chamada para o segundo participante não começou")
	}
	// --- Several calls: the cards register here (switch, hang up one, back to the first, merge) ---
	property var callCards: []
	property int liveCalls: 0      // calls not ended
	property int heldCalls: 0      // calls we put on hold
	property int confCalls: 0      // calls in our 3-way call
	function updateCalls() {
		var live = 0, held = 0, conf = 0, rec = false
		for (var i = 0; i < callCards.length; ++i) {
			var c = callCards[i]
			if (c.ended)
				continue
			live++
			if (c.held)
				held++
			if (c.inConf) {
				conf++
				if (c.recording)
					rec = true
			}
		}
		liveCalls = live
		heldCalls = held
		confCalls = conf
		confRecording = rec && conf >= 2
	}
	function registerCard(card, add) {
		if (!featMulticall)
			return
		var list = callCards.filter(function (c) { return c !== card })
		if (add)
			list.push(card)
		callCards = list
		updateCalls()
		if (add)
			conferenceCheck(card)
	}
	// the call the keyboard / shortcuts talk to: the one that is not on hold
	function activeCall() {
		for (var i = 0; i < callCards.length; ++i) {
			var c = callCards[i]
			if (c.running && !c.held && !c.ended)
				return c.call
		}
		return callsModel.currentCall
	}
	// "Retomar" on a call on hold: the other calls go on hold first, then this one comes back
	property var pendingResume: null
	property int pendingTries: 0
	function switchTo(card) {
		for (var i = 0; i < callCards.length; ++i) {
			var c = callCards[i]
			if (c !== card && c.running && !c.held && !c.ended && !c.inConf)
				c.call.core.lSetPaused(true)
		}
		pendingResume = card
		pendingTries = 0
		resumeTimer.restart()
	}
	Timer {
		id: resumeTimer
		interval: 250
		repeat: true
		onTriggered: {
			var card = mainItem.pendingResume
			if (!card || card.ended) {
				stop()
				return
			}
			var busy = false
			for (var i = 0; i < mainItem.callCards.length; ++i) {
				var c = mainItem.callCards[i]
				if (c !== card && !c.ended && !c.held && !c.incoming && !c.inConf && c.callState !== LinphoneEnums.CallState.PausedByRemote)
					busy = true
			}
			if (!busy || ++mainItem.pendingTries > 16) {
				stop()
				mainItem.pendingResume = null
				// (only when it is really on hold: see resumeWhenHeld)
				if (card.call && card.call.core && (card.held || card.call.core.paused))
					mainItem.resumeWhenHeld(card)
			}
		}
	}
	// the second call ended (cancelled, hung up): the first one, left on hold, comes back by itself
	Timer {
		id: leftoverTimer
		interval: 900
		onTriggered: {
			var alive = mainItem.callCards.filter(function (c) { return !c.ended })
			if (alive.length === 1 && alive[0].held && alive[0].call && alive[0].call.core) {
				console.info("[Abratel] chamadas: a outra terminou, a que estava em espera volta")
				mainItem.resumeWhenHeld(alive[0])
			}
		}
	}
	function hangupAll() {
		for (var i = 0; i < callCards.length; ++i)
			if (!callCards[i].ended && callCards[i].call && callCards[i].call.core)
				callCards[i].call.core.lTerminate()
	}
	// DTMF line of the call card: always the LAST digits that fit ("Enviado: …4567"), never an empty line
	FontMetrics {
		id: sentMetrics
		font.pixelSize: 11
		font.weight: 700
	}
	function fitSent(digits, width) {
		var full = qsTr("abratel_call_sent_digits").arg(digits)
		if (width <= 0 || sentMetrics.advanceWidth(full) <= width - 4)
			return full
		for (var i = 1; i < digits.length; ++i) {
			var t = qsTr("abratel_call_sent_digits").arg("…" + digits.slice(i))
			if (sentMetrics.advanceWidth(t) <= width - 4)
				return t
		}
		return qsTr("abratel_call_sent_digits").arg("…" + digits.slice(-1))
	}
	// quality bars of a call (0..4, -1 unknown) from the rating of the SDK, the losses, the jitter and the round trip
	function qualityBars(st) {
		if (!st || st.quality === undefined || st.quality < 0)
			return -1
		var q = st.quality
		var bars = q >= 4 ? 4 : q >= 3 ? 3 : q >= 2 ? 2 : q >= 1 ? 1 : 0
		var loss = Math.max(st.lossSent || 0, st.lossReceived || 0)
		if (loss > 10)
			bars = Math.min(bars, 1)
		else if (loss > 3)
			bars = Math.min(bars, 2)
		if ((st.jitter || 0) > 120 || (st.rtt || 0) > 600)
			bars = Math.min(bars, 2)
		return bars
	}
	function runShortcut(shortcut) {
		if (shortcut.tipo === "dtmf") {
			if (!sendTones(activeCall(), shortcut.numero))
				//: "Tons DTMF: só durante uma chamada"
				say(qsTr("abratel_shortcut_dtmf_needs_call"), true)
		} else {
			dial(shortcut.numero)
		}
	}
	function addShortcut(nome, numero) {
		var list = userShortcuts.slice()
		list.push({ nome: nome, numero: numero, tipo: "ligar", ativo: true })
		recentStore.shortcuts = JSON.stringify(list)
		//: "Atalho criado"
		say(qsTr("abratel_shortcut_created"), false)
	}

	// --- Contacts: the company list (downloaded, read-only) + the user's own; both kept in the local store ---
	function cleanContact(c) {
		if (!c)
			return null
		var nome = String(c.nome || "").trim()
		var ramal = String(c.ramal || "").trim()
		if (nome.length === 0 || ramal.length === 0)
			return null
		return { nome: nome, ramal: ramal, telefone: String(c.telefone || "").trim(),
				 whatsapp: String(c.whatsapp || "").trim(), email: String(c.email || "").trim() }
	}
	function cleanContacts(list) {
		var out = []
		for (var i = 0; i < list.length; ++i) {
			var c = cleanContact(list[i])
			if (c)
				out.push(c)
		}
		return out
	}
	property var serverContacts: cleanContacts(parseList(recentStore.serverContacts))
	property var ownContacts: cleanContacts(parseList(recentStore.ownContacts))
	property var hiddenRamais: parseList(recentStore.hiddenContacts)
	property bool showHidden: false
	property int hiddenCount: serverContacts.filter(function (c) { return hiddenRamais.indexOf(c.ramal) >= 0 }).length
	onHiddenCountChanged: if (hiddenCount === 0) showHidden = false
	property string contactFilter: tabs.currentIndex === 1 ? numberBox.editText.trim().toLowerCase() : ""
	property var contactList: {
		var out = []
		var f = contactFilter
		var sources = [ownContacts, serverContacts]
		for (var k = 0; k < 2; ++k) {
			for (var i = 0; i < sources[k].length; ++i) {
				var c = sources[k][i]
				var hidden = k === 1 && hiddenRamais.indexOf(c.ramal) >= 0
				if (hidden && !showHidden)
					continue
				if (f.length > 0 && c.nome.toLowerCase().indexOf(f) < 0 && c.ramal.toLowerCase().indexOf(f) < 0)
					continue
				out.push({ nome: c.nome, ramal: c.ramal, telefone: c.telefone, whatsapp: c.whatsapp, email: c.email,
						   proprio: k === 0, oculto: hidden })
			}
		}
		out.sort(function (a, b) { return a.nome.localeCompare(b.nome) })
		return out
	}
	// Name of a number: own contacts, company contacts and shortcuts, by extension or phone, ignoring the formatting,
	// the leading 0 and the country code 55 ("(11) 4000-0900" = "+551140000900" = "01140000900")
	function normNumber(number) {
		var s = ext(String(number || "")).replace(/[^0-9*#]/g, "").replace(/^0+/, "")
		if (s.length >= 12 && s.indexOf("55") === 0)
			s = s.substring(2).replace(/^0+/, "")
		return s
	}
	property var nameIndex: {
		var idx = {}
		var longs = []
		var add = function (number, nome) {
			var k = mainItem.normNumber(number)
			if (k.length === 0 || !nome)
				return
			if (!idx.hasOwnProperty(k))
				idx[k] = nome
			if (k.length >= 8)
				longs.push({ k: k, n: nome })
		}
		var sources = [ownContacts, serverContacts]
		for (var s = 0; s < 2; ++s)
			for (var i = 0; i < sources[s].length; ++i) {
				var c = sources[s][i]
				add(c.ramal, c.nome)
				add(c.telefone, c.nome)
				add(c.whatsapp, c.nome)
			}
		for (var j = 0; j < activeShortcuts.length; ++j)
			if (activeShortcuts[j].tipo === "ligar")
				add(activeShortcuts[j].numero, activeShortcuts[j].nome)
		return { idx: idx, longs: longs }
	}
	function contactName(number) {
		var k = normNumber(number)
		if (k.length === 0)
			return ""
		if (nameIndex.idx.hasOwnProperty(k))
			return nameIndex.idx[k]
		// a phone with or without the area code: the end of one is the other (at least 8 digits)
		if (k.length >= 8)
			for (var i = 0; i < nameIndex.longs.length; ++i) {
				var l = nameIndex.longs[i].k
				var a = l.length >= k.length ? l : k
				var b = l.length >= k.length ? k : l
				if (a.slice(-b.length) === b)
					return nameIndex.longs[i].n
			}
		return ""
	}
	// Letters typed in the number field: search the contacts (and shortcuts) by name
	function plain(text) {
		var t = String(text || "").toLowerCase()
		try {
			t = t.normalize("NFD").replace(/[\u0300-\u036f]/g, "")
		} catch (e) {
		}
		return t
	}
	readonly property bool dialIsSearch: tabs.currentIndex === 0 && /[A-Za-zÀ-ÿ]/.test(numberBox.editText) && numberBox.editText.indexOf("@") < 0
	// 71: suggestions while the number / name is typed on Discar. The call history answers first (it is in memory):
	// its rows come at once, newest first, one row per number. The contacts are searched at the same time and their
	// rows go BELOW the ones of the history (when the list of the company is being downloaded they arrive a moment
	// later and are added at the end: the rows already on the screen do not move). Who is in both appears once, on
	// the row of the history, with the name of the contact. Letters: the list covers the keypad (as before);
	// digits: the list takes the room under the green button, so the keypad and the button stay in use.
	readonly property bool dialIsNumber: tabs.currentIndex === 0 && !dialIsSearch && numberBox.editText.indexOf("@") < 0
										 && numberBox.editText.replace(/[^0-9*#]/g, "").length > 0
	readonly property bool dialSuggesting: dialIsSearch || dialIsNumber
	onDialSuggestingChanged: {
		if (!dialSuggesting)
			return
		rebuildHistoryItems()
		if (!contactsLoading && Date.now() - contactsFetchedAt > contactsTabSeconds * 1000)
			fetchContacts(false, "discagem")
	}
	// one entry per number of the call history (newest first), with how many times it appears
	property var historyItems: []
	function rebuildHistoryItems() {
		var out = [], seen = {}
		var n = Math.min(historyView.count, 300)
		for (var i = 0; i < n; ++i) {
			var e = historyView.model.getAt(i)
			if (!e || !e.core)
				continue
			var num = ext(String(UtilsCpp.getUsername(e.core.remoteAddress) || ""))
			if (num.length === 0)
				continue
			var k = normNumber(num)
			if (k.length === 0)
				k = num.toLowerCase()
			if (seen[k]) {
				seen[k].vezes++
				continue
			}
			var dn = String(e.core.displayName || "")
			var it = { numero: num, chave: k, apelido: dn.length > 0 && dn.indexOf("@") < 0 && ext(dn) !== num ? ext(dn) : "",
					   saida: e.core.isOutgoing === true, perdida: e.core.isMissed === true, vezes: 1 }
			seen[k] = it
			out.push(it)
		}
		historyItems = out
	}
	// what was really TYPED: the field completes a recent number by itself and leaves the completed end selected;
	// that end is not part of the search (typing "49" must show 4910 and 4911, not only the one the field picked)
	readonly property string dialTyped: {
		var t = numberBox.editText
		if (numberField.activeFocus && numberField.selectionStart > 0 && numberField.selectionStart < numberField.selectionEnd
				&& numberField.selectionEnd === numberField.text.length && numberField.text === t)
			return t.substring(0, numberField.selectionStart)
		return t
	}
	property var dialMatches: dialSuggesting ? dialSuggestions(dialTyped) : []
	function dialSuggestions(text) {
		var raw = String(text || "").trim()
		var letters = /[A-Za-zÀ-ÿ]/.test(raw)
		var q = plain(raw)
		var qd = raw.replace(/[^0-9*#]/g, "")
		var qn = qd.replace(/^0+/, "")
		if (letters ? q.length === 0 : qd.length === 0)
			return []
		var seen = {}
		var first = [], later = []
		// 1) history: newest first; with digits, the numbers that START with what was typed come before the others
		for (var i = 0; i < historyItems.length; ++i) {
			var h = historyItems[i]
			var nome = contactName(h.numero)
			if (nome.length === 0)
				nome = h.apelido
			var row = { nome: nome, numero: h.numero, origem: "historico", saida: h.saida, perdida: h.perdida }
			if (letters) {
				if (nome.length > 0 && plain(nome).indexOf(q) >= 0)
					first.push(row)
				else
					continue
			} else {
				var a = h.numero.indexOf(qd), b = qn.length > 0 ? h.chave.indexOf(qn) : -1
				if (a === 0 || b === 0)
					first.push(row)
				else if (a > 0 || b > 0)
					later.push(row)
				else
					continue
			}
			seen[h.chave] = true
		}
		var out = first.concat(later).slice(0, 12)
		// 2) contacts (own, of the company, shortcuts), by name; who is already above (same number) is not repeated
		var found = []
		var mark = {}
		var push = function (nome, numero) {
			nome = String(nome || "")
			numero = String(numero || "")
			if (nome.length === 0 || numero.length === 0)
				return
			var k = mainItem.normNumber(numero)
			if (k.length === 0)
				k = numero.toLowerCase()
			if (seen[k] || mark[nome + "|" + k])
				return
			if (letters) {
				if (mainItem.plain(nome).indexOf(q) < 0)
					return
			} else if (numero.replace(/[^0-9*#]/g, "").indexOf(qd) < 0 && (qn.length === 0 || k.indexOf(qn) < 0))
				return
			mark[nome + "|" + k] = true
			found.push({ nome: nome, numero: numero, origem: "agenda", saida: false, perdida: false })
		}
		var both = function (c) {
			push(c.nome, c.ramal)
			// (with digits, the phone of the contact is searched too; it is dialled without the punctuation)
			if (!letters && c.telefone)
				push(c.nome, String(c.telefone).replace(/[^0-9*#+]/g, ""))
		}
		for (var j = 0; j < ownContacts.length; ++j)
			both(ownContacts[j])
		for (var m = 0; m < serverContacts.length; ++m)
			if (hiddenRamais.indexOf(serverContacts[m].ramal) < 0)
				both(serverContacts[m])
		for (var s2 = 0; s2 < activeShortcuts.length; ++s2)
			if (activeShortcuts[s2].tipo === "ligar")
				push(activeShortcuts[s2].nome, activeShortcuts[s2].numero)
		found.sort(function (x, y) { return x.nome.localeCompare(y.nome) })
		return out.concat(found).slice(0, 50)
	}
	// The list on the screen. While the text typed is the same, the rows already shown stay where they are: a contact
	// that arrives later (the list of the company finished downloading) is ADDED AT THE END, a history row only gets
	// the name of the contact, and nothing jumps under the mouse. Another text typed: the list is made again.
	ListModel { id: suggestModel }
	property string suggestQuery: ""
	onDialMatchesChanged: {
		var list = dialMatches
		var q = dialTyped.trim()
		var key = function (r) { return r.origem + "|" + r.numero + (r.origem === "agenda" ? "|" + r.nome : "") }
		if (q !== suggestQuery || suggestModel.count === 0) {
			suggestModel.clear()
			for (var a = 0; a < list.length; ++a)
				suggestModel.append(list[a])
			if (list.length > 0) {
				var nh = list.filter(function (x) { return x.origem === "historico" }).length
				console.info("[Abratel] sugestões ao discar: " + nh + " do histórico, " + (list.length - nh) + " dos contatos"
							 + (contactsLoading ? " (lista da empresa ainda carregando)" : ""))
			}
		} else {
			var wanted = {}
			for (var i = 0; i < list.length; ++i)
				wanted[key(list[i])] = list[i]
			var have = {}
			for (var j = suggestModel.count - 1; j >= 0; --j) {
				var r = suggestModel.get(j)
				var k = key(r)
				if (!wanted[k])
					suggestModel.remove(j)
				else {
					have[k] = true
					if (r.nome !== wanted[k].nome)
						suggestModel.setProperty(j, "nome", wanted[k].nome)
				}
			}
			var added = 0
			for (var n = 0; n < list.length; ++n) {
				if (have[key(list[n])])
					continue
				added++
				if (list[n].origem === "historico") {
					var pos = 0
					while (pos < suggestModel.count && suggestModel.get(pos).origem === "historico")
						pos++
					suggestModel.insert(pos, list[n])
				} else
					suggestModel.append(list[n])
			}
			if (added > 0)
				console.info("[Abratel] sugestões ao discar: mais " + added + " linha(s) no fim da lista (contatos que chegaram depois)")
		}
		suggestQuery = q
	}
	// contacts (own, of the company, shortcuts) whose name has the text typed
	function matchContacts(text) {
		var q = plain(String(text || "").trim())
		if (q.length === 0)
			return []
		var out = []
		var seen = {}
		var push = function (nome, numero) {
			if (!nome || !numero || seen[nome + "|" + numero] || mainItem.plain(nome).indexOf(q) < 0)
				return
			seen[nome + "|" + numero] = true
			out.push({ nome: nome, numero: numero })
		}
		for (var i = 0; i < ownContacts.length; ++i)
			push(ownContacts[i].nome, ownContacts[i].ramal)
		for (var j = 0; j < serverContacts.length; ++j)
			if (hiddenRamais.indexOf(serverContacts[j].ramal) < 0)
				push(serverContacts[j].nome, serverContacts[j].ramal)
		for (var k = 0; k < activeShortcuts.length; ++k)
			if (activeShortcuts[k].tipo === "ligar")
				push(activeShortcuts[k].nome, activeShortcuts[k].numero)
		out.sort(function (a, b) { return a.nome.localeCompare(b.nome) })
		return out.slice(0, 50)
	}
	// click sound of the dial keys (Settings > "Som das teclas"); during a call the tones already sound
	function keyBeep(ch) {
		if (SettingsCpp.keySound && !inCall && ch && ch.length === 1 && "0123456789*#".indexOf(ch) >= 0)
			UtilsCpp.playDtmf(ch)
	}
	function setContactHidden(ramal, hide) {
		var list = hiddenRamais.filter(function (r) { return r !== ramal })
		if (hide)
			list.push(ramal)
		recentStore.hiddenContacts = JSON.stringify(list)
	}
	function saveOwnContact(contact) {
		var list = ownContacts.filter(function (c) { return c.ramal !== contact.ramal })
		list.push(contact)
		recentStore.ownContacts = JSON.stringify(list)
	}
	// --- Export / import of the user's own contacts: CSV (Excel, ";") or vCard ---
	function csvField(v) {
		v = String(v || "")
		return /[;",\n]/.test(v) ? '"' + v.replace(/"/g, '""') + '"' : v
	}
	function exportContacts(url, vcard) {
		var text = ""
		if (vcard) {
			for (var i = 0; i < ownContacts.length; ++i) {
				var c = ownContacts[i]
				text += "BEGIN:VCARD\r\nVERSION:3.0\r\nFN:" + c.nome + "\r\nN:" + c.nome + ";;;;\r\nX-ABRATEL-RAMAL:" + c.ramal
						+ "\r\nTEL;TYPE=WORK:" + c.ramal + (c.telefone ? "\r\nTEL;TYPE=CELL:" + c.telefone : "")
						+ (c.whatsapp ? "\r\nX-ABRATEL-WHATSAPP:" + c.whatsapp : "") + (c.email ? "\r\nEMAIL:" + c.email : "") + "\r\nEND:VCARD\r\n"
			}
		} else {
			text = "\uFEFFnome;ramal;telefone;whatsapp;email\r\n"
			for (var j = 0; j < ownContacts.length; ++j) {
				var d = ownContacts[j]
				text += [d.nome, d.ramal, d.telefone, d.whatsapp, d.email].map(csvField).join(";") + "\r\n"
			}
		}
		if (UtilsCpp.abratelWriteTextFile(url, text))
			//: "%1 contato(s) exportado(s)"
			say(qsTr("abratel_contacts_exported").arg(ownContacts.length), false)
		else
			//: "Não foi possível salvar o arquivo"
			say(qsTr("abratel_contacts_export_failed"), true)
	}
	function parseCsvLine(line, sep) {
		var out = [], cur = "", quoted = false
		for (var i = 0; i < line.length; ++i) {
			var ch = line.charAt(i)
			if (quoted) {
				if (ch === '"' && line.charAt(i + 1) === '"') { cur += '"'; ++i }
				else if (ch === '"') quoted = false
				else cur += ch
			} else if (ch === '"') quoted = true
			else if (ch === sep) { out.push(cur); cur = "" }
			else cur += ch
		}
		out.push(cur)
		return out
	}
	function importContacts(url) {
		var text = String(UtilsCpp.abratelReadTextFile(url) || "").replace(/^\uFEFF/, "")
		var found = []
		if (/BEGIN:VCARD/i.test(text)) {
			var cards = text.split(/BEGIN:VCARD/i)
			for (var i = 1; i < cards.length; ++i) {
				var lines = cards[i].replace(/\r\n[ \t]/g, "").split(/\r?\n/)
				var c = { nome: "", ramal: "", telefone: "", whatsapp: "", email: "" }
				var tels = []
				for (var k = 0; k < lines.length; ++k) {
					var l = lines[k]
					var p = l.indexOf(":")
					if (p < 0)
						continue
					var key = l.substring(0, p).toUpperCase()
					var val = l.substring(p + 1).trim()
					if (key === "FN") c.nome = val
					else if (key === "X-ABRATEL-RAMAL") c.ramal = val
					else if (key === "X-ABRATEL-WHATSAPP") c.whatsapp = val
					else if (key.indexOf("EMAIL") === 0 && !c.email) c.email = val
					else if (key.indexOf("TEL") === 0) tels.push(val)
				}
				if (!c.ramal && tels.length > 0) c.ramal = tels.shift()
				else if (tels.length > 0 && tels[0] === c.ramal) tels.shift()
				if (tels.length > 0) c.telefone = tels[0]
				found.push(c)
			}
		} else {
			var rows = text.split(/\r?\n/).filter(function (r) { return r.trim().length > 0 })
			if (rows.length > 0) {
				var sep = rows[0].split(";").length >= rows[0].split(",").length ? ";" : ","
				var head = parseCsvLine(rows[0], sep).map(function (h) { return mainItem.plain(h).trim() })
				var col = function (names, def) {
					for (var n = 0; n < names.length; ++n) { var x = head.indexOf(names[n]); if (x >= 0) return x }
					return def
				}
				var hasHead = head.indexOf("nome") >= 0 || head.indexOf("name") >= 0
				var iN = col(["nome", "name"], 0), iR = col(["ramal", "extension", "numero", "number"], 1)
				var iT = col(["telefone", "phone"], 2), iW = col(["whatsapp"], 3), iE = col(["email", "e-mail"], 4)
				for (var r = hasHead ? 1 : 0; r < rows.length; ++r) {
					var f = parseCsvLine(rows[r], sep)
					found.push({ nome: f[iN] || "", ramal: f[iR] || "", telefone: f[iT] || "", whatsapp: f[iW] || "", email: f[iE] || "" })
				}
			}
		}
		var list = ownContacts.slice()
		var added = 0
		for (var a = 0; a < found.length; ++a) {
			var cc = cleanContact(found[a])
			if (!cc)
				continue
			list = list.filter(function (o) { return o.ramal !== cc.ramal })
			list.push(cc)
			added++
		}
		recentStore.ownContacts = JSON.stringify(list)
		//: "%1 contato(s) importado(s)"
		say(qsTr("abratel_contacts_imported").arg(added), added === 0)
	}
	FileDialog {
		id: exportDialog
		fileMode: FileDialog.SaveFile
		defaultSuffix: "csv"
		nameFilters: ["CSV (*.csv)", "vCard (*.vcf)"]
		onAccepted: mainItem.exportContacts(selectedFile, String(selectedFile).toLowerCase().slice(-4) === ".vcf")
	}
	FileDialog {
		id: importDialog
		fileMode: FileDialog.OpenFile
		nameFilters: ["CSV / vCard (*.csv *.vcf *.txt)"]
		onAccepted: mainItem.importContacts(selectedFile)
	}
	function removeOwnContact(ramal) {
		recentStore.ownContacts = JSON.stringify(ownContacts.filter(function (c) { return c.ramal !== ramal }))
	}
	// Company contacts: GET on the URL that came with the activation ([ui] abratel_contacts_url):
	//   - at each start and when the URL arrives;
	//   - every 30 minutes while the app is open (the list may carry "atualizar_seg": N to ask for another interval);
	//   - when the Contatos tab is opened and the last download is older than 5 minutes;
	//   - on "Atualizar".
	// A good download replaces the whole company list (new extensions appear, removed ones go away). What the user
	// did is kept apart and is never touched by it: hidden contacts (hiddenContacts, by extension), shortcuts
	// (copies of name + number) and the user's own contacts. No URL or a failed download: the last good list stays
	// and nothing is shown (only the manual "Atualizar" tells the result).
	property bool contactsLoading: false
	// "missing": the activation has no contacts URL (old provisioning); "notfound": the server answered 404
	property string contactsStatus: ""
	readonly property bool contactsNotConfigured: contactsStatus === "missing" || contactsStatus === "notfound"
	property double contactsFetchedAt: 0      // last download attempt that ended (ms), good or not
	property int contactsRefreshSeconds: 1800
	readonly property int contactsTabSeconds: Math.min(300, Math.floor(contactsRefreshSeconds / 2))
	Timer {
		interval: mainItem.contactsRefreshSeconds * 1000
		repeat: true
		running: true
		onTriggered: mainItem.fetchContacts(false, "periódico")
	}
	function fetchContacts(manual, why) {
		var url = String(SettingsCpp.abratelContactsUrl || "").trim()
		if (url.toLowerCase().indexOf("https://") !== 0 && url.toLowerCase().indexOf("http://") !== 0) {
			if (contactsStatus !== "missing")
				console.info("[Abratel] contatos da empresa: a ativação não tem abratel_contacts_url (lista não configurada)")
			contactsStatus = "missing"
			if (manual)
				//: "Sem lista de contatos da empresa"
				say(qsTr("abratel_contacts_no_source"), true)
			return
		}
		if (contactsLoading)
			return
		contactsLoading = true
		var xhr = new XMLHttpRequest()
		xhr.onreadystatechange = function () {
			if (xhr.readyState !== XMLHttpRequest.DONE)
				return
			mainItem.contactsLoading = false
			mainItem.contactsFetchedAt = Date.now()
			var ok = false
			if (xhr.status === 404) {
				mainItem.contactsStatus = "notfound"
				mainItem.markKeyInvalid(true)
			}
			if (xhr.status === 200) {
				try {
					var data = JSON.parse(xhr.responseText)
					if (data && Array.isArray(data.contatos)) {
						// (written only when something changed: the list on the screen is not rebuilt for nothing)
						var text = JSON.stringify(mainItem.cleanContacts(data.contatos))
						if (text !== recentStore.serverContacts)
							recentStore.serverContacts = text
						if (String(data.empresa || "") !== recentStore.serverCompany)
							recentStore.serverCompany = String(data.empresa || "")
						var every = parseInt(data.atualizar_seg)
						mainItem.contactsRefreshSeconds = every >= 30 && every <= 86400 ? every : 1800
						ok = true
						mainItem.contactsStatus = "ok"
						mainItem.markKeyInvalid(false)
					}
				} catch (e) {
				}
			}
			console.info("[Abratel] contatos da empresa (" + (why || (manual ? "Atualizar" : "início")) + "):",
						 ok ? mainItem.serverContacts.length + " contato(s)" : "falhou, HTTP " + xhr.status + ", fica a lista anterior")
			if (manual) {
				if (ok)
					//: "Contatos atualizados"
					mainItem.say(qsTr("abratel_contacts_updated"), false)
				else
					//: "Não foi possível atualizar os contatos"
					mainItem.say(qsTr("abratel_contacts_update_failed"), true)
			}
		}
		xhr.open("GET", url)
		xhr.setRequestHeader("Accept", "application/json")
		xhr.setRequestHeader("Cache-Control", "no-cache")
		xhr.send()
	}
	Connections {
		target: SettingsCpp
		function onAbratelContactsUrlChanged() { mainItem.fetchContacts(false, "endereço novo") }
	}
	// (right after the activation the URL may reach the settings a moment after this screen opens)
	Timer {
		interval: 8000
		running: true
		onTriggered: if (mainItem.serverContacts.length === 0) mainItem.fetchContacts(false, "início, 2ª tentativa")
	}

	// --- Keyboard: typing anywhere goes to the number field (digits, * # +, Backspace, Enter = call);
	//     during a call the digits are sent as DTMF. Text fields keep their own typing. ---
	function grabFocus() {
		if (callPanel.visible && callInput)
			callInput.forceActiveFocus()
		else if (callPanel.visible)
			callPanel.forceActiveFocus()
		else if (accountsPanel.visible)
			accountsPanel.forceActiveFocus()
		else if (shortcutsPanel.visible)
			shortcutsPanel.forceActiveFocus()
		else if (aboutPanel.visible)
			aboutPanel.forceActiveFocus()
		else if (supportPanel.visible)
			return
		else if (tabs.currentIndex === 0)
			numberField.forceActiveFocus()
		else if (!mainItem.activeFocus)
			mainItem.forceActiveFocus()
	}
	Keys.onPressed: (event) => {
		if (event.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier))
			return
		var t = event.text
		// 65: Esc closes the panel that covers the tabs (Contas, Atalhos, Sobre, Suporte)
		if (event.key === Qt.Key_Escape && panelOpen && !callPanel.visible) {
			closePanels()
			grabFocus()
			event.accepted = true
			return
		}
		if (callPanel.visible) {
			if (t.length !== 1 || "0123456789*#+".indexOf(t) < 0)
				return
			if (callInput) {
				// the transfer / new call field is open: the digit is for it, wherever the focus went
				callInput.forceActiveFocus()
				callInput.insert(callInput.cursorPosition, t)
				event.accepted = true
			} else if (t !== "+" && sendTones(mainItem.activeCall(), t)) {
				event.accepted = true
			}
			return
		}
		if (panelOpen)
			return
		// (on the Contatos tab the field is the search; on Discar letters search the contacts by name)
		if (t.length === 1 && ("0123456789*#+".indexOf(t) >= 0 || (tabs.currentIndex <= 1 && t >= " "))) {
			numberBox.editText = numberBox.editText + t
			keyBeep(t)
			event.accepted = true
		} else if (event.key === Qt.Key_Backspace) {
			numberBox.editText = numberBox.editText.slice(0, -1)
			event.accepted = true
		} else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
			mainItem.callOrRedial()
			event.accepted = true
		}
	}
	Connections {
		target: mainItem.Window.window
		function onActiveChanged() {
			if (mainItem.Window.window.active)
				mainItem.grabFocus()
		}
	}
	MouseArea {
		// a click on an empty part of the window keeps the typing in the number field
		anchors.fill: parent
		onPressed: (mouse) => {
			mainItem.grabFocus()
			mouse.accepted = false
		}
	}

	// --- Window size. The user can resize the window and the size is remembered (MainWindow keeps it). The content
	//     only sets the MINIMUM height: what the current screen needs (keypad + shortcuts + selectors; during a call,
	//     the call card with its keypad and buttons). If the window is smaller than that it grows: for good on the
	//     idle screen (a new shortcut, the first start), only for the duration of the call when it is the call card
	//     that does not fit - the user's height comes back when the call ends. ---
	readonly property int idleHeight: Math.max(440, 8 + 36 + line + 30 + line + dialColumn.implicitHeight + pad + 24)
	// (65: never taller than the screen: the window used to stay taller than the screen after some calls, with the
	//  status line and the buttons of the panels out of reach)
	readonly property int screenRoom: Math.max(440, (Screen.desktopAvailableHeight > 0 ? Screen.desktopAvailableHeight : 1000) - 48)
	readonly property int wantedHeight: Math.min(screenRoom, Math.max(idleHeight,
												 inCall ? Math.min(760, 30 + Math.ceil(callsView.contentHeight) + 2 * pad + 24) : 0))
	function applyHeight() {
		var w = mainItem.Window.window
		if (!w)
			return
		if (!inCall && w.heightBeforeCall > 0) {
			// the call is over: back to the height the user had
			var back = Math.max(idleHeight, w.heightBeforeCall)
			w.minimumHeight = idleHeight
			w.height = back
			w.heightBeforeCall = 0
			return
		}
		if (w.height < wantedHeight) {
			// (65: always remembered, also when the window was smaller than the idle screen: it used to stay tall)
			if (inCall && w.heightBeforeCall === 0)
				w.heightBeforeCall = Math.max(idleHeight, Math.min(w.height, screenRoom))
			w.height = wantedHeight
		}
		if (!inCall && w.height > screenRoom)
			w.height = Math.max(idleHeight, screenRoom)
		w.minimumHeight = wantedHeight
	}
	onWantedHeightChanged: applyHeight()
	// 68: the window is never narrower than the four tab labels need (see tabs.neededWidth)
	function applyMinWidth() {
		var w = mainItem.Window.window
		if (!w || !tabs || !(tabs.neededWidth > 0))
			return
		var wanted = Math.max(210, Math.min(360, tabs.neededWidth))
		if (w.minimumWidth !== wanted) {
			w.minimumWidth = wanted
			console.info("[Abratel] janela: largura mínima " + wanted + " (as quatro abas cabem com fonte " + tabs.tabMinFont + ")")
		}
		// 70: the very first time (new installation, no size saved yet) the window opens 10% wider than the minimum;
		// from then on the size is the one the user leaves
		if (w.firstWidthPending === true) {
			w.firstWidthPending = false
			var first = Math.min(w.maximumWidth, Math.round(wanted * 1.1))
			console.info("[Abratel] janela: primeira abertura, largura " + first + " (10% acima da mínima " + wanted + ")")
			w.width = first
		} else if (w.width < wanted)
			w.width = wanted
	}
	Component.onCompleted: {
		// "Não perturbe" left the screen: never leave it stuck on from an older version
		if (SettingsCpp.dnd)
			SettingsCpp.dnd = false
		numberBox.currentIndex = -1
		numberBox.editText = ""
		applyHeight()
		grabFocus()
		fetchContacts(false)
	}
	property var recentList: recentStore.recentNumbers.length > 0 ? recentStore.recentNumbers.split("\n") : []
	function rememberNumber(number) {
		var list = recentList.filter(function (n) { return n !== number })
		list.unshift(number)
		recentStore.recentNumbers = list.slice(0, 10).join("\n")
	}
	// short message shown for a few seconds on the status line
	property string notice: ""
	property bool noticeIsError: true
	Timer {
		id: noticeTimer
		interval: 5000
		onTriggered: mainItem.notice = ""
	}
	// Green button / Enter on the Discar tab. With a number in the field it calls. With the field EMPTY the first
	// press only brings the last dialled number back to the field; the second press (now with a number) calls it.
	property double redialFilledAt: 0
	property double dialedAt: 0
	function callOrRedial() {
		var typed = numberBox.editText.trim()
		if (dialIsSearch) {
			// letters: Enter calls the first contact found
			if (dialMatches.length > 0)
				dial(dialMatches[0].numero)
			else
				//: "Nenhum contato encontrado"
				say(qsTr("abratel_dial_no_contact_found"), true)
			return
		}
		if (typed.length > 0) {
			// (one Enter may arrive twice, from the field and from the combo: the press that filled never also calls)
			if (Date.now() - redialFilledAt < 60)
				return
			dial(typed)
			return
		}
		if (tabs.currentIndex !== 0 || panelOpen || callPanel.visible)
			return
		// (...and the press that called never also brings the number back to the field it has just emptied)
		if (Date.now() - dialedAt < 60)
			return
		if (recentList.length > 0 && recentList[0].length > 0) {
			redialFilledAt = Date.now()
			numberBox.editText = recentList[0]
			numberField.cursorPosition = numberField.text.length
		} else {
			//: "Nenhum número discado ainda"
			say(qsTr("abratel_dial_no_last_number"), false)
		}
	}
	function dial(number) {
		number = (number || "").trim()
		if (number.length === 0)
			return
		if (/[A-Za-zÀ-ÿ]/.test(number) && number.indexOf("@") < 0)
			return
		if (!mainItem.registered) {
			//: "Ramal não conectado: não dá para ligar agora"
			say(qsTr("abratel_dial_not_connected"), true)
			return
		}
		// 69: "Conferência" is waiting for its second party: the contact / number picked on a tab is that party
		if (confAsk && !confAsk.ended && confAsk.showConference) {
			numberBox.editText = ""
			startConference(confAsk, number)
			return
		}
		rememberNumber(number)
		browsing = false
		UtilsCpp.createCall(number)
		numberBox.editText = ""
		dialedAt = Date.now()
	}
	// History: conversation time ("2:14", "1:02:05") or, when nobody talked, what happened
	function formatDuration(seconds) {
		var t = Math.max(0, Math.floor(seconds || 0))
		var h = Math.floor(t / 3600)
		var m = Math.floor((t % 3600) / 60)
		var sec = t % 60
		var two = function (n) { return (n < 10 ? "0" : "") + n }
		return h > 0 ? h + ":" + two(m) + ":" + two(sec) : m + ":" + two(sec)
	}
	function historyOutcome(entry) {
		if (!entry || !entry.core)
			return ""
		var st = entry.core.status
		if (st === LinphoneEnums.CallStatus.Success)
			return formatDuration(entry.core.duration)
		if (st === LinphoneEnums.CallStatus.AcceptedElsewhere || st === LinphoneEnums.CallStatus.DeclinedElsewhere)
			//: "Outro aparelho"
			return qsTr("abratel_history_elsewhere")
		if (!entry.core.isOutgoing)
			//: "Perdida" / "Recusada"
			return st === LinphoneEnums.CallStatus.Declined ? qsTr("abratel_history_declined") : qsTr("abratel_history_missed")
		if (st === LinphoneEnums.CallStatus.Aborted || st === LinphoneEnums.CallStatus.EarlyAborted)
			//: "Cancelada"
			return qsTr("abratel_history_cancelled")
		//: "Não atendida"
		return qsTr("abratel_history_not_answered")
	}
	function callStateText(call) {
		if (!call || !call.core)
			return ""
		var s = call.core.state
		if (s === LinphoneEnums.CallState.IncomingReceived || s === LinphoneEnums.CallState.PushIncomingReceived)
			//: "Chamada recebida"
			return qsTr("abratel_call_incoming")
		if (s === LinphoneEnums.CallState.OutgoingInit || s === LinphoneEnums.CallState.OutgoingProgress)
			//: "Chamando..."
			return qsTr("abratel_call_calling")
		if (s === LinphoneEnums.CallState.OutgoingRinging || s === LinphoneEnums.CallState.OutgoingEarlyMedia)
			//: "Tocando..."
			return qsTr("abratel_call_ringing")
		if (s === LinphoneEnums.CallState.Paused || s === LinphoneEnums.CallState.Pausing || call.core.paused)
			//: "Em espera"
			return qsTr("abratel_call_on_hold")
		if (s === LinphoneEnums.CallState.PausedByRemote)
			//: "Em espera pelo outro lado"
			return qsTr("abratel_call_held_by_remote")
		if (s === LinphoneEnums.CallState.End || s === LinphoneEnums.CallState.Released || s === LinphoneEnums.CallState.Error)
			//: "Chamada encerrada"
			return qsTr("abratel_call_ended")
		return UtilsCpp.formatElapsedTime(call.core.duration)
	}

	// --- Small building blocks ---
	// 69: menus and tips keep the look of the style, with the colours of the theme of the app. The palette is set on
	// each of them: a popup that is not open does not follow the palette of the window when the theme changes.
	component ThemedMenu: Control.Menu {
		palette.window: DefaultStyle.grey_0
		palette.windowText: DefaultStyle.main2_700
		palette.base: DefaultStyle.grey_0
		palette.text: DefaultStyle.main2_700
		palette.button: DefaultStyle.grey_100
		palette.buttonText: DefaultStyle.main2_700
		palette.highlight: DefaultStyle.main1_500_main
		palette.highlightedText: DefaultStyle.grey_0
		palette.toolTipBase: DefaultStyle.main2_200
		palette.toolTipText: DefaultStyle.main2_700
		palette.light: DefaultStyle.main2_100
		palette.midlight: DefaultStyle.main2_200
		palette.mid: DefaultStyle.main2_300
		palette.dark: DefaultStyle.main2_400
		palette.shadow: DefaultStyle.grey_1000
	}
	component ThemedTip: Control.ToolTip {
		palette.window: DefaultStyle.grey_0
		palette.windowText: DefaultStyle.main2_700
		palette.base: DefaultStyle.grey_0
		palette.text: DefaultStyle.main2_700
		palette.button: DefaultStyle.grey_100
		palette.buttonText: DefaultStyle.main2_700
		palette.highlight: DefaultStyle.main1_500_main
		palette.highlightedText: DefaultStyle.grey_0
		palette.toolTipBase: DefaultStyle.main2_200
		palette.toolTipText: DefaultStyle.main2_700
		palette.light: DefaultStyle.main2_100
		palette.midlight: DefaultStyle.main2_200
		palette.mid: DefaultStyle.main2_300
		palette.dark: DefaultStyle.main2_400
		palette.shadow: DefaultStyle.grey_1000
	}
	component PadKey: Rectangle {
		id: key
		property string label
		property string letters: ""
		signal clicked
		signal longPressed
		implicitWidth: 44
		implicitHeight: 36
		radius: 6
		color: keyArea.pressed ? DefaultStyle.hover(DefaultStyle.grey_100, 1.12) : keyArea.containsMouse ? DefaultStyle.hover(DefaultStyle.grey_100, 1.05) : DefaultStyle.grey_100
		border.width: activeFocus ? 2 : 0
		border.color: DefaultStyle.main1_500_main
		activeFocusOnTab: true
		Accessible.role: Accessible.Button
		Accessible.name: label
		Accessible.onPressAction: key.clicked()
		Keys.onReturnPressed: key.clicked()
		Keys.onSpacePressed: key.clicked()
		Text {
			anchors.horizontalCenter: parent.horizontalCenter
			anchors.verticalCenter: parent.verticalCenter
			anchors.verticalCenterOffset: key.letters.length > 0 ? -5 : 0
			text: key.label
			color: DefaultStyle.main2_700
			font.pixelSize: 17
			font.weight: 500
		}
		Text {
			visible: key.letters.length > 0
			anchors.horizontalCenter: parent.horizontalCenter
			anchors.bottom: parent.bottom
			anchors.bottomMargin: 3
			text: key.letters
			color: DefaultStyle.main2_500_main
			font.pixelSize: 8
		}
		MouseArea {
			id: keyArea
			anchors.fill: parent
			hoverEnabled: true
			onClicked: (mouse) => {
				if (!mouse.wasHeld)
					key.clicked()
			}
			onPressAndHold: key.longPressed()
		}
	}

	component FlatButton: Rectangle {
		id: btn
		property string label
		property string iconSource: ""
		property color baseColor: DefaultStyle.grey_100
		property color labelColor: DefaultStyle.main2_700
		property bool checked: false
		property color checkedColor: DefaultStyle.main1_500_main
		signal clicked
		implicitHeight: 30
		implicitWidth: Math.max(30, row.implicitWidth + 16)
		radius: 6
		opacity: enabled ? 1 : 0.4
		color: btn.checked ? btn.checkedColor : btnArea.pressed ? DefaultStyle.hover(baseColor, 1.12) : btnArea.containsMouse ? DefaultStyle.hover(baseColor, 1.05) : baseColor
		border.width: activeFocus ? 2 : 0
		border.color: DefaultStyle.main2_700
		activeFocusOnTab: true
		Accessible.role: Accessible.Button
		Accessible.name: label
		Accessible.onPressAction: btn.clicked()
		Keys.onReturnPressed: btn.clicked()
		Keys.onSpacePressed: btn.clicked()
		Row {
			id: row
			anchors.centerIn: parent
			spacing: 5
			EffectImage {
				visible: btn.iconSource.length > 0
				width: 16
				height: 16
				anchors.verticalCenter: parent.verticalCenter
				imageSource: btn.iconSource
				colorizationColor: btn.checked ? DefaultStyle.grey_0 : btn.labelColor
				fillMode: Image.PreserveAspectFit
			}
			Text {
				visible: btn.iconSource.length === 0 || btn.showLabel
				anchors.verticalCenter: parent.verticalCenter
				// (shrinkToFit: the width comes from the measured label, never from the text item itself - once cut, its own
				//  width would keep it cut; and nothing is ever replaced by "…")
				width: btn.shrinkToFit ? Math.min(Math.ceil(labelProbe.implicitWidth) + 1, Math.max(10, btn.width - 12 - (btn.iconSource.length > 0 ? 21 : 0)))
									   : Math.min(implicitWidth, Math.max(10, btn.width - 12 - (btn.iconSource.length > 0 ? 21 : 0)))
				elide: btn.shrinkToFit ? Text.ElideNone : Text.ElideRight
				// two lines at most, broken between words (never in the middle of a word)
				wrapMode: Text.WordWrap
				maximumLineCount: 2
				horizontalAlignment: Text.AlignHCenter
				text: btn.label
				color: btn.checked ? DefaultStyle.grey_0 : btn.labelColor
				font.pixelSize: btn.fittedSize
				font.weight: 500
				id: btnLabel
				// (a label that stays cut with "…" is a defect: it goes to the log, where the CI looks for it)
				onTruncatedChanged: if (truncated) cutTimer.restart()
				Timer {
					id: cutTimer
					interval: 700
					onTriggered: if (btnLabel.truncated && btnLabel.visible && btn.visible && btn.width > 0 && btn.Window.window && btn.Window.window.visible)
									 console.info("[Abratel] texto cortado no botão: " + btn.label + " (largura " + Math.round(btn.width) + ")")
				}
			}
		}
		property bool showLabel: true
		property int labelSize: 12
		// 69: a word that does not fit the button (narrow window) gets a smaller font, never "…" (only for buttons
		// whose width comes from the layout, not from the label)
		property bool shrinkToFit: false
		readonly property string longestWord: {
			var words = String(label).split(/\s+/), best = ""
			for (var i = 0; i < words.length; ++i)
				if (words[i].length > best.length)
					best = words[i]
			return best
		}
		// (measured with text items like the label itself, never shown: the exact widths the label will have)
		Text {
			id: wordProbe
			visible: false
			font.pixelSize: btn.labelSize
			font.weight: 500
			text: btn.shrinkToFit ? btn.longestWord : ""
		}
		Text {
			id: labelProbe
			visible: false
			font.pixelSize: btn.fittedSize
			font.weight: 500
			text: btn.shrinkToFit ? btn.label : ""
		}
		readonly property real labelRoom: Math.max(10, btn.width - 14 - (btn.iconSource.length > 0 ? 21 : 0))
		readonly property int fittedSize: shrinkToFit && wordProbe.implicitWidth + 1 > labelRoom
										  ? Math.max(8, Math.floor(labelSize * (labelRoom - 1) / wordProbe.implicitWidth)) : labelSize
		MouseArea {
			id: btnArea
			anchors.fill: parent
			hoverEnabled: true
			cursorShape: Qt.PointingHandCursor
			onClicked: btn.clicked()
		}
	}

	// 69: state of an account: colour AND glyph (check / clock / cross), never the colour alone
	component StatusBadge: Rectangle {
		id: badge
		property string level: "off"
		implicitWidth: 14
		implicitHeight: 14
		radius: width / 2
		color: level === "ok" ? "#2E9E68" : level === "wait" ? "#E0B400" : "#D64545"
		onLevelChanged: glyph.requestPaint()
		Canvas {
			id: glyph
			anchors.fill: parent
			onPaint: {
				var c = getContext("2d")
				var w = width, h = height
				c.reset()
				c.lineWidth = Math.max(1.6, w / 8)
				c.lineCap = "round"
				c.lineJoin = "round"
				c.strokeStyle = badge.level === "wait" ? "#2B2200" : "#FFFFFF"
				c.beginPath()
				if (badge.level === "ok") {
					c.moveTo(w * 0.27, h * 0.52)
					c.lineTo(w * 0.44, h * 0.69)
					c.lineTo(w * 0.74, h * 0.33)
				} else if (badge.level === "wait") {
					// hands of a clock
					c.moveTo(w * 0.5, h * 0.24)
					c.lineTo(w * 0.5, h * 0.52)
					c.lineTo(w * 0.72, h * 0.62)
				} else {
					c.moveTo(w * 0.31, h * 0.31)
					c.lineTo(w * 0.69, h * 0.69)
					c.moveTo(w * 0.69, h * 0.31)
					c.lineTo(w * 0.31, h * 0.69)
				}
				c.stroke()
			}
		}
	}

	component Tick: Rectangle {
		id: tick
		property bool checked: false
		property string name: ""
		signal toggled
		implicitWidth: 18
		implicitHeight: 18
		radius: 4
		color: checked ? DefaultStyle.main1_500_main : DefaultStyle.grey_0
		border.width: 1
		border.color: checked ? DefaultStyle.main1_500_main : DefaultStyle.main2_400
		Accessible.role: Accessible.CheckBox
		Accessible.name: name
		Accessible.checkable: true
		Accessible.checked: checked
		Accessible.onPressAction: tick.toggled()
		Text {
			anchors.centerIn: parent
			visible: tick.checked
			text: "✓"
			color: DefaultStyle.grey_0
			font.pixelSize: 12
			font.weight: 700
		}
		MouseArea {
			anchors.fill: parent
			cursorShape: Qt.PointingHandCursor
			onClicked: tick.toggled()
		}
	}

	component SmallField: Control.TextField {
		id: smallField
		implicitHeight: 26
		font.pixelSize: 12
		color: DefaultStyle.main2_700
		leftPadding: 6
		rightPadding: 4
		selectByMouse: true
		placeholderTextColor: DefaultStyle.main2_400
		background: Rectangle {
			radius: 5
			color: smallField.enabled ? DefaultStyle.grey_0 : DefaultStyle.grey_100
			border.width: 1
			border.color: smallField.activeFocus ? DefaultStyle.main1_500_main : DefaultStyle.main2_200
		}
	}

	component GainSlider: RowLayout {
		id: gain
		property string iconSource
		property real gainValue: 0
		property string name
		signal moved(real value)
		spacing: 6
		EffectImage {
			Layout.preferredWidth: 16
			Layout.preferredHeight: 16
			imageSource: gain.iconSource
			colorizationColor: DefaultStyle.main2_500_main
			fillMode: Image.PreserveAspectFit
		}
		Control.Slider {
			id: slider
			Layout.fillWidth: true
			Layout.preferredHeight: 18
			from: 0
			to: 100
			stepSize: 1
			value: Math.round(gain.gainValue * 100)
			Accessible.name: gain.name
			onMoved: gain.moved(value / 100)
			background: Rectangle {
				x: slider.leftPadding
				y: slider.topPadding + slider.availableHeight / 2 - height / 2
				width: slider.availableWidth
				height: 4
				radius: 2
				color: DefaultStyle.main2_200
				Rectangle {
					width: slider.visualPosition * parent.width
					height: parent.height
					radius: 2
					color: DefaultStyle.main1_500_main
				}
			}
			handle: Rectangle {
				x: slider.leftPadding + slider.visualPosition * (slider.availableWidth - width)
				y: slider.topPadding + slider.availableHeight / 2 - height / 2
				width: 12
				height: 12
				radius: 6
				color: DefaultStyle.main1_500_main
			}
		}
	}

	// "Receber nova configuração por e-mail" with its result (Suporte, contacts notice, Contas)
	component ResendBox: ColumnLayout {
		id: resendBox
		// where the box is (contacts / support / accounts): the answer of the server shows only in the box that asked
		property string context: ""
		readonly property bool mine: mainItem.resendContext === context
		spacing: 4
		FlatButton {
			Layout.fillWidth: true
			Layout.preferredHeight: 28
			enabled: !mainItem.resendSending
			//: "Receber nova configuração por e-mail"
			label: qsTr("abratel_resend_button")
			labelSize: 11
			onClicked: mainItem.requestNewConfig(resendBox.context)
		}
		Text {
			objectName: "resendResult"
			visible: resendBox.mine && (mainItem.resendSending || mainItem.resendResult.length > 0)
			Layout.fillWidth: true
			text: mainItem.resendSending ? qsTr("abratel_support_sending") : mainItem.resendResult
			Accessible.name: text
			color: mainItem.resendIsError && !mainItem.resendSending ? mainItem.cRed : mainItem.cGreen
			font.pixelSize: 11
			font.weight: 600
			wrapMode: Text.WordWrap
		}
		RowLayout {
			visible: resendBox.mine && mainItem.resendOfferPortal
			Layout.fillWidth: true
			spacing: 4
			FlatButton {
				Layout.fillWidth: true
				Layout.preferredWidth: 1
				Layout.preferredHeight: 28
				//: "Ativar"
				label: qsTr("abratel_activate")
				baseColor: mainItem.cBrand
				labelColor: DefaultStyle.grey_0
				onClicked: mainItem.openActivation()
			}
			FlatButton {
				Layout.fillWidth: true
				Layout.preferredWidth: 1
				Layout.preferredHeight: 28
				label: qsTr("abratel_open_portal")
				labelSize: 11
				onClicked: Qt.openUrlExternally(mainItem.portalLink)
			}
		}
	}

	// Live level of the microphone / speaker during a call: icon + bar that moves with the volume
	component LevelMeter: RowLayout {
		id: meter
		property string iconSource
		property real level: 0
		property string name
		spacing: 4
		Accessible.role: Accessible.Indicator
		Accessible.name: name
		EffectImage {
			Layout.preferredWidth: 13
			Layout.preferredHeight: 13
			imageSource: meter.iconSource
			colorizationColor: DefaultStyle.main2_500_main
			fillMode: Image.PreserveAspectFit
		}
		Rectangle {
			Layout.fillWidth: true
			Layout.preferredHeight: 6
			radius: 3
			color: DefaultStyle.main2_200
			Rectangle {
				height: parent.height
				radius: 3
				width: Math.max(0, Math.min(1, meter.level)) * parent.width
				color: meter.level > 0.9 ? DefaultStyle.danger_500_main : meter.level > 0.7 ? "#e0a800" : DefaultStyle.success_500_main
				Behavior on width {
					NumberAnimation { duration: 90 }
				}
			}
		}
	}

	// Compact selector of an audio device (microphone / speaker) for the Discar tab: icon + current device (elided).
	// The lists and the current devices are the ones of the audio settings page (SettingsCpp).
	component DeviceBox: Control.ComboBox {
		id: box
		property string iconSource
		property string name
		property string emptyText
		property var devices: []
		property var current: null
		property bool refreshing: false
		// the list is as wide as the two selectors together and opens upwards (the selectors are the last row)
		property real listX: 0
		property real listWidth: width
		signal picked(var device)
		// "WASAPI: Microfone (Realtek Audio)" -> "Microfone (Realtek Audio)"
		function shortName(device) {
			var n = device && device.display_name ? device.display_name : ""
			var i = n.indexOf(": ")
			return i >= 0 ? n.substring(i + 2) : n
		}
		function syncIndex() {
			var found = -1
			for (var i = 0; i < devices.length; ++i)
				if (current && devices[i].id === current.id)
					found = i
			currentIndex = found
		}
		function stopRefreshing() {
			if (refreshing) {
				refreshing = false
				SettingsCpp.closeCallSettings()
			}
		}
		onDevicesChanged: Qt.callLater(syncIndex)
		onCurrentChanged: Qt.callLater(syncIndex)
		Component.onCompleted: syncIndex()
		Component.onDestruction: stopRefreshing()
		implicitHeight: 24
		model: devices
		displayText: devices.length === 0 ? emptyText : shortName(current)
		Accessible.name: name + ": " + displayText
		onActivated: (index) => {
			if (index >= 0 && index < devices.length)
				box.picked(devices[index])
		}
		contentItem: Item {
			EffectImage {
				id: deviceIcon
				anchors.left: parent.left
				anchors.leftMargin: 7
				anchors.verticalCenter: parent.verticalCenter
				width: 14
				height: 14
				imageSource: box.iconSource
				colorizationColor: DefaultStyle.main2_500_main
				fillMode: Image.PreserveAspectFit
			}
			Text {
				anchors.left: deviceIcon.right
				anchors.leftMargin: 6
				anchors.right: parent.right
				anchors.rightMargin: 20
				anchors.verticalCenter: parent.verticalCenter
				text: box.displayText
				color: DefaultStyle.main2_700
				font.pixelSize: 11
				elide: Text.ElideRight
				maximumLineCount: 1
			}
		}
		indicator: EffectImage {
			x: box.width - width - 6
			y: (box.height - height) / 2
			width: 10
			height: 10
			imageSource: AppIcons.downArrow
			colorizationColor: DefaultStyle.main2_500_main
			fillMode: Image.PreserveAspectFit
		}
		background: Rectangle {
			radius: 6
			color: box.hovered || box.down ? DefaultStyle.grey_100 : DefaultStyle.grey_0
			border.width: 1
			border.color: box.activeFocus || box.down ? DefaultStyle.main1_500_main : DefaultStyle.main2_200
		}
		delegate: Control.ItemDelegate {
			id: deviceRow
			required property var modelData
			required property int index
			property bool isCurrent: box.current && modelData.id === box.current.id
			width: ListView.view ? ListView.view.width : box.width
			height: 26
			padding: 0
			highlighted: box.highlightedIndex === index
			contentItem: Text {
				leftPadding: 8
				rightPadding: 8
				text: box.shortName(deviceRow.modelData)
				color: deviceRow.isCurrent ? DefaultStyle.main1_500_main : DefaultStyle.main2_700
				font.pixelSize: 12
				font.weight: deviceRow.isCurrent ? 700 : 400
				elide: Text.ElideRight
				maximumLineCount: 1
				verticalAlignment: Text.AlignVCenter
			}
			background: Rectangle {
				color: deviceRow.highlighted || deviceRow.hovered ? mainItem.cPick : DefaultStyle.grey_0
			}
		}
		popup: Control.Popup {
			popupType: Control.Popup.Item
			x: box.listX
			y: -height - 2
			width: box.listWidth
			height: Math.min(Math.max(deviceList.contentHeight, 26), 134) + 2
			margins: 4 // kept inside the window
			padding: 1
			// same call as the audio settings page: detects the devices plugged / unplugged since the last time
			onAboutToShow: {
				if (!box.refreshing) {
					box.refreshing = true
					SettingsCpp.accessCallSettings()
				}
			}
			onClosed: box.stopRefreshing()
			contentItem: ListView {
				id: deviceList
				clip: true
				model: box.delegateModel
				currentIndex: box.highlightedIndex
				boundsBehavior: Flickable.StopAtBounds
				Control.ScrollBar.vertical: Control.ScrollBar {}
				Text {
					anchors.centerIn: parent
					visible: deviceList.count === 0
					text: box.emptyText
					color: DefaultStyle.main2_500_main
					font.pixelSize: 11
				}
			}
			background: Rectangle {
				radius: 6
				color: DefaultStyle.grey_0
				border.width: 1
				border.color: DefaultStyle.main2_200
			}
		}
	}

	// =====================================================================================
	ColumnLayout {
		anchors.fill: parent
		spacing: 0

		// --- Number field (combo with the recent numbers) + menu ---
		// (hidden during a call: in conversation the keyboard sends DTMF, and transfer / new call have their own field)
		RowLayout {
			visible: !callPanel.visible
			Layout.fillWidth: true
			Layout.fillHeight: false
			Layout.margins: mainItem.pad
			Layout.bottomMargin: mainItem.line
			spacing: 6

			Control.ComboBox {
				id: numberBox
				Layout.fillWidth: true
				Layout.preferredHeight: 36
				editable: true
				model: mainItem.recentList
				currentIndex: -1
				// big digits that shrink to fit a long number
				font.pixelSize: editText.length <= 11 ? 20 : Math.max(12, 20 - (editText.length - 11))
				font.weight: 500
				//: "Número"
				Accessible.name: qsTr("abratel_number_accessible_name")
				// Enter calls (or brings the last number back) whether the typing cursor is in the field or the focus
				// stayed on the combo itself, which is what happens after the list of recent numbers is opened and
				// closed: there Enter used to do nothing
				Keys.onReturnPressed: mainItem.callOrRedial()
				Keys.onEnterPressed: mainItem.callOrRedial()
				Connections {
					target: numberBox.popup
					function onClosed() { numberField.forceActiveFocus() }
				}
				onActivated: (index) => { editText = mainItem.recentList[index] }
				popup.popupType: Control.Popup.Item
				// list of the recent numbers with fixed colours (the default row of the style writes the highlighted
				// row with the "highlighted text" colour of the system, white: it vanished on the light row)
				popup.background: Rectangle {
					radius: 6
					color: DefaultStyle.grey_0
					border.width: 1
					border.color: mainItem.cLine
				}
				delegate: Control.ItemDelegate {
					id: recentRow
					required property var modelData
					required property int index
					width: ListView.view ? ListView.view.width : numberBox.width
					height: 30
					padding: 0
					highlighted: numberBox.highlightedIndex === index
					contentItem: Text {
						leftPadding: 12
						rightPadding: 12
						text: recentRow.modelData
						color: mainItem.cText
						font.pixelSize: 14
						font.weight: 500
						elide: Text.ElideRight
						maximumLineCount: 1
						verticalAlignment: Text.AlignVCenter
					}
					background: Rectangle {
						color: recentRow.highlighted || recentRow.hovered ? mainItem.cPick : DefaultStyle.grey_0
					}
				}
				contentItem: Control.TextField {
					id: numberField
					text: numberBox.editText
					font: numberBox.font
					color: mainItem.cText
					leftPadding: 22
					rightPadding: 22
					horizontalAlignment: TextInput.AlignHCenter
					verticalAlignment: TextInput.AlignVCenter
					selectByMouse: true
					background: Item {}
					Text {
						anchors.centerIn: parent
						visible: numberField.text.length === 0 && numberField.preeditText.length === 0
						//: "Digite o número"
						text: qsTr("abratel_number_placeholder")
						color: DefaultStyle.main2_400
						font.pixelSize: 18
					}
					onTextEdited: {
						var grew = text.length === numberBox.editText.length + 1
						numberBox.editText = text
						if (grew && cursorPosition > 0)
							mainItem.keyBeep(text.charAt(cursorPosition - 1))
					}
					onAccepted: mainItem.callOrRedial()
				}
				// discreet chevron for the recent numbers (only when there are any)
				indicator: Item {
					x: numberBox.width - width
					width: 22
					height: numberBox.height
					visible: mainItem.recentList.length > 0
					EffectImage {
						anchors.centerIn: parent
						width: 10
						height: 10
						imageSource: AppIcons.downArrow
						colorizationColor: DefaultStyle.main2_400
						fillMode: Image.PreserveAspectFit
					}
				}
				background: Rectangle {
					radius: 8
					color: DefaultStyle.grey_100
					Rectangle {
						anchors.bottom: parent.bottom
						anchors.horizontalCenter: parent.horizontalCenter
						width: parent.width - 16
						height: 2
						radius: 1
						color: mainItem.cBrand
						visible: numberBox.activeFocus || numberField.activeFocus
					}
				}
			}
			FlatButton {
				id: menuButton
				Layout.preferredWidth: 26
				Layout.preferredHeight: 36
				baseColor: "transparent"
				labelColor: mainItem.cMuted
				//: "Menu"
				label: qsTr("abratel_menu_accessible_name")
				showLabel: false
				iconSource: AppIcons.settings
				HoverHandler {
					id: menuHover
				}
				ThemedTip {
					visible: menuHover.hovered && !mainMenu.visible
					delay: 600
					popupType: Control.Popup.Item
					//: "Configurações"
					text: qsTr("abratel_menu_settings")
				}
				onClicked: mainMenu.popup(menuButton, 0, menuButton.height)
				ThemedMenu {
					id: mainMenu
					popupType: Control.Popup.Item // drawn inside the window (see applyAlwaysOnTop in MainWindow)
					Control.MenuItem {
						//: "Configurações"
						text: qsTr("abratel_menu_settings")
						onTriggered: auxWindow.open("settings")
					}
					Control.MenuItem {
						//: "Atalhos"
						text: qsTr("abratel_menu_shortcuts")
						onTriggered: shortcutsPanel.open()
					}
					Control.MenuItem {
						//: "Contas"
						text: qsTr("abratel_menu_accounts")
						onTriggered: accountsPanel.open()
					}
					Control.MenuItem {
						//: "Suporte"
						text: qsTr("abratel_menu_support")
						onTriggered: supportPanel.open()
					}
					Control.MenuItem {
						//: "Sobre"
						text: qsTr("abratel_menu_about")
						onTriggered: aboutPanel.open()
					}
					Control.MenuItem {
						//: "Sair"
						text: qsTr("abratel_menu_quit")
						onTriggered: Qt.quit()
					}
				}
			}
		}

		// --- Tabs ---
		RowLayout {
			id: tabs
			property int currentIndex: 0
			onCurrentIndexChanged: {
				if (currentIndex === 2 && mainItem.account && mainItem.account.core)
					mainItem.account.core.lResetMissedCalls()
				// Contatos opened: the company list is brought up to date if the last download is not recent
				if (currentIndex === 1 && Date.now() - mainItem.contactsFetchedAt > mainItem.contactsTabSeconds * 1000)
					mainItem.fetchContacts(false, "aba Contatos")
				mainItem.grabFocus()
			}
			Layout.fillWidth: true
			Layout.fillHeight: false
			Layout.preferredHeight: 30
			Layout.maximumHeight: 30
			spacing: 0
			// 68: the four tabs always have the SAME font size. Each tab is as wide as its own label needs (not a
			// quarter of the row), and one size is worked out for the whole row from the room there is: when the
			// window shrinks the four shrink together. The window cannot get narrower than what the labels need at
			// the smallest size (tabMinFont), in their widest form ("Discar 00:00" during a call, missed calls).
			readonly property int tabMaxFont: 13
			readonly property int tabMinFont: 9
			readonly property int tabPad: 8
			FontMetrics {
				id: tabMetrics
				font.pixelSize: tabs.tabMaxFont
				font.weight: 700
			}
			readonly property var tabNames: [qsTr("abratel_tab_dial"), qsTr("abratel_tab_contacts"), qsTr("abratel_tab_history"), qsTr("abratel_tab_recordings")]
			readonly property int missedCalls: mainItem.account && mainItem.account.core ? (mainItem.account.core.unreadCallNotifications || 0) : 0
			readonly property bool dialBusy: mainItem.inCall && mainItem.featTabTimer
			// what each tab shows now (digits as "0": the widths do not dance while the time runs)
			function tabText(i, forMinimum) {
				var t = tabNames[i]
				if (i === 0 && (forMinimum || dialBusy))
					t += " " + (forMinimum || mainItem.callDuration > 0 ? (mainItem.callDuration >= 3600 ? "0:00:00" : "00:00") : "•")
				if (i === 2 && (forMinimum || missedCalls > 0))
					t += " (" + (forMinimum ? "00" : String(missedCalls).replace(/\d/g, "0")) + ")"
				return t
			}
			readonly property var tabWidths: [0, 1, 2, 3].map(function (i) { return Math.ceil(tabMetrics.advanceWidth(tabs.tabText(i, false))) + 2 })
			readonly property real tabWidthSum: tabWidths[0] + tabWidths[1] + tabWidths[2] + tabWidths[3]
			readonly property real tabMinWidthSum: [0, 1, 2, 3].reduce(function (a, i) { return a + Math.ceil(tabMetrics.advanceWidth(tabs.tabText(i, true))) + 2 }, 0)
			// the one font size of the four tabs
			readonly property int tabFont: Math.max(tabMinFont - 1, Math.min(tabMaxFont, Math.floor(tabMaxFont * (width - 4 * tabPad) / Math.max(1, tabWidthSum))))
			// width of the window below which the labels would not fit at tabMinFont
			readonly property int neededWidth: Math.ceil(tabMinWidthSum * tabMinFont / tabMaxFont) + 4 * tabPad + 2 * mainItem.pad + 2
			onTabFontChanged: console.info("[Abratel] abas: fonte " + tabFont + " px nas quatro, largura " + Math.round(width) + ", mínima da janela " + neededWidth)
			onNeededWidthChanged: mainItem.applyMinWidth()
			Component.onCompleted: mainItem.applyMinWidth()
			Repeater {
				model: [
					//: "Discar"
					qsTr("abratel_tab_dial"),
					//: "Contatos"
					qsTr("abratel_tab_contacts"),
					//: "Histórico"
					qsTr("abratel_tab_history"),
					//: "Gravações"
					qsTr("abratel_tab_recordings")
				]
				Item {
					id: tab
					required property int index
					required property string modelData
					// (while a panel covers the tabs, none is drawn as the current one)
					property bool selected: tabs.currentIndex === index && !mainItem.panelOpen
					// Discar during a call: green ("ocupado") with the time of the call
					property bool busy: index === 0 && mainItem.inCall && mainItem.featTabTimer
					property int missed: index === 2 && mainItem.account && mainItem.account.core ? (mainItem.account.core.unreadCallNotifications || 0) : 0
					objectName: "mainTab" + index
					Layout.fillWidth: index === 3 // (the last one takes the pixels left by the rounding)
					Layout.fillHeight: true
					// its share of the row, in proportion to what its label needs
					Layout.preferredWidth: Math.floor(tabs.width * tabs.tabWidths[index] / Math.max(1, tabs.tabWidthSum))
					Layout.minimumWidth: 1
					activeFocusOnTab: true
					Accessible.role: Accessible.PageTab
					Accessible.name: modelData
					Keys.onReturnPressed: mainItem.showTab(index)
					Keys.onSpacePressed: mainItem.showTab(index)
					Accessible.onPressAction: mainItem.showTab(index)
					Rectangle {
						anchors.fill: parent
						anchors.margins: 2
						radius: 4
						visible: tab.busy
						color: mainItem.cGreen
						opacity: tab.selected && !mainItem.browsing ? 0.22 : 0.14
					}
					Text {
						objectName: tab.busy ? "dialTabCallTimer" : ""
						anchors.centerIn: parent
						Accessible.name: text
						width: parent.width - 4
						height: parent.height
						horizontalAlignment: Text.AlignHCenter
						verticalAlignment: Text.AlignVCenter
						elide: Text.ElideRight
						text: tab.busy ? tab.modelData + " " + (mainItem.callDuration > 0 ? UtilsCpp.formatElapsedTime(mainItem.callDuration) : "•")
							  : tab.modelData + (tab.missed > 0 ? " (" + tab.missed + ")" : "")
						color: tab.busy ? (DefaultStyle.dark ? Qt.lighter(mainItem.cGreen, 1.25) : Qt.darker(mainItem.cGreen, 1.25)) : tab.selected ? mainItem.cBrand : tab.missed > 0 ? mainItem.cRed : mainItem.cMuted
						// one size for the four tabs (see tabs.tabFont)
						font.pixelSize: tabs.tabFont
						font.weight: tab.selected || tab.busy ? 700 : 500
					}
					// 70: a thin line between one tab and the next (it takes no room: the labels keep their width)
					Rectangle {
						objectName: "tabDivider" + tab.index
						visible: tab.index > 0
						anchors.left: parent.left
						anchors.verticalCenter: parent.verticalCenter
						anchors.verticalCenterOffset: -1
						width: 1
						height: Math.round(parent.height * 0.5)
						color: DefaultStyle.main2_300
					}
					Rectangle {
						anchors.bottom: parent.bottom
						width: parent.width
						height: tab.selected ? 2 : 1
						color: tab.selected ? mainItem.cBrand : mainItem.cLine
					}
					Rectangle {
						anchors.fill: parent
						anchors.margins: 2
						visible: tab.activeFocus
						color: "transparent"
						border.width: 1
						border.color: mainItem.cText
						radius: 3
					}
					MouseArea {
						anchors.fill: parent
						cursorShape: Qt.PointingHandCursor
						onClicked: mainItem.showTab(tab.index)
					}
				}
			}
		}

		// --- Content (tabs) with the call panel over it ---
		Item {
			Layout.fillWidth: true
			Layout.fillHeight: true
			clip: true

			StackLayout {
				anchors.fill: parent
				currentIndex: tabs.currentIndex
				visible: !callPanel.visible

				// ---------- Discar ----------
				Item {
					id: dialPage
					// 71: suggestions for what is typed in the number field: the call history first, the contacts below.
					// Letters: over the whole keypad. Digits: under the green button (keypad and button stay in use).
					Rectangle {
						id: dialSearch
						objectName: "dialSearchResults"
						// where the room under the green button starts (follows the size of the window)
						property real below: {
							var deps = dialColumn.height + dialColumn.width + dialColumn.x + callKey.y + callKey.height
									   + (callKey.parent ? callKey.parent.y + callKey.parent.height : 0)
							return deps >= 0 ? Math.round(callKey.mapToItem(dialPage, 0, callKey.height).y) + 6 : 0
						}
						anchors.left: parent.left
						anchors.right: parent.right
						anchors.bottom: parent.bottom
						anchors.top: parent.top
						anchors.topMargin: mainItem.dialIsSearch ? 0 : Math.max(0, Math.min(below, parent.height - 60))
						z: 2
						visible: mainItem.dialIsSearch || (mainItem.dialIsNumber && suggestModel.count > 0)
						color: DefaultStyle.grey_0
						Rectangle {
							anchors.top: parent.top
							anchors.left: parent.left
							anchors.right: parent.right
							height: 1
							color: mainItem.cLine
							visible: !mainItem.dialIsSearch
						}
						ListView {
							id: dialSearchList
							anchors.fill: parent
							anchors.topMargin: mainItem.dialIsSearch ? 4 : 2
							clip: true
							boundsBehavior: Flickable.StopAtBounds
							Control.ScrollBar.vertical: Control.ScrollBar {}
							model: suggestModel
							section.property: "origem"
							section.delegate: Rectangle {
								id: sectionRow
								required property string section
								width: dialSearchList.width
								height: 18
								color: DefaultStyle.grey_0
								Text {
									anchors.left: parent.left
									anchors.leftMargin: mainItem.pad
									anchors.verticalCenter: parent.verticalCenter
									objectName: "dialSuggestSection"
									//: "Do histórico" / "Dos contatos"
									text: sectionRow.section === "historico" ? qsTr("abratel_dial_suggest_history") : qsTr("abratel_dial_suggest_contacts")
									Accessible.name: text
									color: mainItem.cMuted
									font.pixelSize: 10
									font.weight: 700
									font.capitalization: Font.AllUppercase
								}
							}
							delegate: Rectangle {
								id: matchRow
								required property string nome
								required property string numero
								required property string origem
								required property bool saida
								required property bool perdida
								required property int index
								readonly property bool fromHistory: origem === "historico"
								readonly property string title: nome.length > 0 ? nome : mainItem.ext(numero)
								width: dialSearchList.width
								height: 36
								color: matchArea.containsMouse ? mainItem.cKey : index % 2 === 1 ? DefaultStyle.grey_100 : "transparent"
								Accessible.role: Accessible.Button
								Accessible.name: matchRow.title
								Accessible.description: matchRow.fromHistory ? "historico " + matchRow.numero : "agenda " + matchRow.numero
								Accessible.onPressAction: mainItem.dial(matchRow.numero)
								MouseArea {
									id: matchArea
									anchors.fill: parent
									hoverEnabled: true
									cursorShape: Qt.PointingHandCursor
									onClicked: mainItem.dial(matchRow.numero)
								}
								// history: direction of the last call with this number (as on the Histórico tab)
								Text {
									id: matchIcon
									anchors.left: parent.left
									anchors.leftMargin: mainItem.pad
									anchors.verticalCenter: parent.verticalCenter
									width: matchRow.fromHistory ? 14 : 0
									visible: matchRow.fromHistory
									horizontalAlignment: Text.AlignHCenter
									text: matchRow.saida ? "↗" : "↙"
									color: matchRow.perdida ? mainItem.cRed : matchRow.saida ? mainItem.cBrand : mainItem.cGreen
									font.pixelSize: 15
									font.weight: 700
								}
								Column {
									anchors.left: matchIcon.right
									anchors.right: parent.right
									anchors.leftMargin: matchRow.fromHistory ? 6 : 0
									anchors.rightMargin: mainItem.pad
									anchors.verticalCenter: parent.verticalCenter
									Text {
										width: parent.width
										text: matchRow.title
										color: mainItem.cText
										font.pixelSize: 13
										font.weight: 500
										elide: Text.ElideRight
										// (69: a long name used to take two lines and leave the row)
										wrapMode: Text.NoWrap
										maximumLineCount: 1
									}
									Text {
										width: parent.width
										visible: matchRow.nome.length > 0
										text: mainItem.ext(matchRow.numero)
										color: mainItem.cMuted
										font.pixelSize: 11
										elide: Text.ElideRight
									}
								}
							}
							// the list of the company is still being downloaded: its contacts are added when it arrives
							footer: Item {
								width: dialSearchList.width
								height: mainItem.contactsLoading ? 22 : 0
								visible: mainItem.contactsLoading
								Text {
									anchors.centerIn: parent
									objectName: "dialSuggestLoading"
									//: "Carregando contatos…"
									text: qsTr("abratel_dial_suggest_loading")
									Accessible.name: text
									color: mainItem.cMuted
									font.pixelSize: 11
								}
							}
							Text {
								objectName: "dialSearchEmpty"
								anchors.centerIn: parent
								width: parent.width - 2 * mainItem.pad
								horizontalAlignment: Text.AlignHCenter
								wrapMode: Text.WordWrap
								visible: dialSearchList.count === 0 && mainItem.dialIsSearch && !mainItem.contactsLoading
								//: "Nenhum contato encontrado"
								text: qsTr("abratel_dial_no_contact_found")
								Accessible.name: text
								color: mainItem.cMuted
								font.pixelSize: 12
							}
						}
					}
					ColumnLayout {
						id: dialColumn
						// one blank line below the tabs; in a wide window the keypad stops stretching and stays centred
						anchors.top: parent.top
						anchors.bottom: parent.bottom
						anchors.topMargin: mainItem.line
						anchors.bottomMargin: mainItem.pad
						anchors.horizontalCenter: parent.horizontalCenter
						width: Math.min(parent.width - 2 * mainItem.pad, mainItem.maxContentWidth)
						spacing: 0

						// (in a taller window the keys grow a little and the rest of the room goes to the blank lines)
						GridLayout {
							Layout.fillWidth: true
							Layout.fillHeight: true
							Layout.maximumHeight: 5 * 50 + 4 * 6
							columns: 3
							columnSpacing: 6
							rowSpacing: 6
							Repeater {
								model: [
									{ k: "1", l: "" }, { k: "2", l: "ABC" }, { k: "3", l: "DEF" },
									{ k: "4", l: "GHI" }, { k: "5", l: "JKL" }, { k: "6", l: "MNO" },
									{ k: "7", l: "PQRS" }, { k: "8", l: "TUV" }, { k: "9", l: "WXYZ" },
									{ k: "*", l: "" }, { k: "0", l: "+" }, { k: "#", l: "" }
								]
								PadKey {
									required property var modelData
									Layout.fillWidth: true
									Layout.fillHeight: true
									Layout.preferredWidth: 1
									label: modelData.k
									letters: modelData.l
									onClicked: {
										numberBox.editText = numberBox.editText + modelData.k
										mainItem.keyBeep(modelData.k)
									}
									onLongPressed: numberBox.editText = numberBox.editText + (modelData.k === "0" ? "+" : modelData.k)
								}
							}
							Item {
								Layout.fillWidth: true
								Layout.fillHeight: true
								Layout.preferredWidth: 1
								implicitWidth: 44
								implicitHeight: 36
							}
							Rectangle {
								id: callKey
								Layout.fillWidth: true
								Layout.fillHeight: true
								Layout.preferredWidth: 1
								implicitWidth: 44
								implicitHeight: 36
								radius: 6
								color: callArea.pressed ? DefaultStyle.hover(mainItem.cGreen, 1.15) : callArea.containsMouse ? DefaultStyle.hover(mainItem.cGreen, 1.06) : mainItem.cGreen
								border.width: activeFocus ? 2 : 0
								border.color: mainItem.cText
								activeFocusOnTab: true
								objectName: "dialCallButton"
								Accessible.role: Accessible.Button
								//: "Ligar"
								Accessible.name: qsTr("abratel_dial_call")
								Accessible.onPressAction: mainItem.callOrRedial()
								Keys.onReturnPressed: mainItem.callOrRedial()
								Keys.onSpacePressed: mainItem.callOrRedial()
								EffectImage {
									anchors.centerIn: parent
									width: 20
									height: 20
									imageSource: AppIcons.phone
									colorizationColor: DefaultStyle.grey_0
									fillMode: Image.PreserveAspectFit
								}
								MouseArea {
									id: callArea
									anchors.fill: parent
									hoverEnabled: true
									cursorShape: Qt.PointingHandCursor
									onClicked: mainItem.callOrRedial()
								}
							}
							Rectangle {
								Layout.fillWidth: true
								Layout.fillHeight: true
								Layout.preferredWidth: 1
								implicitWidth: 44
								implicitHeight: 36
								radius: 6
								color: eraseArea.pressed ? mainItem.cKey : "transparent"
								activeFocusOnTab: true
								border.width: activeFocus ? 2 : 0
								border.color: mainItem.cBrand
								Accessible.role: Accessible.Button
								//: "Apagar"
								Accessible.name: qsTr("abratel_dial_erase")
								Keys.onReturnPressed: numberBox.editText = numberBox.editText.slice(0, -1)
								EffectImage {
									anchors.centerIn: parent
									width: 22
									height: 22
									imageSource: AppIcons.backspaceFill
									colorizationColor: mainItem.cMuted
									fillMode: Image.PreserveAspectFit
								}
								MouseArea {
									id: eraseArea
									anchors.fill: parent
									cursorShape: Qt.PointingHandCursor
									onClicked: numberBox.editText = numberBox.editText.slice(0, -1)
									onPressAndHold: numberBox.editText = ""
								}
							}
						}

						// one blank line
						Item {
							Layout.fillHeight: true
							Layout.minimumHeight: mainItem.line
							Layout.preferredHeight: mainItem.line
							Layout.maximumHeight: 4 * mainItem.line
						}
						// Shortcuts (2 columns, like MicroSIP) and "Atender sozinho"
						GridLayout {
							Layout.fillWidth: true
							Layout.fillHeight: false
							columns: 2
							columnSpacing: 6
							rowSpacing: 6
							Repeater {
								model: mainItem.activeShortcuts
								FlatButton {
									required property var modelData
									Layout.fillWidth: true
									Layout.preferredWidth: 1
									Layout.preferredHeight: 26
									label: modelData.nome
									onClicked: mainItem.runShortcut(modelData)
								}
							}
							FlatButton {
								Layout.fillWidth: true
								Layout.preferredWidth: 1
								Layout.preferredHeight: 26
								Layout.columnSpan: mainItem.activeShortcuts.length % 2 === 0 ? 2 : 1
								objectName: "autoAnswerToggle"
								// 68: when it is on it cannot be missed: green, with a tick and "ligado" (an accidental
								// click is noticed). Nothing but this button and the Settings switch turns it on.
								//: "Atender sozinho"
								//: "✓ Atende sozinho: ligado"
								label: checked ? qsTr("abratel_toggle_auto_answer_on") : qsTr("abratel_toggle_auto_answer")
								labelSize: checked ? 11 : 12
								checkedColor: mainItem.cGreen
								checked: SettingsCpp.autoAnswerEnabled
								onClicked: {
									SettingsCpp.autoAnswerEnabled = !SettingsCpp.autoAnswerEnabled
									SettingsCpp.save()
									console.info("[Abratel] atender sozinho: " + (SettingsCpp.autoAnswerEnabled ? "LIGADO" : "desligado") + " pelo botão da tela Discar")
									//: "Atender sozinho ligado"
									//: "Atender sozinho desligado"
									mainItem.say(SettingsCpp.autoAnswerEnabled ? qsTr("abratel_auto_answer_now_on") : qsTr("abratel_auto_answer_now_off"), false)
								}
							}
						}

						// two blank lines (and whatever is left of a taller window: the selectors stay at the bottom)
						Item {
							Layout.fillHeight: true
							Layout.minimumHeight: 2 * mainItem.line
							Layout.preferredHeight: 2 * mainItem.line
						}
						// Microphone (left) / speaker (right) of the calls, last row of the screen, below the shortcuts.
						// Changed on the spot (same lists and properties as the audio settings page; the choice is
						// saved right away, like "Atender sozinho" above)
						RowLayout {
							id: deviceRowLayout
							Layout.fillWidth: true
							Layout.fillHeight: false
							spacing: 6
							DeviceBox {
								objectName: "dialCaptureDevice"
								Layout.fillWidth: true
								Layout.preferredWidth: 1
								Layout.preferredHeight: 26
								listWidth: deviceRowLayout.width
								iconSource: AppIcons.microphone
								//: "Microfone"
								name: qsTr("abratel_device_microphone")
								//: "Nenhum microfone"
								emptyText: qsTr("abratel_device_no_microphone")
								devices: SettingsCpp.captureDevices
								current: SettingsCpp.captureDevice
								onPicked: (device) => {
									SettingsCpp.captureDevice = device
									SettingsCpp.save()
								}
							}
							DeviceBox {
								objectName: "dialPlaybackDevice"
								Layout.fillWidth: true
								Layout.preferredWidth: 1
								Layout.preferredHeight: 26
								listX: width - deviceRowLayout.width
								listWidth: deviceRowLayout.width
								iconSource: AppIcons.speaker
								//: "Alto-falante"
								name: qsTr("abratel_device_speaker")
								//: "Nenhum alto-falante"
								emptyText: qsTr("abratel_device_no_speaker")
								devices: SettingsCpp.playbackDevices
								current: SettingsCpp.playbackDevice
								onPicked: (device) => {
									SettingsCpp.playbackDevice = device
									SettingsCpp.save()
								}
							}
						}
					}
				}

				// ---------- Contatos ----------
				Item {
					id: contactsTab
					ThemedMenu {
						id: contactMenu
						popupType: Control.Popup.Item
						property var target: null
						Control.MenuItem {
							//: "Criar atalho"
							text: qsTr("abratel_contact_make_shortcut")
							onTriggered: mainItem.addShortcut(contactMenu.target.nome, contactMenu.target.ramal)
						}
						Control.MenuItem {
							visible: contactMenu.target && contactMenu.target.telefone.length > 0
							height: visible ? implicitHeight : 0
							//: "Ligar para o telefone"
							text: qsTr("abratel_contact_call_phone")
							onTriggered: mainItem.dial(contactMenu.target.telefone.replace(/[^0-9+*#]/g, ""))
						}
						Control.MenuItem {
							visible: contactMenu.target && !contactMenu.target.proprio
							height: visible ? implicitHeight : 0
							//: "Ocultar" / "Mostrar de novo"
							text: contactMenu.target && contactMenu.target.oculto ? qsTr("abratel_contact_unhide") : qsTr("abratel_contact_hide")
							onTriggered: mainItem.setContactHidden(contactMenu.target.ramal, !contactMenu.target.oculto)
						}
						Control.MenuItem {
							visible: contactMenu.target && contactMenu.target.proprio
							height: visible ? implicitHeight : 0
							//: "Excluir"
							text: qsTr("abratel_contact_delete")
							onTriggered: mainItem.removeOwnContact(contactMenu.target.ramal)
						}
					}
					ColumnLayout {
						anchors.fill: parent
						spacing: 0
						// the activation has no company contacts list (old provisioning) or the server does not have it
						Rectangle {
							objectName: "contactsNotConfigured"
							visible: mainItem.contactsNotConfigured
							Layout.fillWidth: true
							Layout.margins: mainItem.pad
							Layout.preferredHeight: notConfiguredColumn.implicitHeight + 16
							radius: 6
							color: DefaultStyle.grey_100
							border.width: 1
							border.color: DefaultStyle.main2_300
							ColumnLayout {
								id: notConfiguredColumn
								anchors.left: parent.left
								anchors.right: parent.right
								anchors.top: parent.top
								anchors.margins: 8
								spacing: 6
								Text {
									Layout.fillWidth: true
									//: "Lista de contatos da empresa não configurada"
									text: qsTr("abratel_contacts_not_configured")
									Accessible.name: text
									color: mainItem.cText
									font.pixelSize: 12
									font.weight: 700
									wrapMode: Text.WordWrap
								}
								Text {
									Layout.fillWidth: true
									//: "Renove a ativação deste ramal no portal (entre com usuário, senha e o código de verificação)."
									text: qsTr("abratel_contacts_not_configured_hint")
									color: mainItem.cMuted
									font.pixelSize: 11
									wrapMode: Text.WordWrap
								}
								FlatButton {
									Layout.fillWidth: true
									Layout.preferredHeight: 28
									baseColor: mainItem.cBrand
									labelColor: DefaultStyle.grey_0
									//: "Abrir o portal"
									label: qsTr("abratel_open_portal")
									onClicked: Qt.openUrlExternally(mainItem.portalLink)
								}
								ResendBox {
									Layout.fillWidth: true
									context: "contacts"
								}
							}
						}
						ListView {
							id: contactsView
							Layout.fillWidth: true
							Layout.fillHeight: true
							clip: true
							boundsBehavior: Flickable.StopAtBounds
							Control.ScrollBar.vertical: Control.ScrollBar {}
							model: mainItem.contactList
							delegate: Rectangle {
								id: contactRow
								required property var modelData
								property var extras: [modelData.telefone, modelData.whatsapp, modelData.email].filter(function (x) { return x.length > 0 })
								width: contactsView.width
								height: 38
								color: contactArea.containsMouse ? mainItem.cKey : "transparent"
								opacity: modelData.oculto ? 0.5 : 1
								MouseArea {
									id: contactArea
									anchors.fill: parent
									hoverEnabled: true
									onDoubleClicked: mainItem.dial(contactRow.modelData.ramal)
								}
								RowLayout {
									anchors.fill: parent
									anchors.leftMargin: mainItem.pad
									anchors.rightMargin: mainItem.pad
									spacing: 4
									ColumnLayout {
										Layout.fillWidth: true
										spacing: 0
										Text {
											Layout.fillWidth: true
											text: contactRow.modelData.nome
											color: mainItem.cText
											font.pixelSize: 13
											font.weight: 500
											maximumLineCount: 1
											elide: Text.ElideRight
										}
										Text {
											Layout.fillWidth: true
											text: contactRow.modelData.ramal + (contactRow.extras.length > 0 ? "  ·  " + contactRow.extras.join("  ·  ") : "")
											color: mainItem.cMuted
											font.pixelSize: 11
											maximumLineCount: 1
											elide: Text.ElideRight
										}
									}
									FlatButton {
										Layout.preferredWidth: 28
										Layout.preferredHeight: 26
										//: "Ligar"
										label: qsTr("abratel_dial_call")
										showLabel: false
										iconSource: AppIcons.phone
										labelColor: mainItem.cGreen
										baseColor: "transparent"
										onClicked: mainItem.dial(contactRow.modelData.ramal)
									}
									FlatButton {
										id: contactMore
										Layout.preferredWidth: 24
										Layout.preferredHeight: 26
										//: "Mais opções"
										label: qsTr("abratel_contact_more")
										showLabel: false
										iconSource: AppIcons.verticalDots
										labelColor: mainItem.cMuted
										baseColor: "transparent"
										onClicked: {
											contactMenu.target = contactRow.modelData
											contactMenu.popup(contactMore, 0, contactMore.height)
										}
									}
								}
							}
							Text {
								anchors.centerIn: parent
								visible: contactsView.count === 0
								//: "Nenhum contato"
								text: qsTr("abratel_contacts_empty")
								color: mainItem.cMuted
								font.pixelSize: 12
							}
						}
						Rectangle {
							Layout.fillWidth: true
							Layout.preferredHeight: 1
							color: mainItem.cLine
						}
						// Add-contact form, collapsed to one row of buttons
						ColumnLayout {
							id: contactForm
							property bool expanded: false
							function show(name, number) {
								nameField.text = name || ""
								newNumberField.text = mainItem.ext(number || "")
								phoneField.text = ""
								whatsappField.text = ""
								emailField.text = ""
								expanded = true
								nameField.forceActiveFocus()
							}
							function saveContact() {
								var contact = mainItem.cleanContact({ nome: nameField.text, ramal: newNumberField.text, telefone: phoneField.text,
																	  whatsapp: whatsappField.text, email: emailField.text })
								if (!contact) {
									//: "Preencha o nome e o ramal"
									mainItem.say(qsTr("abratel_contact_missing_fields"), true)
									return
								}
								mainItem.saveOwnContact(contact)
								expanded = false
								mainItem.grabFocus()
							}
							Layout.fillWidth: true
							Layout.fillHeight: false
							Layout.margins: mainItem.pad
							spacing: 4
							SmallField {
								id: nameField
								objectName: "contactNameField"
								visible: contactForm.expanded
								Layout.fillWidth: true
								//: "Nome"
								placeholderText: qsTr("abratel_contact_name")
								onAccepted: newNumberField.forceActiveFocus()
							}
							SmallField {
								id: newNumberField
								visible: contactForm.expanded
								Layout.fillWidth: true
								//: "Ramal"
								placeholderText: qsTr("abratel_contact_number")
								onAccepted: contactForm.saveContact()
							}
							SmallField {
								id: phoneField
								visible: contactForm.expanded
								Layout.fillWidth: true
								//: "Telefone (opcional)"
								placeholderText: qsTr("abratel_contact_phone")
								onAccepted: contactForm.saveContact()
							}
							SmallField {
								id: whatsappField
								visible: contactForm.expanded
								Layout.fillWidth: true
								//: "WhatsApp (opcional)"
								placeholderText: qsTr("abratel_contact_whatsapp")
								onAccepted: contactForm.saveContact()
							}
							SmallField {
								id: emailField
								visible: contactForm.expanded
								Layout.fillWidth: true
								//: "E-mail (opcional)"
								placeholderText: qsTr("abratel_contact_email")
								onAccepted: contactForm.saveContact()
							}
							RowLayout {
								Layout.fillWidth: true
								Layout.fillHeight: false
								spacing: 6
								FlatButton {
									objectName: "contactNewButton"
									shrinkToFit: true
									Layout.fillWidth: true
									Layout.preferredWidth: 2
									Layout.preferredHeight: 28
									//: "Novo contato" / "Salvar"
									label: contactForm.expanded ? qsTr("abratel_contact_save") : qsTr("abratel_contact_new")
									onClicked: contactForm.expanded ? contactForm.saveContact() : contactForm.show("", "")
								}
								FlatButton {
									visible: contactForm.expanded
									Layout.fillWidth: true
									Layout.preferredWidth: 2
									Layout.preferredHeight: 28
									//: "Cancelar"
									label: qsTr("abratel_cancel")
									onClicked: {
										contactForm.expanded = false
										mainItem.grabFocus()
									}
								}
								// 69: only the icon (the word was cut, "Atualiz…", in the narrow window); the name shows on the
								// mouse and goes to the screen readers
								FlatButton {
									id: contactsRefreshButton
									objectName: "contactsRefreshButton"
									visible: !contactForm.expanded
									Layout.preferredWidth: 28
									Layout.preferredHeight: 28
									enabled: !mainItem.contactsLoading
									//: "Atualizar"
									label: qsTr("abratel_contacts_refresh")
									showLabel: false
									iconSource: AppIcons.reloadArrow
									onClicked: mainItem.fetchContacts(true)
									HoverHandler {
										id: contactsRefreshHover
									}
									ThemedTip {
										visible: contactsRefreshHover.hovered
										delay: 500
										popupType: Control.Popup.Item
										text: qsTr("abratel_contacts_refresh")
									}
								}
								// export / import of the user's own contacts
								FlatButton {
									id: contactsMoreButton
									visible: !contactForm.expanded
									Layout.preferredWidth: 28
									Layout.preferredHeight: 28
									//: "Exportar / importar"
									label: qsTr("abratel_contacts_export_import")
									showLabel: false
									iconSource: AppIcons.verticalDots
									onClicked: contactsFileMenu.popup(contactsMoreButton, 0, -contactsFileMenu.implicitHeight)
									ThemedMenu {
										id: contactsFileMenu
										popupType: Control.Popup.Item
										Control.MenuItem {
											//: "Exportar meus contatos"
											text: qsTr("abratel_contacts_export")
											onTriggered: exportDialog.open()
										}
										Control.MenuItem {
											//: "Importar contatos"
											text: qsTr("abratel_contacts_import")
											onTriggered: importDialog.open()
										}
									}
								}
								FlatButton {
									visible: !contactForm.expanded && mainItem.hiddenCount > 0
									Layout.fillWidth: true
									Layout.preferredWidth: 2
									Layout.preferredHeight: 28
									shrinkToFit: true
									//: "Ocultos (%1)"
									label: qsTr("abratel_contacts_hidden").arg(mainItem.hiddenCount)
									checked: mainItem.showHidden
									onClicked: mainItem.showHidden = !mainItem.showHidden
								}
							}
						}
					}
				}

				// ---------- Historico ----------
				Item {
					ListView {
						id: historyView
						anchors.fill: parent
						clip: true
						boundsBehavior: Flickable.StopAtBounds
						Control.ScrollBar.vertical: Control.ScrollBar {}
						model: CallHistoryProxy {
							initialDisplayItems: 60
							displayItemsStep: 60
						}
						delegate: Rectangle {
							id: historyRow
							property var entry: modelData
							property bool missed: entry.core.isMissed
							property bool outgoing: entry.core.isOutgoing
							property string number: UtilsCpp.getUsername(entry.core.remoteAddress)
							width: historyView.width
							height: 38
							// one row in two with a light grey background
							color: historyArea.containsMouse ? mainItem.cKey : index % 2 === 1 ? DefaultStyle.grey_100 : "transparent"
							MouseArea {
								id: historyArea
								anchors.fill: parent
								hoverEnabled: true
								onDoubleClicked: mainItem.dial(historyRow.number)
							}
							RowLayout {
								anchors.fill: parent
								anchors.leftMargin: mainItem.pad
								anchors.rightMargin: mainItem.pad
								spacing: 6
								// direction: outgoing (up-right), incoming (down-left), missed in red
								Text {
									Layout.preferredWidth: 14
									horizontalAlignment: Text.AlignHCenter
									text: historyRow.outgoing ? "↗" : "↙"
									color: historyRow.missed ? mainItem.cRed : historyRow.outgoing ? mainItem.cBrand : mainItem.cGreen
									font.pixelSize: 15
									font.weight: 700
									Accessible.name: historyRow.missed
													 //: "Perdida"
													 ? qsTr("abratel_history_missed")
													 //: "Feita" / "Recebida"
													 : historyRow.outgoing ? qsTr("abratel_history_outgoing") : qsTr("abratel_history_incoming")
								}
								ColumnLayout {
									Layout.fillWidth: true
									spacing: 0
									Text {
										Layout.fillWidth: true
										text: mainItem.contactName(historyRow.number).length > 0 ? mainItem.contactName(historyRow.number)
											  : mainItem.ext(historyRow.entry.core.displayName.length > 0 && historyRow.entry.core.displayName.indexOf("@") < 0
											  ? historyRow.entry.core.displayName : historyRow.number)
										color: historyRow.missed ? mainItem.cRed : mainItem.cText
										font.pixelSize: 13
										font.weight: 500
										maximumLineCount: 1
										elide: Text.ElideRight
									}
									Text {
										Layout.fillWidth: true
										text: mainItem.ext(historyRow.number) + "  ·  " + UtilsCpp.formatDate(historyRow.entry.core.date)
										color: mainItem.cMuted
										font.pixelSize: 11
										maximumLineCount: 1
										elide: Text.ElideRight
									}
								}
								// conversation time, or the status when the call was not answered
								Text {
									Layout.fillWidth: false
									objectName: "historyOutcome"
									text: mainItem.historyOutcome(historyRow.entry)
									color: historyRow.missed ? mainItem.cRed : mainItem.cMuted
									font.pixelSize: 11
									font.weight: 500
									maximumLineCount: 1
								}
								FlatButton {
									Layout.preferredWidth: 28
									Layout.preferredHeight: 26
									//: "Ligar"
									label: qsTr("abratel_dial_call")
									showLabel: false
									iconSource: AppIcons.phone
									labelColor: mainItem.cGreen
									baseColor: "transparent"
									onClicked: mainItem.dial(historyRow.number)
								}
							}
						}
						Text {
							anchors.centerIn: parent
							visible: historyView.count === 0
							//: "Nenhuma chamada"
							text: qsTr("abratel_history_empty")
							color: mainItem.cMuted
							font.pixelSize: 12
						}
					}
				}
				// ---------- Gravações (65): the recordings of the calls, played inside the app ----------
				// List "dd/mm/aaaa HH:MM — destino" (newest first) and a player: play / pause, a bar that shows where the
				// playback is (drag it to jump) and the speed (1x, 1,5x, 2x, 2,5x). Recordings are WAV since 65; the .mkv of
				// older versions are listed and played too.
				Item {
					id: recordingsTab
					objectName: "recordingsTab"
					property var files: []
					property string currentPath: ""
					property string currentTitle: ""
					property real speed: 1.0
					readonly property bool playing: player.playbackState === MediaPlayer.PlayingState
					function refresh() {
						files = UtilsCpp.abratelRecordings()
					}
					function toggle(f) {
						if (f.path === currentPath) {
							if (playing)
								player.pause()
							else
								player.play()
							return
						}
						currentPath = f.path
						currentTitle = f.title
						player.source = f.url
						player.playbackRate = speed
						player.play()
						console.info("[Abratel] gravações: tocando " + f.name)
					}
					function timeText(ms) {
						var s = Math.max(0, Math.floor(ms / 1000))
						var m = Math.floor(s / 60)
						s = s % 60
						return m + ":" + (s < 10 ? "0" : "") + s
					}
					function sizeText(bytes) {
						return bytes >= 1048576 ? (bytes / 1048576).toFixed(1).replace(".", ",") + " MB" : Math.max(1, Math.round(bytes / 1024)) + " KB"
					}
					Connections {
						target: tabs
						function onCurrentIndexChanged() {
							if (tabs.currentIndex === 3)
								recordingsTab.refresh()
						}
					}
					Connections {
						target: mainItem
						// a call stops the playback (the speaker is for the call)
						function onInCallChanged() {
							if (mainItem.inCall && recordingsTab.playing)
								player.pause()
						}
					}
					MediaPlayer {
						id: player
						audioOutput: AudioOutput {
							id: playerOutput
						}
						playbackRate: recordingsTab.speed
						onErrorOccurred: (error, errorString) => {
							console.warn("[Abratel] gravações: não tocou: " + errorString)
							//: "Não foi possível tocar esta gravação"
							mainItem.say(qsTr("abratel_recording_cannot_play"), true)
						}
					}
					ColumnLayout {
						anchors.fill: parent
						spacing: 0
						ListView {
							id: recordingsList
							objectName: "recordingsList"
							Layout.fillWidth: true
							Layout.fillHeight: true
							clip: true
							boundsBehavior: Flickable.StopAtBounds
							Control.ScrollBar.vertical: Control.ScrollBar {}
							model: recordingsTab.files
							delegate: Rectangle {
								id: recRow
								required property var modelData
								required property int index
								property bool current: modelData.path === recordingsTab.currentPath
								width: recordingsList.width
								height: 40
								color: current ? Qt.lighter(mainItem.cPick, 1.04) : recArea.containsMouse ? mainItem.cKey : index % 2 === 1 ? DefaultStyle.grey_100 : "transparent"
								MouseArea {
									id: recArea
									anchors.fill: parent
									hoverEnabled: true
									cursorShape: Qt.PointingHandCursor
									onClicked: recordingsTab.toggle(recRow.modelData)
								}
								RowLayout {
									anchors.fill: parent
									anchors.leftMargin: mainItem.pad
									anchors.rightMargin: 4
									spacing: 4
									ColumnLayout {
										Layout.fillWidth: true
										spacing: 0
										Text {
											Layout.fillWidth: true
											text: recRow.modelData.title
											Accessible.name: text
											color: recRow.current ? mainItem.cBrand : mainItem.cText
											font.pixelSize: 12
											font.weight: recRow.current ? 700 : 500
											elide: Text.ElideRight
											maximumLineCount: 1
										}
										Text {
											Layout.fillWidth: true
											text: recordingsTab.sizeText(recRow.modelData.size) + (recRow.current && player.duration > 0 ? "  ·  " + recordingsTab.timeText(player.duration) : "")
											color: mainItem.cMuted
											font.pixelSize: 10
											elide: Text.ElideRight
											maximumLineCount: 1
										}
									}
									FlatButton {
										Layout.preferredWidth: 28
										Layout.preferredHeight: 26
										//: "Ouvir" / "Pausar"
										label: recRow.current && recordingsTab.playing ? qsTr("abratel_recording_pause") : qsTr("abratel_recording_play")
										showLabel: false
										iconSource: recRow.current && recordingsTab.playing ? AppIcons.pauseFill : AppIcons.playFill
										labelColor: mainItem.cBrand
										baseColor: "transparent"
										onClicked: recordingsTab.toggle(recRow.modelData)
									}
								}
							}
							Text {
								anchors.centerIn: parent
								visible: recordingsList.count === 0
								//: "Nenhuma gravação"
								text: qsTr("abratel_recordings_empty")
								color: mainItem.cMuted
								font.pixelSize: 12
							}
						}
						// player of the recording chosen in the list
						Rectangle {
							objectName: "recordingPlayer"
							visible: recordingsTab.currentPath.length > 0
							Layout.fillWidth: true
							Layout.preferredHeight: playerColumn.implicitHeight + 12
							color: DefaultStyle.grey_100
							Rectangle {
								width: parent.width
								height: 1
								color: mainItem.cLine
							}
							ColumnLayout {
								id: playerColumn
								anchors.left: parent.left
								anchors.right: parent.right
								anchors.top: parent.top
								anchors.margins: 6
								spacing: 4
								Text {
									Layout.fillWidth: true
									text: recordingsTab.currentTitle
									color: mainItem.cText
									font.pixelSize: 11
									font.weight: 700
									elide: Text.ElideRight
									maximumLineCount: 1
								}
								RowLayout {
									Layout.fillWidth: true
									spacing: 4
									FlatButton {
										objectName: "recordingPlayPause"
										Layout.preferredWidth: 30
										Layout.preferredHeight: 28
										//: "Tocar" / "Pausar"
										label: recordingsTab.playing ? qsTr("abratel_recording_pause") : qsTr("abratel_recording_play")
										showLabel: false
										iconSource: recordingsTab.playing ? AppIcons.pauseFill : AppIcons.playFill
										baseColor: mainItem.cBrand
										labelColor: DefaultStyle.grey_0
										onClicked: recordingsTab.playing ? player.pause() : player.play()
									}
									// where the playback is; dragging it jumps (the lighter part is what is already loaded)
									Control.Slider {
										id: seekBar
										objectName: "recordingSeek"
										Layout.fillWidth: true
										Layout.preferredHeight: 22
										from: 0
										to: Math.max(1, player.duration)
										enabled: player.seekable
										Connections {
											target: player
											function onPositionChanged() {
												if (!seekBar.pressed)
													seekBar.value = player.position
											}
										}
										//: "Posição da gravação"
										Accessible.name: qsTr("abratel_recording_position")
										onMoved: player.setPosition(value)
										background: Rectangle {
											x: seekBar.leftPadding
											y: seekBar.topPadding + seekBar.availableHeight / 2 - height / 2
											width: seekBar.availableWidth
											height: 5
											radius: 2
											color: DefaultStyle.main2_200
											Rectangle {
												width: Math.max(0, Math.min(1, player.bufferProgress)) * parent.width
												height: parent.height
												radius: 2
												color: DefaultStyle.main2_300
											}
											Rectangle {
												width: seekBar.visualPosition * parent.width
												height: parent.height
												radius: 2
												color: mainItem.cBrand
											}
										}
										handle: Rectangle {
											x: seekBar.leftPadding + seekBar.visualPosition * (seekBar.availableWidth - width)
											y: seekBar.topPadding + seekBar.availableHeight / 2 - height / 2
											width: 12
											height: 12
											radius: 6
											color: mainItem.cBrand
										}
									}
									Text {
										objectName: "recordingTime"
										text: recordingsTab.timeText(seekBar.pressed ? seekBar.value : player.position) + " / " + recordingsTab.timeText(player.duration)
										Accessible.name: text
										color: mainItem.cMuted
										font.pixelSize: 10
									}
								}
								RowLayout {
									Layout.fillWidth: true
									spacing: 4
									Repeater {
										model: [{ t: "1x", v: 1.0 }, { t: "1,5x", v: 1.5 }, { t: "2x", v: 2.0 }, { t: "2,5x", v: 2.5 }]
										FlatButton {
											required property var modelData
											Layout.fillWidth: true
											Layout.preferredWidth: 1
											Layout.preferredHeight: 24
											label: modelData.t
											labelSize: 11
											baseColor: DefaultStyle.grey_0
											checked: Math.abs(recordingsTab.speed - modelData.v) < 0.01
											//: "Velocidade %1"
											Accessible.name: qsTr("abratel_recording_speed").arg(modelData.t)
											onClicked: {
												recordingsTab.speed = modelData.v
												player.playbackRate = modelData.v
											}
										}
									}
								}
							}
						}
						RowLayout {
							Layout.fillWidth: true
							Layout.fillHeight: false
							Layout.margins: mainItem.pad
							spacing: 6
							FlatButton {
								Layout.fillWidth: true
								Layout.preferredHeight: 28
								//: "Abrir a pasta"
								label: qsTr("abratel_recordings_open_folder")
								labelSize: 11
								onClicked: Qt.openUrlExternally("file:///" + UtilsCpp.getCaptureDirpaths().replace(/\\/g, "/"))
							}
						}
					}
				}
			}

			// ---------- Contas: the Abratel account (no details) and, from older versions, the SIP accounts added by hand.
			//            65: a click on an account changes the name shown on this computer; each account can be removed
			//            (after a confirmation); "Adicionar conta" only takes an Abratel activation link (no SIP form). ----------
			Rectangle {
				id: accountsPanel
				objectName: "accountsPanel"
				anchors.fill: parent
				visible: false
				color: DefaultStyle.grey_0
				// "" = list, "add" = activation, "rename" = name shown, "remove" = confirmation
				property string mode: ""
				property var target: null
				// (kept for older callers)
				readonly property bool adding: mode === "add"
				onVisibleChanged: mainItem.grabFocus()
				function open() {
					mainItem.closePanels()
					mode = ""
					target = null
					visible = true
				}
				function startAdding() {
					activationLink.text = ""
					activationError.text = ""
					mode = "add"
					activationFocus.restart()
				}
				function startRename(acc) {
					target = acc
					renameField.text = mainItem.accountLabel(acc)
					mode = "rename"
					renameFocus.restart()
				}
				function startRemove(acc) {
					target = acc
					mode = "remove"
				}
				function activate() {
					var link = activationLink.text.trim()
					if (link.length === 0) {
						//: "Cole o link de ativação"
						activationError.text = qsTr("abratel_activation_paste")
						return
					}
					// the full "abratelphone-config:https://..." link (or any "<app>-config:") as well as the bare URL
					link = link.replace(/^[a-z0-9.+-]+-config:(\/\/)?/i, "")
					if (!/^[a-z][a-z0-9+.-]*:\/\//i.test(link))
						link = "https://" + link
					if (!/^https:\/\/([a-z0-9-]+\.)*abratel\.com\.br\//i.test(link)) {
						//: "Este não é um link de ativação da Abratel"
						activationError.text = qsTr("abratel_activation_not_abratel")
						return
					}
					console.info("[Abratel] contas: ativação por link colado")
					//: "Ativando... o aplicativo reinicia sozinho"
					activationError.text = qsTr("abratel_activation_working")
					UtilsCpp.useFetchConfig(link)
				}
				function removeTarget() {
					var acc = target
					if (!acc || !acc.core) {
						mode = ""
						return
					}
					var info = mainItem.manualInfo(acc)
					console.info("[Abratel] contas: removendo uma conta" + (info ? " (adicionada à mão)" : " (da ativação Abratel)"))
					mainItem.setCustomName(acc, "")
					// other accounts of the Abratel activation (not added by hand) that stay
					var otherAbratel = 0
					for (var i = 0; i < accountProxy.count; ++i) {
						var a = accountProxy.getAt(i)
						if (a && a.core && a !== acc && mainItem.accountKey(a) !== mainItem.accountKey(acc) && !mainItem.manualInfo(a))
							otherAbratel++
					}
					if (info)
						mainItem.forgetManualAccount(info)
					else if (otherAbratel === 0) {
						// the last account of the activation: its support key, contacts URL and downloaded list go too
						UtilsCpp.abratelForgetActivation()
						recentStore.serverContacts = ""
						recentStore.invalidKey = ""
					}
					acc.core.removeAccount()
					target = null
					mode = ""
					//: "Conta removida"
					mainItem.say(qsTr("abratel_account_removed"), false)
				}
				Timer {
					id: activationFocus
					interval: 200
					onTriggered: activationLink.forceActiveFocus()
				}
				Timer {
					id: renameFocus
					interval: 200
					onTriggered: {
						renameField.forceActiveFocus()
						renameField.selectAll()
					}
				}
				ColumnLayout {
					anchors.fill: parent
					anchors.margins: mainItem.pad
					spacing: 6
					Text {
						Layout.fillWidth: true
						//: "Contas" / "Adicionar conta" / "Nome da conta" / "Remover conta"
						text: accountsPanel.mode === "add" ? qsTr("abratel_account_add")
							  : accountsPanel.mode === "rename" ? qsTr("abratel_account_rename_title")
							  : accountsPanel.mode === "remove" ? qsTr("abratel_account_remove_title")
							  : qsTr("abratel_menu_accounts")
						color: mainItem.cText
						font.pixelSize: 14
						font.weight: 700
					}
					ListView {
						id: accountsList
						visible: accountsPanel.mode === ""
						Layout.fillWidth: true
						Layout.fillHeight: true
						clip: true
						spacing: 4
						boundsBehavior: Flickable.StopAtBounds
						model: accountProxy
						delegate: Rectangle {
							id: accountRow
							property var acc: modelData
							property var info: mainItem.manualInfo(acc)
							// the warning only when the server really refused the key of this computer (Abratel account)
							property bool warn: info === null && mainItem.keyInvalid
							objectName: "accountRow"
							width: accountsList.width
							height: rowColumn.implicitHeight + 12
							radius: 6
							color: rowArea.containsMouse ? DefaultStyle.hover(mainItem.cKey, 1.03) : mainItem.cKey
							MouseArea {
								id: rowArea
								anchors.fill: parent
								hoverEnabled: true
								cursorShape: Qt.PointingHandCursor
								onClicked: accountsPanel.startRename(accountRow.acc)
							}
							ColumnLayout {
								id: rowColumn
								anchors.left: parent.left
								anchors.right: parent.right
								anchors.verticalCenter: parent.verticalCenter
								anchors.leftMargin: 8
								anchors.rightMargin: 4
								spacing: 4
								RowLayout {
									Layout.fillWidth: true
									spacing: 5
									StatusBadge {
										Layout.preferredWidth: 14
										Layout.preferredHeight: 14
										level: mainItem.accountStatus(accountRow.acc).level
									}
									ColumnLayout {
										Layout.fillWidth: true
										spacing: 0
										Text {
											Layout.fillWidth: true
											text: mainItem.accountLabel(accountRow.acc)
											//: "%1 (clique para mudar o nome)"
											Accessible.name: qsTr("abratel_account_click_to_rename").arg(text)
											Accessible.role: Accessible.Button
											Accessible.onPressAction: accountsPanel.startRename(accountRow.acc)
											color: mainItem.cText
											font.pixelSize: 13
											font.weight: 500
											// (69: two lines in the narrow window instead of "Ramal 928 · A…")
											wrapMode: Text.WordWrap
											maximumLineCount: 2
											elide: Text.ElideRight
										}
										Text {
											Layout.fillWidth: true
											// only the accounts added by hand show their details
											text: (accountRow.info ? accountRow.info.usuario + "@" + accountRow.info.servidor + "  ·  " : "")
												  + mainItem.accountStatus(accountRow.acc).brief
											color: mainItem.cMuted
											font.pixelSize: 11
											wrapMode: Text.WordWrap
											maximumLineCount: 2
											elide: Text.ElideRight
										}
									}
									FlatButton {
										Layout.preferredWidth: 22
										Layout.preferredHeight: 26
										//: "Reconectar"
										label: qsTr("abratel_reconnect")
										showLabel: false
										iconSource: AppIcons.reloadArrow
										labelColor: mainItem.cMuted
										baseColor: "transparent"
										enabled: !mainItem.reconnecting
										onClicked: mainItem.reconnect(accountRow.acc)
									}
									FlatButton {
										visible: accountProxy.count > 1
										Layout.preferredWidth: 50
										Layout.preferredHeight: 26
										baseColor: DefaultStyle.grey_0
										//: "Padrão" (conta usada para ligar)
										label: qsTr("abratel_account_default")
										labelSize: 11
										checked: accountRow.acc && accountRow.acc.core && accountRow.acc.core.isDefaultAccount
										onClicked: accountRow.acc.core.lSetDefaultAccount()
									}
									FlatButton {
										objectName: "accountRemoveButton"
										Layout.preferredWidth: 22
										Layout.preferredHeight: 26
										//: "Remover conta"
										label: qsTr("abratel_account_remove")
										showLabel: false
										iconSource: AppIcons.trashCan
										labelColor: mainItem.cMuted
										baseColor: "transparent"
										onClicked: accountsPanel.startRemove(accountRow.acc)
									}
								}
								// key refused by the server: this computer has to be activated again
								RowLayout {
									visible: accountRow.warn
									Layout.fillWidth: true
									spacing: 4
									Text {
										objectName: "accountKeyWarning"
										Layout.fillWidth: true
										//: "Este aparelho precisa ser ativado novamente pelo portal."
										text: qsTr("abratel_key_invalid")
										Accessible.name: text
										color: mainItem.cRed
										font.pixelSize: 11
										wrapMode: Text.WordWrap
									}
									FlatButton {
										Layout.preferredHeight: 24
										//: "Ativar"
										label: qsTr("abratel_activate")
										labelSize: 11
										baseColor: mainItem.cBrand
										labelColor: DefaultStyle.grey_0
										onClicked: accountsPanel.startAdding()
									}
								}
							}
						}
					}
					// --- "Adicionar conta": Abratel activation only (link from the e-mail / portal) ---
					Text {
						visible: accountsPanel.mode === "add"
						Layout.fillWidth: true
						//: "Cole aqui o link de ativação que chegou por e-mail (ou gere um novo no portal: Ramais › Mais opções › Onde usar)."
						text: qsTr("abratel_account_add_hint")
						color: mainItem.cText
						font.pixelSize: 11
						wrapMode: Text.WordWrap
					}
					SmallField {
						id: activationLink
						objectName: "accountActivationLink"
						visible: accountsPanel.mode === "add"
						Layout.fillWidth: true
						//: "Link de ativação"
						placeholderText: qsTr("abratel_activation_link")
						Accessible.name: placeholderText
						onAccepted: accountsPanel.activate()
					}
					Text {
						id: activationError
						visible: accountsPanel.mode === "add" && text.length > 0
						Layout.fillWidth: true
						color: text === qsTr("abratel_activation_working") ? mainItem.cMuted : mainItem.cRed
						font.pixelSize: 11
						wrapMode: Text.WordWrap
					}
					// --- name shown on this computer ---
					Text {
						visible: accountsPanel.mode === "rename"
						Layout.fillWidth: true
						//: "Nome que aparece neste computador (na linha de baixo e nas contas). Não muda nada no ramal."
						text: qsTr("abratel_account_rename_hint")
						color: mainItem.cMuted
						font.pixelSize: 11
						wrapMode: Text.WordWrap
					}
					SmallField {
						id: renameField
						objectName: "accountRenameField"
						visible: accountsPanel.mode === "rename"
						Layout.fillWidth: true
						maximumLength: 40
						//: "Nome da conta"
						placeholderText: qsTr("abratel_account_name")
						Accessible.name: placeholderText
						onAccepted: {
							mainItem.setCustomName(accountsPanel.target, text)
							accountsPanel.mode = ""
						}
					}
					// --- remove: confirmation ---
					Text {
						objectName: "accountRemoveQuestion"
						visible: accountsPanel.mode === "remove"
						Layout.fillWidth: true
						//: "Remover a conta \"%1\" deste computador? ..."
						text: qsTr("abratel_account_remove_question").arg(accountsPanel.target ? mainItem.accountLabel(accountsPanel.target) : "")
						Accessible.name: text
						color: mainItem.cText
						font.pixelSize: 12
						wrapMode: Text.WordWrap
					}
					Item {
						visible: accountsPanel.mode !== ""
						Layout.fillHeight: true
					}
					ResendBox {
						visible: accountsPanel.mode === ""
						Layout.fillWidth: true
						context: "accounts"
					}
					RowLayout {
						Layout.fillWidth: true
						Layout.fillHeight: false
						spacing: 6
						FlatButton {
							objectName: "accountsMainButton"
							Layout.fillWidth: true
							Layout.preferredWidth: 1
							Layout.preferredHeight: 28
							baseColor: accountsPanel.mode === "remove" ? mainItem.cRed : accountsPanel.mode !== "" ? mainItem.cBrand : DefaultStyle.grey_100
							labelColor: accountsPanel.mode !== "" ? DefaultStyle.grey_0 : DefaultStyle.main2_700
							//: "Adicionar conta" / "Ativar" / "Salvar" / "Remover"
							label: accountsPanel.mode === "add" ? qsTr("abratel_activate")
								   : accountsPanel.mode === "rename" ? qsTr("abratel_contact_save")
								   : accountsPanel.mode === "remove" ? qsTr("abratel_account_remove_confirm")
								   : qsTr("abratel_account_add")
							onClicked: {
								if (accountsPanel.mode === "add")
									accountsPanel.activate()
								else if (accountsPanel.mode === "rename") {
									mainItem.setCustomName(accountsPanel.target, renameField.text)
									accountsPanel.mode = ""
								} else if (accountsPanel.mode === "remove")
									accountsPanel.removeTarget()
								else
									accountsPanel.startAdding()
							}
						}
						FlatButton {
							Layout.fillWidth: true
							Layout.preferredWidth: 1
							Layout.preferredHeight: 28
							//: "Cancelar" / "Fechar"
							label: accountsPanel.mode !== "" ? qsTr("abratel_cancel") : qsTr("abratel_close")
							onClicked: {
								if (accountsPanel.mode !== "")
									accountsPanel.mode = ""
								else
									accountsPanel.visible = false
							}
						}
					}
				}
			}

			// ---------- Atalhos: quick registration (Nome / Número / Tipo / on-off), like the MicroSIP dialog ----------
			Rectangle {
				id: shortcutsPanel
				anchors.fill: parent
				visible: false
				color: DefaultStyle.grey_0
				onVisibleChanged: mainItem.grabFocus()
				function open() {
					shortcutEdit.clear()
					var all = mainItem.allShortcuts
					for (var i = 0; i < all.length; ++i)
						shortcutEdit.append({ fixo: all[i].fixo, nome: all[i].nome, numero: all[i].numero, tipo: all[i].tipo, ativo: all[i].ativo })
					mainItem.closePanels()
					visible = true
				}
				function addRow() {
					var at = shortcutEdit.count
					for (var i = 0; i < shortcutEdit.count; ++i) {
						if (shortcutEdit.get(i).fixo.length > 0) {
							at = i
							break
						}
					}
					shortcutEdit.insert(at, { fixo: "", nome: "", numero: "", tipo: "ligar", ativo: true })
					shortcutsList.positionViewAtIndex(at, ListView.Contain)
				}
				function save() {
					var user = []
					var off = []
					for (var i = 0; i < shortcutEdit.count; ++i) {
						var r = shortcutEdit.get(i)
						if (r.fixo.length > 0) {
							if (!r.ativo)
								off.push(r.fixo)
							continue
						}
						var nome = r.nome.trim()
						var numero = r.numero.trim()
						if (numero.length === 0)
							continue
						user.push({ nome: nome.length > 0 ? nome : numero, numero: numero, tipo: r.tipo, ativo: r.ativo })
					}
					recentStore.shortcuts = JSON.stringify(user)
					recentStore.builtinOff = off.join(",")
					visible = false
				}
				ListModel {
					id: shortcutEdit
				}
				ColumnLayout {
					anchors.fill: parent
					anchors.margins: mainItem.pad
					spacing: 6
					Text {
						Layout.fillWidth: true
						//: "Atalhos"
						text: qsTr("abratel_menu_shortcuts")
						color: mainItem.cText
						font.pixelSize: 14
						font.weight: 700
					}
					Text {
						Layout.fillWidth: true
						//: "Nome, número e tipo: Ligar (disca) ou DTMF (envia os tons na chamada). Desmarque para esconder."
						text: qsTr("abratel_shortcuts_hint")
						color: mainItem.cMuted
						font.pixelSize: 10
						wrapMode: Text.WordWrap
					}
					ListView {
						id: shortcutsList
						Layout.fillWidth: true
						Layout.fillHeight: true
						clip: true
						spacing: 4
						boundsBehavior: Flickable.StopAtBounds
						Control.ScrollBar.vertical: Control.ScrollBar {}
						model: shortcutEdit
						delegate: RowLayout {
							id: shortcutRow
							required property int index
							required property string fixo
							required property string nome
							required property string numero
							required property string tipo
							required property bool ativo
							width: shortcutsList.width
							spacing: 4
							Tick {
								checked: shortcutRow.ativo
								//: "Ativo"
								name: qsTr("abratel_shortcut_enabled") + " " + shortcutRow.nome
								onToggled: shortcutEdit.setProperty(shortcutRow.index, "ativo", !shortcutRow.ativo)
							}
							SmallField {
								Layout.fillWidth: true
								enabled: shortcutRow.fixo.length === 0
								text: shortcutRow.nome
								//: "Nome"
								placeholderText: qsTr("abratel_contact_name")
								onTextEdited: shortcutEdit.setProperty(shortcutRow.index, "nome", text)
							}
							SmallField {
								Layout.preferredWidth: 50
								enabled: shortcutRow.fixo.length === 0
								text: shortcutRow.numero
								//: "Número"
								placeholderText: qsTr("abratel_shortcut_number")
								onTextEdited: shortcutEdit.setProperty(shortcutRow.index, "numero", text)
							}
							FlatButton {
								Layout.preferredWidth: 56
								Layout.preferredHeight: 26
								labelSize: 10
								enabled: shortcutRow.fixo.length === 0
								//: "Ligar" / "Tons DTMF"
								label: shortcutRow.tipo === "dtmf" ? qsTr("abratel_shortcut_type_dtmf") : qsTr("abratel_shortcut_type_call")
								onClicked: shortcutEdit.setProperty(shortcutRow.index, "tipo", shortcutRow.tipo === "dtmf" ? "ligar" : "dtmf")
							}
							FlatButton {
								Layout.preferredWidth: 24
								Layout.preferredHeight: 26
								enabled: shortcutRow.fixo.length === 0
								opacity: shortcutRow.fixo.length === 0 ? 1 : 0
								//: "Excluir"
								label: qsTr("abratel_contact_delete")
								showLabel: false
								iconSource: AppIcons.trashCan
								labelColor: mainItem.cMuted
								baseColor: "transparent"
								onClicked: shortcutEdit.remove(shortcutRow.index)
							}
						}
					}
					FlatButton {
						Layout.fillWidth: true
						Layout.preferredHeight: 28
						//: "Adicionar atalho"
						label: qsTr("abratel_shortcut_add")
						onClicked: shortcutsPanel.addRow()
					}
					RowLayout {
						Layout.fillWidth: true
						Layout.fillHeight: false
						spacing: 6
						FlatButton {
							Layout.fillWidth: true
							Layout.preferredWidth: 1
							Layout.preferredHeight: 28
							baseColor: mainItem.cBrand
							labelColor: DefaultStyle.grey_0
							//: "Salvar"
							label: qsTr("abratel_contact_save")
							onClicked: shortcutsPanel.save()
						}
						FlatButton {
							Layout.fillWidth: true
							Layout.preferredWidth: 1
							Layout.preferredHeight: 28
							//: "Cancelar"
							label: qsTr("abratel_cancel")
							onClicked: shortcutsPanel.visible = false
						}
					}
				}
			}

			// ---------- Sobre (65): version of the app, build, Linphone base / SDK, licence (GPLv3) and source code ----------
			Rectangle {
				id: aboutPanel
				objectName: "aboutPanel"
				anchors.fill: parent
				visible: false
				color: DefaultStyle.grey_0
				property var info: ({})
				onVisibleChanged: mainItem.grabFocus()
				function open() {
					mainItem.closePanels()
					info = UtilsCpp.abratelAboutInfo()
					visible = true
				}
				Keys.onEscapePressed: visible = false
				FlatButton {
					id: aboutClose
					anchors.left: parent.left
					anchors.right: parent.right
					anchors.bottom: parent.bottom
					anchors.margins: mainItem.pad
					height: 28
					label: qsTr("abratel_close")
					onClicked: aboutPanel.visible = false
				}
				Flickable {
					id: aboutFlick
					anchors.left: parent.left
					anchors.right: parent.right
					anchors.top: parent.top
					anchors.bottom: aboutClose.top
					anchors.margins: mainItem.pad
					contentWidth: width
					contentHeight: aboutColumn.implicitHeight
					clip: true
					boundsBehavior: Flickable.StopAtBounds
					Control.ScrollBar.vertical: Control.ScrollBar {}
					ColumnLayout {
						id: aboutColumn
						width: aboutFlick.width
						spacing: 6
						Text {
							Layout.fillWidth: true
							//: "Sobre"
							text: qsTr("abratel_menu_about")
							color: mainItem.cText
							font.pixelSize: 14
							font.weight: 700
						}
						Image {
							Layout.alignment: Qt.AlignHCenter
							Layout.topMargin: 4
							Layout.preferredWidth: 56
							Layout.preferredHeight: 56
							sourceSize.width: 56
							sourceSize.height: 56
							fillMode: Image.PreserveAspectFit
							source: AppIcons.splashscreenLogo
						}
						Text {
							objectName: "aboutVersion"
							Layout.fillWidth: true
							horizontalAlignment: Text.AlignHCenter
							text: applicationName + " " + (aboutPanel.info.version || "")
							Accessible.name: text
							color: mainItem.cText
							font.pixelSize: 16
							font.weight: 700
							wrapMode: Text.WordWrap
						}
						Text {
							Layout.fillWidth: true
							horizontalAlignment: Text.AlignHCenter
							//: "Compilado em %1"
							text: qsTr("abratel_about_built").arg(aboutPanel.info.date || "—")
								  + (aboutPanel.info.commit ? "\n" + qsTr("abratel_about_commit").arg(aboutPanel.info.commit) : "")
							Accessible.name: text
							color: mainItem.cMuted
							font.pixelSize: 11
							wrapMode: Text.WordWrap
						}
					}
				}
			}

			// ---------- Suporte: a message to the Abratel (opens a ticket). 65: name and e-mail of who asks are required;
			//            the configuration (without passwords), the log of the app, the accounts and the last 30 numbers
			//            dialed go along silently (POST /app/suporte). ----------
			Rectangle {
				id: supportPanel
				objectName: "supportPanel"
				anchors.fill: parent
				visible: false
				color: DefaultStyle.grey_0
				property bool sending: false
				property string result: ""
				property bool resultIsError: false
				property bool offerPortal: false
				function open() {
					mainItem.closePanels()
					//: "Suporte do Abratel Phone - Ramal %1"
					supportSubject.text = qsTr("abratel_support_subject_default").arg(mainItem.extension)
					supportMessage.text = ""
					supportName.text = recentStore.supportName
					supportEmail.text = recentStore.supportEmail
					supportPhone.text = recentStore.supportPhone
					result = ""
					offerPortal = false
					sending = false
					supportLogTick.checked = false
					visible = true
					supportFocus.restart()
				}
				// (after the menu closes and gives the focus back)
				Timer {
					id: supportFocus
					interval: 250
					onTriggered: supportMessage.forceActiveFocus()
				}
				function finish(text, isError, portal) {
					sending = false
					result = text
					resultIsError = isError
					offerPortal = portal === true
				}
				function validEmail(e) {
					return /^[^\s@]+@[^\s@]+\.[^\s@]{2,}$/.test(e)
				}
				function send() {
					if (supportMessage.text.trim().length === 0) {
						//: "Escreva a mensagem"
						finish(qsTr("abratel_support_missing_message"), true)
						supportMessage.forceActiveFocus()
						return
					}
					if (supportName.text.trim().length < 2) {
						//: "Informe o seu nome"
						finish(qsTr("abratel_support_missing_name"), true)
						supportName.forceActiveFocus()
						return
					}
					if (!validEmail(supportEmail.text.trim())) {
						//: "Informe um e-mail válido para a resposta"
						finish(qsTr("abratel_support_bad_email"), true)
						supportEmail.forceActiveFocus()
						return
					}
					recentStore.supportName = supportName.text.trim()
					recentStore.supportEmail = supportEmail.text.trim()
					recentStore.supportPhone = supportPhone.text.trim()
					sending = true
					result = ""
					// (a moment later, so that "Enviando..." is on the screen before the files are read)
					sendLater.restart()
				}
				Timer {
					id: sendLater
					interval: 60
					onTriggered: supportPanel.doSend()
				}
				function doSend() {
					// (the data are read here, on the click: the logs of right now; 68: the log only if asked, see
					// the tick "Enviar também o registro (log)", and then only its last ~300 KB)
					var d = UtilsCpp.abratelSupportData(true, supportLogTick.checked)
					if (!d.chave || String(d.chave).length === 0) {
						//: "Esta ativação não tem a chave do suporte. Ative este aparelho novamente pelo portal e tente novamente."
						finish(qsTr("abratel_support_no_key"), true, true)
						return
					}
					var anexos = []
					if (d.config && d.config.length > 0)
						anexos.push({ nome: "linphonerc.txt", conteudo: d.config, tipo: "text/plain" })
					if (supportLogTick.checked && d.log && d.log.length > 0)
						anexos.push({ nome: "app.log", conteudo: d.log, tipo: "text/plain" })
					var contas = UtilsCpp.abratelAccountsInfo().map(function (c) {
						var label = ""
						for (var i = 0; i < accountProxy.count; ++i) {
							var a = accountProxy.getAt(i)
							if (a && a.core && mainItem.accountKey(a) === String(c.identidade).toLowerCase())
								label = mainItem.accountLabel(a)
						}
						return { nome: label.length > 0 ? label : String(c.nome || c.usuario), usuario: c.usuario, dominio: c.dominio, registrado: c.registrado }
					})
					var body = {
						chave: d.chave,
						plataforma: "windows",
						assunto: supportSubject.text.trim(),
						mensagem: supportMessage.text.trim(),
						contato: { nome: supportName.text.trim(), email: supportEmail.text.trim(), telefone: supportPhone.text.trim() },
						info: {
							ramal: mainItem.extension,
							app: Qt.application.version,
							versao: Qt.application.version,
							windows: d.windows,
							rede: d.rede,
							registrado: mainItem.registered,
							contas: contas,
							discados: UtilsCpp.abratelLastDialed(30)
						},
						enviarConfig: true,
						anexos: anexos
					}
					if (body.contato.telefone.length === 0)
						delete body.contato.telefone
					var url = d.url && String(d.url).length > 0 ? String(d.url) : "https://portal.abratel.com.br/app/suporte"
					console.info("[Abratel] suporte: log " + (supportLogTick.checked ? "marcado" : "não marcado (não lido nem enviado)"))
					console.info("[Abratel] suporte: enviando (" + anexos.length + " anexo(s): " + anexos.map(function (a) { return a.nome + " " + Math.round(a.conteudo.length * 3 / 4) + " bytes" }).join(", ")
								 + "; " + body.info.discados.length + " número(s) discado(s), " + contas.length + " conta(s))")
					var xhr = new XMLHttpRequest()
					xhr.onreadystatechange = function () {
						if (xhr.readyState !== XMLHttpRequest.DONE)
							return
						var numero = ""
						var erro = ""
						var ok = false
						try {
							var r = JSON.parse(xhr.responseText)
							ok = r.ok === true || (r.ok === undefined && xhr.status >= 200 && xhr.status < 300)
							numero = String(r.numero || (r.ticket && r.ticket.numero) || "")
							erro = mainItem.fixText(r.erro || r.error || r.message || "")
						} catch (e) {
							ok = false
						}
						console.info("[Abratel] suporte: resposta HTTP " + xhr.status + (numero ? ", chamado " + numero : ""))
						if (ok && xhr.status >= 200 && xhr.status < 300)
							//: "Chamado nº %1 aberto. A Abratel vai responder em breve."
							supportPanel.finish(numero.length > 0 ? qsTr("abratel_support_sent").arg(numero) : qsTr("abratel_support_sent_no_number"), false)
						else if (xhr.status === 401 || xhr.status === 403) {
							mainItem.markKeyInvalid(true)
							//: "Este aparelho precisa ser ativado novamente pelo portal."
							supportPanel.finish(erro.length > 0 ? erro : qsTr("abratel_key_invalid"), true, true)
						} else if (erro.length > 0)
							supportPanel.finish(erro, true)
						else
							//: "Não foi possível enviar (%1). Tente novamente."
							supportPanel.finish(qsTr("abratel_support_failed").arg(xhr.status > 0 ? "HTTP " + xhr.status : qsTr("abratel_support_no_network")), true)
					}
					xhr.open("POST", url)
					xhr.setRequestHeader("Content-Type", "application/json")
					xhr.setRequestHeader("Accept", "application/json")
					xhr.send(JSON.stringify(body))
				}
				Flickable {
					id: supportFlick
					anchors.fill: parent
					anchors.margins: mainItem.pad
					contentWidth: width
					contentHeight: supportColumn.implicitHeight
					clip: true
					boundsBehavior: Flickable.StopAtBounds
					Control.ScrollBar.vertical: Control.ScrollBar {}
					ColumnLayout {
						id: supportColumn
						width: supportFlick.width
						spacing: 5
						Text {
							Layout.fillWidth: true
							//: "Suporte"
							text: qsTr("abratel_menu_support")
							color: mainItem.cText
							font.pixelSize: 14
							font.weight: 700
						}
						SmallField {
							id: supportSubject
							objectName: "supportSubject"
							Layout.fillWidth: true
							//: "Assunto"
							placeholderText: qsTr("abratel_support_subject")
							Accessible.name: placeholderText
						}
						Control.TextArea {
							id: supportMessage
							objectName: "supportMessage"
							Layout.fillWidth: true
							Layout.preferredHeight: 90
							wrapMode: TextEdit.Wrap
							font.pixelSize: 12
							color: DefaultStyle.main2_700
							//: "Descreva o problema"
							placeholderText: qsTr("abratel_support_message")
							placeholderTextColor: DefaultStyle.main2_400
							Accessible.name: placeholderText
							// 68: Tab goes to the next field and Shift+Tab to the previous one (a TextArea would
							// write a tab character)
							Keys.onTabPressed: supportName.forceActiveFocus(Qt.TabFocusReason)
							Keys.onBacktabPressed: supportSubject.forceActiveFocus(Qt.BacktabFocusReason)
							background: Rectangle {
								radius: 5
								color: DefaultStyle.grey_0
								border.width: 1
								border.color: supportMessage.activeFocus ? DefaultStyle.main1_500_main : DefaultStyle.main2_200
							}
						}
						SmallField {
							id: supportName
							objectName: "supportName"
							Layout.fillWidth: true
							//: "Seu nome *"
							placeholderText: qsTr("abratel_support_name")
							Accessible.name: placeholderText
							KeyNavigation.tab: supportEmail
						}
						SmallField {
							id: supportEmail
							objectName: "supportEmail"
							Layout.fillWidth: true
							inputMethodHints: Qt.ImhEmailCharactersOnly
							//: "Seu e-mail (para a resposta) *"
							placeholderText: qsTr("abratel_support_email")
							Accessible.name: placeholderText
							KeyNavigation.tab: supportPhone
						}
						SmallField {
							id: supportPhone
							objectName: "supportPhone"
							Layout.fillWidth: true
							//: "Telefone para contato (opcional)"
							placeholderText: qsTr("abratel_support_phone")
							Accessible.name: placeholderText
						}
						// 68: the log is the big attachment: it only goes when asked (off every time the form opens)
						RowLayout {
							Layout.fillWidth: true
							spacing: 6
							Tick {
								id: supportLogTick
								objectName: "supportLogTick"
								Layout.alignment: Qt.AlignTop
								activeFocusOnTab: true
								//: "Enviar também o registro (log)"
								name: qsTr("abratel_support_with_log")
								onToggled: checked = !checked
								Keys.onSpacePressed: checked = !checked
								border.width: activeFocus ? 2 : 1
							}
							Text {
								Layout.fillWidth: true
								text: qsTr("abratel_support_with_log")
								color: mainItem.cText
								font.pixelSize: 11
								wrapMode: Text.WordWrap
								MouseArea {
									anchors.fill: parent
									cursorShape: Qt.PointingHandCursor
									onClicked: supportLogTick.checked = !supportLogTick.checked
								}
							}
						}
						Text {
							Layout.fillWidth: true
							//: "* obrigatório. Enviaremos junto dados técnicos do aplicativo (configuração sem senhas)."
							text: qsTr("abratel_support_technical_note")
							color: mainItem.cMuted
							font.pixelSize: 10
							wrapMode: Text.WordWrap
						}
						Text {
							objectName: "supportResult"
							visible: supportPanel.result.length > 0 || supportPanel.sending
							Layout.fillWidth: true
							//: "Enviando..."
							text: supportPanel.sending ? qsTr("abratel_support_sending") : supportPanel.result
							Accessible.name: text
							color: supportPanel.resultIsError && !supportPanel.sending ? mainItem.cRed : mainItem.cGreen
							font.pixelSize: 12
							font.weight: 700
							wrapMode: Text.WordWrap
						}
						RowLayout {
							visible: supportPanel.offerPortal
							Layout.fillWidth: true
							spacing: 4
							FlatButton {
								Layout.fillWidth: true
								Layout.preferredWidth: 1
								Layout.preferredHeight: 28
								label: qsTr("abratel_activate")
								baseColor: mainItem.cBrand
								labelColor: DefaultStyle.grey_0
								onClicked: mainItem.openActivation()
							}
							FlatButton {
								Layout.fillWidth: true
								Layout.preferredWidth: 1
								Layout.preferredHeight: 28
								label: qsTr("abratel_open_portal")
								labelSize: 11
								onClicked: Qt.openUrlExternally(mainItem.portalLink)
							}
						}
						ResendBox {
							Layout.fillWidth: true
							context: "support"
						}
						RowLayout {
							Layout.fillWidth: true
							spacing: 6
							FlatButton {
								Layout.fillWidth: true
								Layout.preferredWidth: 1
								Layout.preferredHeight: 28
								enabled: !supportPanel.sending
								baseColor: mainItem.cBrand
								labelColor: DefaultStyle.grey_0
								//: "Enviar"
								label: qsTr("abratel_support_send")
								onClicked: supportPanel.send()
							}
							FlatButton {
								Layout.fillWidth: true
								Layout.preferredWidth: 1
								Layout.preferredHeight: 28
								label: qsTr("abratel_close")
								onClicked: supportPanel.visible = false
							}
						}
					}
				}
			}

			// ---------- Calls (incoming / outgoing / running), inside the same window ----------
			Rectangle {
				id: callPanel
				anchors.fill: parent
				// a call (incoming or not) brings the window back from the tray / from minimized
				onVisibleChanged: {
					var w = mainItem.Window.window
					if (visible && w) {
						if (w.visibility === Window.Minimized || !w.visible)
							w.showNormal()
						w.raise()
						w.requestActivate()
					}
					if (!visible)
						mainItem.callInput = null
					mainItem.applyHeight()
					mainItem.grabFocus()
				}
				// (the list's haveCall flag is still false while the first call is being added: count the rows instead)
				visible: mainItem.inCall && !mainItem.browsing
				color: DefaultStyle.grey_0
				ListView {
					id: callsView
					objectName: "callsView"
					// 70: ONE column for the whole call view (the line "N chamadas", the box of the conference and every
					// call): as wide as the window up to maxContentWidth, centred. The rows used to be placed one by one
					// (their own x and width), and in a wide window each one ended at a different place.
					anchors.top: parent.top
					anchors.bottom: parent.bottom
					anchors.margins: mainItem.pad
					anchors.horizontalCenter: parent.horizontalCenter
					width: Math.max(10, Math.min(parent.width - 2 * mainItem.pad, mainItem.maxContentWidth))
					spacing: 10
					clip: true
					boundsBehavior: Flickable.StopAtBounds
					model: callsModel
					// two calls or more: how many, "Juntar" (3-way call) and, in the 3-way call, "Desligar todas"
					header: Item {
						width: callsView.width
						height: mainItem.featMulticall && mainItem.liveCalls > 1 ? multiRow.implicitHeight + 10 + (confBox.visible ? confBox.height + 10 : 0) : 0
						visible: mainItem.featMulticall && mainItem.liveCalls > 1
						// 65: controls of the 3-way call, under the line "N chamadas · Juntar / Desligar todas"
						Rectangle {
							id: confBox
							objectName: "conferenceControls"
							visible: mainItem.confCalls >= 2
							anchors.left: parent.left
							anchors.right: parent.right
							anchors.top: multiRow.bottom
							anchors.topMargin: 6
							height: confColumn.implicitHeight + 16
							radius: 8
							color: mainItem.cKey
							ColumnLayout {
								id: confColumn
								anchors.left: parent.left
								anchors.right: parent.right
								anchors.top: parent.top
								anchors.margins: 8
								spacing: 6
								Text {
									Layout.fillWidth: true
									horizontalAlignment: Text.AlignHCenter
									//: "Conferência · %1 participantes" / "Conferência em espera"
									text: mainItem.confHeld ? qsTr("abratel_conference_on_hold") : qsTr("abratel_conference_title").arg(mainItem.confCalls)
									Accessible.name: text
									color: mainItem.confHeld ? mainItem.cBrand : mainItem.cText
									font.pixelSize: 13
									font.weight: 700
									wrapMode: Text.WordWrap
								}
								// 71: shown only while the conference is really being recorded (red, blinking, like on a call)
								Row {
									objectName: "conferenceRecordingIndicator"
									visible: mainItem.confRecording
									Layout.alignment: Qt.AlignHCenter
									spacing: 3
									EffectImage {
										anchors.verticalCenter: parent.verticalCenter
										width: 12
										height: 12
										imageSource: AppIcons.recordFill
										colorizationColor: mainItem.cRed
										fillMode: Image.PreserveAspectFit
										SequentialAnimation on opacity {
											running: mainItem.featAnim && mainItem.confRecording
											loops: Animation.Infinite
											NumberAnimation { to: 0.25; duration: 600 }
											NumberAnimation { to: 1; duration: 600 }
										}
									}
									Text {
										anchors.verticalCenter: parent.verticalCenter
										//: "gravando a conferência"
										text: qsTr("abratel_conference_recording")
										Accessible.name: text
										color: mainItem.cRed
										font.pixelSize: 11
										font.weight: 700
									}
								}
								Text {
									objectName: "conferenceSentDigits"
									Layout.fillWidth: true
									Layout.preferredWidth: 10
									horizontalAlignment: Text.AlignHCenter
									text: mainItem.sentDigits.length > 0 ? mainItem.fitSent(mainItem.sentDigits, confColumn.width) : qsTr("abratel_call_sent_hint")
									color: mainItem.sentDigits.length > 0 ? mainItem.cText : DefaultStyle.main2_400
									font.pixelSize: 11
									font.weight: mainItem.sentDigits.length > 0 ? 700 : 400
									maximumLineCount: 1
									clip: true
									Accessible.name: text
								}
								GridLayout {
									visible: mainItem.confPad
									Layout.alignment: Qt.AlignHCenter
									columns: 3
									columnSpacing: 5
									rowSpacing: 5
									Repeater {
										model: ["1", "2", "3", "4", "5", "6", "7", "8", "9", "*", "0", "#"]
										PadKey {
											required property string modelData
											implicitWidth: 54
											implicitHeight: 30
											color: DefaultStyle.grey_0
											label: modelData
											onClicked: {
												var list = mainItem.conferenceCalls()
												if (list.length > 0)
													mainItem.sendTones(list[0], modelData)
											}
										}
									}
								}
								GridLayout {
									Layout.fillWidth: true
									columns: 2
									columnSpacing: 5
									rowSpacing: 5
									FlatButton {
										objectName: "conferenceMuteButton"
										Layout.fillWidth: true
										Layout.preferredWidth: 1
										label: qsTr("abratel_call_mute")
										labelSize: 11
										baseColor: DefaultStyle.grey_0
										iconSource: AppIcons.microphoneSlash
										checked: mainItem.confCalls >= 2 && mainItem.conferenceMuted()
										onClicked: mainItem.setConferenceMuted(!mainItem.conferenceMuted())
									}
									FlatButton {
										objectName: "conferenceHoldButton"
										Layout.fillWidth: true
										Layout.preferredWidth: 1
										label: qsTr("abratel_call_hold")
										labelSize: 11
										baseColor: DefaultStyle.grey_0
										iconSource: AppIcons.phonePause
										checked: mainItem.confHeld
										onClicked: mainItem.setConferenceHeld(!mainItem.confHeld)
									}
									FlatButton {
										objectName: "conferenceKeypadButton"
										// (70: alone on its row: the whole row, not half of it)
										Layout.columnSpan: 2
										Layout.fillWidth: true
										Layout.preferredWidth: 1
										label: qsTr("abratel_call_keypad")
										labelSize: 11
										baseColor: DefaultStyle.grey_0
										iconSource: AppIcons.dialer
										checked: mainItem.confPad
										onClicked: mainItem.confPad = !mainItem.confPad
									}
									// 71: record the conference (every voice in one file); red while recording
									FlatButton {
										objectName: "conferenceRecordButton"
										visible: !SettingsCpp.disableCallRecordings
										Layout.columnSpan: 2
										Layout.fillWidth: true
										Layout.preferredWidth: 1
										//: "Gravar" / "Parar gravação"
										label: mainItem.confRecording ? qsTr("abratel_call_record_stop") : qsTr("abratel_call_record")
										labelSize: 11
										iconSource: AppIcons.recordFill
										baseColor: mainItem.confRecording ? mainItem.cRed : DefaultStyle.grey_0
										labelColor: mainItem.confRecording ? DefaultStyle.grey_0 : mainItem.cRed
										onClicked: mainItem.setConferenceRecording(!mainItem.confRecording)
									}
								}
								// volume of the speaker during the conference (same control as on the call card)
								GainSlider {
									Layout.fillWidth: true
									iconSource: AppIcons.speaker
									name: qsTr("abratel_volume_speaker")
									gainValue: SettingsCpp.playbackGain > 0 ? SettingsCpp.playbackGain : 1
									onMoved: (value) => SettingsCpp.lSetPlaybackGain(value)
								}
							}
						}

						RowLayout {
							id: multiRow
							anchors.left: parent.left
							anchors.right: parent.right
							spacing: 4
							Text {
								Layout.fillWidth: true
								//: "%1 chamadas"
								text: qsTr("abratel_calls_count").arg(mainItem.liveCalls)
								color: mainItem.cText
								font.pixelSize: 12
								font.weight: 700
								elide: Text.ElideRight
							}
							FlatButton {
								objectName: "callsMergeButton"
								visible: mainItem.confCalls < mainItem.liveCalls
								Layout.preferredHeight: 26
								//: "Juntar"
								label: qsTr("abratel_calls_merge")
								iconSource: AppIcons.arrowsMerge
								baseColor: mainItem.cBrand
								labelColor: DefaultStyle.grey_0
								onClicked: {
									console.info("[Abratel] chamadas: juntar " + mainItem.liveCalls + " chamadas (conferência a três)")
									callsModel.lMergeAll()
								}
							}
							FlatButton {
								visible: mainItem.confCalls > 0
								Layout.preferredHeight: 26
								//: "Desligar todas"
								label: qsTr("abratel_calls_hangup_all")
								baseColor: mainItem.cRed
								labelColor: DefaultStyle.grey_0
								onClicked: mainItem.hangupAll()
							}
						}
					}
					delegate: Rectangle {
						id: card
						property var call: modelData
						property int callState: call && call.core ? call.core.state : -1
						property bool incoming: callState === LinphoneEnums.CallState.IncomingReceived || callState === LinphoneEnums.CallState.PushIncomingReceived
						property bool ended: callState === LinphoneEnums.CallState.End || callState === LinphoneEnums.CallState.Released || callState === LinphoneEnums.CallState.Error
						property bool running: callState === LinphoneEnums.CallState.StreamsRunning || callState === LinphoneEnums.CallState.Connected
											   || callState === LinphoneEnums.CallState.Paused || callState === LinphoneEnums.CallState.PausedByRemote
											   || callState === LinphoneEnums.CallState.Pausing || callState === LinphoneEnums.CallState.Resuming
											   || callState === LinphoneEnums.CallState.Updating || callState === LinphoneEnums.CallState.UpdatedByRemote
						property string number: call && call.core ? UtilsCpp.getUsername(call.core.remoteAddress) : ""
						property string name: mainItem.contactName(number).length > 0 ? mainItem.contactName(number)
											  : call && call.core && call.core.remoteName && call.core.remoteName.indexOf("@") < 0 ? call.core.remoteName : ""
						// several calls: the ones on hold and the ones in the 3-way call are one compact row each
						property bool held: callState === LinphoneEnums.CallState.Paused || callState === LinphoneEnums.CallState.Pausing
						property bool inConf: call && call.core ? call.core.isConference : false
						property bool compact: mainItem.featMulticall && mainItem.liveCalls > 1 && (held || inConf) && !ended
						onHeldChanged: mainItem.updateCalls()
						onEndedChanged: {
							mainItem.updateCalls()
							mainItem.conferenceCheck(card)
							if (ended && mainItem.confAsk === card)
								mainItem.confAsk = null
							if (mainItem.featMulticall && ended && !held && mainItem.liveCalls >= 1)
								leftoverTimer.restart()
						}
						onIncomingChanged: {
							if (incoming) {
								// a call arriving is always shown, even while Contatos / Histórico or a panel is open
								mainItem.browsing = false
								mainItem.closePanels()
							}
						}
						Component.onCompleted: {
							mainItem.registerCard(card, true)
							autoRecord()
							if (incoming) {
								mainItem.browsing = false
								mainItem.closePanels()
							}
						}
						Component.onDestruction: {
							mainItem.registerCard(card, false)
							if (mainItem.confAsk === card)
								mainItem.confAsk = null
							if (mainItem.callInput === transferField)
								mainItem.callInput = null
						}
						// Recording is the user's choice: the "Gravar" button below starts / stops it for this call.
						// Only with "Gravar todas as chamadas" turned on in Settings (off by default) it starts by itself
						// when the call is answered.
						property bool recording: call && call.core ? call.core.recording : false
						property bool wasRecording: false
						onRecordingChanged: {
							if (wasRecording && !recording) {
								if (!ended)
									//: "Gravação salva: veja na aba Gravações"
									mainItem.say(qsTr("abratel_call_record_saved"), false)
								recordingsTab.refresh()
							}
							wasRecording = recording
							mainItem.updateCalls()
						}
						// 71: the conference is what gets recorded while this call is in it (see conferenceRecordCheck)
						property bool wasInConf: false
						property bool confRecAsked: false
						property bool keepRecording: false
						onInConfChanged: {
							mainItem.updateCalls()
							mainItem.conferenceRecordCheck(card)
						}
						Timer {
							// the conference ended and this call stayed: its recording starts again once it is a plain
							// call in conversation (a few tries: the call may still be on its way out of the conference)
							property int tries: 0
							interval: 600
							repeat: true
							running: card.keepRecording
							onRunningChanged: tries = 0
							onTriggered: {
								if (card.ended || card.inConf || ++tries > 25) {
									card.keepRecording = false
									return
								}
								if (card.recording || card.callState !== LinphoneEnums.CallState.StreamsRunning || !card.call.core.recordable)
									return
								card.keepRecording = false
								console.info("[Abratel] gravação: segue na chamada que ficou depois da conferência")
								card.call.core.lStartRecording()
							}
						}
						property bool autoRecordDone: false
						function autoRecord() {
							if (autoRecordDone || callState !== LinphoneEnums.CallState.StreamsRunning || !call || !call.core)
								return
							autoRecordDone = true
							// (in the conference the recording is the conference's: conferenceRecordCheck)
							if (SettingsCpp.automaticallyRecordCallsEnabled && !SettingsCpp.disableCallRecordings && !call.core.recording && !inConf)
								call.core.lStartRecording()
						}
						onCallStateChanged: {
							autoRecord()
							mainItem.conferenceCheck(card)
						}
						// the DTMF keypad is open on every new call ("Teclado" hides / shows it)
						property bool showPad: true
						property bool showTransfer: false
						property bool showNewCall: false
						// 69: "Conferência" (same field; the second party may also be picked on Contatos / Histórico)
						property bool showConference: false
						onShowConferenceChanged: {
							if (showConference)
								mainItem.confAsk = card
							else if (mainItem.confAsk === card)
								mainItem.confAsk = null
						}
						property var conferenceMatches: showConference && /[A-Za-zÀ-ÿ]/.test(transferField.text) && transferField.text.indexOf("@") < 0
														? mainItem.matchContacts(transferField.text).slice(0, 4) : []
						// transfer, new call and conference have their own number field; while it is open the digits typed
						// on the keyboard or clicked on the keypad go to it, not out as DTMF
						property bool inputOpen: ((showTransfer && !transferSent) || showNewCall || showConference) && !ended
						onInputOpenChanged: {
							if (inputOpen) {
								mainItem.callInput = transferField
								transferField.forceActiveFocus()
							} else {
								if (mainItem.callInput === transferField)
									mainItem.callInput = null
								mainItem.grabFocus()
							}
						}
						function pickConference(numero) {
							numero = String(numero || "")
							transferField.text = ""
							mainItem.startConference(card, numero)
						}
						function submitInput() {
							var target = transferField.text.trim()
							if (target.length === 0)
								return
							if (showConference) {
								// a name: the first contact found
								if (/[A-Za-zÀ-ÿ]/.test(target) && target.indexOf("@") < 0) {
									if (conferenceMatches.length === 0) {
										mainItem.say(qsTr("abratel_dial_no_contact_found"), true)
										return
									}
									target = conferenceMatches[0].numero
								}
								transferField.text = ""
								mainItem.startConference(card, target)
								return
							}
							if (showNewCall) {
								showNewCall = false
								transferField.text = ""
								// this call goes on hold (the other side hears the hold) and the new one starts
								if (callState === LinphoneEnums.CallState.StreamsRunning && !call.core.paused)
									call.core.lSetPaused(true)
								mainItem.dial(target)
							} else {
								startTransfer(target)
							}
						}
						// Attended transfer done by the PBX with DTMF, same as the Android app:
						// "*2", 1.5 s, "<ramal>#"; then "*1" gives up (the caller comes back) or hanging up completes it.
						property bool transferSent: false
						property var dtmfQueue: []
						function sendSequence(sequence) {
							for (var i = 0; i < sequence.length; ++i)
								dtmfQueue.push(sequence.charAt(i))
							if (!dtmfTimer.running) {
								dtmfTimer.interval = 150
								dtmfTimer.start()
							}
						}
						function startTransfer(target) {
							target = (target || "").trim()
							if (target.length === 0)
								return
							sendSequence("*2P" + target + "#")
							transferSent = true
						}
						Timer {
							id: dtmfTimer
							interval: 150
							repeat: true
							onTriggered: {
								if (card.dtmfQueue.length === 0 || !card.call || !card.call.core) {
									stop()
									return
								}
								var c = card.dtmfQueue.shift()
								if (c === "P") {
									interval = 1500 // pause: the PBX is opening the second leg
								} else {
									interval = 220
									card.call.core.lSendDtmf(c)
								}
							}
						}
						width: callsView.width
						height: compact ? 46 : cardLayout.implicitHeight + 20
						radius: 8
						color: mainItem.cKey
						// compact row: name, state, "Retomar" (switch to this call) and "Encerrar" (hang up this one)
						RowLayout {
							visible: card.compact
							anchors.fill: parent
							anchors.leftMargin: 10
							anchors.rightMargin: 6
							spacing: 4
							ColumnLayout {
								Layout.fillWidth: true
								spacing: 0
								Text {
									Layout.fillWidth: true
									text: mainItem.ext(card.name.length > 0 ? card.name : card.number) + mainItem.sameNumberSuffix(card)
									Accessible.name: text
									color: mainItem.cText
									font.pixelSize: 13
									font.weight: 700
									elide: Text.ElideRight
									// (69: one line: a long contact name used to take three and leave the row)
									wrapMode: Text.NoWrap
									maximumLineCount: 1
								}
								Text {
									Layout.fillWidth: true
									//: "Na conferência"
									text: card.inConf ? qsTr("abratel_call_in_conference") + "  ·  " + UtilsCpp.formatElapsedTime(card.call.core.duration) : mainItem.callStateText(card.call)
									color: card.held ? mainItem.cBrand : mainItem.cMuted
									font.pixelSize: 11
									elide: Text.ElideRight
								}
							}
							FlatButton {
								visible: card.held && !card.inConf
								Layout.preferredHeight: 28
								//: "Retomar"
								label: qsTr("abratel_call_resume")
								iconSource: AppIcons.phone
								baseColor: mainItem.cGreen
								labelColor: DefaultStyle.grey_0
								onClicked: mainItem.switchTo(card)
							}
							FlatButton {
								Layout.preferredWidth: 30
								Layout.preferredHeight: 28
								//: "Encerrar esta chamada"
								label: qsTr("abratel_call_hangup_this")
								showLabel: false
								iconSource: AppIcons.endCall
								baseColor: mainItem.cRed
								labelColor: DefaultStyle.grey_0
								onClicked: card.call.core.lTerminate()
							}
						}
						ColumnLayout {
							id: cardLayout
							visible: !card.compact
							anchors.left: parent.left
							anchors.right: parent.right
							anchors.top: parent.top
							anchors.margins: 10
							spacing: 6
							Text {
								Layout.fillWidth: true
								horizontalAlignment: Text.AlignHCenter
								text: mainItem.ext(card.name.length > 0 ? card.name : card.number) + mainItem.sameNumberSuffix(card)
								Accessible.name: text
								color: mainItem.cText
								font.pixelSize: 16
								font.weight: 700
								maximumLineCount: 1
							}
							Text {
								Layout.fillWidth: true
								visible: card.name.length > 0 && card.name !== card.number
								horizontalAlignment: Text.AlignHCenter
								text: mainItem.ext(card.number)
								color: mainItem.cMuted
								font.pixelSize: 12
								maximumLineCount: 1
							}
							Row {
								Layout.alignment: Qt.AlignHCenter
								spacing: 6
								Text {
									anchors.verticalCenter: parent.verticalCenter
									text: mainItem.callStateText(card.call)
									color: card.incoming ? mainItem.cBrand : mainItem.cMuted
									font.pixelSize: 13
									font.weight: 500
								}
								// quality of the audio, like the mobile app: bars; a click shows the details
								Rectangle {
									id: qualityButton
									property var stats: mainItem.featQuality && card.call && card.call.core ? card.call.core.abratelStats : ({})
									property int bars: mainItem.qualityBars(stats)
									visible: card.running && mainItem.featQuality
									anchors.verticalCenter: parent.verticalCenter
									width: 26
									height: 20
									radius: 4
									color: qualityArea.containsMouse ? DefaultStyle.grey_0 : "transparent"
									Accessible.role: Accessible.Button
									//: "Qualidade da chamada"
									Accessible.name: qsTr("abratel_call_quality")
									Accessible.onPressAction: qualityPopup.open()
									Row {
										anchors.centerIn: parent
										spacing: 2
										Repeater {
											model: 4
											Rectangle {
												required property int index
												anchors.bottom: parent.bottom
												width: 4
												height: 5 + index * 3
												radius: 1
												color: qualityButton.bars < 0 ? DefaultStyle.main2_300
													   : index < qualityButton.bars ? (qualityButton.bars >= 3 ? mainItem.cGreen : qualityButton.bars === 2 ? "#e0a800" : mainItem.cRed)
													   : DefaultStyle.main2_200
											}
										}
									}
									MouseArea {
										id: qualityArea
										anchors.fill: parent
										hoverEnabled: true
										cursorShape: Qt.PointingHandCursor
										onClicked: qualityPopup.opened ? qualityPopup.close() : qualityPopup.open()
									}
									Control.Popup {
										id: qualityPopup
										popupType: Control.Popup.Item
										x: Math.round(qualityButton.width / 2 - width / 2)
										y: qualityButton.height + 4
										margins: 4
										padding: 10
										property var st: qualityButton.stats || ({})
										function num(v) { return v === undefined || v === null ? "—" : v }
										contentItem: Column {
											spacing: 3
											Text {
												//: "Qualidade da chamada"
												text: qsTr("abratel_call_quality") + (qualityPopup.st.quality >= 0 ? ": " + Number(qualityPopup.st.quality).toFixed(1) + " / 5" : "")
												color: mainItem.cText
												font.pixelSize: 12
												font.weight: 700
											}
											Text {
												objectName: "callQualityDetails"
												//: "Codec: %1 / Banda ... / Perda ... / Jitter ... / Ida e volta ..." (5 linhas)
												text: qsTr("abratel_call_quality_details")
													  .arg(qualityPopup.st.codec ? qualityPopup.st.codec : "—")
													  .arg(qualityPopup.num(qualityPopup.st.up)).arg(qualityPopup.num(qualityPopup.st.down))
													  .arg(qualityPopup.st.lossSent !== undefined ? Number(qualityPopup.st.lossSent).toFixed(1) : "—")
													  .arg(qualityPopup.st.lossReceived !== undefined ? Number(qualityPopup.st.lossReceived).toFixed(1) : "—")
													  .arg(qualityPopup.num(qualityPopup.st.jitter))
													  .arg(qualityPopup.st.rtt > 0 ? qualityPopup.st.rtt : "—")
												Accessible.name: text
												color: mainItem.cText
												font.pixelSize: 11
												lineHeight: 1.15
											}
										}
										background: Rectangle {
											radius: 6
											color: DefaultStyle.grey_0
											border.width: 1
											border.color: mainItem.cLine
										}
									}
								}
								// shown only while this call is really being recorded: red recording icon, blinking
								Row {
									objectName: "callRecordingIndicator"
									visible: card.recording && !card.ended
									anchors.verticalCenter: parent.verticalCenter
									spacing: 3
									EffectImage {
										anchors.verticalCenter: parent.verticalCenter
										width: 12
										height: 12
										imageSource: AppIcons.recordFill
										colorizationColor: mainItem.cRed
										fillMode: Image.PreserveAspectFit
										SequentialAnimation on opacity {
											running: mainItem.featAnim && card.recording && !card.ended
											loops: Animation.Infinite
											NumberAnimation { to: 0.25; duration: 600 }
											NumberAnimation { to: 1; duration: 600 }
										}
									}
									Text {
										anchors.verticalCenter: parent.verticalCenter
										//: "gravando"
										text: qsTr("abratel_call_recording")
										Accessible.name: text
										color: mainItem.cRed
										font.pixelSize: 12
										font.weight: 700
									}
								}
							}
							// live level of the microphone (your voice) and of the speaker (the other side)
							RowLayout {
								objectName: "callLevelMeters"
								visible: card.running && mainItem.featMeters
								Layout.fillWidth: true
								spacing: 6
								LevelMeter {
									Layout.fillWidth: true
									iconSource: AppIcons.microphone
									level: mainItem.featMeters && card.call && card.call.core && !card.call.core.microphoneMuted ? card.call.core.microVolume : 0
									//: "Nível do microfone"
									name: qsTr("abratel_level_microphone")
								}
								LevelMeter {
									Layout.fillWidth: true
									iconSource: AppIcons.speaker
									level: mainItem.featMeters && card.call && card.call.core ? card.call.core.speakerVolume : 0
									//: "Nível do alto-falante"
									name: qsTr("abratel_level_speaker")
								}
							}
							// DTMF keypad, right below the timer, with the line of what was sent (keyboard of the
							// computer, keypad or shortcuts)
							Text {
								objectName: "callSentDigits"
								visible: card.running
								Layout.fillWidth: true
								// never asks for the width of the whole text (a long line of digits used to vanish): the
								// text is cut here to the last digits that fit
								Layout.preferredWidth: 10
								horizontalAlignment: Text.AlignHCenter
								//: "Enviado: %1" / "Digite ou clique para enviar tons"
								text: mainItem.sentDigits.length > 0 ? mainItem.fitSent(mainItem.sentDigits, cardLayout.width) : qsTr("abratel_call_sent_hint")
								color: mainItem.sentDigits.length > 0 ? mainItem.cText : DefaultStyle.main2_400
								font.pixelSize: 11
								font.weight: mainItem.sentDigits.length > 0 ? 700 : 400
								maximumLineCount: 1
								clip: true
								Accessible.name: text
							}
							GridLayout {
								visible: card.showPad && card.running
								Layout.alignment: Qt.AlignHCenter
								columns: 3
								columnSpacing: 5
								rowSpacing: 5
								Repeater {
									model: ["1", "2", "3", "4", "5", "6", "7", "8", "9", "*", "0", "#"]
									PadKey {
										required property string modelData
										implicitWidth: 54
										implicitHeight: 32
										color: DefaultStyle.grey_0
										label: modelData
										onClicked: {
											if (card.inputOpen)
												transferField.insert(transferField.cursorPosition, modelData)
											else
												mainItem.sendTones(card.call, modelData)
										}
									}
								}
							}
							// incoming: answer / decline
							RowLayout {
								visible: card.incoming
								Layout.fillWidth: true
								spacing: 6
								FlatButton {
									Layout.fillWidth: true
									Layout.preferredWidth: 1
									Layout.preferredHeight: 34
									//: "Atender"
									label: qsTr("abratel_call_answer")
									baseColor: mainItem.cGreen
									labelColor: DefaultStyle.grey_0
									onClicked: card.call.core.lAccept(false)
								}
								FlatButton {
									Layout.fillWidth: true
									Layout.preferredWidth: 1
									Layout.preferredHeight: 34
									//: "Recusar"
									label: qsTr("abratel_call_decline")
									baseColor: mainItem.cRed
									labelColor: DefaultStyle.grey_0
									onClicked: card.call.core.lDecline()
								}
							}
							// running / outgoing: mute, hold, transfer, keypad, record, new call (below the keypad)
							GridLayout {
								visible: !card.incoming && !card.ended
								Layout.fillWidth: true
								// one blank line between the keypad and the buttons
								Layout.topMargin: mainItem.line - cardLayout.spacing
								columns: 2
								columnSpacing: 6
								rowSpacing: 6
								FlatButton {
									Layout.fillWidth: true
									Layout.preferredWidth: 1
									enabled: card.running
									//: "Mudo"
									shrinkToFit: true
									label: qsTr("abratel_call_mute")
									baseColor: DefaultStyle.grey_0
									iconSource: AppIcons.microphoneSlash
									checked: card.call.core.microphoneMuted
									onClicked: card.call.core.lSetMicrophoneMuted(!card.call.core.microphoneMuted)
								}
								FlatButton {
									Layout.fillWidth: true
									Layout.preferredWidth: 1
									enabled: card.running
									//: "Espera"
									shrinkToFit: true
									label: qsTr("abratel_call_hold")
									baseColor: DefaultStyle.grey_0
									iconSource: AppIcons.phonePause
									checked: card.call.core.paused
									onClicked: card.call.core.lSetPaused(!card.call.core.paused)
								}
								FlatButton {
									Layout.fillWidth: true
									Layout.preferredWidth: 1
									enabled: card.running
									//: "Transferir"
									shrinkToFit: true
									label: qsTr("abratel_call_transfer")
									baseColor: DefaultStyle.grey_0
									iconSource: AppIcons.transferCall
									checked: card.showTransfer
									onClicked: {
										card.showNewCall = false
										card.showConference = false
										card.showTransfer = !card.showTransfer
										transferField.text = ""
									}
								}
								// "*1" on the PBX: drops the consultation leg of a transfer and comes back to the first
								// call. Only here, on the call card: it does not exist on the idle screen.
								FlatButton {
									objectName: "callCancelTransferButton"
									Layout.fillWidth: true
									Layout.preferredWidth: 1
									enabled: card.running
									//: "Cancelar transferência"
									shrinkToFit: true
									label: qsTr("abratel_call_transfer_cancel")
									labelSize: 11
									baseColor: DefaultStyle.grey_0
									onClicked: {
										card.sendSequence("*1")
										mainItem.sentDigits = (mainItem.sentDigits + "*1").slice(-64)
										card.transferSent = false
										card.showTransfer = false
										transferField.text = ""
									}
								}
								FlatButton {
									Layout.fillWidth: true
									Layout.preferredWidth: 1
									enabled: card.running
									//: "Teclado"
									shrinkToFit: true
									label: qsTr("abratel_call_keypad")
									baseColor: DefaultStyle.grey_0
									iconSource: AppIcons.dialer
									checked: card.showPad
									onClicked: card.showPad = !card.showPad
								}
								// record this call: starts / stops when the user wants (red while recording)
								FlatButton {
									objectName: "callRecordButton"
									visible: !SettingsCpp.disableCallRecordings
									Layout.fillWidth: true
									Layout.preferredWidth: 1
									enabled: card.recording || (card.running && card.call.core.recordable)
									//: "Gravar" / "Parar gravação"
									shrinkToFit: true
									label: card.recording ? qsTr("abratel_call_record_stop") : qsTr("abratel_call_record")
									iconSource: AppIcons.recordFill
									baseColor: card.recording ? mainItem.cRed : DefaultStyle.grey_0
									labelColor: card.recording ? DefaultStyle.grey_0 : mainItem.cRed
									onClicked: card.recording ? card.call.core.lStopRecording() : card.call.core.lStartRecording()
								}
								// another call during this one (this one goes on hold): asks for the number below
								FlatButton {
									Layout.fillWidth: true
									Layout.preferredWidth: 1
									enabled: card.running && !card.transferSent
									//: "Nova chamada"
									shrinkToFit: true
									label: qsTr("abratel_call_new_call")
									baseColor: DefaultStyle.grey_0
									iconSource: AppIcons.phone
									checked: card.showNewCall
									onClicked: {
										card.showTransfer = false
										card.showConference = false
										card.showNewCall = !card.showNewCall
										transferField.text = ""
									}
								}
								// 69: conference with one more person: asks for the number / contact, this call goes on
								// hold while the other is called and the two are joined when the other ANSWERS
								FlatButton {
									objectName: "callConferenceButton"
									visible: mainItem.featMulticall
									Layout.fillWidth: true
									Layout.preferredWidth: 1
									// (the call in conversation, not one already on hold or on its way to / from the hold)
									enabled: card.callState === LinphoneEnums.CallState.StreamsRunning && !card.transferSent
									shrinkToFit: true
									//: "Conferência"
									label: qsTr("abratel_call_conference")
									baseColor: DefaultStyle.grey_0
									iconSource: AppIcons.userPlus
									checked: card.showConference
									onClicked: {
										card.showTransfer = false
										card.showNewCall = false
										card.showConference = !card.showConference
										if (card.showConference)
											card.showPad = true
										transferField.text = ""
									}
								}
							}
							// transfer: number of the extension, then the three follow-up actions
							RowLayout {
								visible: card.inputOpen
								Layout.fillWidth: true
								spacing: 6
								Control.TextField {
									id: transferField
									Layout.fillWidth: true
									Layout.preferredHeight: 30
									font.pixelSize: 13
									color: mainItem.cText
									leftPadding: 8
									objectName: "callNumberInput"
									selectByMouse: true
									//: "Transferir para (número)" / "Ligar para (número)"
									//: "Número ou nome" (conferência)
									placeholderText: card.showConference ? qsTr("abratel_call_conference_to") : card.showNewCall ? qsTr("abratel_call_new_call_to") : qsTr("abratel_call_transfer_to")
									placeholderTextColor: DefaultStyle.main2_400
									Accessible.name: placeholderText
									background: Rectangle { radius: 6; color: DefaultStyle.grey_0; border.width: 1; border.color: transferField.activeFocus ? mainItem.cBrand : mainItem.cLine }
									onAccepted: card.submitInput()
								}
								FlatButton {
									//: "OK"
									label: qsTr("abratel_ok")
									baseColor: mainItem.cBrand
									labelColor: DefaultStyle.grey_0
									onClicked: card.submitInput()
								}
							}
							// 69: conference: contacts found by the name typed (a click calls that one); and what happens next
							Column {
								visible: card.inputOpen && card.showConference
								Layout.fillWidth: true
								spacing: 2
								Repeater {
									model: card.conferenceMatches
									Rectangle {
										id: confMatch
										objectName: "conferenceMatch"
										required property var modelData
										width: parent.width
										height: 30
										radius: 5
										color: confMatchArea.containsMouse ? mainItem.cPick : DefaultStyle.grey_0
										Accessible.role: Accessible.Button
										Accessible.name: confMatch.modelData.nome + " " + confMatch.modelData.numero
										Accessible.onPressAction: card.pickConference(confMatch.modelData.numero)
										// the number always whole, on the right; the name takes the rest
										Text {
											id: confMatchNumber
											anchors.right: parent.right
											anchors.rightMargin: 8
											anchors.verticalCenter: parent.verticalCenter
											text: confMatch.modelData.numero
											color: mainItem.cMuted
											font.pixelSize: 12
											maximumLineCount: 1
										}
										Text {
											anchors.left: parent.left
											anchors.right: confMatchNumber.left
											anchors.leftMargin: 8
											anchors.rightMargin: 8
											anchors.verticalCenter: parent.verticalCenter
											text: confMatch.modelData.nome
											color: mainItem.cText
											font.pixelSize: 12
											elide: Text.ElideRight
											maximumLineCount: 1
										}
										MouseArea {
											id: confMatchArea
											anchors.fill: parent
											hoverEnabled: true
											cursorShape: Qt.PointingHandCursor
											// (the row disappears while the handler runs: everything happens in the card)
											onClicked: card.pickConference(confMatch.modelData.numero)
										}
									}
								}
								Text {
									objectName: "conferenceHint"
									width: parent.width
									//: "Digite o número ou o nome, ou escolha em Contatos. Quando atender, as chamadas se juntam."
									text: qsTr("abratel_call_conference_hint")
									Accessible.name: text
									color: mainItem.cMuted
									font.pixelSize: 11
									wrapMode: Text.WordWrap
								}
							}
							Text {
								objectName: "conferenceJoiningHint"
								visible: mainItem.confSecond === card && !card.ended
								Layout.fillWidth: true
								horizontalAlignment: Text.AlignHCenter
								//: "Ao atender, entra na conferência"
								text: qsTr("abratel_conference_joining_hint")
								Accessible.name: text
								color: mainItem.cBrand
								font.pixelSize: 11
								font.weight: 600
								wrapMode: Text.WordWrap
							}
							RowLayout {
								visible: card.showTransfer && card.transferSent && !card.ended
								Layout.fillWidth: true
								spacing: 4
								FlatButton {
									Layout.fillWidth: true
									Layout.preferredWidth: 1
									baseColor: DefaultStyle.grey_0
									//: "Desistir" (o chamador volta)
									label: qsTr("abratel_transfer_give_up")
									onClicked: {
										card.sendSequence("*1")
										card.transferSent = false
										card.showTransfer = false
										transferField.text = ""
									}
								}
								FlatButton {
									Layout.fillWidth: true
									Layout.preferredWidth: 1
									baseColor: DefaultStyle.main1_500_main
									labelColor: DefaultStyle.grey_0
									//: "Concluir" (desliga e a transferência se completa)
									label: qsTr("abratel_transfer_complete")
									onClicked: card.call.core.lTerminate()
								}
								FlatButton {
									Layout.fillWidth: true
									Layout.preferredWidth: 1
									baseColor: DefaultStyle.grey_0
									//: "Falar antes" (fecha este aviso e continua na linha)
									label: qsTr("abratel_transfer_talk_first")
									onClicked: {
										card.transferSent = false
										card.showTransfer = false
										transferField.text = ""
									}
								}
							}
							// shortcuts of the type "Tons DTMF" (they only make sense during a call)
							GridLayout {
								visible: card.running && mainItem.dtmfShortcuts.length > 0
								Layout.fillWidth: true
								columns: 2
								columnSpacing: 6
								rowSpacing: 6
								Repeater {
									model: mainItem.dtmfShortcuts
									FlatButton {
										required property var modelData
										Layout.fillWidth: true
										Layout.preferredWidth: 1
										Layout.preferredHeight: 26
										baseColor: DefaultStyle.grey_0
										label: modelData.nome
										onClicked: mainItem.sendTones(card.call, modelData.numero)
									}
								}
							}
							FlatButton {
								visible: !card.incoming
								Layout.fillWidth: true
								Layout.preferredHeight: 34
								// two blank lines between the buttons of the call and "Desligar"
								Layout.topMargin: 2 * mainItem.line - cardLayout.spacing
								enabled: !card.ended
								objectName: "hangupButton"
								//: "Desligar"
								label: qsTr("abratel_call_hangup")
								iconSource: AppIcons.endCall
								baseColor: mainItem.cRed
								labelColor: DefaultStyle.grey_0
								onClicked: card.call.core.lTerminate()
							}
							// volume of this call, last on the card, one blank line below "Desligar" (the SDK only has a volume while a
							// call is running)
							GainSlider {
								visible: card.running
								Layout.fillWidth: true
								Layout.fillHeight: false
								Layout.topMargin: mainItem.line - cardLayout.spacing
								iconSource: AppIcons.speaker
								//: "Volume do alto-falante"
								name: qsTr("abratel_volume_speaker")
								gainValue: SettingsCpp.playbackGain > 0 ? SettingsCpp.playbackGain : 1
								onMoved: (value) => SettingsCpp.lSetPlaybackGain(value)
							}
							GainSlider {
								visible: card.running
								Layout.fillWidth: true
								Layout.fillHeight: false
								iconSource: AppIcons.microphone
								//: "Volume do microfone"
								name: qsTr("abratel_volume_microphone")
								gainValue: SettingsCpp.captureGain > 0 ? SettingsCpp.captureGain : 1
								onMoved: (value) => SettingsCpp.lSetCaptureGain(value)
							}
						}
					}
				}
			}
		}

		// --- Status line (69): state of the account in use: [badge] 928 · Conectado. Green + check = registered, yellow
		//     + clock = connecting / trying again, red + cross = out (no network, registration refused). A click shows
		//     why in one sentence and the accounts, each with its own state (and switches the account). Never the server. ---
		Rectangle {
			id: statusBar
			Layout.fillWidth: true
			Layout.preferredHeight: 24
			color: DefaultStyle.grey_100
			Rectangle {
				anchors.top: parent.top
				width: parent.width
				height: 1
				color: mainItem.cLine
			}
			RowLayout {
				anchors.fill: parent
				anchors.leftMargin: mainItem.pad
				anchors.rightMargin: mainItem.pad
				spacing: 5
				StatusBadge {
					objectName: "statusBadge"
					Layout.preferredWidth: 14
					Layout.preferredHeight: 14
					visible: mainItem.account !== null
					level: mainItem.status.level
				}
				// the extension, always whole
				Text {
					objectName: "statusExtension"
					visible: mainItem.extension.length > 0
					text: mainItem.extension
					color: mainItem.cText
					font.pixelSize: 11
					font.weight: 700
					maximumLineCount: 1
				}
				// the state in two words, always whole
				Text {
					objectName: "statusLine"
					text: (mainItem.extension.length > 0 ? "·  " : "") + mainItem.regText
					color: mainItem.cText
					font.pixelSize: 11
					maximumLineCount: 1
				}
				// the name the user gave to the account (or the account added by hand): what is left of the line
				Text {
					objectName: "statusName"
					Layout.fillWidth: true
					text: mainItem.customName(mainItem.account).length > 0 || mainItem.manualInfo(mainItem.account) ? "·  " + mainItem.accountLabel(mainItem.account) : ""
					color: mainItem.cMuted
					font.pixelSize: 11
					maximumLineCount: 1
					elide: Text.ElideRight
				}
				EffectImage {
					Layout.preferredWidth: 10
					Layout.preferredHeight: 10
					rotation: 180
					imageSource: AppIcons.downArrow
					colorizationColor: mainItem.cMuted
					fillMode: Image.PreserveAspectFit
				}
				// "Reconectar": unregister and register again (turns while it works)
				Item {
					id: reconnectButton
					Layout.preferredWidth: 20
					Layout.preferredHeight: 20
					visible: mainItem.account !== null
					activeFocusOnTab: true
					Accessible.role: Accessible.Button
					//: "Reconectar"
					Accessible.name: qsTr("abratel_reconnect")
					Accessible.onPressAction: mainItem.reconnect()
					Keys.onReturnPressed: mainItem.reconnect()
					Rectangle {
						anchors.fill: parent
						radius: 4
						color: reconnectArea.containsMouse ? DefaultStyle.grey_0 : "transparent"
						border.width: reconnectButton.activeFocus ? 1 : 0
						border.color: mainItem.cText
					}
					EffectImage {
						id: reconnectIcon
						anchors.centerIn: parent
						width: 13
						height: 13
						imageSource: AppIcons.reloadArrow
						colorizationColor: mainItem.reconnecting ? mainItem.cBrand : mainItem.cMuted
						fillMode: Image.PreserveAspectFit
						RotationAnimation on rotation {
							running: mainItem.reconnecting
							loops: Animation.Infinite
							from: 0
							to: 360
							duration: 900
							onStopped: reconnectIcon.rotation = 0
						}
					}
					MouseArea {
						id: reconnectArea
						anchors.fill: parent
						hoverEnabled: true
						cursorShape: Qt.PointingHandCursor
						onClicked: mainItem.reconnect()
					}
					ThemedTip {
						visible: reconnectArea.containsMouse
						delay: 500
						popupType: Control.Popup.Item
						//: "Reconectar o ramal (registrar de novo)"
						text: qsTr("abratel_reconnect_tooltip")
					}
				}
			}
			// a notice of the app ("Ramal reconectado", "Gravação salva...") covers the line for a few seconds. Whole, never
			// cut: a long one takes two or three lines and the box grows upwards, over the bottom of the screen.
			Rectangle {
				id: noticeBox
				visible: mainItem.notice.length > 0
				z: 5
				anchors.left: parent.left
				anchors.right: parent.right
				anchors.bottom: parent.bottom
				height: Math.max(parent.height, noticeText.implicitHeight + 8)
				color: DefaultStyle.grey_100
				Rectangle {
					anchors.top: parent.top
					width: parent.width
					height: 1
					color: mainItem.cLine
				}
				Text {
					id: noticeText
					objectName: "statusNotice"
					anchors.left: parent.left
					anchors.right: parent.right
					anchors.leftMargin: mainItem.pad
					anchors.rightMargin: mainItem.pad
					anchors.verticalCenter: parent.verticalCenter
					text: mainItem.notice
					Accessible.name: text
					color: mainItem.noticeIsError ? mainItem.cRed : mainItem.cText
					font.pixelSize: 11
					wrapMode: Text.WordWrap
					maximumLineCount: 4
				}
			}
			MouseArea {
				id: statusArea
				anchors.fill: parent
				anchors.rightMargin: 34
				enabled: mainItem.account !== null
				cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
				Accessible.role: Accessible.Button
				//: "Estado do ramal %1: %2"
				Accessible.name: qsTr("abratel_status_accessible").arg(mainItem.extension).arg(mainItem.regText)
				Accessible.onPressAction: accountSwitcher.opened ? accountSwitcher.close() : accountSwitcher.open()
				onClicked: accountSwitcher.opened ? accountSwitcher.close() : accountSwitcher.open()
			}
			Control.Popup {
				id: accountSwitcher
				objectName: "statusPopup"
				popupType: Control.Popup.Item
				// (a click on the status line itself closes it through the toggle below; Esc closes it too)
				closePolicy: Control.Popup.CloseOnEscape | Control.Popup.CloseOnPressOutsideParent
				focus: true
				onClosed: mainItem.grabFocus()
				x: 4
				y: -height - 2
				width: parent.width - 8
				padding: 6
				contentItem: Column {
					spacing: 4
					// why: one sentence about the account in use
					Text {
						objectName: "statusReason"
						width: accountSwitcher.availableWidth
						text: mainItem.status.reason
						Accessible.name: text
						color: mainItem.status.level === "off" ? mainItem.cRed : mainItem.cText
						font.pixelSize: 12
						font.weight: 600
						wrapMode: Text.WordWrap
					}
					// refused: the way out is a new activation
					FlatButton {
						visible: mainItem.status.refused === true
						width: accountSwitcher.availableWidth
						height: 28
						//: "Configurar o ramal"
						label: qsTr("abratel_status_setup")
						baseColor: mainItem.cBrand
						labelColor: DefaultStyle.grey_0
						onClicked: {
							accountSwitcher.close()
							mainItem.openActivation()
						}
					}
					Rectangle {
						width: accountSwitcher.availableWidth
						height: 1
						color: mainItem.cLine
					}
					Text {
						visible: accountProxy.count > 1
						width: accountSwitcher.availableWidth
						//: "Trocar de conta"
						text: qsTr("abratel_account_switch")
						color: mainItem.cMuted
						font.pixelSize: 11
						wrapMode: Text.WordWrap
					}
					Repeater {
						model: accountProxy
						Rectangle {
							id: switchRow
							property var acc: modelData
							property bool isDefault: acc && acc.core && acc.core.isDefaultAccount
							property var st: mainItem.accountStatus(acc)
							width: accountSwitcher.availableWidth
							height: switchColumn.implicitHeight + 8
							radius: 5
							color: switchArea.containsMouse ? mainItem.cKey : "transparent"
							Accessible.role: Accessible.Button
							Accessible.name: switchLabel.text + ": " + switchRow.st.brief
							Accessible.onPressAction: switchArea.clicked(null)
							StatusBadge {
								id: switchDot
								anchors.left: parent.left
								anchors.leftMargin: 6
								anchors.verticalCenter: parent.verticalCenter
								width: 14
								height: 14
								level: switchRow.st.level
							}
							Column {
								id: switchColumn
								anchors.left: switchDot.right
								anchors.leftMargin: 8
								anchors.right: parent.right
								anchors.rightMargin: 6
								anchors.verticalCenter: parent.verticalCenter
								Text {
									id: switchLabel
									width: parent.width
									text: mainItem.accountLabel(switchRow.acc)
									color: switchRow.isDefault ? mainItem.cBrand : mainItem.cText
									font.pixelSize: 12
									font.weight: switchRow.isDefault ? 700 : 400
									elide: Text.ElideRight
									maximumLineCount: 1
								}
								Text {
									width: parent.width
									text: switchRow.st.brief
									color: mainItem.cMuted
									font.pixelSize: 11
									elide: Text.ElideRight
									maximumLineCount: 1
								}
							}
							MouseArea {
								id: switchArea
								anchors.fill: parent
								hoverEnabled: true
								cursorShape: Qt.PointingHandCursor
								onClicked: {
									if (!switchRow.isDefault) {
										console.info("[Abratel] contas: troca para " + mainItem.accountLabel(switchRow.acc))
										switchRow.acc.core.lSetDefaultAccount()
									}
									accountSwitcher.close()
								}
							}
						}
					}
				}
				background: Rectangle {
					radius: 6
					color: DefaultStyle.grey_0
					border.width: 1
					border.color: mainItem.cLine
				}
			}
		}
	}

	// --- Settings / Help open in their own window (the upstream pages need room) ---
	Window {
		id: auxWindow
		property string page: ""
		function open(name) {
			page = name
			show()
			raise()
			requestActivate()
		}
		width: 920
		height: 620
		minimumWidth: 760
		minimumHeight: 480
		title: applicationName
		color: DefaultStyle.grey_0
		onClosing: {
			if (!SettingsCpp.isSaved)
				SettingsCpp.save()
			page = ""
		}
		// 65: Esc closes the Settings window. Through the key chain of the page (not a window shortcut): an open list of
		// the page (DTMF, devices) lives in the overlay and takes its Esc to close itself only.
		FocusScope {
			id: auxScope
			anchors.fill: parent
			focus: true
			Keys.onEscapePressed: (event) => {
				console.info("[Abratel] configurações: fechadas pelo Esc")
				event.accepted = true
				auxWindow.close()
			}
		}
		onVisibleChanged: {
			if (visible) {
				auxScope.forceActiveFocus()
				UtilsCpp.abratelDarkTitleBar(auxWindow, DefaultStyle.dark)
				auxWindowTitleBar.restart()
			}
		}
		// Abratel 69: theme. The palette of the window (inherited by the menus, tips, scroll bars and text fields that
		// keep the look of the style) and the title bar follow the theme of the app, never the one of Windows directly.
		palette.window: DefaultStyle.grey_0
		palette.windowText: DefaultStyle.main2_700
		palette.base: DefaultStyle.grey_0
		palette.alternateBase: DefaultStyle.grey_100
		palette.text: DefaultStyle.main2_700
		palette.button: DefaultStyle.grey_100
		palette.buttonText: DefaultStyle.main2_700
		palette.brightText: DefaultStyle.grey_0
		palette.placeholderText: DefaultStyle.main2_400
		palette.highlight: DefaultStyle.main1_500_main
		palette.highlightedText: DefaultStyle.grey_0
		palette.toolTipBase: DefaultStyle.main2_200
		palette.toolTipText: DefaultStyle.main2_700
		palette.light: DefaultStyle.main2_100
		palette.midlight: DefaultStyle.main2_200
		palette.mid: DefaultStyle.main2_300
		palette.dark: DefaultStyle.main2_400
		palette.shadow: DefaultStyle.grey_1000
		palette.link: DefaultStyle.main1_500_main
		Timer {
			id: auxWindowTitleBar
			interval: 250
			onTriggered: if (auxWindow.visible) UtilsCpp.abratelDarkTitleBar(auxWindow, DefaultStyle.dark)
		}
		Connections {
			target: DefaultStyle
			function onDarkChanged() {
				if (auxWindow.visible) UtilsCpp.abratelDarkTitleBar(auxWindow, DefaultStyle.dark)
				auxWindowTitleBar.restart()
			}
		}
		Loader {
			parent: auxScope
			anchors.fill: parent
			anchors.topMargin: 12
			focus: true
			active: auxWindow.page.length > 0
			sourceComponent: auxWindow.page === "help" ? helpComponent : settingsComponent
		}
		Component {
			id: settingsComponent
			SettingsPage {
				onGoBack: auxWindow.close()
			}
		}
		Component {
			id: helpComponent
			HelpPage {
				onGoBack: auxWindow.close()
			}
		}
	}

	// 68: "pin to the taskbar" tip (see pinHintVisible), over the bottom of the main screen, shown once
	Timer {
		interval: 1500
		running: Qt.platform.os === "windows" && !recentStore.pinHintSeen
		onTriggered: {
			recentStore.pinHintSeen = true
			mainItem.pinHintVisible = true
			console.info("[Abratel] dica de fixar na barra de tarefas mostrada (só desta vez)")
		}
	}
	Rectangle {
		id: pinHint
		objectName: "pinHint"
		visible: mainItem.pinHintVisible && !mainItem.inCall
		z: 50
		anchors.left: parent.left
		anchors.right: parent.right
		anchors.bottom: parent.bottom
		anchors.margins: 6
		height: pinHintColumn.implicitHeight + 16
		radius: 8
		color: DefaultStyle.grey_0
		border.width: 1
		border.color: mainItem.cBrand
		ColumnLayout {
			id: pinHintColumn
			anchors.left: parent.left
			anchors.right: parent.right
			anchors.top: parent.top
			anchors.margins: 8
			spacing: 6
			Text {
				Layout.fillWidth: true
				//: "Para fixar na barra de tarefas, clique com o botão direito no ícone do Abratel Phone e escolha Fixar na barra de tarefas."
				text: qsTr("abratel_pin_hint").arg(applicationName)
				Accessible.name: text
				color: mainItem.cText
				font.pixelSize: 11
				wrapMode: Text.WordWrap
			}
			FlatButton {
				objectName: "pinHintClose"
				Layout.alignment: Qt.AlignRight
				Layout.preferredHeight: 24
				Layout.preferredWidth: Math.max(64, implicitWidth)
				baseColor: mainItem.cBrand
				labelColor: DefaultStyle.grey_0
				//: "Entendi"
				label: qsTr("abratel_pin_hint_ok")
				onClicked: mainItem.closePinHint()
			}
		}
	}
}
