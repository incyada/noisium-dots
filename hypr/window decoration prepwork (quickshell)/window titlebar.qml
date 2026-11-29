// going to immediately preferrace this: this was vibe-coded, but only because i didn't made a shell yet, and would have to learn qml first...
// infact, the shell will be once i've gotten more used to hyprland (or switched to mango, and im able to recreate this), and for now, this will be the first of many components
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import Quickshell.Widgets
import QtQuick
import QtQuick.Layouts

Scope {
    id: root
    readonly property int barHeight: 30
    readonly property int borderOffset: 2

    // --- 1. Live Color Palette File ---
    FileView {
        id: themeFile
        path: Qt.resolvedUrl("./theme.json")
        blockLoading: true
        watchChanges: true
        onFileChanged: reload()

        JsonAdapter {
            id: palette
            property string headerBg: "#31363b"
            property string inactiveHeaderBg: "#2a2e32"
            property string border: "#4d5257"
            property string text: "#fcfcfc"
            property string inactiveText: "#a1a9b1"
            property string buttonHover: "#474c52"
            property string closeHover: "#da4453"
        }
    }

    // --- 2. Separate CSD Filter List File ---
    FileView {
        id: csdFile
        path: Qt.resolvedUrl("./csd-apps.json")
        blockLoading: true
        watchChanges: true
        onFileChanged: reload()

        JsonAdapter {
            id: csdConfig
            property var apps: []
        }
    }

    readonly property var csdSet: new Set(csdConfig.apps.map(app => app.toLowerCase()))

    // --- 3. Real-Time IPC Sync for Dragging, Resizing & Workspace Switches ---
    Connections {
        target: Hyprland
        function onRawEvent(event) {
            const name = event.name
            if (name === "movewindow" || name === "movewindowv2" ||
                name === "resizewindow" || name === "activewindow" ||
                name === "activewindowv2" || name === "changefloatingmode" ||
                name === "fullscreen" || name === "workspace" ||
                name === "workspacev2" || name === "openwindow" ||
                name === "closewindow") {
                Hyprland.refreshToplevels()
            }
        }
    }

    // --- 4. Spawn One Title Bar Per Open Window ---
    Variants {
        model: Hyprland.toplevels

        PanelWindow {
            id: overlay
            required property var modelData
            readonly property var ipc: modelData.lastIpcObject ?? null
            readonly property bool isFocused: modelData === Hyprland.activeToplevel
            readonly property string winAddr: ipc?.address ? `address:${ipc.address}` : ""

            readonly property bool isCsd: {
                const cls = (ipc?.class ?? "").toLowerCase()
                return cls.length > 0 && root.csdSet.has(cls)
            }

            readonly property string appIconSource: {
                const cls = ipc?.class ?? ""
                if (!cls) return ""
                const entry = DesktopEntries.byId(cls) ?? DesktopEntries.heuristicLookup(cls)
                const iconName = entry?.icon ?? cls.toLowerCase()
                return Quickshell.iconPath(iconName, "application-x-executable")
            }

            // Visible on all open, non-fullscreen, non-CSD windows on currently active workspaces
            readonly property bool onActiveWorkspace: {
                const wsId = ipc?.workspace?.id ?? -1
                return Hyprland.monitors.values.some(m => m.activeWorkspace?.id === wsId)
            }

            visible: ipc !== null && onActiveWorkspace && !ipc.fullscreen && !isCsd

            // Bind to the monitor the window is currently on
            screen: Quickshell.screens.find(s => s.name === modelData.monitor?.name) ?? Quickshell.screens

            // Dock above window (subtracting monitor's global X/Y offset so coordinates match per-screen)
            readonly property real monX: modelData.monitor?.lastIpcObject?.x ?? 0
            readonly property real monY: modelData.monitor?.lastIpcObject?.y ?? 0

            anchors.top: true
            anchors.left: true
            margins.left: ipc ? (ipc.at - monX - root.borderOffset) : 0
            margins.top: ipc ? Math.max(0, ipc.at - monY - root.barHeight - root.borderOffset) : 0
            implicitWidth: ipc ? (ipc.size + root.borderOffset * 2) : 100
            implicitHeight: root.barHeight
            exclusiveZone: 0
            color: "transparent"

            Rectangle {
                anchors.fill: parent
                color: overlay.isFocused ? palette.headerBg : palette.inactiveHeaderBg
                topLeftRadius: 6
                topRightRadius: 6
                border.width: 1
                border.color: palette.border

                // Focus & Drag window, or double-click to maximize
                MouseArea {
                    anchors.fill: parent
                    anchors.topMargin: 4
                    onPressed: {
                        if (overlay.winAddr) Hyprland.dispatch(`focuswindow ${overlay.winAddr}`)
                        Hyprland.dispatch("movewindow")
                    }
                    onDoubleClicked: {
                        if (overlay.winAddr) Hyprland.dispatch(`focuswindow ${overlay.winAddr}`)
                        Hyprland.dispatch("fullscreen 1")
                    }
                }

                // Top 4px strip for upward/downward & top-corner window resizing
                MouseArea {
                    anchors.top: parent.top
                    anchors.left: parent.left
                    anchors.right: parent.right
                    height: 4
                    hoverEnabled: true
                    cursorShape: Qt.SizeVerCursor
                    onPressed: {
                        if (overlay.winAddr) Hyprland.dispatch(`focuswindow ${overlay.winAddr}`)
                        Hyprland.dispatch("resizewindow")
                    }
                }

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 8
                    anchors.rightMargin: 6
                    spacing: 6

                    IconImage {
                        source: overlay.appIconSource
                        implicitSize: 16
                        visible: source !== ""
                    }

                    Text {
                        text: modelData.title ?? ""
                        color: overlay.isFocused ? palette.text : palette.inactiveText
                        font.pixelSize: 13
                        font.weight: Font.Medium
                        elide: Text.ElideRight
                        Layout.fillWidth: true
                    }

                    // Minimize this specific window
                    Rectangle {
                        width: 22; height: 22; radius: 11
                        color: minMouse.containsMouse ? palette.buttonHover : "transparent"
                        IconImage {
                            anchors.centerIn: parent
                            source: Quickshell.iconPath("window-minimize")
                            implicitSize: 16
                        }
                        MouseArea {
                            id: minMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            onClicked: {
                                if (overlay.winAddr)
                                    Hyprland.dispatch(`movetoworkspacesilent special:minimized,${overlay.winAddr}`)
                            }
                        }
                    }

                    // Maximize / Toggle Monocle on this specific window
                    Rectangle {
                        width: 22; height: 22; radius: 11
                        color: maxMouse.containsMouse ? palette.buttonHover : "transparent"
                        IconImage {
                            anchors.centerIn: parent
                            source: Quickshell.iconPath("window-maximize")
                            implicitSize: 16
                        }
                        MouseArea {
                            id: maxMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            onClicked: {
                                if (overlay.winAddr) {
                                    Hyprland.dispatch(`focuswindow ${overlay.winAddr}`)
                                    Hyprland.dispatch("fullscreen 1")
                                }
                            }
                        }
                    }

                    // Close this specific window
                    Rectangle {
                        width: 22; height: 22; radius: 11
                        color: closeMouse.containsMouse ? palette.closeHover : "transparent"
                        IconImage {
                            anchors.centerIn: parent
                            source: Quickshell.iconPath("window-close")
                            implicitSize: 16
                        }
                        MouseArea {
                            id: closeMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            onClicked: {
                                if (overlay.winAddr)
                                    Hyprland.dispatch(`closewindow ${overlay.winAddr}`)
                            }
                        }
                    }
                }
            }
        }
    }
}
