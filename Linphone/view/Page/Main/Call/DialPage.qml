import QtQuick
import QtQuick.Layouts
import QtQuick.Controls.Basic as Control
import Linphone
import UtilsCpp
import "qrc:/qt/qml/Linphone/view/Control/Tool/Helper/utils.js" as Utils

// Abratel: dial screen. It uses the whole window: the number field, the 4x3 keypad and the
// call / erase row share all the available height (big keys, big digits).
// Only digits, *, # ("+" on long-press 0), erase and call. No history, no suggestions.
FocusScope {
	id: mainItem

	function launchCall() {
		var number = numberField.text.trim()
		if (number.length === 0)
			return
		UtilsCpp.createCall(number)
		numberField.text = ""
	}
	function press(key) {
		numberField.text = numberField.text + key
	}
	function wipe() {
		if (numberField.text.length > 0)
			numberField.text = numberField.text.slice(0, -1)
	}

	onVisibleChanged: if (visible) numberField.forceActiveFocus()
	Component.onCompleted: numberField.forceActiveFocus()

	// 6 rows: number field (a bit taller), 4 key rows, call/erase row
	readonly property real rowSpacing: Math.max(6, height * 0.015)
	readonly property real unit: Math.max(24, (height - 2 * rowSpacing - 5 * rowSpacing) / 6.2)

	component DialKey: Rectangle {
		id: key
		property string label
		property string subLabel: ""
		property color baseColor: DefaultStyle.grey_100
		property color textColor: DefaultStyle.main2_700
		property string iconSource: ""
		property color iconColor: DefaultStyle.grey_0
		signal clicked
		signal longPressed

		Layout.fillWidth: true
		Layout.fillHeight: true
		Layout.preferredWidth: 1
		radius: Math.min(width, height) * 0.2
		color: keyArea.pressed ? Qt.darker(baseColor, 1.12) : keyArea.containsMouse ? Qt.darker(baseColor, 1.05) : baseColor
		border.width: activeFocus ? Utils.getSizeWithScreenRatio(3) : 0
		border.color: DefaultStyle.main2_900
		activeFocusOnTab: true
		Accessible.role: Accessible.Button
		Accessible.name: label
		Accessible.onPressAction: key.clicked()
		Keys.onReturnPressed: key.clicked()
		Keys.onSpacePressed: key.clicked()

		Text {
			visible: key.iconSource.length === 0
			anchors.centerIn: parent
			anchors.verticalCenterOffset: key.subLabel.length > 0 ? -key.height * 0.08 : 0
			text: key.label
			color: key.textColor
			font.pixelSize: Math.max(12, key.height * 0.5)
			font.weight: 500
		}
		Text {
			visible: key.subLabel.length > 0
			anchors.horizontalCenter: parent.horizontalCenter
			anchors.bottom: parent.bottom
			anchors.bottomMargin: key.height * 0.06
			text: key.subLabel
			color: DefaultStyle.main2_500_main
			font.pixelSize: Math.max(10, key.height * 0.2)
		}
		EffectImage {
			visible: key.iconSource.length > 0
			anchors.centerIn: parent
			width: Math.min(key.height * 0.5, key.width * 0.5)
			height: width
			imageSource: key.iconSource
			colorizationColor: key.iconColor
			fillMode: Image.PreserveAspectFit
		}
		MouseArea {
			id: keyArea
			anchors.fill: parent
			hoverEnabled: true
			cursorShape: Qt.PointingHandCursor
			onClicked: (mouse) => {
				if (!mouse.wasHeld)
					key.clicked()
			}
			onPressAndHold: key.longPressed()
		}
	}

	ColumnLayout {
		anchors.fill: parent
		anchors.topMargin: mainItem.rowSpacing
		anchors.bottomMargin: mainItem.rowSpacing
		anchors.leftMargin: Math.max(Utils.getSizeWithScreenRatio(24), mainItem.width * 0.08)
		anchors.rightMargin: Math.max(Utils.getSizeWithScreenRatio(24), mainItem.width * 0.08)
		spacing: mainItem.rowSpacing

		Control.TextField {
			id: numberField
			focus: true
			Layout.fillWidth: true
			Layout.preferredHeight: mainItem.unit * 1.2
			horizontalAlignment: TextInput.AlignHCenter
			verticalAlignment: TextInput.AlignVCenter
			font.pixelSize: Math.max(18, Math.min(mainItem.unit * 0.62, width / 12))
			font.weight: 500
			color: DefaultStyle.main2_700
			//: "Digite o número"
			placeholderText: qsTr("abratel_dial_number_placeholder")
			placeholderTextColor: DefaultStyle.main2_400
			inputMethodHints: Qt.ImhDialableCharactersOnly
			validator: RegularExpressionValidator {
				regularExpression: /[0-9*#+]*/
			}
			selectByMouse: true
			//: "Número"
			Accessible.name: qsTr("abratel_dial_number_accessible_name")
			background: Item {
				Rectangle {
					anchors.bottom: parent.bottom
					width: parent.width
					height: Utils.getSizeWithScreenRatio(2)
					color: numberField.activeFocus ? DefaultStyle.main1_500_main : DefaultStyle.main2_200
				}
			}
			Keys.onReturnPressed: mainItem.launchCall()
			Keys.onEnterPressed: mainItem.launchCall()
		}

		Repeater {
			model: [["1", "2", "3"], ["4", "5", "6"], ["7", "8", "9"], ["*", "0", "#"]]
			RowLayout {
				id: keyRow
				required property var modelData
				Layout.fillWidth: true
				Layout.preferredHeight: mainItem.unit
				spacing: mainItem.rowSpacing
				Repeater {
					model: keyRow.modelData
					DialKey {
						required property string modelData
						label: modelData
						subLabel: modelData === "0" ? "+" : ""
						onClicked: mainItem.press(modelData)
						onLongPressed: mainItem.press(modelData === "0" ? "+" : modelData)
					}
				}
			}
		}

		RowLayout {
			Layout.fillWidth: true
			Layout.preferredHeight: mainItem.unit
			spacing: mainItem.rowSpacing
			Item {
				Layout.fillWidth: true
				Layout.fillHeight: true
				Layout.preferredWidth: 1
			}
			DialKey {
				//: "Ligar"
				label: qsTr("abratel_dial_call")
				iconSource: AppIcons.phone
				baseColor: DefaultStyle.success_500_main
				onClicked: mainItem.launchCall()
			}
			DialKey {
				//: "Apagar"
				label: qsTr("abratel_dial_erase")
				iconSource: AppIcons.backspaceFill
				iconColor: DefaultStyle.main2_600
				baseColor: DefaultStyle.grey_0
				onClicked: mainItem.wipe()
				onLongPressed: numberField.text = ""
			}
		}
	}
}
