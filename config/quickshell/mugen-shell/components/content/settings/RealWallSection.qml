pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import "../../../lib" as Theme

ColumnLayout {
    id: page

    required property var theme
    required property var settingsManager
    signal changed(string key, var value)

    readonly property bool eye: settingsManager.realWallObject === "eye"

    spacing: 7

    SettingToggle {
        theme: page.theme
        label: "Real Wall"
        detail: !Theme.Lilith.realWallSupported ? "Starts at your next login, with the updated Lilith"
            : value ? "Super+W and the wallpaper picker are off meanwhile"
            : "An ASCII object in the theme's colors; it turns with the canvas"
        value: page.settingsManager.realWallEnabled
        onChanged: next => page.changed("realWallEnabled", next)
    }
    SettingChoices {
        visible: page.settingsManager.realWallEnabled
        theme: page.theme
        label: "Object"
        detail: !page.eye ? ""
            : !Theme.Lilith.realWallObjects.split(" ").includes("eye") ? "The eye opens at your next login, with the updated Lilith"
            : "It follows the pointer"
        choices: [{ label: "Ring", value: "ring" }, { label: "Planet", value: "planet" }, { label: "Eye", value: "eye" }]
        value: page.settingsManager.realWallObject
        onChanged: next => page.changed("realWallObject", next)
    }
    SettingToggle {
        visible: page.settingsManager.realWallEnabled
        theme: page.theme
        label: "Inverted colors"
        detail: !Theme.Lilith.realWallInvertible ? "Starts at your next login, with the updated Lilith"
            : "Black on the theme's color. Paper themes: their ink on white"
        value: page.settingsManager.realWallInverted
        onChanged: next => page.changed("realWallInverted", next)
    }
    SettingToggle {
        visible: page.settingsManager.realWallEnabled
        theme: page.theme
        label: page.eye ? "Keep breathing" : "Keep spinning"
        detail: page.eye ? "Off, it only moves with the pointer or the canvas and costs nothing at rest"
            : "Off, it only moves when you push it and costs nothing at rest"
        value: page.settingsManager.realWallSpin
        onChanged: next => page.changed("realWallSpin", next)
    }
}
