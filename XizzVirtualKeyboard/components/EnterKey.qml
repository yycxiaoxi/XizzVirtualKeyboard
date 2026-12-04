// SPDX-License-Identifier: MIT
// Copyright (c) 2026 MTL
import QtQuick 2.15

KeyButton {
    id: root
    normalColor: "#00C7A0"
    pressedColor: "#00B38F"
    textColor: "#FFFFFF"
    // 绿底上用白色保持态描边
    accentColor: "#FFFFFF"

    contentItem: Item {
        Image {
            anchors.centerIn: parent
            // 新图标接近方形（72×65），按高度定尺寸；窄键上自动收窄
            height: Math.min(38, Math.max(0, root.height - 20))
            width: height * 72 / 65
            source: Qt.resolvedUrl("../icons/enter.png")
            fillMode: Image.PreserveAspectFit
            smooth: true
            mipmap: true
        }
    }
}
