// SPDX-License-Identifier: GPL-3.0-or-later
// SPDX-FileCopyrightText: 2026 Airly OS

// The notch's tasks: a line to type a new one (Return adds it), then the list. A click on the
// circle ticks a task off, the cross that appears on pointing removes it, and "Clear Done" takes
// away the ticked ones. Kept in airlydockrc (Dock.tasks), so they stay after a restart.

pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.airlyos.dock

Item {
    id: page

    property real unit: Kirigami.Units.gridUnit
    readonly property int doneCount: Dock.tasks.filter(task => task.done).length
    // A task is being typed: the notch stays open even if the pointer wanders off.
    readonly property bool typing: entry.activeFocus && entry.text.length > 0

    function focusEntry() {
        entry.forceActiveFocus()
    }

    // "Clear Done", in the tab row's corner, like the shelf's "Clear".
    Text {
        anchors.right: parent.right
        anchors.bottom: parent.top
        anchors.bottomMargin: Math.round(page.unit * 0.95)
        visible: page.doneCount > 0
        text: qsTr("Clear Done", "remove the ticked-off tasks")
        color: clearTap.pressed ? Qt.rgba(1, 1, 1, 0.5) : Kirigami.Theme.highlightColor
        font.weight: Font.DemiBold
        TapHandler {
            id: clearTap
            onTapped: Dock.clearDoneTasks()
        }
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: Math.round(page.unit * 0.4)

        // A new task.
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: Math.round(page.unit * 1.7)
            radius: height / 2
            color: Qt.rgba(1, 1, 1, entry.activeFocus ? 0.14 : 0.08)
            Behavior on color { ColorAnimation { duration: 150 } }

            Kirigami.Icon {
                id: plus
                x: Math.round(page.unit * 0.5)
                anchors.verticalCenter: parent.verticalCenter
                width: Math.round(page.unit * 0.9)
                height: width
                source: "list-add-symbolic"
                isMask: true
                color: Kirigami.Theme.highlightColor
            }
            TextInput {
                id: entry
                anchors.left: plus.right
                anchors.leftMargin: Math.round(page.unit * 0.4)
                anchors.right: parent.right
                anchors.rightMargin: Math.round(page.unit * 0.7)
                anchors.verticalCenter: parent.verticalCenter
                color: "white"
                selectionColor: Kirigami.Theme.highlightColor
                selectedTextColor: "white"
                font: Kirigami.Theme.defaultFont
                clip: true
                maximumLength: 200
                onAccepted: {
                    Dock.addTask(text)
                    clear()
                }
                Keys.onEscapePressed: {
                    clear()
                    focus = false
                }
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    visible: entry.text === "" && !entry.preeditText
                    text: qsTr("New Task", "placeholder of the line to type a task")
                    color: Qt.rgba(1, 1, 1, 0.45)
                    font: entry.font
                }
            }
        }

        // The tasks.
        ListView {
            id: list
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            model: Dock.tasks
            spacing: 0
            boundsBehavior: Flickable.StopAtBounds

            Text {
                anchors.centerIn: parent
                visible: list.count === 0
                text: qsTr("Nothing to do.")
                color: Qt.rgba(1, 1, 1, 0.45)
            }

            delegate: Item {
                id: task
                required property var modelData
                required property int index
                width: ListView.view.width
                height: Math.round(page.unit * 1.45)

                HoverHandler { id: rowHover }

                // The circle: empty, or filled with a tick once done.
                Rectangle {
                    id: circle
                    x: Math.round(page.unit * 0.45)
                    anchors.verticalCenter: parent.verticalCenter
                    width: Math.round(page.unit * 0.95)
                    height: width
                    radius: width / 2
                    color: task.modelData.done ? Kirigami.Theme.highlightColor : "transparent"
                    border.width: task.modelData.done ? 0 : Math.max(1, Math.round(page.unit * 0.09))
                    border.color: Qt.rgba(1, 1, 1, 0.55)
                    scale: tickTap.pressed ? 0.85 : 1
                    Behavior on scale { NumberAnimation { duration: 120 } }
                    Behavior on color { ColorAnimation { duration: 160 } }
                    Kirigami.Icon {
                        anchors.centerIn: parent
                        width: parent.width * 0.7
                        height: width
                        visible: task.modelData.done
                        source: "checkmark-symbolic"
                        isMask: true
                        color: "white"
                    }
                    TapHandler {
                        id: tickTap
                        margin: Math.round(page.unit * 0.3)
                        onTapped: Dock.setTaskDone(task.index, !task.modelData.done)
                    }
                }
                Text {
                    anchors.left: circle.right
                    anchors.leftMargin: Math.round(page.unit * 0.55)
                    anchors.right: remove.left
                    anchors.rightMargin: Math.round(page.unit * 0.4)
                    anchors.verticalCenter: parent.verticalCenter
                    text: task.modelData.text
                    textFormat: Text.PlainText
                    elide: Text.ElideRight
                    color: task.modelData.done ? Qt.rgba(1, 1, 1, 0.45) : "white"
                    font.strikeout: task.modelData.done
                    Behavior on color { ColorAnimation { duration: 160 } }
                }
                Kirigami.Icon {
                    id: remove
                    anchors.right: parent.right
                    anchors.rightMargin: Math.round(page.unit * 0.4)
                    anchors.verticalCenter: parent.verticalCenter
                    width: Math.round(page.unit * 0.8)
                    height: width
                    source: "window-close-symbolic"
                    isMask: true
                    color: "white"
                    opacity: rowHover.hovered ? (removeTap.pressed ? 0.4 : 0.7) : 0
                    Behavior on opacity { NumberAnimation { duration: 120 } }
                    TapHandler {
                        id: removeTap
                        enabled: rowHover.hovered
                        onTapped: Dock.removeTask(task.index)
                    }
                }
            }
        }
    }
}
