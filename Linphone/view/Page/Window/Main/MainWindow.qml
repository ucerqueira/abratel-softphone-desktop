import QtCore
import QtQuick
import QtQuick.Layouts
import QtQuick.Window
import QtQuick.Controls.Basic
import Linphone
import UtilsCpp
import SettingsCpp
import 'qrc:/qt/qml/Linphone/view/Control/Tool/Helper/utils.js' as Utils

AbstractWindow {
	id: mainWindow
    // height: Utils.getSizeWithScreenRatio(982)
    title: applicationName
	// TODO : handle this bool when security mode is implemented
	property bool firstConnection: true
    property int initialWidth
    property int initialHeight
    // Abratel Phone: small tool window in the MicroSIP style (plain logical pixels). The user can resize it (edges /
    // corner) and it opens again with the same size and at the same place. The main screen sets the minimum height
    // from its content and grows the window for the call card when needed (see applyHeight in AbratelMainLayout).
    // 6.2.5.9: about 30% narrower than before (320 -> 224), with the keypad scaled down to match
    width: 224
    height: 520
    minimumWidth: 210
    minimumHeight: 440
    maximumWidth: 720
    maximumHeight: 1400
    Settings {
        id: windowStore
        category: "abratel-window"
        property int winX: -1
        property int winY: -1
        property int winW: 224
        property int winH: 520
        property int layoutRev: 0 // 1 = 6.2.5.9 (narrower window); 2 = 70 (first width decided)
        property bool firstWidth: false // 70: new installation, the main screen has not opened yet (it opens 10% wider)
        property bool placed: false // winX / winY are a real position (they may be negative: monitor on the left)
    }
    property bool geometryReady: false
    // 70: see applyMinWidth in AbratelMainLayout (kept in the settings until the main screen has used it)
    property bool firstWidthPending: windowStore.firstWidth
    onFirstWidthPendingChanged: if (!firstWidthPending && windowStore.firstWidth) windowStore.firstWidth = false
    // > 0 while the window is taller than the user left it only because of the call card: that height is temporary,
    // it is not saved, and the user's height (this value) comes back when the call ends
    property int heightBeforeCall: 0
    function storeGeometry() {
        if (!geometryReady || visibility !== Window.Windowed) return
        windowStore.winX = x
        windowStore.winY = y
        windowStore.placed = true
        windowStore.winW = width
        if (heightBeforeCall === 0) windowStore.winH = height
    }
    onXChanged: storeGeometry()
    onYChanged: storeGeometry()
    onWidthChanged: storeGeometry()
    onHeightChanged: storeGeometry()
    // the saved position is only used if the title bar would land on a screen that exists now (a monitor may have
    // been unplugged or moved since); otherwise the window opens centred on the main screen
    function onSomeScreen(px, py, w) {
        var screens = Qt.application.screens
        for (var i = 0; i < screens.length; ++i) {
            var sc = screens[i]
            if (px + w - 60 > sc.virtualX && px + 60 < sc.virtualX + sc.width
                && py >= sc.virtualY - 4 && py + 40 < sc.virtualY + sc.height)
                return true
        }
        return false
    }
    Component.onCompleted: {
        // whoever kept the old default width (320) gets the new narrower default once; a width the user chose stays
        if (windowStore.layoutRev < 1) {
            if (windowStore.winW === 320) windowStore.winW = 224
            windowStore.layoutRev = 1
            // 70: nothing saved at all = a new installation: the main screen opens 10% wider than its minimum, once
            if (!windowStore.placed && windowStore.winX < 0 && windowStore.winW === 224) windowStore.firstWidth = true
        }
        if (windowStore.layoutRev < 2) windowStore.layoutRev = 2
        width = Math.max(minimumWidth, Math.min(maximumWidth, windowStore.winW))
        height = Math.max(minimumHeight, Math.min(maximumHeight, Math.max(200, Screen.desktopAvailableHeight - 40), windowStore.winH))
        var known = (windowStore.placed || (windowStore.winX >= 0 && windowStore.winY >= 0))
                    && onSomeScreen(windowStore.winX, windowStore.winY, width)
        x = known ? windowStore.winX : Math.max(0, Math.round((Screen.desktopAvailableWidth - width) / 2))
        y = known ? windowStore.winY : Math.max(0, Math.round((Screen.desktopAvailableHeight - height) / 2))
        initialWidth = width
        initialHeight = height
        geometryReady = true
        console.info("[Abratel] janela: abre com " + width + " x " + height + " em " + x + "," + y
                     + " (guardado " + windowStore.winW + " x " + windowStore.winH + (known ? "" : ", posição centralizada") + ")")
        applyAlwaysOnTop()
    }

    // Abratel: "Manter a janela sempre visível" (Settings, on by default). The window stays above the other
    // applications; minimizing still works and restoring brings it back on top (the system keeps the topmost state).
    // Only this one bit is changed on the current flags, and the window is shown again if the platform hid it while
    // changing them. Popups, menus and the Settings window belong to this window, so they stay above it.
    function applyAlwaysOnTop() {
        // On Windows, Qt only gives the default title bar and buttons to a window whose flags are EXACTLY Qt.Window:
        // with any extra flag (the on-top one) the title bar disappears (seen in the CI screenshots of 6.2.5.5).
        // So the title bar, the system menu and the minimize / close buttons are always asked for explicitly
        // (no maximize button: it is a small tool window; it is resized by its edges).
        var base = flags & ~Qt.WindowStaysOnTopHint
        if (base === Qt.Window)
            base = Qt.Window | Qt.WindowTitleHint | Qt.WindowSystemMenuHint | Qt.WindowMinimizeButtonHint | Qt.WindowCloseButtonHint
        var wanted = SettingsCpp.alwaysOnTop ? (base | Qt.WindowStaysOnTopHint) : base
        if (wanted === flags) return
        var wasVisible = visible
        var previousVisibility = visibility
        flags = wanted
        if (wasVisible && !visible) {
            if (previousVisibility === Window.Minimized) showMinimized()
            else show()
        }
    }
    Connections {
        target: SettingsCpp
        function onAlwaysOnTopChanged() { mainWindow.applyAlwaysOnTop() }
    }

	color: DefaultStyle.grey_0

	signal callCreated()
	property var accountProxy

	// TODO : use this to make the border transparent
	flags: Qt.Window
	// menuBar: Rectangle {
	// 	width: parent.width
    // 	height: Utils.getSizeWithScreenRatio(40)
	// 	color: DefaultStyle.grey_100
	// }

	function openMainPage(connectionSucceed){
		if (!mainStackViewLoader.item || !mainStackViewLoader.item.currentItem || mainStackViewLoader.item.currentItem.objectName !== "mainPage") mainStackViewLoader.item.replace(mainPage, StackView.Immediate)
        //: "Connexion réussie"
        if (connectionSucceed) mainWindow.showInformationPopup(qsTr("information_popup_connexion_succeed_title"),
                                                               //: "Vous êtes connecté en mode %1"
                                                               qsTr("information_popup_connexion_succeed_message").arg(
                                                               //: interopérable
                                                               qsTr("interoperable")))
	}
	function goToCallHistory() {
		openMainPage()
		mainStackViewLoader.item.currentItem.goToCallHistory()
	}
	function goToNewCall() {
		openMainPage()
		mainStackViewLoader.item.currentItem.goToNewCall()
	}
	function displayContactPage(contactAddress) {
		openMainPage()
		mainStackViewLoader.item?.currentItem.displayContactPage(contactAddress)
	}
	function displayCreateContactPage(name, contactAddress) {
		openMainPage()
		mainStackViewLoader.item?.currentItem.createContact(name, contactAddress)
	}
	function displayChatPage(contactAddress) {
		openMainPage()
		mainStackViewLoader.item?.currentItem.displayChatPage(contactAddress)
	}
	function openChat(chat) {
		openMainPage()
		mainStackViewLoader.item?.currentItem.openChat(chat)
	}
	function transferCallSucceed() {
		openMainPage()
        //: "Appel transféré"
        mainWindow.showInformationPopup(qsTr("call_transfer_successful_toast_title"),
                                        //: "Votre correspondant a été transféré au contact sélectionné"
                                        qsTr("call_transfer_successful_toast_message"))
	}
	function initStackViewItem() {
        if(accountProxy && accountProxy.isInitialized) {
            if (accountProxy.haveAccount) openMainPage()
            // Abratel: no welcome carousel nor SIP form, only the activation (provisioning link) screen
            else mainStackViewLoader.item.replace(activationPage, StackView.Immediate)
        }
    }
	
	function goToLogin() {
		// Abratel: accounts only come from the activation link
		mainStackViewLoader.item.replace(activationPage)
	}

	function scheduleMeeting(subject, addresses) {
		openMainPage()
		mainStackViewLoader.item.currentItem.scheduleMeeting(subject, addresses)
	}

	property bool authenticationPopupOpened: false
	Component {
		id: authenticationPopupComp
		AuthenticationDialog{
			onOpened: mainWindow.authenticationPopupOpened = true
			onClosed: {
				mainWindow.authenticationPopupOpened = false
				destroy()
			}
		}
	}

	function reauthenticateAccount(identity, domain, callback){
		// Abratel 69: the server refused the password of an extension that came from the activation link. The user has
		// no password to type: no dialog; the status indicator of the main screen turns red ("Senha recusada —
		// configure o ramal novamente"). Only an account added by hand (older versions) is still asked for its password.
		var page = mainStackViewLoader.item ? mainStackViewLoader.item.currentItem : null
		if (page && page.objectName === "mainPage" && page.authRefused(identity, domain)) return
		if (authenticationPopupOpened) return
		if (mainStackViewLoader.item?.currentItem.objectName === "loginPage" 
		|| mainStackViewLoader.item?.currentItem.objectName === "sipLoginPage")
			return
		console.log("Showing authentication dialog")
		var popup = authenticationPopupComp.createObject(mainWindow, {"identity": identity, "domain": domain, "callback":callback})	// Callback ownership is not passed
		popup.open()
		popup.announce()
	}

	Connections {
		target: SettingsCpp
		function onAssistantGoDirectlyToThirdPartySipAccountLoginChanged() {
            initStackViewItem()
		}
		function onIsSavedChanged(saved) {
            if (saved) UtilsCpp.showInformationPopup(qsTr("information_popup_success_title"),
                                                                   //: "Les changements ont été sauvegardés"
                                                                   qsTr("information_popup_changes_saved"), true, mainWindow)
        }
	}

	Connections {
		target: LoginPageCpp
		function onRegistrationStateChanged() {
			if (LoginPageCpp.registrationState === LinphoneEnums.RegistrationState.Ok) {
				openMainPage(true)
				proposeH264CodecsDownload()
			}
		}
	}

	Loader {
		id: accountProxyLoader
		active: AppCpp.coreStarted
		sourceComponent: AccountProxy {
            onInitializedChanged: if (isInitialized) {
				mainWindow.accountProxy = this
				mainWindow.initStackViewItem()
            }
		}
	}

	Loader {
		id: mainStackViewLoader
		active: AppCpp.coreStarted
		anchors.fill: parent
		sourceComponent: mainStackViewComp
	}

	Loader {
		anchors.fill: parent
		active: !AppCpp.coreStarted
		sourceComponent: splashScreen
	}

	Loader {
		anchors.fill: parent
		active: AppCpp.coreGlobalState === 4
		sourceComponent: ssoPage
	}

	Component {
		id: mainStackViewComp
		StackView {
			id: mainWindowStackView
			// H264 Cisco codec download
			PayloadTypeProxy {
				id: downloadableVideoPayloadTypeProxy
				filterType: PayloadTypeProxy.Video | PayloadTypeProxy.Downloadable
			}
			Repeater {
				id: codecDownloader
				model: null
				Item {
					Component.onCompleted: {
						if (modelData.core.mimeType == "H264")
							Utils.openCodecOnlineInstallerDialog(mainWindow, modelData.core)
					}
				}
			}
			function proposeH264CodecsDownload() {
				codecDownloader.model = downloadableVideoPayloadTypeProxy
			}
		}
	}

	Component {
		id: splashScreen
		Rectangle {
			color: DefaultStyle.grey_0
			Image {
				anchors.centerIn: parent
				source: AppIcons.splashscreenLogo
                sourceSize.width: Math.min(160, mainWindow.width * 0.6)
                sourceSize.height: Math.min(160, mainWindow.width * 0.6)
                width: Math.min(160, mainWindow.width * 0.6)
                height: Math.min(160, mainWindow.width * 0.6)
			}
		}
	}
	Component {
		id: activationPage
		ActivationPage {
			objectName: "activationPage"
		}
	}
	Component {
		id: welcomePage
		WelcomePage {
			onStartButtonPressed: {
				goToLogin() // Replacing the first item will destroy the old.
				SettingsCpp.setFirstLaunch(false)
			}
		}
	}
	Component {
		id: ssoPage
		// Abratel 68: the SDK is being configured. With an activation link being applied this is the waiting screen
		// ("Ativando o ramal…", text wrapped to the window); otherwise only the logo, like the splash screen. The
		// upstream "single sign on" title, timer and Cancel button are gone (there is no SSO here).
		Rectangle {
			color: DefaultStyle.grey_0
			Image {
				id: logoImage
				anchors.centerIn: parent
				source: AppIcons.splashscreenLogo
                sourceSize.width: Math.min(160, mainWindow.width * 0.6)
                sourceSize.height: Math.min(160, mainWindow.width * 0.6)
                width: Math.min(160, mainWindow.width * 0.6)
                height: Math.min(160, mainWindow.width * 0.6)
			}
			Text {
				objectName: "activatingText"
				visible: AppCpp.abratelActivating
				anchors.top: logoImage.bottom
				anchors.topMargin: 16
				anchors.left: parent.left
				anchors.right: parent.right
				anchors.leftMargin: 12
				anchors.rightMargin: 12
				//: "Ativando o ramal…"
				text: qsTr("abratel_activating")
				Accessible.name: text
				color: DefaultStyle.main2_700
				font.pixelSize: 14
				font.weight: 600
				wrapMode: Text.WordWrap
				horizontalAlignment: Text.AlignHCenter
			}
		}
	}
	Component {
		id: loginPage
		LoginPage {
			objectName: "loginPage"
			onGoBack: openMainPage()
			onUseSIPButtonClicked: mainStackViewLoader.item.push(sipLoginPage)
			onGoToRegister: mainStackViewLoader.item.replace(registerPage)
            showBackButton: false
            StackView.onActivated: if (mainWindow.accountProxy?.haveAccount) showBackButton = true
		}
	}
	Component {
		id: sipLoginPage
		SIPLoginPage {
			objectName: "sipLoginPage"
			onGoBack: {
				if(SettingsCpp.assistantGoDirectlyToThirdPartySipAccountLogin){
					openMainPage()
				}else
					mainStackViewLoader.item.pop()
			}
			onGoToRegister: mainStackViewLoader.item.replace(registerPage)
            showBackButton: false
            StackView.onActivated: if (!SettingsCpp.assistantGoDirectlyToThirdPartySipAccountLogin || mainWindow.accountProxy?.haveAccount) showBackButton = true
		}
	}
	Component {
		id: registerPage
		RegisterPage {
			onReturnToLogin: goToLogin()
            //: "Veuillez valider le captcha sur la page web"
            onBrowserValidationRequested: mainWindow.showLoadingPopup(qsTr("captcha_validation_loading_message"), true)
			Connections {
				target: RegisterPageCpp
				function onNewAccountCreationSucceed(withEmail, address, sipIdentityAddress) {
					mainStackViewLoader.item.push(checkingPage, {"registerWithEmail": withEmail, "address": address, "sipIdentityAddress": sipIdentityAddress})
				}
				function onRegisterNewAccountFailed(errorMessage) {
                    //: "Erreur lors de la création"
                    mainWindow.showInformationPopup(qsTr("assistant_register_error_title"), errorMessage, false)
					mainWindow.closeLoadingPopup()
				}
				function onTokenConversionSucceed(){ mainWindow.closeLoadingPopup()}
			}
		}
	}
	Component {
		id: checkingPage
		RegisterCheckingPage {
			id: registerCheckingPage
			onReturnToRegister: mainStackViewLoader.item.pop()
			onSendCode: (code) => {
				RegisterPageCpp.linkNewAccountUsingCode(code, registerWithEmail, sipIdentityAddress)
			}
			Connections {
				target: RegisterPageCpp
				function onLinkingNewAccountWithCodeSucceed() {
					goToLogin()
					//: "Compte créé"
					mainWindow.showInformationPopup(qsTr("assistant_register_success_title"),
													//: "Le compte a été créé. Vous pouvez maintenant vous connecter"
													qsTr("assistant_register_success_message"), true)
				}
				function onLinkingNewAccountWithCodeFailed(errorMessage) {
					registerCheckingPage.errorMessage = ""
					//: "Erreur dans le code de validation"
					if (errorMessage.length === 0) errorMessage = qsTr("assistant_register_error_code")
					registerCheckingPage.errorMessage = errorMessage
				}
			}
		}
	}
	Component {
		id: securityModePage
		SecurityModePage {
			id: securePage
			onModeSelected: (index) => {
				// TODO : connect to cpp part when ready
				var selectedMode = index == 0 ? "chiffrement" : "interoperable"
				console.debug("[SelectMode]User: User selected mode " + selectedMode)
				openMainPage()
			}
		}
	}
	Component {
		id: mainPage
		AbratelMainLayout {
			id: mainLayout
			objectName: "mainPage"
			onAddAccountRequest: goToLogin()
			onAccountRemoved: {
				initStackViewItem()
			}
			Connections {
				target: mainWindow
				function onCallCreated(){ mainLayout.callCreated() }
			}
			// StackView.onActivated: connectionSecured(0) // TODO : connect to cpp part when ready
		}
	}

}
