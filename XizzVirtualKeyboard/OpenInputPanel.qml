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
        editorItem.open(bridge.focusItem)
        editMode = true
    }

    Timer { id: primeTimer; interval: 60; repeat: false; onTriggered: syncBufferFromFocus() }

    function syncBufferFromFocus(t) {
        if (keyboardView && keyboardView.engine) {
            var v = t !== undefined ? t : (Qt.inputMethod && typeof Qt.inputMethod.surroundingText !== "undefined" ? Qt.inputMethod.surroundingText || "" : "")
            if (keyboardView.engine.buffer !== v)
                keyboardView.engine.buffer = v
        }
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

    property bool _primed: false

    function hide() {
        if (editMode && editorItem)
            editorItem.close()   // 收起前先把编辑结果回写
        if (bridge) bridge.hideKeyboard()
        else { active = false; root.closed() }
    }

    Connections {
        target: bridge
        function onVisibleChanged() {
            if (bridge) {
                if (bridge.visible) {
                    var hints = (typeof bridge.inputMethodHints !== "undefined" ? bridge.inputMethodHints : 0)
                    if (!hints && typeof Qt.inputMethod !== "undefined") hints = (Qt.inputMethod.inputMethodHints || 0)
                    keyboardView.applyHints(hints)
                    // 聚焦即全屏编辑：先把面板按全屏高度准备好，再整块滑入，
                    // 这样用户不会再看到那个单行预览条
                    if (keyboardView.canEdit && !root.editMode)
                        root.enterEditMode()
                    root.active = true
                    if (!root._primed) {
                        root._primed = true
                        // Let the input method settle after first show, then sync
                        primeTimer.start()
                    }
                    syncBufferFromFocus()
                } else {
                    root.active = false
                    if (root.editMode && editorItem)
                        editorItem.close()
                    root._primed = false
                    // feat-329: 面板收起只清预览, 不删真实文本。
                    // C++ 侧 hideInputPanel 已清 bridge.surroundingText, 此处再清
                    // engine.buffer 本地镜像(不走 deleteSurrounding), 避免旧圆点下次闪现。
                    if (keyboardView && keyboardView.engine)
                        keyboardView.engine.clearPreview()
                }
            }
        }
    }

    Connections {
        target: bridge
        function onSurroundingChanged(text) { syncBufferFromFocus(text) }
        function onIsPasswordChanged() {
            if (bridge && keyboardView && keyboardView.applyHints)
                keyboardView.applyHints(bridge.inputMethodHints || (bridge.isPassword ? 0x8 : 0))
        }
        function onInputMethodHintsChanged() {
            if (bridge && keyboardView && keyboardView.applyHints)
                keyboardView.applyHints(bridge.inputMethodHints || 0)
        }
        // feat-331: 转发键盘真收起意图, 宿主订阅后清旧输入焦点
        function onFocusClearRequested() { root.focusClearRequested() }
        function onFocusItemChanged() {
            if (!root.active || !bridge.focusItem)
                return
            // 换字段：先落盘旧字段，再原地续上新字段，面板不闪回
            if (root.editMode && editorItem && editorItem.hostItem !== bridge.focusItem)
                editorItem.commitNow()
            if (keyboardView.canEdit) {
                root.enterEditMode()
            } else if (root.editMode) {
                editorItem.reset()
                root.editMode = false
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

    // 面板按压地板：键帽之外的空隙（键距/预览条空白/内边距）原先会把按压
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
        onEditRequested: root.enterEditMode()
    }

    // 全屏编辑区：盖住键盘顶栏和上方区域
    FullScreenEditor {
        id: editorItem
        readonly property real margin: Math.round(8 * root.uiScale)
        x: margin
        y: margin
        width: root.width - margin * 2
        // 预览条底边在设计稿 y+46（上边距 8 + 条 38），卡片下沿压到它与
        // 键帽上沿（y+52）之间，既完全盖住预览条，又留出 6px 灰边
        height: Math.max(0, keyboardView.y + 46 * root.uiScale - margin)
        visible: root.editMode
        uiScale: root.uiScale
        english: root.english
        bridge: root.bridge
        // 用户点"完成"：提交后直接收键盘，不再回到单行预览条
        onAccepted: {
            if (root.bridge)
                root.bridge.hideKeyboard()
            else
                root.editMode = false
        }
        onFinished: root.editMode = false
    }

    Component.onCompleted: {
        if (bridge) {
            if (bridge.visible && keyboardView.canEdit && !root.editMode)
                root.enterEditMode()
            root.active = bridge.visible
        }
        publishPanelHeight()
        // feat-329: bridge 存在时不以 Qt.inputMethod.visible 点亮(见上), 避免启动即误弹
    }
}
