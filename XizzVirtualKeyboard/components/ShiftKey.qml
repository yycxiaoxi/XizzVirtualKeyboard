// SPDX-License-Identifier: MIT
// Copyright (c) 2026 MTL
import QtQuick 2.15

FunctionKey {
    id: root
    // 大写激活时键变绿，保持态描边同步切成白色
    accentColor: root.active ? "#FFFFFF" : "#00C7A0"

    contentItem: Item {
        Image {
            anchors.centerIn: parent
            // 图标裁切后 116×100，按高度定尺寸，和退格图标同一视觉重量
            height: Math.min(28, Math.max(0, root.height - 20))
            width: height * 116 / 100
            source: root.active
                    ? Qt.resolvedUrl("../icons/shift_active.png")
                    : Qt.resolvedUrl("../icons/shift.png")
            fillMode: Image.PreserveAspectFit
            smooth: true
            mipmap: true
        }
    }
}
