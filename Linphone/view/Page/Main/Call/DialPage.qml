import QtQuick
import QtQuick.Layouts
import QtQuick.Controls.Basic as Control
import Linphone
import UtilsCpp
import "qrc:/qt/qml/Linphone/view/Control/Tool/Helper/utils.js" as Utils

// Abratel: dial screen. Only the number field and the numeric pad
// (digits, *, #, "+" on long-press 0, call and erase buttons). No history, no suggestions.
FocusScope {
	id: mainItem

	function launchCall() {
		var number = numberField.text.trim()
		if (number.length === 0)
			return
		UtilsCpp.createCall(number)
		numberField.text = ""
	}

	onVisibleChanged: if (visible) numberField.forceActiveFocus()
	Component.onCompleted: numberField.forceActiveFocus()

	ColumnLayout {
		anchors.centerIn: parent
		spacing: Utils.getSizeWithScreenRatio(28)

		Control.TextField {
			id: numberField
			focus: true
			Layout.alignment: Qt.AlignHCenter
			Layout.preferredWidth: Utils.getSizeWithScreenRatio(360)
			Layout.preferredHeight: Utils.getSizeWithScreenRatio(64)
			horizontalAlignment: TextInput.AlignHCenter
			verticalAlignment: TextInput.AlignVCenter
			font.pixelSize: Utils.getSizeWithScreenRatio(32)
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

		NumericPad {
			id: numPad
			Layout.alignment: Qt.AlignHCenter
			onButtonPressed: (text) => {
				numberField.text = numberField.text + text
			}
			onWipe: {
				if (numberField.text.length > 0)
					numberField.text = numberField.text.slice(0, -1)
			}
			onLaunchCall: mainItem.launchCall()
		}
	}
}
