import QtQuick
import QtQuick.Controls.Basic as Control
import QtQuick.Effects
import Linphone
import CustomControls 1.0
import "qrc:/qt/qml/Linphone/view/Control/Tool/Helper/utils.js" as Utils

Control.Popup{
	id: mainItem
	padding: 0
	property color underlineColor : DefaultStyle.main1_500_main
    property real radius: Utils.getSizeWithScreenRatio(16)
	property bool hovered: mouseArea.containsMouse
	property bool keyboardFocus: FocusHelper.keyboardFocus

	background: Item{
		Rectangle {
			visible: mainItem.underlineColor != undefined
			width: mainItem.width
            height: mainItem.height +Utils.getSizeWithScreenRatio(2)
			color: mainItem.underlineColor
			radius: mainItem.radius
		}
		Rectangle{
			id: backgroundItem
			width: mainItem.width
			height: mainItem.height
			radius: mainItem.radius
			color: DefaultStyle.grey_0
			// (Abratel 69: on the dark theme the shadow does not show: a line marks the edge)
			border.color: DefaultStyle.dark ? DefaultStyle.main2_300 : DefaultStyle.grey_0
		}
		MultiEffect {
			anchors.fill: backgroundItem
			source: backgroundItem
			shadowEnabled: true
			shadowColor: DefaultStyle.grey_1000
			shadowBlur: 0.1
			shadowOpacity: 0.1
		}
		MouseArea {
			id: mouseArea
			anchors.fill: parent
			hoverEnabled: true
		}
	}
}
