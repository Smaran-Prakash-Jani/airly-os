// SPDX-License-Identifier: GPL-3.0-or-later
// SPDX-FileCopyrightText: 2026 Airly OS

// The widgets at the bottom of Notification Centre, under the notifications, like a Mac's: the
// calendar, the weather (for the place chosen in the desktop's Weather widget), what's playing,
// the notch's tasks, the battery and the system. "Edit Widgets" puts a minus on each to take it
// away and lists the ones taken away, to add back; the choice is kept (centreWidgets).

pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.ksysguard.sensors as Sensors
import org.kde.plasma.plasma5support as P5Support
import org.kde.plasma.private.battery as Battery
import org.kde.plasma.private.mpris as Mpris
import org.kde.plasma.plasmoid
import org.airlyos.shell as Shell

Column {
    id: widgets

    property bool open: false // Notification Centre shows: the data is fresh then
    property date now: new Date()
    property real gap: Kirigami.Units.gridUnit * 0.6
    property bool editing: false

    readonly property var all: ["upnext", "weather", "music", "tasks", "battery", "system"]
    readonly property var shown: Plasmoid.configuration.centreWidgets.filter(id => all.indexOf(id) >= 0)
    readonly property var hidden: all.filter(id => shown.indexOf(id) < 0)
    readonly property bool dark: Kirigami.ColorUtils.brightnessForColor(Kirigami.Theme.backgroundColor) === Kirigami.ColorUtils.Dark
    readonly property real radius: Math.round(Kirigami.Units.gridUnit * 1.15)

    function title(id) {
        return {
            upnext: i18nc("@title widget", "Calendar"),
            weather: i18nc("@title widget", "Weather"),
            music: i18nc("@title widget", "Now Playing"),
            tasks: i18nc("@title widget", "Tasks"),
            battery: i18nc("@title widget", "Battery"),
            system: i18nc("@title widget", "System")
        }[id] || id
    }
    function symbol(id) {
        return {
            upnext: "view-calendar-symbolic", weather: "weather-few-clouds-symbolic",
            music: "media-playback-start-symbolic", tasks: "checkbox-symbolic",
            battery: "battery-good-symbolic", system: "cpu-symbolic"
        }[id] || "widget-alternatives-symbolic"
    }
    function hide(id) {
        Plasmoid.configuration.centreWidgets = shown.filter(other => other !== id)
    }
    function add(id) {
        Plasmoid.configuration.centreWidgets = shown.concat([id])
    }

    onOpenChanged: {
        if (open) {
            refreshWeather()
            refreshTasks()
        } else {
            editing = false
        }
    }

    spacing: gap

    // A pane of glass, like the notifications'.
    component Glass: Item {
        Shell.GlassArea {
            anchors.fill: parent
            radius: widgets.radius
        }
        Rectangle {
            anchors.fill: parent
            radius: widgets.radius
            color: widgets.dark ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(1, 1, 1, 0.4)
        }
    }
    component Caption: Text {
        color: Qt.alpha(Kirigami.Theme.textColor, 0.6)
        font.pointSize: Kirigami.Theme.smallFont.pointSize
        font.weight: Font.DemiBold
        elide: Text.ElideRight
    }
    component Ring: Item {
        id: ring
        property real value: 0 // 0..1
        property color color: Kirigami.Theme.highlightColor
        property string label: ""
        property string caption: ""
        implicitWidth: Kirigami.Units.gridUnit * 3.2
        implicitHeight: implicitWidth + captionText.implicitHeight
        Canvas {
            id: canvas
            width: ring.implicitWidth
            height: width
            onPaint: {
                const c = getContext("2d")
                c.reset()
                const line = width * 0.1
                const r = width / 2 - line
                c.lineWidth = line
                c.lineCap = "round"
                c.strokeStyle = Qt.alpha(Kirigami.Theme.textColor, 0.15)
                c.beginPath()
                c.arc(width / 2, height / 2, r, 0, 2 * Math.PI)
                c.stroke()
                c.strokeStyle = ring.color
                c.beginPath()
                c.arc(width / 2, height / 2, r, -Math.PI / 2, -Math.PI / 2 + 2 * Math.PI * Math.max(0.001, Math.min(1, ring.value)))
                c.stroke()
            }
            Connections {
                target: ring
                function onValueChanged() { canvas.requestPaint() }
                function onColorChanged() { canvas.requestPaint() }
            }
            Text {
                anchors.centerIn: parent
                text: ring.label
                color: Kirigami.Theme.textColor
                font.weight: Font.DemiBold
                font.features: { "tnum": 1 }
            }
        }
        Text {
            id: captionText
            anchors.top: canvas.bottom
            anchors.horizontalCenter: canvas.horizontalCenter
            text: ring.caption
            color: Qt.alpha(Kirigami.Theme.textColor, 0.6)
            font.pointSize: Kirigami.Theme.smallFont.pointSize
        }
    }

    // The widgets ////////////////////////////////////////////////////////////////////////
    Repeater {
        model: widgets.shown
        delegate: Item {
            id: slot
            required property string modelData
            width: widgets.width
            height: card.item ? card.item.implicitHeight : 0

            Loader {
                id: card
                width: parent.width
                sourceComponent: slot.modelData === "upnext" ? upNext
                    : slot.modelData === "weather" ? weather
                    : slot.modelData === "music" ? music
                    : slot.modelData === "tasks" ? tasks
                    : slot.modelData === "battery" ? battery
                    : system
            }
            // Editing: a minus on the corner takes the widget away.
            QQC2.AbstractButton {
                x: -width * 0.3
                y: -height * 0.3
                width: Kirigami.Units.gridUnit * 1.3
                height: width
                visible: widgets.editing
                scale: visible ? 1 : 0.5
                Accessible.name: i18nc("@action:button", "Remove %1", widgets.title(slot.modelData))
                onClicked: widgets.hide(slot.modelData)
                background: Rectangle {
                    radius: width / 2
                    color: widgets.dark ? "#5a5d66" : "#d4d6dc"
                    Rectangle {
                        anchors.centerIn: parent
                        width: parent.width * 0.5
                        height: Math.max(2, Math.round(parent.width * 0.12))
                        radius: height / 2
                        color: Kirigami.Theme.textColor
                    }
                }
            }
            // Gently rocking while editing, as on a phone.
            SequentialAnimation on rotation {
                running: widgets.editing
                loops: Animation.Infinite
                onRunningChanged: if (!running) slot.rotation = 0
                NumberAnimation { to: 0.6; duration: 140 }
                NumberAnimation { to: -0.6; duration: 280 }
                NumberAnimation { to: 0; duration: 140 }
            }
        }
    }

    // Editing: the widgets taken away, to add back.
    Flow {
        width: widgets.width
        spacing: Kirigami.Units.smallSpacing * 2
        visible: widgets.editing && widgets.hidden.length > 0
        Repeater {
            model: widgets.hidden
            delegate: QQC2.AbstractButton {
                id: chip
                required property string modelData
                implicitHeight: Kirigami.Units.gridUnit * 1.8
                implicitWidth: chipRow.implicitWidth + Kirigami.Units.gridUnit
                hoverEnabled: true
                onClicked: widgets.add(modelData)
                background: Item {
                    Shell.GlassArea { anchors.fill: parent; radius: height / 2 }
                    Rectangle {
                        anchors.fill: parent
                        radius: height / 2
                        color: widgets.dark ? Qt.rgba(1, 1, 1, chip.hovered ? 0.16 : 0.08) : Qt.rgba(1, 1, 1, chip.hovered ? 0.55 : 0.4)
                    }
                }
                contentItem: Item {
                    Row {
                        id: chipRow
                        anchors.centerIn: parent
                        spacing: Kirigami.Units.smallSpacing
                        Kirigami.Icon {
                            anchors.verticalCenter: parent.verticalCenter
                            width: Kirigami.Units.iconSizes.small
                            height: width
                            source: "list-add-symbolic"
                            color: "#34c759"
                            isMask: true
                        }
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: widgets.title(chip.modelData)
                            color: Kirigami.Theme.textColor
                            font.weight: Font.Medium
                        }
                    }
                }
            }
        }
    }

    // Edit Widgets / Done, at the bottom, in the middle.
    Item {
        width: widgets.width
        height: editButton.implicitHeight
        QQC2.AbstractButton {
            id: editButton
            anchors.horizontalCenter: parent.horizontalCenter
            implicitHeight: Math.round(Kirigami.Units.gridUnit * 1.6)
            implicitWidth: editLabel.implicitWidth + Kirigami.Units.largeSpacing * 3
            hoverEnabled: true
            onClicked: widgets.editing = !widgets.editing
            background: Item {
                Shell.GlassArea { anchors.fill: parent; radius: height / 2 }
                Rectangle {
                    anchors.fill: parent
                    radius: height / 2
                    color: widgets.editing ? Kirigami.Theme.highlightColor
                        : widgets.dark ? Qt.rgba(1, 1, 1, editButton.hovered ? 0.15 : 0.08) : Qt.rgba(1, 1, 1, editButton.hovered ? 0.52 : 0.4)
                }
            }
            contentItem: Text {
                id: editLabel
                text: widgets.editing ? i18nc("@action:button", "Done") : i18nc("@action:button", "Edit Widgets")
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
                color: widgets.editing ? Kirigami.Theme.highlightedTextColor : Kirigami.Theme.textColor
                font.pointSize: Kirigami.Theme.smallFont.pointSize
                font.weight: Font.Medium
            }
        }
    }

    // Calendar ///////////////////////////////////////////////////////////////////////////
    Component {
        id: upNext
        CalendarCard {
            now: widgets.now
        }
    }

    // Weather ////////////////////////////////////////////////////////////////////////////
    property var place: null
    property var forecast: null
    function refreshWeather() {
        placeSource.connectSource("/usr/libexec/airly/weather-place # " + Date.now())
    }
    P5Support.DataSource {
        id: placeSource
        engine: "executable"
        onNewData: (source, data) => {
            disconnectSource(source)
            try {
                const found = JSON.parse(data.stdout || "{}")
                widgets.place = found.city ? found : null
            } catch (error) {
                widgets.place = null
            }
            if (!widgets.place) {
                widgets.forecast = null
                return
            }
            const fahrenheit = widgets.place.unit === "fahrenheit"
                || (widgets.place.unit === "auto" && Qt.locale().measurementSystem === Locale.ImperialUSSystem)
            const request = new XMLHttpRequest()
            request.onreadystatechange = () => {
                if (request.readyState !== XMLHttpRequest.DONE || request.status !== 200) {
                    return
                }
                try {
                    const answer = JSON.parse(request.responseText)
                    const days = []
                    for (let i = 0; i < Math.min(5, answer.daily.time.length); ++i) {
                        days.push({
                            name: i === 0 ? i18nc("@info today, in a forecast", "Today")
                                : Qt.locale().dayName(new Date(answer.daily.time[i] + "T12:00").getDay(), Locale.ShortFormat),
                            high: answer.daily.temperature_2m_max[i],
                            low: answer.daily.temperature_2m_min[i],
                            code: answer.daily.weather_code[i]
                        })
                    }
                    widgets.forecast = {
                        temperature: answer.current.temperature_2m,
                        code: answer.current.weather_code,
                        day: answer.current.is_day === 1,
                        days: days
                    }
                } catch (error) {
                    widgets.forecast = null
                }
            }
            request.open("GET", "https://api.open-meteo.com/v1/forecast?latitude=" + widgets.place.latitude
                + "&longitude=" + widgets.place.longitude
                + "&current=temperature_2m,weather_code,is_day&daily=temperature_2m_max,temperature_2m_min,weather_code"
                + "&timezone=auto&forecast_days=5" + (fahrenheit ? "&temperature_unit=fahrenheit" : ""))
            request.send()
        }
    }
    function sky(code, day) {
        if (code === 0) return [i18nc("@info weather", "Clear"), day ? "weather-clear-symbolic" : "weather-clear-night-symbolic"]
        if (code <= 2) return [i18nc("@info weather", "Partly Cloudy"), day ? "weather-few-clouds-symbolic" : "weather-few-clouds-night-symbolic"]
        if (code === 3) return [i18nc("@info weather", "Cloudy"), "weather-overcast-symbolic"]
        if (code === 45 || code === 48) return [i18nc("@info weather", "Fog"), "weather-fog-symbolic"]
        if (code >= 51 && code <= 67) return [i18nc("@info weather", "Rain"), "weather-showers-symbolic"]
        if (code >= 71 && code <= 77) return [i18nc("@info weather", "Snow"), "weather-snow-symbolic"]
        if (code >= 80 && code <= 82) return [i18nc("@info weather", "Showers"), "weather-showers-scattered-symbolic"]
        if (code === 85 || code === 86) return [i18nc("@info weather", "Snow Showers"), "weather-snow-symbolic"]
        if (code >= 95) return [i18nc("@info weather", "Thunderstorms"), "weather-storm-symbolic"]
        return [i18nc("@info weather", "Unknown"), "weather-none-available-symbolic"]
    }
    Component {
        id: weather
        Glass {
            implicitHeight: Math.round(Kirigami.Units.gridUnit * 7.4)
            ColumnLayout {
                anchors.fill: parent
                anchors.margins: Math.round(Kirigami.Units.gridUnit * 0.8)
                visible: widgets.forecast !== null
                spacing: 0
                RowLayout {
                    Layout.fillWidth: true
                    ColumnLayout {
                        spacing: 0
                        Text {
                            Layout.fillWidth: true
                            text: widgets.place ? widgets.place.city.split(",")[0] : ""
                            color: Kirigami.Theme.textColor
                            font.weight: Font.DemiBold
                            elide: Text.ElideRight
                        }
                        Text {
                            text: widgets.forecast ? Math.round(widgets.forecast.temperature) + "°" : ""
                            color: Kirigami.Theme.textColor
                            font.pointSize: Kirigami.Theme.defaultFont.pointSize * 2.4
                            font.weight: Font.Light
                        }
                    }
                    Item { Layout.fillWidth: true }
                    ColumnLayout {
                        spacing: 0
                        Kirigami.Icon {
                            Layout.alignment: Qt.AlignRight
                            Layout.preferredWidth: Kirigami.Units.iconSizes.medium
                            Layout.preferredHeight: Layout.preferredWidth
                            source: widgets.forecast ? widgets.sky(widgets.forecast.code, widgets.forecast.day)[1] : ""
                            color: Kirigami.Theme.textColor
                            isMask: true
                        }
                        Caption {
                            Layout.alignment: Qt.AlignRight
                            text: widgets.forecast ? widgets.sky(widgets.forecast.code, widgets.forecast.day)[0] : ""
                        }
                    }
                }
                Item { Layout.fillHeight: true }
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 0
                    Repeater {
                        model: widgets.forecast ? widgets.forecast.days : []
                        delegate: ColumnLayout {
                            required property var modelData
                            Layout.fillWidth: true
                            spacing: 1
                            Caption { Layout.alignment: Qt.AlignHCenter; text: parent.modelData.name }
                            Kirigami.Icon {
                                Layout.alignment: Qt.AlignHCenter
                                Layout.preferredWidth: Kirigami.Units.iconSizes.small
                                Layout.preferredHeight: Layout.preferredWidth
                                source: widgets.sky(parent.modelData.code, true)[1]
                                color: Kirigami.Theme.textColor
                                isMask: true
                            }
                            Text {
                                Layout.alignment: Qt.AlignHCenter
                                text: Math.round(parent.modelData.high) + "° " + Math.round(parent.modelData.low) + "°"
                                color: Kirigami.Theme.textColor
                                font.pointSize: Kirigami.Theme.smallFont.pointSize
                            }
                        }
                    }
                }
            }
            // No place yet.
            ColumnLayout {
                anchors.centerIn: parent
                width: parent.width - Kirigami.Units.gridUnit * 2
                visible: widgets.forecast === null
                Kirigami.Icon {
                    Layout.alignment: Qt.AlignHCenter
                    Layout.preferredWidth: Kirigami.Units.iconSizes.medium
                    Layout.preferredHeight: Layout.preferredWidth
                    source: "weather-few-clouds-symbolic"
                    color: Qt.alpha(Kirigami.Theme.textColor, 0.6)
                    isMask: true
                }
                Caption {
                    Layout.fillWidth: true
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.WordWrap
                    text: widgets.place ? i18nc("@info", "Weather unavailable")
                        : i18nc("@info", "Choose a city in the Weather widget on the desktop to see its weather here.")
                }
            }
        }
    }

    // Now Playing ////////////////////////////////////////////////////////////////////////
    Mpris.Mpris2Model { id: mpris }
    Component {
        id: music
        Glass {
            id: musicCard
            readonly property var player: mpris.currentPlayer
            readonly property bool playing: !!player && player.playbackStatus === Mpris.PlaybackStatus.Playing
            implicitHeight: Math.round(Kirigami.Units.gridUnit * 4.6)
            RowLayout {
                anchors.fill: parent
                anchors.margins: Math.round(Kirigami.Units.gridUnit * 0.7)
                spacing: Kirigami.Units.largeSpacing
                Kirigami.ShadowedImage {
                    Layout.fillHeight: true
                    Layout.preferredWidth: height
                    radius: Kirigami.Units.cornerRadius * 1.5
                    source: musicCard.player ? musicCard.player.artUrl : ""
                    fillMode: Image.PreserveAspectCrop
                    color: Qt.alpha(Kirigami.Theme.textColor, 0.1)
                    Kirigami.Icon {
                        anchors.centerIn: parent
                        width: parent.width * 0.45
                        height: width
                        visible: parent.status !== Image.Ready
                        source: "emblem-music-symbolic"
                        color: Qt.alpha(Kirigami.Theme.textColor, 0.5)
                        isMask: true
                    }
                }
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 0
                    Text {
                        Layout.fillWidth: true
                        text: musicCard.player ? (musicCard.player.track || musicCard.player.identity) : i18nc("@info", "Not Playing")
                        color: Kirigami.Theme.textColor
                        font.weight: Font.DemiBold
                        elide: Text.ElideRight
                    }
                    Caption {
                        Layout.fillWidth: true
                        text: musicCard.player ? (musicCard.player.artist || musicCard.player.identity) : ""
                        visible: text !== ""
                    }
                    RowLayout {
                        Layout.topMargin: Kirigami.Units.smallSpacing
                        spacing: Kirigami.Units.largeSpacing * 1.5
                        enabled: !!musicCard.player
                        component Control: Kirigami.Icon {
                            id: control
                            signal activated()
                            Layout.preferredWidth: Kirigami.Units.iconSizes.small
                            Layout.preferredHeight: Layout.preferredWidth
                            color: Kirigami.Theme.textColor
                            isMask: true
                            opacity: enabled ? (tap.pressed ? 0.5 : 1) : 0.35
                            TapHandler { id: tap; onTapped: control.activated() }
                        }
                        Control { source: "media-skip-backward-symbolic"; onActivated: musicCard.player.Previous() }
                        Control {
                            source: musicCard.playing ? "media-playback-pause-symbolic" : "media-playback-start-symbolic"
                            onActivated: musicCard.player.PlayPause()
                        }
                        Control { source: "media-skip-forward-symbolic"; onActivated: musicCard.player.Next() }
                    }
                }
            }
        }
    }

    // Tasks (the notch's, kept by the dock) /////////////////////////////////////////////
    property var taskList: []
    function refreshTasks() {
        taskSource.connectSource("qdbus-qt6 org.airlyos.Dock /Dock org.airlyos.Dock.tasksJson # " + Date.now())
    }
    function markTask(index, done) {
        taskSource.connectSource("qdbus-qt6 org.airlyos.Dock /Dock org.airlyos.Dock.markTask " + index + " " + done + " # " + Date.now())
    }
    P5Support.DataSource {
        id: taskSource
        engine: "executable"
        onNewData: (source, data) => {
            disconnectSource(source)
            if (source.indexOf(".tasksJson") >= 0) {
                try {
                    widgets.taskList = JSON.parse(data.stdout || "[]")
                } catch (error) {
                    widgets.taskList = []
                }
            } else {
                widgets.refreshTasks()
            }
        }
    }
    Component {
        id: tasks
        Glass {
            implicitHeight: taskColumn.implicitHeight + Math.round(Kirigami.Units.gridUnit * 1.4)
            ColumnLayout {
                id: taskColumn
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.margins: Math.round(Kirigami.Units.gridUnit * 0.7)
                spacing: Kirigami.Units.smallSpacing
                RowLayout {
                    Layout.fillWidth: true
                    Text {
                        Layout.fillWidth: true
                        text: i18nc("@title widget", "Tasks")
                        color: Kirigami.Theme.textColor
                        font.weight: Font.DemiBold
                    }
                    Caption {
                        text: i18ncp("@info", "%1 to do", "%1 to do", widgets.taskList.filter(task => !task.done).length)
                    }
                }
                Caption {
                    visible: widgets.taskList.length === 0
                    text: i18nc("@info", "Nothing to do. Add tasks in the notch.")
                }
                Repeater {
                    model: widgets.taskList.slice(0, 6)
                    delegate: RowLayout {
                        id: taskRow
                        required property var modelData
                        required property int index
                        Layout.fillWidth: true
                        spacing: Kirigami.Units.smallSpacing * 2
                        Rectangle {
                            Layout.preferredWidth: Math.round(Kirigami.Units.gridUnit * 0.95)
                            Layout.preferredHeight: Layout.preferredWidth
                            radius: width / 2
                            color: taskRow.modelData.done ? Kirigami.Theme.highlightColor : "transparent"
                            border.width: taskRow.modelData.done ? 0 : 1.5
                            border.color: Qt.alpha(Kirigami.Theme.textColor, 0.45)
                            Kirigami.Icon {
                                anchors.centerIn: parent
                                width: parent.width * 0.7
                                height: width
                                visible: taskRow.modelData.done
                                source: "checkmark-symbolic"
                                color: "white"
                                isMask: true
                            }
                            TapHandler {
                                margin: 4
                                onTapped: widgets.markTask(taskRow.index, !taskRow.modelData.done)
                            }
                        }
                        Text {
                            Layout.fillWidth: true
                            text: taskRow.modelData.text
                            textFormat: Text.PlainText
                            elide: Text.ElideRight
                            color: taskRow.modelData.done ? Qt.alpha(Kirigami.Theme.textColor, 0.45) : Kirigami.Theme.textColor
                            font.strikeout: taskRow.modelData.done
                        }
                    }
                }
            }
        }
    }

    // Battery ////////////////////////////////////////////////////////////////////////////
    Battery.BatteryControlModel { id: power }
    Component {
        id: battery
        Glass {
            id: batteryCard
            readonly property bool present: power.hasInternalBatteries
            readonly property int percent: Math.round(power.percent)
            readonly property bool charging: power.pluggedIn && power.state === Battery.BatteryControlModel.Charging
            readonly property bool full: power.pluggedIn && (power.state === Battery.BatteryControlModel.FullyCharged || percent >= 100)
            implicitHeight: Math.round(Kirigami.Units.gridUnit * 5.6)
            RowLayout {
                anchors.fill: parent
                anchors.margins: Math.round(Kirigami.Units.gridUnit * 0.7)
                spacing: Kirigami.Units.largeSpacing * 2
                Ring {
                    value: batteryCard.present ? batteryCard.percent / 100 : 1
                    color: batteryCard.present && batteryCard.percent <= 20 && !power.pluggedIn ? "#ff3b30" : "#34c759"
                    label: batteryCard.present ? batteryCard.percent + "%" : ""
                    caption: i18nc("@info", "This Computer")
                    Kirigami.Icon {
                        x: (parent.implicitWidth - width) / 2
                        y: (parent.implicitWidth - height) / 2
                        width: Kirigami.Units.iconSizes.small
                        height: width
                        visible: !batteryCard.present
                        source: "ac-adapter-symbolic"
                        color: Kirigami.Theme.textColor
                        isMask: true
                    }
                }
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 0
                    Text {
                        Layout.fillWidth: true
                        text: i18nc("@title widget", "Battery")
                        color: Kirigami.Theme.textColor
                        font.weight: Font.DemiBold
                    }
                    Caption {
                        Layout.fillWidth: true
                        wrapMode: Text.WordWrap
                        text: !batteryCard.present ? i18nc("@info", "Running on power")
                            : batteryCard.full ? i18nc("@info", "Fully charged")
                            : batteryCard.charging ? i18nc("@info", "Charging")
                            : power.pluggedIn ? i18nc("@info", "Plugged in, not charging")
                            : i18nc("@info", "On battery")
                    }
                }
            }
        }
    }

    // System /////////////////////////////////////////////////////////////////////////////
    Component {
        id: system
        Glass {
            implicitHeight: Math.round(Kirigami.Units.gridUnit * 5.6)
            Sensors.Sensor { id: cpu; sensorId: "cpu/all/usage"; updateRateLimit: 2000; enabled: widgets.open }
            Sensors.Sensor { id: memory; sensorId: "memory/physical/applicationPercent"; updateRateLimit: 2000; enabled: widgets.open }
            Sensors.Sensor { id: disk; sensorId: "disk/all/usedPercent"; updateRateLimit: 10000; enabled: widgets.open }
            RowLayout {
                anchors.fill: parent
                anchors.margins: Math.round(Kirigami.Units.gridUnit * 0.7)
                Item { Layout.fillWidth: true }
                Ring { value: (cpu.value || 0) / 100; label: Math.round(cpu.value || 0) + "%"; caption: i18nc("@info", "CPU"); color: "#0a84ff" }
                Item { Layout.fillWidth: true }
                Ring { value: (memory.value || 0) / 100; label: Math.round(memory.value || 0) + "%"; caption: i18nc("@info", "Memory"); color: "#30d158" }
                Item { Layout.fillWidth: true }
                Ring { value: (disk.value || 0) / 100; label: Math.round(disk.value || 0) + "%"; caption: i18nc("@info", "Disk"); color: "#ff9f0a" }
                Item { Layout.fillWidth: true }
            }
        }
    }
}
