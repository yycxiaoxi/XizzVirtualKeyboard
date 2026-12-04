// SPDX-License-Identifier: MIT
// Copyright (c) 2026 MTL
import QtQuick 2.15
import QtQuick.Layouts 1.15
import "../components"

Item {
    id: root
    implicitHeight: contentCol.implicitHeight
    implicitWidth: contentCol.implicitWidth

    property bool upperCase: false
    // 键盘根（XizzVirtualKeyboard 的 Rectangle），用于把候选条钳制在面板内
    property Item keyboardRoot: null
    signal keyPressed(string value)
    signal submitPressed()
    signal shiftPressed()
    signal backspacePressed()
    signal switchToSymbols()
    signal switchToNumbers()

    // ---- shared hint (alt char) strip ----
    property var _hintKeys: []
    property var _hintSource: null
    property int _hintIndex: 1
    property bool _inHintSession: false
    property bool _hintVisible: false
    property real _hintOriginX: 0

    function registerHintKey(k) { _hintKeys.push(k) }
    function hitTestHintKey(mx, my) {
        for (var i = 0; i < _hintKeys.length; ++i) {
            var k = _hintKeys[i]
            var p = hintTracker.mapToItem(k, mx, my)
            if (p.x >= 0 && p.x <= k.width && p.y >= 0 && p.y <= k.height)
                return k
        }
        return null
    }
    function keyLabel(ch) { return upperCase ? ch.toUpperCase() : ch; }
    function beginHint(item) {
        if (!item || !item.hintText) return
        _hintSource = item
        _inHintSession = true
        _hintVisible = false
        _hintOriginX = item.mapToItem(root, item.width / 2, 0).x
        _hintIndex = 1
        // 跟踪器接住了这次按下，键本身收不到 pressed，这里补上按压视觉
        if (typeof item.visualPressed !== "undefined") item.visualPressed = true
        hintTimer.start()
    }
    // End of the shared hint (alt-char) gesture.
    // - If the strip is visible, the three cells already encode the wanted casing
    //   (index 0 = upper, 1 = hint symbol, 2 = lower), so commit via the dedicated
    //   `hintKeyPressed` path which bypasses InputEngine.formatKey's uppercase pass.
    // - Otherwise fall back to the tapped key: emit its raw `keyChar` so the engine's
    //   normal `formatKey` / upperCase handling can apply exactly once.
    signal hintKeyPressed(string value)
    function endHint(commit) {
        hintTimer.stop()
        if (_hintVisible && _hintSource) {
            var base = _hintSource.keyChar.toLowerCase()
            var v = _hintIndex === 0 ? base.toUpperCase() : (_hintIndex === 1 ? _hintSource.hintText : base)
            if (commit && v.length > 0) root.hintKeyPressed(v)
            _hintVisible = false
        } else if (!_hintVisible && _hintSource && commit) {
            root.keyPressed(_hintSource.keyChar)
        }
        if (_hintSource && typeof _hintSource.visualPressed !== "undefined")
            _hintSource.visualPressed = false
        _inHintSession = false
        _hintVisible = false
        _hintSource = null
        _hintOriginX = 0
    }

    Timer {
        id: hintTimer
        interval: 220
        repeat: false
        onTriggered: if (root._inHintSession && root._hintSource) { root._hintIndex = 1; root._hintVisible = true }
    }

    ColumnLayout {
        id: contentCol
        anchors.fill: parent
        spacing: 6

        // Row 1: Q W E R T Y U I O P with number hints 1..0 on top
        RowLayout {
            Layout.fillWidth: true
            spacing: 6
            Repeater {
                model: 10
                delegate: TextKey {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 60
                    property int r: index
                    keyChar: root.keyLabel(["q","w","e","r","t","y","u","i","o","p"][r])
                    hintText: ["1","2","3","4","5","6","7","8","9","0"][r]
                    Component.onCompleted: root.registerHintKey(this)
                }
            }
        }
        // Row 2: A S D F G H J K L with symbol hints
        RowLayout {
            Layout.fillWidth: true
            spacing: 6
            Repeater {
                model: 9
                delegate: TextKey {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 60
                    property int r: index
                    keyChar: root.keyLabel(["a","s","d","f","g","h","j","k","l"][r])
                    hintText: ["~","!","@","#","%","^","\u0027","\"","?"][r]
                    Component.onCompleted: root.registerHintKey(this)
                }
            }
        }
        // Row 3: ↑ (shift) Z X C V B N M ⌫
        RowLayout {
            Layout.fillWidth: true
            spacing: 6
            ShiftKey {
                Layout.preferredWidth: 52
                Layout.fillHeight: true
                active: root.upperCase
                normalColor: root.upperCase ? "#7ED321" : "#C9CDD3"
                pressedColor: root.upperCase ? "#6FBF1D" : "#B8BDC6"
                onClicked: root.shiftPressed()
            }
            Repeater {
                model: ["z","x","c","v","b","n","m"]
                delegate: TextKey {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 60
                    property int r: index
                    keyChar: root.keyLabel(modelData)
                    hintText: ["(",")","-","_",":",";","/"][r]
                    Component.onCompleted: root.registerHintKey(this)
                }
            }
            BackspaceKey {
                Layout.preferredWidth: 52
                Layout.preferredHeight: 60
                autoRepeat: true
                autoRepeatDelay: 520
                onPressed: root.backspacePressed()
            }
        }
        // Row 4: !?# | 123 | space | . | \u21a9  - fills width, no side gaps
        RowLayout {
            Layout.fillWidth: true
            spacing: 6
            Layout.preferredHeight: 62
            FunctionKey {
                Layout.fillWidth: true
                Layout.preferredWidth: 52
                Layout.fillHeight: true
                keyText: "!?#"
                onClicked: root.switchToSymbols()
            }
            FunctionKey {
                Layout.fillWidth: true
                Layout.preferredWidth: 68
                Layout.fillHeight: true
                keyText: "123"
                onClicked: root.switchToNumbers()
            }
            SpaceMicKey {
                Layout.fillWidth: true
                Layout.preferredWidth: 120
                Layout.fillHeight: true
                onPressed: root.keyPressed(" ")
            }
            FunctionKey {
                Layout.preferredWidth: 52
                Layout.fillHeight: true
                keyText: "."
                onPressed: root.keyPressed(".")
            }
            EnterKey {
                Layout.fillWidth: true
                Layout.preferredWidth: 78
                Layout.fillHeight: true
                onPressed: root.submitPressed()
            }
        }
    }

    // 长按弹出的候选条：浮在按键上方（顶行时落在输入预览条上），带底板和阴影。
    Item {
        id: hintStrip
        visible: root._hintVisible && root._hintSource !== null
        // 弹出动画：从靠近按键的一侧弹起，而不是硬切出来
        opacity: root._hintVisible ? 1 : 0
        scale: root._hintVisible ? 1 : 0.86
        transformOrigin: Item.Bottom
        Behavior on opacity { NumberAnimation { duration: 90 } }
        Behavior on scale { NumberAnimation { duration: 130; easing.type: Easing.OutBack; easing.overshoot: 1.6 } }
        width: 3 * 52 + 2 * 6   // 3 cells (upper / key / lower)
        height: 44
        z: 100
        // 位置先换算到键盘根坐标再钳制，否则顶行的候选条会顶出面板。
        // mapToItem 不是响应式属性，放在函数里随 _hintSource 变化时重新求值。
        function _selfY() { return root.keyboardRoot ? root.mapToItem(root.keyboardRoot, 0, 0).y : 0 }
        readonly property real _keyTopKb: root._hintSource
            ? (root.keyboardRoot
               ? root._hintSource.mapToItem(root.keyboardRoot, 0, 0).y
               : root._hintSource.mapToItem(root, 0, 0).y)
            : 0
        x: root._hintSource ? Math.max(10, Math.min(root.width - width - 10, root._hintSource.mapToItem(root, 0, 0).x + (root._hintSource.width - width) / 2)) : 0
        y: root._hintSource
           ? (root.keyboardRoot
              ? Math.max(6, _keyTopKb - height - 10) - _selfY()
              : _keyTopKb - height - 10)
           : 0

        // 浮层底板，两层近似软阴影
        Rectangle {
            x: panel.x
            y: panel.y + 6
            width: panel.width
            height: panel.height
            radius: 17
            color: "#0C000000"
        }
        Rectangle {
            x: panel.x
            y: panel.y + 3
            width: panel.width
            height: panel.height
            radius: 15
            color: "#14000000"
        }
        Rectangle {
            id: panel
            anchors.fill: parent
            anchors.margins: -5
            radius: 13
            color: "#F7F8FA"
            border.color: "#DDE2E8"
            border.width: 1
        }
        Row {
            anchors.fill: parent
            spacing: 6
            Repeater {
                model: 3
                delegate: Rectangle {
                    width: 52; height: 44; radius: 11
                    color: root._hintIndex === index ? "#2F80ED" : "#FFFFFF"
                    border.color: root._hintIndex === index ? "#2F80ED" : "#E0E4EA"; border.width: 1
                    Text {
                        anchors.centerIn: parent
                        text: index === 0 ? (root._hintSource ? root._hintSource.keyChar.toLowerCase().toUpperCase() : "") : (index === 1 ? (root._hintSource ? root._hintSource.hintText : "") : (root._hintSource ? root._hintSource.keyChar.toLowerCase() : ""))
                        font.pixelSize: 20; font.weight: Font.Medium
                        color: root._hintIndex === index ? "#FFFFFF" : "#1A1A1A"
                    }
                }
            }
        }
    }

    // Press-owning tracker: takes the press on a hint key at the very first moment,
    // so it keeps the grab and receives all moves/releases (this is the key fix —
    // a MouseArea that becomes visible later cannot steal an already-grabbed press).
    // Composed events stay local: this layer owns the whole gesture (press/move/
    // release are all handled above) and defines no onClicked of its own, so a
    // synthesized click must die here. Letting it propagate (propagateComposedEvents)
    // leaks clicks through the keyboard panel onto the page beneath — left-column
    // keys (q/a) land inside the admin sidebar width and trigger its nav delegate.
    MouseArea {
        id: hintTracker
        anchors.fill: parent
        z: 9999
        hoverEnabled: true
        propagateComposedEvents: false
        onPressed: {
            var k = root.hitTestHintKey(mouse.x, mouse.y)
            if (k) { root.beginHint(k); return }
            mouse.accepted = false
        }
        onPositionChanged: {
            if (!root._inHintSession) return
            if (root._hintVisible) {
                var d = mouse.x - root._hintOriginX
                if (d < -15) root._hintIndex = 0
                else if (d > 15) root._hintIndex = 2
                else root._hintIndex = 1
            }
        }
        onReleased: {
            if (root._inHintSession) { root.endHint(true); return }
            mouse.accepted = false
        }
        onCanceled: if (root._inHintSession) root.endHint(false)
    }
}
