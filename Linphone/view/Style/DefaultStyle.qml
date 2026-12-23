pragma Singleton
import QtCore
import QtQuick
import Linphone
import SettingsCpp

QtObject {

	// --- Abratel 69: theme (Settings > Janela > Tema). 0 = same as Windows (default), 1 = light, 2 = dark.
	//     Kept in the local settings of the app ([abratel] themeMode) and applied at once: every colour below is a
	//     binding on "dark". The palette is INVERTED in the dark theme: the names keep their role (grey_0 = surface
	//     and text over an accent, main2_700 = text...), so the accents get lighter there to carry dark text.
	property Settings themeStore: Settings {
		category: "abratel"
		property int themeMode: 0
	}
	// false hides the choice in the Settings and keeps the app in the light theme
	readonly property bool themeAvailable: true
	property int themeMode: themeAvailable ? Math.max(0, Math.min(2, themeStore.themeMode)) : 1
	function setThemeMode(mode) {
		themeStore.themeMode = Math.max(0, Math.min(2, mode))
	}
	// what Windows asks for its applications (Qt::ColorScheme: 0 unknown, 1 light, 2 dark); follows the changes live
	readonly property int systemScheme: Qt.styleHints.colorScheme
	readonly property bool systemDark: systemScheme === 2
	readonly property bool dark: themeMode === 2 || (themeMode === 0 && systemDark)
	// (one line in the log at the start and whenever the choice, the theme of Windows or the result changes)
	property string themeLine: themeText()
	onThemeLineChanged: console.info("[Abratel] tema: " + themeLine)
	Component.onCompleted: console.info("[Abratel] tema: " + themeLine)
	function themeText() {
		return (dark ? "escuro" : "claro") + " (escolha: " + (themeMode === 2 ? "Escuro" : themeMode === 1 ? "Claro" : "Igual ao Windows")
				+ "; Windows: " + (systemScheme === 2 ? "escuro" : systemScheme === 1 ? "claro" : "sem preferência") + ")"
	}
	// colour of a row / key under the mouse or pressed: darker on the light theme, lighter on the dark one
	function hover(c, factor) {
		return dark ? Qt.lighter(c, 1 + (factor - 1) * 4) : Qt.darker(c, factor)
	}
	// the same colour in both themes (glyph over a status colour, shadows)
	readonly property color fixed_white: "#FFFFFF"
	readonly property color fixed_black: "#000000"

	property string themeName: Themes.themes.hasOwnProperty(SettingsCpp.themeMainColor) ? SettingsCpp.themeMainColor : "orange"
	property var currentTheme: dark && Themes.themes.hasOwnProperty(themeName + "_dark")
							  ? Themes.themes[themeName + "_dark"]
							  : Themes.themes[themeName]
    property var main1_100: currentTheme.main100
    property var main1_200: currentTheme.main200
    property var main1_300: currentTheme.main300
    property var main1_500_main: currentTheme.main500
    property var main1_600: currentTheme.main600
    property var main1_700: currentTheme.main700

    property var main2_0: dark ? "#1E2024" : "#FAFEFF"
    property var main2_100: dark ? "#25282E" : "#EEF6F8"
    property var main2_200: dark ? "#343942" : "#DFECF2"
    property var main2_300: dark ? "#4A525E" : "#C0D1D9"
    property var main2_400: dark ? "#7F8B99" : "#9AABB5"
    property var main2_500_main: dark ? "#A3AFBC" : "#6C7A87"
    property var main2_600: dark ? "#C5CFDA" : "#4E6074"
    property var main2_700: dark ? "#E3E9F0" : "#364860"
    property var main2_800: dark ? "#EEF2F6" : "#22334D"
    property var main2_900: dark ? "#F5F7FA" : "#2D3648"

    property var grey_0: dark ? "#1B1C1F" : "#FFFFFF"
    property var grey_100: dark ? "#26282C" : "#F9F9F9"
    property var grey_200: dark ? "#303338" : "#EDEDED"
    property var grey_300: dark ? "#4A4E55" : "#C9C9C9"
    property var grey_400: dark ? "#8A8F98" : "#949494"
    property var grey_500: dark ? "#C4C7CC" : "#4E4E4E"
    property var grey_600: dark ? "#DADCE0" : "#2E3030"
    property var grey_850: dark ? "#3A3D43" : "#D9D9D9"
    property var grey_900: dark ? "#F2F3F5" : "#070707"
    property var grey_1000: "#000000"

    property var keypad_surface: "#1C1D1D"
    property var keypad_field: "#121313"
    property var keypad_border: "#3A3C3C"
    property var keypad_text: "#F2F2F2"
    property var keypad_text_muted: "#8C8C8C"
    property var keypad_icon: "#B0B0B0"
    property var keypad_icon_disabled: "#555757"

    property var warning_600: "#DBB820"
    property var warning_700: dark ? "#E6C93A" : "#AF9308"
    property var danger_500_main: dark ? "#E87373" : "#DD5F5F"
    property var warning_500_main: "#FFDC2E"
    property var danger_700: dark ? "#F09A9A" : "#9E3548"
    property var danger_900: dark ? "#F7C4C4" : "#723333"
    property var success_500_main: "#4FAE80"
    property var success_700: dark ? "#7CC9A3" : "#377d71"
    property var success_900: dark ? "#A9DEC4" : "#1E4C53"
    property var info_500_main: "#4AA8FF"
    property var info_800_main: dark ? "#8CC8FF" : "#02528D"

    property var vue_meter_light_green: "#6FF88D"
    property var vue_meter_dark_green: "#00D916"

    property var account_status_green: dark ? "#8FD6B1" : "#2A7050"
    property var account_status_background_green: dark ? "#1E3A2D" : "#E4F4EC"
    property var account_status_yellow: dark ? "#E6CF5C" : "#776208"
    property var account_status_background_yellow: dark ? "#3A3414" : "#F8F1D4"
    property var account_status_red: dark ? "#F09A9A" : "#B03A3A"
    property var account_status_background_red: dark ? "#402224" : "#FBE9E9"
    property var account_status_grey: dark ? "#C5CFDA" : "#37475A"
    property var account_status_background_grey: dark ? "#2A2F36" : "#E9EDF1"
    
    property real defaultHeight: 1007.0
    property real defaultWidth: 1512.0
    property real maxDp: 0.98
    property real dp: Math.min((Screen.width/Screen.height)/(defaultWidth/defaultHeight), maxDp)

    onDpChanged: {
        console.log("Screen ratio changed", dp)
        AppCpp.setScreenRatio(dp)
    }

    // Warning: Qt 6.8.1 (current version) and previous versions, Qt only support COLRv0 fonts. Don't try to use v1.
    property string emojiFont: "Noto Color Emoji"
    property string flagFont: "Noto Color Emoji"
    property string defaultFont: "Noto Sans"

    property var numericPadPressedButtonColor: dark ? "#2A3138" : "#EEF7F8"

    property var groupCallButtonColor: dark ? "#2A3138" : "#EEF7F8"

    property var placeholders: dark ? "#5A5E66" : "#CACACA"	// No name in design
    
}
