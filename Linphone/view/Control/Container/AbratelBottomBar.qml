import QtQuick
import QtQuick.Layouts
import Linphone
import 'qrc:/qt/qml/Linphone/view/Control/Tool/Helper/utils.js' as Utils

// Abratel: bottom navigation bar (Discar - Contatos - Historico), same pattern as the Android app.
// Keeps the small API MainLayout used on VerticalTabBar (model, currentIndex, count, visibleCount, initButtons...).
Rectangle {
	id: mainItem
	property var model: []
	property int currentIndex: 0
	property int count: model ? model.length : 0
	property int visibleCount: count
	property AccountGui defaultAccount
	// Missed calls badge, shown on the entry whose model has "badge": true
	property int missedCalls: defaultAccount && defaultAccount.core ? (defaultAccount.core.unreadCallNotifications || 0) : 0

	function initButtons() {}
	function updateVisibleCount() {}

	color: DefaultStyle.grey_0
	implicitHeight: Utils.getSizeWithScreenRatio(64)

	Rectangle {
		anchors.top: parent.top
		width: parent.width
		height: 1
		color: DefaultStyle.main2_200
	}
	RowLayout {
		anchors.fill: parent
		spacing: 0
		Repeater {
			model: mainItem.model
			Item {
				id: entry
				required property int index
				required property var modelData
				property bool selected: mainItem.currentIndex === index
				objectName: "mainTab" + index
				Layout.fillWidth: true
				Layout.fillHeight: true
				Layout.preferredWidth: 1
				activeFocusOnTab: true
				Accessible.role: Accessible.PageTab
				Accessible.name: modelData.label
				Keys.onReturnPressed: mainItem.currentIndex = index
				Keys.onSpacePressed: mainItem.currentIndex = index
				Rectangle {
					// Keyboard focus indicator
					anchors.fill: parent
					anchors.margins: Utils.getSizeWithScreenRatio(4)
					visible: entry.activeFocus
					color: "transparent"
					border.color: DefaultStyle.main2_900
					border.width: Utils.getSizeWithScreenRatio(2)
					radius: Utils.getSizeWithScreenRatio(5)
				}
				ColumnLayout {
					anchors.centerIn: parent
					spacing: Utils.getSizeWithScreenRatio(2)
					Item {
						Layout.alignment: Qt.AlignHCenter
						Layout.preferredWidth: Utils.getSizeWithScreenRatio(26)
						Layout.preferredHeight: Utils.getSizeWithScreenRatio(26)
						EffectImage {
							anchors.fill: parent
							imageSource: entry.selected ? entry.modelData.selectedIcon : entry.modelData.icon
							colorizationColor: entry.selected ? DefaultStyle.main1_500_main : DefaultStyle.main2_500_main
							fillMode: Image.PreserveAspectFit
						}
						Rectangle {
							visible: !!entry.modelData.badge && mainItem.missedCalls > 0
							anchors.left: parent.right
							anchors.leftMargin: -Utils.getSizeWithScreenRatio(6)
							anchors.top: parent.top
							anchors.topMargin: -Utils.getSizeWithScreenRatio(4)
							width: Math.max(height, badgeText.implicitWidth + Utils.getSizeWithScreenRatio(8))
							height: Utils.getSizeWithScreenRatio(16)
							radius: height / 2
							color: DefaultStyle.danger_500_main
							Text {
								id: badgeText
								anchors.centerIn: parent
								text: mainItem.missedCalls > 99 ? "99+" : mainItem.missedCalls
								color: DefaultStyle.grey_0
								font.pixelSize: Utils.getSizeWithScreenRatio(10)
								font.weight: 700
							}
						}
					}
					Text {
						Layout.alignment: Qt.AlignHCenter
						text: entry.modelData.label
						color: entry.selected ? DefaultStyle.main1_500_main : DefaultStyle.main2_500_main
						font.pixelSize: Utils.getSizeWithScreenRatio(12)
						font.weight: entry.selected ? 700 : 400
					}
				}
				MouseArea {
					anchors.fill: parent
					cursorShape: Qt.PointingHandCursor
					onClicked: mainItem.currentIndex = entry.index
				}
			}
		}
	}
}
