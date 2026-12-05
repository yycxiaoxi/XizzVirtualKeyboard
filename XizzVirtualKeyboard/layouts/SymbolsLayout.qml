// SPDX-License-Identifier: MIT
// Copyright (c) 2026 MTL
import QtQuick 2.15
import QtQuick.Layouts 1.15
import "../components"

ColumnLayout {
    id: root
    spacing: 6
    // 英文界面用半角标点；中文界面保留全角逗号与间隔号
    property bool english: false
    signal keyPressed(string value)
    signal submitPressed()
    signal backspacePressed()
    signal switchBack()
    signal switchToNumbers()

    // 与 QwertyLayout 共用同一套 10 列键位网格：u = (W - 9g) / 10。
    // 第 3 行补足到 10 个键（9 个符号 + 退格），不再让 7 个符号拉伸变宽；
    // 底行功能键 1.5u、标点 1u、空格吃掉剩余宽度，与字母页对齐。
    readonly property real gap: 6
    readonly property real keyHeight: 60
    readonly property real bottomHeight: 62
    readonly property real keyW: Math.max(0, (width - 9 * gap) / 10)
    readonly property real actionW: keyW * 1.5

    // Row 1: 1 2 3 4 5 6 7 8 9 0
    RowLayout {
        Layout.fillWidth: true
        spacing: root.gap
        Repeater {
            model: ["1","2","3","4","5","6","7","8","9","0"]
            delegate: TextKey {
                Layout.fillWidth: true
                Layout.preferredHeight: root.keyHeight
                keyChar: modelData
                onPressed: root.keyPressed(keyChar)
            }
        }
    }
    // Row 2: @ # $ _ & - + ( ) /
    RowLayout {
        Layout.fillWidth: true
        spacing: root.gap
        Repeater {
            model: ["@","#","$","_","&","-","+","(",")","/"]
            delegate: TextKey {
                Layout.fillWidth: true
                Layout.preferredHeight: root.keyHeight
                keyChar: modelData
                onPressed: root.keyPressed(keyChar)
            }
        }
    }
    // Row 3: * " ' : ; ! ? = ~ ⌫  (10 键等宽)
    RowLayout {
        Layout.fillWidth: true
        spacing: root.gap
        Repeater {
            model: ["*","\"","\u0027",":",";","!","?","=","~"]
            delegate: TextKey {
                Layout.fillWidth: true
                Layout.preferredHeight: root.keyHeight
                keyChar: modelData
                onPressed: root.keyPressed(keyChar)
            }
        }
        BackspaceKey {
            Layout.fillWidth: true
            Layout.preferredHeight: root.keyHeight
            autoRepeat: true
            autoRepeatDelay: 520
            onPressed: root.backspacePressed()
        }
    }
    // Row 4: ABC | 123 | , | space | . | ↵
    RowLayout {
        Layout.fillWidth: true
        spacing: root.gap
        FunctionKey {
            Layout.preferredWidth: root.actionW
            Layout.preferredHeight: root.bottomHeight
            keyText: "ABC"
            onClicked: root.switchBack()
        }
        FunctionKey {
            Layout.preferredWidth: root.actionW
            Layout.preferredHeight: root.bottomHeight
            keyText: "123"
            onClicked: root.switchToNumbers()
        }
        TextKey {
            Layout.preferredWidth: root.keyW
            Layout.preferredHeight: root.bottomHeight
            keyChar: root.english ? "," : "\uff0c"
            onPressed: root.keyPressed(keyChar)
        }
        SpaceMicKey {
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            Layout.preferredWidth: 0
            Layout.preferredHeight: root.bottomHeight
            onPressed: root.keyPressed(" ")
        }
        TextKey {
            Layout.preferredWidth: root.keyW
            Layout.preferredHeight: root.bottomHeight
            keyChar: root.english ? "." : "\u00b7"
            onPressed: root.keyPressed(keyChar)
        }
        EnterKey {
            Layout.preferredWidth: root.actionW
            Layout.preferredHeight: root.bottomHeight
            onPressed: root.submitPressed()
        }
    }
}
