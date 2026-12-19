// SPDX-License-Identifier: GPL-3.0-or-later
// SPDX-FileCopyrightText: 2026 Airly OS

// The Weather widget's place: search for a city (Open-Meteo's place search) and pick it, and the
// temperature unit.

pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kcmutils as KCM
import org.kde.kirigami as Kirigami

KCM.SimpleKCM {
    id: page

    property string cfg_city
    property real cfg_latitude
    property real cfg_longitude
    property string cfg_unit

    property var results: []
    property bool searching: false

    function search(text) {
        if (text.trim().length < 2) {
            results = []
            return
        }
        searching = true
        const request = new XMLHttpRequest()
        request.onreadystatechange = () => {
            if (request.readyState !== XMLHttpRequest.DONE) {
                return
            }
            searching = false
            try {
                results = request.status === 200 ? (JSON.parse(request.responseText).results || []) : []
            } catch (error) {
                results = []
            }
        }
        request.open("GET", "https://geocoding-api.open-meteo.com/v1/search?count=8&format=json&language="
            + Qt.locale().name.substring(0, 2) + "&name=" + encodeURIComponent(text.trim()))
        request.send()
    }

    Kirigami.FormLayout {
        QQC2.Label {
            Kirigami.FormData.label: i18nc("@label", "Place:")
            text: page.cfg_city !== "" ? page.cfg_city : i18nc("@info", "None chosen")
        }
        Kirigami.SearchField {
            id: field
            Kirigami.FormData.label: i18nc("@label", "Find a city:")
            placeholderText: i18nc("@info:placeholder", "City name")
            onAccepted: page.search(text)
            delaySearch: true
        }
        ColumnLayout {
            Kirigami.FormData.label: ""
            visible: page.results.length > 0 || page.searching
            QQC2.BusyIndicator {
                visible: page.searching
                running: visible
            }
            Repeater {
                model: page.results
                delegate: QQC2.Button {
                    id: result
                    required property var modelData
                    Layout.fillWidth: true
                    text: [result.modelData.name, result.modelData.admin1, result.modelData.country]
                        .filter(part => !!part).join(", ")
                    flat: true
                    onClicked: {
                        page.cfg_city = result.modelData.name
                        page.cfg_latitude = result.modelData.latitude
                        page.cfg_longitude = result.modelData.longitude
                        page.results = []
                        field.text = ""
                    }
                }
            }
        }
        QQC2.ComboBox {
            Kirigami.FormData.label: i18nc("@label", "Temperature:")
            textRole: "text"
            valueRole: "value"
            model: [
                { text: i18nc("@item:inlistbox", "As in my region"), value: "auto" },
                { text: i18nc("@item:inlistbox", "Celsius"), value: "celsius" },
                { text: i18nc("@item:inlistbox", "Fahrenheit"), value: "fahrenheit" },
            ]
            Component.onCompleted: currentIndex = Math.max(0, indexOfValue(page.cfg_unit))
            onActivated: page.cfg_unit = currentValue
        }
        QQC2.Label {
            Layout.maximumWidth: Kirigami.Units.gridUnit * 20
            text: i18nc("@info", "Forecasts come from Open-Meteo (open-meteo.com), which receives the place's position.")
            wrapMode: Text.Wrap
            font: Kirigami.Theme.smallFont
            opacity: 0.7
        }
    }
}
