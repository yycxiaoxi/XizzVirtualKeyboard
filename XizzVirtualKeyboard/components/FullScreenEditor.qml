// SPDX-License-Identifier: MIT
// Copyright (c) 2026 MTL
import QtQuick 2.15
import QtQuick.Controls 2.15
import QtQuick.Layouts 1.15

// 全屏编辑区：键盘贴底时占据上方空间。
// 有意不抢焦点（readOnly + focus:false）：宿主输入框保持 activeFocus，避免
// editingFinished / focus=false 之类的副作用；光标与选区由本组件自绘，
// 文本编辑通过 TextEdit 的 insert()/remove() 增量完成。
// 外接实体键盘：编辑区 active 时由 bridge 的应用级事件过滤器截获后转发到
// handleExternalKey()，因此输入落在编辑区、不会改写面板下方仍持有焦点的宿主框。
Item {
    id: root
    property var hostItem: null
    property var bridge: null
    property real uiScale: 1.0
    readonly property var pinyinEngine: bridge ? bridge.pinyin : null
    readonly property bool pinyinEnabled: pinyinEngine ? pinyinEngine.enabled : false
    readonly property bool pinyinComposing: pinyinEngine ? pinyinEngine.composing : false
    readonly property string pinyinPreedit: pinyinEngine ? pinyinEngine.preedit : ""
    readonly property var pinyinCandidates: pinyinEngine ? pinyinEngine.candidates : []
    property bool active: false
    // 多行宿主（TextArea / ImhMultiLine）才允许回车换行，否则回车=完成
    property bool multiLine: true
    property string editText: ""
    // 英文界面：内置文案切英文，宿主 placeholderText 原样显示
    property bool english: false
    property string title: ""
    // 无 placeholderText 时的兜底标题：按输入类型给更明确的语义
    readonly property int hints: {
        var h = 0
        if (hostItem && hostItem.inputMethodHints !== undefined)
            h = hostItem.inputMethodHints
        else if (bridge && bridge.inputMethodHints !== undefined)
            h = bridge.inputMethodHints
        return h
    }
    readonly property string defaultTitle: {
        if (masked)
            return english ? "Password" : "输入密码"
        if ((hints & (Qt.ImhDigitsOnly | Qt.ImhFormattedNumbersOnly)) !== 0)
            return english ? "Numbers" : "输入数字"
        if ((hints & Qt.ImhEmailCharactersOnly) !== 0)
            return english ? "Email" : "输入邮箱"
        if ((hints & Qt.ImhDialableCharactersOnly) !== 0)
            return english ? "Phone" : "输入号码"
        if ((hints & Qt.ImhUrlCharactersOnly) !== 0)
            return english ? "URL" : "输入网址"
        return english ? "Edit text" : "编辑文字"
    }
    readonly property string headerTitle: title.length > 0 ? title : defaultTitle
    readonly property string characterCountText: editText.length + (english
        ? (editText.length === 1 ? " char" : " chars")
        : " 字")
    property bool masked: false
    // 按住"显示"时临时以明文显示密码，松开即恢复掩码
    property bool reveal: false
    readonly property string displayed: textArea.text
    property int cursorPos: 0
    property int anchorPos: -1          // -1 表示无选区
    property bool _blinkOn: true
    readonly property bool hasSelection: anchorPos >= 0 && anchorPos !== cursorPos
    readonly property int selStart: hasSelection ? Math.min(anchorPos, cursorPos) : cursorPos
    readonly property int selEnd: hasSelection ? Math.max(anchorPos, cursorPos) : cursorPos
    signal finished()
    // 用户主动"完成"（区别于焦点切走/宿主收起导致的被动关闭）
    signal accepted()
    // 用户主动"取消"：丢弃本次编辑并还原打开前的内容
    signal cancelled()
    // 打开编辑区时的宿主快照：取消时按此还原（编辑期间宿主文本不被改写，
    // 只有焦点切走/回车完成等主动提交路径才会落盘）。
    property string _originalText: ""
    property int _originalCursor: 0
    property int _originalAnchor: -1

    readonly property color accentColor: "#00C7A0"
    readonly property color inkColor: "#1A1A1A"
    readonly property color subColor: "#8A9099"
    // 右侧操作区设计宽度：粘贴/眼睛 56 + 间距 8 + 取消 72 + 右边距 14。
    // 多行没有"回车即提交"的捷径，额外保留 间距 8 + 完成 72。
    readonly property real actionAreaWidth: 150 + (multiLine ? 80 : 0)
    function px(v) { return Math.round(v * uiScale) }

    // ---------------- public API ----------------

    function open(host) {
        if (!host) return
        hostItem = host
        multiLine = ((host.inputMethodHints || 0) & Qt.ImhMultiLine) !== 0
                || host.textFormat !== undefined
        reveal = false
        masked = (bridge && bridge.isPassword)
                || (host.echoMode !== undefined && host.echoMode !== 0)
        var ph = host.placeholderText !== undefined ? String(host.placeholderText) : ""
        title = ph
        editText = host.text !== undefined ? String(host.text) : ""
        var c = host.cursorPosition !== undefined ? host.cursorPosition : editText.length
        c = Math.max(0, Math.min(c, editText.length))
        cursorPos = c
        anchorPos = -1
        var ss = host.selectionStart, se = host.selectionEnd
        if (typeof ss === "number" && typeof se === "number" && ss !== se) {
            var lo = Math.max(0, Math.min(ss, se))
            var hi = Math.min(editText.length, Math.max(ss, se))
            if (c < lo || c > hi) c = hi
            cursorPos = c
            anchorPos = (c === lo) ? hi : lo
        }
        _originalText = editText
        _originalCursor = cursorPos
        _originalAnchor = anchorPos
        textArea.text = masked ? maskedDisplay(editText) : editText
        active = true
        pasteBubbleVisible = false
        refreshCanPaste()
        syncSelection()
        layoutTimer.restart()
    }

    // 把正在组合的拼音上屏（首选/原串）；关闭/完成/切字段前调用
    function commitPinyinIfComposing() {
        if (root.pinyinEngine && root.pinyinEngine.enabled && root.pinyinEngine.composing) {
            if (!root.pinyinEngine.selectCurrent())
                root.pinyinEngine.commitRaw()
        }
    }

    // 用户点"完成"（或单行回车）：提交并通知面板收起键盘
    function finish() {
        if (!active) return
        reveal = false
        commitPinyinIfComposing()
        commit()
        active = false
        accepted()
        finished()
    }

    // 用户点"取消"（或实体键盘 Esc）：丢弃本次编辑，还原到打开编辑区前的内容
    function cancel() {
        if (!active) return
        reveal = false
        if (root.pinyinEngine)
            root.pinyinEngine.reset()
        revertHost()
        // 编辑区自身也回到打开时内容，收起动画期间不闪现被丢弃的输入
        editText = _originalText
        cursorPos = Math.max(0, Math.min(_originalCursor, _originalText.length))
        anchorPos = _originalAnchor
        textArea.text = masked ? maskedDisplay(editText) : editText
        syncSelection()
        active = false
        cancelled()
        finished()
    }

    // 取消时还原快照。编辑期间宿主文本通常没动（只有 commit/commitNow 才写），
    // 因此只在检测到宿主已变化时才回写，避免无谓打断宿主的 text 绑定。
    function revertHost() {
        var host = hostItem
        if (!host || host.text === undefined) {
            // 非 QML 宿主从未被本组件直写，取消无需补偿
            return
        }
        var changed = String(host.text) !== _originalText
        if (changed)
            host.text = _originalText
        // 光标/选区也回到打开编辑区时的快照；有选区时 select() 已含光标，
        // 无选区时先 deselect() 再落光标，避免把选区又折回锚点。
        if (_originalAnchor >= 0 && host.select) {
            var a = Math.max(0, Math.min(_originalAnchor, _originalText.length))
            var b = Math.max(0, Math.min(_originalCursor, _originalText.length))
            host.select(Math.min(a, b), Math.max(a, b))
        } else {
            if (host.deselect)
                host.deselect()
            if (host.cursorPosition !== undefined) {
                var c = Math.max(0, Math.min(_originalCursor, _originalText.length))
                if (host.cursorPosition !== c)
                    host.cursorPosition = c
            }
        }
        if (changed && bridge && bridge.refreshFocus)
            bridge.refreshFocus()
    }

    // 被动关闭（焦点切走 / 宿主收起）：只提交，不触发"完成"流程
    function close() {
        if (!active) return
        reveal = false
        commitPinyinIfComposing()
        commit()
        active = false
        finished()
    }

    // 焦点换到另一个字段：先把当前字段落盘，再原地打开新字段
    function commitNow() {
        if (!active) return
        commitPinyinIfComposing()
        commit()
    }

    // 换到不可编辑字段：直接隐藏编辑区，不提交、不触发 finished
    function reset() {
        if (root.pinyinEngine)
            root.pinyinEngine.reset()
        active = false
    }

    function setReveal(on) {
        if (!masked || reveal === on) return
        reveal = on
        if (!active) return
        textArea.text = reveal ? editText : maskedDisplay(editText)
        syncSelection()
        layoutTimer.restart()
    }

    function maskedDisplay(s) {
        var out = ""
        for (var i = 0; i < s.length; ++i) out += "\u2022"
        return out
    }

    function refreshMaskedDisplay() {
        textArea.text = reveal ? editText : maskedDisplay(editText)
        syncSelection()
        layoutTimer.restart()
        root._blinkOn = true
        caretTimer.restart()
    }

    function insert(str) {
        if (!active || !str) return
        if (masked) {
            var ma = hasSelection ? selStart : cursorPos
            var mb = hasSelection ? selEnd : cursorPos
            editText = editText.slice(0, ma) + str + editText.slice(mb)
            cursorPos = ma + str.length
            anchorPos = -1
            refreshMaskedDisplay()
            return
        }
        if (hasSelection) {
            var a = selStart, b = selEnd
            textArea.remove(a, b)
            textArea.insert(a, str)
            cursorPos = a + str.length
            anchorPos = -1
        } else {
            textArea.insert(cursorPos, str)
            cursorPos += str.length
        }
        editText = textArea.text
        syncSelection()
        layoutTimer.restart()
        root._blinkOn = true
        caretTimer.restart()
    }

    function backspace() {
        if (!active) return
        if (masked) {
            if (hasSelection) {
                editText = editText.slice(0, selStart) + editText.slice(selEnd)
                cursorPos = selStart
                anchorPos = -1
            } else if (cursorPos > 0) {
                editText = editText.slice(0, cursorPos - 1) + editText.slice(cursorPos)
                cursorPos -= 1
            }
            refreshMaskedDisplay()
            return
        }
        if (hasSelection) {
            var a = selStart, b = selEnd
            textArea.remove(a, b)
            cursorPos = a
            anchorPos = -1
        } else if (cursorPos > 0) {
            textArea.remove(cursorPos - 1, cursorPos)
            cursorPos -= 1
        }
        editText = textArea.text
        syncSelection()
        layoutTimer.restart()
        caretTimer.restart()
    }

    // 回车键：多行插入换行；单行输入框直接把回车当"完成"
    function newline() {
        if (!active) return
        if (multiLine) insert("\n")
        else finish()
    }

    // ---------------- 复制 / 剪切 / 粘贴 ----------------

    property bool canPaste: false
    property bool _copied: false
    property rect selToolbarRect: Qt.rect(0, 0, 0, 0)
    property bool pasteBubbleVisible: false
    property real pasteBubbleX: 0
    property real pasteBubbleY: 0

    function refreshCanPaste() {
        canPaste = !!(bridge && typeof bridge.clipboardText === "function"
                      && bridge.clipboardText().length > 0)
    }

    function showPasteBubble(x, y) {
        var w = px(76)
        var h = px(34)
        pasteBubbleX = Math.max(px(6), Math.min(flick.width - w - px(6), x - w / 2))
        pasteBubbleY = Math.max(flick.contentY + px(4), y - h - px(10))
        pasteBubbleVisible = true
    }

    function hidePasteBubble() { pasteBubbleVisible = false }

    function copySelection() {
        if (!active || masked || !hasSelection) return
        if (!bridge || typeof bridge.setClipboardText !== "function") return
        bridge.setClipboardText(editText.slice(selStart, selEnd))
        root._copied = true
        copyToast.restart()
    }

    function cutSelection() {
        if (!active || masked || !hasSelection) return
        if (!bridge || typeof bridge.setClipboardText !== "function") return
        bridge.setClipboardText(editText.slice(selStart, selEnd))
        textArea.remove(selStart, selEnd)
        editText = textArea.text
        cursorPos = selStart
        anchorPos = -1
        syncSelection()
        layoutTimer.restart()
        caretTimer.restart()
    }

    function pasteClipboard() {
        if (!active || masked) return
        if (!bridge || typeof bridge.clipboardText !== "function") return
        var t = bridge.clipboardText()
        if (t.length > 0) insert(t)
    }

    // 选区工具条位置：优先放在选区第一行上方，放不下就挪到下方
    function updateSelectionToolbar() {
        if (!active || masked || !hasSelection) {
            selToolbarRect = Qt.rect(0, 0, 0, 0)
            return
        }
        refreshCanPaste()
        var r = textArea.positionToRectangle(selStart)
        var barW = px(150)
        var barH = px(36)
        var x = Math.max(px(6), Math.min(flick.width - barW - px(6), textArea.x + r.x))
        var y = textArea.y + r.y - barH - px(8)
        if (y < flick.contentY + px(4))
            y = textArea.y + r.y + r.height + px(8)
        selToolbarRect = Qt.rect(x, y, barW, barH)
    }

    // 外部修改光标（例如点按编辑区）
    function setCursor(pos) {
        var p = Math.max(0, Math.min(pos, editText.length))
        cursorPos = p
        anchorPos = -1
        syncSelection()
        layoutTimer.restart()
        caretTimer.restart()
    }

    // ---------------- 实体键盘 ----------------
    // 编辑区刻意不抢焦点（宿主保持 activeFocus，避免 editingFinished 等副作用），
    // 所以实体键盘的 KeyPress 默认落到被面板盖住的宿主控件，编辑区看不到。
    // 编辑区 active 期间由 bridge 在应用层截获按键/输入法提交文本，转到这里消费；
    // 宿主文本仍只在本组件 commit()/revertHost() 时改写。

    function syncExternalKeyCapture() {
        if (bridge && typeof bridge.setExternalKeyCapture === "function")
            bridge.setExternalKeyCapture(active)
    }

    function selectAll() {
        if (!active || editText.length === 0) return
        anchorPos = 0
        cursorPos = editText.length
        syncSelection()
        layoutTimer.restart()
        caretTimer.restart()
    }

    // 移动光标；extend=true 时保持原锚点形成 Shift 选区
    function moveCursorTo(pos, extend) {
        if (!active) return
        var old = cursorPos
        var p = Math.max(0, Math.min(pos, editText.length))
        cursorPos = p
        if (extend) {
            if (anchorPos < 0) anchorPos = old
            if (anchorPos === cursorPos) anchorPos = -1
        } else {
            anchorPos = -1
        }
        syncSelection()
        layoutTimer.restart()
        caretTimer.restart()
    }

    // 上/下键：按当前光标行的横向位置落到相邻行
    function moveLine(delta, extend) {
        if (!active) return
        var r = textArea.positionToRectangle(cursorPos)
        var x = r.x + Math.max(1, r.width / 2)
        var y = r.y + (delta < 0 ? -r.height * 0.5 : r.height * 1.5)
        var p = textArea.positionAt(Math.max(0, Math.min(x, textArea.width)),
                                    Math.max(0, Math.min(y, textArea.height)))
        moveCursorTo(p, extend)
    }

    // 删除 [start, end)，掩码与非掩码共用；光标落到区间起点
    function removeRange(start, end) {
        var a = Math.max(0, Math.min(start, editText.length))
        var b = Math.max(a, Math.min(end, editText.length))
        if (b <= a) return
        if (masked) {
            editText = editText.slice(0, a) + editText.slice(b)
            cursorPos = a
            anchorPos = -1
            refreshMaskedDisplay()
            return
        }
        textArea.remove(a, b)
        editText = textArea.text
        cursorPos = a
        anchorPos = -1
        syncSelection()
        layoutTimer.restart()
        caretTimer.restart()
    }

    function deleteForward() {
        if (!active) return
        if (hasSelection)
            removeRange(selStart, selEnd)
        else if (cursorPos < editText.length)
            removeRange(cursorPos, cursorPos + 1)
    }

    // Ctrl+←/→ 的词边界：按空白分段，连续空白一并跨过
    function wordBoundary(pos, dir) {
        var s = editText
        if (dir < 0) {
            while (pos > 0 && /\s/.test(s.charAt(pos - 1))) pos--
            while (pos > 0 && !/\s/.test(s.charAt(pos - 1))) pos--
        } else {
            while (pos < s.length && /\s/.test(s.charAt(pos))) pos++
            while (pos < s.length && !/\s/.test(s.charAt(pos))) pos++
        }
        return pos
    }

    function deleteWord(dir) {
        if (!active) return
        if (hasSelection) {
            removeRange(selStart, selEnd)
            return
        }
        var from = dir < 0 ? wordBoundary(cursorPos, -1) : cursorPos
        var to = dir < 0 ? cursorPos : wordBoundary(cursorPos, 1)
        if (to > from)
            removeRange(from, to)
    }

    // 实体键盘主入口：bridge 截获 KeyPress 后原样转发 Qt::Key / 修饰键 / 可打印文本
    function handleExternalKey(key, modifiers, text, autoRepeat) {
        if (!active) return
        var ctrl = (modifiers & Qt.ControlModifier) !== 0
        var shift = (modifiers & Qt.ShiftModifier) !== 0
        var alt = (modifiers & Qt.AltModifier) !== 0
        var py = root.pinyinEngine
        var pyOn = root.pinyinEnabled && !root.masked && py
        var composing = pyOn && py.composing

        // 实体键盘也走同一套拼音状态机：
        // 左右移动候选高亮（跨页自动翻页），上下翻页，空格/回车上屏高亮候选，
        // 数字 1-6 选当前页第 N 个，退格删拼音，Esc 先清拼音再退出。
        if (pyOn) {
            if (key === Qt.Key_Escape && composing) { py.reset(); return }
            if (key === Qt.Key_Backspace && composing) { py.backspace(); return }
            if (composing && !ctrl && !alt) {
                if (key === Qt.Key_Left) {
                    if (py.moveSelection(-1)) return
                    py.reset()
                } else if (key === Qt.Key_Right) {
                    if (py.moveSelection(1)) return
                    py.reset()
                } else if (key === Qt.Key_Up || key === Qt.Key_PageUp) {
                    if (py.movePage(-1)) return
                    py.reset()
                } else if (key === Qt.Key_Down || key === Qt.Key_PageDown) {
                    if (py.movePage(1)) return
                    py.reset()
                }
            }
            if ((key === Qt.Key_Return || key === Qt.Key_Enter || key === Qt.Key_Space)
                    && composing) {
                if (!py.selectCurrent()) py.commitRaw()
                return
            }
            if (!ctrl && !alt && text && text.length === 1 && /^[A-Za-z]$/.test(text)) {
                if (py.input(text.toLowerCase()))
                    return
            }
            if (composing && !ctrl && !alt && text && /^[1-6]$/.test(text)) {
                var pageSize = py.pageSize || 6
                var pageBase = py.selectedIndex - (py.selectedIndex % pageSize)
                if (py.select(pageBase + parseInt(text) - 1)) return
                py.commitRaw()
                // 落空则按普通数字插入
            }
            if (composing && (key === Qt.Key_Home || key === Qt.Key_End
                              || key === Qt.Key_Delete)) {
                py.reset()
            }
            if (composing && !ctrl && !alt && text && text.length === 1 && !/[A-Za-z0-9\s]/.test(text)) {
                // 标点：先上屏当前高亮候选，再继续走普通插入
                if (!py.selectCurrent()) py.commitRaw()
            }
        }

        // AltGr 在部分平台表现为 Ctrl+Alt，此时让文本走可打印字符分支
        if (ctrl && !alt) {
            switch (key) {
            case Qt.Key_A: selectAll(); return
            case Qt.Key_C: copySelection(); return
            case Qt.Key_X: cutSelection(); return
            case Qt.Key_V: pasteClipboard(); return
            case Qt.Key_Left: moveCursorTo(wordBoundary(cursorPos, -1), shift); return
            case Qt.Key_Right: moveCursorTo(wordBoundary(cursorPos, 1), shift); return
            case Qt.Key_Backspace: deleteWord(-1); return
            case Qt.Key_Delete: deleteWord(1); return
            // 多行也能用 Ctrl+Enter 提交（等价于点"完成"）
            case Qt.Key_Return:
            case Qt.Key_Enter:
                finish(); return
            }
        }
        switch (key) {
        case Qt.Key_Backspace: backspace(); return
        case Qt.Key_Delete: deleteForward(); return
        case Qt.Key_Left: moveCursorTo(cursorPos - 1, shift); return
        case Qt.Key_Right: moveCursorTo(cursorPos + 1, shift); return
        case Qt.Key_Up: moveLine(-1, shift); return
        case Qt.Key_Down: moveLine(1, shift); return
        case Qt.Key_Home: moveCursorTo(0, shift); return
        case Qt.Key_End: moveCursorTo(editText.length, shift); return
        case Qt.Key_Return:
        case Qt.Key_Enter:
            newline(); return
        case Qt.Key_Escape:
            cancel(); return
        case Qt.Key_Tab:
            if (multiLine) insert("\t")
            return
        }
        if (!text || text.length === 0) return
        // QKeyEvent::text() 已含 Shift/AltGr/CapsLock 结果；剔除控制字符
        var out = ""
        for (var i = 0; i < text.length; ++i) {
            var ch = text.charAt(i)
            if (ch >= " " && ch !== "\u007f")
                out += ch
        }
        if (out.length > 0)
            insert(out)
    }

    // ---------------- internals ----------------

    function syncSelection() {
        if (hasSelection) textArea.select(selStart, selEnd)
        else textArea.deselect()
    }

    // positionToRectangle 依赖排版，文本刚变时不可靠，统一延迟到下一轮事件循环
    property rect caretRect: Qt.rect(0, 0, 2, 20)
    function updateCaret() {
        if (!active) return
        var p = Math.max(0, Math.min(cursorPos, textArea.length))
        var r = textArea.positionToRectangle(p)
        caretRect = Qt.rect(textArea.x + r.x, textArea.y + r.y,
                            Math.max(2, px(2)), Math.max(px(18), r.height))
    }

    function ensureVisible() {
        if (!active) return
        var r = caretRect
        var top = r.y - textArea.y
        var bottom = top + r.height
        if (top < flick.contentY)
            flick.contentY = Math.max(0, top - px(6))
        else if (bottom > flick.contentY + flick.height)
            flick.contentY = Math.min(Math.max(0, flick.contentHeight - flick.height),
                                      bottom - flick.height + px(6))
    }

    function refreshLayout() {
        updateCaret()
        ensureVisible()
        refreshCanPaste()
        updateSelectionToolbar()
    }

    Timer {
        id: layoutTimer
        interval: 0
        repeat: false
        onTriggered: root.refreshLayout()
    }

    // 完成后一次性回写
    function commit() {
        var host = hostItem
        if (!host) return
        var out = editText
        // 单行输入框适配：换行折叠成空格，避免宿主里出现无法显示的 \n
        if (!multiLine)
            out = out.replace(/[ \t]*\n+[ \t]*/g, " ")
        var c = Math.min(cursorPos, out.length)
        if (host.text !== undefined) {
            if (host.text !== out)
                host.text = out
            if (hasSelection && host.select) {
                host.select(Math.min(selStart, out.length), Math.min(selEnd, out.length))
            } else if (host.cursorPosition !== undefined) {
                host.cursorPosition = c
            }
            if (bridge && bridge.refreshFocus)
                bridge.refreshFocus()
        } else if (bridge) {
            // 非 QML 宿主兜底：整段替换走输入法协议（单行 TextField 有效）
            bridge.clearAll()
            bridge.commitText(out)
            if (bridge.refreshFocus)
                bridge.refreshFocus()
        }
    }

    // ---------------- UI ----------------

    // 卡片底（外边距由 OpenInputPanel 提供，露出灰底）
    Rectangle {
        anchors.fill: parent
        radius: root.px(14)
        color: "#FFFFFF"
        border.color: "#E3E7EC"
        border.width: 1
        clip: true
    }

    // 顶部栏
    Item {
        id: header
        width: parent.width
        height: root.px(54)

        RowLayout {
            anchors.left: parent.left
            anchors.leftMargin: root.px(18)
            anchors.verticalCenter: parent.verticalCenter
            spacing: root.px(8)
            Text {
                text: root.headerTitle
                elide: Text.ElideRight
                // 右侧操作区宽度随单行/多行变化（见 actionAreaWidth）；
                // 标题只占剩余宽度，徽标与字数仍紧跟标题，不被推到右侧。
                Layout.maximumWidth: Math.max(0, header.width
                                              - root.px(18 + root.actionAreaWidth + 10)
                                              - modeBadge.implicitWidth - countText.implicitWidth
                                              - root.px(16))
                font.pixelSize: root.px(18)
                font.weight: Font.DemiBold
                color: root.inkColor
            }
            Rectangle {
                id: modeBadge
                // RowLayout 只认 implicitWidth；只设 width 会被当成 0 分配，挤掉标题
                implicitWidth: modeText.implicitWidth + root.px(12)
                implicitHeight: root.px(20)
                width: implicitWidth
                height: implicitHeight
                radius: root.px(4)
                color: "#F1F4F7"
                Text {
                    id: modeText
                    anchors.centerIn: parent
                    text: root.multiLine ? (root.english ? "Multi-line" : "多行")
                                         : (root.english ? "Single-line" : "单行")
                    font.pixelSize: root.px(12)
                    color: "#6B7280"
                }
            }
            Text {
                id: countText
                text: root.characterCountText
                font.pixelSize: root.px(12)
                color: root.subColor
            }
        }

        Rectangle {
            id: pasteBtn
            anchors.right: cancelBtn.left
            anchors.rightMargin: root.px(8)
            anchors.verticalCenter: parent.verticalCenter
            visible: !root.masked
            width: root.px(56)
            height: root.px(34)
            radius: root.px(9)
            color: pasteBtnArea.pressed ? "#E6EAEF" : "#F2F4F7"
            opacity: root.canPaste ? 1.0 : 0.45
            Text {
                anchors.centerIn: parent
                text: root.english ? "Paste" : "粘贴"
                font.pixelSize: root.px(14)
                color: "#4A5563"
            }
            MouseArea {
                id: pasteBtnArea
                anchors.fill: parent
                onClicked: if (root.canPaste) root.pasteClipboard()
            }
        }

        // 密码框：按住显示明文，松开恢复掩码
        Rectangle {
            id: revealBtn
            visible: root.masked
            anchors.right: cancelBtn.left
            anchors.rightMargin: root.px(8)
            anchors.verticalCenter: parent.verticalCenter
            width: root.px(56)
            height: root.px(34)
            radius: root.px(9)
            color: revealArea.pressed ? "#E6EAEF" : "#F2F4F7"
            Image {
                anchors.centerIn: parent
                source: Qt.resolvedUrl("../icons/eye.svg")
                sourceSize: Qt.size(root.px(20), root.px(20))
                opacity: revealArea.pressed ? 1.0 : 0.75
            }
            MouseArea {
                id: revealArea
                anchors.fill: parent
                onPressed: root.setReveal(true)
                onReleased: root.setReveal(false)
                onCanceled: root.setReveal(false)
            }
        }

        // 多行输入没有"回车即提交"：保留绿色完成键，供 TextArea 主动落盘。
        // 单行隐藏，头部只留取消（回车走 finish() 提交）。
        Rectangle {
            id: doneBtn
            objectName: "doneBtn"
            visible: root.multiLine
            anchors.right: parent.right
            anchors.rightMargin: root.px(14)
            anchors.verticalCenter: parent.verticalCenter
            width: root.px(72)
            height: root.px(34)
            radius: root.px(9)
            color: doneArea.pressed ? "#00B38F" : root.accentColor
            Text {
                anchors.centerIn: parent
                text: root.english ? "Done" : "完成"
                font.pixelSize: root.px(15)
                color: "#FFFFFF"
            }
            MouseArea {
                id: doneArea
                anchors.fill: parent
                onClicked: root.finish()
            }
        }

        // 取消：丢弃本次编辑并还原打开前内容
        Rectangle {
            id: cancelBtn
            objectName: "cancelBtn"
            anchors.right: root.multiLine ? doneBtn.left : parent.right
            anchors.rightMargin: root.multiLine ? root.px(8) : root.px(14)
            anchors.verticalCenter: parent.verticalCenter
            width: root.px(72)
            height: root.px(34)
            radius: root.px(9)
            color: cancelArea.pressed ? "#E6EAEF" : "#F2F4F7"
            border.color: "#DCE1E7"
            border.width: 1
            Text {
                anchors.centerIn: parent
                text: root.english ? "Cancel" : "取消"
                font.pixelSize: root.px(15)
                font.weight: Font.Medium
                color: "#4A5563"
            }
            MouseArea {
                id: cancelArea
                anchors.fill: parent
                onClicked: root.cancel()
            }
        }

        Rectangle {
            anchors.bottom: parent.bottom
            width: parent.width
            height: 1
            color: "#EFF1F4"
        }
    }

    // 正文
    Flickable {
        id: flick
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: header.bottom
        anchors.bottom: parent.bottom
        contentWidth: width
        contentHeight: Math.max(height, textArea.contentHeight + root.px(24))
        clip: true
        boundsBehavior: Flickable.StopAtBounds

        TextEdit {
            id: textArea
            x: root.px(18)
            y: root.px(10)
            width: flick.width - root.px(36)
            readOnly: true
            focus: false
            activeFocusOnPress: false
            selectByMouse: false
            wrapMode: TextEdit.Wrap
            textFormat: TextEdit.PlainText
            font.pixelSize: root.px(19)
            color: root.inkColor
            selectionColor: "#B3CDEEE8"
            selectedTextColor: root.inkColor
        }

        // 交互：文字上按下即拖选；空白区拖拽滚动、长按粘贴；右侧可拖滚动条
        MouseArea {
            id: touchArea
            x: textArea.x
            y: textArea.y
            width: textArea.width
            height: Math.max(textArea.height, flick.height - textArea.y)
            property int startPos: -1
            property bool selecting: false
            property bool blankPress: false
            property bool moved: false
            property real startSceneY: 0
            property real startContentY: 0
            property real pressX: 0
            property real pressY: 0

            function sceneY(mx, my) {
                return mapToItem(null, mx, my).y
            }

            // 最后一行文字的底边（内容坐标），之下的区域才算空白
            function endBottomY() {
                var r = textArea.positionToRectangle(textArea.length)
                return r.y + r.height
            }

            onPressed: {
                root.pasteBubbleVisible = false
                startPos = textArea.positionAt(mouse.x, mouse.y)
                pressX = mouse.x
                pressY = mouse.y
                startSceneY = sceneY(mouse.x, mouse.y)
                startContentY = flick.contentY
                moved = false
                selecting = false
                blankPress = mouse.y > endBottomY() + root.px(4)
                if (!blankPress) {
                    // 文字上：立即进入选择，拖动即框选
                    selecting = true
                    root.cursorPos = startPos
                    root.anchorPos = startPos
                    root.syncSelection()
                    layoutTimer.restart()
                } else if (root.canPaste) {
                    pasteHoldTimer.restart()
                }
            }
            onPositionChanged: {
                if (!pressed) return
                if (Math.abs(sceneY(mouse.x, mouse.y) - startSceneY) > 6)
                    moved = true
                if (selecting) {
                    var p = textArea.positionAt(Math.max(0, Math.min(mouse.x, width)),
                                                Math.max(0, Math.min(mouse.y, height)))
                    if (p !== root.cursorPos) {
                        root.cursorPos = p
                        root.anchorPos = startPos
                        root.syncSelection()
                        layoutTimer.restart()
                    }
                    // 拖到上下边缘时自动滚动
                    if (mouse.y < root.px(8) && flick.contentY > 0) {
                        flick.contentY = Math.max(0, flick.contentY - root.px(12))
                    } else if (mouse.y > height - root.px(8)
                               && flick.contentY < flick.contentHeight - flick.height) {
                        flick.contentY = Math.min(flick.contentHeight - flick.height,
                                                  flick.contentY + root.px(12))
                    }
                } else if (blankPress && moved) {
                    pasteHoldTimer.stop()
                    var dy = sceneY(mouse.x, mouse.y) - startSceneY
                    flick.contentY = Math.max(0, Math.min(flick.contentHeight - flick.height,
                                                          startContentY - dy))
                }
            }
            onReleased: {
                pasteHoldTimer.stop()
                if (selecting) {
                    if (root.anchorPos === root.cursorPos)
                        root.anchorPos = -1
                    root.syncSelection()
                    layoutTimer.restart()
                } else if (blankPress && !moved) {
                    root.setCursor(startPos)
                }
                selecting = false
                blankPress = false
            }
            onCanceled: pasteHoldTimer.stop()
            onWheel: {
                flick.contentY = Math.max(0, Math.min(flick.contentHeight - flick.height,
                                                      flick.contentY - wheel.angleDelta.y))
            }

            // 只在最后一行下方的空白区长按才弹粘贴
            Timer {
                id: pasteHoldTimer
                interval: 350
                repeat: false
                onTriggered: {
                    if (!touchArea.pressed || !touchArea.blankPress) return
                    root.showPasteBubble(touchArea.pressX, touchArea.pressY)
                }
            }
        }

        // 框选操作条
        Rectangle {
            id: selBar
            visible: root.hasSelection && root.active && !root.masked
                    && root.selToolbarRect.width > 0
            x: root.selToolbarRect.x
            y: root.selToolbarRect.y
            width: root.selToolbarRect.width
            height: root.selToolbarRect.height
            radius: root.px(8)
            color: "#2B2F36"

            Row {
                anchors.fill: parent
                Repeater {
                    model: ["copy", "cut", "paste"]
                    delegate: Item {
                        width: selBar.width / 3
                        height: selBar.height
                        Text {
                            anchors.centerIn: parent
                            text: index === 0
                                  ? (root._copied
                                     ? (root.english ? "Copied" : "已复制")
                                     : (root.english ? "Copy" : "复制"))
                                  : (index === 1
                                     ? (root.english ? "Cut" : "剪切")
                                     : (root.english ? "Paste" : "粘贴"))
                            font.pixelSize: root.px(13)
                            color: "#FFFFFF"
                            opacity: (index === 2 && !root.canPaste) ? 0.4 : 1.0
                        }
                        MouseArea {
                            anchors.fill: parent
                            onClicked: {
                                if (index === 0) root.copySelection()
                                else if (index === 1) root.cutSelection()
                                else if (root.canPaste) root.pasteClipboard()
                            }
                        }
                    }
                }
            }
        }

        // 空白处长按弹出的粘贴
        Rectangle {
            id: pasteBubble
            visible: root.pasteBubbleVisible && root.active && !root.masked
            x: root.pasteBubbleX
            y: root.pasteBubbleY
            width: root.px(76)
            height: root.px(34)
            radius: root.px(8)
            color: "#2B2F36"
            Text {
                anchors.centerIn: parent
                text: root.english ? "Paste" : "粘贴"
                font.pixelSize: root.px(14)
                color: "#FFFFFF"
            }
            MouseArea {
                anchors.fill: parent
                onClicked: {
                    root.hidePasteBubble()
                    root.pasteClipboard()
                }
            }
        }

        // 自绘光标（不聚焦时 TextEdit 不画）
        Rectangle {
            id: caret
            x: root.caretRect.x
            y: root.caretRect.y
            width: root.caretRect.width
            height: root.caretRect.height
            color: root.accentColor
            visible: root.active && !root.hasSelection && root._blinkOn
        }

        // 滚动条
        Rectangle {
            visible: flick.contentHeight > flick.height
            x: flick.width - root.px(6)
            y: Math.max(0, flick.contentY * flick.height / flick.contentHeight)
            width: root.px(3)
            height: Math.max(root.px(24), flick.height * flick.height / flick.contentHeight)
            radius: width / 2
            color: "#D5DAE1"
        }
    }

    // 右侧滚动条拖拽区（触屏滚动用，避开正文的 18px 边距）
    MouseArea {
        id: scrollDrag
        visible: flick.contentHeight > flick.height
        x: root.width - root.px(14)
        y: header.height
        width: root.px(14)
        height: Math.max(0, root.height - header.height)
        property real startY: 0
        property real startContentY: 0
        onPressed: {
            startY = mouse.y
            startContentY = flick.contentY
        }
        onPositionChanged: {
            if (!pressed) return
            var maxY = Math.max(1, flick.contentHeight - flick.height)
            var dy = mouse.y - startY
            flick.contentY = Math.max(0, Math.min(maxY,
                startContentY + dy * (flick.contentHeight / flick.height)))
        }
    }

    Timer {
        id: copyToast
        interval: 900
        repeat: false
        onTriggered: root._copied = false
    }

    Timer {
        id: caretTimer
        interval: 520
        repeat: true
        running: root.active
        onTriggered: root._blinkOn = !root._blinkOn
    }

    // 全屏编辑卡片底部的拼音候选条：覆盖卡片底边但不改变键盘高度，
    // 宿主 XuiKeyboardAwareView 不会因每敲一个字母抖动。
    PinyinBar {
        id: pinyinBar
        objectName: "pinyinBar"
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        z: 100
        visible: root.pinyinEnabled && root.pinyinComposing
        uiScale: root.uiScale
        english: root.english
        preedit: root.pinyinPreedit
        candidates: root.pinyinCandidates
        pinyinEnabled: root.pinyinEnabled
        selectedIndex: root.pinyinEngine ? root.pinyinEngine.selectedIndex : 0
        pageSize: root.pinyinEngine ? root.pinyinEngine.pageSize : 6
        onCandidateClicked: if (root.pinyinEngine) root.pinyinEngine.select(index)
        onPageRequested: if (root.pinyinEngine) root.pinyinEngine.movePage(delta)
        onToggleMode: if (root.pinyinEngine)
                          root.pinyinEngine.enabled = !root.pinyinEngine.enabled
        onCommitRawRequested: if (root.pinyinEngine) root.pinyinEngine.commitRaw()
    }

    opacity: active ? 1 : 0
    Behavior on opacity { NumberAnimation { duration: 140 } }

    onHasSelectionChanged: layoutTimer.restart()

    // 实体键盘捕获只在编辑区 active 期间开启，避免宿主普通输入框失焦/收键盘。
    onActiveChanged: {
        root.syncExternalKeyCapture()
        if (active) {
            root._blinkOn = true
            caretTimer.restart()
            layoutTimer.restart()
        } else {
            caretTimer.stop()
        }
    }
    onBridgeChanged: if (active) root.syncExternalKeyCapture()
    Component.onDestruction: {
        if (bridge && typeof bridge.setExternalKeyCapture === "function")
            bridge.setExternalKeyCapture(false)
    }

    Connections {
        target: root.bridge
        ignoreUnknownSignals: true
        function onExternalKeyPressed(key, modifiers, text, autoRepeat) {
            if (root.active)
                root.handleExternalKey(key, modifiers, text, autoRepeat)
        }
        function onExternalTextCommitted(text) {
            if (!root.active || text.length === 0)
                return
            // OS 输入法直接上屏中文时，清掉虚拟键盘自己的拼音组合，避免叠加
            if (root.pinyinEngine && root.pinyinEngine.composing)
                root.pinyinEngine.reset()
            root.insert(text)
        }
    }
}
