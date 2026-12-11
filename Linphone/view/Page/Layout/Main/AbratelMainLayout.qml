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
	function goToNewCall() { tabs.currentIndex = 0 }
	function goToCallHistory() { tabs.currentIndex = 2 }
	function displayContactPage(contactAddress) { tabs.currentIndex = 1 }
	function createContact(name, address) {
		tabs.currentIndex = 1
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
	readonly property int pad: 8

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

	// --- Recent numbers (dropdown of the number field) ---
	Settings {
		id: recentStore
		category: "abratel"
		property string recentNumbers: ""
	}
	property var recentList: recentStore.recentNumbers.length > 0 ? recentStore.recentNumbers.split("\n") : []
	function rememberNumber(number) {
		var list = recentList.filter(function (n) { return n !== number })
		list.unshift(number)
		recentStore.recentNumbers = list.slice(0, 10).join("\n")
	}
	// short message shown for a few seconds on the status line
	property string notice: ""
	Timer {
		id: noticeTimer
		interval: 5000
		onTriggered: mainItem.notice = ""
	}
	function dial(number) {
		number = (number || "").trim()
		if (number.length === 0)
			return
		if (!mainItem.registered) {
			//: "Ramal não conectado: não dá para ligar agora"
			mainItem.notice = qsTr("abratel_dial_not_connected")
			noticeTimer.restart()
			return
		}
		rememberNumber(number)
		UtilsCpp.createCall(number)
		numberBox.editText = ""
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
				text: btn.label
				color: btn.checked ? DefaultStyle.grey_0 : btn.labelColor
				font.pixelSize: 12
				font.weight: 500
			}
		}
		property bool showLabel: true
		MouseArea {
			id: btnArea
			anchors.fill: parent
			hoverEnabled: true
			cursorShape: Qt.PointingHandCursor
			onClicked: btn.clicked()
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
				font.pixelSize: 11
				font.weight: deviceRow.isCurrent ? 700 : 400
				elide: Text.ElideRight
				maximumLineCount: 1
				verticalAlignment: Text.AlignVCenter
			}
			background: Rectangle {
				color: deviceRow.highlighted || deviceRow.hovered ? DefaultStyle.grey_100 : DefaultStyle.grey_0
			}
		}
		popup: Control.Popup {
			y: box.height + 2
			width: box.width
			height: Math.min(Math.max(deviceList.contentHeight, 26), 134) + 2
			margins: 4 // kept inside the window: opens upwards when there is no room below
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
		RowLayout {
			Layout.fillWidth: true
			Layout.fillHeight: false
			Layout.margins: mainItem.pad
			Layout.bottomMargin: 6
			spacing: 6

			Control.ComboBox {
				id: numberBox
				Layout.fillWidth: true
				Layout.preferredHeight: 32
				editable: true
				model: mainItem.recentList
				currentIndex: -1
				font.pixelSize: 15
				//: "Número"
				Accessible.name: qsTr("abratel_number_accessible_name")
				onAccepted: mainItem.dial(editText)
				onActivated: (index) => { editText = mainItem.recentList[index] }
				contentItem: Control.TextField {
					id: numberField
					text: numberBox.editText
					font: numberBox.font
					color: mainItem.cText
					leftPadding: 8
					rightPadding: 4
					verticalAlignment: TextInput.AlignVCenter
					selectByMouse: true
					//: "Digite o número"
					placeholderText: qsTr("abratel_number_placeholder")
					placeholderTextColor: DefaultStyle.main2_400
					background: Item {}
					onTextEdited: numberBox.editText = text
					onAccepted: mainItem.dial(text)
				}
				background: Rectangle {
					radius: 6
					color: DefaultStyle.grey_0
					border.width: 1
					border.color: numberBox.activeFocus || numberField.activeFocus ? mainItem.cBrand : mainItem.cLine
				}
			}
			FlatButton {
				id: menuButton
				Layout.preferredWidth: 32
				Layout.preferredHeight: 32
				//: "Menu"
				label: qsTr("abratel_menu_accessible_name")
				showLabel: false
				iconSource: AppIcons.verticalDots
				onClicked: mainMenu.popup(menuButton, 0, menuButton.height)
				Control.Menu {
					id: mainMenu
					Control.MenuItem {
						//: "Configurações"
						text: qsTr("abratel_menu_settings")
						onTriggered: auxWindow.open("settings")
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
			onCurrentIndexChanged: if (currentIndex === 2 && mainItem.account && mainItem.account.core) mainItem.account.core.lResetMissedCalls()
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
					property bool selected: tabs.currentIndex === index
					property int missed: index === 2 && mainItem.account && mainItem.account.core ? (mainItem.account.core.unreadCallNotifications || 0) : 0
					objectName: "mainTab" + index
					Layout.fillWidth: true
					Layout.fillHeight: true
					Layout.preferredWidth: 1
					activeFocusOnTab: true
					Accessible.role: Accessible.PageTab
					Accessible.name: modelData
					Keys.onReturnPressed: tabs.currentIndex = index
					Keys.onSpacePressed: tabs.currentIndex = index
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
						onClicked: tabs.currentIndex = tab.index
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
						anchors.fill: parent
						anchors.margins: mainItem.pad
						spacing: 6

						GridLayout {
							Layout.alignment: Qt.AlignHCenter
							Layout.fillWidth: false
							Layout.fillHeight: false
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
									label: modelData.k
									letters: modelData.l
									onClicked: numberBox.editText = numberBox.editText + modelData.k
									onLongPressed: numberBox.editText = numberBox.editText + (modelData.k === "0" ? "+" : modelData.k)
								}
							}
							Item {
								implicitWidth: 60
								implicitHeight: 40
							}
							Rectangle {
								id: callKey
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
								Accessible.onPressAction: mainItem.dial(numberBox.editText)
								Keys.onReturnPressed: mainItem.dial(numberBox.editText)
								Keys.onSpacePressed: mainItem.dial(numberBox.editText)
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
									onClicked: mainItem.dial(numberBox.editText)
								}
							}
							Rectangle {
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

						// Microphone / speaker of the calls, changed on the spot (same lists and properties as the
						// audio settings page; the choice is saved right away, like "Atender sozinho" below)
						ColumnLayout {
							Layout.fillWidth: true
							Layout.fillHeight: false
							Layout.topMargin: 4
							spacing: 4
							DeviceBox {
								objectName: "dialCaptureDevice"
								Layout.fillWidth: true
								Layout.preferredHeight: 24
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
								Layout.preferredHeight: 24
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

						Item {
							Layout.fillHeight: true
						}

						RowLayout {
							Layout.fillWidth: true
							Layout.fillHeight: false
							spacing: 6
							FlatButton {
								Layout.fillWidth: true
								Layout.preferredWidth: 1
								Layout.preferredHeight: 26
								//: "Não perturbe"
								label: qsTr("abratel_toggle_dnd")
								checked: SettingsCpp.dnd
								onClicked: SettingsCpp.dnd = !SettingsCpp.dnd
							}
							FlatButton {
								Layout.fillWidth: true
								Layout.preferredWidth: 1
								Layout.preferredHeight: 26
								//: "Atender sozinho"
								label: qsTr("abratel_toggle_auto_answer")
								checked: SettingsCpp.autoAnswerEnabled
								onClicked: {
									SettingsCpp.autoAnswerEnabled = !SettingsCpp.autoAnswerEnabled
									SettingsCpp.save()
								}
							}
						}
					}
				}

				// ---------- Contatos ----------
				Item {
					id: contactsTab
					property string filter: tabs.currentIndex === 1 ? numberBox.editText.trim() : ""
					MagicSearchProxy {
						id: contactsSearch
						searchText: contactsTab.filter.length > 0 ? contactsTab.filter : "*"
						aggregationFlag: LinphoneEnums.MagicSearchAggregation.Friend
						sourceFlags: LinphoneEnums.MagicSearchSource.All
						onInitialized: forceUpdate()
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
							model: MagicSearchProxy {
								parentProxy: contactsSearch
								filterType: MagicSearchProxy.FilteringTypes.App
								initialDisplayItems: 60
								displayItemsStep: 60
							}
							delegate: Rectangle {
								id: contactRow
								property var entry: modelData
								property string number: entry && entry.core ? UtilsCpp.getUsername(entry.core.defaultAddress) : ""
								width: contactsView.width
								height: 38
								color: contactArea.containsMouse ? mainItem.cKey : "transparent"
								MouseArea {
									id: contactArea
									anchors.fill: parent
									hoverEnabled: true
									onDoubleClicked: mainItem.dial(contactRow.number)
								}
								RowLayout {
									anchors.fill: parent
									anchors.leftMargin: mainItem.pad
									anchors.rightMargin: mainItem.pad
									spacing: 6
									ColumnLayout {
										Layout.fillWidth: true
										spacing: 0
										Text {
											Layout.fillWidth: true
											text: contactRow.entry && contactRow.entry.core ? contactRow.entry.core.fullName : ""
											color: mainItem.cText
											font.pixelSize: 13
											font.weight: 500
											maximumLineCount: 1
										}
										Text {
											Layout.fillWidth: true
											text: mainItem.ext(contactRow.number)
											color: mainItem.cMuted
											font.pixelSize: 11
											maximumLineCount: 1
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
										onClicked: mainItem.dial(contactRow.number)
									}
									FlatButton {
										Layout.preferredWidth: 28
										Layout.preferredHeight: 26
										visible: contactRow.entry && contactRow.entry.core && contactRow.entry.core.isStored && !contactRow.entry.core.readOnly
										//: "Excluir"
										label: qsTr("abratel_contact_delete")
										showLabel: false
										iconSource: AppIcons.trashCan
										labelColor: mainItem.cMuted
										baseColor: "transparent"
										onClicked: {
											contactRow.entry.core.remove()
											contactsSearch.forceUpdate()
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
						// Add-contact form (name + number), collapsed to one button
						ColumnLayout {
							id: contactForm
							property bool expanded: false
							function show(name, number) {
								nameField.text = name || ""
								newNumberField.text = number || ""
								expanded = true
								nameField.forceActiveFocus()
							}
							function saveContact() {
								var name = nameField.text.trim()
								var number = newNumberField.text.trim()
								if (name.length === 0 || number.length === 0)
									return
								var friendGui = Qt.createQmlObject('import Linphone; FriendGui {}', mainItem)
								friendGui.core.givenName = name
								friendGui.core.appendAddress(number)
								friendGui.core.save()
								expanded = false
								refreshTimer.restart()
							}
							Layout.fillWidth: true
							Layout.fillHeight: false
							Layout.margins: mainItem.pad
							spacing: 6
							Timer {
								id: refreshTimer
								interval: 600
								onTriggered: contactsSearch.forceUpdate()
							}
							Control.TextField {
								id: nameField
								visible: contactForm.expanded
								Layout.fillWidth: true
								Layout.preferredHeight: 28
								font.pixelSize: 13
								color: mainItem.cText
								leftPadding: 8
								//: "Nome"
								placeholderText: qsTr("abratel_contact_name")
								placeholderTextColor: DefaultStyle.main2_400
								background: Rectangle { radius: 6; border.width: 1; border.color: nameField.activeFocus ? mainItem.cBrand : mainItem.cLine }
								onAccepted: newNumberField.forceActiveFocus()
							}
							Control.TextField {
								id: newNumberField
								visible: contactForm.expanded
								Layout.fillWidth: true
								Layout.preferredHeight: 28
								font.pixelSize: 13
								color: mainItem.cText
								leftPadding: 8
								//: "Número"
								placeholderText: qsTr("abratel_contact_number")
								placeholderTextColor: DefaultStyle.main2_400
								background: Rectangle { radius: 6; border.width: 1; border.color: newNumberField.activeFocus ? mainItem.cBrand : mainItem.cLine }
								onAccepted: contactForm.saveContact()
							}
							RowLayout {
								Layout.fillWidth: true
								Layout.fillHeight: false
								spacing: 6
								FlatButton {
									Layout.fillWidth: true
									Layout.preferredWidth: 1
									Layout.preferredHeight: 28
									//: "Novo contato" / "Salvar"
									label: contactForm.expanded ? qsTr("abratel_contact_save") : qsTr("abratel_contact_new")
									onClicked: contactForm.expanded ? contactForm.saveContact() : contactForm.show("", numberBox.editText.trim())
								}
								FlatButton {
									visible: contactForm.expanded
									Layout.fillWidth: true
									Layout.preferredWidth: 1
									Layout.preferredHeight: 28
									//: "Cancelar"
									label: qsTr("abratel_cancel")
									onClicked: contactForm.expanded = false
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
										text: mainItem.ext(historyRow.entry.core.displayName.length > 0 && historyRow.entry.core.displayName.indexOf("@") < 0
											  ? historyRow.entry.core.displayName : historyRow.number)
										color: historyRow.missed ? mainItem.cRed : mainItem.cText
										font.pixelSize: 13
										font.weight: 500
										maximumLineCount: 1
									}
									Text {
										Layout.fillWidth: true
										text: mainItem.ext(historyRow.number) + "  ·  " + UtilsCpp.formatDate(historyRow.entry.core.date)
										color: mainItem.cMuted
										font.pixelSize: 11
										maximumLineCount: 1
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

			// ---------- Calls (incoming / outgoing / running), inside the same window ----------
			Rectangle {
				id: callPanel
				anchors.fill: parent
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
						property string name: call && call.core && call.core.remoteName && call.core.remoteName.indexOf("@") < 0 ? call.core.remoteName : ""
						property bool showPad: false
						property bool showTransfer: false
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
							Text {
								Layout.alignment: Qt.AlignHCenter
								horizontalAlignment: Text.AlignHCenter
								text: mainItem.callStateText(card.call)
								color: card.incoming ? mainItem.cBrand : mainItem.cMuted
								font.pixelSize: 13
								font.weight: 500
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
							// running / outgoing: mute, hold, transfer, keypad
							GridLayout {
								visible: !card.incoming && !card.ended
								Layout.fillWidth: true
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
										card.showTransfer = !card.showTransfer
										card.showPad = false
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
									onClicked: {
										card.showPad = !card.showPad
										card.showTransfer = false
									}
								}
							}
							// transfer: number of the extension, then the three follow-up actions
							RowLayout {
								visible: card.showTransfer && !card.transferSent && !card.ended
								onVisibleChanged: if (visible) transferField.forceActiveFocus()
								Layout.fillWidth: true
								spacing: 6
								Control.TextField {
									id: transferField
									Layout.fillWidth: true
									Layout.preferredHeight: 30
									font.pixelSize: 13
									color: mainItem.cText
									leftPadding: 8
									//: "Transferir para (número)"
									placeholderText: qsTr("abratel_call_transfer_to")
									placeholderTextColor: DefaultStyle.main2_400
									background: Rectangle { radius: 6; border.width: 1; border.color: transferField.activeFocus ? mainItem.cBrand : mainItem.cLine }
									onAccepted: card.startTransfer(text)
								}
								FlatButton {
									//: "OK"
									label: qsTr("abratel_ok")
									baseColor: mainItem.cBrand
									labelColor: DefaultStyle.grey_0
									onClicked: card.startTransfer(transferField.text)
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
							// DTMF keypad
							GridLayout {
								visible: card.showPad && !card.ended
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
											card.call.core.lSendDtmf(modelData)
											UtilsCpp.playDtmf(modelData)
										}
									}
								}
							}
							// volume of this call (the SDK only has a volume while a call is running)
							GainSlider {
								visible: card.running
								Layout.fillWidth: true
								Layout.fillHeight: false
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
							FlatButton {
								visible: !card.incoming
								Layout.fillWidth: true
								Layout.preferredHeight: 34
								enabled: !card.ended
								objectName: "hangupButton"
								//: "Desligar"
								label: qsTr("abratel_call_hangup")
								iconSource: AppIcons.endCall
								baseColor: mainItem.cRed
								labelColor: DefaultStyle.grey_0
								onClicked: card.call.core.lTerminate()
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
						  (mainItem.extension.length > 0 ? qsTr("abratel_status_extension").arg(mainItem.extension) + "  ·  " : "") + mainItem.regText
						  + (SettingsCpp.dnd ? "  ·  " + qsTr("abratel_toggle_dnd") : "")
					color: mainItem.notice.length > 0 ? mainItem.cRed : mainItem.cText
					font.pixelSize: 11
					maximumLineCount: 1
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
