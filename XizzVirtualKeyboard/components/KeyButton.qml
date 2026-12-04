// SPDX-License-Identifier: MIT
// Copyright (c) 2026 MTL
import QtQuick 2.15
import QtQuick.Controls 2.15

AbstractButton {
    id: root
    property alias keyText: label.text
    property color normalColor: "#FFFFFF"
    property color pressedColor: "#E8ECF0"
    property color textColor: "#1A1A1A"
    // 长按/连发时的描边色；浅色键用品牌绿，绿键/强调键由使用处改成白色
    property color accentColor: "#00C7A0"
    property int keyRadius: 8
    // 按住超过该时长进入"保持态"（描边 + 抬回一点），同时也是长按连发的视觉提示
    property int holdDelay: 320

    // 白键上绿色高光可见，其它颜色键上用白色高光
    readonly property color releaseFlashColor: Qt.colorEqual(root.normalColor, "#FFFFFF") ? root.accentColor : "#FFFFFF"
    readonly property bool held: _held
    property bool _held: false
    // 由外部手势（如长按候选条的跟踪器）接管的按下状态，用来驱动按压视觉
    property bool visualPressed: false
    readonly property bool _activePress: pressed || visualPressed

    focusPolicy: Qt.NoFocus
    activeFocusOnTab: false
    focus: false
    autoRepeat: false
    autoRepeatInterval: 55
    autoRepeatDelay: 520

    padding: 0
    implicitHeight: 60
    implicitWidth: 40

    // ---- 按下：快速下沉；长按：略抬回一点表示"按住中"；松开：回弹过冲 ----
    scale: root._activePress ? (root._held ? 0.96 : 0.93) : 1.0
    Behavior on scale {
        NumberAnimation {
            duration: root._activePress ? 80 : 210
            easing.type: root._activePress ? Easing.OutCubic : Easing.OutBack
            easing.overshoot: 1.45
        }
    }

    Timer {
        id: holdTimer
        interval: root.holdDelay
        repeat: false
        onTriggered: if (root.pressed) root._held = true
    }

    onPressedChanged: {
        if (pressed) {
            root._held = false
            if (enabled) holdTimer.restart()
        } else {
            holdTimer.stop()
            root._held = false
        }
    }

    // ---- 松开：一层淡淡的高光快速褪去（长按/连发松手时同样触发）----
    onReleased: releaseFlash.restart()
    onVisualPressedChanged: if (!visualPressed && !pressed) releaseFlash.restart()

    SequentialAnimation {
        id: releaseFlash
        NumberAnimation {
            target: flash
            property: "opacity"
            from: 0.24
            to: 0
            duration: 220
            easing.type: Easing.OutQuad
        }
    }

    background: Item {
        // 保持态描边：画在键面外侧 2px，正好落在按键 6px 的间隙里
        Rectangle {
            anchors.fill: parent
            anchors.margins: -2
            radius: root.keyRadius + 2
            color: "transparent"
            border.width: 2
            border.color: root.accentColor
            opacity: root._held ? 0.9 : 0.0
            Behavior on opacity { NumberAnimation { duration: 150 } }
        }

        Rectangle {
            anchors.fill: parent
            radius: root.keyRadius
            color: root._activePress ? root.pressedColor : root.normalColor
            Behavior on color { ColorAnimation { duration: 90 } }
        }

        Rectangle {
            id: flash
            anchors.fill: parent
            radius: root.keyRadius
            color: root.releaseFlashColor
            opacity: 0
        }
    }

    contentItem: Text {
        id: label
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
        font.pixelSize: 20
        color: root.textColor
        elide: Text.ElideRight
    }
}
