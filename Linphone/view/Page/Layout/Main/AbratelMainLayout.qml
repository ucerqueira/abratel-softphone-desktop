import QtCore
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls.Basic as Control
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
		accountsPanel.visible = false
		shortcutsPanel.visible = false
		tabs.currentIndex = index
		grabFocus()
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
	property int regState: account && account.core ? account.core.registrationState : LinphoneEnums.RegistrationState.None
	property bool registered: regState === LinphoneEnums.RegistrationState.Ok
	property string regText: regState === LinphoneEnums.RegistrationState.Ok
							 //: "Conectado"
							 ? qsTr("abratel_status_connected")
							 : regState === LinphoneEnums.RegistrationState.Progress || regState === LinphoneEnums.RegistrationState.Refreshing
							   //: "Conectando..."
							   ? qsTr("abratel_status_connecting")
							   : regState === LinphoneEnums.RegistrationState.Failed
								 //: "Sem conexão"
								 ? qsTr("abratel_status_failed")
								 //: "Desconectado"
								 : qsTr("abratel_status_disconnected")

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
		var m = manualInfo(acc)
		if (m)
			return m.nome.length > 0 ? m.nome : m.usuario
		//: "Ramal %1 · Abratel"
		return qsTr("abratel_account_abratel_label").arg(acc && acc.core ? ext(UtilsCpp.getUsername(acc.core.identityAddress)) : "")
	}
	function accountStateText(acc) {
		var st = acc && acc.core ? acc.core.registrationState : LinphoneEnums.RegistrationState.None
		return st === LinphoneEnums.RegistrationState.Ok ? qsTr("abratel_status_connected")
			 : st === LinphoneEnums.RegistrationState.Progress || st === LinphoneEnums.RegistrationState.Refreshing ? qsTr("abratel_status_connecting")
			 : st === LinphoneEnums.RegistrationState.Failed ? qsTr("abratel_status_failed") : qsTr("abratel_status_disconnected")
	}
	function accountStateColor(acc) {
		var st = acc && acc.core ? acc.core.registrationState : LinphoneEnums.RegistrationState.None
		return st === LinphoneEnums.RegistrationState.Ok ? cGreen : st === LinphoneEnums.RegistrationState.Failed ? cRed : DefaultStyle.main2_400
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
		if (call && call.core && call.core.dtmfSendable) {
			call.core.lSendDtmf(digits)
			sentDigits = (sentDigits + digits).slice(-64)
			return true
		}
		return false
	}
	function runShortcut(shortcut) {
		if (shortcut.tipo === "dtmf") {
			if (!sendTones(callsModel.currentCall, shortcut.numero))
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
	function contactName(number) {
		var n = ext(number)
		if (n.length === 0)
			return ""
		var sources = [ownContacts, serverContacts]
		for (var k = 0; k < 2; ++k)
			for (var i = 0; i < sources[k].length; ++i)
				if (sources[k][i].ramal === n)
					return sources[k][i].nome
		return ""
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
		else if (tabs.currentIndex === 0)
			numberField.forceActiveFocus()
		else if (!mainItem.activeFocus)
			mainItem.forceActiveFocus()
	}
	Keys.onPressed: (event) => {
		if (event.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier))
			return
		var t = event.text
		if (callPanel.visible) {
			if (t.length !== 1 || "0123456789*#+".indexOf(t) < 0)
				return
			if (callInput) {
				// the transfer / new call field is open: the digit is for it, wherever the focus went
				callInput.forceActiveFocus()
				callInput.insert(callInput.cursorPosition, t)
				event.accepted = true
			} else if (t !== "+" && sendTones(callsModel.currentCall, t)) {
				event.accepted = true
			}
			return
		}
		if (shortcutsPanel.visible || accountsPanel.visible)
			return
		// (on the Contatos tab the field is the search: letters go there too)
		if (t.length === 1 && ("0123456789*#+".indexOf(t) >= 0 || (tabs.currentIndex === 1 && t >= " "))) {
			numberBox.editText = numberBox.editText + t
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
	readonly property int wantedHeight: Math.max(idleHeight,
												 callPanel.visible ? Math.min(760, 30 + Math.ceil(callsView.contentHeight) + 2 * pad + 24) : 0)
	function applyHeight() {
		var w = mainItem.Window.window
		if (!w)
			return
		if (!callPanel.visible && w.heightBeforeCall > 0) {
			// the call is over: back to the height the user had
			var back = Math.max(idleHeight, w.heightBeforeCall)
			w.minimumHeight = idleHeight
			w.height = back
			w.heightBeforeCall = 0
			return
		}
		if (w.height < wantedHeight) {
			if (callPanel.visible && w.heightBeforeCall === 0 && w.height >= idleHeight)
				w.heightBeforeCall = w.height
			w.height = wantedHeight
		}
		w.minimumHeight = wantedHeight
	}
	onWantedHeightChanged: applyHeight()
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
		if (typed.length > 0) {
			// (one Enter may arrive twice, from the field and from the combo: the press that filled never also calls)
			if (Date.now() - redialFilledAt < 60)
				return
			dial(typed)
			return
		}
		if (tabs.currentIndex !== 0 || accountsPanel.visible || shortcutsPanel.visible || callPanel.visible)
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
		if (!mainItem.registered) {
			//: "Ramal não conectado: não dá para ligar agora"
			say(qsTr("abratel_dial_not_connected"), true)
			return
		}
		rememberNumber(number)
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
	component PadKey: Rectangle {
		id: key
		property string label
		property string letters: ""
		signal clicked
		signal longPressed
		implicitWidth: 60
		implicitHeight: 42
		radius: 6
		color: keyArea.pressed ? Qt.darker(DefaultStyle.grey_100, 1.12) : keyArea.containsMouse ? Qt.darker(DefaultStyle.grey_100, 1.05) : DefaultStyle.grey_100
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
		signal clicked
		implicitHeight: 30
		implicitWidth: Math.max(30, row.implicitWidth + 16)
		radius: 6
		opacity: enabled ? 1 : 0.4
		color: btn.checked ? DefaultStyle.main1_500_main : btnArea.pressed ? Qt.darker(baseColor, 1.12) : btnArea.containsMouse ? Qt.darker(baseColor, 1.05) : baseColor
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
				width: Math.min(implicitWidth, Math.max(10, btn.width - 12 - (btn.iconSource.length > 0 ? 21 : 0)))
				elide: Text.ElideRight
				text: btn.label
				color: btn.checked ? DefaultStyle.grey_0 : btn.labelColor
				font.pixelSize: btn.labelSize
				font.weight: 500
			}
		}
		property bool showLabel: true
		property int labelSize: 12
		MouseArea {
			id: btnArea
			anchors.fill: parent
			hoverEnabled: true
			cursorShape: Qt.PointingHandCursor
			onClicked: btn.clicked()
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
					onTextEdited: numberBox.editText = text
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
				Control.ToolTip {
					visible: menuHover.hovered && !mainMenu.visible
					delay: 600
					popupType: Control.Popup.Item
					//: "Configurações"
					text: qsTr("abratel_menu_settings")
				}
				onClicked: mainMenu.popup(menuButton, 0, menuButton.height)
				Control.Menu {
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
						//: "Ajuda"
						text: qsTr("abratel_menu_help")
						onTriggered: auxWindow.open("help")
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
			Repeater {
				model: [
					//: "Discar"
					qsTr("abratel_tab_dial"),
					//: "Contatos"
					qsTr("abratel_tab_contacts"),
					//: "Histórico"
					qsTr("abratel_tab_history")
				]
				Item {
					id: tab
					required property int index
					required property string modelData
					// (while a panel covers the tabs, none is drawn as the current one)
					property bool selected: tabs.currentIndex === index && !accountsPanel.visible && !shortcutsPanel.visible
					property int missed: index === 2 && mainItem.account && mainItem.account.core ? (mainItem.account.core.unreadCallNotifications || 0) : 0
					objectName: "mainTab" + index
					Layout.fillWidth: true
					Layout.fillHeight: true
					Layout.preferredWidth: 1
					activeFocusOnTab: true
					Accessible.role: Accessible.PageTab
					Accessible.name: modelData
					Keys.onReturnPressed: mainItem.showTab(index)
					Keys.onSpacePressed: mainItem.showTab(index)
					Accessible.onPressAction: mainItem.showTab(index)
					Text {
						anchors.centerIn: parent
						text: tab.modelData + (tab.missed > 0 ? " (" + tab.missed + ")" : "")
						color: tab.selected ? mainItem.cBrand : tab.missed > 0 ? mainItem.cRed : mainItem.cMuted
						font.pixelSize: 13
						font.weight: tab.selected ? 700 : 500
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
							Layout.maximumHeight: 5 * 60 + 4 * 6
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
									onClicked: numberBox.editText = numberBox.editText + modelData.k
									onLongPressed: numberBox.editText = numberBox.editText + (modelData.k === "0" ? "+" : modelData.k)
								}
							}
							Item {
								Layout.fillWidth: true
								Layout.fillHeight: true
								Layout.preferredWidth: 1
								implicitWidth: 60
								implicitHeight: 40
							}
							Rectangle {
								id: callKey
								Layout.fillWidth: true
								Layout.fillHeight: true
								Layout.preferredWidth: 1
								implicitWidth: 60
								implicitHeight: 40
								radius: 6
								color: callArea.pressed ? Qt.darker(mainItem.cGreen, 1.15) : callArea.containsMouse ? Qt.darker(mainItem.cGreen, 1.06) : mainItem.cGreen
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
								implicitWidth: 60
								implicitHeight: 40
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
								//: "Atender sozinho"
								label: qsTr("abratel_toggle_auto_answer")
								checked: SettingsCpp.autoAnswerEnabled
								onClicked: {
									SettingsCpp.autoAnswerEnabled = !SettingsCpp.autoAnswerEnabled
									SettingsCpp.save()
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
					Control.Menu {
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
								FlatButton {
									visible: !contactForm.expanded
									Layout.fillWidth: true
									Layout.preferredWidth: 2
									Layout.preferredHeight: 28
									enabled: !mainItem.contactsLoading
									//: "Atualizar"
									label: qsTr("abratel_contacts_refresh")
									onClicked: mainItem.fetchContacts(true)
								}
								FlatButton {
									visible: !contactForm.expanded && mainItem.hiddenCount > 0
									Layout.fillWidth: true
									Layout.preferredWidth: 2
									Layout.preferredHeight: 28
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
							color: historyArea.containsMouse ? mainItem.cKey : "transparent"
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
			}

			// ---------- Contas: the Abratel account (no details) and the SIP accounts added by hand ----------
			Rectangle {
				id: accountsPanel
				anchors.fill: parent
				visible: false
				color: DefaultStyle.grey_0
				property bool adding: false
				property bool waiting: false
				property int transport: LinphoneEnums.TransportType.Udp
				onVisibleChanged: mainItem.grabFocus()
				function open() {
					shortcutsPanel.visible = false
					adding = false
					waiting = false
					visible = true
				}
				function startAdding() {
					accName.text = ""
					accUser.text = ""
					accPassword.text = ""
					accServer.text = ""
					accPort.text = ""
					transport = LinphoneEnums.TransportType.Udp
					accError.text = ""
					adding = true
					accName.forceActiveFocus()
				}
				function saveAccount() {
					var usuario = accUser.text.trim()
					var servidor = accServer.text.trim()
					var porta = accPort.text.trim()
					if (usuario.length === 0 || accPassword.text.length === 0 || servidor.length === 0) {
						//: "Preencha usuário, senha e servidor"
						accError.text = qsTr("abratel_account_missing")
						return
					}
					var tname = transport === LinphoneEnums.TransportType.Tcp ? "tcp" : transport === LinphoneEnums.TransportType.Tls ? "tls" : "udp"
					// written first, so the new account is known as "added by hand" as soon as it shows up
					var list = mainItem.manualAccounts.filter(function (m) { return !(m.usuario === usuario && m.servidor === servidor) })
					list.push({ nome: accName.text.trim(), usuario: usuario, servidor: servidor, porta: porta, transporte: tname.toUpperCase() })
					recentStore.manualAccounts = JSON.stringify(list)
					accError.text = ""
					waiting = true
					// same path as the upstream "third party SIP account" login page
					LoginPageCpp.login(usuario, accPassword.text, accName.text.trim(), servidor, transport,
									   porta.length > 0 ? "sip:" + servidor + ":" + porta + ";transport=" + tname : "", "", "")
				}
				Connections {
					target: LoginPageCpp
					enabled: accountsPanel.waiting
					function onErrorMessageChanged(error) {
						if (error.length > 0) {
							accError.text = error
							accountsPanel.waiting = false
						}
					}
					function onRegistrationStateChanged() {
						if (LoginPageCpp.registrationState === LinphoneEnums.RegistrationState.Ok) {
							accountsPanel.waiting = false
							accountsPanel.adding = false
							accPassword.text = ""
						}
					}
				}
				ColumnLayout {
					anchors.fill: parent
					anchors.margins: mainItem.pad
					spacing: 6
					Text {
						Layout.fillWidth: true
						//: "Contas" / "Adicionar conta"
						text: accountsPanel.adding ? qsTr("abratel_account_add") : qsTr("abratel_menu_accounts")
						color: mainItem.cText
						font.pixelSize: 14
						font.weight: 700
					}
					ListView {
						id: accountsList
						visible: !accountsPanel.adding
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
							width: accountsList.width
							height: 46
							radius: 6
							color: mainItem.cKey
							RowLayout {
								anchors.fill: parent
								anchors.leftMargin: 8
								anchors.rightMargin: 6
								spacing: 6
								Rectangle {
									Layout.preferredWidth: 8
									Layout.preferredHeight: 8
									radius: 4
									color: mainItem.accountStateColor(accountRow.acc)
								}
								ColumnLayout {
									Layout.fillWidth: true
									spacing: 0
									Text {
										Layout.fillWidth: true
										text: mainItem.accountLabel(accountRow.acc)
										color: mainItem.cText
										font.pixelSize: 13
										font.weight: 500
										maximumLineCount: 1
										elide: Text.ElideRight
									}
									Text {
										Layout.fillWidth: true
										// only the accounts added by hand show their details
										text: (accountRow.info ? accountRow.info.usuario + "@" + accountRow.info.servidor
															 + (accountRow.info.porta.length > 0 ? ":" + accountRow.info.porta : "") + "  ·  " + accountRow.info.transporte + "  ·  " : "")
											  + mainItem.accountStateText(accountRow.acc)
										color: mainItem.cMuted
										font.pixelSize: 11
										maximumLineCount: 1
										elide: Text.ElideRight
									}
								}
								FlatButton {
									Layout.preferredWidth: 58
									Layout.preferredHeight: 26
									baseColor: DefaultStyle.grey_0
									//: "Padrão" (conta usada para ligar)
									label: qsTr("abratel_account_default")
									checked: accountRow.acc && accountRow.acc.core && accountRow.acc.core.isDefaultAccount
									onClicked: accountRow.acc.core.lSetDefaultAccount()
								}
								FlatButton {
									visible: accountRow.info !== null
									Layout.preferredWidth: 24
									Layout.preferredHeight: 26
									//: "Remover"
									label: qsTr("abratel_account_remove")
									showLabel: false
									iconSource: AppIcons.trashCan
									labelColor: mainItem.cMuted
									baseColor: "transparent"
									onClicked: {
										var info = accountRow.info
										accountRow.acc.core.removeAccount()
										mainItem.forgetManualAccount(info)
									}
								}
							}
						}
					}
					SmallField {
						id: accName
						visible: accountsPanel.adding
						Layout.fillWidth: true
						//: "Nome da conta"
						placeholderText: qsTr("abratel_account_name")
					}
					SmallField {
						id: accUser
						visible: accountsPanel.adding
						Layout.fillWidth: true
						//: "Usuário"
						placeholderText: qsTr("abratel_account_user")
					}
					SmallField {
						id: accPassword
						visible: accountsPanel.adding
						Layout.fillWidth: true
						echoMode: TextInput.Password
						//: "Senha"
						placeholderText: qsTr("abratel_account_password")
					}
					SmallField {
						id: accServer
						visible: accountsPanel.adding
						Layout.fillWidth: true
						//: "Servidor (domínio)"
						placeholderText: qsTr("abratel_account_server")
					}
					RowLayout {
						visible: accountsPanel.adding
						Layout.fillWidth: true
						spacing: 4
						SmallField {
							id: accPort
							Layout.fillWidth: true
							validator: IntValidator { bottom: 1; top: 65535 }
							//: "Porta (opcional)"
							placeholderText: qsTr("abratel_account_port")
						}
						Repeater {
							model: [
								{ t: "UDP", v: LinphoneEnums.TransportType.Udp },
								{ t: "TCP", v: LinphoneEnums.TransportType.Tcp },
								{ t: "TLS", v: LinphoneEnums.TransportType.Tls }
							]
							FlatButton {
								required property var modelData
								Layout.preferredWidth: 44
								Layout.preferredHeight: 26
								label: modelData.t
								checked: accountsPanel.transport === modelData.v
								onClicked: accountsPanel.transport = modelData.v
							}
						}
					}
					Text {
						id: accError
						visible: accountsPanel.adding && (text.length > 0 || accountsPanel.waiting)
						Layout.fillWidth: true
						color: accountsPanel.waiting && text.length === 0 ? mainItem.cMuted : mainItem.cRed
						font.pixelSize: 11
						wrapMode: Text.WordWrap
						Text {
							visible: accountsPanel.waiting && parent.text.length === 0
							//: "Conectando a conta..."
							text: qsTr("abratel_account_connecting")
							color: mainItem.cMuted
							font.pixelSize: 11
						}
					}
					Item {
						visible: accountsPanel.adding
						Layout.fillHeight: true
					}
					RowLayout {
						Layout.fillWidth: true
						Layout.fillHeight: false
						spacing: 6
						FlatButton {
							Layout.fillWidth: true
							Layout.preferredWidth: 1
							Layout.preferredHeight: 28
							enabled: !accountsPanel.waiting
							baseColor: accountsPanel.adding ? mainItem.cBrand : DefaultStyle.grey_100
							labelColor: accountsPanel.adding ? DefaultStyle.grey_0 : DefaultStyle.main2_700
							//: "Salvar" / "Adicionar conta"
							label: accountsPanel.adding ? qsTr("abratel_contact_save") : qsTr("abratel_account_add")
							onClicked: accountsPanel.adding ? accountsPanel.saveAccount() : accountsPanel.startAdding()
						}
						FlatButton {
							Layout.fillWidth: true
							Layout.preferredWidth: 1
							Layout.preferredHeight: 28
							//: "Cancelar" / "Fechar"
							label: accountsPanel.adding ? qsTr("abratel_cancel") : qsTr("abratel_close")
							onClicked: {
								if (accountsPanel.adding) {
									accountsPanel.adding = false
									accountsPanel.waiting = false
								} else {
									accountsPanel.visible = false
								}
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
					accountsPanel.visible = false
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
								Layout.preferredWidth: 62
								enabled: shortcutRow.fixo.length === 0
								text: shortcutRow.numero
								//: "Número"
								placeholderText: qsTr("abratel_shortcut_number")
								onTextEdited: shortcutEdit.setProperty(shortcutRow.index, "numero", text)
							}
							FlatButton {
								Layout.preferredWidth: 74
								Layout.preferredHeight: 26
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
					if (visible)
						mainItem.sentDigits = ""
					else
						mainItem.callInput = null
					mainItem.applyHeight()
					mainItem.grabFocus()
				}
				// (the list's haveCall flag is still false while the first call is being added: count the rows instead)
				visible: callsView.count > 0
				color: DefaultStyle.grey_0
				ListView {
					id: callsView
					anchors.fill: parent
					anchors.margins: mainItem.pad
					spacing: 10
					clip: true
					boundsBehavior: Flickable.StopAtBounds
					model: callsModel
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
						// Recording is the user's choice: the "Gravar" button below starts / stops it for this call.
						// Only with "Gravar todas as chamadas" turned on in Settings (off by default) it starts by itself
						// when the call is answered.
						property bool recording: call && call.core ? call.core.recording : false
						property bool wasRecording: false
						onRecordingChanged: {
							if (wasRecording && !recording && !ended)
								//: "Gravação salva na pasta das gravações"
								mainItem.say(qsTr("abratel_call_record_saved"), false)
							wasRecording = recording
						}
						property bool autoRecordDone: false
						function autoRecord() {
							if (autoRecordDone || callState !== LinphoneEnums.CallState.StreamsRunning || !call || !call.core)
								return
							autoRecordDone = true
							if (SettingsCpp.automaticallyRecordCallsEnabled && !SettingsCpp.disableCallRecordings && !call.core.recording)
								call.core.lStartRecording()
						}
						onCallStateChanged: autoRecord()
						Component.onCompleted: autoRecord()
						// the DTMF keypad is open on every new call ("Teclado" hides / shows it)
						property bool showPad: true
						property bool showTransfer: false
						property bool showNewCall: false
						// transfer and new call have their own number field; while it is open the digits typed on the
						// keyboard or clicked on the keypad go to it, not out as DTMF
						property bool inputOpen: ((showTransfer && !transferSent) || showNewCall) && !ended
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
						Component.onDestruction: if (mainItem.callInput === transferField) mainItem.callInput = null
						function submitInput() {
							var target = transferField.text.trim()
							if (target.length === 0)
								return
							if (showNewCall) {
								showNewCall = false
								transferField.text = ""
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
						width: Math.min(callsView.width, mainItem.maxContentWidth)
						x: Math.round((callsView.width - width) / 2)
						height: cardLayout.implicitHeight + 20
						radius: 8
						color: mainItem.cKey
						ColumnLayout {
							id: cardLayout
							anchors.left: parent.left
							anchors.right: parent.right
							anchors.top: parent.top
							anchors.margins: 10
							spacing: 6
							Text {
								Layout.fillWidth: true
								horizontalAlignment: Text.AlignHCenter
								text: mainItem.ext(card.name.length > 0 ? card.name : card.number)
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
								spacing: 0
								Text {
									text: mainItem.callStateText(card.call)
									color: card.incoming ? mainItem.cBrand : mainItem.cMuted
									font.pixelSize: 13
									font.weight: 500
								}
								// shown only while this call is really being recorded
								Text {
									objectName: "callRecordingIndicator"
									visible: card.recording && !card.ended
									//: "gravando"
									text: "  ·  ● " + qsTr("abratel_call_recording")
									color: mainItem.cRed
									font.pixelSize: 13
									font.weight: 700
								}
							}
							// DTMF keypad, right below the timer, with the line of what was sent (keyboard of the
							// computer, keypad or shortcuts)
							Text {
								objectName: "callSentDigits"
								visible: card.running
								Layout.fillWidth: true
								horizontalAlignment: Text.AlignHCenter
								//: "Enviado: %1" / "Digite ou clique para enviar tons"
								text: mainItem.sentDigits.length > 0 ? qsTr("abratel_call_sent_digits").arg(mainItem.sentDigits) : qsTr("abratel_call_sent_hint")
								color: mainItem.sentDigits.length > 0 ? mainItem.cText : DefaultStyle.main2_400
								font.pixelSize: 11
								font.weight: mainItem.sentDigits.length > 0 ? 700 : 400
								maximumLineCount: 1
								elide: Text.ElideLeft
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
									label: qsTr("abratel_call_transfer")
									baseColor: DefaultStyle.grey_0
									iconSource: AppIcons.transferCall
									checked: card.showTransfer
									onClicked: {
										card.showNewCall = false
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
									label: qsTr("abratel_call_new_call")
									baseColor: DefaultStyle.grey_0
									iconSource: AppIcons.phone
									checked: card.showNewCall
									onClicked: {
										card.showTransfer = false
										card.showNewCall = !card.showNewCall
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
									placeholderText: card.showNewCall ? qsTr("abratel_call_new_call_to") : qsTr("abratel_call_transfer_to")
									placeholderTextColor: DefaultStyle.main2_400
									Accessible.name: placeholderText
									background: Rectangle { radius: 6; border.width: 1; border.color: transferField.activeFocus ? mainItem.cBrand : mainItem.cLine }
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

		// --- Status line: "Ramal 928 · Conectado" (never the server) ---
		Rectangle {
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
				spacing: 6
				Rectangle {
					Layout.preferredWidth: 8
					Layout.preferredHeight: 8
					radius: 4
					color: mainItem.registered ? mainItem.cGreen : mainItem.regState === LinphoneEnums.RegistrationState.Failed ? mainItem.cRed : DefaultStyle.main2_400
				}
				Text {
					Layout.fillWidth: true
					objectName: "statusLine"
					//: "Ramal %1"
					text: mainItem.notice.length > 0 ? mainItem.notice :
						  (mainItem.manualInfo(mainItem.account) ? mainItem.accountLabel(mainItem.account) + "  ·  "
						   : mainItem.extension.length > 0 ? qsTr("abratel_status_extension").arg(mainItem.extension) + "  ·  " : "") + mainItem.regText
					color: mainItem.notice.length > 0 && mainItem.noticeIsError ? mainItem.cRed : mainItem.cText
					font.pixelSize: 11
					maximumLineCount: 1
					elide: Text.ElideRight
				}
				// more than one account: the status line is the account switcher
				EffectImage {
					visible: accountProxy.count > 1
					Layout.preferredWidth: 10
					Layout.preferredHeight: 10
					rotation: 180
					imageSource: AppIcons.downArrow
					colorizationColor: mainItem.cMuted
					fillMode: Image.PreserveAspectFit
				}
			}
			MouseArea {
				anchors.fill: parent
				enabled: accountProxy.count > 1
				cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
				Accessible.role: Accessible.Button
				//: "Trocar de conta"
				Accessible.name: qsTr("abratel_account_switch")
				onClicked: accountSwitcher.opened ? accountSwitcher.close() : accountSwitcher.open()
			}
			Control.Popup {
				id: accountSwitcher
				popupType: Control.Popup.Item
				x: 4
				y: -height - 2
				width: parent.width - 8
				padding: 4
				contentItem: Column {
					spacing: 2
					Repeater {
						model: accountProxy
						Rectangle {
							id: switchRow
							property var acc: modelData
							property bool isDefault: acc && acc.core && acc.core.isDefaultAccount
							width: accountSwitcher.availableWidth
							height: 28
							radius: 5
							color: switchArea.containsMouse ? mainItem.cKey : "transparent"
							Rectangle {
								id: switchDot
								anchors.left: parent.left
								anchors.leftMargin: 8
								anchors.verticalCenter: parent.verticalCenter
								width: 8
								height: 8
								radius: 4
								color: mainItem.accountStateColor(switchRow.acc)
							}
							Text {
								anchors.left: switchDot.right
								anchors.leftMargin: 8
								anchors.right: parent.right
								anchors.rightMargin: 8
								anchors.verticalCenter: parent.verticalCenter
								text: mainItem.accountLabel(switchRow.acc)
								color: switchRow.isDefault ? mainItem.cBrand : mainItem.cText
								font.pixelSize: 12
								font.weight: switchRow.isDefault ? 700 : 400
								elide: Text.ElideRight
								maximumLineCount: 1
							}
							MouseArea {
								id: switchArea
								anchors.fill: parent
								hoverEnabled: true
								cursorShape: Qt.PointingHandCursor
								onClicked: {
									switchRow.acc.core.lSetDefaultAccount()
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
		Loader {
			anchors.fill: parent
			anchors.topMargin: 12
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
}
