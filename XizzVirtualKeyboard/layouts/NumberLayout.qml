// SPDX-License-Identifier: MIT
// Copyright (c) 2026 MTL
import QtQuick 2.15
import QtQuick.Layouts 1.15
import "../components"

Item {
    id: root
    implicitHeight: pad.implicitHeight
    implicitWidth: pad.implicitWidth
    // 英文界面："返回"→ABC，间隔号→半角句点
    property bool english: false
    signal keyPressed(string value)
    signal submitPressed()
    signal backspacePressed()
    signal switchBack()
    signal switchToSymbols()

    // 数字盘固定 5 列 x 120 设计单位并水平居中（1024x600 下每键 150x75），
    // 两侧留键盘底色：避免 5 列铺满 1024 时数字键被拉成 280px 的长条。
    readonly property real padWidth: 5 * 120 + 4 * 6

    ColumnLayout {
        id: pad
        width: Math.min(parent.width, root.padWidth)
        anchors.horizontalCenter: parent.horizontalCenter
        spacing: 6

        // Nine-grid like screenshot 3, with side function columns
        // Row 1: % | 1 2 3 | ⌫
        RowLayout {
            Layout.fillWidth: true
            spacing: 6
            FunctionKey { Layout.fillWidth: true; Layout.fillHeight: true; Layout.preferredHeight: 60; keyText: "%"; onPressed: root.keyPressed("%") }
            TextKey { Layout.fillWidth: true; Layout.preferredHeight: 60; keyChar: "1"; onPressed: root.keyPressed(keyChar) }
            TextKey { Layout.fillWidth: true; Layout.preferredHeight: 60; keyChar: "2"; onPressed: root.keyPressed(keyChar) }
            TextKey { Layout.fillWidth: true; Layout.preferredHeight: 60; keyChar: "3"; onPressed: root.keyPressed(keyChar) }
            // feat-336b: 退格只接 onPressed(+autoRepeat 管长按)。之前同时接 onClicked,
            // 每次点按删 2 字("0.05000" 4 下点空, 用户报自动删完); Qwerty/Symbols
            // 本来就只有 onPressed, 此处对齐。
            BackspaceKey { Layout.fillWidth: true; Layout.fillHeight: true; Layout.preferredHeight: 60; autoRepeat: true; onPressed: root.backspacePressed() }
        }
        // Row 2: : | 4 5 6 | .
        RowLayout {
            Layout.fillWidth: true
            spacing: 6
            FunctionKey { Layout.fillWidth: true; Layout.fillHeight: true; Layout.preferredHeight: 60; keyText: ":"; onPressed: root.keyPressed(":") }
            TextKey { Layout.fillWidth: true; Layout.preferredHeight: 60; keyChar: "4"; onPressed: root.keyPressed(keyChar) }
            TextKey { Layout.fillWidth: true; Layout.preferredHeight: 60; keyChar: "5"; onPressed: root.keyPressed(keyChar) }
            TextKey { Layout.fillWidth: true; Layout.preferredHeight: 60; keyChar: "6"; onPressed: root.keyPressed(keyChar) }
            FunctionKey { Layout.fillWidth: true; Layout.fillHeight: true; Layout.preferredHeight: 60; keyText: root.english ? "." : "\u00b7"; onPressed: root.keyPressed(".") }
        }
        // Row 3: - | 7 8 9 | @
        RowLayout {
            Layout.fillWidth: true
            spacing: 6
            FunctionKey { Layout.fillWidth: true; Layout.fillHeight: true; Layout.preferredHeight: 60; keyText: "-"; onPressed: root.keyPressed("-") }
            TextKey { Layout.fillWidth: true; Layout.preferredHeight: 60; keyChar: "7"; onPressed: root.keyPressed(keyChar) }
            TextKey { Layout.fillWidth: true; Layout.preferredHeight: 60; keyChar: "8"; onPressed: root.keyPressed(keyChar) }
            TextKey { Layout.fillWidth: true; Layout.preferredHeight: 60; keyChar: "9"; onPressed: root.keyPressed(keyChar) }
            FunctionKey { Layout.fillWidth: true; Layout.fillHeight: true; Layout.preferredHeight: 60; keyText: "@"; onPressed: root.keyPressed("@") }
        }
        // Row 4: bottom bar 5-column grid, 0 aligned under 2/5/8
        GridLayout {
            columns: 5
            columnSpacing: 6
            rowSpacing: 6
            FunctionKey { Layout.fillWidth: true; Layout.preferredHeight: 62; keyText: "!*#"; onClicked: root.switchToSymbols() }
            FunctionKey { Layout.fillWidth: true; Layout.preferredHeight: 62; keyText: root.english ? "ABC" : "\u8fd4\u56de"; onClicked: root.switchBack() }
            TextKey { Layout.fillWidth: true; Layout.preferredHeight: 62; keyChar: "0"; onPressed: root.keyPressed(keyChar) }
            SpaceMicKey { Layout.fillWidth: true; Layout.preferredHeight: 62; onPressed: root.keyPressed(" ") }
            EnterKey { Layout.fillWidth: true; Layout.preferredHeight: 62; onPressed: root.submitPressed() }
        }
    }
}
