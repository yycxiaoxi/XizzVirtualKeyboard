// SPDX-License-Identifier: MIT
// Copyright (c) 2026 MTL
import QtQuick 2.15

// 拼音候选条：全屏编辑区卡片底部 / 键盘顶部共用。
// 左侧显示拼音串，中间为当前页候选，右侧翻页与中/英切换。
Rectangle {
    id: root
    implicitHeight: px(40)
    height: implicitHeight
    color: "#F8FAFC"
    clip: true

    property real uiScale: 1.0
    property string preedit: ""
    property var candidates: []
    property int selectedIndex: 0
    property int pageSize: 6
    // 由引擎 selectedIndex 派生：实体键左右跨页时候选条自动跟页
    readonly property int currentPage: Math.floor(selectedIndex / pageSize)
    property bool pinyinEnabled: true
    property bool showModeToggle: true
    property bool english: false

    signal candidateClicked(int index)
    signal pageRequested(int delta)
    signal toggleMode()
    // 把当前拼音串原样上屏（英文词/无效拼音的出口）
    signal commitRawRequested()

    readonly property int total: candidates ? candidates.length : 0
    readonly property int pageCount: Math.max(1, Math.ceil(total / pageSize))
    readonly property var pageItems: {
        var out = []
        if (!candidates)
            return out
        var start = currentPage * pageSize
        for (var i = start; i < candidates.length && i < start + pageSize; ++i)
            out.push(candidates[i])
        return out
    }

    function px(v) { return Math.round(v * uiScale) }

    // 顶部细分割线
    Rectangle {
        anchors.top: parent.top
        width: parent.width
        height: 1
        color: "#E3E7EC"
    }

    Text {
        id: pinyinText
        x: root.px(10)
        anchors.verticalCenter: parent.verticalCenter
        width: Math.min(root.px(170), Math.max(root.px(36), implicitWidth))
        text: root.preedit.length > 0 ? root.preedit : (root.english ? "Pinyin" : "拼音")
        elide: Text.ElideRight
        font.pixelSize: root.px(14)
        color: "#4A5563"
    }

    Row {
        id: candidateRow
        anchors.left: pinyinText.right
        anchors.leftMargin: root.px(8)
        anchors.right: pager.left
        anchors.rightMargin: root.px(6)
        anchors.verticalCenter: parent.verticalCenter
        spacing: root.px(4)
        clip: true

        Repeater {
            model: root.pageItems
            delegate: Rectangle {
                objectName: "pinyinCandidate" + index
                readonly property int absoluteIndex: root.currentPage * root.pageSize + index
                readonly property bool selected: absoluteIndex === root.selectedIndex
                height: root.px(28)
                width: Math.max(root.px(36), candidateText.implicitWidth + root.px(16))
                radius: root.px(7)
                color: selected ? "#E8F7F1" : "#FFFFFF"
                border.width: 1
                border.color: selected ? "#00C7A0" : "#E3E7EC"

                Text {
                    id: candidateText
                    anchors.centerIn: parent
                    text: modelData
                    font.pixelSize: root.px(15)
                    color: selected ? "#008F73" : "#1A1A1A"
                }

                MouseArea {
                    anchors.fill: parent
                    onClicked: root.candidateClicked(absoluteIndex)
                }
            }
        }

        Text {
            visible: root.total === 0
            text: root.english ? "No candidates" : "无候选"
            font.pixelSize: root.px(13)
            color: "#8A9099"
            anchors.verticalCenter: parent.verticalCenter
        }
    }

    Row {
        id: pager
        anchors.right: modeChip.left
        anchors.rightMargin: root.px(8)
        anchors.verticalCenter: parent.verticalCenter
        spacing: root.px(2)

        Rectangle {
            objectName: "pinyinRaw"
            width: root.px(30)
            height: root.px(28)
            radius: root.px(6)
            opacity: root.preedit.length > 0 ? 1.0 : 0.35
            color: rawArea.pressed ? "#E6EAEF" : "transparent"
            Text {
                anchors.centerIn: parent
                text: root.english ? "abc" : "原"
                font.pixelSize: root.px(11)
                color: "#4A5563"
            }
            MouseArea {
                id: rawArea
                anchors.fill: parent
                enabled: root.preedit.length > 0
                onClicked: root.commitRawRequested()
            }
        }
        Rectangle {
            objectName: "pinyinPrev"
            width: root.px(26)
            height: root.px(28)
            radius: root.px(6)
            color: prevArea.pressed ? "#E6EAEF" : "transparent"
            opacity: root.pageCount > 1 ? 1.0 : 0.35
            Text {
                anchors.centerIn: parent
                text: "\u2039"
                font.pixelSize: root.px(20)
                color: "#4A5563"
            }
            MouseArea {
                id: prevArea
                anchors.fill: parent
                enabled: root.currentPage > 0
                onClicked: root.pageRequested(-1)
            }
        }
        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: (root.currentPage + 1) + "/" + root.pageCount
            font.pixelSize: root.px(11)
            color: "#8A9099"
        }
        Rectangle {
            objectName: "pinyinNext"
            width: root.px(26)
            height: root.px(28)
            radius: root.px(6)
            color: nextArea.pressed ? "#E6EAEF" : "transparent"
            opacity: root.pageCount > 1 ? 1.0 : 0.35
            Text {
                anchors.centerIn: parent
                text: "\u203A"
                font.pixelSize: root.px(20)
                color: "#4A5563"
            }
            MouseArea {
                id: nextArea
                anchors.fill: parent
                enabled: root.currentPage < root.pageCount - 1
                onClicked: root.pageRequested(1)
            }
        }
    }

    Rectangle {
        id: modeChip
        visible: root.showModeToggle
        anchors.right: parent.right
        anchors.rightMargin: root.px(10)
        anchors.verticalCenter: parent.verticalCenter
        width: root.px(44)
        height: root.px(28)
        radius: root.px(7)
        color: root.pinyinEnabled ? "#00C7A0" : "#F2F4F7"
        border.width: root.pinyinEnabled ? 0 : 1
        border.color: "#DCE1E7"

        Text {
            anchors.centerIn: parent
            text: root.pinyinEnabled ? "中" : "EN"
            font.pixelSize: root.px(13)
            font.weight: Font.Medium
            color: root.pinyinEnabled ? "#FFFFFF" : "#4A5563"
        }

        MouseArea {
            anchors.fill: parent
            onClicked: root.toggleMode()
        }
    }
}
