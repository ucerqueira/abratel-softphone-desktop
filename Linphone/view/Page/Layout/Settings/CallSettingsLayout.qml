
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls.Basic as Control
import QtQuick.Dialogs
import Linphone
import SettingsCpp 1.0
import UtilsCpp
import 'qrc:/qt/qml/Linphone/view/Style/buttonStyle.js' as ButtonStyle
import "qrc:/qt/qml/Linphone/view/Control/Tool/Helper/utils.js" as Utils

AbstractSettingsLayout {
	id: mainItem
	width: parent?.width
	contentModel: [
		{
			// Abratel: how the window behaves, first and on its own (the "always on top" switch was hard to find)
			//: "Janela"
			title: qsTr("abratel_settings_window_section"),
			//: "Como a janela do Abratel Phone se comporta"
			subTitle: qsTr("abratel_settings_window_section_subtitle"),
			contentComponent: windowParametersComponent
		},
		{
			//: "Chamadas"
			title: qsTr("abratel_settings_calls_section"),
			subTitle: "",
			contentComponent: genericParametersComponent
		},
		{
            //: "Périphériques"
            title: qsTr("settings_call_devices_title"),
            //: "Vous pouvez modifier les périphériques de sortie audio, le microphone et la caméra de capture."
            subTitle: qsTr("settings_call_devices_subtitle"),
			contentComponent: multiMediaParametersComponent,
			width: 540,
			customRightMargin: 36
		}
	]

	onSave: {
		SettingsCpp.save()
	}
	onUndo: SettingsCpp.undo()

	FileDialog {
		id: fileDialog
		currentFolder: SettingsCpp.ringtoneFolder
		onAccepted: SettingsCpp.ringtonePath = Utils.getSystemPathFromUri(selectedFile)
		nameFilters: ["WAV files (*.wav)", "MKV files (*.mkv)"]
		options: FileDialog.ReadOnly
	}

	// Generic call parameters
	//////////////////////////

    Component {
        id: windowParametersComponent
        ColumnLayout {
            spacing: Utils.getSizeWithScreenRatio(20)
            // Abratel: the main window stays above the other applications (on by default)
            SwitchSetting {
                Layout.fillWidth: true
                objectName: "alwaysOnTopSetting"
                //: "Manter a janela sempre por cima dos outros programas"
                titleText: qsTr("abratel_settings_always_on_top_title")
                //: explanation of the switch
                subTitleText: qsTr("abratel_settings_always_on_top_subtitle")
                propertyName: "alwaysOnTop"
                propertyOwner: SettingsCpp
            }
            // Abratel: "start with Windows" lives here (the Advanced page is hidden)
            SwitchSetting {
                Layout.fillWidth: true
                //: Auto start %1
                titleText: qsTr("abratel_settings_auto_start_title").arg(applicationName)
                propertyName: "autoStart"
                propertyOwner: SettingsCpp
            }
            // Abratel 69: theme of the app: light, dark or the same as Windows (default). It changes at once, in every
            // window, and is kept (DefaultStyle.themeMode): no "Salvar" needed.
            ColumnLayout {
                visible: DefaultStyle.themeAvailable
                Layout.fillWidth: true
                spacing: Utils.getSizeWithScreenRatio(8)
                Text {
                    Layout.fillWidth: true
                    //: "Tema"
                    text: qsTr("abratel_settings_theme_title")
                    Accessible.name: text
                    font: Typography.p2l
                    color: DefaultStyle.main2_600
                    wrapMode: Text.WordWrap
                }
                Text {
                    Layout.fillWidth: true
                    //: "Cores do Abratel Phone: claras, escuras ou as mesmas do Windows. Muda na hora."
                    text: qsTr("abratel_settings_theme_subtitle").arg(applicationName)
                    Accessible.name: text
                    font: Typography.p1
                    color: DefaultStyle.main2_600
                    wrapMode: Text.WordWrap
                }
                Row {
                    objectName: "themeSetting"
                    spacing: 6
                    Repeater {
                        model: [
                            //: "Claro"
                            { mode: 1, text: qsTr("abratel_settings_theme_light") },
                            //: "Escuro"
                            { mode: 2, text: qsTr("abratel_settings_theme_dark") },
                            //: "Igual ao Windows"
                            { mode: 0, text: qsTr("abratel_settings_theme_system") }
                        ]
                        Rectangle {
                            id: themeChoice
                            required property var modelData
                            property bool selected: DefaultStyle.themeMode === modelData.mode
                            width: themeLabel.implicitWidth + 28
                            height: 38
                            radius: 8
                            color: selected ? DefaultStyle.main1_500_main : themeArea.containsMouse ? DefaultStyle.grey_100 : DefaultStyle.grey_0
                            border.width: activeFocus ? 2 : 1
                            border.color: selected ? DefaultStyle.main1_500_main : activeFocus ? DefaultStyle.main2_700 : DefaultStyle.main2_300
                            activeFocusOnTab: true
                            Accessible.role: Accessible.RadioButton
                            Accessible.name: modelData.text
                            Accessible.checkable: true
                            Accessible.checked: selected
                            Accessible.onPressAction: DefaultStyle.setThemeMode(modelData.mode)
                            Keys.onReturnPressed: DefaultStyle.setThemeMode(modelData.mode)
                            Keys.onSpacePressed: DefaultStyle.setThemeMode(modelData.mode)
                            Text {
                                id: themeLabel
                                anchors.centerIn: parent
                                text: themeChoice.modelData.text
                                font: Typography.p1
                                color: themeChoice.selected ? DefaultStyle.grey_0 : DefaultStyle.main2_700
                            }
                            MouseArea {
                                id: themeArea
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: DefaultStyle.setThemeMode(themeChoice.modelData.mode)
                            }
                        }
                    }
                }
            }
        }
    }

    Component {
        id: genericParametersComponent
        ColumnLayout {
            spacing: Utils.getSizeWithScreenRatio(20)
            // Abratel: click sound of the dial keys
            SwitchSetting {
                Layout.fillWidth: true
                objectName: "keySoundSetting"
                //: "Som das teclas"
                titleText: qsTr("abratel_settings_key_sound_title")
                //: "Toca o tom de cada tecla ao discar"
                subTitleText: qsTr("abratel_settings_key_sound_subtitle")
                propertyName: "keySound"
                propertyOwner: SettingsCpp
            }
            // Abratel: second call during a call (call waiting)
            SwitchSetting {
                Layout.fillWidth: true
                objectName: "acceptCallWaitingSetting"
                //: "Aceitar chamada em espera"
                titleText: qsTr("abratel_settings_call_waiting_title")
                //: "Desligado: quem ligar enquanto você está numa chamada recebe sinal de ocupado"
                subTitleText: qsTr("abratel_settings_call_waiting_subtitle")
                propertyName: "acceptCallWaiting"
                propertyOwner: SettingsCpp
            }
            SwitchSetting {
                //: "Annulateur d'écho"
                titleText: qsTr("settings_calls_echo_canceller_title")
                //: "Évite que de l'écho soit entendu par votre correspondant"
                subTitleText: qsTr("settings_calls_echo_canceller_subtitle")
                propertyName: "echoCancellationEnabled"
                propertyOwner: SettingsCpp
            }
			SwitchSetting {
                //: "Noise suppression"
                titleText: qsTr("settings_calls_noise_suppressor_title")
                //: "Cleans up unwanted background noise"
                subTitleText: qsTr("settings_calls_noise_suppressor_subtitle")
                propertyName: "noiseSuppressionEnabled"
                propertyOwner: SettingsCpp
            }
            // Abratel: "Gravar todas as chamadas" (off by default: the user records the calls he wants with the
            // "Gravar" button of the call). On: every call is recorded to a local folder
            SwitchSetting {
                Layout.fillWidth: true
                objectName: "recordAllSetting"
                //: "Gravar todas as chamadas"
                titleText: qsTr("abratel_settings_record_all_title")
                //: "As gravações ficam neste computador, na pasta %1"
                subTitleText: qsTr("abratel_settings_record_all_subtitle").arg(UtilsCpp.getCaptureDirpaths())
                propertyName: "automaticallyRecordCallsEnabled"
                propertyOwner: SettingsCpp
                visible: !SettingsCpp.disableCallRecordings
            }
            MediumButton {
                visible: !SettingsCpp.disableCallRecordings
                style: ButtonStyle.secondary
                //: "Abrir a pasta das gravações"
                text: qsTr("abratel_settings_record_open_folder")
                onClicked: Qt.openUrlExternally("file:///" + UtilsCpp.getCaptureDirpaths().replace(/\\/g, "/"))
            }
            // Abratel: how the keys are sent during a call. RFC 2833 is what the PABX expects.
            RowLayout {
                Layout.fillWidth: true
                spacing: Utils.getSizeWithScreenRatio(20)
                Text {
                    Layout.fillWidth: true
                    //: "Envio de tons (DTMF)"
                    text: qsTr("abratel_settings_dtmf_title")
                    font: Typography.p2l
                    color: DefaultStyle.main2_600
                    wrapMode: Text.WordWrap
                }
                // Every colour of this list is fixed here. With the default rows of the style, the highlighted row
                // (the current one, or the one under the mouse) was written with the "highlighted text" colour of
                // the system palette, white, on a light row: the text vanished.
                Control.ComboBox {
                    id: dtmfBox
                    objectName: "dtmfModeSetting"
                    Layout.preferredWidth: 220
                    Layout.preferredHeight: 40
                    //: "RFC 2833 (padrão)"
                    model: [qsTr("abratel_settings_dtmf_rfc2833"), "SIP INFO"]
                    currentIndex: SettingsCpp.dtmfSipInfo ? 1 : 0
                    onActivated: (index) => SettingsCpp.dtmfSipInfo = (index === 1)
                    Accessible.name: qsTr("abratel_settings_dtmf_title")
                    font: Typography.p1
                    contentItem: Text {
                        leftPadding: 14
                        rightPadding: 34
                        text: dtmfBox.displayText
                        font: dtmfBox.font
                        color: DefaultStyle.main2_700
                        verticalAlignment: Text.AlignVCenter
                        elide: Text.ElideRight
                    }
                    indicator: EffectImage {
                        x: dtmfBox.width - width - 12
                        y: (dtmfBox.height - height) / 2
                        width: 14
                        height: 14
                        imageSource: AppIcons.downArrow
                        colorizationColor: DefaultStyle.main2_500_main
                        fillMode: Image.PreserveAspectFit
                    }
                    background: Rectangle {
                        radius: 8
                        color: dtmfBox.hovered || dtmfBox.down ? DefaultStyle.grey_100 : DefaultStyle.grey_0
                        border.width: 1
                        border.color: dtmfBox.activeFocus || dtmfBox.down ? DefaultStyle.main1_500_main : DefaultStyle.main2_300
                    }
                    delegate: Control.ItemDelegate {
                        id: dtmfRow
                        required property var modelData
                        required property int index
                        property bool isCurrent: dtmfBox.currentIndex === index
                        width: ListView.view ? ListView.view.width : dtmfBox.width
                        height: 38
                        padding: 0
                        highlighted: dtmfBox.highlightedIndex === index
                        contentItem: Text {
                            leftPadding: 14
                            rightPadding: 14
                            text: dtmfRow.modelData
                            font.family: dtmfBox.font.family
                            font.pixelSize: dtmfBox.font.pixelSize
                            font.weight: dtmfRow.isCurrent ? 700 : 400
                            // dark text on white or on the light blue-grey of the highlighted row
                            color: dtmfRow.isCurrent ? DefaultStyle.main1_600 : DefaultStyle.main2_700
                            verticalAlignment: Text.AlignVCenter
                            elide: Text.ElideRight
                        }
                        background: Rectangle {
                            color: dtmfRow.highlighted || dtmfRow.hovered ? DefaultStyle.main2_200 : DefaultStyle.grey_0
                        }
                    }
                    popup: Control.Popup {
                        popupType: Control.Popup.Item
                        y: dtmfBox.height + 2
                        width: dtmfBox.width
                        height: dtmfList.contentHeight + 2
                        padding: 1
                        contentItem: ListView {
                            id: dtmfList
                            clip: true
                            model: dtmfBox.delegateModel
                            currentIndex: dtmfBox.highlightedIndex
                            boundsBehavior: Flickable.StopAtBounds
                        }
                        background: Rectangle {
                            radius: 8
                            color: DefaultStyle.grey_0
                            border.width: 1
                            border.color: DefaultStyle.main2_300
                        }
                    }
                }
            }
            SwitchSetting {
                Layout.fillWidth: true
                //: "Répondre automatiquement aux appels entrants"
                titleText: qsTr("settings_calls_auto_answer_title")
                //: "Les appels entrants seront décrochés automatiquement"
                subTitleText: qsTr("settings_calls_auto_answer_subtitle")
                propertyName: "autoAnswerEnabled"
                propertyOwner: SettingsCpp
            }
            SwitchSetting {
                Layout.fillWidth: true
                //: "Afficher la vue d'appel en arrière-plan"
                titleText: qsTr("settings_calls_call_view_in_background_title")
                //: "La fenêtre d'appel ne passera pas au premier plan"
                subTitleText: qsTr("settings_calls_call_view_in_background_subtitle")
                propertyName: "keepCallViewInBackground"
                propertyOwner: SettingsCpp
            }
            SwitchSetting {
                Layout.fillWidth: true
                //: "Décroché au casque via USB/HID"
                titleText: qsTr("settings_calls_hid_title")
                //: "Permet de contrôler les appels (décrocher, raccrocher, couper le son) avec les boutons d'un casque USB/HID"
                subTitleText: qsTr("settings_calls_hid_subtitle")
                propertyName: "hidEnabled"
                propertyOwner: SettingsCpp
            }
            SwitchSetting {
                //: Tonalités
                titleText: qsTr("settings_call_enable_tones_title")
                //: Activer les tonalités
                subTitleText: qsTr("settings_call_enable_tones_subtitle")
                propertyName: "callToneIndicationsEnabled"
                propertyOwner: SettingsCpp
            }
            SwitchSetting {
				visible: false
                //: "Autoriser la vidéo"
                titleText: qsTr("settings_calls_enable_video_title")
                propertyName: "videoEnabled"
                propertyOwner: SettingsCpp
            }
			DecoratedTextField {
				visible: !SettingsCpp.disableCommandLine
				Layout.fillWidth: true
				propertyName: "commandLine"
				propertyOwner: SettingsCpp
				//: Command line
				title: qsTr("settings_calls_command_line_title")
				placeHolder: qsTr("settings_calls_command_line_title_place_holder")
				useTitleAsPlaceHolder: false
				toValidate: true
			}
			RowLayout {
				ColumnLayout {
					Text {
						//: "Change ringtone"
						text: qsTr("settings_calls_change_ringtone_title")
						font: Typography.p2l
						Layout.fillWidth: true
					}
					RowLayout {
						spacing: Utils.getSizeWithScreenRatio(3)
						Text {
							//: Current ringtone :
							text: qsTr("settings_calls_current_ringtone_filename")
							font: Typography.p1
							wrapMode: Text.WordWrap
							color: DefaultStyle.main2_600
						}
						Text {
							text: SettingsCpp.ringtoneName.length !== 0 ? SettingsCpp.ringtoneName : ""
							font {
								pixelSize: Typography.p1.pixelSize
								// weight: Typography.p1.weight
								italic: true
							}
							color: DefaultStyle.main2_600
							Layout.fillWidth: true
						}
					}
				}
				Item{Layout.fillWidth: true}
				RoundButton {
					style: ButtonStyle.noBackground
					icon.source: AppIcons.arrowSquareOut
					onClicked: {
						fileDialog.open()
					}
					//: Choose ringtone file
					Accessible.name:qsTr("choose_ringtone_file_accessible_name")
				}
			}
		}
	}

	// Multimedia parameters
	////////////////////////

	Component {
		id: multiMediaParametersComponent
		MultimediaSettings {
			ringerDevicesVisible: true
			backgroundVisible: false
            spacing: Utils.getSizeWithScreenRatio(20)
		}
	}
}
