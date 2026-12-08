// SPDX-License-Identifier: MIT
// Copyright (c) 2026 MTL
import QtQuick 2.15
import QtQuick.Layouts 1.15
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

    property var bridge: null
    // 英文界面：符号页标点/候选词随界面语言切换（由 OpenInputPanel 注入）
    property bool english: false
    // 全屏编辑：宿主是可直读写的 QML 文本控件时，聚焦后自动进入全屏编辑
    property var editor: null
    property bool editMode: false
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
    // ---------------- 中文拼音 ----------------
    // bridge.pinyin 是插件内 AOSP PinyinIME 的 Qt 包装；字段是否允许拼音由
    // inputMethodHints 决定，是否默认开启由 chineseInput 策略决定。
    readonly property var pinyinEngine: (root.bridge && root.bridge.pinyin) ? root.bridge.pinyin : null
    property bool pinyinFieldAllowed: false
    readonly property bool pinyinAvailable: !!(root.pinyinEngine && root.pinyinEngine.available
                                                && root.pinyinFieldAllowed
                                                && root.chineseInput !== "off")
    readonly property bool pinyinEnabled: root.pinyinEngine ? root.pinyinEngine.enabled : false
    readonly property bool pinyinComposing: root.pinyinEngine ? root.pinyinEngine.composing : false
    readonly property string pinyinPreedit: root.pinyinEngine ? root.pinyinEngine.preedit : ""
    readonly property var pinyinCandidates: root.pinyinEngine ? root.pinyinEngine.candidates : []
    // "toggle"（默认：英文起手，中/英键切换）| "auto"（中文界面自动开）|
    // "on"（允许的字段强制开）| "off"（关闭）
    property string chineseInput: "toggle"

    InputEngine { id: inputEngine; bridge: root.bridge; english: root.english }

    function isPinyinLetter(v) {
        return v.length === 1 && /^[A-Za-z]$/.test(v)
    }

    function togglePinyin() {
        if (!root.pinyinEngine || !root.pinyinAvailable) return
        root.pinyinEngine.enabled = !root.pinyinEngine.enabled
    }

    function selectPinyin(index) {
        if (root.pinyinEngine)
            root.pinyinEngine.select(index)
    }

    function switchPage(page) {
        if (root.pinyinEngine && root.pinyinEngine.composing)
            root.pinyinEngine.reset()
        inputEngine.page = page
    }

    // 新字段/重新弹键盘时按策略决定是否默认进入拼音模式
    function prepareForField() {
        if (!root.pinyinEngine) return
        if (!root.pinyinAvailable) {
            root.pinyinEngine.enabled = false
            return
        }
        if (root.chineseInput === "on")
            root.pinyinEngine.enabled = true
        else if (root.chineseInput === "auto")
            root.pinyinEngine.enabled = !root.english
        else
            root.pinyinEngine.enabled = false
    }

    function updatePinyinHostPreedit() {
        if (root.pinyinEngine)
            root.pinyinEngine.hostPreedit = root.pinyinEnabled && !root.editMode
    }

    // 编辑模式下按键改投编辑区，不直接提交给宿主
    function commitKey(v) {
        if (root.pinyinEnabled) {
            if (root.isPinyinLetter(v)) {
                root.pinyinEngine.input(v)
                return
            }
            if (v === " " && root.pinyinComposing) {
                if (!root.pinyinEngine.selectCurrent())
                    root.pinyinEngine.commitRaw()
                return
            }
            if (root.pinyinComposing && v.length === 1) {
                // 拼音组合中按标点：先上屏当前高亮候选，再插入标点
                if (!root.pinyinEngine.selectCurrent())
                    root.pinyinEngine.commitRaw()
            }
        }
        if (root.editMode && root.editor) root.editor.insert(v)
        else inputEngine.commit(v)
    }
    function commitRawKey(v) {
        if (root.pinyinEnabled && root.isPinyinLetter(v)) {
            root.pinyinEngine.input(v)
            return
        }
        if (root.editMode && root.editor) root.editor.insert(v)
        else inputEngine.commitRaw(v)
    }
    function backspaceKey() {
        if (root.pinyinEnabled && root.pinyinComposing) {
            root.pinyinEngine.backspace()
            return
        }
        if (root.editMode && root.editor) root.editor.backspace()
        else inputEngine.backspace()
    }
    function submitKey() {
        if (root.pinyinEnabled && root.pinyinComposing) {
            if (!root.pinyinEngine.selectCurrent())
                root.pinyinEngine.commitRaw()
            return
        }
        if (root.editMode && root.editor) root.editor.newline()
        else inputEngine.submit()
    }

    // 引擎上屏中文：editMode 写编辑区；非 editMode 走输入法协议提交给宿主
    Connections {
        target: root.pinyinEngine
        ignoreUnknownSignals: true
        function onTextCommitted(text) {
            if (root.editMode && root.editor)
                root.editor.insert(text)
            else if (root.bridge)
                root.bridge.commitText(text)
        }
    }

    onEditModeChanged: root.updatePinyinHostPreedit()
    onPinyinEnabledChanged: root.updatePinyinHostPreedit()
    onChineseInputChanged: {
        if (root.chineseInput === "off" && root.pinyinEngine)
            root.pinyinEngine.enabled = false
    }
    Component.onCompleted: root.updatePinyinHostPreedit()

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

            CandidateBar {
                Layout.fillWidth: true
                visible: false // removed per request (candidate strip deleted)
                // visible: root.showCandidateBar
                english: root.english
                candidates: inputEngine.candidates
                onCandidateClicked: inputEngine.commitCandidate(text)
            }

            // 非全屏编辑（宿主自己画输入框）时，候选条只能贴在键盘顶部；
            // 全屏编辑的候选条在 FullScreenEditor 卡片内，避免键盘高度变化。
            PinyinBar {
                objectName: "pinyinBarKeyboard"
                Layout.fillWidth: true
                Layout.preferredHeight: implicitHeight
                visible: root.pinyinEnabled && !root.editMode
                uiScale: 1.0
                english: root.english
                preedit: root.pinyinPreedit
                candidates: root.pinyinCandidates
                pinyinEnabled: root.pinyinEnabled
                selectedIndex: root.pinyinEngine ? root.pinyinEngine.selectedIndex : 0
                pageSize: root.pinyinEngine ? root.pinyinEngine.pageSize : 6
                onCandidateClicked: root.selectPinyin(index)
                onPageRequested: if (root.pinyinEngine) root.pinyinEngine.movePage(delta)
                onToggleMode: root.togglePinyin()
                onCommitRawRequested: if (root.pinyinEngine) root.pinyinEngine.commitRaw()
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
                    pinyinAvailable: root.pinyinAvailable
                    pinyinEnabled: root.pinyinEnabled
                    onKeyPressed: root.commitKey(value)
                    onHintKeyPressed: root.commitRawKey(value)
                    onSubmitPressed: root.submitKey()
                    onShiftPressed: inputEngine.toggleShift()
                    onBackspacePressed: root.backspaceKey()
                    onTogglePinyin: root.togglePinyin()
                    onSwitchToSymbols: root.switchPage(1)
                    onSwitchToNumbers: root.switchPage(2)
                }
                SymbolsLayout {
                    english: root.english
                    onKeyPressed: root.commitKey(value)
                    onSubmitPressed: root.submitKey()
                    onBackspacePressed: root.backspaceKey()
                    onSwitchBack: root.switchPage(0)
                    onSwitchToNumbers: root.switchPage(2)
                }
                NumberLayout {
                    english: root.english
                    onKeyPressed: root.commitKey(value)
                    onSubmitPressed: root.submitKey()
                    onBackspacePressed: root.backspaceKey()
                    onSwitchBack: root.switchPage(0)
                    onSwitchToSymbols: root.switchPage(1)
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

    // 这些 hints 明确是密码/拉丁/数字/邮箱/URL/大小写受限，不能进拼音
    readonly property int pinyinBlockedHints: Qt.ImhHiddenText | Qt.ImhLatinOnly
        | Qt.ImhEmailCharactersOnly | Qt.ImhUrlCharactersOnly
        | Qt.ImhDigitsOnly | Qt.ImhFormattedNumbersOnly
        | Qt.ImhDialableCharactersOnly | Qt.ImhUppercaseOnly | Qt.ImhLowercaseOnly

    function applyHints(hints) {
        hints = hints || 0
        var pw = (hints & Qt.ImhHiddenText) || (bridge && bridge.isPassword)
        root.pinyinFieldAllowed = !pw && (hints & root.pinyinBlockedHints) === 0
        if (!root.pinyinFieldAllowed && root.pinyinEngine)
            root.pinyinEngine.enabled = false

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
