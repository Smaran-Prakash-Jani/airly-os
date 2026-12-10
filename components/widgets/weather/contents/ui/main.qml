// SPDX-License-Identifier: GPL-3.0-or-later
// SPDX-FileCopyrightText: 2026 Vanguard OS

// A weather widget like macOS Tahoe's medium one, on clear glass: the place, the temperature
// now, the sky and the day's high and low, then the next six hours. Forecasts come from
// Open-Meteo (open-meteo.com: free, no account), for the place chosen in the widget's settings;
// they're fetched every half hour.

pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Effects
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.plasma.components as PlasmaComponents
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.plasmoid

PlasmoidItem {
    id: root

    // Fades back while an app is in use and doesn't show on a full-screen Space (Recede.qml).
    Recede { id: recede }
    opacity: recede.shown
    layer.enabled: recede.muted > 0
    layer.effect: MultiEffect { saturation: -recede.muted }

    readonly property bool placed: Plasmoid.configuration.city !== ""
    readonly property bool fahrenheit: Plasmoid.configuration.unit === "fahrenheit"
        || (Plasmoid.configuration.unit === "auto" && Qt.locale().measurementSystem === Locale.ImperialUSSystem)

    // The latest forecast: now, today's high and low, and the next hours.
    property var current: null
    property var today: null
    property var hours: []
    property string problem: ""

    function describe(code, day) {
        if (code === 0) return [i18nc("@info weather", "Clear"), day ? "weather-clear-symbolic" : "weather-clear-night-symbolic"]
        if (code === 1) return [i18nc("@info weather", "Mostly Clear"), day ? "weather-few-clouds-symbolic" : "weather-few-clouds-night-symbolic"]
        if (code === 2) return [i18nc("@info weather", "Partly Cloudy"), day ? "weather-few-clouds-symbolic" : "weather-few-clouds-night-symbolic"]
        if (code === 3) return [i18nc("@info weather", "Cloudy"), "weather-overcast-symbolic"]
        if (code === 45 || code === 48) return [i18nc("@info weather", "Fog"), "weather-fog-symbolic"]
        if (code >= 51 && code <= 57) return [i18nc("@info weather", "Drizzle"), "weather-showers-scattered-symbolic"]
        if (code >= 61 && code <= 67) return [i18nc("@info weather", "Rain"), "weather-showers-symbolic"]
        if (code >= 71 && code <= 77) return [i18nc("@info weather", "Snow"), "weather-snow-symbolic"]
        if (code >= 80 && code <= 82) return [i18nc("@info weather", "Showers"), "weather-showers-symbolic"]
        if (code === 85 || code === 86) return [i18nc("@info weather", "Snow Showers"), "weather-snow-symbolic"]
        if (code >= 95) return [i18nc("@info weather", "Thunderstorms"), "weather-storm-symbolic"]
        return [i18nc("@info weather", "Unknown"), "weather-none-available-symbolic"]
    }
    function degrees(value) {
        return value === undefined || value === null ? "–" : i18nc("@info temperature", "%1°", Math.round(value))
    }
    function hourLabel(date) {
        const twelveHour = Qt.locale().timeFormat(Locale.ShortFormat).toLowerCase().indexOf("ap") >= 0
        return twelveHour ? Qt.formatTime(date, "h AP") : Qt.formatTime(date, "HH")
    }

    function refresh() {
        if (!placed) {
            return
        }
        const url = "https://api.open-meteo.com/v1/forecast"
            + "?latitude=" + Plasmoid.configuration.latitude
            + "&longitude=" + Plasmoid.configuration.longitude
            + "&current=temperature_2m,weather_code,is_day"
            + "&hourly=temperature_2m,weather_code,is_day"
            + "&daily=temperature_2m_max,temperature_2m_min"
            + "&timezone=auto&forecast_days=2"
            + (fahrenheit ? "&temperature_unit=fahrenheit" : "")
        const request = new XMLHttpRequest()
        request.onreadystatechange = () => {
            if (request.readyState !== XMLHttpRequest.DONE) {
                return
            }
            if (request.status !== 200) {
                problem = i18nc("@info", "Weather unavailable")
                return
            }
            try {
                const data = JSON.parse(request.responseText)
                current = {
                    temperature: data.current.temperature_2m,
                    code: data.current.weather_code,
                    day: data.current.is_day === 1,
                }
                today = { high: data.daily.temperature_2m_max[0], low: data.daily.temperature_2m_min[0] }
                // The next six hours, from the hour that's running (times are the place's own).
                const now = data.current.time.substring(0, 13)
                let first = data.hourly.time.findIndex(time => time.substring(0, 13) >= now)
                first = Math.max(0, first)
                const next = []
                for (let i = first; i < Math.min(first + 6, data.hourly.time.length); ++i) {
                    next.push({
                        time: i === first ? i18nc("@info the current hour", "Now") : hourLabel(new Date(data.hourly.time[i])),
                        temperature: data.hourly.temperature_2m[i],
                        code: data.hourly.weather_code[i],
                        day: data.hourly.is_day[i] === 1,
                    })
                }
                hours = next
                problem = ""
            } catch (error) {
                problem = i18nc("@info", "Weather unavailable")
            }
        }
        request.open("GET", url)
        request.send()
    }

    Plasmoid.backgroundHints: PlasmaCore.Types.NoBackground
    preferredRepresentation: fullRepresentation
    toolTipMainText: placed ? Plasmoid.configuration.city : i18nc("@info:tooltip", "Weather")
    toolTipSubText: current ? describe(current.code, current.day)[0] + " " + degrees(current.temperature) : ""

    Component.onCompleted: refresh()
    // A new place writes its name and position one after another: wait for all of it.
    Connections {
        target: Plasmoid.configuration
        function onCityChanged() { settle.restart() }
        function onLatitudeChanged() { settle.restart() }
        function onLongitudeChanged() { settle.restart() }
        function onUnitChanged() { settle.restart() }
    }
    Timer {
        id: settle
        interval: 300
        onTriggered: root.refresh()
    }
    Timer {
        interval: 30 * 60 * 1000
        running: root.placed
        repeat: true
        onTriggered: root.refresh()
    }

    fullRepresentation: Item {
        Layout.minimumWidth: Kirigami.Units.gridUnit * 14
        Layout.minimumHeight: Kirigami.Units.gridUnit * 7
        Layout.preferredWidth: Kirigami.Units.gridUnit * 20
        Layout.preferredHeight: Kirigami.Units.gridUnit * 9

        Card {
            id: card
            anchors.fill: parent
            anchors.margins: Kirigami.Units.smallSpacing

            // No place yet: ask for one.
            ColumnLayout {
                anchors.fill: parent
                visible: !root.placed
                spacing: Kirigami.Units.smallSpacing
                PlasmaComponents.Label {
                    color: card.ink
                    text: i18nc("@title", "Weather")
                    font.weight: Font.Bold
                    font.pointSize: Kirigami.Theme.defaultFont.pointSize * 1.2
                }
                PlasmaComponents.Label {
                    color: card.ink
                    Layout.fillWidth: true
                    text: i18nc("@info", "Choose a city to see its weather.")
                    wrapMode: Text.Wrap
                    opacity: 0.8
                }
                Item { Layout.fillHeight: true }
                PlasmaComponents.Button {
                    text: i18nc("@action:button", "Choose City…")
                    icon.name: "mark-location"
                    onClicked: Plasmoid.internalAction("configure").trigger()
                }
            }

            ColumnLayout {
                anchors.fill: parent
                visible: root.placed
                spacing: 0

                RowLayout {
                    Layout.fillWidth: true
                    ColumnLayout {
                        spacing: 0
                        PlasmaComponents.Label {
                            color: card.ink
                            text: Plasmoid.configuration.city
                            font.weight: Font.Bold
                            font.pointSize: Kirigami.Theme.defaultFont.pointSize * 1.15
                        }
                        PlasmaComponents.Label {
                            color: card.ink
                            text: root.current ? root.degrees(root.current.temperature) : "–"
                            font.weight: Font.Light
                            font.pointSize: Kirigami.Theme.defaultFont.pointSize * 3.2
                        }
                    }
                    Item { Layout.fillWidth: true }
                    ColumnLayout {
                        Layout.alignment: Qt.AlignTop
                        spacing: 2
                        Kirigami.Icon {
                            Layout.alignment: Qt.AlignRight
                            Layout.preferredWidth: Kirigami.Units.iconSizes.smallMedium
                            Layout.preferredHeight: Layout.preferredWidth
                            source: root.current ? root.describe(root.current.code, root.current.day)[1] : "weather-none-available-symbolic"
                            isMask: true
                            color: card.ink
                        }
                        Item { Layout.preferredHeight: Kirigami.Units.largeSpacing }
                        PlasmaComponents.Label {
                            color: card.ink
                            Layout.alignment: Qt.AlignRight
                            text: root.problem !== "" ? root.problem : root.current ? root.describe(root.current.code, root.current.day)[0] : ""
                            font.weight: Font.DemiBold
                        }
                        PlasmaComponents.Label {
                            color: card.ink
                            Layout.alignment: Qt.AlignRight
                            visible: !!root.today
                            text: root.today ? i18nc("@info high and low temperature", "H:%1 L:%2", root.degrees(root.today.high), root.degrees(root.today.low)) : ""
                            font.weight: Font.DemiBold
                        }
                    }
                }
                Item { Layout.fillHeight: true }
                // The next hours.
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 0
                    Repeater {
                        model: root.hours
                        // Each hour takes an equal share of the row, its column centred in it.
                        delegate: Item {
                            id: hour
                            required property var modelData
                            Layout.fillWidth: true
                            Layout.preferredWidth: 1
                            implicitHeight: column.implicitHeight
                            ColumnLayout {
                                id: column
                                anchors.horizontalCenter: parent.horizontalCenter
                                spacing: Kirigami.Units.smallSpacing
                                PlasmaComponents.Label {
                                    color: card.ink
                                    Layout.alignment: Qt.AlignHCenter
                                    text: hour.modelData.time
                                    font.weight: Font.DemiBold
                                    opacity: 0.75
                                }
                                Kirigami.Icon {
                                    Layout.alignment: Qt.AlignHCenter
                                    Layout.preferredWidth: Kirigami.Units.iconSizes.small
                                    Layout.preferredHeight: Layout.preferredWidth
                                    source: root.describe(hour.modelData.code, hour.modelData.day)[1]
                                    isMask: true
                                    color: card.ink
                                }
                                PlasmaComponents.Label {
                                    color: card.ink
                                    Layout.alignment: Qt.AlignHCenter
                                    text: root.degrees(hour.modelData.temperature)
                                    font.weight: Font.DemiBold
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
