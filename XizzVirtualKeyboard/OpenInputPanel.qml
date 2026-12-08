// SPDX-License-Identifier: MIT
// Copyright (c) 2026 MTL
import QtQuick 2.15
import QtQuick.Window 2.15
import XizzVirtualKeyboard.Internal 1.0
import "components"

Item {
    id: root
    focus: false
    // Resolved from the XizzVirtualKeyboard.Internal singleton registered by the
    // plugin itself; null (and graceful degradation) if registration is absent.
    property var bridge: (typeof XizzVirtualKeyboardBridge !== "undefined") ? XizzVirtualKeyboardBridge : null
    property bool active: false
    property color themeColor: "#00C7A0"
    property bool showCandidateBar: true
    // 中文拼音策略：toggle（默认英文起手，中/英键切换）| auto | on | off
    property string chineseInput: "toggle"
    // 界面语言：auto = 跟随系统（zh* 中文，其余英文），也可强制 "zh" / "en"。
    // 宿主输入框自身的 placeholderText 不翻译，由宿主负责。
    property string language: "auto"
    readonly property bool english: {
        if (language === "en") return true
        if (language === "zh") return false
        return Qt.locale().name.toLowerCase().indexOf("zh") !== 0
    }
    signal closed()
    // feat-331: 键盘真收起时 bridge.focusClearRequested 的面板级转发。
    // 宿主订阅此信号清旧输入焦点, 不直连 Internal 单例。
    signal focusClearRequested()

    // 等比系数：与宿主 AppStyle.adaptRatio 同口径（min(宽/800, 高/480)），
    // 让键盘与页面其他元素同步放大；800x480 设计尺寸下为 1.0。
    // 0.4 下限只保护极小窗口（键盘按宽度收缩），正常目标屏不生效。
    readonly property real uiScale: {
        var w = root.width > 0 ? root.width : 800
        var h = Window.height > 0 ? Window.height
              : (root.parent && root.parent.height > 0 ? root.parent.height : 480)
        return Math.max(0.4, Math.min(w / 800, h / 480))
    }

    width: parent ? parent.width : 800
    // 全屏编辑：面板扩展到整窗，键盘仍贴底，上方留给编辑区
    property bool editMode: false
    height: (editMode && parent) ? parent.height : keyboardView.implicitHeight
    // 收起时整块平移出屏；展开只改 height，y 随之变化，底边始终贴屏底
    property real slide: active ? 0 : height
    y: parent ? (parent.height - height + slide) : 0
    visible: active
    z: 9999

    Behavior on slide { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }

    function enterEditMode() {
        if (!bridge || !bridge.focusItem || !keyboardView.canEdit)
            return
        keyboardView.applyHints(hintsForFocusItem())
        editorItem.open(bridge.focusItem)
        editMode = true
        if (keyboardView.prepareForField)
            keyboardView.prepareForField()
    }

    // 当前焦点控件的 hints；密码用 echoMode 兜底（bridge.isPassword 可能滞后）
    function hintsForFocusItem() {
        var f = bridge ? bridge.focusItem : null
        var h = 0
        if (f && f.inputMethodHints !== undefined)
            h = f.inputMethodHints
        else if (bridge && bridge.inputMethodHints !== undefined)
            h = bridge.inputMethodHints
        if (f && f.echoMode !== undefined && f.echoMode !== 0)
            h |= Qt.ImhHiddenText
        return h
    }

    // 新字段的“密码/拉丁/数字”hints 会关闭拼音并清空组合；这类 hints 到达
    // 之前先把当前编辑区（含未上屏拼音）落盘，避免先清后提交丢字。
    function hintsBlockPinyin(hints) {
        var blocked = (keyboardView && keyboardView.pinyinBlockedHints !== undefined)
                ? keyboardView.pinyinBlockedHints
                : (Qt.ImhHiddenText | Qt.ImhLatinOnly | Qt.ImhEmailCharactersOnly
                   | Qt.ImhUrlCharactersOnly | Qt.ImhDigitsOnly
                   | Qt.ImhFormattedNumbersOnly | Qt.ImhDialableCharactersOnly)
        return ((hints || 0) & blocked) !== 0
    }

    function commitCurrentEditor() {
        if (root.editMode && editorItem && editorItem.active)
            editorItem.commitNow()
    }

    // 面板实际高度回传插件：C++ 用它更新平台输入法的 keyboardRectangle，
    // 弹窗的键盘避让（Qt.inputMethod.keyboardRectangle.height）才是真实值。
    // panelHeight 由插件 bridge 提供；旧 .so 无此属性时静默跳过。
    function publishPanelHeight() {
        if (root.bridge && root.bridge.panelHeight !== undefined)
            // 始终按键盘部分上报：编辑区盖住的是应用区域，宿主不该为它重排
            root.bridge.panelHeight = Math.round(keyboardView.implicitHeight)
    }
    onHeightChanged: publishPanelHeight()
    onEditModeChanged: publishPanelHeight()
    Connections {
        target: keyboardView
        function onImplicitHeightChanged() { root.publishPanelHeight() }
    }

    function hide() {
        if (editMode && editorItem)
            editorItem.close()   // 收起前先把编辑结果回写
        if (bridge) bridge.hideKeyboard()
        else { active = false; root.closed() }
    }

    // "完成"/"取消"按钮：编辑区已自行 commit 或 revert，这里只负责收键盘。
    function dismissEdit() {
        if (bridge)
            bridge.hideKeyboard()
        else
            editMode = false
    }

    Connections {
        target: bridge
        function onVisibleChanged() {
            if (bridge) {
                if (bridge.visible) {
                    var hints = (typeof bridge.inputMethodHints !== "undefined" ? bridge.inputMethodHints : 0)
                    if (!hints && typeof Qt.inputMethod !== "undefined") hints = (Qt.inputMethod.inputMethodHints || 0)
                    keyboardView.applyHints(hints)
                    // 聚焦即全屏编辑：先把面板按全屏高度准备好，再整块滑入
                    if (keyboardView.canEdit && !root.editMode) {
                        root.enterEditMode()
                    } else if (!root.editMode && keyboardView.prepareForField) {
                        keyboardView.prepareForField()
                    }
                    root.active = true
                } else {
                    root.active = false
                    if (root.editMode && editorItem) {
                        editorItem.close()   // 提交编辑区并上屏未选拼音
                    } else if (keyboardView.pinyinEngine) {
                        keyboardView.pinyinEngine.reset()
                    }
                }
            }
        }
    }

    Connections {
        target: bridge
        function onIsPasswordChanged() {
            if (bridge && bridge.isPassword)
                root.commitCurrentEditor()
            if (bridge && keyboardView && keyboardView.applyHints)
                keyboardView.applyHints(bridge.inputMethodHints || (bridge.isPassword ? Qt.ImhHiddenText : 0))
        }
        function onInputMethodHintsChanged() {
            var hints = bridge ? (bridge.inputMethodHints || 0) : 0
            if (root.hintsBlockPinyin(hints))
                root.commitCurrentEditor()
            if (bridge && keyboardView && keyboardView.applyHints)
                keyboardView.applyHints(hints)
        }
        // feat-331: 转发键盘真收起意图, 宿主订阅后清旧输入焦点
        function onFocusClearRequested() { root.focusClearRequested() }
        function onFocusItemChanged() {
            if (!root.active || !bridge.focusItem)
                return
            // 换字段：先落盘旧字段（含未上屏的拼音），再按新字段 hints 重新准备。
            if (root.editMode && editorItem && editorItem.hostItem !== bridge.focusItem)
                editorItem.commitNow()
            if (keyboardView.applyHints)
                keyboardView.applyHints(root.hintsForFocusItem())
            if (keyboardView.canEdit) {
                root.enterEditMode()
            } else if (root.editMode) {
                editorItem.reset()
                root.editMode = false
                if (keyboardView.prepareForField)
                    keyboardView.prepareForField()
            } else if (keyboardView.prepareForField) {
                keyboardView.prepareForField()
            }
        }
    }

    // feat-329: Qt.inputMethod.visible 兜底只在 bridge 缺失时生效。
    // bridge 存在时它是唯一真相源: bridge=false 即强制收起, 避免 Qt 侧
    // visible 落后把已 hide 的面板重新点亮(如下拉/comboBox 场景的"复活")。
    Connections {
        target: Qt.inputMethod
        ignoreUnknownSignals: true
        function onVisibleChanged() {
            if (!bridge) {
                root.active = Qt.inputMethod.visible
            } else if (!bridge.visible) {
                root.active = false
            }
        }
    }

    // 面板按压地板：键帽之外的空隙（键距/内边距）原先会把按压
    // 透传到面板下层的控件与页面（点 a 键附近落到键盘外即触发底下菜单跳页）。
    // 声明在 keyboardView 之前 = 垫底：键帽/按钮在上层照常消费，落到空隙的
    // 按压在此终止，不再穿出键盘面板。
    MouseArea {
        anchors.fill: parent
    }

    // 编辑模式铺满整窗的灰底：卡片留边、键盘之间露出，盖住下面的应用
    Rectangle {
        anchors.fill: parent
        color: "#EDEFF2"
        visible: root.editMode
    }

    XizzVirtualKeyboard {
        id: keyboardView
        width: root.width
        // 始终贴面板底部：面板向上扩展时键盘位置不动
        y: root.height - implicitHeight
        uiScale: root.uiScale
        showCandidateBar: root.showCandidateBar
        english: root.english
        bridge: root.bridge
        editMode: root.editMode
        editor: editorItem
        chineseInput: root.chineseInput
    }

    // 全屏编辑区：覆盖键盘上方区域，底边止于键盘顶边
    FullScreenEditor {
        id: editorItem
        readonly property real margin: Math.round(8 * root.uiScale)
        x: margin
        y: margin
        width: root.width - margin * 2
        // 顶部预览条删除后，卡片直接铺到键盘顶边；键盘自身 8px 内边距
        // 正好成为卡片与键帽之间的灰边，编辑区可用高度保持不变。
        height: Math.max(0, keyboardView.y - margin)
        visible: root.editMode
        uiScale: root.uiScale
        english: root.english
        bridge: root.bridge
        // 单行回车（提交）：回写后直接收键盘
        onAccepted: root.dismissEdit()
        // 用户点"取消"：编辑区已还原打开前内容，这里只收键盘
        onCancelled: root.dismissEdit()
        onFinished: root.editMode = false
    }

    Component.onCompleted: {
        if (bridge && bridge.visible) {
            if (keyboardView.applyHints)
                keyboardView.applyHints(root.hintsForFocusItem())
            if (keyboardView.canEdit && !root.editMode) {
                root.enterEditMode()
            } else if (keyboardView.prepareForField) {
                keyboardView.prepareForField()
            }
            root.active = bridge.visible
        }
        publishPanelHeight()
        // feat-329: bridge 存在时不以 Qt.inputMethod.visible 点亮(见上), 避免启动即误弹
    }
}
