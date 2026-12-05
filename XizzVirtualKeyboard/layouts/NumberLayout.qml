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

    // 数字盘固定 5 列并水平居中（1024x600 下每键 175x75）。
    // 140 是"铺满"和"手机九宫格"之间的折中：两侧仍留底色，数字键不会被
    // 拉成 280px 的长条，同时也不会像 120 那样在宽屏上缩成一块孤岛。
    readonly property real gap: 6
    readonly property real keyW: 140
    readonly property real keyHeight: 60
    readonly property real bottomHeight: 62
    readonly property real padWidth: 5 * keyW + 4 * gap

    ColumnLayout {
        id: pad
        width: Math.min(parent.width, root.padWidth)
        anchors.horizontalCenter: parent.horizontalCenter
        spacing: root.gap

        // 第 1-3 行是"侧键 + 九宫格 + 侧键"的五列结构；四行都严格等宽，
        // 数字 1-9 固定占中间三列，0 落在 8 的正下方。
        // Row 1: % | 1 2 3 | ⌫
        RowLayout {
            Layout.fillWidth: true
            spacing: root.gap
            FunctionKey {
                Layout.fillWidth: true
                Layout.preferredHeight: root.keyHeight
                keyText: "%"
                onPressed: root.keyPressed("%")
            }
            TextKey {
                Layout.fillWidth: true
                Layout.preferredHeight: root.keyHeight
                keyChar: "1"
                onPressed: root.keyPressed(keyChar)
            }
            TextKey {
                Layout.fillWidth: true
                Layout.preferredHeight: root.keyHeight
                keyChar: "2"
                onPressed: root.keyPressed(keyChar)
            }
            TextKey {
                Layout.fillWidth: true
                Layout.preferredHeight: root.keyHeight
                keyChar: "3"
                onPressed: root.keyPressed(keyChar)
            }
            // feat-336b: 退格只接 onPressed(+autoRepeat 管长按)。之前同时接 onClicked,
            // 每次点按删 2 字("0.05000" 4 下点空, 用户报自动删完); Qwerty/Symbols
            // 本来就只有 onPressed, 此处对齐。
            BackspaceKey {
                Layout.fillWidth: true
                Layout.preferredHeight: root.keyHeight
                autoRepeat: true
                autoRepeatDelay: 520
                onPressed: root.backspacePressed()
            }
        }
        // Row 2: : | 4 5 6 | .
        RowLayout {
            Layout.fillWidth: true
            spacing: root.gap
            FunctionKey {
                Layout.fillWidth: true
                Layout.preferredHeight: root.keyHeight
                keyText: ":"
                onPressed: root.keyPressed(":")
            }
            TextKey {
                Layout.fillWidth: true
                Layout.preferredHeight: root.keyHeight
                keyChar: "4"
                onPressed: root.keyPressed(keyChar)
            }
            TextKey {
                Layout.fillWidth: true
                Layout.preferredHeight: root.keyHeight
                keyChar: "5"
                onPressed: root.keyPressed(keyChar)
            }
            TextKey {
                Layout.fillWidth: true
                Layout.preferredHeight: root.keyHeight
                keyChar: "6"
                onPressed: root.keyPressed(keyChar)
            }
            FunctionKey {
                Layout.fillWidth: true
                Layout.preferredHeight: root.keyHeight
                keyText: root.english ? "." : "\u00b7"
                onPressed: root.keyPressed(".")
            }
        }
        // Row 3: - | 7 8 9 | @
        RowLayout {
            Layout.fillWidth: true
            spacing: root.gap
            FunctionKey {
                Layout.fillWidth: true
                Layout.preferredHeight: root.keyHeight
                keyText: "-"
                onPressed: root.keyPressed("-")
            }
            TextKey {
                Layout.fillWidth: true
                Layout.preferredHeight: root.keyHeight
                keyChar: "7"
                onPressed: root.keyPressed(keyChar)
            }
            TextKey {
                Layout.fillWidth: true
                Layout.preferredHeight: root.keyHeight
                keyChar: "8"
                onPressed: root.keyPressed(keyChar)
            }
            TextKey {
                Layout.fillWidth: true
                Layout.preferredHeight: root.keyHeight
                keyChar: "9"
                onPressed: root.keyPressed(keyChar)
            }
            FunctionKey {
                Layout.fillWidth: true
                Layout.preferredHeight: root.keyHeight
                keyText: "@"
                onPressed: root.keyPressed("@")
            }
        }
        // Row 4: 底部五格：左功能、返回、0、空格、回车
        RowLayout {
            Layout.fillWidth: true
            spacing: root.gap
            FunctionKey {
                Layout.fillWidth: true
                Layout.preferredHeight: root.bottomHeight
                keyText: "!*#"
                onClicked: root.switchToSymbols()
            }
            FunctionKey {
                Layout.fillWidth: true
                Layout.preferredHeight: root.bottomHeight
                keyText: root.english ? "ABC" : "\u8fd4\u56de"
                onClicked: root.switchBack()
            }
            TextKey {
                Layout.fillWidth: true
                Layout.preferredHeight: root.bottomHeight
                keyChar: "0"
                onPressed: root.keyPressed(keyChar)
            }
            SpaceMicKey {
                Layout.fillWidth: true
                Layout.preferredHeight: root.bottomHeight
                onPressed: root.keyPressed(" ")
            }
            EnterKey {
                Layout.fillWidth: true
                Layout.preferredHeight: root.bottomHeight
                onPressed: root.submitPressed()
            }
        }
    }
}
