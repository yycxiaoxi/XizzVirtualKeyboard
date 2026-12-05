// SPDX-License-Identifier: MIT
// Copyright (c) 2026 MTL
import QtQuick 2.15
import QtQuick.Layouts 1.15
import QtQuick.Controls 2.15
import "components"
import "layouts"

Rectangle {
    id: root
    focus: false
    color: "#EDEFF2"
    clip: false

    // 设计基准：800x480 屏幕下键盘的自然尺寸（宽 800，高由内容决定）。
    readonly property real designWidth: 800
    // 等比系数：1.0 = 设计尺寸，由 OpenInputPanel 按窗口尺寸注入。
    // 键帽/字号/间距/圆角共用同一比例，任何窗口宽高比下键帽形状不变。
    property real uiScale: 1.0
    readonly property real designHeight: mainCol.implicitHeight + 16
    implicitWidth: Math.round(designWidth * uiScale)
    implicitHeight: Math.round(designHeight * uiScale)

    property alias engine: inputEngine
    property bool showCandidateBar: true
    // ImhHiddenText (Password) — keyboard stays open, preview is masked (bridge is authoritative)
    property bool isPassword: bridge ? bridge.isPassword : false

    property var bridge: null
    // 英文界面：符号页标点/候选词随界面语言切换（由 OpenInputPanel 注入）
    property bool english: false
    // 全屏编辑：宿主是可直读写的 QML 文本控件时，预览条出现"放大"入口
    property var editor: null
    property bool editMode: false
    signal editRequested()
    readonly property bool canEdit: {
        var b = root.bridge
        if (!b)
            return false
        var f = b.focusItem
        if (!f)
            return false
        // 密码框也可以进全屏编辑，编辑区按掩码显示（见 FullScreenEditor.masked）
        return f.text !== undefined
    }
    InputEngine { id: inputEngine; bridge: root.bridge; english: root.english }

    // 编辑模式下按键改投编辑区，不直接提交给宿主
    function commitKey(v) {
        if (root.editMode && root.editor) root.editor.insert(v)
        else inputEngine.commit(v)
    }
    function commitRawKey(v) {
        if (root.editMode && root.editor) root.editor.insert(v)
        else inputEngine.commitRaw(v)
    }
    function backspaceKey() {
        if (root.editMode && root.editor) root.editor.backspace()
        else inputEngine.backspace()
    }
    function submitKey() {
        if (root.editMode && root.editor) root.editor.newline()
        else inputEngine.submit()
    }

    function maskedText(t) {
        if (!t) return ""
        var s = ""
        for (var i = 0; i < t.length; ++i) s += "•"
        return s
    }

    // 固定设计尺寸的画布：整块等比缩放并水平居中，宽屏多出的宽度由根底色填充。
    // 面板宽度仍由宿主给定，缩放只作用于渲染；布局与命中测试仍在设计坐标内。
    Item {
        id: canvas
        width: root.designWidth
        height: root.designHeight
        scale: root.uiScale
        transformOrigin: Item.TopLeft
        x: Math.round((root.width - width * scale) / 2)

        ColumnLayout {
            id: mainCol
            anchors.fill: parent
            anchors.margins: 8
            spacing: 6

            // Top row: white input preview bar (left, fills) + collapse button (right, outside box)
            RowLayout {
                Layout.fillWidth: true
                spacing: 8
                Rectangle {
                    id: bufferDisplay
                    Layout.fillWidth: true
                    Layout.preferredHeight: 38
                    radius: 8
                    color: "#FFFFFF"
                    border.color: "#E0E4EA"
                    border.width: 1
                    clip: true
                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 12
                        anchors.rightMargin: 12
                        spacing: 8
                        Text {
                            Layout.fillWidth: true
                            text: root.isPassword
                                  ? root.maskedText(root.bridge ? root.bridge.surroundingText : "")
                                  : (root.bridge ? root.bridge.surroundingText : "")
                            font.pixelSize: 15
                            color: "#1A1A1A"
                            verticalAlignment: Text.AlignVCenter
                            elide: Text.ElideRight
                        }
                        ToolButton {
                            Layout.preferredWidth: 26
                            Layout.preferredHeight: 26
                            padding: 0
                            focusPolicy: Qt.NoFocus
                            activeFocusOnTab: false
                            visible: root.canEdit
                            onClicked: root.editRequested()
                            contentItem: Image {
                                source: Qt.resolvedUrl("icons/expand.svg")
                                sourceSize.width: 16
                                sourceSize.height: 16
                                fillMode: Image.PreserveAspectFit
                            }
                            background: Rectangle { color: "transparent" }
                        }
                        ToolButton {
                            focusPolicy: Qt.NoFocus
                            activeFocusOnTab: false
                            visible: root.bridge ? root.bridge.surroundingText.length > 0 : false
                            text: "\u00d7"
                            font.pixelSize: 18
                            onClicked: inputEngine.clearBuffer()
                            background: Rectangle { color: "transparent" }
                        }
                    }
                }
                // Collapse button beside the white bar (not framed inside)
                ToolButton {
                    Layout.preferredWidth: 38
                    Layout.preferredHeight: 38
                    focusPolicy: Qt.NoFocus
                    activeFocusOnTab: false
                    text: "\u25bc"
                    font.pixelSize: 14
                    onClicked: { if (root.bridge && root.bridge.hideKeyboard) root.bridge.hideKeyboard() }
                    background: Rectangle { radius: 8; color: "#E8EDF2"; border.color: "#E0E4EA"; border.width: 1 }
                }
            }

            CandidateBar {
                Layout.fillWidth: true
                visible: false // removed per request (candidate strip deleted)
                // visible: root.showCandidateBar
                english: root.english
                candidates: inputEngine.candidates
                onCandidateClicked: inputEngine.commitCandidate(text)
            }

            StackLayout {
                id: pages
                Layout.fillWidth: true
                Layout.fillHeight: true
                currentIndex: inputEngine.page
                // 切页时淡入，避免三套布局硬切
                onCurrentIndexChanged: pageFade.restart()

                QwertyLayout {
                    keyboardRoot: canvas
                    upperCase: inputEngine.upperCase
                    onKeyPressed: root.commitKey(value)
                    onHintKeyPressed: root.commitRawKey(value)
                    onSubmitPressed: root.submitKey()
                    onShiftPressed: inputEngine.toggleShift()
                    onBackspacePressed: root.backspaceKey()
                    onSwitchToSymbols: inputEngine.page = 1
                    onSwitchToNumbers: inputEngine.page = 2
                }
                SymbolsLayout {
                    english: root.english
                    onKeyPressed: root.commitKey(value)
                    onSubmitPressed: root.submitKey()
                    onBackspacePressed: root.backspaceKey()
                    onSwitchBack: inputEngine.page = 0
                    onSwitchToNumbers: inputEngine.page = 2
                }
                NumberLayout {
                    english: root.english
                    onKeyPressed: root.commitKey(value)
                    onSubmitPressed: root.submitKey()
                    onBackspacePressed: root.backspaceKey()
                    onSwitchBack: inputEngine.page = 0
                    onSwitchToSymbols: inputEngine.page = 1
                }
            }

        }
    }

    // 切页淡入，避免三套布局硬切换
    SequentialAnimation {
        id: pageFade
        NumberAnimation {
            target: pages
            property: "opacity"
            from: 0.25
            to: 1.0
            duration: 140
            easing.type: Easing.OutCubic
        }
    }

    function applyHints(hints) {
        var pw = (hints & Qt.ImhHiddenText) || (bridge && bridge.isPassword)
        if (pw) {
            inputEngine.page = 0
            return
        }
        if ((hints & Qt.ImhDigitsOnly) || (hints & Qt.ImhFormattedNumbersOnly)) {
            inputEngine.page = 2
        } else if ((hints & Qt.ImhEmailCharactersOnly) || (hints & Qt.ImhDialableCharactersOnly)) {
            inputEngine.page = 0
        } else {
            if (inputEngine.page === 2) inputEngine.page = 0
        }
    }
}
