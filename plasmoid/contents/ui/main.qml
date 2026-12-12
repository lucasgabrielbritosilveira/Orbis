import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import org.kde.kirigami as Kirigami
import org.kde.plasma.plasmoid

PlasmoidItem {
    id: root

    preferredRepresentation: Plasmoid.formFactor === 0
                             ? PlasmoidItem.FullRepresentation
                             : PlasmoidItem.CompactRepresentation

    Plasmoid.icon: "view-media-equalizer"
    toolTipMainText: "Orbis Equalizer"
    toolTipSubText: backend.active ? backend.currentPreset : "Off"

    onExpandedChanged: {
        if (expanded) {
            backend.discoverNodes()
        }
    }

    PipeWireBackend {
        id: backend
        config: Plasmoid.configuration
    }

    readonly property var frequencies: [
        "60", "170", "310", "600", "1k",
        "3k", "6k", "12k", "14k", "16k"
    ]
    readonly property real handleSize: Kirigami.Units.gridUnit * 0.9
    readonly property real scaleWidth: Kirigami.Units.gridUnit * 3

    fullRepresentation: Item {
        implicitWidth: Kirigami.Units.gridUnit * 22
        implicitHeight: Kirigami.Units.gridUnit * 15
        Layout.minimumWidth: Kirigami.Units.gridUnit * 18
        Layout.minimumHeight: Kirigami.Units.gridUnit * 12
        Layout.preferredWidth: implicitWidth
        Layout.preferredHeight: implicitHeight

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: Kirigami.Units.largeSpacing
            spacing: Kirigami.Units.smallSpacing

            RowLayout {
                Layout.fillWidth: true
                spacing: Kirigami.Units.smallSpacing

                Kirigami.Icon {
                    source: "view-media-equalizer"
                    implicitWidth: Kirigami.Units.iconSizes.smallMedium
                    implicitHeight: Kirigami.Units.iconSizes.smallMedium
                }

                Label {
                    text: "Equalizer"
                    font.weight: Font.DemiBold
                    Layout.fillWidth: true
                }

                Label {
                    visible: !backend.active || !backend.connected
                    text: !backend.connected ? "No sink" : "Off"
                    opacity: 0.6
                }
            }

            Rectangle {
                Layout.fillWidth: true
                implicitHeight: 1
                color: Qt.alpha(Kirigami.Theme.textColor, 0.15)
            }

            RowLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                spacing: 0
                opacity: backend.active ? 1.0 : 0.45

                Item {
                    Layout.preferredWidth: root.scaleWidth
                    Layout.fillHeight: true

                    Label {
                        anchors.right: parent.right
                        anchors.rightMargin: Kirigami.Units.smallSpacing
                        y: root.handleSize / 2 - height / 2
                        text: "+12 dB"
                        font.pixelSize: Kirigami.Theme.smallFont.pixelSize
                        opacity: 0.7
                    }
                    Label {
                        anchors.right: parent.right
                        anchors.rightMargin: Kirigami.Units.smallSpacing
                        y: parent.height / 2 - height / 2
                        text: "0 dB"
                        font.pixelSize: Kirigami.Theme.smallFont.pixelSize
                        opacity: 0.7
                    }
                    Label {
                        anchors.right: parent.right
                        anchors.rightMargin: Kirigami.Units.smallSpacing
                        y: parent.height - root.handleSize / 2 - height / 2
                        text: "-12 dB"
                        font.pixelSize: Kirigami.Theme.smallFont.pixelSize
                        opacity: 0.7
                    }
                }

                Item {
                    Layout.fillWidth: true
                    Layout.fillHeight: true

                    Canvas {
                        id: curve
                        anchors.fill: parent

                        onWidthChanged: requestPaint()
                        onHeightChanged: requestPaint()

                        Connections {
                            target: backend
                            function onBandGainChanged() { curve.requestPaint() }
                        }

                        onPaint: {
                            var ctx = getContext("2d")
                            ctx.reset()
                            var n = root.frequencies.length
                            if (width <= 0 || height <= 0 || n < 2) return

                            var cw = width / n
                            var hs = root.handleSize
                            var pts = []
                            for (var i = 0; i < n; i++) {
                                var t = (backend.getBandGain(i) + 12) / 24
                                t = Math.max(0, Math.min(1, t))
                                pts.push({ x: (i + 0.5) * cw,
                                           y: hs / 2 + (1 - t) * (height - hs) })
                            }

                            var c = Kirigami.Theme.highlightColor
                            var tc = Kirigami.Theme.textColor

                            ctx.strokeStyle = Qt.rgba(tc.r, tc.g, tc.b, 0.15)
                            ctx.lineWidth = 1
                            ctx.beginPath()
                            ctx.moveTo(0, height / 2)
                            ctx.lineTo(width, height / 2)
                            ctx.stroke()

                            function trace() {
                                ctx.moveTo(pts[0].x, pts[0].y)
                                for (var k = 1; k < n - 1; k++) {
                                    var mx = (pts[k].x + pts[k + 1].x) / 2
                                    var my = (pts[k].y + pts[k + 1].y) / 2
                                    ctx.quadraticCurveTo(pts[k].x, pts[k].y, mx, my)
                                }
                                ctx.lineTo(pts[n - 1].x, pts[n - 1].y)
                            }

                            ctx.beginPath()
                            trace()
                            ctx.lineTo(pts[n - 1].x, height)
                            ctx.lineTo(pts[0].x, height)
                            ctx.closePath()
                            ctx.fillStyle = Qt.rgba(c.r, c.g, c.b, 0.12)
                            ctx.fill()

                            ctx.beginPath()
                            trace()
                            ctx.strokeStyle = Qt.rgba(c.r, c.g, c.b, 0.45)
                            ctx.lineWidth = 1.5
                            ctx.stroke()
                        }
                    }

                    RowLayout {
                        anchors.fill: parent
                        spacing: 0

                        Repeater {
                            model: root.frequencies.length

                            delegate: Slider {
                                id: bandSlider

                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                Layout.preferredWidth: 1
                                orientation: Qt.Vertical
                                from: -12
                                to: 12
                                stepSize: 0.5
                                padding: 0
                                enabled: backend.active

                                Component.onCompleted: value = backend.getBandGain(index)

                                onMoved: backend.setBandGain(index, value)

                                Connections {
                                    target: backend
                                    function onBandGainChanged(changedIndex, newGain) {
                                        if (changedIndex === index)
                                            bandSlider.value = newGain
                                    }
                                }

                                background: Item {
                                    Rectangle {
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        width: 4
                                        height: parent.height
                                        radius: 2
                                        color: Qt.alpha(Kirigami.Theme.textColor, 0.18)
                                    }
                                    Rectangle {
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        width: 4
                                        y: bandSlider.visualPosition * parent.height
                                        height: parent.height * (1 - bandSlider.visualPosition)
                                        radius: 2
                                        color: Kirigami.Theme.highlightColor
                                    }
                                }

                                handle: Rectangle {
                                    implicitWidth: root.handleSize
                                    implicitHeight: root.handleSize
                                    radius: width / 2
                                    x: bandSlider.leftPadding
                                       + (bandSlider.availableWidth - width) / 2
                                    y: bandSlider.topPadding
                                       + bandSlider.visualPosition
                                       * (bandSlider.availableHeight - height)
                                    color: bandSlider.pressed
                                           ? Kirigami.Theme.highlightColor
                                           : Kirigami.Theme.textColor
                                    opacity: bandSlider.pressed ? 1.0 : 0.85
                                }

                                ToolTip.visible: pressed
                                ToolTip.text: (value > 0 ? "+" : "") + Number(value).toFixed(1) + " dB"
                            }
                        }
                    }
                }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 0

                Item { Layout.preferredWidth: root.scaleWidth }

                Repeater {
                    model: root.frequencies

                    delegate: Label {
                        Layout.fillWidth: true
                        Layout.preferredWidth: 1
                        horizontalAlignment: Text.AlignHCenter
                        text: modelData
                        font.pixelSize: Kirigami.Theme.smallFont.pixelSize
                        opacity: 0.8
                    }
                }
            }

            Rectangle {
                Layout.fillWidth: true
                implicitHeight: 1
                color: Qt.alpha(Kirigami.Theme.textColor, 0.15)
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: Kirigami.Units.smallSpacing

                ComboBox {
                    Layout.preferredWidth: Kirigami.Units.gridUnit * 9
                    model: backend.availablePresets()
                    displayText: backend.currentPreset
                    enabled: backend.active
                    onActivated: (i) => backend.applyPreset(textAt(i))
                }

                Item { Layout.fillWidth: true }

                ToolButton {
                    icon.name: "system-shutdown"
                    highlighted: backend.active
                    ToolTip.text: backend.active ? "Turn off equalizer"
                                                 : "Turn on equalizer"
                    ToolTip.visible: hovered
                    onClicked: backend.setActive(!backend.active)
                }

                ToolButton {
                    id: menuButton
                    icon.name: "application-menu"
                    ToolTip.text: "More options"
                    ToolTip.visible: hovered && !moreMenu.visible
                    onClicked: moreMenu.open()

                    Menu {
                        id: moreMenu
                        x: menuButton.width - width
                        y: -height

                        MenuItem {
                            text: "Reset to Flat"
                            icon.name: "edit-undo"
                            onTriggered: backend.applyPreset("Flat")
                        }
                        MenuItem {
                            text: "Reapply current preset"
                            icon.name: "view-refresh"
                            enabled: backend.currentPreset !== "Custom"
                            onTriggered: backend.applyPreset(backend.currentPreset)
                        }
                        MenuSeparator {}
                        MenuItem {
                            text: "Prevent clipping (auto headroom)"
                            checkable: true
                            checked: backend.autoHeadroom
                            onToggled: backend.setAutoHeadroom(checked)
                        }
                    }
                }
            }
        }
    }
}
